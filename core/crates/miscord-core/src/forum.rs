//! Forum channels, as Discord's: a channel of posts, each a thread with a
//! title and some of the channel's tags, the most recently active first.
//!
//! No MSC has forums, so a forum is an ordinary room with
//! `com.miscord.forum` state, `{"tags": [{"id", "name", "emoji"?}]}`, and
//! each post an ordinary thread root: an `m.text` message whose body starts
//! with its title in bold, so it reads the same in any app, carrying
//! `com.miscord.forum_post: {"title", "tags": [id, …]}` for us. Replies are
//! the thread's (`m.thread`), so other apps show a forum as a channel of
//! threads. A post with a picture is an `m.image` instead, its caption
//! (MSC2530) the same bold title and text; `"gallery": true` in the state
//! lays the forum out as a grid of those pictures, as Discord's media
//! channels.

use std::collections::BTreeSet;
use std::sync::Arc;

use futures_util::{Stream, StreamExt};
use matrix_sdk::Room;
use matrix_sdk::ruma::events::room::message::{MessageType, RoomMessageEventContent};
use matrix_sdk::ruma::events::{AnyInitialStateEvent, AnySyncTimelineEvent, StateEventType, TimelineEventType};
use matrix_sdk::ruma::room_version_rules::RoomVersionRules;
use matrix_sdk::ruma::serde::Raw;
use matrix_sdk_ui::timeline::{
    EventTimelineItem, RoomExt as _, Timeline, TimelineDetails, TimelineEventItemId, TimelineFocus, TimelineItem,
};
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};

use crate::session::{Error, Result};
use crate::timeline::{ThreadEvent, display_name, profile, summary};

pub const EVENT: &str = "com.miscord.forum";
pub const POST_FIELD: &str = "com.miscord.forum_post";

/// Most tags a forum has, as Discord's.
pub const MAX_TAGS: usize = 20;
/// Longest tag name, as Discord's.
pub const MAX_TAG_CHARS: usize = 20;
/// Most tags on one post, as Discord's.
pub const MAX_POST_TAGS: usize = 5;
/// Longest title, as Discord's.
pub const MAX_TITLE_CHARS: usize = 100;
/// How much of a post's message its card shows.
const EXCERPT_CHARS: usize = 200;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Tag {
    /// Kept when it's renamed, so posts keep it.
    pub id: String,
    pub name: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub emoji: Option<String>,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Forum {
    #[serde(default)]
    pub tags: Vec<Tag>,
    /// Shown as a grid of its posts' pictures rather than a list.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub gallery: bool,
}

fn one_line(s: &str) -> String {
    s.split_whitespace().collect::<Vec<_>>().join(" ")
}

/// The forum `content` describes, tidied: tags named, each once, at most
/// [`MAX_TAGS`]. `None` where it's no forum (empty content, as it's left
/// once turned off).
pub fn from_content(content: &Value) -> Option<Forum> {
    let object = content.as_object().filter(|o| !o.is_empty())?;
    let mut seen = BTreeSet::new();
    let tags = object
        .get("tags")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(|t| serde_json::from_value::<Tag>(t.clone()).ok())
        .filter_map(|t| {
            let name: String = one_line(&t.name).chars().take(MAX_TAG_CHARS).collect();
            let id = t.id.trim().to_owned();
            (!name.is_empty() && !id.is_empty() && seen.insert(id.clone())).then(|| Tag {
                id,
                name,
                emoji: t.emoji.map(|e| e.trim().to_owned()).filter(|e| !e.is_empty()),
            })
        })
        .take(MAX_TAGS)
        .collect();
    Some(Forum { tags, gallery: object.get("gallery") == Some(&Value::Bool(true)) })
}

/// `room`'s forum as sync last brought it, or straight from the homeserver
/// where sync hasn't (sliding sync brings none of our state); `None` if
/// it's no forum.
pub async fn forum(room: &Room) -> Option<Forum> {
    let content = match crate::servers::stored_content(room, EVENT).await {
        Some(content) => content,
        None => crate::servers::fetched_content(&room.client(), room.room_id(), EVENT)
            .await
            .ok()?,
    };
    from_content(&Value::Object(content))
}

/// Whether sync's brought `room`'s forum state: a forum, as far as the
/// store knows, without asking the homeserver.
pub async fn stored(room: &Room) -> bool {
    crate::servers::stored_content(room, EVENT)
        .await
        .is_some_and(|c| from_content(&Value::Object(c)).is_some())
}

/// The state that makes a new channel a forum with `forum`'s tags.
pub fn initial_state(forum: &Forum) -> Result<Raw<AnyInitialStateEvent>> {
    Ok(Raw::new(&json!({ "type": EVENT, "state_key": "", "content": forum }))?.cast_unchecked())
}

/// Checks `forum`'s tags as they're saved: named, short enough, not too
/// many. Ids are made for new ones from their names.
pub fn checked(forum: &Forum) -> Result<Forum> {
    if forum.tags.len() > MAX_TAGS {
        return Err(Error::Invalid(format!("a forum has at most {MAX_TAGS} tags")));
    }
    let mut ids = BTreeSet::new();
    let mut tags = Vec::new();
    for tag in &forum.tags {
        let name = one_line(&tag.name);
        if name.is_empty() {
            return Err(Error::Invalid("A tag needs a name.".to_owned()));
        }
        if name.chars().count() > MAX_TAG_CHARS {
            return Err(Error::Invalid(format!(
                "a tag's name is at most {MAX_TAG_CHARS} characters"
            )));
        }
        let mut id = if tag.id.trim().is_empty() {
            slug(&name)
        } else {
            tag.id.trim().to_owned()
        };
        while !ids.insert(id.clone()) {
            id.push('_');
        }
        tags.push(Tag {
            id,
            name,
            emoji: tag.emoji.clone().filter(|e| !e.trim().is_empty()),
        });
    }
    Ok(Forum { tags, gallery: forum.gallery })
}

fn slug(name: &str) -> String {
    let s: String = name
        .to_lowercase()
        .chars()
        .map(|c| if c.is_alphanumeric() { c } else { '-' })
        .collect();
    let s = s.split('-').filter(|p| !p.is_empty()).collect::<Vec<_>>().join("-");
    if s.is_empty() { "tag".to_owned() } else { s }
}

/// Makes `room` a forum with `forum`'s tags, or changes its tags.
pub async fn set_forum(room: &Room, forum: &Forum) -> Result<()> {
    let forum = checked(forum)?;
    let allowed = match room.power_levels().await {
        Ok(levels) => {
            let me = room.client().user_id().ok_or(Error::NotLoggedIn)?.to_owned();
            levels.user_can_send_state(&me, StateEventType::from(EVENT))
        }
        Err(_) => true,
    };
    if !allowed {
        return Err(Error::Invalid(
            "You don't have permission to change this forum's tags.".to_owned(),
        ));
    }
    room.send_state_event_raw(EVENT, "", serde_json::to_value(&forum)?)
        .await?;
    Ok(())
}

/// `text` on one line without Markdown's marks: emphasis, code, quotes and
/// headings, and the `\\`s escaping others.
fn plain(text: &str) -> String {
    let mut out = String::new();
    let mut chars = text.chars();
    while let Some(c) = chars.next() {
        match c {
            '\\' => {
                if let Some(next) = chars.next() {
                    out.push(next);
                }
            }
            '*' | '`' | '~' => {}
            _ => out.push(c),
        }
    }
    one_line(&out)
        .split(' ')
        .filter(|w| !w.chars().all(|c| c == '#' || c == '>') || w.is_empty())
        .collect::<Vec<_>>()
        .join(" ")
}

/// What a post says of itself beyond its message.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct PostMeta {
    pub title: String,
    pub tags: Vec<String>,
    /// The start of its message, after the title.
    pub excerpt: String,
}

/// `\`s before what Markdown would take for formatting in a title.
pub(crate) fn escape(title: &str) -> String {
    let mut out = String::new();
    for c in title.chars() {
        if "\\`*_{}[]<>()#+-.!|~".contains(c) {
            out.push('\\');
        }
        out.push(c);
    }
    out
}

/// A post's title checked, and its tags: those the forum has, each once.
fn post_parts(title: &str, tags: &[String], forum: &Forum) -> Result<(String, Vec<String>)> {
    let title = one_line(title);
    if title.is_empty() {
        return Err(Error::Invalid("A post needs a title.".to_owned()));
    }
    if title.chars().count() > MAX_TITLE_CHARS {
        return Err(Error::Invalid(format!(
            "a post's title is at most {MAX_TITLE_CHARS} characters"
        )));
    }
    let known: BTreeSet<&str> = forum.tags.iter().map(|t| t.id.as_str()).collect();
    let mut picked = Vec::new();
    for tag in tags {
        if known.contains(tag.as_str()) && !picked.contains(tag) {
            picked.push(tag.clone());
        }
    }
    if picked.len() > MAX_POST_TAGS {
        return Err(Error::Invalid(format!("a post has at most {MAX_POST_TAGS} tags")));
    }
    Ok((title, picked))
}

/// A post's message as Markdown: its title in bold, then `text`.
fn post_markdown(title: &str, text: &str) -> String {
    match text.trim() {
        "" => format!("**{}**", escape(title)),
        text => format!("**{}**\n\n{text}", escape(title)),
    }
}

/// A new post's message: its title in bold, then `text` (Markdown), with
/// the title and tags for us.
pub fn post_content(title: &str, text: &str, tags: &[String], forum: &Forum) -> Result<Value> {
    let (title, picked) = post_parts(title, tags, forum)?;
    let markdown = post_markdown(&title, text);
    let (content, mentions) = crate::compose::Draft::from(markdown.as_str()).content();
    let message = RoomMessageEventContent::new(MessageType::Text(content)).add_mentions(mentions);
    let mut value = serde_json::to_value(&message)?;
    value[POST_FIELD] = json!({ "title": title, "tags": picked });
    Ok(value)
}

/// Posts in `room`, a forum; returns the post's (its thread root's) ID.
pub async fn post(room: &Room, title: &str, text: &str, tags: &[String]) -> Result<String> {
    let forum = forum(room)
        .await
        .ok_or_else(|| Error::Invalid("This channel isn't a forum.".to_owned()))?;
    let content = post_content(title, text, tags, &forum)?;
    let sent = room.send_raw("m.room.message", content).await?;
    Ok(sent.response.event_id.to_string())
}

/// Posts in `room` with a picture: an `m.image` captioned with the post's
/// title and text, encrypted where the room is. Returns the post's ID.
pub async fn post_picture(
    room: &Room,
    title: &str,
    text: &str,
    tags: &[String],
    data: Vec<u8>,
    filename: String,
) -> Result<String> {
    use matrix_sdk::attachment::{AttachmentConfig, AttachmentInfo, BaseImageInfo};
    use matrix_sdk::ruma::UInt;

    let forum = forum(room)
        .await
        .ok_or_else(|| Error::Invalid("This channel isn't a forum.".to_owned()))?;
    let (title, picked) = post_parts(title, tags, &forum)?;
    let mime = crate::formats::mime_of(&data)
        .filter(|m| m.type_() == mime::IMAGE)
        .ok_or_else(|| Error::Media(format!("{filename} isn't a picture")))?;
    let (data, filename, mime, prepared) = tokio::task::spawn_blocking(move || {
        match crate::pictures::prepare(data.clone(), filename.clone(), mime.clone(), true) {
            Some(mut p) => {
                let data = std::mem::take(&mut p.data);
                (data, p.filename.clone(), p.mime.clone(), Some(p))
            }
            None => (data, filename, mime, None),
        }
    })
    .await
    .map_err(|e| Error::Media(e.to_string()))?;
    let mut info = BaseImageInfo { size: UInt::new(data.len() as u64), ..Default::default() };
    let mut thumbnail = None;
    if let Some(mut p) = prepared {
        info.width = UInt::new(p.width.into());
        info.height = UInt::new(p.height.into());
        info.blurhash = p.blurhash.take();
        thumbnail = p.thumbnail.take().map(crate::timeline::as_thumbnail);
    }
    let (caption, mentions) = crate::compose::Draft::from(post_markdown(&title, text).as_str()).content();
    let mut extra = Map::new();
    extra.insert(POST_FIELD.to_owned(), json!({ "title": title, "tags": picked }));
    let config = AttachmentConfig {
        info: Some(AttachmentInfo::Image(info)),
        thumbnail,
        caption: Some(caption),
        mentions: Some(mentions),
        extra_content: Some(extra),
        ..Default::default()
    };
    let sent = room.send_attachment(filename, &mime, data, config).await?;
    Ok(sent.event_id.to_string())
}

/// The picture a post's message carries, as a serialized media source to
/// load: its thumbnail where it has one.
pub fn picture_of(content: &Map<String, Value>) -> Option<String> {
    if content.get("msgtype").and_then(Value::as_str) != Some("m.image") {
        return None;
    }
    let info = content.get("info");
    let source = match (
        info.and_then(|i| i.get("thumbnail_file")),
        info.and_then(|i| i.get("thumbnail_url")),
        content.get("file"),
        content.get("url"),
    ) {
        (Some(file), ..) | (_, _, Some(file), _) if file.is_object() => json!({ "file": file }),
        (_, Some(url), ..) | (.., Some(url)) if url.is_string() => json!({ "url": url }),
        _ => return None,
    };
    Some(source.to_string())
}

/// A post's title, tags and excerpt from its message `content`: ours from
/// [`POST_FIELD`], or, from another app's thread, its first line for a
/// title and none.
pub fn meta_of(content: &Map<String, Value>) -> PostMeta {
    let body = content.get("body").and_then(Value::as_str).unwrap_or_default();
    let mut lines = body.lines().map(str::trim).filter(|l| !l.is_empty());
    let first = lines.next().unwrap_or_default();
    let field = content.get(POST_FIELD);
    let title = field
        .and_then(|f| f.get("title"))
        .and_then(Value::as_str)
        .map(one_line)
        .filter(|t| !t.is_empty());
    let tags = field
        .and_then(|f| f.get("tags"))
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(Value::as_str)
        .map(str::to_owned)
        .take(MAX_POST_TAGS)
        .collect();
    // Ours start with the title in bold; another app's thread has its first
    // line for one. What follows is the excerpt.
    let title = title.unwrap_or_else(|| plain(first).chars().take(MAX_TITLE_CHARS).collect());
    let rest: Vec<&str> = lines.collect();
    let excerpt: String = plain(&rest.join(" ")).chars().take(EXCERPT_CHARS).collect();
    PostMeta { title, tags, excerpt }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct ForumPost {
    pub root: ThreadEvent,
    pub latest: Option<ThreadEvent>,
    pub replies: u32,
    pub title: String,
    pub tags: Vec<String>,
    pub excerpt: String,
    /// Its picture, as a serialized media source, if it has one.
    pub picture: Option<String>,
}

/// A forum's posts, most recently active first: the messages in its own
/// timeline, as thread replies stay out of it, each with its thread's
/// summary. Not the server's thread list, which only has roots with
/// replies, and a new post has none. Keep it while the forum's on screen.
pub struct ForumPosts {
    timeline: Arc<Timeline>,
}

/// Only messages: everything else in a forum isn't a post.
fn only_messages(event: &AnySyncTimelineEvent, _: &RoomVersionRules) -> bool {
    event.event_type() == TimelineEventType::RoomMessage
}

impl ForumPosts {
    pub async fn new(room: &Room) -> Result<Self> {
        let timeline = room
            .timeline_builder()
            .with_focus(TimelineFocus::Live {
                hide_threaded_events: true,
            })
            .event_filter(only_messages)
            .build()
            .await
            .map_err(|e| Error::Timeline(e.to_string()))?;
        Ok(Self {
            timeline: Arc::new(timeline),
        })
    }

    /// The loaded posts now and after every change.
    pub async fn subscribe(&self) -> impl Stream<Item = Vec<ForumPost>> + use<> {
        let (items, updates) = self.timeline.subscribe().await;
        let current = posts_of(&items);
        futures_util::stream::once(async move { current }).chain(futures_util::stream::unfold(
            (items, updates),
            |(mut items, mut updates)| async move {
                for diff in updates.next().await? {
                    diff.apply(&mut items);
                }
                Some((posts_of(&items), (items, updates)))
            },
        ))
    }

    /// Load older posts. Returns `true` once the forum's first is in.
    pub async fn paginate(&self) -> Result<bool> {
        self.timeline
            .paginate_backwards(20)
            .await
            .map_err(|e| Error::Timeline(e.to_string()))
    }
}

fn thread_event(e: &EventTimelineItem) -> Option<ThreadEvent> {
    let (sender_name, sender_avatar) = profile(e.sender_profile());
    let who = display_name(e.sender(), sender_name.as_deref());
    Some(ThreadEvent {
        event_id: e.event_id()?.to_string(),
        sender: e.sender().to_string(),
        body: summary(e.content(), &who),
        sender_name,
        sender_avatar,
        timestamp_ms: e.timestamp().0.into(),
    })
}

/// A message's content as it now stands: its latest edit's, or its own.
fn content_of(e: &EventTimelineItem) -> Option<Map<String, Value>> {
    let (raw, edit) = match e.latest_edit_json() {
        Some(raw) => (raw, true),
        None => (e.original_json()?, false),
    };
    let mut json: Value = serde_json::from_str(raw.json().get()).ok()?;
    let content = if edit {
        json.get_mut("content")?.get_mut("m.new_content")?.take()
    } else {
        json.get_mut("content")?.take()
    };
    match content {
        Value::Object(map) => Some(map),
        _ => None,
    }
}

fn posts_of(items: &matrix_sdk_ui::eyeball_im::Vector<Arc<TimelineItem>>) -> Vec<ForumPost> {
    let mut posts: Vec<ForumPost> = items
        .iter()
        .filter_map(|item| {
            let e = item.as_event()?;
            let msg = e.content().as_msglike()?;
            // Deleted posts go.
            if e.content().is_redacted() {
                return None;
            }
            let root = thread_event(e)?;
            let content = content_of(e);
            let picture = content.as_ref().and_then(picture_of);
            let meta = content.map(|c| meta_of(&c)).unwrap_or_else(|| PostMeta {
                title: root.body.chars().take(MAX_TITLE_CHARS).collect(),
                ..PostMeta::default()
            });
            let (replies, latest) = match &msg.thread_summary {
                Some(t) => (
                    t.num_replies,
                    match &t.latest_event {
                        TimelineDetails::Ready(latest) => {
                            let (name, avatar) = profile(&latest.sender_profile);
                            Some(ThreadEvent {
                                event_id: match &latest.identifier {
                                    TimelineEventItemId::EventId(id) => id.to_string(),
                                    TimelineEventItemId::TransactionId(id) => id.to_string(),
                                },
                                sender: latest.sender.to_string(),
                                body: summary(&latest.content, &display_name(&latest.sender, name.as_deref())),
                                sender_name: name,
                                sender_avatar: avatar,
                                timestamp_ms: latest.timestamp.0.into(),
                            })
                        }
                        _ => None,
                    },
                ),
                None => (0, None),
            };
            Some(ForumPost {
                root,
                latest,
                replies,
                title: meta.title,
                tags: meta.tags,
                excerpt: meta.excerpt,
                picture,
            })
        })
        .collect();
    posts.sort_by_key(|p| {
        std::cmp::Reverse(
            p.latest
                .as_ref()
                .map_or(p.root.timestamp_ms, |l| l.timestamp_ms.max(p.root.timestamp_ms)),
        )
    });
    posts
}

#[cfg(test)]
mod tests {
    use super::*;

    fn forum() -> Forum {
        Forum {
            tags: vec![
                Tag {
                    id: "help".into(),
                    name: "Help".into(),
                    emoji: Some("🆘".into()),
                },
                Tag {
                    id: "idea".into(),
                    name: "Idea".into(),
                    emoji: None,
                },
            ],
            gallery: false,
        }
    }

    #[test]
    fn a_forum_is_its_state_tidied_and_none_once_cleared() {
        assert_eq!(from_content(&json!({})), None);
        let f = from_content(&json!({ "tags": [
            { "id": "a", "name": "  Help  me " },
            { "id": "a", "name": "Again" },
            { "id": "b", "name": "" },
            { "id": "c", "name": "A very long tag name indeed, too long", "emoji": " " },
            "nonsense",
        ]}))
        .unwrap();
        assert_eq!(f.tags.len(), 2);
        assert_eq!(f.tags[0].name, "Help me");
        assert_eq!(f.tags[1].name.chars().count(), MAX_TAG_CHARS);
        assert_eq!(f.tags[1].emoji, None);
        assert_eq!(
            from_content(&json!({ "tags": [] })),
            Some(Forum::default()),
            "a forum with no tags yet"
        );
    }

    #[test]
    fn a_gallery_forum_says_so_and_a_list_says_nothing() {
        let gallery = from_content(&json!({ "tags": [], "gallery": true })).unwrap();
        assert!(gallery.gallery);
        assert_eq!(serde_json::to_value(&gallery).unwrap()["gallery"], true);
        let list = from_content(&json!({ "tags": [] })).unwrap();
        assert!(!list.gallery);
        assert!(serde_json::to_value(&list).unwrap().get("gallery").is_none());
        assert!(checked(&gallery).unwrap().gallery, "kept when its tags are saved");
    }

    #[test]
    fn a_posts_picture_is_its_thumbnail_where_it_has_one() {
        let map = |v: Value| v.as_object().unwrap().clone();
        let plain = map(json!({ "msgtype": "m.image", "body": "**Cat**", "url": "mxc://a/big",
            "info": { "thumbnail_url": "mxc://a/small" } }));
        assert_eq!(picture_of(&plain).as_deref(), Some(r#"{"url":"mxc://a/small"}"#));
        let whole = map(json!({ "msgtype": "m.image", "body": "**Cat**", "url": "mxc://a/big" }));
        assert_eq!(picture_of(&whole).as_deref(), Some(r#"{"url":"mxc://a/big"}"#));
        let encrypted = map(json!({ "msgtype": "m.image", "body": "x", "file": { "url": "mxc://a/e", "v": "v2" },
            "info": { "thumbnail_file": { "url": "mxc://a/t", "v": "v2" } } }));
        assert!(picture_of(&encrypted).unwrap().contains("mxc://a/t"));
        assert_eq!(picture_of(&map(json!({ "msgtype": "m.text", "body": "**Hi**" }))), None);
        // Its caption's title and text, as any post's.
        let captioned = map(json!({ "msgtype": "m.image", "body": "**Cat**\n\nLook at him", "filename": "cat.png",
            POST_FIELD: { "title": "Cat", "tags": [] } }));
        let meta = meta_of(&captioned);
        assert_eq!((meta.title.as_str(), meta.excerpt.as_str()), ("Cat", "Look at him"));
    }

    #[test]
    fn tags_saved_are_named_and_new_ones_given_ids_of_their_own() {
        let f = checked(&Forum {
            tags: vec![
                Tag {
                    id: "".into(),
                    name: "Bug report!".into(),
                    emoji: None,
                },
                Tag {
                    id: "".into(),
                    name: "Bug  report".into(),
                    emoji: None,
                },
                Tag {
                    id: "kept".into(),
                    name: "Renamed".into(),
                    emoji: None,
                },
            ],
        
            gallery: false,
        })
        .unwrap();
        assert_eq!(
            f.tags.iter().map(|t| t.id.as_str()).collect::<Vec<_>>(),
            ["bug-report", "bug-report_", "kept"]
        );
        assert!(
            checked(&Forum {
                tags: vec![Tag {
                    id: "x".into(),
                    name: " ".into(),
                    emoji: None
                }],
                gallery: false,
            })
            .is_err()
        );
        let many = (0..=MAX_TAGS)
            .map(|i| Tag {
                id: format!("{i}"),
                name: format!("{i}"),
                emoji: None,
            })
            .collect();
        assert!(checked(&Forum { tags: many, ..Default::default() }).is_err());
    }

    #[test]
    fn a_post_reads_as_its_title_then_its_message_anywhere_and_carries_its_tags() {
        let content = post_content(
            "  How do I *join*  a call? ",
            "I've tried **everything**.",
            &["help".into(), "nope".into(), "help".into()],
            &forum(),
        )
        .unwrap();
        let body = content["body"].as_str().unwrap();
        assert!(body.starts_with("**How do I \\*join\\* a call?**"), "{body}");
        let html = content["formatted_body"].as_str().unwrap();
        assert!(
            html.starts_with("<p><strong>How do I *join* a call?</strong></p>"),
            "{html}"
        );
        assert!(html.contains("<strong>everything</strong>"), "{html}");
        assert_eq!(
            content[POST_FIELD],
            json!({ "title": "How do I *join* a call?", "tags": ["help"] })
        );
        assert!(post_content(" ", "text", &[], &forum()).is_err());
        assert!(post_content(&"x".repeat(MAX_TITLE_CHARS + 1), "", &[], &forum()).is_err());
    }

    #[test]
    fn a_posts_title_tags_and_excerpt_come_back_from_its_message() {
        let content = post_content(
            "Lag in voice",
            "Since Tuesday.\n\nOnly in **#games**.",
            &["help".into()],
            &forum(),
        )
        .unwrap();
        let meta = meta_of(content.as_object().unwrap());
        assert_eq!(meta.title, "Lag in voice");
        assert_eq!(meta.tags, ["help"]);
        assert_eq!(meta.excerpt, "Since Tuesday. Only in #games.");

        // Another app's thread: its first line for a title.
        let other = json!({ "msgtype": "m.text", "body": "Movie night?\nFriday at 8" });
        let meta = meta_of(other.as_object().unwrap());
        assert_eq!(meta.title, "Movie night?");
        assert!(meta.tags.is_empty());
        assert_eq!(meta.excerpt, "Friday at 8");
    }
}
