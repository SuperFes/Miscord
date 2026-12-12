//! Taking an account's data to another account: one file, locked with a
//! passphrase, holding the profile, the account's settings (global and per
//! room account data, push rules), the rooms and servers it's in with what
//! it takes to join them again, and optionally the keys to its encrypted
//! messages. Importing it on another account, on any homeserver, puts back
//! what can be put back and says what can't (rooms that need an invite).
//!
//! The IDs don't move: the new account is a new person to Matrix, and the
//! old account's messages stay its own. What moves is what was the user's:
//! their look, their settings, where they were, and their history's keys.

use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

use base64::Engine as _;
use base64::engine::general_purpose::STANDARD as BASE64;
use matrix_sdk::Client;
use matrix_sdk::ruma::api::error::ErrorKind;
use matrix_sdk::ruma::{OwnedRoomOrAliasId, OwnedServerName, OwnedUserId, RoomId};
use matrix_sdk_store_encryption::{EncryptedValueBase64, StoreCipher};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use tracing::warn;

use crate::session::{Error, Result};

const FORMAT: &str = "miscord-account-export";
const VERSION: u32 = 1;

/// What an export holds, once unlocked.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AccountArchive {
    pub user_id: String,
    pub exported_at_ms: u64,
    /// The profile's fields as the server had them; pictures carried
    /// whole, so they outlive the old server.
    pub profile: BTreeMap<String, ProfileValue>,
    /// Global account data by type, as it was.
    pub account_data: BTreeMap<String, Value>,
    pub rooms: Vec<ArchivedRoom>,
    /// The keys to the account's encrypted messages, as Matrix's own key
    /// export (locked with the same passphrase); none if left out.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub room_keys: Option<String>,
    /// The identity key that links the person's accounts, so the new
    /// account can be linked from wherever it's brought in.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub identity_key: Option<String>,
    /// The messages of the conversations picked, to read.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub history: Vec<crate::account_history::ArchivedHistory>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ProfileValue {
    /// A field as it was.
    Value(Value),
    /// A picture (the avatar, a banner): its bytes, uploaded again.
    Picture(String),
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RoomKind {
    Server,
    Direct,
    Room,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ArchivedRoom {
    pub id: String,
    pub name: Option<String>,
    pub alias: Option<String>,
    pub kind: RoomKind,
    /// Who a direct message is with.
    #[serde(default)]
    pub dm_with: Vec<String>,
    /// Servers to join through.
    #[serde(default)]
    pub via: Vec<String>,
    /// The room's account data by type: tags, the order of a server's
    /// channels, link previews and the like.
    #[serde(default)]
    pub account_data: BTreeMap<String, Value>,
}

/// The file as it's written: the cipher, locked by the passphrase, and the
/// archive it locks.
#[derive(Serialize, Deserialize)]
struct Sealed {
    format: String,
    version: u32,
    cipher: String,
    data: EncryptedValueBase64,
}

fn now_ms() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| d.as_millis() as u64)
}

/// Locks `archive` with `passphrase`, as the file's bytes.
pub fn seal(archive: &AccountArchive, passphrase: &str) -> Result<Vec<u8>> {
    let cipher =
        StoreCipher::new().map_err(|e| Error::Invalid(format!("couldn't lock the export: {e}")))?;
    let locked_cipher = cipher
        .export(passphrase)
        .map_err(|e| Error::Invalid(format!("couldn't lock the export: {e}")))?;
    let data = cipher
        .encrypt_value_base64_data(serde_json::to_vec(archive)?)
        .map_err(|e| Error::Invalid(format!("couldn't lock the export: {e}")))?;
    let sealed = Sealed {
        format: FORMAT.into(),
        version: VERSION,
        cipher: BASE64.encode(locked_cipher),
        data,
    };
    Ok(serde_json::to_vec_pretty(&sealed)?)
}

/// Unlocks the export at `path` with `passphrase`, off the async threads
/// as the passphrase takes a moment to stretch.
pub async fn open_file(path: &Path, passphrase: &str) -> Result<AccountArchive> {
    let bytes = tokio::fs::read(path).await?;
    let passphrase = passphrase.to_owned();
    tokio::task::spawn_blocking(move || open(&bytes, &passphrase))
        .await
        .map_err(|e| Error::Invalid(e.to_string()))?
}

/// Unlocks an export's bytes with `passphrase`.
pub fn open(bytes: &[u8], passphrase: &str) -> Result<AccountArchive> {
    let not_ours = || Error::Invalid("That isn't a Miscord export.".into());
    let sealed: Sealed = serde_json::from_slice(bytes).map_err(|_| not_ours())?;
    if sealed.format != FORMAT {
        return Err(not_ours());
    }
    if sealed.version > VERSION {
        return Err(Error::Invalid(
            "That export is from a newer Miscord: update to bring it in.".into(),
        ));
    }
    let locked = BASE64.decode(&sealed.cipher).map_err(|_| not_ours())?;
    let cipher = StoreCipher::import(passphrase, &locked)
        .map_err(|_| Error::Invalid("That passphrase doesn't open this export.".into()))?;
    let data = cipher
        .decrypt_value_base64_data(sealed.data)
        .map_err(|_| not_ours())?;
    Ok(serde_json::from_slice(&data)?)
}

/// Every piece of the account's account data, global and per joined room,
/// from a sync that asks for nothing else.
async fn all_account_data(
    client: &Client,
) -> Result<(
    BTreeMap<String, Value>,
    BTreeMap<String, BTreeMap<String, Value>>,
)> {
    use matrix_sdk::ruma::api::client::filter::{Filter, FilterDefinition, RoomEventFilter};
    use matrix_sdk::ruma::api::client::sync::sync_events::v3;

    let mut filter = FilterDefinition::ignore_all();
    filter.account_data = Filter::default();
    filter.room.account_data = RoomEventFilter::default();
    filter.room.rooms = None;
    let mut request = v3::Request::new();
    request.filter = Some(v3::Filter::FilterDefinition(filter));
    request.set_presence = matrix_sdk::ruma::presence::PresenceState::Offline;
    let response = client.send(request).await?;

    fn typed(raw: &str) -> Option<(String, Value)> {
        let event: Value = serde_json::from_str(raw).ok()?;
        Some((
            event.get("type")?.as_str()?.to_owned(),
            event.get("content")?.clone(),
        ))
    }
    let global = response
        .account_data
        .events
        .iter()
        .filter_map(|e| typed(e.json().get()))
        .collect();
    let rooms = response
        .rooms
        .join
        .iter()
        .map(|(id, room)| {
            (
                id.to_string(),
                room.account_data
                    .events
                    .iter()
                    .filter_map(|e| typed(e.json().get()))
                    .collect(),
            )
        })
        .collect();
    Ok((global, rooms))
}

/// The profile as the server has it, pictures fetched whole.
async fn profile(client: &Client) -> Result<BTreeMap<String, ProfileValue>> {
    use matrix_sdk::media::{MediaFormat, MediaRequestParameters};
    use matrix_sdk::ruma::OwnedMxcUri;
    use matrix_sdk::ruma::events::room::MediaSource;

    let mut out = BTreeMap::new();
    for (field, value) in client.account().fetch_user_profile().await? {
        let picture = match value.as_str().filter(|v| v.starts_with("mxc://")) {
            Some(mxc) => {
                let request = MediaRequestParameters {
                    source: MediaSource::Plain(OwnedMxcUri::from(mxc)),
                    format: MediaFormat::File,
                };
                match client.media().get_media_content(&request, true).await {
                    Ok(bytes) if imagesize::image_type(&bytes).is_ok() => {
                        Some(BASE64.encode(bytes))
                    }
                    Ok(_) => None,
                    Err(e) => {
                        warn!("couldn't fetch the profile's {field} for the export: {e}");
                        None
                    }
                }
            }
            None => None,
        };
        out.insert(
            field,
            picture.map_or(ProfileValue::Value(value), ProfileValue::Picture),
        );
    }
    Ok(out)
}

/// A file beside the store for the key export to pass through, as the
/// SDK reads and writes keys by path.
fn keys_path(data_dir: &Path) -> PathBuf {
    let mut tag = [0u8; 8];
    let _ = getrandom::fill(&mut tag);
    data_dir.join(format!(
        "keys-{}.tmp",
        tag.iter().map(|b| format!("{b:02x}")).collect::<String>()
    ))
}

/// Everything of the signed-in account worth taking elsewhere; with `keys`,
/// its message keys locked with `passphrase`; and the messages of the
/// rooms in `history`.
pub async fn export(
    client: &Client,
    data_dir: &Path,
    passphrase: &str,
    keys: bool,
    history: &[String],
    progress: &crate::account_history::Progress,
) -> Result<AccountArchive> {
    let user_id = client.user_id().ok_or(Error::NotLoggedIn)?.to_string();
    let (account_data, mut room_data) = all_account_data(client).await?;
    let mut rooms = Vec::new();
    for room in client.joined_rooms() {
        let id = room.room_id().to_string();
        let dm_with: Vec<String> = room
            .direct_targets()
            .into_iter()
            .map(|t| t.to_string())
            .collect();
        let kind = if room.is_space() {
            RoomKind::Server
        } else if !dm_with.is_empty() {
            RoomKind::Direct
        } else {
            RoomKind::Room
        };
        let name = room
            .cached_display_name()
            .map(|n| n.to_string())
            .or_else(|| room.name());
        let via = room
            .route()
            .await
            .unwrap_or_default()
            .into_iter()
            .map(|s| s.to_string())
            .collect();
        rooms.push(ArchivedRoom {
            name,
            alias: room.canonical_alias().map(|a| a.to_string()),
            kind,
            dm_with,
            via,
            account_data: room_data.remove(&id).unwrap_or_default(),
            id,
        });
    }
    let room_keys = if keys {
        let path = keys_path(data_dir);
        let exported = client
            .encryption()
            .export_room_keys(path.clone(), passphrase, |_| true)
            .await;
        let text =
            exported.map_err(|e| Error::Invalid(format!("couldn't export the message keys: {e}")));
        let text = text.and_then(|()| Ok(std::fs::read_to_string(&path)?));
        let _ = std::fs::remove_file(&path);
        Some(text?)
    } else {
        None
    };
    let picked: Vec<_> = client
        .joined_rooms()
        .into_iter()
        .filter(|r| history.iter().any(|id| id == r.room_id().as_str()))
        .collect();
    progress.conversations.store(picked.len() as u32, std::sync::atomic::Ordering::Relaxed);
    let mut histories = Vec::new();
    for (i, room) in picked.iter().enumerate() {
        progress.conversation.store(i as u32 + 1, std::sync::atomic::Ordering::Relaxed);
        let direct = rooms.iter().any(|r| r.id == room.room_id().as_str() && r.kind == RoomKind::Direct);
        histories.push(crate::account_history::room_history(room, direct, progress).await);
    }
    Ok(AccountArchive {
        user_id,
        exported_at_ms: now_ms(),
        profile: profile(client).await?,
        account_data,
        rooms,
        room_keys,
        identity_key: None,
        history: histories,
    })
}

/// Account data that belongs to the old account alone, never copied: its
/// secrets and keys (locked to its own identity), what one device of it
/// set, and what's put back another way (push rules, through their own
/// API; direct messages, as rooms are joined).
fn copies(kind: &str) -> bool {
    const KEEP_OUT: &[&str] = &[
        "m.secret_storage.",
        "m.cross_signing.",
        "m.megolm_backup.",
        "m.org.matrix.custom.backup_disabled",
        "org.matrix.msc3814.",
        "org.matrix.msc3890.local_notification_settings.",
        "io.element.recovery",
    ];
    !matches!(
        kind,
        "m.push_rules" | "m.direct" | "m.fully_read" | "m.secret_storage.default_key"
    ) && !crate::user_tags::SEALED.contains(&kind)
        // Our private tags and tokens, sealed with a key the new account
        // doesn't have.
        && !KEEP_OUT.iter().any(|p| kind.starts_with(p))
}

/// `value` with the old account's ID, wherever it is a whole string or a
/// key, swapped for the new one's.
fn swap_id(value: Value, old: &str, new: &str) -> Value {
    match value {
        Value::String(s) if s == old => Value::String(new.to_owned()),
        Value::Array(items) => {
            Value::Array(items.into_iter().map(|v| swap_id(v, old, new)).collect())
        }
        Value::Object(map) => Value::Object(
            map.into_iter()
                .map(|(k, v)| {
                    (
                        if k == old { new.to_owned() } else { k },
                        swap_id(v, old, new),
                    )
                })
                .collect(),
        ),
        other => other,
    }
}

/// Puts the profile back: pictures uploaded again, every other field as it
/// was. Fields this server doesn't take are left out. Returns how many were
/// set.
pub async fn import_profile(client: &Client, archive: &AccountArchive) -> Result<u32> {
    use matrix_sdk::ruma::api::client::profile::ProfileFieldValue;
    let mut set = 0;
    for (field, value) in &archive.profile {
        let value = match value {
            ProfileValue::Value(v) => v.clone(),
            ProfileValue::Picture(data) => {
                let Ok(bytes) = BASE64.decode(data) else {
                    continue;
                };
                match crate::media::upload_picture(client, bytes, field).await {
                    Ok(mxc) => Value::String(mxc.to_string()),
                    Err(e) => {
                        warn!("couldn't upload the profile's {field}: {e}");
                        continue;
                    }
                }
            }
        };
        let Ok(value) = ProfileFieldValue::new(field, value) else {
            continue;
        };
        match client.account().set_profile_field(value).await {
            Ok(_) => set += 1,
            Err(e) => warn!("couldn't set the profile's {field}: {e}"),
        }
    }
    Ok(set)
}

/// Puts the settings back: global account data (the old ID swapped for
/// ours) and the push rules made by hand, or turned off. Returns how many
/// pieces were set.
pub async fn import_settings(client: &Client, archive: &AccountArchive) -> Result<u32> {
    use matrix_sdk::ruma::events::GlobalAccountDataEventType;
    let me = client.user_id().ok_or(Error::NotLoggedIn)?.to_string();
    let mut set = 0;
    for (kind, content) in &archive.account_data {
        if !copies(kind) {
            continue;
        }
        let content = swap_id(content.clone(), &archive.user_id, &me);
        let raw = matrix_sdk::ruma::serde::Raw::new(&content)?.cast_unchecked();
        match client
            .account()
            .set_account_data_raw(GlobalAccountDataEventType::from(kind.as_str()), raw)
            .await
        {
            Ok(_) => set += 1,
            Err(e) => warn!("couldn't set {kind}: {e}"),
        }
    }
    if let Some(rules) = archive.account_data.get("m.push_rules") {
        set += import_push_rules(client, &swap_id(rules.clone(), &archive.user_id, &me)).await;
    }
    Ok(set)
}

/// The push rules made by hand, in their order, and the built-in ones that
/// were turned off. Returns how many were set.
async fn import_push_rules(client: &Client, content: &Value) -> u32 {
    use matrix_sdk::ruma::api::client::push::{set_pushrule, set_pushrule_enabled};
    use matrix_sdk::ruma::push::{
        NewConditionalPushRule, NewPatternedPushRule, NewPushRule, NewSimplePushRule, RuleKind,
        Ruleset,
    };

    let Some(ruleset) = content
        .get("global")
        .and_then(|g| serde_json::from_value::<Ruleset>(g.clone()).ok())
    else {
        return 0;
    };
    let mut new_rules: Vec<NewPushRule> = Vec::new();
    let mut off: Vec<(RuleKind, String)> = Vec::new();
    for r in &ruleset.override_ {
        if !r.default {
            new_rules.push(NewPushRule::Override(NewConditionalPushRule::new(
                r.rule_id.clone(),
                r.conditions.clone(),
                r.actions.clone(),
            )));
        }
        if !r.enabled {
            off.push((RuleKind::Override, r.rule_id.clone()));
        }
    }
    for r in &ruleset.content {
        if !r.default {
            new_rules.push(NewPushRule::Content(NewPatternedPushRule::new(
                r.rule_id.clone(),
                r.pattern.clone(),
                r.actions.clone(),
            )));
        }
        if !r.enabled {
            off.push((RuleKind::Content, r.rule_id.clone()));
        }
    }
    for r in &ruleset.room {
        if !r.default {
            new_rules.push(NewPushRule::Room(NewSimplePushRule::new(
                r.rule_id.clone(),
                r.actions.clone(),
            )));
        }
        if !r.enabled {
            off.push((RuleKind::Room, r.rule_id.to_string()));
        }
    }
    for r in &ruleset.sender {
        if !r.default {
            new_rules.push(NewPushRule::Sender(NewSimplePushRule::new(
                r.rule_id.clone(),
                r.actions.clone(),
            )));
        }
        if !r.enabled {
            off.push((RuleKind::Sender, r.rule_id.to_string()));
        }
    }
    for r in &ruleset.underride {
        if !r.default {
            new_rules.push(NewPushRule::Underride(NewConditionalPushRule::new(
                r.rule_id.clone(),
                r.conditions.clone(),
                r.actions.clone(),
            )));
        }
        if !r.enabled {
            off.push((RuleKind::Underride, r.rule_id.clone()));
        }
    }
    let mut set = 0;
    // A rule without a place goes first of its kind, so the last goes in
    // first and the order comes out as it was.
    for rule in new_rules.into_iter().rev() {
        match client.send(set_pushrule::v3::Request::new(rule)).await {
            Ok(_) => set += 1,
            Err(e) => warn!("couldn't set a push rule: {e}"),
        }
    }
    for (kind, id) in off {
        match client
            .send(set_pushrule_enabled::v3::Request::new(kind, id, false))
            .await
        {
            Ok(_) => set += 1,
            Err(e) => warn!("couldn't turn a push rule off: {e}"),
        }
    }
    set
}

/// What became of joining a room again.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum JoinOutcome {
    Joined,
    AlreadyIn,
    /// It takes an invite (or a knock), from someone in it.
    NeedsInvite,
    Failed(String),
}

/// Joins `room` again: by its ID through the servers it had, then by its
/// address, waiting out rate limits. Its account data goes back on once in.
pub async fn import_room(
    client: &Client,
    archive: &AccountArchive,
    room: &ArchivedRoom,
) -> JoinOutcome {
    let Ok(room_id) = RoomId::parse(&room.id) else {
        return JoinOutcome::Failed("not a room ID".into());
    };
    let outcome = if client
        .get_room(&room_id)
        .is_some_and(|r| r.state() == matrix_sdk::RoomState::Joined)
    {
        JoinOutcome::AlreadyIn
    } else {
        let via: Vec<OwnedServerName> = room.via.iter().filter_map(|s| s.parse().ok()).collect();
        let mut targets: Vec<(OwnedRoomOrAliasId, Vec<OwnedServerName>)> =
            vec![(room_id.clone().into(), via)];
        if let Some(alias) = room.alias.as_deref().and_then(|a| a.parse().ok()) {
            targets.push((alias, Vec::new()));
        }
        let mut outcome = JoinOutcome::Failed("couldn't join".into());
        'targets: for (target, via) in targets {
            for _ in 0..4 {
                match client.join_room_by_id_or_alias(&target, &via).await {
                    Ok(_) => {
                        outcome = JoinOutcome::Joined;
                        break 'targets;
                    }
                    Err(e) => match e.client_api_error_kind() {
                        Some(ErrorKind::LimitExceeded(
                            matrix_sdk::ruma::api::error::LimitExceededErrorData {
                                retry_after,
                                ..
                            },
                        )) => {
                            let wait = match retry_after {
                                Some(matrix_sdk::ruma::api::error::RetryAfter::Delay(d)) => *d,
                                _ => std::time::Duration::from_secs(2),
                            };
                            tokio::time::sleep(wait.min(std::time::Duration::from_secs(30))).await;
                        }
                        Some(ErrorKind::Forbidden) => {
                            outcome = JoinOutcome::NeedsInvite;
                            break;
                        }
                        _ => {
                            if outcome != JoinOutcome::NeedsInvite {
                                outcome = JoinOutcome::Failed(e.to_string());
                            }
                            break;
                        }
                    },
                }
            }
        }
        outcome
    };
    if matches!(outcome, JoinOutcome::Joined | JoinOutcome::AlreadyIn) {
        put_room_data(client, archive, &room_id, room).await;
    }
    outcome
}

async fn put_room_data(
    client: &Client,
    archive: &AccountArchive,
    room_id: &RoomId,
    room: &ArchivedRoom,
) {
    use matrix_sdk::ruma::api::client::config::set_room_account_data;
    let Some(me) = client.user_id().map(ToOwned::to_owned) else {
        return;
    };
    for (kind, content) in &room.account_data {
        if !copies(kind) {
            continue;
        }
        let content = swap_id(content.clone(), &archive.user_id, me.as_str());
        let Ok(raw) = matrix_sdk::ruma::serde::Raw::new(&content) else {
            continue;
        };
        let request = set_room_account_data::v3::Request::new_raw(
            me.clone(),
            room_id.to_owned(),
            kind.as_str().into(),
            raw.cast_unchecked(),
        );
        if let Err(e) = client.send(request).await {
            warn!("couldn't set {kind} in {room_id}: {e}");
        }
    }
    if room.kind == RoomKind::Direct {
        let targets: Vec<OwnedUserId> =
            room.dm_with.iter().filter_map(|u| u.parse().ok()).collect();
        if let Err(e) = client.account().mark_as_dm(room_id, &targets).await {
            warn!("couldn't mark {room_id} as a direct message: {e}");
        }
    }
}

/// Brings in the message keys. Returns how many were new, of how many.
pub async fn import_keys(
    client: &Client,
    data_dir: &Path,
    archive: &AccountArchive,
    passphrase: &str,
) -> Result<(u64, u64)> {
    let Some(keys) = &archive.room_keys else {
        return Ok((0, 0));
    };
    let path = keys_path(data_dir);
    std::fs::write(&path, keys)?;
    let result = client
        .encryption()
        .import_room_keys(path.clone(), passphrase)
        .await;
    let _ = std::fs::remove_file(&path);
    let result =
        result.map_err(|e| Error::Invalid(format!("couldn't bring in the message keys: {e}")))?;
    Ok((result.imported_count as u64, result.total_count as u64))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn archive() -> AccountArchive {
        AccountArchive {
            user_id: "@sam:old.example".into(),
            exported_at_ms: 1,
            profile: BTreeMap::from([("displayname".into(), ProfileValue::Value("Sam".into()))]),
            account_data: BTreeMap::from([(
                "m.ignored_user_list".into(),
                serde_json::json!({"ignored_users": {}}),
            )]),
            rooms: vec![ArchivedRoom {
                id: "!a:old.example".into(),
                name: Some("Nerd Haven".into()),
                alias: None,
                kind: RoomKind::Server,
                dm_with: vec![],
                via: vec!["old.example".into()],
                account_data: BTreeMap::new(),
            }],
            room_keys: None,
            identity_key: None,
            history: Vec::new(),
        }
    }

    #[test]
    fn sealed_opens_with_its_passphrase_only() {
        let bytes = seal(&archive(), "correct horse").unwrap();
        let text = String::from_utf8(bytes.clone()).unwrap();
        assert!(!text.contains("Nerd Haven"), "the archive is locked");
        let opened = open(&bytes, "correct horse").unwrap();
        assert_eq!(opened.rooms[0].name.as_deref(), Some("Nerd Haven"));
        assert!(
            matches!(open(&bytes, "wrong").unwrap_err(), Error::Invalid(m) if m.contains("passphrase"))
        );
        assert!(matches!(open(b"{}", "x").unwrap_err(), Error::Invalid(m) if m.contains("isn't")));
    }

    #[test]
    fn the_old_id_becomes_the_new() {
        let content = serde_json::json!({
            "@sam:old.example": ["!dm:x"],
            "nested": {"who": "@sam:old.example", "others": ["@sam:old.example.org"]},
        });
        let swapped = swap_id(content, "@sam:old.example", "@sam:new.example");
        assert_eq!(
            swapped,
            serde_json::json!({
                "@sam:new.example": ["!dm:x"],
                "nested": {"who": "@sam:new.example", "others": ["@sam:old.example.org"]},
            })
        );
    }

    #[test]
    fn secrets_and_device_settings_stay_behind() {
        for kind in [
            "m.secret_storage.key.abc",
            "m.secret_storage.default_key",
            "m.cross_signing.master",
            "m.megolm_backup.v1",
            "org.matrix.msc3890.local_notification_settings.DEVICE",
            "m.push_rules",
            "m.direct",
        ] {
            assert!(!copies(kind), "{kind}");
        }
        for kind in [
            "m.ignored_user_list",
            "com.miscord.server_folders",
            "im.ponies.user_emotes",
            "m.tag",
        ] {
            assert!(copies(kind), "{kind}");
        }
    }
}
