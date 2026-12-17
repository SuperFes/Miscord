//! Catch up: every unread message across your channels and DMs in one
//! scroll, grouped by where it was, the most important first.
//!
//! A room is unread as the sidebar says (the SDK's count, worked out on the
//! device so encrypted rooms count too, or marked unread by hand); muted
//! ones are left out, as they don't count there either. Its unread messages
//! are the ones after our newest read receipt, taken from the event cache:
//! what the device already has, or one page back when it has none.

use std::collections::HashMap;

use matrix_sdk::Room;
use matrix_sdk::deserialized_responses::TimelineEvent;
use matrix_sdk::ruma::events::receipt::{ReceiptThread, ReceiptType};
use matrix_sdk::ruma::UserId;
use serde_json::Value;
use tracing::{info, warn};

use miscord_model::spaces::NotifyLevel;

use crate::notifications::{MessageNotification, describe_message};

/// Messages shown for a room; past this, "and more" and the room itself.
pub const MAX_PER_ROOM: usize = 30;

/// Events asked for when the device has none of a room's in memory.
const PAGE: u16 = 30;

/// Why a room comes where it does in Catch up, most important first.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum UnreadReason {
    /// A DM, or a message that mentions us.
    Direct,
    Mention,
    /// From a VIP, or a VIP conversation.
    Vip,
    /// New replies in a thread we follow.
    Thread,
    /// Anything else, grouped by server.
    #[default]
    Channel,
    /// Unread, but with nothing Miscord can show here: messages it can't
    /// decrypt yet, or from before what the device has.
    Unseen,
    /// Marked unread by hand, with nothing new in it.
    Marked,
}

/// One room's unread messages, oldest first.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct UnreadRoom {
    pub room_id: String,
    pub messages: Vec<MessageNotification>,
    /// There are older unread messages than these: past [`MAX_PER_ROOM`],
    /// or before what the device has.
    pub more: bool,
    /// Marked unread by hand, with nothing new in it.
    pub marked: bool,
    /// With no [`Self::messages`] to show, how many unread ones there are
    /// all the same; 0 otherwise.
    pub unseen: u32,
    pub reason: UnreadReason,
}

/// Where we've read to in a room.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct ReadUpTo {
    pub event_id: Option<String>,
    pub ts: Option<u64>,
}

/// What [`unread_tail`] needs of an event.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Seen<'a> {
    pub event_id: Option<&'a str>,
    pub sender: &'a str,
    pub ts: u64,
}

/// Of `events` (oldest first), the indexes of those after `read`, oldest
/// first, and whether the read point was found among them. Our own
/// message counts as read up to it: we were there to send it.
pub fn unread_tail(events: &[Seen<'_>], read: &ReadUpTo, me: &str) -> (Vec<usize>, bool) {
    let mut out = Vec::new();
    for (i, e) in events.iter().enumerate().rev() {
        let at_receipt = read.event_id.is_some() && e.event_id == read.event_id.as_deref();
        let before_receipt = read.ts.is_some_and(|ts| e.ts <= ts);
        if at_receipt || before_receipt || e.sender == me {
            out.reverse();
            return (out, true);
        }
        out.push(i);
    }
    out.reverse();
    (out, false)
}

/// Our newest read receipt in `room`, public or private, in the main
/// timeline.
async fn read_up_to(room: &Room, me: &UserId) -> ReadUpTo {
    let mut best = ReadUpTo::default();
    for kind in [ReceiptType::Read, ReceiptType::ReadPrivate] {
        for thread in [ReceiptThread::Unthreaded, ReceiptThread::Main] {
            if let Ok(Some((event_id, receipt))) = room.load_user_receipt(kind.clone(), &thread, me).await {
                let ts = receipt.ts.map(|t| u64::from(t.0));
                if best.ts.is_none() || ts > best.ts {
                    best = ReadUpTo { event_id: Some(event_id.to_string()), ts };
                }
            }
        }
    }
    best
}

fn content(event: &TimelineEvent) -> Option<Value> {
    event.raw().get_field::<Value>("content").ok().flatten()
}

/// The message an edit replaces, and its new text.
fn edit_of(event: &TimelineEvent) -> Option<(String, String)> {
    let content = content(event)?;
    if content.pointer("/m.relates_to/rel_type")?.as_str()? != "m.replace" {
        return None;
    }
    let target = content.pointer("/m.relates_to/event_id")?.as_str()?.to_owned();
    let text = content.pointer("/m.new_content/body")?.as_str()?.trim().to_owned();
    Some((target, text))
}

/// Whether `room` belongs in the view at all.
pub fn counts(room: &Room, level: NotifyLevel) -> bool {
    !room.is_space()
        && level != NotifyLevel::Mute
        && (room.num_unread_messages() > 0 || room.is_marked_unread())
        && !crate::read_here::is_read(room)
}

/// `room`'s unread messages; `None` when it has none to show after all.
pub async fn unread_in(room: &Room) -> Option<UnreadRoom> {
    let client = room.client();
    let me = client.user_id()?.to_owned();
    let read = read_up_to(room, &me).await;
    let (cache, _drop) = client.event_cache()?.room(room.room_id()).await.ok()?;
    let mut events = cache.events().await.unwrap_or_default();
    if events.is_empty() {
        if let Err(e) = cache.pagination().run_backwards_once(PAGE).await {
            warn!("unreads in {}: {e}", room.room_id());
        }
        events = cache.events().await.unwrap_or_default();
    }

    let senders: Vec<String> = events
        .iter()
        .map(|e| e.raw().get_field::<String>("sender").ok().flatten().unwrap_or_default())
        .collect();
    let seen: Vec<Seen<'_>> = events
        .iter()
        .enumerate()
        .map(|(i, e)| Seen {
            event_id: e.event_id().map(|id| id.as_str()),
            sender: &senders[i],
            ts: e.timestamp().map(|t| u64::from(t.0)).unwrap_or(0),
        })
        .collect();
    let (tail, reached) = unread_tail(&seen, &read, me.as_str());

    // Edits change what's shown, from their own sender only.
    let mut edits: HashMap<String, (String, String)> = HashMap::new();
    let mut messages = Vec::new();
    for &i in &tail {
        let event = &events[i];
        if let Some((target, text)) = edit_of(event) {
            edits.insert(target, (senders[i].clone(), text));
            continue;
        }
        if let Some(m) = describe_message(room, event.raw()).await {
            messages.push(m);
        }
    }
    for m in &mut messages {
        if let Some(id) = &m.event_id
            && let Some((sender, text)) = edits.get(id)
            && *sender == m.sender_id
        {
            m.body.clone_from(text);
        }
    }

    let mut more = !reached && !messages.is_empty();
    if messages.len() > MAX_PER_ROOM {
        messages.drain(..messages.len() - MAX_PER_ROOM);
        more = true;
    }
    let marked = room.is_marked_unread();
    // Unread all the same, as the sidebar and Catch up's count have it: the
    // room stays, to be opened or marked read, rather than counted and
    // nowhere to be found.
    let unseen = if messages.is_empty() { room.num_unread_messages().min(u64::from(u32::MAX)) as u32 } else { 0 };
    if messages.is_empty() && !marked && unseen == 0 {
        return None;
    }
    if unseen > 0 {
        let undecrypted = tail.iter().filter(|&&i| events[i].kind.is_utd()).count();
        info!(
            room_id = %room.room_id(),
            unseen,
            cached = events.len(),
            after_read = tail.len(),
            undecrypted,
            "unread, with nothing to show in Catch up"
        );
    }
    let mut out = UnreadRoom {
        room_id: room.room_id().to_string(),
        messages,
        more,
        marked,
        unseen,
        reason: Default::default(),
    };
    out.reason = reason(&out, &[]);
    Some(out)
}

/// Why `room` comes where it does; `followed` are the thread roots among
/// its messages that we follow.
pub fn reason(room: &UnreadRoom, followed: &[String]) -> UnreadReason {
    let m = &room.messages;
    if m.is_empty() && room.unseen > 0 {
        UnreadReason::Unseen
    } else if m.is_empty() {
        UnreadReason::Marked
    } else if m.iter().any(|m| m.is_direct) {
        UnreadReason::Direct
    } else if m.iter().any(|m| m.highlight) {
        UnreadReason::Mention
    } else if m.iter().any(|m| m.vip) {
        UnreadReason::Vip
    } else if m.iter().any(|m| m.thread_root.as_ref().is_some_and(|r| followed.contains(r))) {
        UnreadReason::Thread
    } else {
        UnreadReason::Channel
    }
}

fn newest(room: &UnreadRoom) -> u64 {
    room.messages.last().map(|m| m.timestamp).unwrap_or(0)
}

/// The most important first (DMs and mentions, VIPs, followed threads,
/// then channels a server at a time, the server with the newest message
/// first), and within each the newest first; marked by hand last.
pub fn sort(rooms: &mut [UnreadRoom]) {
    let mut server_newest: HashMap<Option<String>, u64> = HashMap::new();
    for r in rooms.iter().filter(|r| r.reason == UnreadReason::Channel) {
        let server = r.messages.last().and_then(|m| m.server_name.clone());
        let at = server_newest.entry(server).or_default();
        *at = (*at).max(newest(r));
    }
    rooms.sort_by_key(|r| {
        let server = match r.reason {
            UnreadReason::Channel => r.messages.last().and_then(|m| m.server_name.clone()),
            _ => None,
        };
        let server_at = match r.reason {
            UnreadReason::Channel => server_newest.get(&server).copied().unwrap_or(0),
            _ => 0,
        };
        (r.reason, std::cmp::Reverse(server_at), server, std::cmp::Reverse(newest(r)))
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    fn seen<'a>(id: &'a str, sender: &'a str, ts: u64) -> Seen<'a> {
        Seen { event_id: Some(id), sender, ts }
    }

    #[test]
    fn messages_after_the_receipt() {
        let events = [seen("$1", "@a:x", 1), seen("$2", "@b:x", 2), seen("$3", "@a:x", 3), seen("$4", "@b:x", 4)];
        let read = ReadUpTo { event_id: Some("$2".into()), ts: None };
        assert_eq!(unread_tail(&events, &read, "@me:x"), (vec![2, 3], true));
    }

    #[test]
    fn our_own_message_reads_up_to_it() {
        let events = [seen("$1", "@a:x", 1), seen("$2", "@me:x", 2), seen("$3", "@a:x", 3)];
        assert_eq!(unread_tail(&events, &ReadUpTo::default(), "@me:x"), (vec![2], true));
    }

    #[test]
    fn a_receipt_on_an_event_we_dont_have_goes_by_time() {
        let events = [seen("$5", "@a:x", 50), seen("$6", "@a:x", 60), seen("$7", "@b:x", 70)];
        let read = ReadUpTo { event_id: Some("$4".into()), ts: Some(55) };
        assert_eq!(unread_tail(&events, &read, "@me:x"), (vec![1, 2], true));
    }

    #[test]
    fn nothing_read_in_what_we_have() {
        let events = [seen("$1", "@a:x", 1), seen("$2", "@b:x", 2)];
        let read = ReadUpTo { event_id: Some("$0".into()), ts: None };
        assert_eq!(unread_tail(&events, &read, "@me:x"), (vec![0, 1], false));
    }

    #[test]
    fn a_room_unread_with_nothing_to_show_comes_after_the_rest_but_before_marked_ones() {
        let mut unseen = room("!u", None);
        unseen.marked = false;
        unseen.unseen = 2;
        unseen.reason = reason(&unseen, &[]);
        assert_eq!(unseen.reason, UnreadReason::Unseen);
        let mut rooms = vec![room("!m", None), unseen, room("!c", Some(5))];
        sort(&mut rooms);
        let order: Vec<&str> = rooms.iter().map(|r| r.room_id.as_str()).collect();
        assert_eq!(order, ["!c", "!u", "!m"]);
    }

    fn room(id: &str, last: Option<u64>) -> UnreadRoom {
        let messages = last
            .map(|ts| {
                vec![MessageNotification {
                    room_id: id.into(),
                    event_id: Some(format!("${ts}")),
                    sender_id: "@a:x".into(),
                    sender_name: "a".into(),
                    sender_avatar: None,
                    room_name: None,
                    is_direct: false,
                    body: "hi".into(),
                    highlight: false,
                    invite: false,
                    timestamp: ts,
                    thread_root: None,
                    server_name: None,
                    conversation_avatar: None,
                    silent: false,
                    cadence: Default::default(),
                    talking: false,
                    active_elsewhere_ms: None,
                    vip: false,
                    join_request: false,
                }]
            })
            .unwrap_or_default();
        let mut r = UnreadRoom {
            room_id: id.into(),
            messages,
            more: false,
            marked: last.is_none(),
            unseen: 0,
            reason: Default::default(),
        };
        r.reason = reason(&r, &[]);
        r
    }

    fn with(mut r: UnreadRoom, f: impl Fn(&mut MessageNotification), followed: &[String]) -> UnreadRoom {
        r.messages.iter_mut().for_each(f);
        r.reason = reason(&r, followed);
        r
    }

    fn server(r: UnreadRoom, name: &str) -> UnreadRoom {
        let name = name.to_owned();
        with(r, move |m| m.server_name = Some(name.clone()), &[])
    }

    #[test]
    fn most_important_first() {
        let followed = ["$root".to_owned()];
        let mut rooms = vec![
            server(room("!games-old", Some(5)), "Games"),
            server(room("!art", Some(40)), "Art"),
            with(room("!thread", Some(1)), |m| m.thread_root = Some("$root".into()), &followed),
            with(room("!unfollowed", Some(50)), |m| m.thread_root = Some("$other".into()), &followed),
            server(room("!games-new", Some(60)), "Games"),
            with(room("!vip", Some(2)), |m| m.vip = true, &[]),
            with(room("!mention", Some(3)), |m| m.highlight = true, &[]),
            with(room("!dm", Some(4)), |m| m.is_direct = true, &[]),
            room("!marked", None),
        ];
        sort(&mut rooms);
        let ids: Vec<_> = rooms.iter().map(|r| r.room_id.as_str()).collect();
        // Games has the newest message, so its channels come first; rooms
        // in no server are a group of their own.
        assert_eq!(
            ids,
            ["!dm", "!mention", "!vip", "!thread", "!games-new", "!games-old", "!unfollowed", "!art", "!marked"]
        );
    }

    #[test]
    fn newest_room_first_marked_last() {
        // All plain channels in no server: newest first.
        let mut rooms = vec![room("!old", Some(10)), room("!marked", None), room("!new", Some(30))];
        sort(&mut rooms);
        let ids: Vec<_> = rooms.iter().map(|r| r.room_id.as_str()).collect();
        assert_eq!(ids, ["!new", "!old", "!marked"]);
    }
}
