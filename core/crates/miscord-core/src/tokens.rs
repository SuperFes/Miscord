//! A session's newest tokens, saved the moment they're refreshed.
//!
//! A server signing in through OAuth 2.0 (matrix.org's does) hands out a
//! new refresh token with every refresh and stops taking the old one once
//! the new one is used. The app keeps the session in the keychain, but
//! only gets to save there after the refresh, the request it was for sent
//! again with the new token meanwhile: a phone that freezes or stops the
//! app in between (they do, in the background) kept a refresh token that's
//! no good, and the next start was signed out. So the tokens are also
//! written here, beside the store, before anything uses them, encrypted
//! with the store's passphrase; a restore takes these when they're newer
//! than the keychain's.

use std::path::{Path, PathBuf};

use matrix_sdk::{Client, SessionTokens};
use matrix_sdk_store_encryption::StoreCipher;
use serde::{Deserialize, Serialize};
use tracing::warn;

const FILE: &str = "tokens";

/// What's written: whose tokens, and when.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub(crate) struct Saved {
    pub user_id: String,
    pub device_id: String,
    /// Milliseconds since the epoch.
    pub at_ms: u64,
    pub access_token: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub refresh_token: Option<String>,
}

impl Saved {
    pub fn tokens(&self) -> SessionTokens {
        SessionTokens { access_token: self.access_token.clone(), refresh_token: self.refresh_token.clone() }
    }
}

#[derive(Serialize, Deserialize)]
enum Contents {
    /// For a store without a passphrase, which isn't encrypted either.
    Plain(Saved),
    /// The cipher, exported under the passphrase, and the tokens under it.
    Encrypted { cipher: Vec<u8>, tokens: Vec<u8> },
}

/// Where one data folder's tokens go.
pub(crate) struct TokenFile {
    path: PathBuf,
    /// A cipher made for this run, with its export, when there's a
    /// passphrase; `Err` when it couldn't be made, and nothing is written.
    cipher: Option<Result<(StoreCipher, Vec<u8>), ()>>,
}

impl TokenFile {
    pub fn new(data_dir: &Path, passphrase: Option<&str>) -> Self {
        let cipher = passphrase.map(|passphrase| {
            let cipher = StoreCipher::new().map_err(|e| warn!("no cipher for the tokens: {e}"))?;
            let export =
                cipher.export_with_key(passphrase.as_bytes()).map_err(|e| warn!("no cipher for the tokens: {e}"))?;
            Ok((cipher, export))
        });
        Self { path: data_dir.join(FILE), cipher }
    }

    /// Writes `client`'s tokens as they are now.
    pub fn save(&self, client: &Client) -> std::io::Result<()> {
        let (Some(meta), Some(tokens)) = (client.session_meta(), client.session_tokens()) else {
            return Ok(());
        };
        let saved = Saved {
            user_id: meta.user_id.to_string(),
            device_id: meta.device_id.to_string(),
            at_ms: now_ms(),
            access_token: tokens.access_token,
            refresh_token: tokens.refresh_token,
        };
        self.write(&saved)
    }

    fn write(&self, saved: &Saved) -> std::io::Result<()> {
        let contents = match &self.cipher {
            None => Contents::Plain(saved.clone()),
            Some(Ok((cipher, export))) => Contents::Encrypted {
                cipher: export.clone(),
                tokens: cipher.encrypt_value(saved).map_err(std::io::Error::other)?,
            },
            Some(Err(())) => return Ok(()),
        };
        let json = serde_json::to_vec(&contents)?;
        // A whole file or the old one, never half of one.
        let part = self.path.with_extension("part");
        write_private(&part, &json)?;
        std::fs::rename(&part, &self.path)
    }

    /// What was last written in `data_dir`, if it can be read.
    pub fn load(data_dir: &Path, passphrase: Option<&str>) -> Option<Saved> {
        let bytes = std::fs::read(data_dir.join(FILE)).ok()?;
        let contents = serde_json::from_slice::<Contents>(&bytes).map_err(|e| warn!("unreadable tokens: {e}")).ok()?;
        match (contents, passphrase) {
            (Contents::Plain(saved), None) => Some(saved),
            (Contents::Encrypted { cipher, tokens }, Some(passphrase)) => {
                let cipher = StoreCipher::import_with_key(passphrase.as_bytes(), &cipher)
                    .map_err(|e| warn!("the tokens' cipher won't open: {e}"))
                    .ok()?;
                cipher.decrypt_value(&tokens).map_err(|e| warn!("the tokens won't decrypt: {e}")).ok()
            }
            // Written for a store with or without a passphrase, opened the
            // other way: not this store's.
            _ => None,
        }
    }

    pub fn forget(data_dir: &Path) {
        let _ = std::fs::remove_file(data_dir.join(FILE));
    }
}

#[cfg(unix)]
fn write_private(path: &Path, bytes: &[u8]) -> std::io::Result<()> {
    use std::io::Write;
    use std::os::unix::fs::OpenOptionsExt;
    let mut file = std::fs::OpenOptions::new().write(true).create(true).truncate(true).mode(0o600).open(path)?;
    file.write_all(bytes)?;
    file.sync_all()
}

#[cfg(not(unix))]
fn write_private(path: &Path, bytes: &[u8]) -> std::io::Result<()> {
    use std::io::Write;
    let mut file = std::fs::File::create(path)?;
    file.write_all(bytes)?;
    file.sync_all()
}

pub(crate) fn now_ms() -> u64 {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_millis() as u64)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn saved(at_ms: u64) -> Saved {
        Saved {
            user_id: "@ash:example.org".into(),
            device_id: "ABCDEF".into(),
            at_ms,
            access_token: "access".into(),
            refresh_token: Some("refresh".into()),
        }
    }

    fn dir() -> PathBuf {
        let dir = std::env::temp_dir().join(format!("miscord-tokens-{}-{}", std::process::id(), now_ms()));
        std::fs::create_dir_all(&dir).unwrap();
        dir
    }

    #[test]
    fn tokens_come_back_only_with_the_passphrase_they_were_written_with() {
        let dir = dir();
        let file = TokenFile::new(&dir, Some("hunter2"));
        file.write(&saved(5)).unwrap();
        let raw = std::fs::read_to_string(dir.join(FILE)).unwrap();
        assert!(!raw.contains("refresh"), "encrypted: {raw}");
        assert_eq!(TokenFile::load(&dir, Some("hunter2")), Some(saved(5)));
        assert_eq!(TokenFile::load(&dir, Some("wrong")), None);
        assert_eq!(TokenFile::load(&dir, None), None);
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            assert_eq!(std::fs::metadata(dir.join(FILE)).unwrap().permissions().mode() & 0o777, 0o600);
        }

        // Without a passphrase, as the store is.
        TokenFile::new(&dir, None).write(&saved(6)).unwrap();
        assert_eq!(TokenFile::load(&dir, None), Some(saved(6)));
        assert_eq!(TokenFile::load(&dir, Some("hunter2")), None);
        TokenFile::forget(&dir);
        assert_eq!(TokenFile::load(&dir, None), None);
        std::fs::remove_dir_all(dir).unwrap();
    }
}
