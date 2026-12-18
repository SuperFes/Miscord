//! Looking for group: a post with a game, how many players and maybe a
//! time, that people join until it's full.
//!
//! The post is an `m.room.message` whose body says it in words, so other
//! apps show it, and whose [`FIELD`] has the game, the slots and the time.
//! No MSC has these. Joining or leaving is a [`JOIN`] event referencing it
//! (`m.reference`, as a poll's answers and a checklist's ticks do) with
//! `{"in": true}` or `false`; each person's latest word stands. Whoever
//! posted is always in. Seats go in the order people joined; whoever joins
//! a full group waits, and moves up when someone leaves.

use std::collections::HashMap;

use matrix_sdk::Room;
use matrix_sdk::ruma::OwnedEventId;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use crate::session::{Error, Result};

/// In a post's content: `{"game", "slots", "at_ms"?, "note"?}`.
pub const FIELD: &str = "com.miscord.lfg";

/// Joining (`"in": true`) or leaving, referencing the post.
pub const JOIN: &str = "com.miscord.lfg.join";

pub const MIN_SLOTS: u32 = 2;
pub const MAX_SLOTS: u32 = 50;
pub const MAX_GAME_CHARS: usize = 100;
pub const MAX_NOTE_CHARS: usize = 300;

/// How long after its time a group is over; one without a time is over a
/// day after it was posted.
pub const LASTS_AFTER_MS: u64 = 2 * 60 * 60 * 1000;
pub const LASTS_UNTIMED_MS: u64 = 24 * 60 * 60 * 1000;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Group {
    pub game: String,
    /// Players wanted, whoever posted included.
    pub slots: u32,
    /// When it starts, if a time was given (milliseconds since the epoch).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub at_ms: Option<u64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub note: Option<String>,
}

/// Who's in a group and who's waiting, in the order they joined.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize)]
pub struct Roster {
    /// Whoever posted first, then who joined, up to the slots.
    pub players: Vec<String>,
    /// Who joined once it was full.
    pub waiting: Vec<String>,
}

/// The group a message's content is, tidied; `None` if it's none.
pub fn of(content: &Value) -> Option<Group> {
    let mut group: Group = serde_json::from_value(content.get(FIELD)?.clone()).ok()?;
    group.game = group.game.trim().chars().take(MAX_GAME_CHARS).collect();
    group.slots = group.slots.clamp(MIN_SLOTS, MAX_SLOTS);
    group.note = group
        .note
        .map(|n| n.trim().chars().take(MAX_NOTE_CHARS).collect::<String>())
        .filter(|n| !n.is_empty());
    (!group.game.is_empty()).then_some(group)
}

/// When `group`, posted at `posted_ms`, is over.
pub fn ends_ms(group: &Group, posted_ms: u64) -> u64 {
    match group.at_ms {
        Some(at) => at + LASTS_AFTER_MS,
        None => posted_ms + LASTS_UNTIMED_MS,
    }
}

/// A new post's message content. `at_ms` is said in the body in UTC, as
/// other apps can't show it in each reader's own time.
pub fn content(game: &str, slots: u32, at_ms: Option<u64>, note: Option<&str>) -> Result<Value> {
    let game: String = game.trim().chars().take(MAX_GAME_CHARS).collect();
    if game.is_empty() {
        return Err(Error::Invalid("Say which game.".into()));
    }
    if !(MIN_SLOTS..=MAX_SLOTS).contains(&slots) {
        return Err(Error::Invalid(format!(
            "A group has {MIN_SLOTS} to {MAX_SLOTS} players."
        )));
    }
    let note = note
        .map(|n| n.trim().chars().take(MAX_NOTE_CHARS).collect::<String>())
        .filter(|n| !n.is_empty());
    let mut markdown = format!(
        "🎮 **Looking for group: {}** ({slots} players",
        crate::forum::escape(&game)
    );
    if let Some(at) = at_ms {
        let when = i64::try_from(at)
            .ok()
            .and_then(|ms| jiff::Timestamp::from_millisecond(ms).ok())
            .ok_or_else(|| Error::Invalid("That time isn't one.".into()))?;
        markdown.push_str(&format!(", {}", when.strftime("%a %-d %b %H:%M UTC")));
    }
    markdown.push(')');
    if let Some(note) = &note {
        markdown.push_str(&format!("\n\n{}", crate::forum::escape(note)));
    }
    use matrix_sdk::ruma::events::room::message::{MessageType, RoomMessageEventContent};
    let (text, mentions) = crate::compose::Draft::from(markdown.as_str()).content();
    let message = RoomMessageEventContent::new(MessageType::Text(text)).add_mentions(mentions);
    let mut content = serde_json::to_value(&message)?;
    content[FIELD] = serde_json::to_value(Group {
        game,
        slots,
        at_ms,
        note,
    })?;
    Ok(content)
}

/// Joining's (`in`) or leaving's content, for the post `event_id`.
pub fn join_content(event_id: &str, join: bool) -> Value {
    json!({
        "m.relates_to": { "rel_type": "m.reference", "event_id": event_id },
        "in": join,
    })
}

/// Who's in after `events` (raw joins, any order): `sender` posted it; of
/// everyone else, each one's latest word stands, and those in take seats
/// in the order of the word that put them in.
pub fn roster(group: &Group, sender: &str, events: &[Value]) -> Roster {
    let mut latest: HashMap<&str, (u64, bool)> = HashMap::new();
    for event in events {
        if event["type"] != JOIN {
            continue;
        }
        let (Some(by), Some(at), Some(join)) = (
            event["sender"].as_str(),
            event["origin_server_ts"].as_u64(),
            event["content"]["in"].as_bool(),
        ) else {
            continue;
        };
        if by == sender {
            continue;
        }
        if latest.get(by).is_none_or(|(t, _)| *t <= at) {
            latest.insert(by, (at, join));
        }
    }
    let mut joined: Vec<(u64, &str)> = latest
        .into_iter()
        .filter(|(_, (_, join))| *join)
        .map(|(by, (at, _))| (at, by))
        .collect();
    joined.sort();
    let mut roster = Roster {
        players: vec![sender.to_owned()],
        waiting: Vec::new(),
    };
    for (_, by) in joined {
        if roster.players.len() < group.slots as usize {
            roster.players.push(by.to_owned());
        } else {
            roster.waiting.push(by.to_owned());
        }
    }
    roster
}

/// The post `event_id` is, with its sender and when it was sent: its
/// latest edit's, if it's been edited.
pub(crate) async fn load(room: &Room, event_id: &OwnedEventId) -> Result<(Group, String, u64)> {
    use matrix_sdk::ruma::events::relation::RelationType;
    let (event, edits) = room
        .load_or_fetch_event_with_relations(event_id, Some(vec![RelationType::Replacement]), None)
        .await?;
    let json: Value = serde_json::from_str(event.raw().json().get())?;
    let sender = json["sender"].as_str().unwrap_or_default().to_owned();
    let posted = json["origin_server_ts"].as_u64().unwrap_or_default();
    let newest = edits
        .iter()
        .filter_map(|e| serde_json::from_str::<Value>(e.raw().json().get()).ok())
        .filter(|e| e["sender"] == sender.as_str())
        .max_by_key(|e| e["origin_server_ts"].as_u64())
        .map(|mut e| e["content"]["m.new_content"].take());
    let group = newest
        .as_ref()
        .and_then(of)
        .or_else(|| of(&json["content"]))
        .ok_or_else(|| Error::Invalid("That message isn't looking for a group.".into()))?;
    Ok((group, sender, posted))
}

/// Who's in the group `event_id`.
pub async fn roster_of(room: &Room, event_id: &str) -> Result<Roster> {
    let event_id = OwnedEventId::try_from(event_id)?;
    let (group, sender, _) = load(room, &event_id).await?;
    Ok(roster(
        &group,
        &sender,
        &crate::checklists::references(room, &event_id).await?,
    ))
}

/// Joins (`join`) or leaves the group `event_id`, while it isn't over.
pub async fn join(room: &Room, event_id: &str, join: bool) -> Result<()> {
    let id = OwnedEventId::try_from(event_id)?;
    let (group, sender, posted) = load(room, &id).await?;
    if sender == room.own_user_id().as_str() {
        return Err(Error::Invalid("You posted this group, so you're in it.".into()));
    }
    if ends_ms(&group, posted) < crate::calls::now_ms() {
        return Err(Error::Invalid("This group is over.".into()));
    }
    room.send_raw(JOIN, join_content(event_id, join))
        .await
        .map_err(|e| Error::Timeline(e.to_string()))?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn join_event(by: &str, at: u64, join: bool) -> Value {
        json!({"type": JOIN, "sender": by, "origin_server_ts": at,
               "content": {"m.relates_to": {"rel_type": "m.reference", "event_id": "$lfg"}, "in": join}})
    }

    #[test]
    fn a_post_says_itself_and_comes_back() {
        let at = 1_798_000_000_000; // 2026-12-23T04:26:40Z
        let content = content(" Helldivers 2 ", 4, Some(at), Some(" Bring *mics* ")).unwrap();
        assert_eq!(
            content["body"],
            "🎮 **Looking for group: Helldivers 2** (4 players, Wed 23 Dec 04:26 UTC)\n\nBring \\*mics\\*"
        );
        let group = of(&content).unwrap();
        assert_eq!(
            group,
            Group {
                game: "Helldivers 2".into(),
                slots: 4,
                at_ms: Some(at),
                note: Some("Bring *mics*".into()),
            }
        );
        let untimed = super::content("Chess", 2, None, Some("  ")).unwrap();
        assert_eq!(untimed["body"], "🎮 **Looking for group: Chess** (2 players)");
        assert_eq!(of(&untimed).unwrap().note, None);
        assert!(super::content(" ", 4, None, None).is_err());
        assert!(super::content("x", 1, None, None).is_err());
        assert!(super::content("x", 51, None, None).is_err());
        assert!(of(&json!({"body": "hi"})).is_none());
    }

    #[test]
    fn seats_go_in_the_order_people_joined() {
        let group = Group {
            game: "g".into(),
            slots: 3,
            at_ms: None,
            note: None,
        };
        let events = [
            join_event("@c:x", 30, true),
            join_event("@a:x", 10, true),
            join_event("@b:x", 20, true),
            join_event("@d:x", 40, true),
            // The poster joining changes nothing.
            join_event("@me:x", 5, true),
            json!({"type": "m.reaction", "sender": "@e:x", "origin_server_ts": 50}),
        ];
        let full = roster(&group, "@me:x", &events);
        assert_eq!(full.players, ["@me:x", "@a:x", "@b:x"]);
        assert_eq!(full.waiting, ["@c:x", "@d:x"]);

        // a leaves: c moves up. b leaves and comes back: to the end.
        let mut later = events.to_vec();
        later.push(join_event("@a:x", 60, false));
        later.push(join_event("@b:x", 70, false));
        later.push(join_event("@b:x", 80, true));
        let after = roster(&group, "@me:x", &later);
        assert_eq!(after.players, ["@me:x", "@c:x", "@d:x"]);
        assert_eq!(after.waiting, ["@b:x"]);
    }

    #[test]
    fn a_group_is_over_after_its_time_or_a_day() {
        let mut group = Group {
            game: "g".into(),
            slots: 2,
            at_ms: Some(1_000),
            note: None,
        };
        assert_eq!(ends_ms(&group, 0), 1_000 + LASTS_AFTER_MS);
        group.at_ms = None;
        assert_eq!(ends_ms(&group, 500), 500 + LASTS_UNTIMED_MS);
    }
}
