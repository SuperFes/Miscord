//! The history part of an account export: the messages of the
//! conversations picked (direct messages, and channels if asked), kept in
//! the export so they can be read without any server, in Miscord or as a
//! web page. They can't be posted again from the new account (they're the
//! old account's, and other people's), so they're kept to read.

use std::collections::{BTreeMap, HashMap};
use std::fmt::Write as _;
use std::sync::atomic::{AtomicU32, AtomicU64, Ordering};
use std::time::Duration;

use matrix_sdk::Room;
use matrix_sdk::room::MessagesOptions;
use matrix_sdk::ruma::UserId;
use matrix_sdk::ruma::api::error::{ErrorKind, LimitExceededErrorData, RetryAfter};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use tracing::warn;

use crate::account_export::AccountArchive;

/// The most messages kept of one conversation; past it, the oldest stay
/// behind and the history says it's not complete.
pub const MOST: usize = 100_000;
const PAGE: u32 = 200;

/// One conversation's messages.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ArchivedHistory {
    pub room_id: String,
    pub name: Option<String>,
    /// Whether it's a direct message.
    #[serde(default)]
    pub direct: bool,
    /// Names by user ID, as they were when it was saved.
    #[serde(default)]
    pub people: BTreeMap<String, String>,
    /// Oldest first.
    pub messages: Vec<ArchivedMessage>,
    /// Whether it goes back to the start (false when it stopped at
    /// [`MOST`], or the server wouldn't give more).
    pub complete: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum MessageKind {
    Text,
    Emote,
    Notice,
    Image,
    Video,
    Audio,
    File,
    Sticker,
    Location,
    /// Encrypted, and no key to it was at hand.
    Unreadable,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ArchivedMessage {
    pub id: String,
    pub sender: String,
    pub ts: u64,
    pub kind: MessageKind,
    /// The text, as last edited, without the quote of what it replies to;
    /// for a file, its caption if any.
    pub body: String,
    /// A file's or picture's name.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub file: Option<String>,
    /// The message it replies to.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub reply_to: Option<String>,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub edited: bool,
}

/// A conversation whose history can go in an export.
#[derive(Debug, Clone)]
pub struct Choice {
    pub room_id: String,
    pub name: String,
    pub direct: bool,
    /// The server it's a channel of, by name.
    pub server: Option<String>,
}

/// How far saving history has got, for showing while it runs.
#[derive(Debug, Default)]
pub struct Progress {
    /// The conversation being saved, from 1.
    pub conversation: AtomicU32,
    pub conversations: AtomicU32,
    /// Messages saved so far, of all of them.
    pub messages: AtomicU64,
}

/// Takes the quote of the message replied to off the front of a body, as
/// clients put it there for apps that don't show replies.
fn without_reply_quote(body: &str) -> &str {
    if !body.starts_with("> ") {
        return body;
    }
    let mut rest = body;
    while let Some(line_end) = rest.find('\n') {
        let line = &rest[..line_end];
        if line.starts_with('>') {
            rest = &rest[line_end + 1..];
        } else {
            break;
        }
    }
    if rest.starts_with('>') {
        return body;
    }
    rest.trim_start_matches('\n')
}

/// What a message event (decrypted, if it was encrypted) says, or None for
/// what isn't a message to keep (an edit, a removed message).
fn message(event: &Value, unreadable: bool) -> Option<ArchivedMessage> {
    let id = event["event_id"].as_str()?.to_owned();
    let sender = event["sender"].as_str()?.to_owned();
    let ts = event["origin_server_ts"].as_u64().unwrap_or_default();
    if unreadable {
        return Some(ArchivedMessage {
            id,
            sender,
            ts,
            kind: MessageKind::Unreadable,
            body: String::new(),
            file: None,
            reply_to: None,
            edited: false,
        });
    }
    let content = &event["content"];
    let relates = &content["m.relates_to"];
    if relates["rel_type"] == "m.replace" {
        return None;
    }
    let kind = match (event["type"].as_str()?, content["msgtype"].as_str()) {
        ("m.sticker", _) => MessageKind::Sticker,
        ("m.room.message", Some("m.text")) => MessageKind::Text,
        ("m.room.message", Some("m.emote")) => MessageKind::Emote,
        ("m.room.message", Some("m.notice")) => MessageKind::Notice,
        ("m.room.message", Some("m.image")) => MessageKind::Image,
        ("m.room.message", Some("m.video")) => MessageKind::Video,
        ("m.room.message", Some("m.audio")) => MessageKind::Audio,
        ("m.room.message", Some("m.file")) => MessageKind::File,
        ("m.room.message", Some("m.location")) => MessageKind::Location,
        // Another kind with a body is still worth its text; a removed
        // message has none.
        ("m.room.message", _) if content["body"].is_string() => MessageKind::Text,
        _ => return None,
    };
    let body = content["body"].as_str().unwrap_or_default();
    let (body, file) = match kind {
        MessageKind::Image | MessageKind::Video | MessageKind::Audio | MessageKind::File | MessageKind::Sticker => {
            // A file's body is its name, unless there's a separate name;
            // then the body is a caption.
            match content["filename"].as_str() {
                Some(name) if name != body => (body.to_owned(), Some(name.to_owned())),
                _ => (String::new(), Some(body.to_owned())),
            }
        }
        _ => (without_reply_quote(body).to_owned(), None),
    };
    Some(ArchivedMessage {
        id,
        sender,
        ts,
        kind,
        body,
        file,
        reply_to: relates["m.in_reply_to"]["event_id"].as_str().map(str::to_owned),
        edited: false,
    })
}

/// An edit's new text, and the message it edits.
fn edit(event: &Value) -> Option<(String, String)> {
    let relates = &event["content"]["m.relates_to"];
    if relates["rel_type"] != "m.replace" {
        return None;
    }
    let body = event["content"]["m.new_content"]["body"].as_str()?;
    Some((relates["event_id"].as_str()?.to_owned(), body.to_owned()))
}

/// Puts the latest edit of each message in its place. `edits` were met
/// newest first, so the first of each is the one to keep.
fn apply_edits(messages: &mut [ArchivedMessage], edits: &HashMap<String, String>) {
    for m in messages {
        if let Some(body) = edits.get(&m.id) {
            if m.file.is_some() {
                m.body = body.clone();
            } else {
                m.body = without_reply_quote(body).to_owned();
            }
            m.edited = true;
        }
    }
}

/// Waits out a rate limit, or says the error is something else.
async fn waited(e: &matrix_sdk::Error) -> bool {
    match e.client_api_error_kind() {
        Some(ErrorKind::LimitExceeded(LimitExceededErrorData { retry_after, .. })) => {
            let wait = match retry_after {
                Some(RetryAfter::Delay(d)) => *d,
                _ => Duration::from_secs(2),
            };
            tokio::time::sleep(wait.min(Duration::from_secs(30))).await;
            true
        }
        _ => false,
    }
}

/// Every message of `room` the server will give, up to [`MOST`],
/// decrypted where a key is at hand.
pub async fn room_history(room: &Room, direct: bool, progress: &Progress) -> ArchivedHistory {
    let mut messages = Vec::new();
    let mut edits = HashMap::new();
    let mut from: Option<String> = None;
    let mut complete = false;
    let mut tries = 0;
    loop {
        let mut options = MessagesOptions::backward().from(from.as_deref());
        options.limit = PAGE.into();
        options.filter.types =
            Some(vec!["m.room.message".to_owned(), "m.room.encrypted".to_owned(), "m.sticker".to_owned()]);
        let page = match room.messages(options).await {
            Ok(page) => page,
            Err(e) if tries < 6 && waited(&e).await => {
                tries += 1;
                continue;
            }
            Err(e) => {
                warn!(room_id = %room.room_id(), "couldn't fetch more of its history to save: {e}");
                break;
            }
        };
        tries = 0;
        for event in &page.chunk {
            let Ok(json) = serde_json::from_str::<Value>(event.raw().json().get()) else { continue };
            let unreadable = json["type"] == "m.room.encrypted";
            if let Some((target, body)) = edit(&json) {
                edits.entry(target).or_insert(body);
            } else if let Some(m) = message(&json, unreadable) {
                messages.push(m);
                progress.messages.fetch_add(1, Ordering::Relaxed);
            }
        }
        match page.end {
            Some(end) if !page.chunk.is_empty() => from = Some(end),
            _ => {
                complete = true;
                break;
            }
        }
        if messages.len() >= MOST {
            break;
        }
    }
    messages.truncate(MOST);
    messages.reverse();
    apply_edits(&mut messages, &edits);
    let mut people = BTreeMap::new();
    for m in &messages {
        if people.contains_key(&m.sender) {
            continue;
        }
        let Ok(user) = UserId::parse(&m.sender) else { continue };
        if let Ok(Some(member)) = room.get_member_no_sync(&user).await
            && let Some(name) = member.display_name()
        {
            people.insert(m.sender.clone(), name.to_owned());
        }
    }
    ArchivedHistory {
        room_id: room.room_id().to_string(),
        name: room.cached_display_name().map(|n| n.to_string()).or_else(|| room.name()),
        direct,
        people,
        messages,
        complete,
    }
}

fn escape(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    for ch in text.chars() {
        match ch {
            '&' => out.push_str("&amp;"),
            '<' => out.push_str("&lt;"),
            '>' => out.push_str("&gt;"),
            '"' => out.push_str("&quot;"),
            '\'' => out.push_str("&#39;"),
            _ => out.push(ch),
        }
    }
    out
}

fn utc(ms: u64) -> (String, String) {
    match jiff::Timestamp::from_millisecond(ms as i64) {
        Ok(t) => (t.strftime("%Y-%m-%d").to_string(), t.strftime("%H:%M").to_string()),
        Err(_) => (String::new(), String::new()),
    }
}

/// What stands in for a message that's a file, or unreadable.
pub fn placeholder(m: &ArchivedMessage) -> Option<String> {
    let name = m.file.as_deref().unwrap_or("a file");
    Some(match m.kind {
        MessageKind::Image => format!("Picture: {name}"),
        MessageKind::Video => format!("Video: {name}"),
        MessageKind::Audio => format!("Audio: {name}"),
        MessageKind::File => format!("File: {name}"),
        MessageKind::Sticker => format!("Sticker: {name}"),
        MessageKind::Unreadable => "Encrypted, and the key to it wasn't on this device".to_owned(),
        _ => return None,
    })
}

const PAGE_STYLE: &str = "\
:root{color-scheme:light dark;--bg:#fff;--text:#1f2023;--muted:#5c5e66;--faint:#8a8c94;--line:#e3e5e8;--quote:#f2f3f5}\
@media (prefers-color-scheme:dark){:root{--bg:#313338;--text:#dbdee1;--muted:#b5bac1;--faint:#80848e;--line:#3f4147;--quote:#2b2d31}}\
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--text);font:15px/1.45 system-ui,sans-serif}\
main{max-width:860px;margin:0 auto;padding:24px 16px 64px}h1{font-size:22px;margin:0 0 4px}h2{font-size:18px;margin:48px 0 4px}\
.muted{color:var(--muted)}.faint{color:var(--faint);font-size:12px}nav ul{padding-left:20px}a{color:#5865f2}\
.day{display:flex;align-items:center;gap:8px;color:var(--faint);font-size:12px;font-weight:600;margin:20px 0 8px}\
.day::before,.day::after{content:'';flex:1;border-top:1px solid var(--line)}\
.m{padding:2px 0;overflow-wrap:anywhere}.who{font-weight:600;margin-top:10px}.who time{font-weight:400;margin-left:6px}\
.body{white-space:pre-wrap}.note{color:var(--muted);font-style:italic}\
.reply{border-left:3px solid var(--line);background:var(--quote);padding:2px 8px;margin:2px 0;color:var(--muted);font-size:13px;white-space:pre-wrap}";

/// Shows times in the reader's own time zone, when the page can run script.
const PAGE_SCRIPT: &str = "document.querySelectorAll('time[datetime]').forEach(function(t){var d=new Date(t.getAttribute('datetime'));\
if(isNaN(d))return;t.textContent=t.dataset.day?d.toLocaleDateString(undefined,{weekday:'long',year:'numeric',month:'long',day:'numeric'})\
:d.toLocaleTimeString(undefined,{hour:'numeric',minute:'2-digit'});});";

fn iso(ms: u64) -> String {
    jiff::Timestamp::from_millisecond(ms as i64).map(|t| t.to_string()).unwrap_or_default()
}

/// The export's history as one web page, to keep and read anywhere.
pub fn web_page(archive: &AccountArchive) -> String {
    let mut out = String::new();
    let owner = escape(&archive.user_id);
    let _ = write!(
        out,
        "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\">\
         <meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">\
         <title>Messages of {owner}</title><style>{PAGE_STYLE}</style></head><body><main>\
         <h1>Messages of {owner}</h1><p class=\"muted\">Saved from Miscord <time datetime=\"{}\" data-day=\"1\">{} UTC</time>.</p>",
        iso(archive.exported_at_ms),
        utc(archive.exported_at_ms).0,
    );
    if archive.history.len() > 1 {
        out.push_str("<nav><ul>");
        for (i, h) in archive.history.iter().enumerate() {
            let _ = write!(
                out,
                "<li><a href=\"#c{i}\">{}</a> <span class=\"faint\">{} messages</span></li>",
                escape(h.name.as_deref().unwrap_or(&h.room_id)),
                h.messages.len()
            );
        }
        out.push_str("</ul></nav>");
    }
    for (i, h) in archive.history.iter().enumerate() {
        let name = |id: &str| escape(h.people.get(id).map_or(id, String::as_str));
        let _ = write!(out, "<section id=\"c{i}\"><h2>{}</h2>", escape(h.name.as_deref().unwrap_or(&h.room_id)));
        if !h.complete {
            out.push_str("<p class=\"faint\">Only the later messages: the earlier ones weren't saved.</p>");
        }
        let by_id: HashMap<&str, &ArchivedMessage> = h.messages.iter().map(|m| (m.id.as_str(), m)).collect();
        let mut last_day = String::new();
        let mut last: Option<&ArchivedMessage> = None;
        for m in &h.messages {
            let (day, time) = utc(m.ts);
            if day != last_day {
                let _ = write!(
                    out,
                    "<div class=\"day\"><time datetime=\"{}\" data-day=\"1\">{day}</time></div>",
                    iso(m.ts)
                );
                last_day = day;
                last = None;
            }
            // Messages from one person close together go under one name.
            let grouped = last.is_some_and(|l| l.sender == m.sender && m.ts.saturating_sub(l.ts) < 7 * 60_000)
                && m.reply_to.is_none();
            out.push_str("<div class=\"m\">");
            if !grouped {
                let _ = write!(
                    out,
                    "<div class=\"who\" title=\"{}\">{}<time class=\"faint\" datetime=\"{}\">{time} UTC</time></div>",
                    escape(&m.sender),
                    name(&m.sender),
                    iso(m.ts)
                );
            }
            if let Some(quoted) = m.reply_to.as_deref().and_then(|r| by_id.get(r)) {
                let text = placeholder(quoted).unwrap_or_else(|| quoted.body.chars().take(200).collect());
                let _ = write!(out, "<div class=\"reply\">{}: {}</div>", name(&quoted.sender), escape(&text));
            }
            if let Some(note) = placeholder(m) {
                let _ = write!(out, "<div class=\"note\">{}</div>", escape(&note));
            }
            if !m.body.is_empty() {
                let text = match m.kind {
                    MessageKind::Emote => format!("* {} {}", name(&m.sender), escape(&m.body)),
                    _ => escape(&m.body),
                };
                let _ = write!(
                    out,
                    "<div class=\"body\">{text}{}</div>",
                    if m.edited { " <span class=\"faint\">(edited)</span>" } else { "" }
                );
            }
            out.push_str("</div>");
            last = Some(m);
        }
        out.push_str("</section>");
    }
    let _ = write!(out, "</main><script>{PAGE_SCRIPT}</script></body></html>");
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn text(id: &str, body: &str) -> Value {
        json!({"event_id": id, "sender": "@mira:x", "origin_server_ts": 1_000, "type": "m.room.message",
               "content": {"msgtype": "m.text", "body": body}})
    }

    #[test]
    fn replies_lose_their_quote() {
        assert_eq!(without_reply_quote("> <@sam:x> hi\n> there\n\nhello"), "hello");
        assert_eq!(without_reply_quote("> just a quote"), "> just a quote");
        assert_eq!(without_reply_quote("plain"), "plain");
    }

    #[test]
    fn edits_take_the_place_of_the_text() {
        let mut messages = vec![message(&text("$a", "teh cat"), false).unwrap()];
        let edit_event = json!({"event_id": "$b", "sender": "@mira:x", "type": "m.room.message", "content": {
            "msgtype": "m.text", "body": "* the cat",
            "m.new_content": {"msgtype": "m.text", "body": "the cat"},
            "m.relates_to": {"rel_type": "m.replace", "event_id": "$a"}}});
        assert!(message(&edit_event, false).is_none(), "an edit isn't a message of its own");
        let edits = HashMap::from([edit(&edit_event).unwrap()]);
        apply_edits(&mut messages, &edits);
        assert_eq!(messages[0].body, "the cat");
        assert!(messages[0].edited);
    }

    #[test]
    fn files_keep_their_names_and_removed_messages_go() {
        let picture = json!({"event_id": "$p", "sender": "@mira:x", "type": "m.room.message",
            "content": {"msgtype": "m.image", "body": "look!", "filename": "cat.png"}});
        let m = message(&picture, false).unwrap();
        assert_eq!((m.kind, m.body.as_str(), m.file.as_deref()), (MessageKind::Image, "look!", Some("cat.png")));
        let removed = json!({"event_id": "$r", "sender": "@mira:x", "type": "m.room.message", "content": {}});
        assert!(message(&removed, false).is_none());
    }

    #[test]
    fn the_page_escapes_what_people_wrote() {
        let archive = AccountArchive {
            user_id: "@sam:x".into(),
            exported_at_ms: 0,
            profile: BTreeMap::new(),
            account_data: BTreeMap::new(),
            rooms: Vec::new(),
            room_keys: None,
            identity_key: None,
            history: vec![ArchivedHistory {
                room_id: "!dm:x".into(),
                name: Some("Mira".into()),
                direct: true,
                people: BTreeMap::from([("@mira:x".into(), "Mira".into())]),
                messages: vec![message(&text("$a", "<script>alert(1)</script>"), false).unwrap()],
                complete: true,
            }],
        };
        let page = web_page(&archive);
        assert!(page.contains("&lt;script&gt;alert(1)&lt;/script&gt;"));
        assert!(!page.contains("<script>alert"));
        assert!(page.contains(">Mira<"));
    }
}
