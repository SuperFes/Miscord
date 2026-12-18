//! What we're playing, shown server by server, when that's chosen.
//!
//! The profile's rich presence (MSC4544) goes to everyone who can look us
//! up, every server at once. Chosen instead, each server shown gets an
//! event of ours in its space room (`com.miscord.activity`, the state key
//! our user ID) saying the same, written by the device that publishes, when
//! it changes and now and then while it lasts, and emptied when it ends or
//! the server's turned off. Members may set theirs in servers made in
//! Miscord; in others an admin turns it on ([`allow`]).
//!
//! The profile then says it's server by server (`com.miscord.activity_where`),
//! so Miscord shows each server only what its own event says. Other apps
//! still read the profile's, which stays only if chosen.

use std::collections::BTreeMap;

use matrix_sdk::{Client, Room};
use matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState;
use matrix_sdk::ruma::events::StateEventType;
use serde_json::{Value, json};

use crate::activity::{Activity, Shown, from_profile, to_rpc};
use crate::room_state::RoomState;

/// Each member's own event in a server's space room.
pub const EVENT: &str = "com.miscord.activity";
/// The profile field saying it's server by server.
pub const WHERE_FIELD: &str = "com.miscord.activity_where";

/// How long a server's event counts for after it's written: long, as each
/// write is an event in the room, so a device put to sleep may be shown
/// playing for up to this long.
pub const LASTS: u64 = 15 * 60 * 1000;
/// Written again when this little of it is left and it's still on.
pub const RENEW_WITHIN: u64 = 5 * 60 * 1000;

/// Our event's content for `shown`, written by `device` at `now`.
pub fn content(shown: &Shown, device: &str, now: u64) -> Value {
    let until = now + LASTS;
    json!({
        "rpc": to_rpc(&Shown { until, ..shown.clone() }),
        "device": device,
        "until": until,
    })
}

/// What an event of ours says, whatever its expiry, to tell whether it
/// changed.
fn same(a: &Value, b: &Value) -> bool {
    let strip = |v: &Value| -> Vec<Value> {
        v["rpc"]
            .as_array()
            .map(|l| {
                l.iter()
                    .map(|e| {
                        let mut e = e.clone();
                        if let Some(m) = e.as_object_mut() {
                            m.remove("expiry");
                        }
                        e
                    })
                    .collect()
            })
            .unwrap_or_default()
    };
    strip(a) == strip(b) && a["device"] == b["device"]
}

/// Whether `content` (ours) says something's on at `now`.
fn live(content: &Value, now: u64) -> bool {
    content["until"].as_u64().is_some_and(|u| u > now) && content["rpc"].as_array().is_some_and(|l| !l.is_empty())
}

/// What to do with our event in one server.
#[derive(Debug, PartialEq)]
pub enum Step {
    Leave,
    Write(Value),
    Empty,
}

/// What our event in a server should become: `want` is what this device
/// would say there (None when nothing's shown there, or it's another
/// device's to say), `current` what it says now, `others_publish` whether
/// another device of ours publishes what's on.
pub fn step(want: Option<Value>, current: Option<&Value>, others_publish: bool, now: u64) -> Step {
    match (want, current) {
        (Some(want), Some(current)) => {
            let left = current["until"].as_u64().unwrap_or(0).saturating_sub(now);
            if same(&want, current) && left > RENEW_WITHIN {
                Step::Leave
            } else {
                Step::Write(want)
            }
        }
        (Some(want), None) => Step::Write(want),
        // Another device of ours is saying what's on: theirs to change.
        (None, _) if others_publish => Step::Leave,
        (None, Some(current)) if live(current, now) => Step::Empty,
        (None, _) => Step::Leave,
    }
}

/// What someone's event in a server says they're playing at `now`, and
/// when that stops counting: nothing when it isn't theirs (set by someone
/// else, who may set any member's), or it's run out.
pub fn read(event: &Value, user_id: &str, now: u64) -> (Vec<Activity>, Option<u64>) {
    let content = &event["content"];
    if event["sender"].as_str() != Some(user_id) || event["state_key"].as_str() != Some(user_id) {
        return (Vec::new(), None);
    }
    let Some(until) = content["until"].as_u64().filter(|u| *u > now) else {
        return (Vec::new(), None);
    };
    let get = |field: &str| (field == crate::activity::RPC_FIELD).then(|| content["rpc"].clone());
    let activity = from_profile(get, now);
    if activity.is_empty() {
        return (activity, None);
    }
    let soonest = crate::activity::profile_until(get, now).map_or(until, |u| u.min(until));
    (activity, Some(soonest))
}

/// Whether a profile's fields say its owner shows their activity server
/// by server.
pub fn by_server(get: impl Fn(&str) -> Option<Value>) -> bool {
    get(WHERE_FIELD).is_some_and(|v| v["by_server"].as_bool() == Some(true))
}

/// `user_id`'s event in `space`: sliding sync doesn't bring it, so it's
/// asked for the first time; see [`crate::room_state`].
pub async fn event_in(state: &RoomState, client: &Client, space: &Room, user_id: &str) -> Option<Value> {
    state.get_now(client, space.room_id().as_str(), EVENT, user_id).await
}

/// What `user_id` shows in `space` at `now`; see [`read`].
pub async fn shown_in(state: &RoomState, client: &Client, space: &Room, user_id: &str, now: u64) -> (Vec<Activity>, Option<u64>) {
    match event_in(state, client, space, user_id).await {
        Some(event) => read(&event, user_id, now),
        None => (Vec::new(), None),
    }
}

/// Whether members may set theirs in `space`: its power levels let
/// everyone send it.
pub async fn allowed(space: &Room) -> bool {
    let Ok(levels) = space.power_levels().await else {
        return false;
    };
    let everyone = levels.users_default;
    let needed = levels
        .events
        .get(&matrix_sdk::ruma::events::TimelineEventType::from(EVENT))
        .copied()
        .unwrap_or(levels.state_default);
    needed <= everyone
}

/// Whether `user` may set theirs in `space` now.
pub async fn may_set(space: &Room, user: &matrix_sdk::ruma::UserId) -> bool {
    space
        .power_levels()
        .await
        .is_ok_and(|levels| levels.user_can_send_state(user, StateEventType::from(EVENT)))
}

/// Lets members set theirs in `space`, or takes that back (then it's for
/// those who may change the server's settings, as unset).
pub async fn allow(space: &Room, on: bool) -> crate::session::Result<()> {
    let Some(RawAnySyncOrStrippedState::Sync(raw)) = space.get_state_event(StateEventType::RoomPowerLevels, "").await?
    else {
        return Ok(());
    };
    let mut event: Value = serde_json::from_str(raw.json().get())?;
    let Value::Object(mut content) = event["content"].take() else {
        return Ok(());
    };
    let everyone = content.get("users_default").cloned().unwrap_or(json!(0));
    let events = content.entry("events").or_insert_with(|| json!({}));
    if let Some(events) = events.as_object_mut() {
        if on {
            events.insert(EVENT.to_owned(), everyone);
        } else {
            events.remove(EVENT);
        }
    }
    space
        .send_state_event_raw("m.room.power_levels", "", Value::Object(content))
        .await?;
    Ok(())
}

/// What this device last wrote in each server, so a write isn't made again
/// before sync brings it back.
#[derive(Default)]
pub struct Written(BTreeMap<String, Value>);

impl Written {
    pub fn get(&self, space: &str) -> Option<&Value> {
        self.0.get(space)
    }

    pub fn put(&mut self, space: &str, content: Value) {
        self.0.insert(space.to_owned(), content);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::activity::Kind;

    fn game(name: &str) -> Shown {
        Shown {
            live: None,
            game: Some(Activity {
                kind: Kind::Game,
                name: name.into(),
                artist: None,
                album: None,
                app: Some("Steam".into()),
                details: None,
                since: Some(1000),
                ends: None,
                picture: None,
                link: None,
                join: None,
            }),
            music: None,
            publisher: Some("DEV".into()),
            until: 0,
        }
    }

    #[test]
    fn written_when_changed_and_renewed_before_it_runs_out() {
        let now = 10_000_000;
        let written = content(&game("Factorio"), "DEV", now);
        assert_eq!(written["until"], now + LASTS);
        assert_eq!(
            step(Some(content(&game("Factorio"), "DEV", now)), None, false, now),
            Step::Write(written.clone())
        );
        // A minute on, the same game: left as it is.
        let later = now + 60_000;
        assert_eq!(
            step(
                Some(content(&game("Factorio"), "DEV", later)),
                Some(&written),
                false,
                later
            ),
            Step::Leave
        );
        // Another game: written at once.
        assert!(matches!(
            step(
                Some(content(&game("Celeste"), "DEV", later)),
                Some(&written),
                false,
                later
            ),
            Step::Write(_)
        ));
        // Nearly run out: written again.
        let late = now + LASTS - RENEW_WITHIN + 1;
        assert!(matches!(
            step(
                Some(content(&game("Factorio"), "DEV", late)),
                Some(&written),
                false,
                late
            ),
            Step::Write(_)
        ));
    }

    #[test]
    fn emptied_when_it_ends_unless_another_device_says_it() {
        let now = 10_000_000;
        let written = content(&game("Factorio"), "DEV", now);
        assert_eq!(step(None, Some(&written), false, now + 1), Step::Empty);
        assert_eq!(step(None, Some(&written), true, now + 1), Step::Leave);
        // Already empty, or run out: nothing to do.
        assert_eq!(step(None, Some(&json!({})), false, now), Step::Leave);
        assert_eq!(step(None, Some(&written), false, now + LASTS), Step::Leave);
        assert_eq!(step(None, None, false, now), Step::Leave);
    }

    #[test]
    fn read_only_from_their_own_event_while_it_counts() {
        let now = 10_000_000;
        let event = |sender: &str| {
            json!({
                "type": EVENT,
                "sender": sender,
                "state_key": "@a:x",
                "content": content(&game("Factorio"), "DEV", now),
            })
        };
        let (shown, until) = read(&event("@a:x"), "@a:x", now + 1);
        assert_eq!(shown.len(), 1);
        assert_eq!(shown[0].name, "Factorio");
        assert_eq!(until, Some(now + LASTS));
        // Set by someone else, as anyone allowed may for any state key.
        assert!(read(&event("@mallory:x"), "@a:x", now).0.is_empty());
        // Run out.
        assert!(read(&event("@a:x"), "@a:x", now + LASTS).0.is_empty());
        // Emptied.
        let empty = json!({ "sender": "@a:x", "state_key": "@a:x", "content": {} });
        assert!(read(&empty, "@a:x", now).0.is_empty());
    }

    #[test]
    fn profile_says_server_by_server() {
        let fields = json!({ WHERE_FIELD: { "by_server": true } });
        assert!(by_server(|f| fields.get(f).cloned()));
        assert!(!by_server(|_| None));
    }
}
