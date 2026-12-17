//! Raised hands and reactions in a call, as Element Call sends them, so
//! they show in both. Both point at the sender's call membership (the
//! `org.matrix.msc3401.call.member` state event that has them in it):
//!
//! - A raised hand is an `m.reaction` annotating it with `🖐`; it's lowered
//!   by redacting that. It counts only while that membership is still the
//!   sender's current one, so leaving lowers it.
//! - A reaction is an `io.element.call.reaction` referencing it, with an
//!   `emoji` and a `name` ("clapping"), shown for three seconds; one each
//!   at a time.

use std::collections::HashMap;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use matrix_sdk::Room;
use matrix_sdk::event_handler::EventHandlerHandle;
use matrix_sdk::ruma::events::AnySyncTimelineEvent;
use matrix_sdk::ruma::serde::Raw;
use serde_json::{Value, json};
use tracing::debug;

use crate::session::{Error, Result};

pub const REACTION_EVENT: &str = "io.element.call.reaction";

/// The key of a raised hand's annotation.
pub const HAND: &str = "🖐";

/// How long a reaction shows, as Element Call's.
pub const SHOWN_FOR: Duration = Duration::from_millis(3000);

/// Element Call's reactions, by name, in its order; any other is sent and
/// shown with its emoji too.
pub const OFFERED: &[(&str, &str)] = &[
    ("thumbsup", "👍"),
    ("party", "🎉"),
    ("clapping", "👏"),
    ("dog", "🐶"),
    ("cat", "🐱"),
    ("lightbulb", "💡"),
    ("crickets", "🦗"),
    ("thumbsdown", "👎"),
    ("dizzy", "😵‍💫"),
    ("ok", "👌"),
    ("heart", "🥰"),
    ("laugh", "😄"),
    ("deer", "🦌"),
    ("rock", "🤘"),
    ("wave", "👋"),
    ("drum", "🥁"),
    ("bell", "🛎"),
];

/// Someone's raised hand: who (their participant identity,
/// `@user:server:DEVICE`) and since when (ms since the epoch).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Hand {
    pub identity: String,
    pub raised_at: u64,
}

/// A reaction showing now. `id` tells one from the next of the same.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Reaction {
    pub id: u64,
    pub identity: String,
    pub emoji: String,
    pub name: String,
}

struct RaisedHand {
    /// The `m.reaction`, for lowering it.
    event_id: String,
    membership: String,
    raised_at: u64,
}

#[derive(Default)]
struct Inner {
    /// Current memberships' event IDs, to whose they are.
    memberships: HashMap<String, String>,
    hands: HashMap<String, RaisedHand>,
    shown: Vec<(Reaction, Instant)>,
    next: u64,
    /// Hands that came before the membership they're on, looked at again
    /// once memberships change.
    early: Vec<Value>,
    /// Our membership's event ID, and identity.
    own: Option<(String, String)>,
    /// The last reactions' event IDs: ours come back from sync after
    /// they've shown.
    seen: std::collections::VecDeque<String>,
}

/// A call's hands and reactions, kept as the room brings them.
#[derive(Default)]
pub struct Reactions(Mutex<Inner>);

impl Reactions {
    /// Raised hands, the first raised first.
    pub fn hands(&self) -> Vec<Hand> {
        let inner = self.0.lock().unwrap();
        let mut hands: Vec<Hand> = inner
            .hands
            .iter()
            .map(|(identity, h)| Hand {
                identity: identity.clone(),
                raised_at: h.raised_at,
            })
            .collect();
        hands.sort_by(|a, b| a.raised_at.cmp(&b.raised_at).then_with(|| a.identity.cmp(&b.identity)));
        hands
    }

    /// The reactions showing now.
    pub fn shown(&self) -> Vec<Reaction> {
        let mut inner = self.0.lock().unwrap();
        let now = Instant::now();
        inner.shown.retain(|(_, until)| *until > now);
        inner.shown.iter().map(|(r, _)| r.clone()).collect()
    }

    /// Whether our hand's up.
    pub fn hand_raised(&self) -> bool {
        let inner = self.0.lock().unwrap();
        inner.own.as_ref().is_some_and(|(_, me)| inner.hands.contains_key(me))
    }

    /// Our membership is now `event_id`, as `identity`: on joining, and each
    /// time it's sent again.
    pub(crate) fn set_own(&self, event_id: String, identity: String) {
        let mut inner = self.0.lock().unwrap();
        inner.memberships.insert(event_id.clone(), identity.clone());
        inner.own = Some((event_id, identity));
    }

    /// The call's memberships now, by event ID: hands on any other are
    /// lowered, and ones waiting for theirs looked at again.
    pub(crate) fn set_memberships(&self, mut memberships: HashMap<String, String>) {
        let early = {
            let mut inner = self.0.lock().unwrap();
            // Ours as we sent it, until sync brings it.
            if let Some((id, me)) = inner.own.clone()
                && !memberships.values().any(|who| *who == me)
            {
                memberships.insert(id, me);
            }
            inner.hands.retain(|who, h| memberships.get(&h.membership) == Some(who));
            inner.memberships = memberships;
            std::mem::take(&mut inner.early)
        };
        for json in early {
            self.handle(&json);
        }
    }

    /// Takes in a timeline event, decrypted: a hand raised or lowered, or a
    /// reaction.
    pub(crate) fn handle(&self, json: &Value) {
        let sender = json["sender"].as_str().unwrap_or_default();
        let content = &json["content"];
        let relates = &content["m.relates_to"];
        let target = relates["event_id"].as_str().unwrap_or_default();
        let mut inner = self.0.lock().unwrap();
        // Theirs, and current.
        let whose = inner
            .memberships
            .get(target)
            .filter(|who| crate::audio::user_of(who) == sender)
            .cloned();
        match json["type"].as_str() {
            Some("m.reaction")
                if relates["rel_type"] == "m.annotation"
                    && relates["key"]
                        .as_str()
                        .is_some_and(|k| k.trim_end_matches('\u{fe0f}') == HAND) =>
            {
                let Some(event_id) = json["event_id"].as_str() else {
                    return;
                };
                let Some(who) = whose else {
                    if inner.early.len() < 64 {
                        inner.early.push(json.clone());
                    }
                    return;
                };
                let raised_at = json["origin_server_ts"].as_u64().unwrap_or_else(crate::calls::now_ms);
                inner.hands.insert(
                    who,
                    RaisedHand {
                        event_id: event_id.to_owned(),
                        membership: target.to_owned(),
                        raised_at,
                    },
                );
            }
            Some(REACTION_EVENT) if relates["rel_type"] == "m.reference" => {
                let Some(who) = whose else { return };
                let Some(emoji) = first_emoji(content["emoji"].as_str().unwrap_or_default()) else {
                    return;
                };
                if let Some(id) = json["event_id"].as_str() {
                    if inner.seen.iter().any(|seen| seen == id) {
                        return;
                    }
                    if inner.seen.len() >= 64 {
                        inner.seen.pop_front();
                    }
                    inner.seen.push_back(id.to_owned());
                }
                let name = content["name"].as_str().unwrap_or("generic").to_owned();
                let now = Instant::now();
                inner.shown.retain(|(_, until)| *until > now);
                // One at a time each, as Element Call's.
                if inner.shown.iter().any(|(r, _)| r.identity == who) {
                    return;
                }
                inner.next += 1;
                let reaction = Reaction {
                    id: inner.next,
                    identity: who,
                    emoji,
                    name,
                };
                inner.shown.push((reaction, now + SHOWN_FOR));
            }
            Some("m.room.redaction") => {
                let redacts = content["redacts"]
                    .as_str()
                    .or_else(|| json["redacts"].as_str())
                    .unwrap_or_default();
                inner.hands.retain(|_, h| h.event_id != redacts);
                inner.early.retain(|e| e["event_id"].as_str() != Some(redacts));
            }
            _ => {}
        }
    }

    fn own(&self) -> Result<(String, String)> {
        self.0
            .lock()
            .unwrap()
            .own
            .clone()
            .ok_or_else(|| Error::Invalid("You're not in the call yet.".to_owned()))
    }

    /// The event lowering our hand, if it's up.
    fn own_hand(&self) -> Option<String> {
        let inner = self.0.lock().unwrap();
        let (_, me) = inner.own.as_ref()?;
        inner.hands.get(me).map(|h| h.event_id.clone())
    }

    /// Whether a reaction of ours still shows.
    fn reacting(&self) -> bool {
        let inner = self.0.lock().unwrap();
        let now = Instant::now();
        inner
            .own
            .as_ref()
            .is_some_and(|(_, me)| inner.shown.iter().any(|(r, until)| r.identity == *me && *until > now))
    }
}

/// The first character of `emoji` as people see one (with its joiners and
/// modifiers), none when it's blank.
fn first_emoji(emoji: &str) -> Option<String> {
    let mut chars = emoji.trim().chars();
    let first = chars.next()?;
    let mut out = String::from(first);
    let mut joined = false;
    for c in chars {
        let modifier =
            matches!(c, '\u{fe0f}' | '\u{fe0e}' | '\u{20e3}' | '\u{1f3fb}'..='\u{1f3ff}' | '\u{e0020}'..='\u{e007f}');
        if c == '\u{200d}' {
            joined = true;
            out.push(c);
        } else if modifier || joined {
            joined = false;
            out.push(c);
        } else {
            break;
        }
    }
    Some(out)
}

/// Raises our hand, or lowers it.
pub async fn set_hand(room: &Room, reactions: &Reactions, raised: bool) -> Result<()> {
    match (raised, reactions.own_hand()) {
        (true, None) => {
            let (membership, me) = reactions.own()?;
            let content = json!({
                "m.relates_to": { "rel_type": "m.annotation", "event_id": membership, "key": HAND },
            });
            let sent = room.send_raw("m.reaction", content.clone()).await?;
            // Shown at once, not when sync brings it back.
            reactions.handle(&json!({
                "type": "m.reaction",
                "sender": crate::audio::user_of(&me),
                "event_id": sent.response.event_id.to_string(),
                "origin_server_ts": crate::calls::now_ms(),
                "content": content,
            }));
        }
        (false, Some(event_id)) => {
            let event_id = matrix_sdk::ruma::OwnedEventId::try_from(event_id)?;
            room.redact(&event_id, None, None).await?;
            reactions.handle(&json!({ "type": "m.room.redaction", "redacts": event_id.to_string(), "content": {} }));
        }
        _ => {}
    }
    Ok(())
}

/// Sends a reaction to the call; false while our last one still shows.
pub async fn react(room: &Room, reactions: &Reactions, emoji: &str, name: &str) -> Result<bool> {
    let (membership, me) = reactions.own()?;
    if reactions.reacting() {
        return Ok(false);
    }
    let emoji = first_emoji(emoji).ok_or_else(|| Error::Invalid("Pick an emoji.".to_owned()))?;
    let content = json!({
        "m.relates_to": { "rel_type": "m.reference", "event_id": membership },
        "emoji": emoji,
        "name": name,
    });
    let sent = room.send_raw(REACTION_EVENT, content.clone()).await?;
    reactions.handle(&json!({
        "type": REACTION_EVENT,
        "event_id": sent.response.event_id.to_string(),
        "sender": crate::audio::user_of(&me),
        "content": content,
    }));
    Ok(true)
}

/// The hands raised on `memberships` before we came, as the server has
/// them.
async fn raised_before(room: &Room, reactions: &Reactions, memberships: &[String]) {
    use matrix_sdk::room::{IncludeRelations, RelationsOptions};
    use matrix_sdk::ruma::events::relation::RelationType;
    for membership in memberships {
        let Ok(id) = matrix_sdk::ruma::OwnedEventId::try_from(membership.as_str()) else {
            continue;
        };
        let options = RelationsOptions {
            include_relations: IncludeRelations::RelationsOfType(RelationType::Annotation),
            ..Default::default()
        };
        match room.relations(id, options).await {
            Ok(page) => {
                for e in &page.chunk {
                    if let Ok(json) = serde_json::from_str::<Value>(e.raw().json().get()) {
                        reactions.handle(&json);
                    }
                }
            }
            Err(e) => debug!("couldn't look for raised hands: {e}"),
        }
    }
}

/// Keeps `reactions` up to date with `room` while the handlers returned
/// stay: what's already there, then what sync brings.
pub(crate) fn follow(
    room: &Room,
    reactions: Arc<Reactions>,
    boards_heard: Arc<std::sync::atomic::AtomicBool>,
    own: String,
) -> (Vec<EventHandlerHandle>, tokio::task::JoinHandle<()>) {
    let timeline = {
        let reactions = reactions.clone();
        room.add_event_handler(move |event: Raw<AnySyncTimelineEvent>, room: Room| {
            let reactions = reactions.clone();
            async move {
                let kind = event.get_field::<String>("type").ok().flatten();
                match kind.as_deref() {
                    Some("m.room.encrypted") => {
                        tokio::spawn(async move {
                            if let Some((raw, _)) = crate::notifications::decrypted(&room, &event).await
                                && let Ok(json) = raw.deserialize_as::<Value>()
                            {
                                reactions.handle(&json);
                            }
                        });
                    }
                    Some("m.reaction" | REACTION_EVENT | "m.room.redaction") => {
                        if let Ok(json) = event.deserialize_as::<Value>() {
                            reactions.handle(&json);
                        }
                    }
                    _ => {}
                }
            }
        })
    };
    let boards = |room: Room, boards_heard: Arc<std::sync::atomic::AtomicBool>, own: String| async move {
        let all = crate::calls::everyone_hears_boards(&room, &own).await;
        boards_heard.store(all, std::sync::atomic::Ordering::SeqCst);
    };
    let members = {
        let reactions = reactions.clone();
        let (boards_heard, own) = (boards_heard.clone(), own.clone());
        room.add_event_handler(
            move |event: Raw<matrix_sdk::ruma::events::AnySyncStateEvent>, room: Room| {
                let reactions = reactions.clone();
                let (boards_heard, own) = (boards_heard.clone(), own.clone());
                async move {
                    if event.get_field::<String>("type").ok().flatten().as_deref() == Some(crate::calls::MEMBER_EVENT) {
                        reactions.set_memberships(crate::calls::membership_ids(&room).await);
                        boards(room, boards_heard, own).await;
                    }
                }
            },
        )
    };
    let first = {
        let room = room.clone();
        tokio::spawn(async move {
            boards(room.clone(), boards_heard, own).await;
            let memberships = crate::calls::membership_ids(&room).await;
            let ids: Vec<String> = memberships.keys().cloned().collect();
            reactions.set_memberships(memberships);
            raised_before(&room, &reactions, &ids).await;
        })
    };
    (vec![timeline, members], first)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn joined(r: &Reactions) {
        r.set_memberships(HashMap::from([
            ("$kai".to_owned(), "@kai:x:K".to_owned()),
            ("$lena".to_owned(), "@lena:x:L".to_owned()),
        ]));
    }

    fn hand(id: &str, sender: &str, on: &str, at: u64) -> Value {
        json!({
            "type": "m.reaction", "event_id": id, "sender": sender, "origin_server_ts": at,
            "content": { "m.relates_to": { "rel_type": "m.annotation", "event_id": on, "key": "🖐️" } },
        })
    }

    fn reaction(sender: &str, on: &str, emoji: &str) -> Value {
        json!({
            "type": REACTION_EVENT, "sender": sender,
            "content": { "m.relates_to": { "rel_type": "m.reference", "event_id": on }, "emoji": emoji, "name": "clapping" },
        })
    }

    #[test]
    fn hands_count_on_their_own_current_membership_and_go_down_with_it() {
        let r = Reactions::default();
        joined(&r);
        r.handle(&hand("$h1", "@lena:x", "$lena", 20));
        r.handle(&hand("$h2", "@kai:x", "$kai", 10));
        // On someone else's membership: not a hand.
        r.handle(&hand("$h3", "@kai:x", "$lena", 5));
        let who: Vec<String> = r.hands().into_iter().map(|h| h.identity).collect();
        assert_eq!(who, ["@kai:x:K", "@lena:x:L"], "first raised first");

        r.handle(&json!({ "type": "m.room.redaction", "sender": "@kai:x", "redacts": "$h2", "content": {} }));
        assert_eq!(r.hands().len(), 1);
        // Lena left and came back: a new membership, her hand's down.
        r.set_memberships(HashMap::from([("$lena2".to_owned(), "@lena:x:L".to_owned())]));
        assert!(r.hands().is_empty());
    }

    #[test]
    fn a_hand_before_its_membership_waits_for_it() {
        let r = Reactions::default();
        r.handle(&hand("$h", "@kai:x", "$kai", 1));
        assert!(r.hands().is_empty());
        joined(&r);
        assert_eq!(r.hands().len(), 1);
    }

    #[test]
    fn reactions_show_one_at_a_time_each_and_only_from_those_in_the_call() {
        let r = Reactions::default();
        joined(&r);
        r.handle(&reaction("@kai:x", "$kai", "👏🏽 and more"));
        r.handle(&reaction("@kai:x", "$kai", "🎉"));
        r.handle(&reaction("@lena:x", "$lena", "👨‍👩‍👧"));
        r.handle(&reaction("@mallory:x", "$kai", "💩"));
        r.handle(&reaction("@lena:x", "$lena", " "));
        let shown: Vec<(String, String)> = r.shown().into_iter().map(|s| (s.identity, s.emoji)).collect();
        assert_eq!(
            shown,
            [
                ("@kai:x:K".to_owned(), "👏🏽".to_owned()),
                ("@lena:x:L".to_owned(), "👨‍👩‍👧".to_owned())
            ]
        );
    }

    #[test]
    fn our_own_hand_is_known_before_sync_brings_our_membership() {
        let r = Reactions::default();
        r.set_own("$me".to_owned(), "@me:x:M".to_owned());
        r.set_memberships(HashMap::new());
        r.handle(&hand("$h", "@me:x", "$me", 1));
        assert!(r.hand_raised());
    }
}
