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

use crate::session::{Error, Result};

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

/// Where a pack lives, from its [`Pack::id`].
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PackTarget {
    /// The user's own pack, in account data of this type.
    Personal(String),
    Room { room_id: OwnedRoomId, event_type: String, state_key: String },
}

impl PackTarget {
    /// Parses a pack ID. `user` means the personal pack, kept in whichever
    /// format the user already has (MSC2545's when new, which more clients read).
    pub async fn from_id(client: &Client, id: &str) -> Option<Self> {
        if id == "user" {
            let event_type = if account_data(client, USER_PACK).await.is_some() { USER_PACK } else { LEGACY_USER_PACK };
            return Some(Self::Personal(event_type.to_owned()));
        }
        let mut parts = id.splitn(3, '|');
        let room_id = OwnedRoomId::try_from(parts.next()?).ok()?;
        let event_type = parts.next()?.to_owned();
        let state_key = parts.next()?.to_owned();
        (event_type == ROOM_PACK || event_type == LEGACY_ROOM_PACK).then_some(Self::Room { room_id, event_type, state_key })
    }
}

/// The ID of a room's pack that doesn't exist yet: MSC2545's format, which
/// more clients read today.
pub fn new_room_pack_id(room: &RoomId) -> String {
    pack_id(room, LEGACY_ROOM_PACK, "")
}

/// A room's own packs, both formats, and whether we may change them.
pub async fn room_own_packs(client: &Client, room: &Room, cache: &PackCache, fetch_missing: bool) -> (Vec<Pack>, bool) {
    let mut packs = room_packs(room, ROOM_PACK).await;
    let legacy = room_packs(room, LEGACY_ROOM_PACK).await;
    if legacy.is_empty() && fetch_missing {
        packs.extend(fetched_legacy_pack(client, room, cache).await);
    } else {
        packs.extend(legacy);
    }
    let me = room.own_user_id();
    let can_edit = match room.power_levels().await {
        Ok(levels) => [ROOM_PACK, LEGACY_ROOM_PACK]
            .iter()
            .all(|t| levels.user_can_send_state(me, StateEventType::from(*t))),
        Err(_) => false,
    };
    (packs, can_edit)
}

/// The user's own pack, possibly without images.
pub async fn personal_pack(client: &Client) -> Pack {
    for event_type in [USER_PACK, LEGACY_USER_PACK] {
        if let Some(content) = account_data(client, event_type).await
            && let Some(pack) = parse(&content, "user".to_owned(), None, String::new(), "Personal")
        {
            return pack;
        }
    }
    Pack {
        id: "user".to_owned(),
        name: "Personal".to_owned(),
        avatar_url: None,
        room_id: None,
        state_key: String::new(),
        images: Vec::new(),
    }
}

/// A pack's whole content as stored, or an empty one.
async fn stored_content(client: &Client, target: &PackTarget, cache: &PackCache) -> Value {
    let content = match target {
        PackTarget::Personal(event_type) => account_data(client, event_type).await,
        PackTarget::Room { room_id, event_type, state_key } => {
            let local = match client.get_room(room_id) {
                Some(room) => room
                    .get_state_event(StateEventType::from(event_type.as_str()), state_key)
                    .await
                    .ok()
                    .flatten()
                    .and_then(|raw| {
                        let json = match &raw {
                            RawAnySyncOrStrippedState::Sync(raw) => raw.json().get().to_owned(),
                            RawAnySyncOrStrippedState::Stripped(raw) => raw.json().get().to_owned(),
                        };
                        serde_json::from_str::<Value>(&json).ok()?.get("content").cloned()
                    }),
                None => None,
            };
            match local {
                Some(c) => Some(c),
                None if event_type == LEGACY_ROOM_PACK && state_key.is_empty() => {
                    cache.legacy.lock().await.get(room_id).cloned().flatten()
                }
                None => None,
            }
        }
    };
    content.filter(Value::is_object).unwrap_or_else(|| serde_json::json!({ "images": {} }))
}

async fn store(client: &Client, target: &PackTarget, content: Value, cache: &PackCache) -> Result<()> {
    match target {
        PackTarget::Personal(event_type) => {
            let raw = matrix_sdk::ruma::serde::Raw::new(&content)
                .map_err(|e| Error::Media(e.to_string()))?
                .cast_unchecked();
            client.account().set_account_data_raw(GlobalAccountDataEventType::from(event_type.as_str()), raw).await?;
        }
        PackTarget::Room { room_id, event_type, state_key } => {
            let room = client.get_room(room_id).ok_or_else(|| Error::UnknownRoom(room_id.to_string()))?;
            room.send_state_event_raw(event_type, state_key, content.clone()).await?;
            if event_type == LEGACY_ROOM_PACK && state_key.is_empty() {
                cache.legacy.lock().await.insert(room_id.clone(), Some(content));
            }
        }
    }
    Ok(())
}

/// A shortcode Matrix clients agree on: letters, digits, `_`, `-` and `+`.
pub fn valid_shortcode(code: &str) -> bool {
    !code.is_empty() && code.len() <= 64 && code.chars().all(|c| c.is_alphanumeric() || matches!(c, '_' | '-' | '+'))
}

/// Upload an image and add it to a pack under `shortcode`, replacing any
/// image already there.
pub async fn add_image(
    client: &Client,
    cache: &PackCache,
    pack_id: &str,
    shortcode: &str,
    data: Vec<u8>,
    filename: &str,
    wanted: (bool, bool),
) -> Result<()> {
    let failed = add_images(client, cache, pack_id, vec![(shortcode.to_owned(), data, filename.to_owned())], wanted).await?;
    match failed.into_iter().next() {
        Some((_, why)) => Err(Error::Media(why)),
        None => Ok(()),
    }
}

/// Uploads several images into a pack at once, each under its shortcode
/// (replacing any there), and saves the pack once. Returns those that
/// couldn't be added, with why; the rest are in.
pub async fn add_images(
    client: &Client,
    cache: &PackCache,
    pack_id: &str,
    images: Vec<(String, Vec<u8>, String)>,
    wanted: (bool, bool),
) -> Result<Vec<(String, String)>> {
    let target = target(client, pack_id).await?;
    let mut content = stored_content(client, &target, cache).await;
    // Only say how an image is used when it differs from the pack's default.
    let pack_usage = usage(content.get("pack").and_then(|p| p.get("usage"))).unwrap_or((true, true));
    let mut added = Vec::new();
    let mut failed = Vec::new();
    for (shortcode, data, filename) in images {
        let shortcode = shortcode.trim().trim_matches(':').to_owned();
        match uploaded(client, &shortcode, data, &filename, wanted, pack_usage).await {
            Ok(image) => added.push((shortcode, image)),
            Err(e) => failed.push((shortcode, e.to_string())),
        }
    }
    if added.is_empty() {
        return Ok(failed);
    }
    if !content.get("images").is_some_and(Value::is_object) {
        content["images"] = serde_json::json!({});
    }
    for (shortcode, image) in added {
        content["images"][shortcode] = image;
    }
    store(client, &target, content, cache).await?;
    Ok(failed)
}

/// An image uploaded, as a pack lists it.
async fn uploaded(
    client: &Client,
    shortcode: &str,
    data: Vec<u8>,
    filename: &str,
    wanted: (bool, bool),
    pack_usage: (bool, bool),
) -> Result<Value> {
    if !valid_shortcode(shortcode) {
        return Err(Error::Media(format!(":{shortcode}: can only have letters, numbers, _, - and +")));
    }
    let dims = imagesize::blob_size(&data).ok();
    let mime = picture_mime(&data, filename)?;
    let size = data.len();
    let url = client.media().upload(&mime, data, None).await?.content_uri;
    let mut image = serde_json::json!({
        "url": url.to_string(),
        "body": shortcode,
        "info": { "mimetype": mime.to_string(), "size": size },
    });
    if let Some(d) = dims {
        image["info"]["w"] = d.width.into();
        image["info"]["h"] = d.height.into();
    }
    if wanted != pack_usage {
        let list: Vec<&str> =
            [(wanted.0, "emoticon"), (wanted.1, "sticker")].iter().filter(|(on, _)| *on).map(|(_, u)| *u).collect();
        image["usage"] = list.into();
    }
    Ok(image)
}

fn picture_mime(data: &[u8], filename: &str) -> Result<mime::Mime> {
    match imagesize::image_type(data) {
        Ok(imagesize::ImageType::Png) => Ok(mime::IMAGE_PNG),
        Ok(imagesize::ImageType::Jpeg) => Ok(mime::IMAGE_JPEG),
        Ok(imagesize::ImageType::Gif) => Ok(mime::IMAGE_GIF),
        Ok(imagesize::ImageType::Webp) => "image/webp".parse().map_err(|_| Error::Media("webp".into())),
        _ => Err(Error::Media(format!("{filename} isn't a PNG, JPEG, GIF or WebP picture"))),
    }
}

async fn target(client: &Client, pack_id: &str) -> Result<PackTarget> {
    PackTarget::from_id(client, pack_id).await.ok_or_else(|| Error::Media(format!("unknown pack {pack_id}")))
}

/// Gives an image a new shortcode, keeping everything else about it.
pub async fn rename_image(client: &Client, cache: &PackCache, pack_id: &str, old: &str, new: &str) -> Result<()> {
    let new = new.trim().trim_matches(':');
    if !valid_shortcode(new) {
        return Err(Error::Media(format!(":{new}: can only have letters, numbers, _, - and +")));
    }
    if new == old {
        return Ok(());
    }
    let target = target(client, pack_id).await?;
    let mut content = stored_content(client, &target, cache).await;
    let images = content.get_mut("images").and_then(Value::as_object_mut).ok_or_else(|| Error::Media("the pack is empty".into()))?;
    if images.contains_key(new) {
        return Err(Error::Media(format!(":{new}: is taken in this pack")));
    }
    let mut image = images.remove(old).ok_or_else(|| Error::Media(format!(":{old}: isn't in this pack")))?;
    // Its description follows when it was just the old shortcode.
    if image.get("body").and_then(Value::as_str).is_none_or(|b| b == old) {
        image["body"] = new.into();
    }
    images.insert(new.to_owned(), image);
    store(client, &target, content, cache).await
}

/// A pack's name, or none for its room's.
pub async fn set_pack_name(client: &Client, cache: &PackCache, pack_id: &str, name: Option<&str>) -> Result<()> {
    let name = name.map(str::trim).filter(|n| !n.is_empty());
    if name.is_some_and(|n| n.chars().count() > 100) {
        return Err(Error::Media("a pack's name can be 100 characters at most".into()));
    }
    set_pack_meta(client, cache, pack_id, "display_name", name.map(Into::into)).await
}

/// A pack's icon from picture bytes, or none for its room's.
pub async fn set_pack_icon(
    client: &Client,
    cache: &PackCache,
    pack_id: &str,
    icon: Option<(Vec<u8>, String)>,
) -> Result<()> {
    let url = match icon {
        Some((data, filename)) => {
            let mime = picture_mime(&data, &filename)?;
            Some(client.media().upload(&mime, data, None).await?.content_uri.to_string())
        }
        None => None,
    };
    set_pack_meta(client, cache, pack_id, "avatar_url", url.map(Into::into)).await
}

/// One field of a pack's `pack` object set, or taken out.
async fn set_pack_meta(client: &Client, cache: &PackCache, pack_id: &str, key: &str, value: Option<Value>) -> Result<()> {
    let target = target(client, pack_id).await?;
    let mut content = stored_content(client, &target, cache).await;
    if !content.get("pack").is_some_and(Value::is_object) {
        content["pack"] = serde_json::json!({});
    }
    let meta = content["pack"].as_object_mut().expect("just made an object");
    match value {
        Some(v) => meta.insert(key.to_owned(), v),
        None => meta.remove(key),
    };
    store(client, &target, content, cache).await
}

/// The account data listing packs enabled in every room, for a pack's event type.
fn enabled_rooms_type(event_type: &str) -> &'static str {
    if event_type == ROOM_PACK { ENABLED_ROOMS } else { LEGACY_ENABLED_ROOMS }
}

/// Account data from the homeserver, which has our own writes before sync
/// brings them back; the store's when it can't be asked.
async fn fresh_account_data(client: &Client, event_type: &str) -> Option<Value> {
    match client.account().fetch_account_data(GlobalAccountDataEventType::from(event_type)).await {
        Ok(raw) => serde_json::from_str(raw?.json().get()).ok(),
        Err(_) => account_data(client, event_type).await,
    }
}

/// The room packs we enabled in every room, by [`Pack::id`], as the
/// homeserver has them now.
pub async fn enabled_everywhere(client: &Client) -> HashSet<String> {
    let mut ids = HashSet::new();
    for (rooms_type, pack_type) in [(ENABLED_ROOMS, ROOM_PACK), (LEGACY_ENABLED_ROOMS, LEGACY_ROOM_PACK)] {
        let Some(rooms) = fresh_account_data(client, rooms_type).await.and_then(|c| c.get("rooms").cloned()) else {
            continue;
        };
        for (room, keys) in rooms.as_object().into_iter().flatten() {
            let Ok(room) = OwnedRoomId::try_from(room.as_str()) else { continue };
            for key in keys.as_object().into_iter().flat_map(|k| k.keys()) {
                ids.insert(pack_id(&room, pack_type, key));
            }
        }
    }
    ids
}

/// Makes a room's pack usable in every room, or only its own again, as
/// Element and Cinny do (`m.image_pack.rooms`, or MSC2545's list for its packs).
pub async fn set_enabled_everywhere(client: &Client, pack_id: &str, on: bool) -> Result<()> {
    let PackTarget::Room { room_id, event_type, state_key } = target(client, pack_id).await? else {
        return Err(Error::Media("your own emoji are already usable everywhere".into()));
    };
    let rooms_type = enabled_rooms_type(&event_type);
    let mut content =
        fresh_account_data(client, rooms_type).await.filter(Value::is_object).unwrap_or_else(|| serde_json::json!({}));
    if !content.get("rooms").is_some_and(Value::is_object) {
        content["rooms"] = serde_json::json!({});
    }
    let rooms = content["rooms"].as_object_mut().expect("just made an object");
    let keys = rooms.entry(room_id.to_string()).or_insert_with(|| serde_json::json!({}));
    if !keys.is_object() {
        *keys = serde_json::json!({});
    }
    let keys = keys.as_object_mut().expect("just made an object");
    if on {
        keys.insert(state_key, serde_json::json!({}));
    } else {
        keys.remove(&state_key);
        if keys.is_empty() {
            rooms.remove(room_id.as_str());
        }
    }
    let raw = matrix_sdk::ruma::serde::Raw::new(&content).map_err(|e| Error::Media(e.to_string()))?.cast_unchecked();
    client.account().set_account_data_raw(GlobalAccountDataEventType::from(rooms_type), raw).await?;
    Ok(())
}

pub async fn remove_image(client: &Client, cache: &PackCache, pack_id: &str, shortcode: &str) -> Result<()> {
    let target = target(client, pack_id).await?;
    let mut content = stored_content(client, &target, cache).await;
    if let Some(images) = content.get_mut("images").and_then(Value::as_object_mut) {
        images.remove(shortcode);
    }
    store(client, &target, content, cache).await
}

/// Shortcode → URL for the custom emoji a message uses.
pub type Emotes = BTreeMap<String, String>;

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
    fn shortcodes_are_checked() {
        assert!(valid_shortcode("blob_cat-2+"));
        assert!(!valid_shortcode(""));
        assert!(!valid_shortcode("two words"));
        assert!(!valid_shortcode("a:b"));
    }
}
