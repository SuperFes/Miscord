//! What reading, typing and links tell other people and the homeserver,
//! as chosen in the app's settings. Kept in the data directory, so a
//! background check follows the same choices as the app.

use std::collections::BTreeSet;
use std::path::{Path, PathBuf};
use std::sync::RwLock;

use matrix_sdk::ruma::RoomId;
use matrix_sdk::ruma::api::client::receipt::create_receipt::v3::ReceiptType;
use serde::{Deserialize, Serialize};

use crate::session::Result;

const FILE: &str = "privacy.json";

/// Where link previews are asked for. The homeserver fetches the page, so
/// it sees each previewed URL.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum LinkPreviews {
    Off,
    /// Not in encrypted rooms, where the server can't otherwise read links.
    #[default]
    Unencrypted,
    Everywhere,
}

/// Whether members who joined after us get the keys to what was said
/// before, when their Miscord asks; see [`crate::history_share`].
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SendHistory {
    #[default]
    Automatically,
    /// Asks first, naming who and where.
    AskFirst,
    Never,
}

/// The choices themselves.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct PrivacySettings {
    /// Others see how far we've read. Off, receipts are private: they
    /// still clear unread counts on our devices.
    pub read_receipts: bool,
    /// Others see when we're typing.
    pub typing: bool,
    pub link_previews: LinkPreviews,
    pub send_history: SendHistory,
}

impl Default for PrivacySettings {
    fn default() -> Self {
        Self {
            read_receipts: true,
            typing: true,
            link_previews: LinkPreviews::default(),
            send_history: SendHistory::default(),
        }
    }
}

/// [`PrivacySettings`] for a session, loaded from and saved to its data
/// directory.
#[derive(Debug)]
pub struct Privacy {
    path: PathBuf,
    settings: RwLock<PrivacySettings>,
    /// Rooms where a chat app's own settings keep reading, and typing,
    /// private; see [`crate::chat_apps`].
    kept_private: RwLock<(BTreeSet<String>, BTreeSet<String>)>,
}

impl Privacy {
    /// The settings saved in `data_dir`, or the defaults.
    pub fn load(data_dir: &Path) -> Self {
        let path = data_dir.join(FILE);
        let settings = std::fs::read(&path)
            .ok()
            .and_then(|bytes| serde_json::from_slice(&bytes).ok())
            .unwrap_or_default();
        Self {
            path,
            settings: RwLock::new(settings),
            kept_private: Default::default(),
        }
    }

    pub fn get(&self) -> PrivacySettings {
        *self.settings.read().unwrap()
    }

    pub fn set(&self, settings: PrivacySettings) -> Result<()> {
        std::fs::write(&self.path, serde_json::to_vec(&settings)?)?;
        *self.settings.write().unwrap() = settings;
        Ok(())
    }

    /// The receipt to send on reading something in `room`.
    pub fn receipt(&self, room: &RoomId) -> ReceiptType {
        if self.get().read_receipts && !self.kept_private.read().unwrap().0.contains(room.as_str()) {
            ReceiptType::Read
        } else {
            ReceiptType::ReadPrivate
        }
    }

    /// Whether others in `room` may see us typing.
    pub fn typing(&self, room: &RoomId) -> bool {
        self.get().typing && !self.kept_private.read().unwrap().1.contains(room.as_str())
    }

    /// The rooms where reading, and typing, are kept private.
    pub fn keep_private(&self, receipts: BTreeSet<String>, typing: BTreeSet<String>) {
        *self.kept_private.write().unwrap() = (receipts, typing);
    }
}

impl Default for Privacy {
    /// The defaults, saved nowhere; for timelines opened without a session.
    fn default() -> Self {
        Self {
            path: PathBuf::new(),
            settings: RwLock::new(PrivacySettings::default()),
            kept_private: Default::default(),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A fresh folder, removed again when the test ends.
    struct TempDir(PathBuf);

    impl Drop for TempDir {
        fn drop(&mut self) {
            let _ = std::fs::remove_dir_all(&self.0);
        }
    }

    impl std::ops::Deref for TempDir {
        type Target = Path;
        fn deref(&self) -> &Path {
            &self.0
        }
    }

    fn temp_dir(name: &str) -> TempDir {
        let dir = std::env::temp_dir().join(format!("miscord-privacy-{name}-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        TempDir(dir)
    }

    #[test]
    fn saved_and_loaded_again() {
        let dir = temp_dir("saved");
        let privacy = Privacy::load(&dir);
        assert_eq!(privacy.get(), PrivacySettings::default());
        let room = matrix_sdk::ruma::room_id!("!r:x");
        assert_eq!(privacy.receipt(room), ReceiptType::Read);
        assert!(privacy.typing(room));
        // A chat app's own settings keep one room private.
        privacy.keep_private(BTreeSet::from([room.to_string()]), BTreeSet::from([room.to_string()]));
        assert_eq!(privacy.receipt(room), ReceiptType::ReadPrivate);
        assert!(!privacy.typing(room));
        assert_eq!(privacy.receipt(matrix_sdk::ruma::room_id!("!other:x")), ReceiptType::Read);

        let quiet = PrivacySettings {
            read_receipts: false,
            typing: false,
            link_previews: LinkPreviews::Off,
            send_history: SendHistory::Never,
        };
        privacy.set(quiet).unwrap();
        assert_eq!(privacy.receipt(matrix_sdk::ruma::room_id!("!other:x")), ReceiptType::ReadPrivate);
        assert_eq!(Privacy::load(&dir).get(), quiet);
    }

    #[test]
    fn missing_fields_keep_their_defaults() {
        let dir = temp_dir("partial");
        std::fs::write(dir.join(FILE), br#"{"typing":false}"#).unwrap();
        let settings = Privacy::load(&dir).get();
        assert!(settings.read_receipts && !settings.typing);
        assert_eq!(settings.link_previews, LinkPreviews::Unencrypted);
        assert_eq!(settings.send_history, SendHistory::Automatically);
    }
}
