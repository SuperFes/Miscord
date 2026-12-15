//! Lockdown during a raid: one switch in a server's settings that stops
//! anyone new getting in and holds back those who just did, until it's
//! turned off or a chosen time.
//!
//! - Joining: the server's join rule becomes invite only, so its link and
//!   knocking stop working (members still reach its channels).
//! - Inviting: only moderators may, for now.
//! - Newcomers who joined shortly before it can't post: Miscord keeps them
//!   from it, and the AutoMod bot deletes what they post anyway.
//!
//! What it changed is kept in [`LOCKDOWN`], so ending it puts back what was
//! there, unless someone has changed it since. Matrix has nothing of the
//! kind, hence a Miscord state event.

use matrix_sdk::Room;
use matrix_sdk::ruma::events::StateEventType;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use crate::automod::stored;
use crate::session::{Error, Result};

pub const LOCKDOWN: &str = "com.miscord.lockdown";

/// The power level invites need during a lockdown: a moderator's.
pub const INVITE_LEVEL: i64 = 50;

/// The longest a newcomer may have been in the server to be held back.
pub const NEWCOMERS_MOST_MINUTES: u32 = 7 * 24 * 60;

/// A server's lockdown, as kept in its state.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Lockdown {
    /// When it began (ms since the epoch).
    pub since: u64,
    /// When it ends by itself; none until turned off.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub until: Option<u64>,
    /// Members who joined less than this many minutes before it began (or
    /// during it) can't post while it lasts; 0 holds nobody back.
    #[serde(default)]
    pub newcomers_minutes: u32,
    /// Who turned it on.
    #[serde(default)]
    pub by: String,
    /// The join rule's content before, to put back.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub join_rules_before: Option<Value>,
    /// The power level inviting needed before, to put back.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub invite_before: Option<i64>,
}

impl Lockdown {
    /// Still on at `now`.
    pub fn on(&self, now: u64) -> bool {
        self.until.is_none_or(|until| now < until)
    }

    /// Whether a member who joined at `joined` (ms) is held back at `now`:
    /// until when, or `u64::MAX` until it's turned off.
    pub fn holds_back(&self, joined: Option<u64>, now: u64) -> Option<u64> {
        if !self.on(now) || self.newcomers_minutes == 0 {
            return None;
        }
        let from = self.since.saturating_sub(u64::from(self.newcomers_minutes) * 60_000);
        // Not knowing when they joined, they aren't held back: better than
        // holding back long-standing members.
        joined.filter(|&j| j >= from).map(|_| self.until.unwrap_or(u64::MAX))
    }
}

/// The lockdown in a [`LOCKDOWN`] event, if one is kept (it may have run
/// out). Sliding sync doesn't bring it: it's read through
/// [`crate::room_state`].
pub fn from_event(event: &Value) -> Option<Lockdown> {
    let content = &event["content"];
    if content.as_object().is_none_or(|o| o.is_empty()) {
        return None;
    }
    serde_json::from_value(content.clone()).ok()
}

/// When `user` joined `server` (ms), from their membership.
pub async fn joined_at(server: &Room, user: &str) -> Option<u64> {
    let (content, ts) = stored(server, "m.room.member", user).await?;
    (content["membership"] == "join").then_some(ts).flatten()
}

/// Whether we may lock `server` down and lift it: change its join rule,
/// its power levels and the lockdown itself.
pub async fn can_lock(server: &Room) -> bool {
    let me = server.own_user_id();
    server.power_levels().await.is_ok_and(|l| {
        [
            StateEventType::RoomJoinRules,
            StateEventType::RoomPowerLevels,
            StateEventType::from(LOCKDOWN),
        ]
        .into_iter()
        .all(|e| l.user_can_send_state(me, e))
    })
}

/// Locks `server` down until `until` (ms; none for until turned off),
/// holding back members who joined in the last `newcomers_minutes`; `old`
/// is the lockdown it has now. What it keeps is returned, as written.
pub async fn start(
    server: &Room,
    old: Option<Lockdown>,
    until: Option<u64>,
    newcomers_minutes: u32,
    now: u64,
) -> Result<Lockdown> {
    if until.is_some_and(|u| u <= now) {
        return Err(Error::Invalid("Pick a time still to come for it to end.".into()));
    }
    if newcomers_minutes > NEWCOMERS_MOST_MINUTES {
        return Err(Error::Invalid(
            "Newcomers are those who joined in the last week at most.".into(),
        ));
    }
    if !can_lock(server).await {
        return Err(Error::Invalid(
            "Only those who can change the server's access and roles can lock it down.".into(),
        ));
    }
    // Already on: only its end and who's held back change.
    let mut state = Lockdown {
        since: now,
        until,
        newcomers_minutes,
        by: server.own_user_id().to_string(),
        join_rules_before: None,
        invite_before: None,
    };
    if let Some(old) = old.filter(|o| o.on(now)) {
        state.since = old.since;
        state.join_rules_before = old.join_rules_before;
        state.invite_before = old.invite_before;
    } else {
        let (rules, _) = stored(server, "m.room.join_rules", "")
            .await
            .unwrap_or((Value::Null, None));
        if rules["join_rule"] != "invite" {
            server
                .send_state_event_raw("m.room.join_rules", "", json!({"join_rule": "invite"}))
                .await?;
            state.join_rules_before = Some(rules);
        }
        let (mut levels, _) = stored(server, "m.room.power_levels", "")
            .await
            .unwrap_or((Value::Null, None));
        // Unset, the spec's default is 0.
        let invite = levels["invite"].as_i64().unwrap_or(0);
        if invite < INVITE_LEVEL && levels.is_object() {
            levels["invite"] = json!(INVITE_LEVEL);
            server.send_state_event_raw("m.room.power_levels", "", levels).await?;
            state.invite_before = Some(invite);
        }
    }
    server
        .send_state_event_raw(LOCKDOWN, "", serde_json::to_value(&state)?)
        .await?;
    Ok(state)
}

/// Lifts `server`'s lockdown `state`, putting back the join rule and who
/// may invite as they were, unless they've been changed since.
pub async fn end(server: &Room, state: Lockdown) -> Result<()> {
    if let Some(before) = state.join_rules_before {
        let (now, _) = stored(server, "m.room.join_rules", "")
            .await
            .unwrap_or((Value::Null, None));
        if now["join_rule"] == "invite" && before.is_object() {
            server.send_state_event_raw("m.room.join_rules", "", before).await?;
        }
    }
    if let Some(before) = state.invite_before {
        let (mut levels, _) = stored(server, "m.room.power_levels", "")
            .await
            .unwrap_or((Value::Null, None));
        if levels["invite"].as_i64() == Some(INVITE_LEVEL) && levels.is_object() {
            match before {
                0 => {
                    levels.as_object_mut().map(|o| o.remove("invite"));
                }
                level => levels["invite"] = json!(level),
            }
            server.send_state_event_raw("m.room.power_levels", "", levels).await?;
        }
    }
    server.send_state_event_raw(LOCKDOWN, "", json!({})).await?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn at(since: u64, until: Option<u64>, newcomers_minutes: u32) -> Lockdown {
        Lockdown {
            since,
            until,
            newcomers_minutes,
            by: String::new(),
            join_rules_before: None,
            invite_before: None,
        }
    }

    #[test]
    fn newcomers_are_held_back_while_it_lasts() {
        let hour = 3_600_000;
        let l = at(10 * hour, Some(12 * hour), 60);
        // Joined half an hour before it began, and during it.
        assert_eq!(l.holds_back(Some(9 * hour + hour / 2), 10 * hour), Some(12 * hour));
        assert_eq!(l.holds_back(Some(11 * hour), 11 * hour), Some(12 * hour));
        // Joined long before, or it's over, or when they joined isn't known.
        assert_eq!(l.holds_back(Some(8 * hour), 10 * hour), None);
        assert_eq!(l.holds_back(Some(11 * hour), 12 * hour), None);
        assert_eq!(l.holds_back(None, 10 * hour), None);
        // Until turned off, or holding nobody back.
        assert_eq!(
            at(10 * hour, None, 60).holds_back(Some(10 * hour), 99 * hour),
            Some(u64::MAX)
        );
        assert_eq!(at(10 * hour, None, 0).holds_back(Some(10 * hour), 10 * hour), None);
    }

    #[test]
    fn reads_what_it_wrote() {
        let mut l = at(5, Some(9), 30);
        l.join_rules_before = Some(json!({"join_rule": "public"}));
        l.invite_before = Some(0);
        let json = serde_json::to_value(&l).unwrap();
        assert_eq!(json["join_rules_before"]["join_rule"], "public");
        assert_eq!(serde_json::from_value::<Lockdown>(json.clone()).unwrap(), l);
        assert_eq!(from_event(&json!({"content": json})), Some(l));
        assert_eq!(from_event(&json!({"content": {}})), None, "lifted");
        let bare: Lockdown = serde_json::from_value(json!({"since": 5})).unwrap();
        assert!(bare.on(u64::MAX - 1));
        assert_eq!(bare.newcomers_minutes, 0);
    }
}
