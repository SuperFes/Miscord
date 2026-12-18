//! Notifications for answers to what we posted: someone joining our
//! looking-for-group post, ticking our checklist, or ending a poll we
//! voted in. Push rules can't ask whose post an event refers to (as with
//! reactions, see [`crate::reaction_notifications`]), so each one that
//! comes in by sync is looked at here; it works while Miscord syncs. Not
//! in a muted conversation; mentions-only ones still hear of them, as
//! they're answers to us.

use matrix_sdk::Room;
use matrix_sdk::ruma::{OwnedEventId, UserId};
use miscord_model::spaces::NotifyLevel;
use serde_json::Value;

use crate::notifications::MessageNotification;

const POLL_ENDS: [&str; 2] = [crate::polls::END, "m.poll.end"];
const POLL_RESPONSES: [&str; 2] = ["org.matrix.msc3381.poll.response", "m.poll.response"];

/// Whether an event of type `kind` may be one of these.
pub fn may_be(kind: &str) -> bool {
    kind == crate::lfg::JOIN || kind == crate::checklists::TICK || POLL_ENDS.contains(&kind)
}

/// A notification for `event` (raw, decrypted) in `room`, if it answers
/// something of ours.
pub async fn describe(room: &Room, event: &Value) -> Option<MessageNotification> {
    let client = room.client();
    let me = client.user_id()?.to_owned();
    let kind = event["type"].as_str()?;
    let sender = UserId::parse(event["sender"].as_str()?).ok()?;
    if sender == me || !may_be(kind) {
        return None;
    }
    let target = OwnedEventId::try_from(event["content"]["m.relates_to"]["event_id"].as_str()?).ok()?;
    let settings = client.notification_settings().await;
    if crate::notifications::room_level(&settings, room).await == NotifyLevel::Mute {
        return None;
    }
    let body = if kind == crate::lfg::JOIN {
        if event["content"]["in"] != true {
            return None;
        }
        let (group, poster, _) = crate::lfg::load(room, &target).await.ok()?;
        if poster != me.as_str() {
            return None;
        }
        // As it stood when they joined: not counting what came after, and
        // with this join even if the server hasn't listed it yet.
        let at = event["origin_server_ts"].as_u64().unwrap_or(u64::MAX);
        let mut refs: Vec<Value> = crate::checklists::references(room, &target)
            .await
            .ok()?
            .into_iter()
            .filter(|e| e["origin_server_ts"].as_u64().is_some_and(|t| t <= at) && e["event_id"] != event["event_id"])
            .collect();
        refs.push(event.clone());
        let roster = crate::lfg::roster(&group, &poster, &refs);
        joined_body(&group.game, group.slots, &roster, sender.as_str())
    } else if kind == crate::checklists::TICK {
        let (list, poster) = crate::checklists::load(room, &target).await.ok()?;
        if poster != me.as_str() {
            return None;
        }
        let items = event["content"]["items"].as_object()?;
        let done: Vec<&str> = list
            .items
            .iter()
            .filter(|i| items.get(&i.id) == Some(&Value::Bool(true)))
            .map(|i| i.text.as_str())
            .collect();
        ticked_body(&done, &list.title)?
    } else {
        let refs = crate::checklists::references(room, &target).await.ok()?;
        let voted = refs
            .iter()
            .any(|e| e["sender"] == me.as_str() && e["type"].as_str().is_some_and(|t| POLL_RESPONSES.contains(&t)));
        if !voted {
            return None;
        }
        let poll = room.load_or_fetch_event(&target, None).await.ok()?;
        let json: Value = serde_json::from_str(poll.raw().json().get()).ok()?;
        ended_body(question(&json["content"]).as_deref())
    };
    let at = event["origin_server_ts"].as_u64().unwrap_or_default();
    let mut n =
        crate::notifications::notification_for(room, &sender, Some(target.to_string()), at, String::new()).await;
    n.body = crate::notifications::truncate(&body);
    Some(n)
}

/// "Joined your group for Helldivers 2 (3 of 4)", or its waitlist.
fn joined_body(game: &str, slots: u32, roster: &crate::lfg::Roster, who: &str) -> String {
    if roster.waiting.iter().any(|w| w == who) {
        format!("Joined the waitlist for your {game} group")
    } else {
        format!("Joined your group for {game} ({} of {slots})", roster.players.len())
    }
}

/// "Ticked Snacks on: Game night", none when only unticked.
fn ticked_body(done: &[&str], title: &str) -> Option<String> {
    let what = match done {
        [] => return None,
        [one] => (*one).to_owned(),
        [first, rest @ ..] => format!("{first} and {} more", rest.len()),
    };
    Some(format!("Ticked {what} on: {title}"))
}

fn ended_body(question: Option<&str>) -> String {
    match question.map(str::trim).filter(|q| !q.is_empty()) {
        Some(q) => format!("Ended the poll you voted in: {q}"),
        None => "Ended a poll you voted in".to_owned(),
    }
}

/// A poll's question, from its start's content (unstable or stable).
fn question(content: &Value) -> Option<String> {
    let start = content.get(crate::polls::START).or_else(|| content.get("m.poll"))?;
    let q = &start["question"];
    q["body"]
        .as_str()
        .or_else(|| q["org.matrix.msc1767.text"].as_str())
        .or_else(|| q["m.text"][0]["body"].as_str())
        .map(str::to_owned)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn says_who_joined_ticked_or_ended_what() {
        let roster = crate::lfg::Roster {
            players: vec!["@me:x".into(), "@kai:x".into(), "@ana:x".into()],
            waiting: vec!["@bo:x".into()],
        };
        assert_eq!(
            joined_body("Helldivers 2", 4, &roster, "@ana:x"),
            "Joined your group for Helldivers 2 (3 of 4)"
        );
        assert_eq!(
            joined_body("Helldivers 2", 3, &roster, "@bo:x"),
            "Joined the waitlist for your Helldivers 2 group"
        );
        assert_eq!(
            ticked_body(&["Snacks"], "Game night").unwrap(),
            "Ticked Snacks on: Game night"
        );
        assert_eq!(
            ticked_body(&["Snacks", "Dice", "Pens"], "Game night").unwrap(),
            "Ticked Snacks and 2 more on: Game night"
        );
        assert_eq!(ticked_body(&[], "Game night"), None);
        assert_eq!(ended_body(Some(" Pizza? ")), "Ended the poll you voted in: Pizza?");
        assert_eq!(ended_body(None), "Ended a poll you voted in");
    }

    #[test]
    fn a_polls_question_unstable_or_stable() {
        let unstable = json!({"org.matrix.msc3381.poll.start": {"question": {"org.matrix.msc1767.text": "Pizza?"}}});
        let stable = json!({"m.poll": {"question": {"m.text": [{"body": "Tacos?"}]}}});
        assert_eq!(question(&unstable).as_deref(), Some("Pizza?"));
        assert_eq!(question(&stable).as_deref(), Some("Tacos?"));
        assert_eq!(question(&json!({})), None);
    }
}
