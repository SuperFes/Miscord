//! VIPs: people and conversations that always get through. Kept in the
//! account (`com.miscord.vip`) so every device of ours does the same, and
//! each is a push rule of ours at the top of the account's (an override
//! that notifies with a sound), so the
//! homeserver pushes them to the phone even from a muted channel, and
//! other apps let them through too. Miscord's own quieting (quiet hours,
//! pause, how often a conversation alerts) lets them by as well; see
//! [`crate::notifications::MessageNotification::vip`].

use std::collections::BTreeSet;

use matrix_sdk::Client;
use matrix_sdk::ruma::api::client::push::{RuleKind, delete_pushrule, set_pushrule};
use matrix_sdk::ruma::events::GlobalAccountDataEventType;
use matrix_sdk::ruma::push::{
    Action, EventMatchConditionData, EventPropertyIsConditionData, NewConditionalPushRule, NewPushRule, PushCondition,
    ScalarJsonValue, SoundTweakValue, Tweak,
};
use matrix_sdk::ruma::serde::Raw;
use serde::{Deserialize, Serialize};
use tracing::debug;

use crate::session::Result;

pub const EVENT_TYPE: &str = "com.miscord.vip";
/// Our push rules' IDs start so, followed by the person's or room's ID.
const RULE_PREFIX: &str = "com.miscord.vip.";

/// Who and where always gets through.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct VipSettings {
    /// By user ID.
    pub people: BTreeSet<String>,
    /// By room ID: a channel, DM or group.
    pub rooms: BTreeSet<String>,
}

impl VipSettings {
    pub fn covers(&self, room: &str, sender: &str) -> bool {
        self.rooms.contains(room) || self.people.contains(sender)
    }
}

/// The account's VIPs, as last synced.
pub async fn load(client: &Client) -> VipSettings {
    let raw = client
        .account()
        .account_data_raw(GlobalAccountDataEventType::from(EVENT_TYPE))
        .await
        .ok()
        .flatten();
    raw.and_then(|r| serde_json::from_str(r.json().get()).ok())
        .unwrap_or_default()
}

/// The same, from the homeserver: for changing it.
async fn fetch(client: &Client) -> VipSettings {
    serde_json::from_value(crate::notes::account_json(client, EVENT_TYPE).await).unwrap_or_default()
}

/// Makes `id` (a user's ID, or else a room's) a VIP or not.
pub async fn set(client: &Client, id: &str, on: bool) -> Result<()> {
    let person = id.starts_with('@');
    let mut settings = fetch(client).await;
    let list = if person {
        &mut settings.people
    } else {
        &mut settings.rooms
    };
    let changed = if on {
        list.insert(id.to_owned())
    } else {
        list.remove(id)
    };
    if changed {
        let raw = Raw::new(&settings)?.cast_unchecked();
        client
            .account()
            .set_account_data_raw(GlobalAccountDataEventType::from(EVENT_TYPE), raw)
            .await?;
    }
    if on {
        put_rule(client, id).await
    } else {
        let request = delete_pushrule::v3::Request::new(RuleKind::Override, rule_id(id));
        if let Err(e) = client.send(request).await {
            debug!(%id, "no VIP push rule to take away: {e}");
        }
        Ok(())
    }
}

/// Puts the VIP rules back at the top, where a rule added since (a
/// conversation muted) would otherwise outrank them.
pub async fn raise(client: &Client) {
    // From the homeserver: one taken away a moment ago may not have synced.
    let settings = fetch(client).await;
    for id in settings.people.iter().chain(&settings.rooms) {
        if let Err(e) = put_rule(client, id).await {
            debug!(%id, "couldn't raise a VIP push rule: {e}");
        }
    }
}

fn rule_id(id: &str) -> String {
    format!("{RULE_PREFIX}{id}")
}

/// The rule for `id`: anything from them, or in it, notifies with a sound.
/// A sender is matched exactly (`event_property_is`); a room by
/// `event_match`, which push rules read from the room rather than the
/// event (events from sync don't carry it), and which matches all of an ID
/// without wildcards.
fn rule(id: &str) -> NewPushRule {
    let condition = if id.starts_with('@') {
        PushCondition::EventPropertyIs(EventPropertyIsConditionData::new(
            "sender".to_owned(),
            ScalarJsonValue::String(id.to_owned()),
        ))
    } else {
        PushCondition::EventMatch(EventMatchConditionData::new("room_id".to_owned(), id.to_owned()))
    };
    let actions = vec![Action::Notify, Action::SetTweak(Tweak::Sound(SoundTweakValue::Default))];
    NewPushRule::Override(NewConditionalPushRule::new(rule_id(id), vec![condition], actions))
}

/// Without a place, a new rule goes first of its kind: above mutes.
async fn put_rule(client: &Client, id: &str) -> Result<()> {
    client.send(set_pushrule::v3::Request::new(rule(id))).await?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn people_and_rooms_each_cover_their_own() {
        let mut s = VipSettings::default();
        s.people.insert("@mum:example.org".into());
        s.rooms.insert("!alerts:example.org".into());
        assert!(s.covers("!any:example.org", "@mum:example.org"));
        assert!(s.covers("!alerts:example.org", "@bot:example.org"));
        assert!(!s.covers("!any:example.org", "@bot:example.org"));
    }

    #[test]
    fn a_rule_matches_exactly_and_notifies_with_a_sound() {
        let json = serde_json::to_value(match rule("@mum:example.org") {
            NewPushRule::Override(r) => r,
            _ => unreachable!(),
        })
        .unwrap();
        assert_eq!(json["rule_id"], "com.miscord.vip.@mum:example.org");
        assert_eq!(json["conditions"][0]["kind"], "event_property_is");
        assert_eq!(json["conditions"][0]["key"], "sender");
        assert_eq!(json["actions"][0], "notify");
        assert_eq!(json["actions"][1]["set_tweak"], "sound");
        let room = serde_json::to_value(match rule("!alerts:example.org") {
            NewPushRule::Override(r) => r,
            _ => unreachable!(),
        })
        .unwrap();
        assert_eq!(room["conditions"][0]["kind"], "event_match");
        assert_eq!(room["conditions"][0]["key"], "room_id");
        assert_eq!(room["conditions"][0]["pattern"], "!alerts:example.org");
    }
}
