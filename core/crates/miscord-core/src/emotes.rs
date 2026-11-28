//! Custom emoji and stickers from image packs.
//!
//! Packs come in two formats with the same shape: the spec's
//! `m.room.image_pack` (Matrix 1.19) and MSC2545's `im.ponies.*`, which most
//! existing packs still use (Cinny, FluffyChat, Nheko). Both are read. A room
//! can use, in this order: the user's own pack, the packs they enabled
//! everywhere, the room's packs, then the packs of the spaces it's in, so a
//! server's emoji work in all its channels.
//!
//! Custom emoji go out as `<img data-mx-emoticon>` in the HTML body with
//! `:shortcode:` in the plain one, and reactions use the image's `mxc://` URI
//! as their key, as other clients do.

use std::collections::{BTreeMap, HashMap, HashSet};

use matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState;
use matrix_sdk::ruma::api::client::state::get_state_event_for_key;
use matrix_sdk::ruma::events::{GlobalAccountDataEventType, StateEventType};
use matrix_sdk::ruma::{OwnedRoomId, RoomId};
use matrix_sdk::{Client, Room};
use serde::Serialize;
use serde_json::Value;
use tokio::sync::Mutex;

/// The spec's pack state event, and MSC2545's.
pub const ROOM_PACK: &str = "m.room.image_pack";
pub const LEGACY_ROOM_PACK: &str = "im.ponies.room_emotes";
/// The user's own pack, in account data.
pub const USER_PACK: &str = "m.image_pack";
pub const LEGACY_USER_PACK: &str = "im.ponies.user_emotes";
/// Packs the user enabled in every room, in account data.
pub const ENABLED_ROOMS: &str = "m.image_pack.rooms";
pub const LEGACY_ENABLED_ROOMS: &str = "im.ponies.emote_rooms";

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct PackImage {
    /// Without colons.
    pub shortcode: String,
    pub url: String,
    pub body: Option<String>,
    pub width: Option<u32>,
    pub height: Option<u32>,
    pub emoticon: bool,
    pub sticker: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Pack {
    /// Stable across runs: `user`, or the room, event type and state key.
    pub id: String,
    pub name: String,
    pub avatar_url: Option<String>,
    /// The room whose state holds it; `None` for the user's own pack.
    pub room_id: Option<String>,
    pub state_key: String,
    pub images: Vec<PackImage>,
}

impl Pack {
    pub fn emoticons(&self) -> impl Iterator<Item = &PackImage> {
        self.images.iter().filter(|i| i.emoticon)
    }

    pub fn stickers(&self) -> impl Iterator<Item = &PackImage> {
        self.images.iter().filter(|i| i.sticker)
    }
}

fn usage(value: Option<&Value>) -> Option<(bool, bool)> {
    let list = value?.as_array()?;
    if list.is_empty() {
        return None;
    }
    let has = |u: &str| list.iter().any(|v| v.as_str() == Some(u));
    Some((has("emoticon"), has("sticker")))
}

/// A pack from its event content, in either format. `None` without images.
pub fn parse(
    content: &Value,
    id: String,
    room_id: Option<String>,
    state_key: String,
    fallback_name: &str,
) -> Option<Pack> {
    let meta = content.get("pack");
    let pack_usage = usage(meta.and_then(|m| m.get("usage"))).unwrap_or((true, true));
    let images: Vec<_> = content
        .get("images")?
        .as_object()?
        .iter()
        .filter_map(|(shortcode, image)| {
            let url = image.get("url")?.as_str().filter(|u| u.starts_with("mxc://"))?;
            let shortcode = shortcode.trim().trim_matches(':');
            if shortcode.is_empty() || shortcode.contains(char::is_whitespace) {
                return None;
            }
            let (emoticon, sticker) = usage(image.get("usage")).unwrap_or(pack_usage);
            let info = image.get("info");
            let dim = |k| {
                info.and_then(|i| i.get(k))
                    .and_then(Value::as_u64)
                    .and_then(|v| u32::try_from(v).ok())
            };
            Some(PackImage {
                shortcode: shortcode.to_owned(),
                url: url.to_owned(),
                body: image.get("body").and_then(Value::as_str).map(str::to_owned),
                width: dim("w"),
                height: dim("h"),
                emoticon,
                sticker,
            })
        })
        .collect();
    if images.is_empty() {
        return None;
    }
    let text = |k| {
        meta.and_then(|m| m.get(k))
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
    };
    Some(Pack {
        id,
        name: text("display_name").unwrap_or(fallback_name).to_owned(),
        avatar_url: text("avatar_url")
            .filter(|u| u.starts_with("mxc://"))
            .map(str::to_owned),
        room_id,
        state_key,
        images,
    })
}

fn pack_id(room: &RoomId, event_type: &str, state_key: &str) -> String {
    format!("{room}|{event_type}|{state_key}")
}

/// Packs fetched from the server for rooms whose state sync didn't bring them.
#[derive(Default)]
pub struct PackCache {
    legacy: Mutex<HashMap<OwnedRoomId, Option<Value>>>,
}

/// Everything usable in `room`. `ancestors` are the spaces it's in, closest
/// first; `fetch_missing` asks the server for MSC2545 packs that sliding sync
/// doesn't request.
pub async fn packs_for(
    client: &Client,
    room: &Room,
    ancestors: &[OwnedRoomId],
    cache: &PackCache,
    fetch_missing: bool,
) -> Vec<Pack> {
    let mut packs = Vec::new();

    for (event_type, name) in [(USER_PACK, "Personal"), (LEGACY_USER_PACK, "Personal")] {
        if let Some(content) = account_data(client, event_type).await
            && let Some(pack) = parse(&content, "user".to_owned(), None, String::new(), name)
            && !packs.iter().any(|p: &Pack| p.id == "user")
        {
            packs.push(pack);
        }
    }

    for (rooms_type, pack_type) in [(ENABLED_ROOMS, ROOM_PACK), (LEGACY_ENABLED_ROOMS, LEGACY_ROOM_PACK)] {
        let Some(content) = account_data(client, rooms_type).await else {
            continue;
        };
        let Some(rooms) = content.get("rooms").and_then(Value::as_object) else {
            continue;
        };
        for (room_id, keys) in rooms {
            let Some(pack_room) = OwnedRoomId::try_from(room_id.as_str())
                .ok()
                .and_then(|id| client.get_room(&id))
            else {
                continue;
            };
            let wanted: HashSet<&str> = keys
                .as_object()
                .map(|k| k.keys().map(String::as_str).collect())
                .unwrap_or_default();
            packs.extend(
                room_packs(&pack_room, pack_type)
                    .await
                    .into_iter()
                    .filter(|p| wanted.contains(p.state_key.as_str())),
            );
        }
    }

    let mut rooms = vec![room.clone()];
    rooms.extend(ancestors.iter().filter_map(|id| client.get_room(id)));
    for r in &rooms {
        packs.extend(room_packs(r, ROOM_PACK).await);
        let legacy = room_packs(r, LEGACY_ROOM_PACK).await;
        if legacy.is_empty() && fetch_missing {
            packs.extend(fetched_legacy_pack(client, r, cache).await);
        } else {
            packs.extend(legacy);
        }
    }

    let mut seen = HashSet::new();
    packs.retain(|p| seen.insert(p.id.clone()));
    packs
}

async fn account_data(client: &Client, event_type: &str) -> Option<Value> {
    let raw = client
        .account()
        .account_data_raw(GlobalAccountDataEventType::from(event_type))
        .await
        .ok()??;
    serde_json::from_str(raw.json().get()).ok()
}

/// A room's packs of one event type from its local state, sorted by state key.
async fn room_packs(room: &Room, event_type: &str) -> Vec<Pack> {
    let Ok(events) = room.get_state_events(StateEventType::from(event_type)).await else {
        return Vec::new();
    };
    let name = room.name().unwrap_or_else(|| "Emoji".to_owned());
    let mut packs: Vec<_> = events
        .into_iter()
        .filter_map(|raw| {
            let json = match &raw {
                RawAnySyncOrStrippedState::Sync(raw) => raw.json().get().to_owned(),
                RawAnySyncOrStrippedState::Stripped(raw) => raw.json().get().to_owned(),
            };
            let event: Value = serde_json::from_str(&json).ok()?;
            let state_key = event.get("state_key")?.as_str()?.to_owned();
            let id = pack_id(room.room_id(), event_type, &state_key);
            let mut pack = parse(
                event.get("content")?,
                id,
                Some(room.room_id().to_string()),
                state_key,
                &name,
            )?;
            pack.avatar_url = pack.avatar_url.or_else(|| room.avatar_url().map(|u| u.to_string()));
            Some(pack)
        })
        .collect();
    packs.sort_by(|a, b| a.state_key.cmp(&b.state_key));
    packs
}

/// The MSC2545 pack under the empty state key, asked of the server once per run.
async fn fetched_legacy_pack(client: &Client, room: &Room, cache: &PackCache) -> Option<Pack> {
    let mut legacy = cache.legacy.lock().await;
    let content = match legacy.get(room.room_id()) {
        Some(content) => content.clone(),
        None => {
            let request = get_state_event_for_key::v3::Request::new(
                room.room_id().to_owned(),
                StateEventType::from(LEGACY_ROOM_PACK),
                String::new(),
            );
            let content = match client.send(request).await {
                Ok(response) => serde_json::from_str::<Value>(response.event_or_content.get()).ok(),
                // Not found is the usual answer.
                Err(_) => None,
            };
            legacy.insert(room.room_id().to_owned(), content.clone());
            content
        }
    }?;
    drop(legacy);
    let name = room.name().unwrap_or_else(|| "Emoji".to_owned());
    let mut pack = parse(
        &content,
        pack_id(room.room_id(), LEGACY_ROOM_PACK, ""),
        Some(room.room_id().to_string()),
        String::new(),
        &name,
    )?;
    pack.avatar_url = pack.avatar_url.or_else(|| room.avatar_url().map(|u| u.to_string()));
    Some(pack)
}

/// Shortcode → URL for the custom emoji a message uses.
pub type Emotes = BTreeMap<String, String>;

fn escape_attr(s: &str) -> String {
    s.replace('&', "&amp;")
        .replace('"', "&quot;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
}

/// Replaces `:shortcode:` with inline images in HTML text, leaving tags,
/// attributes and code alone.
pub fn emotes_to_html(html: &str, emotes: &Emotes) -> String {
    if emotes.is_empty() {
        return html.to_owned();
    }
    let mut out = String::with_capacity(html.len());
    let mut code_depth = 0usize;
    let mut rest = html;
    while !rest.is_empty() {
        if rest.starts_with('<') {
            let end = rest.find('>').map_or(rest.len(), |i| i + 1);
            let tag = &rest[..end];
            let name = tag
                .trim_start_matches(['<', '/'])
                .split(|c: char| !c.is_ascii_alphanumeric())
                .next()
                .unwrap_or("");
            if name.eq_ignore_ascii_case("code") || name.eq_ignore_ascii_case("pre") {
                if tag.starts_with("</") {
                    code_depth = code_depth.saturating_sub(1);
                } else {
                    code_depth += 1;
                }
            }
            out.push_str(tag);
            rest = &rest[end..];
            continue;
        }
        let end = rest.find('<').unwrap_or(rest.len());
        let text = &rest[..end];
        if code_depth > 0 {
            out.push_str(text);
        } else {
            out.push_str(&replace_shortcodes(text, emotes));
        }
        rest = &rest[end..];
    }
    out
}

fn replace_shortcodes(text: &str, emotes: &Emotes) -> String {
    let mut out = String::with_capacity(text.len());
    let mut rest = text;
    while let Some(start) = rest.find(':') {
        out.push_str(&rest[..start]);
        let after = &rest[start + 1..];
        let found = after
            .find(':')
            .map(|end| &after[..end])
            .filter(|code| emotes.contains_key(*code));
        match found {
            Some(code) => {
                let url = &emotes[code];
                let alt = escape_attr(&format!(":{code}:"));
                out.push_str(&format!(
                    "<img data-mx-emoticon height=\"32\" src=\"{}\" alt=\"{alt}\" title=\"{alt}\" />",
                    escape_attr(url)
                ));
                rest = &after[code.len() + 1..];
            }
            None => {
                out.push(':');
                rest = after;
            }
        }
    }
    out.push_str(rest);
    out
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    #[test]
    fn both_formats_parse_with_usage() {
        let content = json!({
            "pack": { "display_name": "Haven", "usage": ["emoticon"] },
            "images": {
                "blobcat": { "url": "mxc://x/cat", "info": { "w": 64, "h": 64 } },
                "wave": { "url": "mxc://x/wave", "usage": ["sticker"] },
                "bad code": { "url": "mxc://x/no" },
                "nourl": { "body": "?" },
                "web": { "url": "https://x/no" },
            },
        });
        let pack = parse(&content, "id".into(), None, String::new(), "fallback").unwrap();
        assert_eq!(pack.name, "Haven");
        let codes: Vec<_> = pack.images.iter().map(|i| i.shortcode.as_str()).collect();
        assert_eq!(codes, ["blobcat", "wave"]);
        assert_eq!(
            pack.emoticons().map(|i| i.shortcode.as_str()).collect::<Vec<_>>(),
            ["blobcat"]
        );
        assert_eq!(
            pack.stickers().map(|i| i.shortcode.as_str()).collect::<Vec<_>>(),
            ["wave"]
        );
        assert_eq!((pack.images[0].width, pack.images[0].height), (Some(64), Some(64)));
    }

    #[test]
    fn packs_without_usage_are_both_and_empty_packs_are_skipped() {
        let pack = parse(
            &json!({ "images": { "a": { "url": "mxc://x/a" } } }),
            "id".into(),
            None,
            String::new(),
            "Room",
        )
        .unwrap();
        assert_eq!(pack.name, "Room");
        assert!(pack.images[0].emoticon && pack.images[0].sticker);
        assert!(parse(&json!({ "images": {} }), "id".into(), None, String::new(), "Room").is_none());
    }

    #[test]
    fn shortcodes_become_images_outside_code() {
        let emotes = Emotes::from([("blobcat".to_owned(), "mxc://x/cat".to_owned())]);
        let html = emotes_to_html(
            "hi :blobcat: <code>:blobcat:</code> :nope: <a href=\"x:blobcat:\">l</a>",
            &emotes,
        );
        assert_eq!(
            html,
            "hi <img data-mx-emoticon height=\"32\" src=\"mxc://x/cat\" alt=\":blobcat:\" title=\":blobcat:\" /> \
             <code>:blobcat:</code> :nope: <a href=\"x:blobcat:\">l</a>"
        );
        assert_eq!(emotes_to_html("time 10:30:00", &emotes), "time 10:30:00");
    }
}
