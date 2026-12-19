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
use matrix_sdk::ruma::api::client::state::{get_state_event_for_key, get_state_events};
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
    /// Each room's MSC2545 packs by state key, as the server gave them.
    legacy: Mutex<HashMap<OwnedRoomId, BTreeMap<String, Value>>>,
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
            packs.extend(fetched_legacy_packs(client, r, cache).await);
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

/// A room's MSC2545 packs, asked of the server once per run: sliding sync
/// only brings `m.room.image_pack`. A server (a space, whose state is small)
/// has all of its room state fetched, so packs under any state key are found,
/// as other clients and older Miscords made them; another room only the pack
/// under the empty key, the one clients make by default.
async fn fetched_legacy_packs(client: &Client, room: &Room, cache: &PackCache) -> Vec<Pack> {
    let mut legacy = cache.legacy.lock().await;
    let found = match legacy.get(room.room_id()) {
        Some(found) => found.clone(),
        None => {
            let found = fetch_legacy(client, room).await;
            legacy.insert(room.room_id().to_owned(), found.clone());
            found
        }
    };
    drop(legacy);
    let name = room.name().unwrap_or_else(|| "Emoji".to_owned());
    found
        .into_iter()
        .filter_map(|(state_key, content)| {
            let mut pack = parse(
                &content,
                pack_id(room.room_id(), LEGACY_ROOM_PACK, &state_key),
                Some(room.room_id().to_string()),
                state_key,
                &name,
            )?;
            pack.avatar_url = pack.avatar_url.or_else(|| room.avatar_url().map(|u| u.to_string()));
            Some(pack)
        })
        .collect()
}

async fn fetch_legacy(client: &Client, room: &Room) -> BTreeMap<String, Value> {
    let mut found = BTreeMap::new();
    if room.is_space() {
        let request = get_state_events::v3::Request::new(room.room_id().to_owned());
        if let Ok(response) = client.send(request).await {
            for raw in response.room_state {
                let Ok(event) = serde_json::from_str::<Value>(raw.json().get()) else { continue };
                if event.get("type").and_then(Value::as_str) != Some(LEGACY_ROOM_PACK) {
                    continue;
                }
                if let (Some(key), Some(content)) = (event.get("state_key").and_then(Value::as_str), event.get("content"))
                {
                    found.insert(key.to_owned(), content.clone());
                }
            }
            return found;
        }
    }
    let request = get_state_event_for_key::v3::Request::new(
        room.room_id().to_owned(),
        StateEventType::from(LEGACY_ROOM_PACK),
        String::new(),
    );
    // Not found is the usual answer.
    if let Ok(response) = client.send(request).await
        && let Ok(content) = serde_json::from_str::<Value>(response.event_or_content.get())
    {
        found.insert(String::new(), content);
    }
    found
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
        packs.extend(fetched_legacy_packs(client, room, cache).await);
    } else {
        packs.extend(legacy);
    }
    (packs, can_edit_packs(room).await)
}

/// Whether we may change `room`'s packs.
pub async fn can_edit_packs(room: &Room) -> bool {
    let me = room.own_user_id();
    match room.power_levels().await {
        Ok(levels) => [ROOM_PACK, LEGACY_ROOM_PACK]
            .iter()
            .all(|t| levels.user_can_send_state(me, StateEventType::from(*t))),
        Err(_) => false,
    }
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
                None if event_type == LEGACY_ROOM_PACK => {
                    cache.legacy.lock().await.get(room_id).and_then(|found| found.get(state_key).cloned())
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
            if event_type == LEGACY_ROOM_PACK
                && let Some(found) = cache.legacy.lock().await.get_mut(room_id)
            {
                found.insert(state_key.clone(), content);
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
    crate::formats::mime_of(data).ok_or_else(|| Error::Media(format!("{filename} isn't a picture")))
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

/// A shortcode not yet in `taken`: `code`, or `code_2`, `code_3`…
fn free_shortcode(code: &str, taken: &serde_json::Map<String, Value>) -> String {
    let code: String = code.trim().trim_matches(':').chars().take(60).collect();
    let code = if valid_shortcode(&code) { code } else { "emoji".to_owned() };
    if !taken.contains_key(&code) {
        return code;
    }
    (2..).map(|n| format!("{code}_{n}")).find(|c| !taken.contains_key(c)).expect("some number is free")
}

/// An image as a pack lists it, its picture re-used (not uploaded again),
/// with how it's used when that differs from the pack's.
fn listed_image(image: &PackImage, pack_usage: (bool, bool)) -> Value {
    let mut listed = serde_json::json!({ "url": image.url });
    if let Some(body) = image.body.as_deref().filter(|b| !b.is_empty()) {
        listed["body"] = body.into();
    }
    if let (Some(w), Some(h)) = (image.width, image.height) {
        listed["info"] = serde_json::json!({ "w": w, "h": h });
    }
    let wanted = (image.emoticon, image.sticker);
    if wanted != pack_usage {
        let list: Vec<&str> =
            [(wanted.0, "emoticon"), (wanted.1, "sticker")].iter().filter(|(on, _)| *on).map(|(_, u)| *u).collect();
        listed["usage"] = list.into();
    }
    listed
}

/// `images` added to `content`'s, skipping pictures it has already and
/// renaming where a shortcode's taken. How many went in.
fn merge_images(content: &mut Value, images: &[PackImage]) -> usize {
    let pack_usage = usage(content.get("pack").and_then(|p| p.get("usage"))).unwrap_or((true, true));
    if !content.get("images").is_some_and(Value::is_object) {
        content["images"] = serde_json::json!({});
    }
    let have = content["images"].as_object_mut().expect("just made an object");
    let mut urls: HashSet<String> =
        have.values().filter_map(|i| i.get("url").and_then(Value::as_str)).map(str::to_owned).collect();
    let mut added = 0;
    for image in images {
        if !image.url.starts_with("mxc://") || !urls.insert(image.url.clone()) {
            continue;
        }
        let code = free_shortcode(&image.shortcode, have);
        have.insert(code, listed_image(image, pack_usage));
        added += 1;
    }
    added
}

/// Adds pictures from another pack (or a message) to one of ours, re-using
/// them where they are: nothing is uploaded again. Pictures the pack has
/// already are skipped, and a taken shortcode gets a number. How many went in.
pub async fn copy_images(client: &Client, cache: &PackCache, pack_id: &str, images: &[PackImage]) -> Result<usize> {
    let target = target(client, pack_id).await?;
    let mut content = stored_content(client, &target, cache).await;
    let added = merge_images(&mut content, images);
    if added > 0 {
        store(client, &target, content, cache).await?;
    }
    Ok(added)
}

/// A state key for a new pack named `name` in a room whose packs have `taken`.
fn new_state_key(name: &str, taken: &HashSet<String>) -> String {
    let base: String = name
        .to_lowercase()
        .chars()
        .map(|c| if c.is_alphanumeric() { c } else { '_' })
        .collect::<String>()
        .split('_')
        .filter(|p| !p.is_empty())
        .collect::<Vec<_>>()
        .join("_");
    let base = if base.is_empty() { "pack".to_owned() } else { base.chars().take(40).collect() };
    if !taken.contains(&base) {
        return base;
    }
    (2..).map(|n| format!("{base}_{n}")).find(|k| !taken.contains(k)).expect("some number is free")
}

/// Copies a whole pack into `room` (a server we may change) as a pack of
/// its own, with its name and icon; its pictures re-used. The new pack's ID.
pub async fn copy_pack_into(client: &Client, cache: &PackCache, room: &Room, pack: &Pack) -> Result<String> {
    let (existing, can_edit) = room_own_packs(client, room, cache, true).await;
    if !can_edit {
        return Err(Error::Media("you can't change this server's emoji".into()));
    }
    let taken: HashSet<String> = existing.iter().map(|p| p.state_key.clone()).collect();
    let state_key = new_state_key(&pack.name, &taken);
    let mut meta = serde_json::json!({ "display_name": pack.name });
    if let Some(icon) = &pack.avatar_url {
        meta["avatar_url"] = icon.as_str().into();
    }
    let mut content = serde_json::json!({ "pack": meta, "images": {} });
    merge_images(&mut content, &pack.images);
    // A new pack under a key of its own is the spec's type, which sliding
    // sync brings; MSC2545's under other keys never comes by sync.
    let target = PackTarget::Room {
        room_id: room.room_id().to_owned(),
        event_type: ROOM_PACK.to_owned(),
        state_key: state_key.clone(),
    };
    store(client, &target, content, cache).await?;
    Ok(pack_id(room.room_id(), ROOM_PACK, &state_key))
}

/// Uploads pictures into `room` (a server we may change) as a new pack
/// named `name`, saved once at the end. The new pack's ID, and those that
/// couldn't be added, with why; nothing's saved when none could.
pub async fn add_images_as_pack(
    client: &Client,
    cache: &PackCache,
    room: &Room,
    name: &str,
    images: Vec<(String, Vec<u8>, String)>,
    wanted: (bool, bool),
) -> Result<(String, Vec<(String, String)>)> {
    let (existing, can_edit) = room_own_packs(client, room, cache, true).await;
    if !can_edit {
        return Err(Error::Media("you can't change this server's emoji".into()));
    }
    let mut meta = serde_json::json!({ "display_name": name });
    // The pack says how its pictures are used, so each needn't.
    if wanted != (true, true) {
        let list: Vec<&str> =
            [(wanted.0, "emoticon"), (wanted.1, "sticker")].iter().filter(|(on, _)| *on).map(|(_, u)| *u).collect();
        meta["usage"] = list.into();
    }
    let mut content = serde_json::json!({ "pack": meta, "images": {} });
    let mut failed = Vec::new();
    for (shortcode, data, filename) in images {
        let shortcode = shortcode.trim().trim_matches(':').to_owned();
        match uploaded(client, &shortcode, data, &filename, wanted, wanted).await {
            Ok(image) => content["images"][shortcode] = image,
            Err(e) => failed.push((shortcode, e.to_string())),
        }
    }
    if content["images"].as_object().is_none_or(|i| i.is_empty()) {
        let why = failed.first().map_or_else(|| "no pictures".to_owned(), |(code, why)| format!(":{code}: {why}"));
        return Err(Error::Media(why));
    }
    let taken: HashSet<String> = existing.iter().map(|p| p.state_key.clone()).collect();
    let state_key = new_state_key(name, &taken);
    // A new pack under a key of its own is the spec's type, which sliding
    // sync brings; MSC2545's under other keys never comes by sync.
    let target = PackTarget::Room {
        room_id: room.room_id().to_owned(),
        event_type: ROOM_PACK.to_owned(),
        state_key: state_key.clone(),
    };
    store(client, &target, content, cache).await?;
    Ok((pack_id(room.room_id(), ROOM_PACK, &state_key), failed))
}

/// A pack found while browsing, with where it's from.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct FoundPack {
    pub pack: Pack,
    /// The room or server it's in; empty for our own.
    pub room_name: String,
    /// In a server (a space) rather than a channel or DM.
    pub in_server: bool,
    /// We may change it.
    pub can_edit: bool,
    /// We use it in every room (`m.image_pack.rooms`).
    pub everywhere: bool,
    /// We're in its room: it can be used everywhere without copying it.
    pub joined: bool,
}

async fn room_label(room: &Room) -> String {
    match room.display_name().await {
        Ok(name) => name.to_string(),
        Err(_) => room.room_id().to_string(),
    }
}

/// Every pack in the rooms and servers we're in, ours first, then servers',
/// then the rest, each by name. MSC2545 packs sync may not have brought are
/// asked for in servers (`fetch_missing`), where packs usually are.
pub async fn browse(client: &Client, cache: &PackCache, fetch_missing: bool) -> Vec<FoundPack> {
    let everywhere = enabled_everywhere(client).await;
    let mut found = vec![FoundPack {
        pack: personal_pack(client).await,
        room_name: String::new(),
        in_server: false,
        can_edit: true,
        everywhere: true,
        joined: true,
    }];
    let rooms = client.joined_rooms();
    let everywhere = &everywhere;
    let lookups = rooms.iter().map(|room| async move {
        let in_server = room.is_space();
        let (packs, can_edit) = room_own_packs(client, room, cache, fetch_missing && in_server).await;
        if packs.is_empty() {
            return Vec::new();
        }
        let name = room_label(room).await;
        packs
            .into_iter()
            .map(|pack| FoundPack {
                everywhere: everywhere.contains(&pack.id),
                pack,
                room_name: name.clone(),
                in_server,
                can_edit,
                joined: true,
            })
            .collect()
    });
    let mut rest: Vec<FoundPack> = futures_util::future::join_all(lookups).await.into_iter().flatten().collect();
    rest.sort_by(|a, b| {
        (!a.in_server, a.room_name.to_lowercase(), a.pack.name.to_lowercase())
            .cmp(&(!b.in_server, b.room_name.to_lowercase(), b.pack.name.to_lowercase()))
    });
    found.extend(rest);
    found
}

/// The packs of a room from its link (`#alias:server`, a room ID, a
/// `matrix.to` or `matrix:` link), whether we're in it or not: a room
/// anyone can read shows its packs to everyone.
pub async fn packs_at(client: &Client, cache: &PackCache, link: &str) -> Result<Vec<FoundPack>> {
    use matrix_sdk::ruma::api::client::state::get_state_events;
    let (id, _via) = crate::servers::parse_address(link).map_err(|_| Error::Invalid("that isn't a room's link".into()))?;
    let room_id = match OwnedRoomId::try_from(id.as_str()) {
        Ok(room_id) => room_id,
        Err(_) => {
            let alias = matrix_sdk::ruma::OwnedRoomAliasId::try_from(id.as_str())?;
            client
                .resolve_room_alias(&alias)
                .await
                .map_err(|_| Error::Invalid(format!("there's no room at {alias}")))?
                .room_id
        }
    };
    if let Some(room) = client.get_room(&room_id).filter(|r| r.state() == matrix_sdk::RoomState::Joined) {
        let everywhere = enabled_everywhere(client).await;
        let (packs, can_edit) = room_own_packs(client, &room, cache, true).await;
        let name = room_label(&room).await;
        return Ok(packs
            .into_iter()
            .map(|pack| FoundPack {
                everywhere: everywhere.contains(&pack.id),
                pack,
                room_name: name.clone(),
                in_server: room.is_space(),
                can_edit,
                joined: true,
            })
            .collect());
    }
    let state = client
        .send(get_state_events::v3::Request::new(room_id.clone()))
        .await
        .map_err(|_| Error::Invalid("that room keeps its packs to the people in it: join it to see them".into()))?;
    let events: Vec<Value> = state.room_state.iter().filter_map(|raw| serde_json::from_str(raw.json().get()).ok()).collect();
    let text = |ty: &str, key: &str| {
        events
            .iter()
            .find(|e| e.get("type").and_then(Value::as_str) == Some(ty))
            .and_then(|e| e.get("content")?.get(key)?.as_str().map(str::to_owned))
    };
    let name = text("m.room.name", "name").or_else(|| text("m.room.canonical_alias", "alias")).unwrap_or_else(|| room_id.to_string());
    let icon = text("m.room.avatar", "url");
    let in_server = text("m.room.create", "type").as_deref() == Some("m.space");
    let mut packs: Vec<FoundPack> = events
        .iter()
        .filter_map(|e| {
            let ty = e.get("type")?.as_str()?;
            if ty != ROOM_PACK && ty != LEGACY_ROOM_PACK {
                return None;
            }
            let key = e.get("state_key")?.as_str()?.to_owned();
            let mut pack = parse(e.get("content")?, pack_id(&room_id, ty, &key), Some(room_id.to_string()), key, &name)?;
            pack.avatar_url = pack.avatar_url.or_else(|| icon.clone());
            Some(FoundPack { pack, room_name: name.clone(), in_server, can_edit: false, everywhere: false, joined: false })
        })
        .collect();
    packs.sort_by(|a, b| a.pack.state_key.cmp(&b.pack.state_key));
    if packs.is_empty() {
        return Err(Error::Invalid(format!("{name} has no emoji or stickers")));
    }
    Ok(packs)
}

/// Shortcode → URL for the custom emoji a message uses.
pub type Emotes = BTreeMap<String, String>;

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    fn image(code: &str, url: &str, emoticon: bool, sticker: bool) -> PackImage {
        PackImage {
            shortcode: code.into(),
            url: url.into(),
            body: Some(format!("{code}!")),
            width: Some(32),
            height: Some(32),
            emoticon,
            sticker,
        }
    }

    #[test]
    fn copying_reuses_pictures_skips_dupes_and_renames() {
        let mut content = json!({
            "pack": { "usage": ["emoticon"] },
            "images": { "wave": { "url": "mxc://x/mine" }, "cat": { "url": "mxc://x/cat" } },
        });
        let added = merge_images(
            &mut content,
            &[
                image("wave", "mxc://y/theirs", true, false),
                image("cat", "mxc://x/cat", true, false),
                image("hi", "mxc://y/hi", false, true),
                image("nope", "https://y/no", true, false),
            ],
        );
        assert_eq!(added, 2);
        let images = &content["images"];
        assert_eq!(images["wave"]["url"], "mxc://x/mine");
        assert_eq!(images["wave_2"], json!({ "url": "mxc://y/theirs", "body": "wave!", "info": { "w": 32, "h": 32 } }));
        assert_eq!(images["hi"]["usage"], json!(["sticker"]), "said when it differs from the pack's");
        assert_eq!(images.as_object().unwrap().len(), 4);
    }

    #[test]
    fn new_pack_state_keys() {
        let taken: HashSet<String> = ["", "the_den"].iter().map(|s| s.to_string()).collect();
        assert_eq!(new_state_key("Blob Cats!", &taken), "blob_cats");
        assert_eq!(new_state_key("The Den", &taken), "the_den_2");
        assert_eq!(new_state_key("!!!", &taken), "pack");
    }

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
