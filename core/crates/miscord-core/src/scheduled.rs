//! Messages sent later: written now, sent at a time picked for them.
//!
//! The homeserver holds them as delayed events ([MSC4140]), so they go out
//! with Miscord closed. They're prepared as any message is, encrypted
//! included, when they're scheduled: someone who joins an encrypted room
//! before one goes out won't be able to read it. A homeserver without
//! delayed events, or whose longest delay is shorter than asked for, leaves
//! them to this device, which sends them while Miscord is running ("held").
//!
//! Our delayed events are listed from the homeserver each time, so every
//! device sees the same list; encrypted ones are decrypted here to show
//! what they say, which works since we hold the keys to what we sent.
//!
//! [MSC4140]: https://github.com/matrix-org/matrix-spec-proposals/pull/4140

use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use matrix_sdk::reqwest::Url;
use matrix_sdk::room::reply::{EnforceThread, Reply};
use matrix_sdk::ruma::events::relation::Thread;
use matrix_sdk::ruma::events::room::message::{
    AddMentions, Relation, ReplyWithinThread, RoomMessageEventContent, RoomMessageEventContentWithoutRelation,
};
use matrix_sdk::ruma::serde::Raw;
use matrix_sdk::ruma::{OwnedEventId, OwnedRoomId};
use matrix_sdk::{Client, Room};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use tracing::{debug, warn};

use crate::session::{Error, Result};

const MESSAGE: &str = "m.room.message";
const ENCRYPTED: &str = "m.room.encrypted";
const UNSTABLE: &str = "org.matrix.msc4140";

/// The file held messages are kept in, in the session's data folder.
const HELD_FILE: &str = "scheduled.json";

/// The prefix of a held message's ID, which tells it from a delay ID.
const HELD: &str = "held:";

/// A message waiting to be sent.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Scheduled {
    /// The homeserver's delay ID, or one of ours for a held message.
    pub id: String,
    pub room_id: String,
    /// When it goes out, in milliseconds since the epoch.
    pub send_at_ms: u64,
    /// Its text, as notifications show it: `None` when it couldn't be
    /// decrypted (from a device that has since lost the keys).
    pub body: Option<String>,
    /// The message it replies to.
    pub reply_to: Option<String>,
    /// The thread it goes in.
    pub thread: Option<String>,
    /// Kept by the homeserver; otherwise on this device, which must be
    /// running to send it.
    pub on_server: bool,
}

impl Scheduled {
    fn from_content(id: String, room_id: String, send_at_ms: u64, content: Option<&Value>, on_server: bool) -> Self {
        let relates = content.map(|c| &c["m.relates_to"]);
        let thread = relates
            .filter(|r| r["rel_type"] == "m.thread")
            .and_then(|r| r["event_id"].as_str())
            .map(str::to_owned);
        // In a thread, the reply fallback names the latest message unless
        // it's a real reply.
        let reply_to = relates
            .filter(|r| thread.is_none() || r["is_falling_back"] != true)
            .and_then(|r| r["m.in_reply_to"]["event_id"].as_str())
            .map(str::to_owned);
        let body = content.map(|c| c["body"].as_str().unwrap_or_default().to_owned());
        Self { id, room_id, send_at_ms, body, reply_to, thread, on_server }
    }
}

/// A message this device sends when it's due.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
struct HeldMessage {
    id: String,
    room_id: String,
    send_at_ms: u64,
    /// The event's type: a message, or a poll's end.
    #[serde(default = "message_type")]
    kind: String,
    /// `m.room.message` content, relations included, unencrypted until it's sent.
    content: Value,
}

fn message_type() -> String {
    MESSAGE.to_owned()
}

/// The messages this device holds, and wakes their sender when they change.
#[derive(Debug)]
pub struct Held {
    path: PathBuf,
    messages: Mutex<Vec<HeldMessage>>,
    changed: tokio::sync::Notify,
    running: std::sync::atomic::AtomicBool,
    /// Ones being sent right now: by the loop as they came due, or by
    /// Send now. Kept on disk until they've gone, so a crash meanwhile
    /// loses nothing.
    sending: Mutex<std::collections::HashSet<String>>,
}

/// A held message claimed for sending; let go when dropped.
struct Sending<'a> {
    held: &'a Held,
    id: String,
}

impl Drop for Sending<'_> {
    fn drop(&mut self) {
        self.held.sending.lock().unwrap().remove(&self.id);
    }
}

impl Held {
    pub fn load(data_dir: &Path) -> Self {
        let path = data_dir.join(HELD_FILE);
        let messages = std::fs::read(&path).ok().and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or_default();
        Self {
            path,
            messages: Mutex::new(messages),
            changed: tokio::sync::Notify::new(),
            running: std::sync::atomic::AtomicBool::new(false),
            sending: Mutex::default(),
        }
    }

    fn save(&self, messages: &[HeldMessage]) {
        let write = serde_json::to_vec(messages).map_err(std::io::Error::other).and_then(|b| {
            let tmp = self.path.with_extension("json.tmp");
            std::fs::write(&tmp, b)?;
            std::fs::rename(&tmp, &self.path)
        });
        if let Err(e) = write {
            warn!("couldn't save the messages to send later: {e}");
        }
    }

    fn edit<T>(&self, f: impl FnOnce(&mut Vec<HeldMessage>) -> T) -> T {
        let mut messages = self.messages.lock().unwrap();
        let out = f(&mut messages);
        self.save(&messages);
        drop(messages);
        self.changed.notify_one();
        out
    }

    fn list(&self) -> Vec<HeldMessage> {
        self.messages.lock().unwrap().clone()
    }

    fn add(&self, room_id: &str, kind: &str, send_at_ms: u64, content: Value) -> HeldMessage {
        let held = HeldMessage {
            id: format!("{HELD}{}", new_id()),
            room_id: room_id.to_owned(),
            send_at_ms,
            kind: kind.to_owned(),
            content,
        };
        self.edit(|m| m.push(held.clone()));
        held
    }

    /// Claims a message for sending, unless it's being sent already.
    fn claim(&self, id: &str) -> Option<Sending<'_>> {
        self.sending.lock().unwrap().insert(id.to_owned()).then(|| Sending {
            held: self,
            id: id.to_owned(),
        })
    }

    fn is_sending(&self, id: &str) -> bool {
        self.sending.lock().unwrap().contains(id)
    }

    fn take(&self, id: &str) -> Option<HeldMessage> {
        self.edit(|m| m.iter().position(|h| h.id == id).map(|i| m.remove(i)))
    }

    /// Sends held messages as they come due, for as long as the client
    /// lives. Ones due while Miscord was closed go out as it starts.
    pub fn start(self: &Arc<Self>, client: &Client) {
        if self.running.swap(true, std::sync::atomic::Ordering::SeqCst) {
            return;
        }
        let held = self.clone();
        let client = client.clone();
        tokio::spawn(async move {
            loop {
                let now = now_ms();
                let due: Vec<HeldMessage> = held.list().into_iter().filter(|h| h.send_at_ms <= now).collect();
                for message in due {
                    // Send now has it.
                    let Some(_claim) = held.claim(&message.id) else {
                        continue;
                    };
                    match send_held(&client, &message).await {
                        Ok(()) => {
                            held.take(&message.id);
                        }
                        // Left for the next try: offline, most likely.
                        Err(SendFailure::Retry(e)) => {
                            debug!(id = message.id, "a message to send later will be tried again: {e}");
                        }
                        Err(SendFailure::Drop(e)) => {
                            warn!(id = message.id, "a message to send later can't be sent: {e}");
                            held.take(&message.id);
                        }
                    }
                }
                let next = held.list().iter().map(|h| h.send_at_ms).min();
                // Failures due already come round again in a while.
                let wait = match next {
                    Some(at) if at > now_ms() => Duration::from_millis(at - now_ms()),
                    Some(_) => Duration::from_secs(30),
                    None => Duration::from_secs(3600),
                };
                let _ = tokio::time::timeout(wait, held.changed.notified()).await;
            }
        });
    }
}

enum SendFailure {
    Retry(String),
    Drop(String),
}

async fn send_held(client: &Client, message: &HeldMessage) -> std::result::Result<(), SendFailure> {
    let room_id = OwnedRoomId::try_from(message.room_id.as_str()).map_err(|e| SendFailure::Drop(e.to_string()))?;
    // Left the room since, or it's gone: nowhere to send it.
    let room = match client.get_room(&room_id) {
        Some(room) if room.state() == matrix_sdk::RoomState::Joined => room,
        Some(_) => return Err(SendFailure::Drop("no longer in the room".into())),
        None => return Err(SendFailure::Retry("room not known yet".into())),
    };
    room.send_raw(&message.kind, &message.content).await.map(|_| ()).map_err(|e| SendFailure::Retry(e.to_string()))
}

fn now_ms() -> u64 {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_millis() as u64).unwrap_or(0)
}

fn new_id() -> String {
    let mut bytes = [0u8; 8];
    let _ = getrandom::fill(&mut bytes);
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

/// Where a message goes in its room: a reply, a thread, or neither.
#[derive(Debug, Clone, Default)]
pub struct Placement {
    pub reply_to: Option<OwnedEventId>,
    pub thread: Option<OwnedEventId>,
}

/// `content` with the relations `placement` asks for, as the timeline
/// would add them sending it now.
pub async fn place(
    room: &Room,
    content: RoomMessageEventContentWithoutRelation,
    placement: &Placement,
) -> Result<RoomMessageEventContent> {
    let reply = match (&placement.reply_to, &placement.thread) {
        (Some(id), thread) => Some(Reply {
            event_id: id.clone(),
            enforce_thread: if thread.is_some() {
                EnforceThread::Threaded(ReplyWithinThread::Yes)
            } else {
                EnforceThread::MaybeThreaded
            },
            add_mentions: AddMentions::Yes,
        }),
        (None, Some(_)) => None,
        (None, None) => return Ok(content.with_relation(None)),
    };
    match reply {
        Some(reply) => room.make_reply_event(content, reply).await.map_err(|e| Error::Timeline(e.to_string())),
        None => {
            let root = placement.thread.clone().expect("matched above");
            // The fallback for clients without threads points at the root;
            // which message is latest by then can't be known.
            Ok(content.with_relation(Some(Relation::Thread(Thread::plain(root.clone(), root)))))
        }
    }
}

/// Schedules `content` (relations included) to go out in `room` at
/// `send_at_ms`, on the homeserver where it can, otherwise held here.
pub async fn schedule(room: &Room, held: &Held, content: Value, send_at_ms: u64) -> Result<Scheduled> {
    schedule_event(room, held, MESSAGE, content, send_at_ms).await
}

/// The same for an event of any `kind`, such as a poll's end.
pub async fn schedule_event(room: &Room, held: &Held, kind: &str, content: Value, send_at_ms: u64) -> Result<Scheduled> {
    let delay = Duration::from_millis(send_at_ms.saturating_sub(now_ms()).max(1000));
    let room_id = room.room_id().to_string();
    match room.send_raw(kind, &content).into_delayed(delay).await {
        Ok(response) => Ok(Scheduled::from_content(response.delay_id, room_id, send_at_ms, Some(&content), true)),
        Err(e) if server_cannot(&e) => {
            debug!("the homeserver can't send this later ({e}); this device will");
            let message = held.add(&room_id, kind, send_at_ms, content);
            Ok(Scheduled::from_content(message.id, room_id, send_at_ms, Some(&message.content), false))
        }
        Err(e) => Err(e.into()),
    }
}

/// The homeserver has no delayed events, or not for that long.
fn server_cannot(e: &matrix_sdk::Error) -> bool {
    use matrix_sdk::ruma::api::error::ErrorKind;
    let status = e.as_client_api_error().map(|e| e.status_code.as_u16());
    matches!(status, Some(404 | 405))
        || matches!(e.client_api_error_kind(), Some(ErrorKind::DelayTooLarge | ErrorKind::Unrecognized))
        // Synapse knows them but has them turned off (no
        // max_event_delay_duration): a 403 that says so, unlike one for
        // not being allowed to post.
        || (status == Some(403) && disabled_message(&e.to_string()))
}

fn disabled_message(text: &str) -> bool {
    let text = text.to_lowercase();
    text.contains("delayed event") && text.contains("disabled")
}

/// The homeserver's delayed-events API, which matrix-sdk doesn't wrap
/// beyond sending one.
async fn request(client: &Client, method: &str, path: &[&str], body: Option<Value>) -> Result<Value> {
    let mut url = Url::parse(client.homeserver().as_str()).map_err(|e| Error::Timeline(e.to_string()))?;
    url.path_segments_mut()
        .map_err(|_| Error::Timeline("bad homeserver URL".into()))?
        .pop_if_empty()
        .extend(["_matrix", "client", "unstable", UNSTABLE, "delayed_events"])
        .extend(path);
    let token = client.access_token().ok_or(Error::NotLoggedIn)?;
    let http = crate::net::http();
    let request = match method {
        "GET" => http.get(url),
        _ => http.post(url).header("Content-Type", "application/json").body(body.unwrap_or(json!({})).to_string()),
    };
    let failed = |e: matrix_sdk::reqwest::Error| Error::Timeline(format!("scheduled messages: {e}"));
    let response = request.bearer_auth(token).send().await.map_err(failed)?;
    let status = response.status();
    let json: Value = serde_json::from_slice(&response.bytes().await.map_err(failed)?).unwrap_or(Value::Null);
    if !status.is_success() {
        return Err(Error::Timeline(format!(
            "scheduled messages: {status}: {} {}",
            json["errcode"].as_str().unwrap_or(""),
            json["error"].as_str().unwrap_or("")
        )));
    }
    Ok(json)
}

/// Every message waiting to go out, on the homeserver and held here,
/// soonest first; only `room_id`'s with one.
pub async fn list(client: &Client, held: &Held, room_id: Option<&str>) -> Result<Vec<Scheduled>> {
    let mut out = Vec::new();
    // A homeserver without delayed events has none to list.
    let delayed = match request(client, "GET", &[], None).await {
        Ok(json) => json["delayed_events"].as_array().cloned().unwrap_or_default(),
        Err(e) => {
            debug!("no delayed events listed: {e}");
            Vec::new()
        }
    };
    for event in delayed {
        // State (a call's delayed leave) isn't a message.
        if !event["state_key"].is_null() {
            continue;
        }
        let kind = event["type"].as_str().unwrap_or_default();
        let (Some(id), Some(room)) = (event["delay_id"].as_str(), event["room_id"].as_str()) else { continue };
        if room_id.is_some_and(|r| r != room) {
            continue;
        }
        let since = event["running_since"].as_u64().unwrap_or_else(now_ms);
        let send_at = since + event["delay"].as_u64().unwrap_or(0);
        let content = match kind {
            MESSAGE => Some(event["content"].clone()),
            ENCRYPTED => match decrypt(client, room, id, since, &event["content"]).await {
                Some((MESSAGE, content)) => Some(content),
                // Something else we scheduled encrypted.
                Some(_) => continue,
                None => None,
            },
            _ => continue,
        };
        // Only messages: other delayed events (reminders later) aren't these.
        if content.as_ref().is_some_and(|c| c["msgtype"].is_null()) {
            continue;
        }
        out.push(Scheduled::from_content(id.to_owned(), room.to_owned(), send_at, content.as_ref(), true));
    }
    for h in held.list() {
        if h.kind == MESSAGE && room_id.is_none_or(|r| r == h.room_id) {
            out.push(Scheduled::from_content(h.id, h.room_id, h.send_at_ms, Some(&h.content), false));
        }
    }
    out.sort_by_key(|s| s.send_at_ms);
    Ok(out)
}

/// What a delayed event we encrypted says: its type and content.
async fn decrypt(client: &Client, room_id: &str, delay_id: &str, since: u64, content: &Value) -> Option<(&'static str, Value)> {
    let room = client.get_room(&OwnedRoomId::try_from(room_id).ok()?)?;
    let me = client.user_id()?;
    // Shaped as the event it will be, to hand to the decryption.
    let event = json!({
        "type": ENCRYPTED,
        "content": content,
        "sender": me,
        "room_id": room_id,
        "event_id": format!("$scheduled-{delay_id}"),
        "origin_server_ts": since,
    });
    let raw: Raw<matrix_sdk::ruma::events::room::encrypted::OriginalSyncRoomEncryptedEvent> =
        Raw::new(&event).ok()?.cast_unchecked();
    let decrypted = match room.decrypt_event(&raw, None).await {
        Ok(decrypted) => decrypted,
        Err(e) => {
            debug!(delay_id, "couldn't decrypt a scheduled message: {e}");
            return None;
        }
    };
    let json: Value = decrypted.raw().deserialize_as().ok()?;
    let kind = if json["type"] == MESSAGE { MESSAGE } else { "other" };
    Some((kind, json["content"].clone()))
}

/// The content a scheduled message will send, relations included, if
/// it can be read here.
async fn content_of(client: &Client, held: &Held, id: &str) -> Result<(String, Option<Value>)> {
    if id.starts_with(HELD) {
        let h = held.list().into_iter().find(|h| h.id == id).ok_or_else(gone)?;
        return Ok((h.room_id, Some(h.content)));
    }
    let json = request(client, "GET", &[], None).await?;
    let event = json["delayed_events"]
        .as_array()
        .and_then(|a| a.iter().find(|e| e["delay_id"] == id).cloned())
        .ok_or_else(gone)?;
    let room = event["room_id"].as_str().unwrap_or_default().to_owned();
    let content = match event["type"].as_str() {
        Some(MESSAGE) => Some(event["content"].clone()),
        _ => {
            let since = event["running_since"].as_u64().unwrap_or_else(now_ms);
            decrypt(client, &room, id, since, &event["content"]).await.map(|(_, c)| c)
        }
    };
    Ok((room, content))
}

fn sending() -> Error {
    Error::Invalid("That message is being sent now.".into())
}

fn gone() -> Error {
    Error::Invalid("That message has already been sent or cancelled.".into())
}

/// Don't send it.
pub async fn cancel(client: &Client, held: &Held, id: &str) -> Result<()> {
    if id.starts_with(HELD) {
        if held.is_sending(id) {
            return Err(sending());
        }
        return held.take(id).map(|_| ()).ok_or_else(gone);
    }
    update(client, id, "cancel").await
}

/// Send it now instead.
pub async fn send_now(client: &Client, held: &Held, id: &str) -> Result<()> {
    if id.starts_with(HELD) {
        let message = held.list().into_iter().find(|h| h.id == id).ok_or_else(gone)?;
        // Going out already, as it came due: once is enough.
        let _claim = held.claim(id).ok_or_else(sending)?;
        return match send_held(client, &message).await {
            Ok(()) => held.take(id).map(|_| ()).ok_or_else(gone),
            Err(SendFailure::Retry(e) | SendFailure::Drop(e)) => Err(Error::Timeline(e)),
        };
    }
    update(client, id, "send").await
}

/// The newer form of the API has an endpoint per action; Synapse's
/// takes the action in the body.
async fn update(client: &Client, id: &str, action: &str) -> Result<()> {
    match request(client, "POST", &[id], Some(json!({ "action": action }))).await {
        Ok(_) => Ok(()),
        Err(first) => request(client, "POST", &[id, action], None).await.map(|_| ()).map_err(|_| first),
    }
}

/// Changes a scheduled message's text (with `content`, new message
/// content without relations) or time: schedules the new one, then cancels
/// the old, so nothing's lost if either fails.
pub async fn reschedule(
    client: &Client,
    held: &Held,
    id: &str,
    content: Option<RoomMessageEventContentWithoutRelation>,
    send_at_ms: u64,
) -> Result<Scheduled> {
    let (room_id, old) = content_of(client, held, id).await?;
    let old = old.ok_or_else(|| {
        Error::Invalid("This message can't be read on this device, so it can only be sent now or cancelled.".into())
    })?;
    let new = match content {
        Some(content) => {
            let mut json = serde_json::to_value(content.with_relation(None))?;
            if !old["m.relates_to"].is_null() {
                json["m.relates_to"] = old["m.relates_to"].clone();
            }
            json
        }
        None => old,
    };
    let room = client.get_room(&OwnedRoomId::try_from(room_id.as_str())?).ok_or(Error::UnknownRoom(room_id))?;
    let scheduled = schedule(&room, held, new, send_at_ms).await?;
    if let Err(e) = cancel(client, held, id).await {
        // Both would go out: take the new one back.
        let _ = cancel(client, held, &scheduled.id).await;
        return Err(e);
    }
    Ok(scheduled)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_reply_and_thread_from_content() {
        let reply = json!({"body": "hi", "msgtype": "m.text", "m.relates_to": {"m.in_reply_to": {"event_id": "$a"}}});
        let s = Scheduled::from_content("d".into(), "!r".into(), 5, Some(&reply), true);
        assert_eq!((s.reply_to.as_deref(), s.thread.as_deref(), s.body.as_deref()), (Some("$a"), None, Some("hi")));

        let in_thread = json!({"body": "x", "m.relates_to": {"rel_type": "m.thread", "event_id": "$root",
            "is_falling_back": true, "m.in_reply_to": {"event_id": "$root"}}});
        let s = Scheduled::from_content("d".into(), "!r".into(), 5, Some(&in_thread), true);
        assert_eq!((s.reply_to.as_deref(), s.thread.as_deref()), (None, Some("$root")));

        let reply_in_thread = json!({"body": "x", "m.relates_to": {"rel_type": "m.thread", "event_id": "$root",
            "is_falling_back": false, "m.in_reply_to": {"event_id": "$b"}}});
        let s = Scheduled::from_content("d".into(), "!r".into(), 5, Some(&reply_in_thread), true);
        assert_eq!((s.reply_to.as_deref(), s.thread.as_deref()), (Some("$b"), Some("$root")));

        let unreadable = Scheduled::from_content("d".into(), "!r".into(), 5, None, true);
        assert_eq!(unreadable.body, None);
    }

    #[test]
    fn a_server_with_delayed_events_turned_off_is_told_from_a_refusal_to_post() {
        assert!(disabled_message(
            "the server returned an error: [403 / M_FORBIDDEN] Sending delayed events is disabled on this homeserver"
        ));
        assert!(!disabled_message("the server returned an error: [403 / M_FORBIDDEN] You don't have permission to post"));
    }

    #[test]
    fn a_held_message_is_sent_once_at_a_time() {
        let dir = std::env::temp_dir().join(format!("miscord-held-{}", new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let held = Held::load(&dir);
        let message = held.add("!r:x", MESSAGE, 0, json!({"body": "hi"}));
        let claim = held.claim(&message.id).unwrap();
        assert!(held.claim(&message.id).is_none());
        assert!(held.is_sending(&message.id));
        drop(claim);
        assert!(held.claim(&message.id).is_some());
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn held_messages_survive_a_restart() {
        let dir = std::env::temp_dir().join(format!("miscord-held-{}", new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let held = Held::load(&dir);
        let a = held.add("!r:x", MESSAGE, 10, json!({"body": "a", "msgtype": "m.text"}));
        held.add("!r:x", MESSAGE, 20, json!({"body": "b", "msgtype": "m.text"}));
        assert!(a.id.starts_with(HELD));
        let again = Held::load(&dir);
        assert_eq!(again.list().len(), 2);
        assert_eq!(again.take(&a.id).map(|h| h.send_at_ms), Some(10));
        assert_eq!(Held::load(&dir).list().len(), 1);
        let _ = std::fs::remove_dir_all(dir);
    }
}
