//! A server's audit log: who kicked, banned, deleted others' messages and
//! changed roles, pins and settings, across the server and every channel
//! we're in, newest first. Matrix keeps all of it in each room's history;
//! this gathers it in one place, as Discord's audit log does.

use matrix_sdk::Room;
use matrix_sdk::room::MessagesOptions;
use matrix_sdk::ruma::{OwnedEventId, OwnedUserId, UserId};
use serde_json::Value;
use tracing::warn;

/// How far back to look in each room, in events of the kinds below.
const PER_ROOM: u32 = 100;

/// Most entries listed.
const MOST: usize = 200;

/// Most deleted messages to look up per room, to see whose they were.
const LOOKUPS: usize = 50;

/// The events an audit log is made of.
const TYPES: [&str; 13] = [
    "m.room.member",
    "m.room.redaction",
    "m.room.power_levels",
    "m.room.name",
    "m.room.topic",
    "m.room.avatar",
    "m.room.join_rules",
    "m.room.pinned_events",
    "m.room.canonical_alias",
    "m.space.child",
    "com.miscord.roles",
    "com.miscord.server",
    "com.miscord.overrides",
];

/// What kind of thing was done, for its icon.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AuditAction {
    Kick,
    Ban,
    Unban,
    Timeout,
    DeleteMessage,
    Pin,
    Roles,
    Channels,
    Settings,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AuditEntry {
    pub timestamp_ms: u64,
    /// Who did it.
    pub actor: String,
    pub actor_name: Option<String>,
    pub action: AuditAction,
    /// What they did, after their name: "kicked Alex", "pinned a message".
    pub text: String,
    /// The server, category or channel it happened in.
    pub room_id: String,
    pub reason: Option<String>,
}

/// The audit log of `rooms`: a server's space, categories and channels.
pub async fn log(rooms: &[Room]) -> Vec<AuditEntry> {
    let mut entries: Vec<AuditEntry> =
        futures_util::future::join_all(rooms.iter().map(room_log)).await.into_iter().flatten().collect();
    // A server's settings change in each of its rooms at once (roles go
    // into every channel's power levels): one entry for each is enough.
    entries.sort_by_key(|e| std::cmp::Reverse(e.timestamp_ms));
    entries.dedup_by(|b, a| {
        a.actor == b.actor && a.text == b.text && a.timestamp_ms.abs_diff(b.timestamp_ms) < 60_000 && {
            matches!(a.action, AuditAction::Roles | AuditAction::Kick | AuditAction::Ban | AuditAction::Unban)
        }
    });
    entries.truncate(MOST);
    entries
}

async fn room_log(room: &Room) -> Vec<AuditEntry> {
    let mut options = MessagesOptions::backward();
    options.limit = PER_ROOM.into();
    options.filter.types = Some(TYPES.iter().map(|t| (*t).to_owned()).collect());
    let page = match room.messages(options).await {
        Ok(page) => page,
        Err(e) => {
            warn!(room_id = %room.room_id(), "couldn't fetch its history for the audit log: {e}");
            return Vec::new();
        }
    };
    let mut entries = Vec::new();
    let mut lookups = 0;
    for event in &page.chunk {
        let Ok(json) = serde_json::from_str::<Value>(event.raw().json().get()) else { continue };
        let Some(sender) = json["sender"].as_str().and_then(|s| OwnedUserId::try_from(s).ok()) else { continue };
        let found = match json["type"].as_str() {
            Some("m.room.redaction") if lookups < LOOKUPS => {
                lookups += 1;
                redaction(room, &sender, &json).await
            }
            Some("m.room.member") => member(room, &sender, &json).await,
            Some("com.miscord.roles") => match timeout(room, &json).await {
                Some(found) => Some(found),
                None => setting(room, "com.miscord.roles", &json).await,
            },
            Some(other) => setting(room, other, &json).await,
            None => None,
        };
        let Some((action, text)) = found else { continue };
        // A timeout's reason is kept with it.
        let reason = match action {
            AuditAction::Timeout => timed_out(&json["content"])
                .into_iter()
                .chain(timed_out(&json["unsigned"]["prev_content"]))
                .find_map(|(_, t)| t["reason"].as_str().map(str::to_owned)),
            _ => json["content"]["reason"].as_str().map(str::to_owned),
        };
        entries.push(AuditEntry {
            timestamp_ms: json["origin_server_ts"].as_u64().unwrap_or_default(),
            actor: sender.to_string(),
            actor_name: name(room, &sender).await,
            action,
            text,
            room_id: room.room_id().to_string(),
            reason: reason.filter(|r| !r.trim().is_empty()),
        });
    }
    entries
}

async fn name(room: &Room, user: &UserId) -> Option<String> {
    room.get_member_no_sync(user).await.ok().flatten().and_then(|m| m.display_name().map(str::to_owned))
}

async fn name_or_id(room: &Room, user: &str) -> String {
    match UserId::parse(user) {
        Ok(id) => name(room, &id).await.unwrap_or_else(|| user.to_owned()),
        Err(_) => user.to_owned(),
    }
}

/// A moderator deleting someone else's message; people deleting their own
/// aren't worth listing.
async fn redaction(room: &Room, sender: &UserId, json: &Value) -> Option<(AuditAction, String)> {
    let target = json["content"]["redacts"].as_str().or_else(|| json["redacts"].as_str())?;
    let target = OwnedEventId::try_from(target).ok()?;
    let original = room.load_or_fetch_event(&target, None).await.ok()?;
    let original: Value = serde_json::from_str(original.raw().json().get()).ok()?;
    let author = original["sender"].as_str()?;
    if author == sender.as_str() {
        return None;
    }
    Some((AuditAction::DeleteMessage, format!("deleted a message by {}", name_or_id(room, author).await)))
}

/// Kicks, bans and unbans: someone changing another's membership.
async fn member(room: &Room, sender: &UserId, json: &Value) -> Option<(AuditAction, String)> {
    let target = json["state_key"].as_str()?;
    if target == sender.as_str() {
        return None;
    }
    let now = json["content"]["membership"].as_str()?;
    let before = json["unsigned"]["prev_content"]["membership"].as_str().unwrap_or("leave");
    let (action, verb) = match (before, now) {
        (_, "ban") => (AuditAction::Ban, "banned"),
        ("ban", "leave") => (AuditAction::Unban, "unbanned"),
        ("join" | "knock", "leave") => (AuditAction::Kick, "kicked"),
        ("invite", "leave") => (AuditAction::Kick, "took back the invite of"),
        _ => return None,
    };
    Some((action, format!("{verb} {}", name_or_id(room, target).await)))
}

/// The timeouts in a roles event's content, by user.
fn timed_out(content: &Value) -> Vec<(&String, &Value)> {
    content["timeouts"].as_object().map(|t| t.iter().collect()).unwrap_or_default()
}

/// Someone timed out, or a timeout lifted, in a change to the roles.
async fn timeout(room: &Room, json: &Value) -> Option<(AuditAction, String)> {
    let now: Vec<&String> = timed_out(&json["content"]).into_iter().map(|(u, _)| u).collect();
    let before: Vec<&String> = timed_out(&json["unsigned"]["prev_content"]).into_iter().map(|(u, _)| u).collect();
    if let Some(user) = now.iter().find(|u| !before.contains(u)) {
        return Some((AuditAction::Timeout, format!("timed out {}", name_or_id(room, user).await)));
    }
    let user = before.iter().find(|u| !now.contains(u))?;
    Some((AuditAction::Timeout, format!("lifted the timeout of {}", name_or_id(room, user).await)))
}

/// Settings, roles, pins and channels changing.
async fn setting(room: &Room, event_type: &str, json: &Value) -> Option<(AuditAction, String)> {
    let content = &json["content"];
    let prev = &json["unsigned"]["prev_content"];
    let what = match event_type {
        "m.room.power_levels" => (AuditAction::Roles, "changed permissions".to_owned()),
        "com.miscord.roles" => (AuditAction::Roles, "changed the roles".to_owned()),
        "com.miscord.overrides" => (AuditAction::Roles, "changed a channel's permissions".to_owned()),
        "m.room.name" => match content["name"].as_str() {
            Some(n) if !n.is_empty() => (AuditAction::Settings, format!("renamed it {n}")),
            _ => (AuditAction::Settings, "removed the name".to_owned()),
        },
        "m.room.topic" => (AuditAction::Settings, "changed the topic".to_owned()),
        "m.room.avatar" => (AuditAction::Settings, "changed the icon".to_owned()),
        "m.room.join_rules" => (AuditAction::Settings, "changed who can join".to_owned()),
        "m.room.canonical_alias" => (AuditAction::Settings, "changed the address".to_owned()),
        "com.miscord.server" => (AuditAction::Settings, "changed the server's look".to_owned()),
        "m.room.pinned_events" => {
            let count = |v: &Value| v["pinned"].as_array().map_or(0, Vec::len);
            match count(content).cmp(&count(prev)) {
                std::cmp::Ordering::Greater => (AuditAction::Pin, "pinned a message".to_owned()),
                std::cmp::Ordering::Less => (AuditAction::Pin, "unpinned a message".to_owned()),
                std::cmp::Ordering::Equal => return None,
            }
        }
        "m.space.child" => {
            let child = json["state_key"].as_str()?;
            let named = match room.client().get_room(&matrix_sdk::ruma::OwnedRoomId::try_from(child).ok()?) {
                Some(r) => r.name().unwrap_or_else(|| "a channel".into()),
                None => "a channel".into(),
            };
            // Moving a channel takes it out of one category and adds it to
            // another; ordering it changes nothing worth listing.
            let added = content["via"].as_array().is_some_and(|v| !v.is_empty());
            let was = prev["via"].as_array().is_some_and(|v| !v.is_empty());
            match (was, added) {
                (false, true) => (AuditAction::Channels, format!("added {named}")),
                (true, false) => (AuditAction::Channels, format!("removed {named}")),
                _ => return None,
            }
        }
        _ => return None,
    };
    Some(what)
}
