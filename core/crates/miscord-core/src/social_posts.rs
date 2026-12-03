//! Cards for links to posts on the open social networks: Bluesky, through
//! its public AppView, and Mastodon and the fediverse servers that speak its
//! API (Pleroma, Akkoma, GoToSocial), each through the post's own server; and
//! videos on PeerTube (through its server's API) and Streamable. Asked
//! straight from the device without an account, as code cards are; answers
//! are kept for a while.

use std::collections::HashMap;
use std::net::IpAddr;
use std::sync::Mutex;
use std::time::{Duration, Instant};

use matrix_sdk::reqwest::{self, Url, redirect};
use serde::Serialize;
use serde_json::Value;

const KEEP_FOR: Duration = Duration::from_secs(10 * 60);
const KEEP_MISSING_FOR: Duration = Duration::from_secs(2 * 60);

/// The most a post's answer may be.
const MAX_BYTES: usize = 2 << 20;

/// The most pictures and videos a card carries, and characters of text.
const MAX_MEDIA: usize = 10;
const MAX_TEXT: usize = 4000;

const BLUESKY_API: &str = "https://public.api.bsky.app/xrpc";

/// Where a post lives.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PostLink {
    /// `actor` is a handle or a DID; `rkey` the post's record key.
    Bluesky { actor: String, rkey: String },
    /// A post on a server with Mastodon's API, by that server's ID for it.
    Fediverse { host: String, id: String },
    /// A video on a PeerTube server, by its UUID or short UUID.
    PeerTube { host: String, id: String },
    /// A Streamable video, by its short code.
    Streamable { code: String },
}

/// A PeerTube video's ID: a UUID, or the 22-character short form.
fn is_video_id(s: &str) -> bool {
    let uuid = s.len() == 36
        && s.char_indices().all(|(i, c)| {
            if matches!(i, 8 | 13 | 18 | 23) {
                c == '-'
            } else {
                c.is_ascii_hexdigit()
            }
        });
    let short = (20..=24).contains(&s.len()) && s.chars().all(|c| c.is_ascii_alphanumeric());
    uuid || short
}

fn is_rkey(s: &str) -> bool {
    (1..=64).contains(&s.len())
        && s.chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | '.' | '~'))
}

fn is_actor(s: &str) -> bool {
    (3..=253).contains(&s.len())
        && s.contains(['.', ':'])
        && s.chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | '.' | ':' | '%'))
}

/// A host the device may ask about a post: a name, never an address, and
/// never this machine.
fn is_public_host(host: &str) -> bool {
    host.contains('.')
        && host.parse::<IpAddr>().is_err()
        && !host.starts_with('[')
        && !host.ends_with(".local")
        && !host.ends_with(".localhost")
        && !host.ends_with(".internal")
}

/// The post a link points at, when it's one Miscord makes a card for.
pub fn parse(url: &str) -> Option<PostLink> {
    let url = Url::parse(url).ok()?;
    if url.scheme() != "https" || url.port().is_some() {
        return None;
    }
    let host = url.host_str()?.to_lowercase();
    let parts: Vec<&str> = url.path_segments()?.filter(|s| !s.is_empty()).collect();
    if host == "bsky.app" {
        return match parts.as_slice() {
            ["profile", actor, "post", rkey] if is_actor(actor) && is_rkey(rkey) => Some(PostLink::Bluesky {
                actor: (*actor).to_owned(),
                rkey: (*rkey).to_owned(),
            }),
            _ => None,
        };
    }
    if host == "streamable.com" || host == "www.streamable.com" {
        let code = match parts.as_slice() {
            [code] | ["e" | "o", code] => *code,
            _ => return None,
        };
        let ok = (3..=12).contains(&code.len()) && code.chars().all(|c| c.is_ascii_alphanumeric());
        return ok.then(|| PostLink::Streamable { code: code.to_owned() });
    }
    if !is_public_host(&host) {
        return None;
    }
    match parts.as_slice() {
        ["w", id] | ["videos", "watch", id] if is_video_id(id) => {
            return Some(PostLink::PeerTube {
                host,
                id: (*id).to_owned(),
            });
        }
        _ => {}
    }
    let digits = |s: &str| (1..=24).contains(&s.len()) && s.chars().all(|c| c.is_ascii_digit());
    let id = match parts.as_slice() {
        // Mastodon: /@user/123, and /@user@other.server/123 for a post from
        // elsewhere seen on this one; GoToSocial's /@user/statuses/01ABC….
        [user, id] if user.starts_with('@') && user.len() > 1 && digits(id) => *id,
        [user, "statuses", id] if user.starts_with('@') && is_rkey(id) => *id,
        // Mastodon's ActivityPub address for a post, and Pleroma's and
        // Akkoma's /notice/….
        ["users", _, "statuses", id] if digits(id) => *id,
        ["notice", id] if is_rkey(id) => *id,
        _ => return None,
    };
    Some(PostLink::Fediverse {
        host,
        id: id.to_owned(),
    })
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum PostNetwork {
    Bluesky,
    Fediverse,
    PeerTube,
    Streamable,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum PostMediaKind {
    Image,
    Video,
    /// A short silent loop: Mastodon's GIFs, which are videos.
    Gif,
    Audio,
}

/// A picture, video or sound on a post.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct PostMedia {
    pub kind: PostMediaKind,
    /// The whole thing: a picture, a video file or an HLS playlist.
    pub url: String,
    /// A smaller picture of it, to show before it's opened or played.
    pub preview: Option<String>,
    pub alt: Option<String>,
    pub width: Option<u32>,
    pub height: Option<u32>,
    /// A video's length, when the site says.
    pub duration_secs: Option<u32>,
}

/// A post another one quotes.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct QuotedPost {
    pub author_name: String,
    pub author_handle: String,
    pub text: String,
}

/// What a card shows.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct PostCard {
    pub url: String,
    pub network: PostNetwork,
    /// "Bluesky", or the fediverse server's name.
    pub site: String,
    pub author_name: String,
    /// `@handle`, or `@user@server` on the fediverse.
    pub author_handle: String,
    pub author_avatar: Option<String>,
    pub text: String,
    /// A content warning the text sits behind.
    pub warning: Option<String>,
    /// The pictures and videos are marked sensitive (or labelled so on
    /// Bluesky), to be shown blurred until asked for.
    pub sensitive: bool,
    pub created_ms: Option<u64>,
    pub media: Vec<PostMedia>,
    pub quote: Option<QuotedPost>,
    pub replies: Option<u32>,
    pub reposts: Option<u32>,
    pub likes: Option<u32>,
    /// A video's title, over its description in `text`.
    pub title: Option<String>,
    pub views: Option<u32>,
}

fn text(v: &Value, key: &str) -> Option<String> {
    v.get(key)?
        .as_str()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

fn count(v: &Value, key: &str) -> Option<u32> {
    v.get(key)?.as_u64().and_then(|n| u32::try_from(n).ok())
}

fn time_ms(v: &Value, key: &str) -> Option<u64> {
    let ts: jiff::Timestamp = v.get(key)?.as_str()?.parse().ok()?;
    u64::try_from(ts.as_millisecond()).ok()
}

/// Only web addresses, for what the app will fetch.
fn web_url(v: &Value, key: &str) -> Option<String> {
    text(v, key).filter(|u| u.starts_with("https://"))
}

fn clip(s: &str) -> String {
    let s = s.trim();
    match s.char_indices().nth(MAX_TEXT) {
        Some((end, _)) => format!("{}…", &s[..end]),
        None => s.to_owned(),
    }
}

fn aspect(v: &Value) -> (Option<u32>, Option<u32>) {
    match v.get("aspectRatio") {
        Some(a) => (count(a, "width"), count(a, "height")),
        None => (None, None),
    }
}

/// The labels Bluesky's moderation puts on pictures that are blurred by default.
const BLUESKY_SENSITIVE: [&str; 5] = ["porn", "sexual", "nudity", "graphic-media", "gore"];

fn bluesky_media(view: &Value, media: &mut Vec<PostMedia>) {
    let kind = view.get("$type").and_then(Value::as_str).unwrap_or_default();
    let image = |i: &Value| {
        let (width, height) = aspect(i);
        Some(PostMedia {
            kind: PostMediaKind::Image,
            url: web_url(i, "fullsize")?,
            preview: web_url(i, "thumb").or_else(|| web_url(i, "thumbnail")),
            alt: text(i, "alt"),
            width,
            height,
            duration_secs: None,
        })
    };
    let video = |v: &Value| {
        let (width, height) = aspect(v);
        Some(PostMedia {
            kind: PostMediaKind::Video,
            url: web_url(v, "playlist")?,
            preview: web_url(v, "thumbnail"),
            alt: text(v, "alt"),
            width,
            height,
            duration_secs: None,
        })
    };
    match kind {
        "app.bsky.embed.images#view" => {
            for i in view.get("images").and_then(Value::as_array).into_iter().flatten() {
                media.extend(image(i));
            }
        }
        "app.bsky.embed.video#view" => media.extend(video(view)),
        "app.bsky.embed.gallery#view" => {
            for i in view.get("items").and_then(Value::as_array).into_iter().flatten() {
                media.extend(if i.get("playlist").is_some() {
                    video(i)
                } else {
                    image(i)
                });
            }
        }
        "app.bsky.embed.recordWithMedia#view" => {
            if let Some(m) = view.get("media") {
                bluesky_media(m, media);
            }
        }
        _ => {}
    }
}

/// The post a Bluesky post quotes, from its embed.
fn bluesky_quote(view: &Value) -> Option<QuotedPost> {
    let record = match view.get("$type").and_then(Value::as_str)? {
        "app.bsky.embed.record#view" => view.get("record")?,
        "app.bsky.embed.recordWithMedia#view" => view.pointer("/record/record")?,
        _ => return None,
    };
    if record.get("$type").and_then(Value::as_str) != Some("app.bsky.embed.record#viewRecord") {
        return None;
    }
    let author = record.get("author")?;
    let handle = text(author, "handle")?;
    Some(QuotedPost {
        author_name: text(author, "displayName").unwrap_or_else(|| handle.clone()),
        author_handle: format!("@{handle}"),
        text: clip(&record.get("value").and_then(|v| text(v, "text")).unwrap_or_default()),
    })
}

/// A post from Bluesky's `app.bsky.feed.getPosts`.
pub fn bluesky_card(url: &str, post: &Value) -> Option<PostCard> {
    let author = post.get("author")?;
    let handle = text(author, "handle")?;
    let record = post.get("record")?;
    let mut media = Vec::new();
    let embed = post.get("embed");
    if let Some(embed) = embed {
        bluesky_media(embed, &mut media);
    }
    media.truncate(MAX_MEDIA);
    let labelled = |v: &Value| {
        v.get("labels").and_then(Value::as_array).is_some_and(|labels| {
            labels.iter().any(|l| {
                l.get("val")
                    .and_then(Value::as_str)
                    .is_some_and(|v| BLUESKY_SENSITIVE.contains(&v))
            })
        })
    };
    Some(PostCard {
        url: url.to_owned(),
        network: PostNetwork::Bluesky,
        site: "Bluesky".into(),
        author_name: text(author, "displayName").unwrap_or_else(|| handle.clone()),
        author_handle: format!("@{handle}"),
        author_avatar: web_url(author, "avatar"),
        text: clip(&text(record, "text").unwrap_or_default()),
        warning: None,
        sensitive: labelled(post),
        created_ms: time_ms(record, "createdAt").or_else(|| time_ms(post, "indexedAt")),
        media,
        quote: embed.and_then(bluesky_quote),
        replies: count(post, "replyCount"),
        reposts: count(post, "repostCount"),
        likes: count(post, "likeCount"),
        title: None,
        views: None,
    })
}

/// A post's HTML (Mastodon's: paragraphs, line breaks, links and mentions) as
/// plain text. A link's hidden parts are left out and the shortened ones end
/// in "…", as Mastodon shows them.
pub fn html_text(html: &str) -> String {
    let mut out = String::new();
    // Inside a span to leave out, and how many tags deep inside it.
    let mut hidden = 0usize;
    let mut ellipsis = 0usize;
    let mut rest = html;
    while let Some(lt) = rest.find('<') {
        if hidden == 0 {
            out.push_str(&rest[..lt]);
        }
        let Some(gt) = rest[lt..].find('>') else {
            rest = "";
            break;
        };
        let tag = &rest[lt + 1..lt + gt];
        rest = &rest[lt + gt + 1..];
        let closing = tag.starts_with('/');
        let name: String = tag
            .trim_start_matches('/')
            .chars()
            .take_while(|c| c.is_ascii_alphanumeric())
            .collect::<String>()
            .to_ascii_lowercase();
        let self_closing = tag.ends_with('/') || matches!(name.as_str(), "br" | "img" | "hr");
        if hidden > 0 {
            if !self_closing {
                if closing {
                    hidden -= 1;
                } else {
                    hidden += 1;
                }
            }
            continue;
        }
        if ellipsis > 0 && !self_closing {
            if closing {
                ellipsis -= 1;
                if ellipsis == 0 {
                    out.push('…');
                }
            } else {
                ellipsis += 1;
            }
        }
        match (name.as_str(), closing) {
            ("br", _) => out.push('\n'),
            ("p", false) if !out.is_empty() => out.push_str("\n\n"),
            ("li", false) => out.push_str(if out.is_empty() { "• " } else { "\n• " }),
            ("span", false) if tag.contains("invisible") => hidden = 1,
            ("span", false) if tag.contains("ellipsis") && ellipsis == 0 => ellipsis = 1,
            _ => {}
        }
    }
    if hidden == 0 {
        out.push_str(rest);
    }
    decode_entities(out.trim())
}

fn decode_entities(s: &str) -> String {
    if !s.contains('&') {
        return s.to_owned();
    }
    let mut out = String::with_capacity(s.len());
    let mut rest = s;
    while let Some(amp) = rest.find('&') {
        out.push_str(&rest[..amp]);
        rest = &rest[amp..];
        let decoded = rest.find(';').filter(|semi| *semi <= 10).and_then(|semi| {
            let entity = &rest[1..semi];
            let c = match entity {
                "amp" => Some('&'),
                "lt" => Some('<'),
                "gt" => Some('>'),
                "quot" => Some('"'),
                "apos" => Some('\''),
                "nbsp" => Some('\u{a0}'),
                _ => entity
                    .strip_prefix("#x")
                    .or_else(|| entity.strip_prefix("#X"))
                    .and_then(|hex| u32::from_str_radix(hex, 16).ok())
                    .or_else(|| entity.strip_prefix('#').and_then(|dec| dec.parse().ok()))
                    .and_then(char::from_u32),
            }?;
            Some((c, semi))
        });
        match decoded {
            Some((c, semi)) => {
                out.push(c);
                rest = &rest[semi + 1..];
            }
            None => {
                out.push('&');
                rest = &rest[1..];
            }
        }
    }
    out.push_str(rest);
    out
}

fn fediverse_handle(account: &Value, host: &str) -> Option<String> {
    let acct = text(account, "acct")?;
    Some(if acct.contains('@') {
        format!("@{acct}")
    } else {
        format!("@{acct}@{host}")
    })
}

fn fediverse_media(attachment: &Value) -> Option<PostMedia> {
    let kind = match text(attachment, "type")?.as_str() {
        "image" => PostMediaKind::Image,
        "video" => PostMediaKind::Video,
        "gifv" => PostMediaKind::Gif,
        "audio" => PostMediaKind::Audio,
        _ => return None,
    };
    let original = attachment.pointer("/meta/original");
    Some(PostMedia {
        kind,
        url: web_url(attachment, "url").or_else(|| web_url(attachment, "remote_url"))?,
        preview: web_url(attachment, "preview_url"),
        alt: text(attachment, "description"),
        width: original.and_then(|o| count(o, "width")),
        height: original.and_then(|o| count(o, "height")),
        duration_secs: None,
    })
}

/// A post from Mastodon's `GET /api/v1/statuses/:id`; a boost is shown as
/// the post it boosts.
pub fn fediverse_card(url: &str, host: &str, status: &Value) -> Option<PostCard> {
    let status = match status.get("reblog") {
        Some(boosted) if boosted.is_object() => boosted,
        _ => status,
    };
    let account = status.get("account")?;
    let handle = fediverse_handle(account, host)?;
    let media = status
        .get("media_attachments")
        .and_then(Value::as_array)
        .map(|all| all.iter().filter_map(fediverse_media).take(MAX_MEDIA).collect())
        .unwrap_or_default();
    // Mastodon 4.5's quotes, when the quoted post may be shown.
    let quote = status
        .get("quote")
        .filter(|q| q.get("state").and_then(Value::as_str) == Some("accepted"))
        .and_then(|q| q.get("quoted_status"))
        .and_then(|q| {
            let account = q.get("account")?;
            let handle = fediverse_handle(account, host)?;
            Some(QuotedPost {
                author_name: text(account, "display_name")
                    .unwrap_or_else(|| text(account, "username").unwrap_or_default()),
                author_handle: handle,
                text: clip(&html_text(&text(q, "content").unwrap_or_default())),
            })
        });
    Some(PostCard {
        url: url.to_owned(),
        network: PostNetwork::Fediverse,
        site: host.to_owned(),
        author_name: text(account, "display_name").unwrap_or_else(|| text(account, "username").unwrap_or_default()),
        author_handle: handle,
        author_avatar: web_url(account, "avatar"),
        text: clip(&html_text(&text(status, "content").unwrap_or_default())),
        warning: text(status, "spoiler_text"),
        sensitive: status.get("sensitive").and_then(Value::as_bool).unwrap_or(false),
        created_ms: time_ms(status, "created_at"),
        media,
        quote,
        replies: count(status, "replies_count"),
        reposts: count(status, "reblogs_count"),
        likes: count(status, "favourites_count"),
        title: None,
        views: None,
    })
}

/// The most of a video's description a card shows.
const MAX_DESCRIPTION: usize = 300;

/// A PeerTube address on the server that answered, made whole.
fn on_host(host: &str, path: Option<String>) -> Option<String> {
    let path = path?;
    if path.starts_with("https://") {
        Some(path)
    } else if path.starts_with('/') {
        Some(format!("https://{host}{path}"))
    } else {
        None
    }
}

/// A video from PeerTube's `GET /api/v1/videos/:id`, played from its HLS
/// playlist, or else its largest file up to 1080p.
pub fn peertube_card(url: &str, host: &str, video: &Value) -> Option<PostCard> {
    let title = text(video, "name")?;
    let hls = video
        .get("streamingPlaylists")
        .and_then(Value::as_array)
        .and_then(|lists| lists.iter().find_map(|p| web_url(p, "playlistUrl")));
    let file = || {
        video
            .get("files")
            .and_then(Value::as_array)?
            .iter()
            .filter_map(|f| {
                let height = f.pointer("/resolution/id").and_then(Value::as_u64)?;
                (1..=1080).contains(&height).then_some((height, web_url(f, "fileUrl")?))
            })
            .max_by_key(|(height, _)| *height)
            .map(|(_, url)| url)
    };
    let stream = hls.or_else(file)?;
    let preview = on_host(host, text(video, "previewPath")).or_else(|| on_host(host, text(video, "thumbnailPath")));
    let account = video.get("account");
    let channel = video.get("channel");
    let owner = channel.or(account)?;
    let name = text(owner, "name")?;
    let owner_host = text(owner, "host").unwrap_or_else(|| host.to_owned());
    // The smallest picture of the channel (or account) that's at least 48 pixels.
    let avatar = [channel, account].into_iter().flatten().find_map(|o| {
        o.get("avatars")
            .and_then(Value::as_array)?
            .iter()
            .filter(|a| count(a, "width").unwrap_or(0) >= 48)
            .min_by_key(|a| count(a, "width").unwrap_or(u32::MAX))
            .and_then(|a| web_url(a, "fileUrl").or_else(|| on_host(host, text(a, "path"))))
    });
    let description = text(video, "description").unwrap_or_default();
    let description = match description.char_indices().nth(MAX_DESCRIPTION) {
        Some((end, _)) => format!("{}…", description[..end].trim_end()),
        None => description,
    };
    // PeerTube gives an aspect ratio rather than a size.
    let (width, height) = match video.get("aspectRatio").and_then(Value::as_f64) {
        Some(ratio) if ratio > 0.0 => (Some((720.0 * ratio).round() as u32), Some(720)),
        _ => (None, None),
    };
    Some(PostCard {
        url: url.to_owned(),
        network: PostNetwork::PeerTube,
        site: host.to_owned(),
        author_name: text(owner, "displayName").unwrap_or_else(|| name.clone()),
        author_handle: format!("@{name}@{owner_host}"),
        author_avatar: avatar,
        text: description,
        warning: None,
        sensitive: video.get("nsfw").and_then(Value::as_bool).unwrap_or(false),
        created_ms: time_ms(video, "publishedAt"),
        media: vec![PostMedia {
            kind: PostMediaKind::Video,
            url: stream,
            preview,
            alt: Some(title.clone()),
            width,
            height,
            duration_secs: count(video, "duration").filter(|d| *d > 0),
        }],
        quote: None,
        replies: None,
        reposts: None,
        likes: count(video, "likes"),
        title: Some(title),
        views: count(video, "views"),
    })
}

/// Streamable's addresses, which sometimes come as `//cdn…` or `https:https://cdn…`.
fn streamable_url(s: Option<String>) -> Option<String> {
    let s = s?;
    let rest = s.trim_start_matches("https:").trim_start_matches("http:");
    let rest = rest.strip_prefix("//")?;
    Some(format!("https://{rest}"))
}

/// A video from Streamable's `GET https://api.streamable.com/videos/:code`;
/// none until it's done processing.
pub fn streamable_card(url: &str, video: &Value) -> Option<PostCard> {
    if video.get("status").and_then(Value::as_u64) != Some(2) {
        return None;
    }
    let files = video.get("files")?;
    let file = ["mp4", "mp4-mobile"].iter().find_map(|k| {
        let f = files.get(*k)?;
        Some((streamable_url(text(f, "url"))?, f))
    });
    let (stream, file) = file?;
    let title = text(video, "title");
    let duration = file.get("duration").and_then(Value::as_f64).filter(|d| *d > 0.0);
    Some(PostCard {
        url: url.to_owned(),
        network: PostNetwork::Streamable,
        site: "Streamable".into(),
        author_name: String::new(),
        author_handle: String::new(),
        author_avatar: None,
        text: String::new(),
        warning: None,
        sensitive: false,
        created_ms: None,
        media: vec![PostMedia {
            kind: PostMediaKind::Video,
            url: stream,
            preview: streamable_url(text(video, "thumbnail_url")),
            alt: title.clone(),
            width: count(file, "width").filter(|w| *w > 0),
            height: count(file, "height").filter(|h| *h > 0),
            duration_secs: duration.map(|d| d.round() as u32),
        }],
        quote: None,
        replies: None,
        reposts: None,
        likes: None,
        title,
        views: None,
    })
}

/// Fetches cards and keeps them for a while.
pub struct PostCards {
    http: reqwest::Client,
    kept: Mutex<HashMap<String, (Instant, Option<PostCard>)>>,
}

impl Default for PostCards {
    fn default() -> Self {
        Self {
            http: reqwest::Client::builder()
                .user_agent("Miscord")
                .timeout(Duration::from_secs(10))
                // A server's answer is its own: not wherever it points.
                .redirect(redirect::Policy::none())
                .build()
                .unwrap_or_default(),
            kept: Mutex::default(),
        }
    }
}

impl PostCards {
    /// The card for `url`, or none when it isn't a link to a post, the
    /// server doesn't show it to everyone, or it can't be asked just now.
    pub async fn card(&self, url: &str) -> Option<PostCard> {
        let link = parse(url)?;
        if let Some((at, card)) = self.kept.lock().unwrap().get(url)
            && at.elapsed() < if card.is_some() { KEEP_FOR } else { KEEP_MISSING_FOR }
        {
            return card.clone();
        }
        let card = self.fetch(url, &link).await;
        self.kept
            .lock()
            .unwrap()
            .insert(url.to_owned(), (Instant::now(), card.clone()));
        card
    }

    async fn fetch(&self, url: &str, link: &PostLink) -> Option<PostCard> {
        match link {
            PostLink::Bluesky { actor, rkey } => {
                let did = if actor.starts_with("did:") {
                    actor.clone()
                } else {
                    let resolved = self
                        .json(&format!(
                            "{BLUESKY_API}/com.atproto.identity.resolveHandle?handle={}",
                            encode(actor)
                        ))
                        .await?;
                    text(&resolved, "did")?
                };
                let uri = format!("at://{did}/app.bsky.feed.post/{rkey}");
                let posts = self
                    .json(&format!("{BLUESKY_API}/app.bsky.feed.getPosts?uris={}", encode(&uri)))
                    .await?;
                bluesky_card(url, posts.get("posts")?.as_array()?.first()?)
            }
            PostLink::Fediverse { host, id } => {
                let status = self.json(&format!("https://{host}/api/v1/statuses/{id}")).await?;
                fediverse_card(url, host, &status)
            }
            PostLink::PeerTube { host, id } => {
                let video = self.json(&format!("https://{host}/api/v1/videos/{id}")).await?;
                peertube_card(url, host, &video)
            }
            PostLink::Streamable { code } => {
                let video = self.json(&format!("https://api.streamable.com/videos/{code}")).await?;
                streamable_card(url, &video)
            }
        }
    }

    async fn json(&self, url: &str) -> Option<Value> {
        let mut response = match self.http.get(url).header("accept", "application/json").send().await {
            Ok(response) if response.status().is_success() => response,
            Ok(response) => {
                tracing::debug!("post card {url}: {}", response.status());
                return None;
            }
            Err(e) => {
                tracing::debug!("post card {url}: {e}");
                return None;
            }
        };
        let mut body = Vec::new();
        while let Some(chunk) = response.chunk().await.ok()? {
            body.extend_from_slice(&chunk);
            if body.len() > MAX_BYTES {
                return None;
            }
        }
        serde_json::from_slice(&body).ok()
    }
}

/// Encodes a query value for a URL.
fn encode(s: &str) -> String {
    s.bytes()
        .map(|b| match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'.' | b'_' | b'~' => (b as char).to_string(),
            _ => format!("%{b:02X}"),
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn links_to_posts() {
        assert_eq!(
            parse("https://bsky.app/profile/bsky.app/post/3n2opitysuc2j"),
            Some(PostLink::Bluesky {
                actor: "bsky.app".into(),
                rkey: "3n2opitysuc2j".into()
            })
        );
        assert_eq!(
            parse("https://bsky.app/profile/did:plc:z72i7hdynmk6r22z27h6tvur/post/3n2opitysuc2j"),
            Some(PostLink::Bluesky {
                actor: "did:plc:z72i7hdynmk6r22z27h6tvur".into(),
                rkey: "3n2opitysuc2j".into()
            })
        );
        let fedi = |host: &str, id: &str| {
            Some(PostLink::Fediverse {
                host: host.into(),
                id: id.into(),
            })
        };
        assert_eq!(
            parse("https://mastodon.social/@Mastodon/116929144390213579"),
            fedi("mastodon.social", "116929144390213579")
        );
        assert_eq!(
            parse("https://Mastodon.Social/@someone@example.org/1234"),
            fedi("mastodon.social", "1234")
        );
        assert_eq!(
            parse("https://example.org/users/a/statuses/99"),
            fedi("example.org", "99")
        );
        assert_eq!(
            parse("https://pleroma.example/notice/AbC123"),
            fedi("pleroma.example", "AbC123")
        );
        assert_eq!(
            parse("https://gts.example/@me/statuses/01HXYZ"),
            fedi("gts.example", "01HXYZ")
        );
        assert_eq!(
            parse("https://framatube.org/w/xqB8CSkHKC6BiNP245scrf"),
            Some(PostLink::PeerTube {
                host: "framatube.org".into(),
                id: "xqB8CSkHKC6BiNP245scrf".into()
            })
        );
        assert_eq!(
            parse("https://tube.example/videos/watch/fe7accb1-c856-4589-a065-c1a0f21de334"),
            Some(PostLink::PeerTube {
                host: "tube.example".into(),
                id: "fe7accb1-c856-4589-a065-c1a0f21de334".into()
            })
        );
        assert_eq!(
            parse("https://streamable.com/moo"),
            Some(PostLink::Streamable { code: "moo".into() })
        );
        assert_eq!(
            parse("https://streamable.com/e/abc123"),
            Some(PostLink::Streamable { code: "abc123".into() })
        );
        for url in [
            "https://en.wikipedia.org/w/index.php",
            "https://streamable.com/login/x",
            "https://bsky.app/profile/bsky.app",
            "http://mastodon.social/@Mastodon/1",
            "https://mastodon.social/@Mastodon",
            "https://medium.com/@someone/a-story-1a2b3c",
            "https://192.168.1.1/@x/1",
            "https://localhost/@x/1",
            "https://printer.local/@x/1",
            "https://example.org:8443/@x/1",
            "https://example.org/@/1",
        ] {
            assert_eq!(parse(url), None, "{url}");
        }
    }

    #[test]
    fn mastodon_html_becomes_text() {
        assert_eq!(
            html_text(
                "<p>New in 4.6 &amp; more</p><p>Line<br />two: <a href=\"https://x.org/a/b/c\"><span \
                 class=\"invisible\">https://</span><span class=\"ellipsis\">x.org/a/</span><span \
                 class=\"invisible\">b/c</span></a></p>"
            ),
            "New in 4.6 & more\n\nLine\ntwo: x.org/a/…"
        );
        assert_eq!(
            html_text("<p>We&#39;re <span class=\"h-card\"><a href=\"u\">@<span>al</span></a></span> &#x1F600;</p>"),
            "We're @al 😀"
        );
        assert_eq!(html_text("a & b &bogus c"), "a & b &bogus c");
    }

    #[test]
    fn bluesky_posts_become_cards() {
        let post = json!({
            "author": {"handle": "bsky.app", "displayName": "Bluesky", "avatar": "https://cdn.bsky.app/a"},
            "record": {"text": "Hello", "createdAt": "2026-11-19T18:33:36.814Z"},
            "embed": {
                "$type": "app.bsky.embed.recordWithMedia#view",
                "media": {"$type": "app.bsky.embed.video#view", "playlist": "https://video.bsky.app/p.m3u8",
                          "thumbnail": "https://video.bsky.app/t.jpg", "aspectRatio": {"width": 1080, "height": 1620}},
                "record": {"record": {"$type": "app.bsky.embed.record#viewRecord",
                                      "author": {"handle": "kiki.cat"}, "value": {"text": "meow"}}}
            },
            "labels": [{"val": "graphic-media"}],
            "replyCount": 49, "repostCount": 112, "likeCount": 1857
        });
        let card = bluesky_card("https://bsky.app/profile/bsky.app/post/x", &post).unwrap();
        assert_eq!(card.author_name, "Bluesky");
        assert_eq!(card.author_handle, "@bsky.app");
        assert_eq!(card.text, "Hello");
        assert!(card.sensitive);
        assert_eq!(card.media.len(), 1);
        assert_eq!(card.media[0].kind, PostMediaKind::Video);
        assert_eq!(card.media[0].url, "https://video.bsky.app/p.m3u8");
        assert_eq!(card.media[0].preview.as_deref(), Some("https://video.bsky.app/t.jpg"));
        assert_eq!((card.media[0].width, card.media[0].height), (Some(1080), Some(1620)));
        let quote = card.quote.unwrap();
        assert_eq!((quote.author_name.as_str(), quote.text.as_str()), ("kiki.cat", "meow"));
        assert_eq!(card.likes, Some(1857));
        assert_eq!(card.created_ms, Some(1_795_113_216_814));

        let gallery = json!({
            "author": {"handle": "a.b"}, "record": {"text": ""},
            "embed": {"$type": "app.bsky.embed.gallery#view", "items": [
                {"fullsize": "https://cdn.bsky.app/f1", "thumbnail": "https://cdn.bsky.app/t1", "alt": "one"},
                {"fullsize": "http://insecure/f2"},
                {"fullsize": "https://cdn.bsky.app/f3"}
            ]}
        });
        let card = bluesky_card("u", &gallery).unwrap();
        assert_eq!(card.author_name, "a.b");
        assert_eq!(card.media.len(), 2, "plain http pictures are left out");
        assert_eq!(card.media[0].preview.as_deref(), Some("https://cdn.bsky.app/t1"));
        assert!(!card.sensitive);
    }

    #[test]
    fn videos_become_cards() {
        let video = json!({
            "name": "Myra", "description": "A song", "duration": 173, "views": 7, "likes": 2, "nsfw": false,
            "publishedAt": "2026-12-02T21:13:31.027Z", "aspectRatio": 1.7778,
            "previewPath": "/lazy-static/previews/p.jpg",
            "channel": {"displayName": "ZIKMU", "name": "eloi_channel", "host": "tube.example",
                        "avatars": [{"width": 1500, "fileUrl": "https://framatube.org/big.png"},
                                    {"width": 48, "path": "/lazy-static/avatars/small.png"}]},
            "files": [{"resolution": {"id": 0}, "fileUrl": "https://tube.example/audio.mp4"},
                      {"resolution": {"id": 720}, "fileUrl": "https://tube.example/720.mp4"},
                      {"resolution": {"id": 2160}, "fileUrl": "https://tube.example/4k.mp4"}],
            "streamingPlaylists": []
        });
        let card = peertube_card("https://framatube.org/w/x", "framatube.org", &video).unwrap();
        assert_eq!(card.title.as_deref(), Some("Myra"));
        assert_eq!(card.author_name, "ZIKMU");
        assert_eq!(card.author_handle, "@eloi_channel@tube.example");
        assert_eq!(
            card.author_avatar.as_deref(),
            Some("https://framatube.org/lazy-static/avatars/small.png")
        );
        assert_eq!(
            card.media[0].url, "https://tube.example/720.mp4",
            "the largest file up to 1080p"
        );
        assert_eq!(
            card.media[0].preview.as_deref(),
            Some("https://framatube.org/lazy-static/previews/p.jpg")
        );
        assert_eq!((card.media[0].width, card.media[0].height), (Some(1280), Some(720)));
        assert_eq!(card.media[0].duration_secs, Some(173));
        assert_eq!((card.views, card.likes), (Some(7), Some(2)));

        let mut with_hls = video.clone();
        with_hls["streamingPlaylists"] = json!([{"playlistUrl": "https://tube.example/master.m3u8"}]);
        let card = peertube_card("u", "framatube.org", &with_hls).unwrap();
        assert_eq!(card.media[0].url, "https://tube.example/master.m3u8");

        let streamable = json!({
            "status": 2, "title": "Please don't eat me!",
            "thumbnail_url": "//cdn.streamable.com/image/t.jpg",
            "files": {"mp4": {"url": "https:https://cdn.streamable.com/video/v.mp4?sig=1",
                              "width": 852, "height": 480, "duration": 12.4}}
        });
        let card = streamable_card("https://streamable.com/moo", &streamable).unwrap();
        assert_eq!(card.title.as_deref(), Some("Please don't eat me!"));
        assert_eq!(card.media[0].url, "https://cdn.streamable.com/video/v.mp4?sig=1");
        assert_eq!(
            card.media[0].preview.as_deref(),
            Some("https://cdn.streamable.com/image/t.jpg")
        );
        assert_eq!(card.media[0].duration_secs, Some(12));
        assert!(
            streamable_card("u", &json!({"status": 1, "files": {}})).is_none(),
            "still processing"
        );
    }

    #[test]
    fn mastodon_posts_become_cards() {
        let status = json!({
            "created_at": "2026-07-16T10:19:09.512Z",
            "sensitive": true,
            "spoiler_text": "cat pics",
            "content": "<p>Look</p>",
            "account": {"username": "Mastodon", "acct": "Mastodon", "display_name": "",
                        "avatar": "https://files.mastodon.social/a.png"},
            "media_attachments": [
                {"type": "image", "url": "https://files.mastodon.social/o.png",
                 "preview_url": "https://files.mastodon.social/s.png", "description": "a cat",
                 "meta": {"original": {"width": 734, "height": 517}}},
                {"type": "gifv", "url": "https://files.mastodon.social/g.mp4"},
                {"type": "unknown", "url": "https://files.mastodon.social/x"}
            ],
            "replies_count": 20, "reblogs_count": 361, "favourites_count": 521,
            "quote": {"state": "accepted", "quoted_status": {
                "content": "<p>first</p>", "account": {"acct": "al@example.org", "display_name": "Al"}}}
        });
        let card = fediverse_card("https://mastodon.social/@Mastodon/1", "mastodon.social", &status).unwrap();
        assert_eq!(card.author_name, "Mastodon");
        assert_eq!(card.author_handle, "@Mastodon@mastodon.social");
        assert_eq!(card.site, "mastodon.social");
        assert_eq!(card.text, "Look");
        assert_eq!(card.warning.as_deref(), Some("cat pics"));
        assert!(card.sensitive);
        assert_eq!(card.media.len(), 2);
        assert_eq!(card.media[0].alt.as_deref(), Some("a cat"));
        assert_eq!(card.media[0].width, Some(734));
        assert_eq!(card.media[1].kind, PostMediaKind::Gif);
        let quote = card.quote.unwrap();
        assert_eq!(
            (
                quote.author_name.as_str(),
                quote.author_handle.as_str(),
                quote.text.as_str()
            ),
            ("Al", "@al@example.org", "first")
        );
        assert_eq!(
            (card.replies, card.reposts, card.likes),
            (Some(20), Some(361), Some(521))
        );

        // A boost shows the boosted post.
        let boost = json!({"account": {"acct": "booster"}, "content": "",
                           "reblog": {"account": {"acct": "orig"}, "content": "<p>original</p>"}});
        let card = fediverse_card("u", "example.org", &boost).unwrap();
        assert_eq!(
            (card.author_handle.as_str(), card.text.as_str()),
            ("@orig@example.org", "original")
        );
    }
}
