//! Polls: Matrix's own ([MSC3381]), as Element and others send and show
//! them, so a poll made here is one everywhere. Single or multiple choice;
//! results shown as votes come in, or only once it ends.
//!
//! Miscord adds an end time ([`ENDS`]), as WhatsApp's timed polls: the
//! poll's creator schedules its end as a delayed event ([MSC4140]), so it
//! ends on time with Miscord closed (or this device ends it, where the
//! homeserver can't; see [`crate::scheduled`]). Other apps see a poll that
//! ends when the end arrives.
//!
//! [MSC3381]: https://github.com/matrix-org/matrix-spec-proposals/pull/3381
//! [MSC4140]: https://github.com/matrix-org/matrix-spec-proposals/pull/4140

use matrix_sdk::Room;
use matrix_sdk::ruma::events::poll::unstable_end::UnstablePollEndEventContent;
use matrix_sdk::ruma::events::poll::unstable_response::UnstablePollResponseEventContent;
use matrix_sdk::ruma::{OwnedEventId, UserId};
use matrix_sdk_ui::timeline::PollState;
use matrix_sdk::ruma::events::poll::start::PollKind;
use serde::Serialize;
use serde_json::{Value, json};

use crate::session::{Error, Result};

pub const START: &str = "org.matrix.msc3381.poll.start";
pub const END: &str = "org.matrix.msc3381.poll.end";
const TEXT: &str = "org.matrix.msc1767.text";
const DISCLOSED: &str = "org.matrix.msc3381.poll.disclosed";
const UNDISCLOSED: &str = "org.matrix.msc3381.poll.undisclosed";

/// When a poll ends by itself, in milliseconds since the epoch, in its
/// start event's content.
pub const ENDS: &str = "com.miscord.poll_ends";

/// The most answers a poll may have, as MSC3381's 20.
pub const MAX_ANSWERS: usize = 20;

/// The longest question or answer.
const MAX_TEXT: usize = 340;

/// A poll as the timeline shows it.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Poll {
    pub question: String,
    pub answers: Vec<PollAnswer>,
    /// How many answers each voter may pick; 1 for a single choice.
    pub max_selections: u32,
    /// Results show as votes come in, not only once it's ended.
    pub disclosed: bool,
    pub ended: bool,
    /// How many have voted.
    pub voters: u32,
    /// When it ends by itself, if it does.
    pub ends_at: Option<u64>,
    /// Anonymous: where its votes are counted ([`crate::anonymous_polls`]).
    pub anonymous: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct PollAnswer {
    pub id: String,
    pub text: String,
    pub votes: u32,
    /// We picked it.
    pub mine: bool,
}

/// The timeline's poll as we show it; `content` is its start event's.
pub fn of(state: &PollState, me: &UserId, content: Option<&Value>) -> Poll {
    let results = state.results();
    let voters: std::collections::HashSet<_> = results.votes.values().flatten().collect();
    Poll {
        answers: results
            .answers
            .iter()
            .map(|a| {
                let votes = results.votes.get(&a.id).map(Vec::as_slice).unwrap_or_default();
                PollAnswer {
                    id: a.id.clone(),
                    text: a.text.clone(),
                    votes: votes.len() as u32,
                    mine: votes.iter().any(|v| v == me),
                }
            })
            .collect(),
        question: results.question,
        max_selections: u32::try_from(results.max_selections).unwrap_or(1).max(1),
        disclosed: results.kind == PollKind::Disclosed,
        ended: results.end_time.is_some(),
        voters: voters.len() as u32,
        ends_at: content.and_then(|c| c[ENDS].as_u64()),
        anonymous: content.and_then(|c| c[crate::anonymous_polls::ANONYMOUS]["counter"].as_str()).map(str::to_owned),
    }
}

/// A new poll's start content: `answers` get IDs of their own, and
/// clients without polls show the question and answers as text.
pub fn start_content(
    question: &str,
    answers: &[String],
    max_selections: u32,
    disclosed: bool,
    ends_at: Option<u64>,
    anonymous: Option<&str>,
) -> Result<Value> {
    let question = question.trim();
    let answers: Vec<&str> = answers.iter().map(|a| a.trim()).filter(|a| !a.is_empty()).collect();
    if question.is_empty() {
        return Err(Error::Invalid("A poll needs a question.".into()));
    }
    if answers.len() < 2 || answers.len() > MAX_ANSWERS {
        return Err(Error::Invalid(format!("A poll needs 2 to {MAX_ANSWERS} answers.")));
    }
    if question.chars().count() > MAX_TEXT || answers.iter().any(|a| a.chars().count() > MAX_TEXT) {
        return Err(Error::Invalid(format!("Questions and answers can be {MAX_TEXT} characters at most.")));
    }
    let fallback = std::iter::once(match anonymous {
        Some(_) => format!("Anonymous poll: {question}"),
        None => question.to_owned(),
    })
    .chain(answers.iter().enumerate().map(|(i, a)| format!("{}. {a}", i + 1)))
    .chain(anonymous.map(|_| "(Vote in Miscord, where votes are counted without showing who voted.)".to_owned()))
    .collect::<Vec<_>>()
    .join("\n");
    let mut content = json!({
        START: {
            "question": { TEXT: question },
            "kind": if disclosed { DISCLOSED } else { UNDISCLOSED },
            "max_selections": max_selections.clamp(1, answers.len() as u32),
            "answers": answers.iter().enumerate().map(|(i, a)| json!({"id": format!("a{}", i + 1), TEXT: a})).collect::<Vec<_>>(),
        },
        TEXT: fallback,
    });
    if let Some(at) = ends_at {
        content[ENDS] = json!(at);
    }
    if let Some(counter) = anonymous {
        // A message, not a poll, to other apps: they'd let people vote into
        // the room, for everyone to see and the counter never to count.
        content[crate::anonymous_polls::ANONYMOUS] = json!({ "counter": counter });
        content["msgtype"] = json!("m.text");
        content["body"] = content[TEXT].clone();
    }
    Ok(content)
}

/// An anonymous poll from its message's content ([`start_content`]): the
/// answers without votes, which its counter has.
pub fn anonymous_of(content: &Value) -> Option<Poll> {
    let counter = content[crate::anonymous_polls::ANONYMOUS]["counter"].as_str()?;
    let start = &content[START];
    let answers = start["answers"]
        .as_array()?
        .iter()
        .filter_map(|a| {
            let text = a[TEXT].as_str()?;
            Some(PollAnswer { id: a["id"].as_str()?.to_owned(), text: text.to_owned(), votes: 0, mine: false })
        })
        .collect::<Vec<_>>();
    if answers.len() < 2 {
        return None;
    }
    Some(Poll {
        question: start["question"][TEXT].as_str()?.to_owned(),
        max_selections: start["max_selections"].as_u64().map_or(1, |m| m.clamp(1, answers.len() as u64) as u32),
        disclosed: start["kind"] != UNDISCLOSED,
        answers,
        ended: false,
        voters: 0,
        ends_at: content[ENDS].as_u64(),
        anonymous: Some(counter.to_owned()),
    })
}

/// Sends a new poll in `room`, in `thread` where given; with `ends_at`,
/// its end is scheduled. Returns its event ID.
pub async fn send(
    room: &Room,
    held: &crate::scheduled::Held,
    mut content: Value,
    thread: Option<&OwnedEventId>,
) -> Result<OwnedEventId> {
    if let Some(root) = thread {
        content["m.relates_to"] = json!({
            "rel_type": "m.thread",
            "event_id": root,
            "is_falling_back": true,
            "m.in_reply_to": {"event_id": root},
        });
    }
    let ends_at = content[ENDS].as_u64();
    // An anonymous one is a message, and its counter ends it.
    if content.get(crate::anonymous_polls::ANONYMOUS).is_some() {
        return Ok(room.send_raw("m.room.message", &content).await?.response.event_id);
    }
    let id = room.send_raw(START, &content).await?.response.event_id;
    if let Some(at) = ends_at {
        let end = serde_json::to_value(UnstablePollEndEventContent::new("The poll has ended.", id.clone()))?;
        if let Err(e) = crate::scheduled::schedule_event(room, held, END, end, at).await {
            tracing::warn!(%id, "couldn't schedule the poll's end: {e}");
        }
    }
    Ok(id)
}

/// Our vote: the answers picked, none to take it back.
pub fn vote(poll: OwnedEventId, answers: Vec<String>) -> UnstablePollResponseEventContent {
    UnstablePollResponseEventContent::new(answers, poll)
}

/// Ends a poll now.
pub fn end(poll: OwnedEventId) -> UnstablePollEndEventContent {
    UnstablePollEndEventContent::new("The poll has ended.", poll)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn start_content_is_msc3381s() {
        let content = start_content(" Lunch? ", &["Pizza".into(), " ".into(), "Tacos".into()], 5, false, Some(9), None).unwrap();
        assert_eq!(content[START]["question"][TEXT], "Lunch?");
        assert_eq!(content[START]["kind"], UNDISCLOSED);
        assert_eq!(content[START]["max_selections"], 2, "no more than there are answers");
        assert_eq!(content[START]["answers"][1], json!({"id": "a2", TEXT: "Tacos"}));
        assert_eq!(content[TEXT], "Lunch?\n1. Pizza\n2. Tacos");
        assert_eq!(content[ENDS], 9);
        assert!(start_content("Q", &["only".into()], 1, true, None, None).is_err());
        assert!(start_content(" ", &["a".into(), "b".into()], 1, true, None, None).is_err());
        let anonymous = start_content("Q", &["a".into(), "b".into()], 1, false, Some(9), Some("https://c")).unwrap();
        assert_eq!(anonymous[crate::anonymous_polls::ANONYMOUS]["counter"], "https://c");
        assert_eq!(anonymous["msgtype"], "m.text", "other apps see a message they can't vote in");
        assert!(anonymous["body"].as_str().unwrap().starts_with("Anonymous poll: Q\n1. a\n2. b\n(Vote in Miscord"));
        let poll = anonymous_of(&anonymous).unwrap();
        assert_eq!((poll.question.as_str(), poll.answers.len(), poll.disclosed), ("Q", 2, false));
        assert_eq!((poll.ends_at, poll.anonymous.as_deref()), (Some(9), Some("https://c")));
        assert!(anonymous_of(&content).is_none(), "an ordinary poll isn't one");
    }
}
