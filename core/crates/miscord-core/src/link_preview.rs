//! Link previews from the homeserver's URL preview API. The server fetches
//! the page and hands back its OpenGraph data, so the site never sees the
//! reader's address, but the homeserver does see the URL: see
//! [`previews_allowed`].

use matrix_sdk::ruma::events::StateEventType;
use matrix_sdk::{Client, Room};
use serde_json::Value;

use crate::privacy::LinkPreviews;
use crate::session::Result;

/// The longest description kept, in characters.
const MAX_DESCRIPTION: usize = 350;

/// What a page says about itself.
#[derive(Clone, Debug, Default, PartialEq, Eq, serde::Serialize)]
pub struct LinkPreview {
    /// The previewed URL as it appeared in the message.
    pub url: String,
    pub title: Option<String>,
    pub description: Option<String>,
    pub site_name: Option<String>,
    /// An `mxc://` copy of the page's image, made by the homeserver.
    pub image: Option<String>,
    pub image_width: Option<u32>,
    pub image_height: Option<u32>,
    /// An encrypted image the sender bundled, as a media source to download
    /// and decrypt; [`Self::image`] is then empty.
    pub image_source: Option<String>,
}

/// Where senders bundle their previews in a message ([MSC4095]).
///
/// [MSC4095]: https://github.com/matrix-org/matrix-spec-proposals/pull/4095
pub const BUNDLED: &str = "com.beeper.linkpreviews";

/// The web links in a message to preview: up to three, each once, leaving
/// out ones in angle brackets, which is how Discord says "no preview".
pub fn urls_to_preview(markdown: &str) -> Vec<String> {
    let mut found: Vec<String> = Vec::new();
    let mut rest = markdown;
    let mut offset = 0;
    while let Some(at) = rest.find("http://").into_iter().chain(rest.find("https://")).min() {
        let start = offset + at;
        let link = &markdown[start..];
        let end = link.find(|c: char| c.is_whitespace() || "<>()[]\"'`".contains(c)).unwrap_or(link.len());
        let url = link[..end].trim_end_matches(['.', ',', '!', '?', ';', ':']);
        let suppressed = markdown[..start].ends_with('<');
        if !suppressed && is_web(url) && !found.iter().any(|f| f == url) {
            found.push(url.to_owned());
        }
        if found.len() == 3 {
            break;
        }
        offset = start + end.max(1);
        rest = &markdown[offset..];
    }
    found
}

/// A preview as senders bundle it in their message ([`BUNDLED`]).
pub fn to_bundle(preview: &LinkPreview) -> Value {
    let mut fields = serde_json::Map::new();
    fields.insert("matched_url".into(), preview.url.clone().into());
    for (key, value) in [
        ("og:title", &preview.title),
        ("og:description", &preview.description),
        ("og:site_name", &preview.site_name),
        ("og:image", &preview.image),
    ] {
        if let Some(value) = value {
            fields.insert(key.into(), value.clone().into());
        }
    }
    if let Some(w) = preview.image_width {
        fields.insert("og:image:width".into(), w.into());
    }
    if let Some(h) = preview.image_height {
        fields.insert("og:image:height".into(), h.into());
    }
    Value::Object(fields)
}

/// The previews bundled in a message's `content`: `None` when there are
/// none, `Some(empty)` when the sender removed them.
pub fn bundled(content: &Value) -> Option<Vec<LinkPreview>> {
    let list = content.get(BUNDLED)?.as_array()?;
    Some(
        list.iter()
            .filter_map(|p| {
                let url = p.get("matched_url").and_then(Value::as_str)?;
                let mut preview = parse(url, p)?;
                if let Some(file) = p.get("beeper:image:encryption").filter(|e| e.is_object()) {
                    preview.image_source = Some(serde_json::json!({ "file": file }).to_string());
                    preview.image = None;
                }
                Some(preview)
            })
            .collect(),
    )
}

/// The preview of `url`, or `None` when the server has nothing useful for
/// it. Only `http` and `https` URLs are sent to the server.
pub async fn fetch(client: &Client, url: &str) -> Result<Option<LinkPreview>> {
    if !is_web(url) {
        return Ok(None);
    }
    let data = client.media().get_media_preview(url, None).await?;
    Ok(data
        .and_then(|raw| serde_json::from_str(raw.get()).ok())
        .and_then(|json| parse(url, &json)))
}

/// The event type for turning previews off: a room's state for everyone in
/// it, its account data for one person, as Element does.
const PREVIEW_URLS: &str = "org.matrix.room.preview_urls";

/// Whether to preview links in `room`, given where the user wants them
/// (`wanted`). Their own choice for the room comes first. Otherwise by
/// default not in encrypted rooms, as in other clients, since asking would
/// tell the homeserver what was linked; not where the room's admins
/// turned previews off.
pub async fn previews_allowed(room: &Room, wanted: LinkPreviews) -> bool {
    match own_choice(room).await {
        Some(mine) => mine,
        None => default_allowed(room, wanted).await,
    }
}

/// Whether to show previews the sender bundled in `room`: they don't ask
/// the homeserver about the link, so encryption doesn't matter, only
/// whether the user wants previews at all here.
pub async fn bundled_allowed(room: &Room, wanted: LinkPreviews) -> bool {
    match own_choice(room).await {
        Some(mine) => mine,
        None => wanted != LinkPreviews::Off,
    }
}

/// [`previews_allowed`] without the user's own choice for the room.
pub async fn default_allowed(room: &Room, wanted: LinkPreviews) -> bool {
    match wanted {
        LinkPreviews::Off => return false,
        LinkPreviews::Everywhere => {}
        // Unknown counts as encrypted.
        LinkPreviews::Unencrypted => {
            if !matches!(
                room.latest_encryption_state().await,
                Ok(matrix_sdk::EncryptionState::NotEncrypted)
            ) {
                return false;
            }
        }
    }
    !room_disabled(room).await
}

/// Whether the room's admins turned previews off for everyone.
pub async fn room_disabled(room: &Room) -> bool {
    match room.get_state_event(StateEventType::from(PREVIEW_URLS), "").await {
        Ok(Some(matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState::Sync(raw))) => raw
            .get_field::<Value>("content")
            .ok()
            .flatten()
            .and_then(|content| content.get("disable").and_then(Value::as_bool))
            .unwrap_or(false),
        _ => false,
    }
}

/// Turns previews on or off for everyone in the room.
pub async fn set_room_disabled(room: &Room, disabled: bool) -> Result<()> {
    room.send_state_event_raw(PREVIEW_URLS, "", serde_json::json!({ "disable": disabled })).await?;
    Ok(())
}

/// The user's own choice for the room: previews on, off, or `None` to go by
/// their settings and the room's. Asked of the server, so a choice just made
/// counts before it comes back in a sync.
pub async fn own_choice(room: &Room) -> Option<bool> {
    use matrix_sdk::ruma::api::client::config::get_room_account_data;
    let client = room.client();
    let user = client.user_id()?.to_owned();
    let request = get_room_account_data::v3::Request::new(user, room.room_id().to_owned(), PREVIEW_URLS.into());
    let content: Value = match client.send(request).await {
        Ok(response) => response.account_data.deserialize_as().ok()?,
        // Not found means no choice; offline, go by what sync brought.
        Err(e) if e.client_api_error_kind() == Some(&matrix_sdk::ruma::api::error::ErrorKind::NotFound) => {
            return None;
        }
        Err(_) => room
            .account_data(PREVIEW_URLS.into())
            .await
            .ok()
            .flatten()?
            .get_field::<Value>("content")
            .ok()
            .flatten()?,
    };
    content.get("disable").and_then(Value::as_bool).map(|disable| !disable)
}

/// Makes the user's own choice for the room; `None` goes back to their
/// settings and the room's. Account data can't be removed, so that leaves
/// it without `disable`.
pub async fn set_own_choice(room: &Room, on: Option<bool>) -> Result<()> {
    let content = match on {
        Some(on) => serde_json::json!({ "disable": !on }),
        None => serde_json::json!({}),
    };
    let raw = matrix_sdk::ruma::serde::Raw::new(&content)?.cast_unchecked();
    room.set_account_data_raw(PREVIEW_URLS.into(), raw).await?;
    Ok(())
}

/// `http://` or `https://` with a host.
pub fn is_web(url: &str) -> bool {
    let Some((scheme, rest)) = url.split_once(':') else {
        return false;
    };
    let host = rest
        .strip_prefix("//")
        .map(|r| r.split(['/', '?', '#']).next().unwrap_or(""));
    (scheme.eq_ignore_ascii_case("http") || scheme.eq_ignore_ascii_case("https")) && host.is_some_and(|h| !h.is_empty())
}

/// A preview from the server's OpenGraph JSON, if it has a title, a
/// description or an image.
fn parse(url: &str, json: &Value) -> Option<LinkPreview> {
    let text = |key: &str| {
        let value = json.get(key)?.as_str()?;
        let clean = value.split_whitespace().collect::<Vec<_>>().join(" ");
        (!clean.is_empty()).then_some(clean)
    };
    let number = |key: &str| match json.get(key)? {
        Value::Number(n) => n.as_u64().and_then(|n| u32::try_from(n).ok()),
        Value::String(s) => s.trim().parse().ok(),
        _ => None,
    };
    // Servers only hand out images they've copied; anything else would be
    // fetched by us, from the site.
    let image = text("og:image").filter(|i| i.starts_with("mxc://"));
    // A sender's bundled preview may carry its image encrypted instead.
    let any_image = image.is_some() || json.get("beeper:image:encryption").is_some_and(Value::is_object);
    let preview = LinkPreview {
        url: url.to_owned(),
        // A page titled with its own address says nothing.
        title: text("og:title").filter(|t| t != url),
        description: text("og:description").map(|d| truncate(&d, MAX_DESCRIPTION)),
        site_name: text("og:site_name"),
        image_width: any_image.then(|| number("og:image:width")).flatten(),
        image_height: any_image.then(|| number("og:image:height")).flatten(),
        image,
        image_source: None,
    };
    (preview.title.is_some() || preview.description.is_some() || any_image).then_some(preview)
}

fn truncate(s: &str, max: usize) -> String {
    match s.char_indices().nth(max) {
        Some((end, _)) => format!("{}…", s[..end].trim_end()),
        None => s.to_owned(),
    }
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    #[test]
    fn only_web_links_are_previewed() {
        assert!(is_web("https://matrix.org"));
        assert!(is_web("HTTP://example.org/a?b"));
        assert!(is_web("http://[::1]:8008/"));
        assert!(!is_web("https://"));
        assert!(!is_web("mailto:a@b.org"));
        assert!(!is_web("matrix:r/room:example.org"));
        assert!(!is_web("ftp://example.org/file"));
        assert!(!is_web("https:example.org"));
    }

    #[test]
    fn opengraph_is_tidied() {
        let preview = parse(
            "https://example.org/post",
            &json!({
                "og:title": "  A   post\n",
                "og:description": "x".repeat(400),
                "og:site_name": "Example",
                "og:image": "mxc://example.org/abc",
                "og:image:width": 1200,
                "og:image:height": "630",
                "matrix:image:size": 4096,
            }),
        )
        .unwrap();
        assert_eq!(preview.title.as_deref(), Some("A post"));
        assert_eq!(
            preview.description.as_ref().unwrap().chars().count(),
            MAX_DESCRIPTION + 1
        );
        assert_eq!((preview.image_width, preview.image_height), (Some(1200), Some(630)));
    }

    #[test]
    fn empty_previews_and_foreign_images_are_dropped() {
        assert_eq!(parse("https://a.org", &json!({})), None);
        assert_eq!(parse("https://a.org", &json!({ "og:title": "https://a.org" })), None);
        assert_eq!(
            parse("https://a.org", &json!({ "og:image": "https://cdn.a.org/i.png" })),
            None
        );
    }

    #[test]
    fn links_to_preview_skip_angle_brackets_and_repeats() {
        let text = "see https://a.example/x, and <https://b.example> or [docs](https://c.example/d). \
                    again https://a.example/x and https://e.example and https://f.example";
        assert_eq!(urls_to_preview(text), ["https://a.example/x", "https://c.example/d", "https://e.example"]);
        assert!(urls_to_preview("no links, just http:// alone").is_empty());
    }

    #[test]
    fn bundles_read_back_as_they_were() {
        let preview = LinkPreview {
            url: "https://a.example".into(),
            title: Some("A".into()),
            image: Some("mxc://hs/i".into()),
            image_width: Some(640),
            ..Default::default()
        };
        let content = serde_json::json!({ BUNDLED: [to_bundle(&preview)] });
        assert_eq!(bundled(&content), Some(vec![preview]));
    }

    #[test]
    fn bundled_previews_are_read_and_an_empty_list_means_removed() {
        let content = serde_json::json!({
            "body": "look https://example.org",
            BUNDLED: [
                {"matched_url": "https://example.org", "og:title": "Example", "og:image": "mxc://hs/img", "og:image:width": 640},
                {"matched_url": "https://secret.example", "og:description": "Hush", "og:image:height": 90,
                 "beeper:image:encryption": {"url": "mxc://hs/enc", "v": "v2"}},
                {"og:title": "no address"},
            ],
        });
        let previews = bundled(&content).unwrap();
        assert_eq!(previews.len(), 2);
        assert_eq!((previews[0].title.as_deref(), previews[0].image.as_deref()), (Some("Example"), Some("mxc://hs/img")));
        assert_eq!(previews[0].image_width, Some(640));
        assert!(previews[1].image.is_none());
        assert!(previews[1].image_source.as_deref().is_some_and(|s| s.contains("mxc://hs/enc")));
        assert_eq!(previews[1].image_height, Some(90));
        assert_eq!(bundled(&serde_json::json!({BUNDLED: []})), Some(vec![]));
        assert_eq!(bundled(&serde_json::json!({"body": "plain"})), None);
    }
}

