//! What notifies, beyond Matrix's default push rules, as picked with the
//! user: stickers notify as messages do, and bots' notices follow the
//! channel's level instead of never; a poll's end is left to the device,
//! which tells only those who voted (see [`crate::responses`]). Push rules
//! on the account, so the
//! homeserver pushes them to a phone and other apps follow them too; set
//! once per account (a version in its data), so a rule changed later,
//! here or in another app, is left as it is.

use matrix_sdk::Client;
use matrix_sdk::ruma::api::client::push::{
    RuleKind, get_pushrules_all, set_pushrule, set_pushrule_actions, set_pushrule_enabled,
};
use matrix_sdk::ruma::events::GlobalAccountDataEventType;
use matrix_sdk::ruma::push::{
    Action, EventMatchConditionData, NewConditionalPushRule, NewPushRule, PushCondition, RoomMemberCountConditionData,
    Ruleset,
};
use matrix_sdk::ruma::serde::Raw;
use tracing::debug;

use crate::session::Result;

/// Which of these the account has had: `{"version": n}`.
const DONE: &str = "com.miscord.notify_rules";
const VERSION: u64 = 1;

/// Stickers in a room of two, as `.m.rule.room_one_to_one` is for messages.
pub const STICKER_DIRECT: &str = "com.miscord.rule.sticker_one_to_one";
/// Stickers anywhere else, as `.m.rule.message`.
pub const STICKER: &str = "com.miscord.rule.sticker";
const SUPPRESS_NOTICES: &str = ".m.rule.suppress_notices";
/// A poll's end, where the homeserver has MSC3930's rules: quiet, as the
/// device tells whoever voted.
const POLL_ENDS: [&str; 2] = [
    ".org.matrix.msc3930.rule.poll_end",
    ".org.matrix.msc3930.rule.poll_end_one_to_one",
];

/// Brings the account's rules up to [`VERSION`], if it isn't yet.
pub async fn ensure(client: &Client) -> Result<()> {
    let done = crate::notes::account_json(client, DONE).await;
    if done.get("version").and_then(serde_json::Value::as_u64).unwrap_or(0) >= VERSION {
        return Ok(());
    }
    let rules = client.send(get_pushrules_all::v3::Request::new()).await?.global;
    // Bots' notices (feeds, webhooks, live alerts) as any message.
    if rules.override_.get(SUPPRESS_NOTICES).is_some_and(|r| r.enabled) {
        let request = set_pushrule_enabled::v3::Request::new(RuleKind::Override, SUPPRESS_NOTICES.to_owned(), false);
        client.send(request).await?;
    }
    for id in POLL_ENDS {
        if rules.underride.get(id).is_some_and(|r| !r.actions.is_empty()) {
            let request = set_pushrule_actions::v3::Request::new(RuleKind::Underride, id.to_owned(), vec![]);
            client.send(request).await?;
        }
    }
    // A new rule goes first of its kind: the room-wide one, then the one
    // for two above it.
    for rule in sticker_rules(&rules) {
        client.send(set_pushrule::v3::Request::new(rule)).await?;
    }
    let raw = Raw::new(&serde_json::json!({ "version": VERSION }))?.cast_unchecked();
    client
        .account()
        .set_account_data_raw(GlobalAccountDataEventType::from(DONE), raw)
        .await?;
    Ok(())
}

/// The sticker rules, notifying as messages do there now.
fn sticker_rules(rules: &Ruleset) -> Vec<NewPushRule> {
    let actions = |id: &str| {
        rules
            .underride
            .get(id)
            .filter(|r| r.enabled)
            .map(|r| r.actions.clone())
            .unwrap_or_default()
    };
    let sticker = PushCondition::EventMatch(EventMatchConditionData::new("type".to_owned(), "m.sticker".to_owned()));
    let two = PushCondition::RoomMemberCount(RoomMemberCountConditionData::new(
        matrix_sdk::ruma::UInt::from(2u32).into(),
    ));
    vec![
        NewPushRule::Underride(NewConditionalPushRule::new(
            STICKER.to_owned(),
            vec![sticker.clone()],
            actions(".m.rule.message"),
        )),
        NewPushRule::Underride(NewConditionalPushRule::new(
            STICKER_DIRECT.to_owned(),
            vec![two, sticker],
            actions(".m.rule.room_one_to_one"),
        )),
    ]
}

/// Has the sticker rule for rooms of two (`direct`) or the rest notify
/// with `actions`, as the default level for messages there changes.
pub async fn follow_default(client: &Client, direct: bool, actions: Vec<Action>) {
    let id = if direct { STICKER_DIRECT } else { STICKER };
    let request = set_pushrule_actions::v3::Request::new(RuleKind::Underride, id.to_owned(), actions);
    if let Err(e) = client.send(request).await {
        debug!(id, "no sticker push rule to follow the default: {e}");
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use matrix_sdk::ruma::push::Ruleset;
    use matrix_sdk::ruma::user_id;

    #[test]
    fn stickers_notify_as_messages_do_there() {
        let mut rules = Ruleset::server_default(user_id!("@kai:example.org"));
        // Group messages quieted to mentions only, as a default can be.
        rules
            .set_actions(RuleKind::Underride, ".m.rule.message", vec![])
            .unwrap();
        let made: Vec<serde_json::Value> = sticker_rules(&rules)
            .into_iter()
            .map(|r| match r {
                NewPushRule::Underride(r) => serde_json::to_value(r).unwrap(),
                _ => panic!("not an underride"),
            })
            .collect();
        assert_eq!(made[0]["rule_id"], STICKER);
        assert_eq!(made[0]["actions"], serde_json::json!([]));
        assert_eq!(made[0]["conditions"][0]["pattern"], "m.sticker");
        assert_eq!(made[1]["rule_id"], STICKER_DIRECT);
        assert_eq!(made[1]["actions"][0], "notify");
        assert_eq!(made[1]["conditions"][0]["is"], "2");
    }
}
