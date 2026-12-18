//! Server insights, as Discord's: for those who look after a server, how
//! many joined and left, how many talk, and which channels and hours are
//! busiest. Counts only, from the history we can read: the server's own
//! membership and its channels' messages over the last [`DAYS`] days. No
//! one's homeserver admin is needed, and nothing leaves the device.

use std::collections::{HashMap, HashSet};

use matrix_sdk::Room;
use matrix_sdk::room::MessagesOptions;
use serde::Serialize;
use serde_json::Value;

/// How far back insights look.
pub const DAYS: u32 = 30;

/// The most events read from one room, so a busy server stays quick: past
/// it, the counts say they're partial.
const MOST_PER_ROOM: usize = 3000;

const DAY_MS: u64 = 24 * 60 * 60 * 1000;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Default)]
pub struct ChannelActivity {
    pub room_id: String,
    pub name: String,
    pub messages: u32,
    /// Different people who wrote.
    pub talkers: u32,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Default)]
pub struct Insights {
    /// Each day's count, oldest first, the last being today's.
    pub joins: Vec<u32>,
    pub leaves: Vec<u32>,
    pub messages: Vec<u32>,
    /// Messages by hour of the day, where we are (0 is midnight).
    pub by_hour: Vec<u32>,
    /// Busiest first.
    pub channels: Vec<ChannelActivity>,
    pub members: u32,
    /// Different people who wrote in the last week and the last 30 days.
    pub talkers_week: u32,
    pub talkers_month: u32,
    /// A room had more history than was read, so counts are low.
    pub partial: bool,
}

/// A membership change: who, joining or leaving, when.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Membership {
    pub user: String,
    pub joined: bool,
    pub at_ms: u64,
}

/// The join or leave a raw member event is, if it's either: a profile
/// change while staying in isn't one, nor is an invite.
pub fn membership_of(event: &Value) -> Option<Membership> {
    if event["type"] != "m.room.member" {
        return None;
    }
    let now = event["content"]["membership"].as_str()?;
    let before = event["unsigned"]["prev_content"]["membership"]
        .as_str()
        .unwrap_or("leave");
    let joined = match (before, now) {
        ("join", "join") => return None,
        (_, "join") => true,
        ("join", "leave" | "ban") => false,
        _ => return None,
    };
    Some(Membership {
        user: event["state_key"].as_str()?.to_owned(),
        joined,
        at_ms: event["origin_server_ts"].as_u64()?,
    })
}

/// A message: who and when.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Said {
    pub room: String,
    pub sender: String,
    pub at_ms: u64,
}

/// Counts over the [`DAYS`] days up to `now_ms`, hours in a time zone
/// `offset_minutes` east of UTC.
pub fn count(
    memberships: &[Membership],
    said: &[Said],
    names: &HashMap<String, String>,
    members: u32,
    now_ms: u64,
    offset_minutes: i32,
) -> Insights {
    let days = DAYS as usize;
    // Days end at our midnight, as the hours are ours.
    let shift = i64::from(offset_minutes) * 60_000;
    let local = |ms: u64| (ms as i64 + shift).max(0) as u64;
    let today = local(now_ms) / DAY_MS;
    let day_of = |ms: u64| {
        let day = local(ms) / DAY_MS;
        (day <= today && today - day < days as u64).then(|| days - 1 - (today - day) as usize)
    };
    let mut insights = Insights {
        joins: vec![0; days],
        leaves: vec![0; days],
        messages: vec![0; days],
        by_hour: vec![0; 24],
        members,
        ..Insights::default()
    };
    for m in memberships {
        if let Some(d) = day_of(m.at_ms) {
            if m.joined {
                insights.joins[d] += 1;
            } else {
                insights.leaves[d] += 1;
            }
        }
    }
    let mut week = HashSet::new();
    let mut month = HashSet::new();
    let mut per_room: HashMap<&str, (u32, HashSet<&str>)> = HashMap::new();
    for s in said {
        let Some(d) = day_of(s.at_ms) else { continue };
        insights.messages[d] += 1;
        insights.by_hour[((local(s.at_ms) % DAY_MS) / 3_600_000) as usize] += 1;
        month.insert(s.sender.as_str());
        if d >= days - 7 {
            week.insert(s.sender.as_str());
        }
        let room = per_room.entry(s.room.as_str()).or_default();
        room.0 += 1;
        room.1.insert(s.sender.as_str());
    }
    insights.talkers_week = week.len() as u32;
    insights.talkers_month = month.len() as u32;
    let mut channels: Vec<ChannelActivity> = per_room
        .into_iter()
        .map(|(room, (messages, talkers))| ChannelActivity {
            room_id: room.to_owned(),
            name: names.get(room).cloned().unwrap_or_else(|| room.to_owned()),
            messages,
            talkers: talkers.len() as u32,
        })
        .collect();
    channels.sort_by(|a, b| b.messages.cmp(&a.messages).then_with(|| a.name.cmp(&b.name)));
    insights.channels = channels;
    insights
}

/// The events of `types` in `room` since `since_ms`, newest first, and
/// whether there were more than we read.
async fn history(room: &Room, types: &[&str], since_ms: u64) -> (Vec<Value>, bool) {
    let mut events = Vec::new();
    let mut from: Option<String> = None;
    loop {
        let mut options = MessagesOptions::backward().from(from.as_deref());
        options.limit = 500u32.into();
        options.filter.types = Some(types.iter().map(|t| (*t).to_owned()).collect());
        let Ok(page) = room.messages(options).await else {
            return (events, false);
        };
        let mut older = false;
        for e in &page.chunk {
            let Ok(json) = serde_json::from_str::<Value>(e.raw().json().get()) else {
                continue;
            };
            if json["origin_server_ts"].as_u64().is_some_and(|t| t < since_ms) {
                older = true;
                break;
            }
            events.push(json);
        }
        if older || page.end.is_none() || page.chunk.is_empty() {
            return (events, false);
        }
        if events.len() >= MOST_PER_ROOM {
            return (events, true);
        }
        from = page.end;
    }
}

/// `server`'s insights, from its own membership and `channels`' messages,
/// hours in a time zone `offset_minutes` east of UTC.
pub async fn gather(server: &Room, channels: &[Room], now_ms: u64, offset_minutes: i32) -> Insights {
    let since = now_ms.saturating_sub(u64::from(DAYS) * DAY_MS);
    let (members, partial_members) = history(server, &["m.room.member"], since).await;
    let memberships: Vec<Membership> = members.iter().filter_map(membership_of).collect();
    let reads = channels.iter().map(|room| async move {
        // Encrypted messages count too: only who and when are read.
        let (events, partial) = history(room, &["m.room.message", "m.room.encrypted", "m.sticker"], since).await;
        let said: Vec<Said> = events
            .iter()
            .filter_map(|e| {
                Some(Said {
                    room: room.room_id().to_string(),
                    sender: e["sender"].as_str()?.to_owned(),
                    at_ms: e["origin_server_ts"].as_u64()?,
                })
            })
            .collect();
        let name = room
            .cached_display_name()
            .map(|n| n.to_string())
            .unwrap_or_else(|| room.room_id().to_string());
        (said, partial, (room.room_id().to_string(), name))
    });
    let mut said = Vec::new();
    let mut names = HashMap::new();
    let mut partial = partial_members;
    for (s, p, (id, name)) in futures_util::future::join_all(reads).await {
        said.extend(s);
        partial |= p;
        names.insert(id, name);
    }
    let joined = server.joined_members_count() as u32;
    let mut insights = count(&memberships, &said, &names, joined, now_ms, offset_minutes);
    insights.partial = partial;
    insights
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    const NOW: u64 = 1_797_000_000_000;

    #[test]
    fn joins_and_leaves_are_told_from_profile_changes() {
        let member = |now: &str, before: Option<&str>| {
            let mut e = json!({"type": "m.room.member", "state_key": "@a:x", "origin_server_ts": 1,
                               "content": {"membership": now}});
            if let Some(b) = before {
                e["unsigned"] = json!({"prev_content": {"membership": b}});
            }
            membership_of(&e).map(|m| m.joined)
        };
        assert_eq!(member("join", None), Some(true));
        assert_eq!(member("join", Some("invite")), Some(true));
        assert_eq!(member("join", Some("join")), None, "a new nickname");
        assert_eq!(member("leave", Some("join")), Some(false));
        assert_eq!(member("ban", Some("join")), Some(false));
        assert_eq!(member("invite", None), None);
        assert_eq!(member("leave", Some("invite")), None, "an invite turned down");
    }

    #[test]
    fn counts_fall_on_our_days_and_hours() {
        let hour = 3_600_000;
        // NOW is 14:40 UTC; an hour east, it's 15:40 there.
        let said = |room: &str, who: &str, ago: u64| Said {
            room: room.into(),
            sender: who.into(),
            at_ms: NOW - ago,
        };
        let messages = [
            said("!a", "@x", hour),
            said("!a", "@y", 2 * hour),
            said("!b", "@x", 10 * DAY_MS),
            said("!a", "@z", 40 * DAY_MS),
        ];
        let joins = [
            Membership {
                user: "@x".into(),
                joined: true,
                at_ms: NOW - hour,
            },
            Membership {
                user: "@y".into(),
                joined: false,
                at_ms: NOW - 3 * DAY_MS,
            },
        ];
        let names = HashMap::from([("!a".to_owned(), "general".to_owned())]);
        let i = count(&joins, &messages, &names, 12, NOW, 60);
        assert_eq!(i.messages.iter().sum::<u32>(), 3, "40 days ago is too long ago");
        assert_eq!(i.messages[29], 2);
        assert_eq!(i.messages[19], 1);
        assert_eq!((i.joins[29], i.leaves[26]), (1, 1));
        assert_eq!(i.by_hour[14], 1);
        assert_eq!(i.by_hour[13], 1);
        assert_eq!((i.talkers_week, i.talkers_month, i.members), (2, 2, 12));
        assert_eq!(
            i.channels
                .iter()
                .map(|c| (c.name.as_str(), c.messages, c.talkers))
                .collect::<Vec<_>>(),
            [("general", 2, 2), ("!b", 1, 1)]
        );
    }
}
