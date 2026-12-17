//! Private tags on people, as Lemmy's: labels only we see ("Argumentative",
//! "Knows Rust") beside their names, everywhere or in one server only.
//!
//! They live in our account data (`com.miscord.user_tags`), so every device
//! of ours has them, but encrypted: the homeserver's admin can read account
//! data, and a tag says what we think of someone. The key (32 random bytes)
//! is kept:
//!
//! - on each device that has it, in its own store;
//! - in secret storage, under [`SECRET`], put there or taken from there
//!   whenever the recovery key is set up, changed or entered;
//! - and passed between our own devices, each verified by our identity,
//!   over Olm-encrypted to-device messages: a device without it asks
//!   ([`KEY_REQUEST`]), and one that has it answers ([`KEY_SHARE`]).
//!
//! A device that has no key yet sees the tags as locked until one comes.
//!
//! The same key seals our other private settings in account data (the
//! scrobbling services' tokens, [`crate::scrobble`]), so one key, passed
//! once, opens them all: [`SEALED`] lists what it seals.

use std::collections::BTreeMap;
use std::sync::Mutex;
use std::time::{Duration, Instant};

use base64::Engine;
use base64::engine::general_purpose::STANDARD as B64;
use chacha20poly1305::aead::Aead;
use chacha20poly1305::{Key, KeyInit, XChaCha20Poly1305, XNonce};
use matrix_sdk::Client;
use matrix_sdk::deserialized_responses::EncryptionInfo;
use matrix_sdk::ruma::events::{AnyToDeviceEvent, GlobalAccountDataEventType};
use matrix_sdk::ruma::serde::Raw;
use matrix_sdk::ruma::{OwnedDeviceId, OwnedUserId};
use matrix_sdk_base::crypto::CollectStrategy;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use tracing::{debug, info, warn};

use crate::session::{Error, Result};

/// The account data holding them, encrypted.
pub const EVENT_TYPE: &str = "com.miscord.user_tags";
/// The key's name in secret storage.
pub const SECRET: &str = "com.miscord.user_tags_key";
/// A device of ours asking for the key.
pub const KEY_REQUEST: &str = "com.miscord.user_tags_key.request";
/// The key, to the device of ours that asked.
pub const KEY_SHARE: &str = "com.miscord.user_tags_key.share";
/// Where a device keeps the key, in its state store.
const LOCAL_KEY: &[u8] = b"miscord.user_tags_key";

/// Every account data type sealed with the key.
pub const SEALED: [&str; 4] = [
    EVENT_TYPE,
    crate::scrobble::EVENT_TYPE,
    crate::carry_on::EVENT_TYPE,
    crate::carry_on::READING_TYPE,
];

/// The longest label, in characters.
pub const LABEL_MAX: usize = 32;
/// The most tags on one person.
pub const PER_PERSON_MAX: usize = 8;
/// How often a device without the key asks again: soon, as the device it
/// asks may not have heard yet that this one was verified.
const ASK_EVERY: Duration = Duration::from_secs(30);

/// A label we put on someone.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct UserTag {
    pub label: String,
    /// `#rrggbb`; none for the plain look.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub color: Option<String>,
    /// The server (a space's room ID) it shows in; none for everywhere.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub server: Option<String>,
}

/// Every tag, by user ID.
pub type Tags = BTreeMap<String, Vec<UserTag>>;

/// Our tags as this device can see them.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct TagsView {
    pub tags: Tags,
    /// There are tags, but this device has no key for them yet.
    pub locked: bool,
}

#[derive(Serialize, Deserialize)]
struct Plain {
    #[serde(default)]
    tags: Tags,
}

/// What's in the account data.
#[derive(Debug, Serialize, Deserialize)]
struct Sealed {
    v: u32,
    /// Which key: the start of its SHA-256, so a device knows whether the
    /// one it has fits.
    key_id: String,
    nonce: String,
    ciphertext: String,
}

fn key_id(key: &[u8; 32]) -> String {
    B64.encode(&Sha256::digest(key)[..9])
}

fn random<const N: usize>() -> Result<[u8; N]> {
    let mut bytes = [0u8; N];
    getrandom::fill(&mut bytes).map_err(|e| Error::Invalid(format!("no randomness: {e}")))?;
    Ok(bytes)
}

fn seal_bytes(key: &[u8; 32], plain: &[u8]) -> Result<Sealed> {
    let nonce: [u8; 24] = random()?;
    let cipher = XChaCha20Poly1305::new(&Key::from(*key));
    let ciphertext = cipher
        .encrypt(&XNonce::from(nonce), plain)
        .map_err(|_| Error::Invalid("couldn't encrypt".into()))?;
    Ok(Sealed { v: 1, key_id: key_id(key), nonce: B64.encode(nonce), ciphertext: B64.encode(ciphertext) })
}

fn open_bytes(key: &[u8; 32], sealed: &Sealed) -> Option<Vec<u8>> {
    if sealed.v != 1 || sealed.key_id != key_id(key) {
        return None;
    }
    let nonce: [u8; 24] = B64.decode(&sealed.nonce).ok()?.try_into().ok()?;
    let ciphertext = B64.decode(&sealed.ciphertext).ok()?;
    let cipher = XChaCha20Poly1305::new(&Key::from(*key));
    cipher.decrypt(&XNonce::from(nonce), ciphertext.as_slice()).ok()
}

fn seal(key: &[u8; 32], tags: &Tags) -> Result<Sealed> {
    seal_bytes(key, &serde_json::to_vec(&Plain { tags: tags.clone() })?)
}

fn open(key: &[u8; 32], sealed: &Sealed) -> Option<Tags> {
    serde_json::from_slice::<Plain>(&open_bytes(key, sealed)?).ok().map(|p| p.tags)
}

fn decode_key(text: &str) -> Option<[u8; 32]> {
    B64.decode(text.trim()).ok()?.try_into().ok()
}

/// `#rrggbb`, lowercased, or nothing.
fn color(value: &str) -> Option<String> {
    let hex = value.trim().strip_prefix('#')?;
    (hex.len() == 6 && hex.chars().all(|c| c.is_ascii_hexdigit())).then(|| format!("#{}", hex.to_ascii_lowercase()))
}

/// [`UserTag`]s as kept: labels trimmed and cut short, blank ones and
/// repeats (in the same place) dropped, no more than [`PER_PERSON_MAX`].
pub fn tidy(tags: Vec<UserTag>) -> Vec<UserTag> {
    let mut kept: Vec<UserTag> = Vec::new();
    for tag in tags {
        let label: String = tag.label.trim().chars().take(LABEL_MAX).collect();
        let label = label.trim_end().to_owned();
        if label.is_empty() || kept.iter().any(|k| k.label.eq_ignore_ascii_case(&label) && k.server == tag.server) {
            continue;
        }
        let server = tag.server.map(|s| s.trim().to_owned()).filter(|s| s.starts_with('!'));
        kept.push(UserTag { label, color: tag.color.as_deref().and_then(color), server });
        if kept.len() == PER_PERSON_MAX {
            break;
        }
    }
    kept
}

/// Keeps the key and its comings and goings for a session.
#[derive(Debug, Default)]
pub struct TagKeys {
    /// When we last asked our other devices for the key.
    asked: Mutex<Option<Instant>>,
}

async fn local_key(client: &Client) -> Option<[u8; 32]> {
    let bytes = client.state_store().get_custom_value(LOCAL_KEY).await.ok().flatten()?;
    bytes.try_into().ok()
}

async fn keep_key(client: &Client, key: &[u8; 32]) -> Result<()> {
    client
        .state_store()
        .set_custom_value_no_read(LOCAL_KEY, key.to_vec())
        .await
        .map_err(|e| Error::Invalid(format!("couldn't keep the tags' key: {e}")))
}

/// What the account data has, as the homeserver has it or as last synced.
async fn sealed(client: &Client) -> Option<Sealed> {
    sealed_as(client, EVENT_TYPE).await
}

async fn sealed_as(client: &Client, event_type: &str) -> Option<Sealed> {
    let json = crate::notes::account_json(client, event_type).await;
    serde_json::from_value(json).ok()
}

/// Which key what's sealed is sealed with, if anything is.
async fn sealed_key_id(client: &Client) -> Option<String> {
    for event_type in SEALED {
        if let Some(sealed) = sealed_as(client, event_type).await {
            return Some(sealed.key_id);
        }
    }
    None
}

/// Something sealed in account data, as this device can see it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Private {
    /// Nothing's there.
    Nothing,
    /// It's there, but this device has no key for it yet.
    Locked,
    Open(Value),
}

impl TagKeys {
    /// Our tags, or locked ones while this device waits for the key, which
    /// it asks our other devices for.
    pub async fn view(&self, client: &Client) -> TagsView {
        let Some(sealed) = sealed(client).await else { return TagsView::default() };
        if let Some(key) = local_key(client).await
            && let Some(tags) = open(&key, &sealed)
        {
            return TagsView { tags, locked: false };
        }
        self.ask(client, Some(&sealed.key_id)).await;
        TagsView { tags: Tags::new(), locked: true }
    }

    /// The key to seal with: the one what's sealed already is, or a new one
    /// when nothing is.
    async fn writing_key(&self, client: &Client) -> Result<[u8; 32]> {
        match (local_key(client).await, sealed_key_id(client).await) {
            (Some(key), Some(id)) if id == key_id(&key) => Ok(key),
            (_, Some(id)) => {
                self.ask(client, Some(&id)).await;
                Err(Error::Invalid(
                    "This device doesn't have the key to your private settings yet: open Miscord on another of your \
                     devices, or enter your recovery key, and it gets it."
                        .into(),
                ))
            }
            (Some(key), None) => Ok(key),
            (None, None) => {
                let key = random::<32>()?;
                keep_key(client, &key).await?;
                info!("made a key for our private settings");
                Ok(key)
            }
        }
    }

    /// What's sealed as `event_type`, asking our other devices for the key
    /// if this one hasn't got it.
    pub async fn open_json(&self, client: &Client, event_type: &str) -> Private {
        let sealed = sealed_as(client, event_type).await;
        self.open_sealed(client, sealed).await
    }

    /// As [`Self::open_json`], from what sync last brought rather than
    /// asking the homeserver: for reading again and again, where asking
    /// each time would be a request every time, answered "not found" while
    /// there's nothing there.
    pub async fn open_json_synced(&self, client: &Client, event_type: &str) -> Private {
        let kind = GlobalAccountDataEventType::from(event_type);
        let raw = client.account().account_data_raw(kind).await.ok().flatten();
        let sealed = raw.and_then(|r| serde_json::from_str(r.json().get()).ok());
        self.open_sealed(client, sealed).await
    }

    async fn open_sealed(&self, client: &Client, sealed: Option<Sealed>) -> Private {
        let Some(sealed) = sealed else { return Private::Nothing };
        if let Some(key) = local_key(client).await
            && let Some(value) = open_bytes(&key, &sealed).and_then(|p| serde_json::from_slice(&p).ok())
        {
            return Private::Open(value);
        }
        self.ask(client, Some(&sealed.key_id)).await;
        Private::Locked
    }

    /// Seals `value` as `event_type` in our account data.
    pub async fn seal_json(&self, client: &Client, event_type: &str, value: &Value) -> Result<()> {
        let key = self.writing_key(client).await?;
        let raw = Raw::new(&seal_bytes(&key, &serde_json::to_vec(value)?)?)?.cast_unchecked();
        client.account().set_account_data_raw(GlobalAccountDataEventType::from(event_type), raw).await?;
        Ok(())
    }

    /// Puts `tags` on `user_id` (none takes them all off).
    pub async fn set(&self, client: &Client, user_id: &str, tags: Vec<UserTag>) -> Result<()> {
        let stored = sealed(client).await;
        let key = self.writing_key(client).await?;
        let mut all = match &stored {
            Some(sealed) => open(&key, sealed).unwrap_or_default(),
            None => Tags::new(),
        };
        let tags = tidy(tags);
        if tags.is_empty() {
            all.remove(user_id);
        } else {
            all.insert(user_id.to_owned(), tags);
        }
        let raw = Raw::new(&seal(&key, &all)?)?.cast_unchecked();
        client.account().set_account_data_raw(GlobalAccountDataEventType::from(EVENT_TYPE), raw).await?;
        Ok(())
    }

    /// Asks our other verified devices for the key, every [`ASK_EVERY`] at
    /// most.
    async fn ask(&self, client: &Client, key_id: Option<&str>) {
        if self.asked.lock().unwrap().is_some_and(|at| at.elapsed() < ASK_EVERY) {
            return;
        }
        let Some(me) = client.user_id().map(ToOwned::to_owned) else { return };
        let own = client.device_id().map(ToOwned::to_owned);
        let devices = match client.encryption().get_user_devices(&me).await {
            Ok(devices) => devices,
            Err(e) => return debug!("no devices to ask for the tags' key: {e}"),
        };
        let others: Vec<_> = devices.devices().filter(|d| Some(d.device_id()) != own.as_deref() && d.is_verified()).collect();
        if others.is_empty() {
            return debug!("no other verified device of ours to ask for the tags' key");
        }
        let Ok(content) = Raw::new(&json!({ "key_id": key_id })) else { return };
        // Not before there's a verified device to ask: this one may be
        // verified in a moment, and should ask then.
        *self.asked.lock().unwrap() = Some(Instant::now());
        match client
            .encryption()
            .encrypt_and_send_raw_to_device(others.iter().collect(), KEY_REQUEST, content.cast_unchecked(), CollectStrategy::AllDevices)
            .await
        {
            Ok(_) => info!(devices = others.len(), "asked our other devices for the tags' key"),
            Err(e) => debug!("couldn't ask for the tags' key: {e}"),
        }
    }

    /// The recovery key (or passphrase) works: takes the key from secret
    /// storage, or puts ours there.
    pub async fn recovered(&self, client: &Client, recovery_key: &str, changed: &tokio::sync::broadcast::Sender<(String, String)>) {
        let store = match client.encryption().secret_storage().open_secret_store(recovery_key).await {
            Ok(store) => store,
            Err(e) => return warn!("couldn't open secret storage for the tags' key: {e}"),
        };
        let stored = store.get_secret(SECRET).await.ok().flatten().as_deref().and_then(decode_key);
        let mine = local_key(client).await;
        let wanted = sealed_key_id(client).await;
        match (stored, mine) {
            (Some(stored), mine) if mine != Some(stored) && wanted.as_deref().is_none_or(|w| w == key_id(&stored)) => {
                if keep_key(client, &stored).await.is_ok() {
                    info!("took the tags' key from secret storage");
                    notify(client, changed).await;
                }
            }
            (None, Some(mine)) => match store.put_secret(SECRET, &B64.encode(mine)).await {
                Ok(()) => info!("put the tags' key in secret storage"),
                Err(e) => warn!("couldn't put the tags' key in secret storage: {e}"),
            },
            _ => {}
        }
    }
}

/// Wakes whoever watches what's sealed, after the key arrives.
async fn notify(client: &Client, changed: &tokio::sync::broadcast::Sender<(String, String)>) {
    for event_type in SEALED {
        let json = crate::notes::account_json(client, event_type).await;
        let _ = changed.send((event_type.to_owned(), json.to_string()));
    }
}

/// The device of ours a to-device message came from, if it was encrypted
/// by one our identity has verified.
async fn verified_own_device(client: &Client, info: Option<&EncryptionInfo>) -> Option<OwnedDeviceId> {
    let info = info?;
    let me: OwnedUserId = client.user_id()?.to_owned();
    if info.sender != me {
        return None;
    }
    let device_id = info.sender_device.clone()?;
    if Some(device_id.as_ref()) == client.device_id() {
        return None;
    }
    let device = client.encryption().get_device(&me, &device_id).await.ok().flatten()?;
    device.is_verified().then_some(device_id)
}

/// Answers our devices' requests for the key, and takes the key they send.
pub fn follow(client: &Client, changed: tokio::sync::broadcast::Sender<(String, String)>) {
    client.add_event_handler(move |event: Raw<AnyToDeviceEvent>, info: Option<EncryptionInfo>, client: Client| {
        let changed = changed.clone();
        async move {
            let Ok(Some(kind)) = event.get_field::<String>("type") else { return };
            if kind != KEY_REQUEST && kind != KEY_SHARE {
                return;
            }
            let Some(device_id) = verified_own_device(&client, info.as_ref()).await else {
                return debug!(%kind, "tags' key message not from a verified device of ours; ignored");
            };
            let content: Value = event.get_field("content").ok().flatten().unwrap_or_default();
            if kind == KEY_REQUEST {
                share(&client, &device_id, content["key_id"].as_str()).await;
            } else {
                take(&client, &device_id, &content, &changed).await;
            }
        }
    });
}

async fn share(client: &Client, to: &OwnedDeviceId, wanted: Option<&str>) {
    let Some(key) = local_key(client).await else { return };
    if wanted.is_some_and(|w| w != key_id(&key)) {
        return debug!(device = %to, "asked for a tags' key we don't have");
    }
    let Some(me) = client.user_id().map(ToOwned::to_owned) else { return };
    let Ok(Some(device)) = client.encryption().get_device(&me, to).await else { return };
    let Ok(content) = Raw::new(&json!({ "key_id": key_id(&key), "key": B64.encode(key) })) else { return };
    match client
        .encryption()
        .encrypt_and_send_raw_to_device(vec![&device], KEY_SHARE, content.cast_unchecked(), CollectStrategy::AllDevices)
        .await
    {
        Ok(_) => info!(device = %to, "sent the tags' key to another device of ours"),
        Err(e) => debug!(device = %to, "couldn't send the tags' key: {e}"),
    }
}

async fn take(
    client: &Client,
    from: &OwnedDeviceId,
    content: &Value,
    changed: &tokio::sync::broadcast::Sender<(String, String)>,
) {
    let Some(key) = content["key"].as_str().and_then(decode_key) else { return };
    if local_key(client).await == Some(key) {
        return;
    }
    // Only the key what's sealed is sealed with; with none sealed yet, any.
    if sealed_key_id(client).await.is_some_and(|id| id != key_id(&key)) {
        return debug!(device = %from, "a tags' key that doesn't fit them; ignored");
    }
    if keep_key(client, &key).await.is_ok() {
        info!(device = %from, "got the tags' key from another device of ours");
        notify(client, changed).await;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tag(label: &str, server: Option<&str>) -> UserTag {
        UserTag { label: label.into(), color: None, server: server.map(Into::into) }
    }

    #[test]
    fn tags_open_with_their_key_only() {
        let key = [7u8; 32];
        let tags = Tags::from([("@a:x".to_owned(), vec![tag("Knows Rust", None)])]);
        let sealed = seal(&key, &tags).unwrap();
        assert!(!sealed.ciphertext.contains("Rust"));
        assert_eq!(open(&key, &sealed), Some(tags));
        assert_eq!(open(&[8u8; 32], &sealed), None, "another key");
        let mut tampered = sealed;
        tampered.ciphertext = B64.encode(b"nope, not this");
        assert_eq!(open(&key, &tampered), None);
    }

    #[test]
    fn tags_are_kept_tidy() {
        let tags = tidy(vec![
            tag("  Argumentative ", None),
            tag("argumentative", None),
            tag("argumentative", Some("!s:x")),
            tag("   ", None),
            tag(&"x".repeat(100), Some("not a room")),
            UserTag { label: "Kind".into(), color: Some("#ABCDEF".into()), server: None },
            UserTag { label: "Odd".into(), color: Some("red".into()), server: None },
        ]);
        let labels: Vec<_> = tags.iter().map(|t| (t.label.len(), t.server.as_deref(), t.color.as_deref())).collect();
        assert_eq!(
            labels,
            [
                (13, None, None),
                (13, Some("!s:x"), None),
                (LABEL_MAX, None, None),
                (4, None, Some("#abcdef")),
                (3, None, None),
            ]
        );
        let many = tidy((0..20).map(|i| tag(&format!("t{i}"), None)).collect());
        assert_eq!(many.len(), PER_PERSON_MAX);
    }

    #[test]
    fn a_key_is_told_apart_by_its_id() {
        assert_eq!(key_id(&[1u8; 32]), key_id(&[1u8; 32]));
        assert_ne!(key_id(&[1u8; 32]), key_id(&[2u8; 32]));
        assert_eq!(decode_key(&B64.encode([3u8; 32])), Some([3u8; 32]));
        assert_eq!(decode_key(&B64.encode([3u8; 16])), None);
    }
}
