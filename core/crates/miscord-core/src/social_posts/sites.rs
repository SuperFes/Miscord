//! Cards for the sites with no open API of the kind the others have:
//! Instagram, through its public embed page (the one it gives sites to show
//! a post on); Steam's store and Workshop, through its public store API;
//! Pinterest, DeviantArt and Medal through their oEmbed; Bandcamp and
//! Tumblr through what their pages carry for everyone; pixiv through its
//! site's API, its pictures through pixiv.re (a third party, when the user
//! lets it); and Twitch, whose clips and videos only play in its own player.

use serde::Serialize;
use serde_json::Value;

use super::{
    MAX_DESCRIPTION, MAX_MEDIA, PostCard, PostMedia, PostMediaKind, PostNetwork, QuotedPost, clip, count,
    decode_entities, html_text, text, web_url,
};

/// A game's store details, for its card.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize)]
pub struct GameInfo {
    /// What it costs now, in the store's own words ("$19.99", "Free to Play").
    pub price: Option<String>,
    /// What it cost before the sale, when there's one.
    pub original_price: Option<String>,
    pub discount_percent: Option<u32>,
    /// When the sale ends.
    pub sale_ends_ms: Option<u64>,
    /// "Sep 17, 2020", or when it's to come out ("Q1 2027", "Coming soon").
    pub release: Option<String>,
    pub coming_soon: bool,
    pub early_access: bool,
    /// "Overwhelmingly Positive", of how many reviews, and how many liked it.
    pub reviews: Option<String>,
    pub review_count: Option<u32>,
    pub review_percent: Option<u32>,
    /// "Windows", "macOS", "Linux".
    pub platforms: Vec<String>,
    /// How it does on the Steam Deck: "Verified", "Playable" or "Unsupported".
    pub deck: Option<String>,
    pub genres: Vec<String>,
    pub developers: Vec<String>,
    pub metacritic: Option<u32>,
}

fn card(url: &str, network: PostNetwork, site: &str) -> PostCard {
    PostCard {
        url: url.to_owned(),
        network,
        site: site.to_owned(),
        author_name: String::new(),
        author_handle: String::new(),
        author_avatar: None,
        text: String::new(),
        warning: None,
        sensitive: false,
        created_ms: None,
        media: Vec::new(),
        quote: None,
        replies: None,
        reposts: None,
        likes: None,
        title: None,
        views: None,
        game: None,
        app: None,
    }
}

fn picture(url: String, width: Option<u32>, height: Option<u32>, alt: Option<String>) -> PostMedia {
    PostMedia {
        kind: PostMediaKind::Image,
        url,
        preview: None,
        alt,
        width,
        height,
        duration_secs: None,
    }
}

fn short(s: &str) -> String {
    match s.char_indices().nth(MAX_DESCRIPTION) {
        Some((end, _)) => format!("{}…", s[..end].trim_end()),
        None => s.to_owned(),
    }
}

fn ms(seconds: Option<u64>) -> Option<u64> {
    seconds.filter(|s| *s > 0).map(|s| s * 1000)
}

// ── Pages ───────────────────────────────────────────────────────────────

/// The value of `attr` in the first tag after `marker` in `html`.
pub(super) fn attr_after(html: &str, marker: &str, attr: &str) -> Option<String> {
    let at = html.find(marker)?;
    let tag_end = at + html[at..].find('>')?;
    let tag_start = html[..=at].rfind('<')?;
    let tag = &html[tag_start..tag_end];
    let key = format!("{attr}=\"");
    let start = tag.find(&format!(" {key}"))? + key.len() + 1;
    let end = start + tag[start..].find('"')?;
    Some(decode_entities(&tag[start..end]))
}

/// A page's `<meta property="…" content="…">`, OpenGraph's and Twitter's.
pub(super) fn meta(html: &str, property: &str) -> Option<String> {
    for quote in ['"', '\''] {
        let marker = format!("property={quote}{property}{quote}");
        let mut rest = html;
        while let Some(at) = rest.find(&marker) {
            let start = rest[..at].rfind('<')?;
            let end = at + rest[at..].find('>')?;
            let tag = &rest[start..end];
            if tag.starts_with("<meta") {
                for q in ['"', '\''] {
                    let key = format!("content={q}");
                    if let Some(i) = tag.find(&key) {
                        let value = &tag[i + key.len()..];
                        let value = &value[..value.find(q)?];
                        let value = decode_entities(value.trim());
                        return (!value.is_empty()).then_some(value);
                    }
                }
            }
            rest = &rest[end..];
        }
    }
    None
}

/// A number written out for people: "60,148,029".
fn written_count(s: &str) -> Option<u32> {
    let digits: String = s.chars().filter(|c| *c != ',' && *c != '.').collect();
    digits.parse().ok()
}

// ── Instagram ───────────────────────────────────────────────────────────

/// What Instagram's embed page carries for a video, or an album: its
/// `contextJSON`, a JSON string holding the post as Instagram's own API
/// has it.
pub fn instagram_context(html: &str) -> Option<Value> {
    let key = "\"contextJSON\":\"";
    let start = html.find(key)? + key.len() - 1;
    // The JSON string, to its closing quote.
    let mut end = start + 1;
    let bytes = html.as_bytes();
    while end < bytes.len() {
        match bytes[end] {
            b'\\' => end += 2,
            b'"' => break,
            _ => end += 1,
        }
    }
    let inner: String = serde_json::from_str(html.get(start..=end)?).ok()?;
    let context: Value = serde_json::from_str(&inner).ok()?;
    context.pointer("/gql_data/shortcode_media").cloned()
}

fn instagram_media(node: &Value) -> Option<PostMedia> {
    let (width, height) = match node.get("dimensions") {
        Some(d) => (count(d, "width"), count(d, "height")),
        None => (None, None),
    };
    let still = web_url(node, "display_url");
    let alt = text(node, "accessibility_caption");
    if node.get("is_video").and_then(Value::as_bool) == Some(true) {
        return Some(PostMedia {
            kind: PostMediaKind::Video,
            url: web_url(node, "video_url")?,
            preview: still,
            alt,
            width,
            height,
            duration_secs: node
                .get("video_duration")
                .and_then(Value::as_f64)
                .map(|d| d.round() as u32)
                .filter(|d| *d > 0),
        });
    }
    Some(picture(still?, width, height, alt))
}

/// An Instagram post from the post its embed page carries: who posted it,
/// its caption, its pictures and videos, and the counts.
pub fn instagram_card(url: &str, post: &Value) -> Option<PostCard> {
    let owner = post.get("owner")?;
    let username = text(owner, "username")?;
    let children = post
        .pointer("/edge_sidecar_to_children/edges")
        .and_then(Value::as_array);
    let media = match children {
        Some(edges) => edges
            .iter()
            .filter_map(|e| instagram_media(e.get("node")?))
            .take(MAX_MEDIA)
            .collect(),
        None => instagram_media(post).into_iter().collect(),
    };
    let caption = post
        .pointer("/edge_media_to_caption/edges/0/node/text")
        .and_then(Value::as_str)
        .unwrap_or_default();
    let mut card = card(url, PostNetwork::Instagram, "Instagram");
    card.author_name = text(owner, "full_name").unwrap_or_else(|| username.clone());
    card.author_handle = format!("@{username}");
    card.author_avatar = web_url(owner, "profile_pic_url");
    card.text = clip(caption);
    card.created_ms = ms(post.get("taken_at_timestamp").and_then(Value::as_u64));
    card.media = media;
    card.likes = post
        .pointer("/edge_liked_by/count")
        .and_then(Value::as_u64)
        .map(saturate);
    card.replies = post
        .pointer("/edge_media_to_comment/count")
        .and_then(Value::as_u64)
        .map(saturate);
    card.views = post.get("video_view_count").and_then(Value::as_u64).map(saturate);
    Some(card)
}

fn saturate(n: u64) -> u32 {
    u32::try_from(n).unwrap_or(u32::MAX)
}

/// Whether Instagram's embed page is of a video, shown there as a picture.
pub fn instagram_page_is_video(html: &str) -> bool {
    html.contains("data-media-type=\"GraphVideo\"")
}

/// An Instagram photo from its embed page's HTML, which has no
/// `contextJSON`: the poster, the picture, the caption and the likes.
pub fn instagram_page_card(url: &str, html: &str) -> Option<PostCard> {
    if html.contains("class=\"EmbedBrokenMedia\"") {
        return None;
    }
    let username = {
        let at = html.find("class=\"UsernameText\"")?;
        let start = at + html[at..].find('>')? + 1;
        let end = start + html[start..].find('<')?;
        decode_entities(html[start..end].trim())
    };
    if username.is_empty() {
        return None;
    }
    let image = attr_after(html, "class=\"EmbeddedMediaImage\"", "src").filter(|u| u.starts_with("https://"));
    let avatar = html.find("class=\"Avatar\"").and_then(|at| {
        let rest = &html[at..];
        let img = rest.find("<img")?;
        attr_after(&rest[img..], "<img", "src").filter(|u| u.starts_with("https://"))
    });
    // The caption: after the poster's name, up to the link to the comments.
    let caption = html.find("class=\"Caption\"").and_then(|at| {
        let rest = &html[at..];
        let name_end = rest.find("</a>")? + 4;
        let rest = &rest[name_end..];
        let end = rest
            .find("<div class=\"CaptionComments\"")
            .or_else(|| rest.find("</div>"))?;
        Some(html_text(&rest[..end]))
    });
    let likes = html.find(" likes</a>").and_then(|end| {
        let start = html[..end].rfind('>')? + 1;
        written_count(&html[start..end])
    });
    let comments = html.find("View all ").and_then(|at| {
        let rest = &html[at + "View all ".len()..];
        written_count(&rest[..rest.find(" comment")?])
    });
    let mut card = card(url, PostNetwork::Instagram, "Instagram");
    card.author_name = username.clone();
    card.author_handle = format!("@{username}");
    card.author_avatar = avatar;
    card.text = clip(caption.as_deref().unwrap_or_default());
    card.media = image.map(|u| picture(u, None, None, None)).into_iter().collect();
    card.likes = likes;
    card.replies = comments;
    Some(card)
}

// ── Steam ───────────────────────────────────────────────────────────────

/// A country Steam's store API can be asked in for the sale's end, from the
/// currency the store priced the game in for this device.
pub fn steam_country(currency: &str) -> &'static str {
    match currency {
        "EUR" => "DE",
        "GBP" => "GB",
        "CAD" => "CA",
        "AUD" => "AU",
        "NZD" => "NZ",
        "JPY" => "JP",
        "BRL" => "BR",
        "RUB" => "RU",
        "PLN" => "PL",
        "NOK" => "NO",
        "CHF" => "CH",
        "KRW" => "KR",
        "CNY" => "CN",
        "INR" => "IN",
        "MXN" => "MX",
        "TRY" => "TR",
        "UAH" => "UA",
        "SGD" => "SG",
        "HKD" => "HK",
        "TWD" => "TW",
        "ZAR" => "ZA",
        "SEK" => "SE",
        "DKK" => "DK",
        "CZK" => "CZ",
        "ILS" => "IL",
        "PHP" => "PH",
        "THB" => "TH",
        "IDR" => "ID",
        "MYR" => "MY",
        "VND" => "VN",
        "CLP" => "CL",
        "COP" => "CO",
        "PEN" => "PE",
        "ARS" => "AR",
        "KZT" => "KZ",
        "SAR" => "SA",
        "AED" => "AE",
        "QAR" => "QA",
        "KWD" => "KW",
        "CRC" => "CR",
        "UYU" => "UY",
        _ => "US",
    }
}

/// A game on Steam's store, from its `appdetails` (priced where this device
/// is) and, when there is one, its store item from `GetItems` (the sale's
/// end, the reviews and how it does on the Deck).
pub fn steam_card(url: &str, app: &Value, item: Option<&Value>) -> Option<PostCard> {
    let name = text(app, "name")?;
    let strings = |key: &str, field: &str| -> Vec<String> {
        app.get(key)
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
            .filter_map(|v| match v {
                Value::String(s) => Some(s.trim().to_owned()),
                _ => text(v, field),
            })
            .filter(|s| !s.is_empty())
            .take(4)
            .collect()
    };
    let price = app.get("price_overview");
    let discount = price.and_then(|p| count(p, "discount_percent")).filter(|d| *d > 0);
    let free = app.get("is_free").and_then(Value::as_bool) == Some(true);
    let release = app.get("release_date");
    let coming_soon = release.and_then(|r| r.get("coming_soon")).and_then(Value::as_bool) == Some(true);
    let genres = strings("genres", "description");
    let early_access = genres.iter().any(|g| g == "Early Access")
        || item.and_then(|i| i.get("is_early_access")).and_then(Value::as_bool) == Some(true);
    let mut platforms = Vec::new();
    if let Some(p) = app.get("platforms") {
        for (key, name) in [("windows", "Windows"), ("mac", "macOS"), ("linux", "Linux")] {
            if p.get(key).and_then(Value::as_bool) == Some(true) {
                platforms.push(name.to_owned());
            }
        }
    }
    let best = item.and_then(|i| i.get("best_purchase_option"));
    // The sale's end, when the store item's sale is the one priced here.
    let sale_ends_ms = best
        .filter(|b| count(b, "discount_pct") == discount)
        .and_then(|b| b.get("active_discounts")?.as_array())
        .into_iter()
        .flatten()
        .filter_map(|d| d.get("discount_end_date")?.as_u64())
        .max()
        .and_then(|s| ms(Some(s)))
        .filter(|_| discount.is_some());
    let reviews = item.and_then(|i| i.pointer("/reviews/summary_filtered"));
    let deck = item
        .and_then(|i| i.pointer("/platforms/steam_deck_compat_category"))
        .and_then(Value::as_u64)
        .and_then(|c| match c {
            3 => Some("Verified"),
            2 => Some("Playable"),
            1 => Some("Unsupported"),
            _ => None,
        });
    let game = GameInfo {
        price: if free {
            Some("Free to Play".into())
        } else {
            price.and_then(|p| text(p, "final_formatted"))
        },
        original_price: discount.and(price.and_then(|p| text(p, "initial_formatted"))),
        discount_percent: discount,
        sale_ends_ms,
        release: release.and_then(|r| text(r, "date")),
        coming_soon,
        early_access,
        reviews: reviews.and_then(|r| text(r, "review_score_label")),
        review_count: reviews.and_then(|r| count(r, "review_count")).filter(|n| *n > 0),
        review_percent: reviews.and_then(|r| count(r, "percent_positive")),
        platforms,
        deck: deck.map(str::to_owned),
        genres,
        developers: strings("developers", "name"),
        metacritic: app.pointer("/metacritic/score").and_then(Value::as_u64).map(saturate),
    };
    let header = web_url(app, "header_image");
    // The first trailer, to play in place, over the store's header picture.
    let trailer = app
        .get("movies")
        .and_then(Value::as_array)
        .and_then(|m| m.first())
        .and_then(|m| web_url(m, "hls_h264").or_else(|| m.pointer("/mp4/max")?.as_str().map(str::to_owned)))
        .filter(|u| u.starts_with("https://"));
    let media = match (trailer, header) {
        (Some(video), header) => vec![PostMedia {
            kind: PostMediaKind::Video,
            url: video,
            preview: header,
            alt: Some(format!("{name}: trailer")),
            width: Some(1280),
            height: Some(720),
            duration_secs: None,
        }],
        (None, Some(header)) => vec![picture(header, Some(460), Some(215), Some(name.clone()))],
        (None, None) => Vec::new(),
    };
    // Adult-only content, by the store's descriptors (3: sexual content
    // for adults, 4: frequent nudity or sexual content).
    let adult = app
        .pointer("/content_descriptors/ids")
        .and_then(Value::as_array)
        .is_some_and(|ids| ids.iter().any(|i| matches!(i.as_u64(), Some(3 | 4))));
    let description = text(app, "short_description")
        .map(|d| html_text(&d))
        .unwrap_or_default();
    let mut card = card(url, PostNetwork::Steam, "Steam");
    card.title = Some(name);
    card.text = short(&description);
    card.media = media;
    card.sensitive = adult;
    card.game = Some(game);
    Some(card)
}

/// Steam's BBCode ([h1], [b], [url=…]…[/url], [img]…[/img]) as plain text.
fn bbcode_text(s: &str) -> String {
    let mut out = String::new();
    let mut rest = s;
    while let Some(open) = rest.find('[') {
        out.push_str(&rest[..open]);
        let Some(close) = rest[open..].find(']') else {
            out.push_str(&rest[open..]);
            rest = "";
            break;
        };
        let tag = &rest[open + 1..open + close];
        rest = &rest[open + close + 1..];
        // A picture's address isn't text.
        if tag.eq_ignore_ascii_case("img") {
            rest = match rest.find("[/img]") {
                Some(end) => &rest[end + 6..],
                None => "",
            };
        }
    }
    out.push_str(rest);
    let lines: Vec<&str> = out.lines().map(str::trim).collect();
    lines
        .join("\n")
        .split("\n\n\n")
        .collect::<Vec<_>>()
        .join("\n\n")
        .trim()
        .to_owned()
}

/// A Steam Workshop item, from `GetPublishedFileDetails`.
pub fn steam_workshop_card(url: &str, file: &Value) -> Option<PostCard> {
    if count(file, "result") != Some(1) {
        return None;
    }
    let title = text(file, "title")?;
    let description = text(file, "description").map(|d| bbcode_text(&d)).unwrap_or_default();
    let mut card = card(url, PostNetwork::Steam, "Steam Workshop");
    card.title = Some(title.clone());
    card.text = short(&description);
    card.media = web_url(file, "preview_url")
        .map(|u| picture(u, None, None, Some(title)))
        .into_iter()
        .collect();
    card.created_ms = ms(file.get("time_created").and_then(Value::as_u64));
    card.views = count(file, "views");
    card.likes = count(file, "favorited");
    card.reposts = count(file, "subscriptions");
    Some(card)
}

// ── Pinterest, DeviantArt, Medal ────────────────────────────────────────

/// A pin, from Pinterest's oEmbed: its picture, a larger one than the
/// answer's, and who pinned it.
pub fn pinterest_card(url: &str, oembed: &Value) -> Option<PostCard> {
    let thumbnail = web_url(oembed, "thumbnail_url")?;
    let (width, height) = (count(oembed, "thumbnail_width"), count(oembed, "thumbnail_height"));
    // i.pinimg.com/236x/… comes at 736 wide too.
    let (url_big, width, height) = match (thumbnail.contains("/236x/"), width, height) {
        (true, Some(w), Some(h)) if w > 0 => (thumbnail.replacen("/236x/", "/736x/", 1), Some(736), Some(h * 736 / w)),
        _ => (thumbnail.clone(), width, height),
    };
    let title = text(oembed, "title");
    let mut card = card(url, PostNetwork::Pinterest, "Pinterest");
    card.author_name = text(oembed, "author_name").unwrap_or_default();
    card.media = vec![PostMedia {
        preview: Some(thumbnail),
        ..picture(url_big, width, height, title.clone())
    }];
    card.title = title;
    Some(card)
}

/// A deviation, from DeviantArt's oEmbed: the picture (or a writing's
/// title), who made it, when, and how it's done.
pub fn deviantart_card(url: &str, oembed: &Value) -> Option<PostCard> {
    let title = text(oembed, "title")?;
    let stats = oembed.pointer("/community/statistics/_attributes");
    let stat = |key: &str| {
        stats.and_then(|s| s.get(key)).and_then(|v| match v {
            Value::Number(n) => n.as_u64().map(saturate),
            Value::String(s) => s.parse().ok(),
            _ => None,
        })
    };
    let full = web_url(oembed, "fullsize_url")
        .or_else(|| web_url(oembed, "url").filter(|_| text(oembed, "type").as_deref() == Some("photo")));
    let mut card = card(url, PostNetwork::DeviantArt, "DeviantArt");
    card.author_name = text(oembed, "author_name").unwrap_or_default();
    card.media = full
        .map(|u| PostMedia {
            preview: web_url(oembed, "thumbnail_url"),
            ..picture(u, count(oembed, "width"), count(oembed, "height"), Some(title.clone()))
        })
        .into_iter()
        .collect();
    card.title = Some(title);
    card.sensitive = text(oembed, "safety").as_deref() == Some("adult");
    card.created_ms = text(oembed, "pubdate").and_then(|d| {
        let ts: jiff::Timestamp = d.parse().ok()?;
        u64::try_from(ts.as_millisecond()).ok()
    });
    card.views = stat("views");
    card.likes = stat("favorites");
    card.replies = stat("comments");
    Some(card)
}

/// A Medal clip, from its oEmbed (its title, who clipped it, a picture) and
/// the video its page offers to share, to play in place.
pub fn medal_card(url: &str, oembed: &Value, video: Option<String>) -> Option<PostCard> {
    let title = text(oembed, "title")?;
    let thumbnail = web_url(oembed, "thumbnail_url");
    let (width, height) = (count(oembed, "width"), count(oembed, "height"));
    let media = match video.filter(|v| v.starts_with("https://")) {
        Some(video) => PostMedia {
            kind: PostMediaKind::Video,
            url: video,
            preview: thumbnail,
            alt: Some(title.clone()),
            width,
            height,
            duration_secs: None,
        },
        None => picture(thumbnail?, width, height, Some(title.clone())),
    };
    let mut card = card(url, PostNetwork::Medal, "Medal");
    card.author_name = text(oembed, "author_name").unwrap_or_default();
    card.title = Some(title);
    card.media = vec![media];
    Some(card)
}

// ── Twitch ──────────────────────────────────────────────────────────────

/// A Twitch clip or video, which only Twitch's player shows (its API wants
/// every app's key): the channel, when the link says, and the player.
pub fn twitch_card(url: &str, link: &str, channel: Option<&str>, clip: bool) -> PostCard {
    let mut card = card(url, PostNetwork::Twitch, "Twitch");
    if let Some(channel) = channel {
        card.author_name = channel.to_owned();
    }
    card.title = Some(if clip { "Twitch clip" } else { "Twitch video" }.to_owned());
    card.media = vec![PostMedia {
        kind: PostMediaKind::Embed,
        url: link.to_owned(),
        preview: None,
        alt: None,
        width: Some(1280),
        height: Some(720),
        duration_secs: None,
    }];
    card
}

// ── Bandcamp ────────────────────────────────────────────────────────────

/// An album or track on Bandcamp, from what its page tells everyone: the
/// title, the artist, the cover and the player.
pub fn bandcamp_card(url: &str, html: &str) -> Option<PostCard> {
    let title = meta(html, "og:title")?;
    let artist = meta(html, "og:site_name").unwrap_or_default();
    // "Minecraft - Volume Alpha, by C418": the title without the artist.
    let title = match title.rsplit_once(", by ") {
        Some((t, by)) if !artist.is_empty() && by == artist => t.to_owned(),
        _ => title,
    };
    let cover = meta(html, "og:image").filter(|u| u.starts_with("https://"));
    let player = meta(html, "twitter:player")
        .filter(|u| u.starts_with("https://bandcamp.com/EmbeddedPlayer/"))
        .map(|u| u.replace("twittercard=true/", ""));
    let media = match (player, cover) {
        (Some(player), cover) => PostMedia {
            kind: PostMediaKind::Embed,
            url: player,
            preview: cover,
            alt: Some(title.clone()),
            width: Some(700),
            height: Some(700),
            duration_secs: None,
        },
        (None, Some(cover)) => picture(cover, Some(700), Some(700), Some(title.clone())),
        (None, None) => return None,
    };
    let mut card = card(url, PostNetwork::Bandcamp, "Bandcamp");
    card.author_name = artist;
    card.title = Some(title);
    card.text = meta(html, "og:description").unwrap_or_default();
    card.media = vec![media];
    Some(card)
}

// ── pixiv ───────────────────────────────────────────────────────────────

/// A picture on pixiv's server, through pixiv.re, which fetches it as
/// pixiv's site does; pixiv shows its pictures only on its own pages.
fn pixiv_proxied(url: &str) -> Option<String> {
    url.strip_prefix("https://i.pximg.net/")
        .map(|rest| format!("https://i.pixiv.re/{rest}"))
}

/// A pixiv work, from pixiv's `ajax/illust` answer, its pages' when it has
/// more than one, and who made it: its pictures, through pixiv.re when
/// `proxy` (otherwise none), its title, caption and counts.
pub fn pixiv_card(
    url: &str,
    illust: &Value,
    pages: Option<&Value>,
    user: Option<&Value>,
    proxy: bool,
) -> Option<PostCard> {
    let title = text(illust, "illustTitle")?;
    let user_name = text(illust, "userName").unwrap_or_default();
    let media: Vec<PostMedia> = if !proxy {
        Vec::new()
    } else if let Some(pages) = pages.and_then(Value::as_array).filter(|p| p.len() > 1) {
        pages
            .iter()
            .filter_map(|p| {
                let full = pixiv_proxied(p.pointer("/urls/regular")?.as_str()?)?;
                Some(PostMedia {
                    preview: p.pointer("/urls/small").and_then(Value::as_str).and_then(pixiv_proxied),
                    ..picture(full, count(p, "width"), count(p, "height"), Some(title.clone()))
                })
            })
            .take(MAX_MEDIA)
            .collect()
    } else {
        illust
            .pointer("/urls/regular")
            .and_then(Value::as_str)
            .and_then(pixiv_proxied)
            .map(|full| PostMedia {
                preview: illust
                    .pointer("/urls/small")
                    .and_then(Value::as_str)
                    .and_then(pixiv_proxied),
                ..picture(
                    full,
                    count(illust, "width"),
                    count(illust, "height"),
                    Some(title.clone()),
                )
            })
            .into_iter()
            .collect()
    };
    let comment = text(illust, "illustComment").map(|c| html_text(&c)).unwrap_or_default();
    let mut card = card(url, PostNetwork::Pixiv, "pixiv");
    card.author_name = user_name;
    card.author_handle = text(illust, "userAccount").map(|a| format!("@{a}")).unwrap_or_default();
    card.author_avatar = proxy
        .then(|| user.and_then(|u| u.get("imageBig").or(u.get("image"))?.as_str().and_then(pixiv_proxied)))
        .flatten();
    card.title = Some(title);
    card.text = short(&comment);
    card.media = media;
    // R-18 and R-18G.
    card.sensitive = count(illust, "xRestrict").is_some_and(|x| x > 0);
    card.created_ms = text(illust, "createDate").and_then(|d| {
        let ts: jiff::Timestamp = d.parse().ok()?;
        u64::try_from(ts.as_millisecond()).ok()
    });
    card.views = count(illust, "viewCount");
    card.likes = count(illust, "likeCount");
    card.reposts = count(illust, "bookmarkCount");
    card.replies = count(illust, "commentCount");
    Some(card)
}

// ── Tumblr ──────────────────────────────────────────────────────────────

/// The post a Tumblr post page carries for everyone (in its
/// `___INITIAL_STATE___`), in Tumblr's own post format.
pub fn tumblr_post(html: &str, id: &str) -> Option<Value> {
    let marker = "id=\"___INITIAL_STATE___\">";
    let start = html.find(marker)? + marker.len();
    let end = start + html[start..].find("</script>")?;
    let state: Value = serde_json::from_str(&html[start..end]).ok()?;
    fn find<'a>(v: &'a Value, id: &str, depth: usize) -> Option<&'a Value> {
        if depth > 12 {
            return None;
        }
        match v {
            Value::Object(o) => {
                if o.get("id").and_then(Value::as_str) == Some(id) && o.contains_key("content") {
                    return Some(v);
                }
                o.values().find_map(|v| find(v, id, depth + 1))
            }
            Value::Array(a) => a.iter().find_map(|v| find(v, id, depth + 1)),
            _ => None,
        }
    }
    find(&state, id, 0).cloned()
}

/// A Tumblr blog's avatar, the largest it has up to 128 wide.
fn tumblr_avatar(blog: &Value) -> Option<String> {
    let avatars = blog.get("avatar")?.as_array()?;
    avatars
        .iter()
        .filter(|a| count(a, "width").is_some_and(|w| w <= 128))
        .max_by_key(|a| count(a, "width"))
        .or_else(|| avatars.last())
        .and_then(|a| web_url(a, "url"))
}

/// What a post's blocks say, and their pictures, videos and sounds.
fn tumblr_blocks(blocks: &[Value], text_out: &mut Vec<String>, media: &mut Vec<PostMedia>) {
    for block in blocks {
        match block.get("type").and_then(Value::as_str) {
            Some("text") => {
                if let Some(t) = text(block, "text") {
                    let bullet = matches!(
                        block.get("subtype").and_then(Value::as_str),
                        Some("unordered-list-item")
                    );
                    text_out.push(if bullet { format!("• {t}") } else { t });
                }
            }
            Some("image") => {
                // The first is the largest.
                if let Some(best) = block.get("media").and_then(Value::as_array).and_then(|m| m.first()) {
                    let preview = block
                        .get("media")
                        .and_then(Value::as_array)
                        .and_then(|m| m.iter().find(|i| count(i, "width").is_some_and(|w| w <= 640)))
                        .and_then(|i| web_url(i, "url"));
                    if let Some(url) = web_url(best, "url") {
                        media.push(PostMedia {
                            preview,
                            ..picture(
                                url,
                                count(best, "width"),
                                count(best, "height"),
                                text(block, "alt_text"),
                            )
                        });
                    }
                }
            }
            Some("video") => {
                let file = block.get("media").and_then(|m| match m {
                    Value::Array(a) => a.first(),
                    other => Some(other),
                });
                if let Some(url) = file.and_then(|f| web_url(f, "url")) {
                    media.push(PostMedia {
                        kind: PostMediaKind::Video,
                        url,
                        preview: block
                            .get("poster")
                            .and_then(Value::as_array)
                            .and_then(|p| p.first())
                            .and_then(|p| web_url(p, "url")),
                        alt: None,
                        width: file.and_then(|f| count(f, "width")),
                        height: file.and_then(|f| count(f, "height")),
                        duration_secs: None,
                    });
                }
            }
            Some("audio") => {
                let file = block.get("media").and_then(|m| match m {
                    Value::Array(a) => a.first(),
                    other => Some(other),
                });
                if let Some(url) = file.and_then(|f| web_url(f, "url")) {
                    media.push(PostMedia {
                        kind: PostMediaKind::Audio,
                        url,
                        preview: None,
                        alt: text(block, "title"),
                        width: None,
                        height: None,
                        duration_secs: None,
                    });
                }
            }
            Some("link") => {
                if let Some(link) = web_url(block, "url") {
                    text_out.push(text(block, "title").map(|t| format!("{t}\n{link}")).unwrap_or(link));
                }
            }
            _ => {}
        }
    }
}

/// A Tumblr post, in Tumblr's own post format (its page's, or its API's): its
/// blog, what it says, its pictures and videos, and its notes. A reblog
/// with nothing of its own is the post it reblogs, quoted.
pub fn tumblr_card(url: &str, post: &Value) -> Option<PostCard> {
    let field = |camel: &str, snake: &str| post.get(camel).or_else(|| post.get(snake));
    let blog = post.get("blog")?;
    let name = text(blog, "name").or_else(|| field("blogName", "blog_name")?.as_str().map(str::to_owned))?;
    let empty = Vec::new();
    let content = post.get("content").and_then(Value::as_array).unwrap_or(&empty);
    let trail = post.get("trail").and_then(Value::as_array).unwrap_or(&empty);
    let mut texts = Vec::new();
    let mut media = Vec::new();
    tumblr_blocks(content, &mut texts, &mut media);
    let mut quote = None;
    if let Some(first) = trail.first() {
        let mut trail_texts = Vec::new();
        tumblr_blocks(
            first.get("content").and_then(Value::as_array).unwrap_or(&empty),
            &mut trail_texts,
            &mut media,
        );
        let from = first
            .pointer("/blog/name")
            .and_then(Value::as_str)
            .or_else(|| first.pointer("/broken_blog_name").and_then(Value::as_str))
            .unwrap_or_default()
            .to_owned();
        if texts.is_empty() {
            texts = trail_texts;
            if !from.is_empty() && from != name {
                texts.insert(0, format!("↻ {from}"));
            }
        } else if !trail_texts.is_empty() {
            quote = Some(QuotedPost {
                author_name: from.clone(),
                author_handle: if from.is_empty() {
                    String::new()
                } else {
                    format!("@{from}")
                },
                text: clip(&trail_texts.join("\n\n")),
            });
        }
    }
    media.truncate(MAX_MEDIA);
    let mut card = card(url, PostNetwork::Tumblr, "Tumblr");
    card.author_name = text(blog, "title")
        .filter(|t| !t.is_empty())
        .unwrap_or_else(|| name.clone());
    card.author_handle = format!("@{name}");
    card.author_avatar = tumblr_avatar(blog);
    card.text = clip(&texts.join("\n\n"));
    card.media = media;
    card.quote = quote;
    card.sensitive = field("isNsfw", "is_nsfw").and_then(Value::as_bool) == Some(true)
        || text(post, "classification").is_some_and(|c| c != "clean");
    card.created_ms = ms(post.get("timestamp").and_then(Value::as_u64));
    card.likes = field("likeCount", "like_count").and_then(Value::as_u64).map(saturate);
    card.reposts = field("reblogCount", "reblog_count")
        .and_then(Value::as_u64)
        .map(saturate);
    card.replies = field("replyCount", "reply_count").and_then(Value::as_u64).map(saturate);
    if card.text.is_empty() && card.media.is_empty() {
        return None;
    }
    Some(card)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn instagram_videos_and_albums_become_cards() {
        let post = json!({
            "__typename": "GraphVideo",
            "is_video": true,
            "display_url": "https://scontent.cdninstagram.com/still.jpg",
            "video_url": "https://scontent.cdninstagram.com/clip.mp4",
            "dimensions": {"width": 1080, "height": 1920},
            "video_duration": 13.03,
            "video_view_count": 32394362,
            "edge_media_to_caption": {"edges": [{"node": {"text": "turn your phone upside down"}}]},
            "edge_media_to_comment": {"count": 11732},
            "edge_liked_by": {"count": 748517},
            "taken_at_timestamp": 1700000000,
            "owner": {"username": "instagram", "profile_pic_url": "https://scontent.cdninstagram.com/me.jpg"}
        });
        let card = instagram_card("https://www.instagram.com/reel/X/", &post).unwrap();
        assert_eq!(card.network, PostNetwork::Instagram);
        assert_eq!(card.author_handle, "@instagram");
        assert_eq!(card.text, "turn your phone upside down");
        assert_eq!(card.media[0].kind, PostMediaKind::Video);
        assert_eq!(card.media[0].url, "https://scontent.cdninstagram.com/clip.mp4");
        assert_eq!(card.media[0].duration_secs, Some(13));
        assert_eq!(
            (card.likes, card.replies, card.views),
            (Some(748517), Some(11732), Some(32394362))
        );
        assert_eq!(card.created_ms, Some(1_700_000_000_000));

        let album = json!({
            "owner": {"username": "a"},
            "edge_sidecar_to_children": {"edges": [
                {"node": {"is_video": false, "display_url": "https://x.cdninstagram.com/1.jpg"}},
                {"node": {"is_video": true, "display_url": "https://x.cdninstagram.com/2.jpg", "video_url": "https://x.cdninstagram.com/2.mp4"}},
                {"node": {"is_video": false, "display_url": "http://not-https/3.jpg"}}
            ]}
        });
        let card = instagram_card("u", &album).unwrap();
        assert_eq!(card.media.len(), 2);
        assert_eq!(card.media[1].kind, PostMediaKind::Video);
    }

    #[test]
    fn instagram_context_is_read_from_the_page() {
        let inner = json!({"gql_data": {"shortcode_media": {"owner": {"username": "me"}}}}).to_string();
        let page = format!(
            "<script>x([{{\"isRichEmbed\":true,\"contextJSON\":{}}}])</script>",
            serde_json::to_string(&inner).unwrap()
        );
        assert_eq!(instagram_context(&page).unwrap()["owner"]["username"], "me");
        assert!(instagram_context("{\"contextJSON\":null}").is_none());
    }

    #[test]
    fn instagram_photos_are_read_from_the_page() {
        let page = r#"<div class="Header"><a class="Avatar" href="x"><img src="https://scontent.cdninstagram.com/avatar.jpg?a=1&amp;b=2" /></a>
            <div class="HeaderText"><a class="Username" href="x"><span class="UsernameText">world_record_egg</span></a></div></div>
            <a class="EmbeddedMedia" href="x" data-media-type="GraphImage"><img class="EmbeddedMediaImage" alt="Instagram post" src="https://scontent.cdninstagram.com/egg.jpg?x=1&amp;y=2" /></a>
            <div class="SocialProof"><a href="x">60,148,029 likes</a></div>
            <div class="Caption"><a class="CaptionUsername" href="x">world_record_egg</a><br /><br />Let&#039;s set a world record<br /><a href="/explore/tags/Egg/">#Egg</a><div class="CaptionComments"><a href="x">View all 3,756,993 comments</a></div></div>"#;
        let card = instagram_page_card("https://www.instagram.com/p/BsOGulcndj-/", page).unwrap();
        assert_eq!(card.author_handle, "@world_record_egg");
        assert_eq!(
            card.author_avatar.as_deref(),
            Some("https://scontent.cdninstagram.com/avatar.jpg?a=1&b=2")
        );
        assert_eq!(card.media[0].url, "https://scontent.cdninstagram.com/egg.jpg?x=1&y=2");
        assert_eq!(card.text, "Let's set a world record\n#Egg");
        assert_eq!(card.likes, Some(60_148_029));
        assert_eq!(card.replies, Some(3_756_993));
        assert!(!instagram_page_is_video(page));
        assert!(instagram_page_card("u", r#"<div class="EmbedBrokenMedia"></div>"#).is_none());
    }

    fn hades() -> Value {
        json!({
            "name": "Hades",
            "is_free": false,
            "short_description": "Defy the god of the dead &amp; hack and slash.",
            "header_image": "https://shared.akamai.steamstatic.com/header.jpg",
            "developers": ["Supergiant Games"],
            "genres": [{"id": "1", "description": "Action"}, {"id": "23", "description": "Indie"}],
            "platforms": {"windows": true, "mac": true, "linux": false},
            "metacritic": {"score": 93},
            "release_date": {"coming_soon": false, "date": "Sep 17, 2020"},
            "price_overview": {"discount_percent": 60, "initial_formatted": "$24.99", "final_formatted": "$9.99"},
            "movies": [{"hls_h264": "https://video.akamai.steamstatic.com/trailer.m3u8"}],
            "content_descriptors": {"ids": [2, 5]}
        })
    }

    #[test]
    fn steam_games_carry_their_price_and_sale() {
        let item = json!({
            "best_purchase_option": {"discount_pct": 60, "active_discounts": [{"discount_end_date": 1797616835}]},
            "reviews": {"summary_filtered": {"review_count": 288958, "percent_positive": 97, "review_score_label": "Overwhelmingly Positive"}},
            "platforms": {"steam_deck_compat_category": 3}
        });
        let card = steam_card(
            "https://store.steampowered.com/app/1145360/Hades/",
            &hades(),
            Some(&item),
        )
        .unwrap();
        assert_eq!(card.title.as_deref(), Some("Hades"));
        assert_eq!(card.text, "Defy the god of the dead & hack and slash.");
        assert_eq!(card.media[0].kind, PostMediaKind::Video);
        assert_eq!(
            card.media[0].preview.as_deref(),
            Some("https://shared.akamai.steamstatic.com/header.jpg")
        );
        assert!(!card.sensitive);
        let game = card.game.unwrap();
        assert_eq!(game.price.as_deref(), Some("$9.99"));
        assert_eq!(game.original_price.as_deref(), Some("$24.99"));
        assert_eq!(game.discount_percent, Some(60));
        assert_eq!(game.sale_ends_ms, Some(1_797_616_835_000));
        assert_eq!(game.reviews.as_deref(), Some("Overwhelmingly Positive"));
        assert_eq!((game.review_count, game.review_percent), (Some(288958), Some(97)));
        assert_eq!(game.platforms, ["Windows", "macOS"]);
        assert_eq!(game.deck.as_deref(), Some("Verified"));
        assert_eq!(game.genres, ["Action", "Indie"]);
        assert_eq!(game.developers, ["Supergiant Games"]);
        assert_eq!(game.metacritic, Some(93));
        assert_eq!(game.release.as_deref(), Some("Sep 17, 2020"));

        // Without the store item, or when its sale isn't the one priced
        // here, there's no end to show.
        let card = steam_card("u", &hades(), None).unwrap();
        assert_eq!(card.game.unwrap().sale_ends_ms, None);
        let other =
            json!({"best_purchase_option": {"discount_pct": 10, "active_discounts": [{"discount_end_date": 5}]}});
        assert_eq!(
            steam_card("u", &hades(), Some(&other))
                .unwrap()
                .game
                .unwrap()
                .sale_ends_ms,
            None
        );
    }

    #[test]
    fn free_and_adult_steam_games() {
        let mut app = hades();
        app["is_free"] = json!(true);
        app.as_object_mut().unwrap().remove("price_overview");
        app.as_object_mut().unwrap().remove("movies");
        app["content_descriptors"] = json!({"ids": [3]});
        let card = steam_card("u", &app, None).unwrap();
        let game = card.game.as_ref().unwrap();
        assert_eq!(game.price.as_deref(), Some("Free to Play"));
        assert_eq!(game.discount_percent, None);
        assert_eq!(card.media[0].kind, PostMediaKind::Image);
        assert!(card.sensitive);
        assert_eq!(steam_country("EUR"), "DE");
        assert_eq!(steam_country("XYZ"), "US");
    }

    #[test]
    fn steam_workshop_items() {
        let file = json!({
            "result": 1, "title": "Skill Recovery Journal",
            "description": "[h1][i]Lore-friendly solution.[/i][/h1]\n[img]https://example.com/a.png[/img]\nCraftable journals.",
            "preview_url": "https://images.steamusercontent.com/ugc/1/", "time_created": 1600000000,
            "subscriptions": 500000, "favorited": 20000, "views": 900000
        });
        let card = steam_workshop_card("u", &file).unwrap();
        assert_eq!(card.site, "Steam Workshop");
        assert_eq!(card.text, "Lore-friendly solution.\n\nCraftable journals.");
        assert_eq!(card.reposts, Some(500000));
        assert!(steam_workshop_card("u", &json!({"result": 9})).is_none());
    }

    #[test]
    fn pinterest_deviantart_and_medal() {
        let pin = json!({"title": "Next stop: Pinterest!", "author_name": "Kent Brewster",
            "thumbnail_url": "https://i.pinimg.com/236x/a7/66/56/a.jpg", "thumbnail_width": 236, "thumbnail_height": 176});
        let card = pinterest_card("u", &pin).unwrap();
        assert_eq!(card.media[0].url, "https://i.pinimg.com/736x/a7/66/56/a.jpg");
        assert_eq!((card.media[0].width, card.media[0].height), (Some(736), Some(548)));

        let art = json!({"type": "link", "title": "Flourish", "author_name": "relhom", "safety": "nonadult",
            "pubdate": "2026-07-25T10:57:20-07:00",
            "community": {"statistics": {"_attributes": {"views": 405313, "favorites": 130, "comments": 37}}},
            "fullsize_url": "https://images-wixmp.com/full.jpg", "width": 1192, "height": 670,
            "thumbnail_url": "https://images-wixmp.com/300w.jpg"});
        let card = deviantart_card("u", &art).unwrap();
        assert_eq!(card.media[0].url, "https://images-wixmp.com/full.jpg");
        assert_eq!(
            (card.views, card.likes, card.replies),
            (Some(405313), Some(130), Some(37))
        );
        assert!(!card.sensitive);
        assert!(card.created_ms.is_some());
        let mut adult = art.clone();
        adult["safety"] = json!("adult");
        assert!(deviantart_card("u", &adult).unwrap().sensitive);

        let clip = json!({"title": "BAM BAM", "author_name": "_ANG33L_", "width": 854, "height": 480,
            "thumbnail_url": "https://cdn.medal.tv/thumb.jpg"});
        let card = medal_card("u", &clip, Some("https://medal.tv/api/content/x/socialVideoUrl".into())).unwrap();
        assert_eq!(card.media[0].kind, PostMediaKind::Video);
        assert_eq!(card.media[0].preview.as_deref(), Some("https://cdn.medal.tv/thumb.jpg"));
        assert_eq!(
            medal_card("u", &clip, None).unwrap().media[0].kind,
            PostMediaKind::Image
        );
    }

    #[test]
    fn bandcamp_pages() {
        let page = r#"<meta property="og:title" content="Minecraft - Volume Alpha, by C418">
            <meta property="og:site_name" content="C418"><meta property="og:description" content="24 track album">
            <meta property="og:image" content="https://f4.bcbits.com/img/a3390257927_5.jpg">
            <meta property="twitter:player" content="https://bandcamp.com/EmbeddedPlayer/v=2/album=1349219244/size=large/twittercard=true/">"#;
        let card = bandcamp_card("u", page).unwrap();
        assert_eq!(card.title.as_deref(), Some("Minecraft - Volume Alpha"));
        assert_eq!(card.author_name, "C418");
        assert_eq!(card.text, "24 track album");
        assert_eq!(card.media[0].kind, PostMediaKind::Embed);
        assert_eq!(
            card.media[0].url,
            "https://bandcamp.com/EmbeddedPlayer/v=2/album=1349219244/size=large/"
        );
        assert!(bandcamp_card("u", "<html></html>").is_none());
    }

    #[test]
    fn pixiv_pictures_go_through_pixiv_re_when_let() {
        let illust = json!({"illustTitle": "Wolf", "illustComment": "a <br />comment", "userName": "Rag",
            "userAccount": "rag", "xRestrict": 0, "width": 1001, "height": 1505, "likeCount": 3420,
            "bookmarkCount": 4238, "viewCount": 18713, "commentCount": 13, "createDate": "2026-12-11T15:00:00+00:00",
            "urls": {"small": "https://i.pximg.net/c/540x540_70/img-master/a.jpg", "regular": "https://i.pximg.net/img-master/a.jpg"}});
        let user = json!({"image": "https://i.pximg.net/user-profile/me_50.png"});
        let card = pixiv_card("u", &illust, None, Some(&user), true).unwrap();
        assert_eq!(card.media[0].url, "https://i.pixiv.re/img-master/a.jpg");
        assert_eq!(
            card.media[0].preview.as_deref(),
            Some("https://i.pixiv.re/c/540x540_70/img-master/a.jpg")
        );
        assert_eq!(
            card.author_avatar.as_deref(),
            Some("https://i.pixiv.re/user-profile/me_50.png")
        );
        assert_eq!(card.text, "a \ncomment");
        assert_eq!(card.author_handle, "@rag");
        assert!(!card.sensitive);
        let card = pixiv_card("u", &illust, None, Some(&user), false).unwrap();
        assert!(card.media.is_empty() && card.author_avatar.is_none());
        let pages = json!([{"urls": {"regular": "https://i.pximg.net/p0.jpg"}}, {"urls": {"regular": "https://i.pximg.net/p1.jpg"}}]);
        let mut r18 = illust.clone();
        r18["xRestrict"] = json!(1);
        let card = pixiv_card("u", &r18, Some(&pages), None, true).unwrap();
        assert_eq!(card.media.len(), 2);
        assert!(card.sensitive);
    }

    #[test]
    fn twitch_cards_play_its_player() {
        let card = twitch_card("u", "https://clips.twitch.tv/Slug", Some("twitch"), true);
        assert_eq!(card.media[0].kind, PostMediaKind::Embed);
        assert_eq!(card.author_name, "twitch");
    }

    #[test]
    fn tumblr_posts_from_their_page() {
        let state = json!({"PeeprRoute": {"initialTimeline": {"objects": [{
            "id": "832577330595643392", "blogName": "staff", "timestamp": 1794007616,
            "likeCount": 24238, "reblogCount": 3383, "isNsfw": false, "classification": "clean",
            "blog": {"name": "staff", "title": "Tumblr Staff", "avatar": [
                {"width": 512, "url": "https://64.media.tumblr.com/512.pnj"},
                {"width": 128, "url": "https://64.media.tumblr.com/128.pnj"}]},
            "content": [],
            "trail": [{"blog": {"name": "safety"}, "content": [
                {"type": "text", "text": "AO3 is down"},
                {"type": "text", "subtype": "unordered-list-item", "text": "Be careful"},
                {"type": "image", "alt_text": "a cat", "media": [
                    {"url": "https://64.media.tumblr.com/1280.jpg", "width": 1280, "height": 720},
                    {"url": "https://64.media.tumblr.com/640.jpg", "width": 640, "height": 360}]}]}]
        }]}}});
        let page = format!("<script type=\"application/json\" id=\"___INITIAL_STATE___\">{state}</script>");
        let post = tumblr_post(&page, "832577330595643392").unwrap();
        let card = tumblr_card("u", &post).unwrap();
        assert_eq!(card.author_name, "Tumblr Staff");
        assert_eq!(card.author_handle, "@staff");
        assert_eq!(
            card.author_avatar.as_deref(),
            Some("https://64.media.tumblr.com/128.pnj")
        );
        assert_eq!(card.text, "↻ safety\n\nAO3 is down\n\n• Be careful");
        assert_eq!(card.media[0].url, "https://64.media.tumblr.com/1280.jpg");
        assert_eq!(
            card.media[0].preview.as_deref(),
            Some("https://64.media.tumblr.com/640.jpg")
        );
        assert_eq!(card.media[0].alt.as_deref(), Some("a cat"));
        assert_eq!((card.likes, card.reposts), (Some(24238), Some(3383)));
        assert_eq!(card.created_ms, Some(1_794_007_616_000));
        assert!(tumblr_post(&page, "1").is_none());
    }

    #[test]
    fn links_to_the_sites() {
        use super::super::{PostLink as L, parse};
        assert_eq!(
            parse("https://www.instagram.com/p/BsOGulcndj-/?utm_source=ig_web_copy_link"),
            Some(L::Instagram {
                code: "BsOGulcndj-".into(),
                reel: false
            })
        );
        assert_eq!(
            parse("https://instagram.com/reel/DgvENhohMuK/"),
            Some(L::Instagram {
                code: "DgvENhohMuK".into(),
                reel: true
            })
        );
        assert_eq!(
            parse("https://www.ddinstagram.com/someone/p/Abc_12/"),
            Some(L::Instagram {
                code: "Abc_12".into(),
                reel: false
            })
        );
        assert_eq!(parse("https://www.instagram.com/someone/"), None);
        assert_eq!(
            parse("https://store.steampowered.com/app/1145360/Hades/"),
            Some(L::SteamApp { id: "1145360".into() })
        );
        assert_eq!(
            parse("https://steamcommunity.com/sharedfiles/filedetails/?id=2503622437"),
            Some(L::SteamWorkshop {
                id: "2503622437".into()
            })
        );
        assert_eq!(
            parse("https://www.pinterest.co.uk/pin/99360735500167749/"),
            Some(L::Pinterest {
                id: "99360735500167749".into()
            })
        );
        assert_eq!(
            parse("https://de.pinterest.com/pin/1/"),
            Some(L::Pinterest { id: "1".into() })
        );
        assert_eq!(parse("https://www.pinterest.com/kentbrew/"), None);
        assert_eq!(
            parse("https://relhom.deviantart.com/art/Flourish-1360476946"),
            Some(L::DeviantArt {
                url: "https://www.deviantart.com/relhom/art/Flourish-1360476946".into()
            })
        );
        assert_eq!(parse("https://www.deviantart.com/relhom/art/Flourish"), None);
        assert_eq!(
            parse("https://medal.tv/games/valorant/clips/o2sfmH8b27G6h9Fgc/xyz?invite=1"),
            Some(L::Medal {
                url: "https://medal.tv/games/valorant/clips/o2sfmH8b27G6h9Fgc".into(),
                short: false
            })
        );
        assert_eq!(
            parse("https://medal.tv/clips/o2sfmH8b27G6h9Fgc"),
            Some(L::Medal {
                url: "https://medal.tv/clips/o2sfmH8b27G6h9Fgc".into(),
                short: true
            })
        );
        assert_eq!(
            parse("https://www.twitch.tv/twitch/clip/AwkwardHelplessSalamander-abc"),
            Some(L::Twitch {
                link: "https://clips.twitch.tv/AwkwardHelplessSalamander-abc".into(),
                channel: Some("twitch".into()),
                clip: true
            })
        );
        assert_eq!(
            parse("https://www.twitch.tv/videos/123456"),
            Some(L::Twitch {
                link: "https://www.twitch.tv/videos/123456".into(),
                channel: None,
                clip: false
            })
        );
        assert_eq!(parse("https://www.twitch.tv/somechannel"), None);
        assert_eq!(
            parse("https://c418.bandcamp.com/album/minecraft-volume-alpha"),
            Some(L::Bandcamp {
                url: "https://c418.bandcamp.com/album/minecraft-volume-alpha".into()
            })
        );
        assert_eq!(parse("https://bandcamp.com/discover"), None);
        assert_eq!(
            parse("https://www.pixiv.net/en/artworks/153120524"),
            Some(L::Pixiv { id: "153120524".into() })
        );
        assert_eq!(
            parse("https://www.pixiv.net/member_illust.php?mode=medium&illust_id=42"),
            Some(L::Pixiv { id: "42".into() })
        );
        assert_eq!(
            parse("https://www.tumblr.com/staff/832577330595643392/a-title"),
            Some(L::Tumblr {
                blog: "staff".into(),
                id: "832577330595643392".into()
            })
        );
        assert_eq!(
            parse("https://staff.tumblr.com/post/832577330595643392"),
            Some(L::Tumblr {
                blog: "staff".into(),
                id: "832577330595643392".into()
            })
        );
    }

    /// Asks the real sites: `cargo test -p miscord-core live_sites -- --ignored --nocapture`.
    #[tokio::test]
    #[ignore]
    async fn live_sites() {
        let cards = super::super::PostCards::default();
        let keys = super::super::SiteKeys {
            pixiv_proxy: true,
            ..Default::default()
        };
        for url in [
            "https://www.instagram.com/p/BsOGulcndj-/",
            "https://www.instagram.com/reel/DgvENhohMuK/",
            "https://www.instagram.com/p/DgvENhohMuK/",
            "https://store.steampowered.com/app/1145360/Hades/",
            "https://store.steampowered.com/app/5275590/Dirt_Town/",
            "https://steamcommunity.com/sharedfiles/filedetails/?id=2503622437",
            "https://www.pinterest.com/pin/99360735500167749/",
            "https://www.deviantart.com/relhom/art/Flourish-1360476946",
            "https://medal.tv/games/valorant/clips/o2sfmH8b27G6h9Fgc",
            "https://medal.tv/clips/o2sfmH8b27G6h9Fgc",
            "https://c418.bandcamp.com/album/minecraft-volume-alpha",
            "https://www.pixiv.net/en/artworks/153120524",
            "https://staff.tumblr.com/post/832577330595643392",
        ] {
            let card = cards.card(url, &keys).await;
            match card {
                Some(c) => println!(
                    "OK {url}\n   {} {} | {:?} | {} media {:?} | likes {:?} views {:?}\n   {:?}\n   {:?}",
                    c.author_name,
                    c.author_handle,
                    c.title,
                    c.media.len(),
                    c.media
                        .first()
                        .map(|m| (m.kind, m.url.chars().take(70).collect::<String>())),
                    c.likes,
                    c.views,
                    c.text.chars().take(80).collect::<String>(),
                    c.game
                ),
                None => println!("NONE {url}"),
            }
        }
    }

    #[test]
    fn meta_tags() {
        let page = "<meta property='og:title' content='A &amp; B'><meta content=\"x\" property=\"og:image\">";
        assert_eq!(meta(page, "og:title").as_deref(), Some("A & B"));
        assert_eq!(meta(page, "og:image").as_deref(), Some("x"));
        assert_eq!(meta(page, "og:video"), None);
    }
}
