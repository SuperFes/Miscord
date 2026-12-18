//! Profile cards: the standard name and avatar plus the extended profile
//! fields of Matrix 1.16 (MSC4133).
//!
//! Where a proposal names a field, we write it under the proposal's unstable
//! key and read the stable `m.*` key too, so other clients that follow the
//! same proposals see the same profile: bio (MSC4440), banner (MSC4427),
//! pronouns (MSC4247), status (MSC4426) and name colour (MSC4522). Time
//! zone is the spec's `m.tz`.
//! What only Miscord has, the accent colour, profile theme and avatar
//! decoration, lives under `com.miscord.*`; other clients ignore it.
//! Profiles saved by older Miscords under `com.miscord.*` names are still
//! read, and moved to the proposals' keys by [`migrate`].

use matrix_sdk::Client;
use matrix_sdk::ruma::api::client::profile::{ProfileFieldName, ProfileFieldValue};
use matrix_sdk::ruma::{OwnedMxcUri, UserId};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use crate::session::{Error, Result};

/// A field's keys, the one we write first.
struct Field {
    /// The proposal's unstable key, or ours, which we write.
    write: &'static str,
    /// The spec's key once the proposal is merged, read first.
    stable: Option<&'static str>,
    /// What older Miscords wrote, read last and moved by [`migrate`].
    legacy: Option<&'static str>,
}

impl Field {
    fn read(&self, get: &impl Fn(&str) -> Option<Value>) -> Option<Value> {
        self.stable.into_iter().chain([self.write]).chain(self.legacy).find_map(get)
    }
}

const BIO: Field = Field {
    write: "gay.fomx.biography",
    stable: Some("m.biography"),
    legacy: Some("com.miscord.bio"),
};
const BANNER: Field = Field {
    write: "chat.commet.profile_banner",
    stable: Some("m.banner_url"),
    legacy: Some("com.miscord.banner"),
};
const PRONOUNS: Field = Field {
    write: "io.fsky.nyx.pronouns",
    stable: Some("m.pronouns"),
    legacy: Some("com.miscord.pronouns"),
};
const STATUS: Field = Field {
    write: "org.matrix.msc4426.status",
    stable: Some("m.status"),
    legacy: None,
};
/// Also the key in a room member event for a colour in that room alone.
const NAME_COLOR: Field = Field {
    write: "eu.she-a.color",
    stable: Some("m.color_preference"),
    legacy: None,
};
pub const ACCENT: &str = "com.miscord.accent_color";
/// `["#primary", "#accent"]`: the card's gradient, top to bottom.
pub const THEME: &str = "com.miscord.profile_theme";
/// The id of a decoration from Miscord's built-in set.
pub const DECORATION: &str = "com.miscord.avatar_decoration";
/// The id of a nameplate from Miscord's built-in set.
pub const NAMEPLATE: &str = "com.miscord.nameplate";
/// The id of an effect from Miscord's built-in set, played across the card.
pub const PROFILE_EFFECT: &str = "com.miscord.profile_effect";
/// The server tag we wear: the server's id and a copy of its tag, for
/// people who aren't in the server.
pub const SERVER_TAG: &str = "com.miscord.server_tag";
pub const TIME_ZONE: &str = "m.tz";

/// The language we tag pronouns with, as MSC4247 asks; Miscord is in
/// English for now.
const PRONOUNS_LANGUAGE: &str = "en";

/// Longest bio we send, in characters; Discord's is 190.
pub const BIO_MAX: usize = 400;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Status {
    pub emoji: String,
    pub text: String,
    /// When it clears itself (ms since the epoch), as Discord's can; MSC4426
    /// has no such field, so it's ours, beside the proposal's.
    #[serde(rename = "com.miscord.expires_ts", default, skip_serializing_if = "Option::is_none")]
    pub expires_ts: Option<u64>,
}

fn now_ms() -> u64 {
    matrix_sdk::ruma::MilliSecondsSinceUnixEpoch::now().get().into()
}

pub use miscord_model::members::NameColor;

pub use crate::servers::ServerTag;

/// A server's tag worn beside someone's name.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct WornTag {
    pub server_id: String,
    pub tag: ServerTag,
}

impl WornTag {
    fn from_json(value: &Value) -> Option<Self> {
        let server_id = value.get("server")?.as_str()?;
        matrix_sdk::ruma::RoomId::parse(server_id).ok()?;
        Some(Self { server_id: server_id.to_owned(), tag: ServerTag::from_json(value)? })
    }

    fn to_json(&self) -> Value {
        let mut value = self.tag.to_json();
        value["server"] = self.server_id.clone().into();
        value
    }
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize)]
pub struct UserCard {
    pub user_id: String,
    pub display_name: Option<String>,
    pub avatar_url: Option<String>,
    pub pronouns: Option<String>,
    pub bio: Option<String>,
    /// Their own few words beside their name in the server the card's
    /// for ("GM"), not a role; `None` outside a server.
    pub label: Option<String>,
    pub banner_url: Option<String>,
    /// `#rrggbb`.
    pub accent_color: Option<String>,
    /// A profile theme's two colours, `#rrggbb`, top then bottom; empty for none.
    pub theme_colors: Vec<String>,
    /// A built-in avatar decoration's id.
    pub avatar_decoration: Option<String>,
    /// A built-in nameplate's id.
    pub nameplate: Option<String>,
    /// A built-in profile effect's id.
    pub profile_effect: Option<String>,
    /// The server tag they wear, as their profile has it; [`crate::session::Session::user_card`]
    /// checks it against the server's when we're in it.
    pub server_tag: Option<WornTag>,
    pub name_color: Option<NameColor>,
    pub status: Option<Status>,
    /// IANA name, such as `Europe/Berlin`.
    pub time_zone: Option<String>,
    /// The time zone's current offset from UTC, for showing their local time.
    pub utc_offset_minutes: Option<i32>,
    /// What they're playing, as MSC4544's rich presence says, up to its
    /// expiry.
    pub activity: Vec<crate::activity::Activity>,
    /// When `activity` stops counting, if it says.
    pub activity_until: Option<u64>,
    /// They show it server by server: in a server, only what their event
    /// there says counts ([`crate::activity_servers`]).
    pub activity_by_server: bool,
    /// Their accounts elsewhere ([`crate::linked_accounts`]).
    pub links: Vec<crate::linked_accounts::Link>,
}

fn text(value: Option<&Value>) -> Option<String> {
    value
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

/// `#rrggbb`, lowercased, or nothing.
pub fn color(value: &str) -> Option<String> {
    let hex = value.trim().strip_prefix('#')?;
    (hex.len() == 6 && hex.chars().all(|c| c.is_ascii_hexdigit())).then(|| format!("#{}", hex.to_ascii_lowercase()))
}

/// `#rgb` or `#rrggbb`, as MSC4522 allows, as `#rrggbb`.
fn short_or_long_color(value: &str) -> Option<String> {
    let hex = value.trim().strip_prefix('#')?;
    if hex.len() == 3 {
        color(&format!("#{}", hex.chars().flat_map(|c| [c, c]).collect::<String>()))
    } else {
        color(value)
    }
}

pub(crate) fn name_color(value: Option<Value>) -> Option<NameColor> {
    let value = value?;
    let side = |key| value.get(key).and_then(Value::as_str).and_then(short_or_long_color);
    let (on_dark, on_light) = (side("on_dark"), side("on_light"));
    (on_dark.is_some() || on_light.is_some()).then_some(NameColor { on_dark, on_light })
}

/// The name colour in a room member event's content, read as from a profile.
pub(crate) fn member_name_color(content: &Value) -> Option<NameColor> {
    name_color(NAME_COLOR.read(&|key: &str| content.get(key).cloned()))
}

/// `name`, checked and tidied, as the JSON stored for it; `None` when it's
/// empty.
fn name_color_value(name: Option<NameColor>) -> Result<Option<Value>> {
    let side = |c: Option<String>| match trimmed(c) {
        Some(c) => short_or_long_color(&c)
            .map(Some)
            .ok_or_else(|| Error::Profile(format!("{c} isn't a #rrggbb colour"))),
        None => Ok(None),
    };
    let (on_dark, on_light) = match name {
        Some(n) => (side(n.on_dark)?, side(n.on_light)?),
        None => (None, None),
    };
    Ok((on_dark.is_some() || on_light.is_some()).then(|| {
        let mut sides = serde_json::Map::new();
        sides.extend(on_dark.map(|c| ("on_dark".to_owned(), Value::String(c))));
        sides.extend(on_light.map(|c| ("on_light".to_owned(), Value::String(c))));
        Value::Object(sides)
    }))
}

/// Sets our name colour in `room` alone, in our member event there (as
/// MSC4522 puts per-room colours); `None` clears it. Nothing is sent when
/// it's already so.
pub async fn set_room_name_color(room: &matrix_sdk::Room, name: Option<NameColor>) -> Result<()> {
    let value = name_color_value(name)?;
    edit_own_membership(room, |content| put_name_color(content, value)).await
}

fn put_name_color(content: &mut serde_json::Map<String, Value>, value: Option<Value>) {
    for key in NAME_COLOR.stable.into_iter().chain([NAME_COLOR.write]) {
        content.remove(key);
    }
    if let Some(value) = value {
        content.insert(NAME_COLOR.write.to_owned(), value);
    }
}

/// Changes our member event in `room` with `change`, sending it only if
/// anything changed.
pub async fn edit_own_membership(
    room: &matrix_sdk::Room,
    change: impl FnOnce(&mut serde_json::Map<String, Value>),
) -> Result<()> {
    use matrix_sdk::ruma::api::client::state::get_state_event_for_key;

    let me = room.own_user_id().to_owned();
    // Asked fresh: the homeserver rewrites our memberships when our name or
    // avatar changes, which may not have reached us yet.
    let request = get_state_event_for_key::v3::Request::new(room.room_id().to_owned(), "m.room.member".into(), me.to_string());
    let response = room.client().send(request).await?;
    let Ok(Value::Object(mut content)) = serde_json::from_str(response.event_or_content.get()) else {
        return Err(Error::Profile("membership without content".into()));
    };
    let before = content.clone();
    change(&mut content);
    if content != before {
        room.send_state_event_raw("m.room.member", me.as_str(), Value::Object(content)).await?;
    }
    Ok(())
}

/// What a server's bio and banner go under in our member events there.
pub const SERVER_PROFILE: &str = "com.miscord.server_profile";

/// How we look in one server, over our profile: each part left unset comes
/// from the profile. The name and avatar are the spec's per-room ones in
/// our member events; the bio and banner sit beside them under
/// [`SERVER_PROFILE`].
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct ServerProfile {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub avatar_url: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub bio: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub banner_url: Option<String>,
    /// A few words beside our name there ("GM", "EU"), not a role.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub label: Option<String>,
}

/// The longest nickname, as Discord allows.
pub const NICKNAME_MAX: usize = 32;

/// The longest label: a few words, as Telegram's member tags.
pub const LABEL_MAX: usize = 24;

impl ServerProfile {
    /// Tidied: blanks dropped, a long name or bio cut short, and anything
    /// that isn't an `mxc://` picture refused.
    pub fn checked(self) -> Result<Self> {
        let picture = |url: Option<String>| match trimmed(url) {
            Some(url) if url.starts_with("mxc://") => Ok(Some(url)),
            Some(url) => Err(Error::Profile(format!("{url} isn't an mxc:// picture"))),
            None => Ok(None),
        };
        Ok(Self {
            name: trimmed(self.name).map(|n| n.chars().take(NICKNAME_MAX).collect()),
            avatar_url: picture(self.avatar_url)?,
            bio: trimmed(self.bio).map(|b| b.chars().take(BIO_MAX).collect()),
            banner_url: picture(self.banner_url)?,
            label: trimmed(self.label).map(|l| l.chars().take(LABEL_MAX).collect()),
        })
    }

    pub fn is_empty(&self) -> bool {
        *self == Self::default()
    }

    /// The bio and banner from a member event's content, tidied.
    pub fn extras_of(content: &Value) -> Self {
        let extras = content.get(SERVER_PROFILE);
        Self {
            bio: text(extras.and_then(|e| e.get("bio"))),
            banner_url: mxc(extras.and_then(|e| e.get("banner_url"))),
            label: text(extras.and_then(|e| e.get("label"))).map(|l| l.chars().take(LABEL_MAX).collect()),
            ..Self::default()
        }
    }

    /// Puts this into our member event's content, with `global` (our
    /// profile's name and avatar) where it has no name or avatar.
    fn put(&self, content: &mut serde_json::Map<String, Value>, global: &(Option<String>, Option<String>)) {
        let name = self.name.as_ref().or(global.0.as_ref());
        let avatar = self.avatar_url.as_ref().or(global.1.as_ref());
        for (key, value) in [("displayname", name), ("avatar_url", avatar)] {
            match value {
                Some(value) => content.insert(key.to_owned(), Value::String(value.clone())),
                None => content.remove(key),
            };
        }
        let mut extras = serde_json::Map::new();
        extras.extend(self.bio.clone().map(|b| ("bio".to_owned(), Value::String(b))));
        extras.extend(self.banner_url.clone().map(|b| ("banner_url".to_owned(), Value::String(b))));
        extras.extend(self.label.clone().map(|l| ("label".to_owned(), Value::String(l))));
        if extras.is_empty() {
            content.remove(SERVER_PROFILE);
        } else {
            content.insert(SERVER_PROFILE.to_owned(), Value::Object(extras));
        }
    }
}

/// Our profile's own name and avatar, for what a server profile leaves unset.
pub async fn global_name_and_avatar(client: &Client) -> Result<(Option<String>, Option<String>)> {
    use matrix_sdk::ruma::api::client::profile::{AvatarUrl, DisplayName};
    let profile = client.account().fetch_user_profile().await?;
    Ok((
        profile.get_static::<DisplayName>().ok().flatten(),
        profile.get_static::<AvatarUrl>().ok().flatten().map(|u| u.to_string()),
    ))
}

/// Our membership in `room` as a server's profile and name colour have it,
/// either of them left alone when `None`.
pub async fn put_server_look(
    room: &matrix_sdk::Room,
    profile: Option<&ServerProfile>,
    color: Option<Option<NameColor>>,
    global: &(Option<String>, Option<String>),
) -> Result<()> {
    let color = color.map(name_color_value).transpose()?;
    edit_own_membership(room, |content| {
        if let Some(profile) = profile {
            profile.put(content, global);
        }
        if let Some(color) = color {
            put_name_color(content, color);
        }
    })
    .await
}

/// Where we remember each server's profile, by space ID, so it can be put
/// back in our memberships when the homeserver rewrites them, and in
/// channels joined later.
const SERVER_PROFILES: &str = "com.miscord.server_profiles";

#[derive(Default, Serialize, Deserialize)]
struct ServerProfiles {
    #[serde(default)]
    servers: std::collections::BTreeMap<String, Value>,
}

/// The profile we set for each server, by space ID.
pub async fn server_profiles(client: &Client) -> std::collections::BTreeMap<String, ServerProfile> {
    use matrix_sdk::ruma::events::GlobalAccountDataEventType;
    let Ok(Some(raw)) = client.account().account_data_raw(GlobalAccountDataEventType::from(SERVER_PROFILES)).await
    else {
        return Default::default();
    };
    let stored: ServerProfiles = serde_json::from_str(raw.json().get()).unwrap_or_default();
    stored
        .servers
        .into_iter()
        .filter_map(|(space, value)| {
            let profile = serde_json::from_value::<ServerProfile>(value).ok()?.checked().ok()?;
            (!profile.is_empty()).then_some((space, profile))
        })
        .collect()
}

/// Remembers a server's profile, or forgets it when it's empty.
pub async fn remember_server_profile(client: &Client, space_id: &str, profile: &ServerProfile) -> Result<()> {
    use matrix_sdk::ruma::events::GlobalAccountDataEventType;
    let mut all = server_profiles(client).await;
    if profile.is_empty() {
        all.remove(space_id);
    } else {
        all.insert(space_id.to_owned(), profile.clone());
    }
    let servers = all.into_iter().map(|(space, p)| Ok((space, serde_json::to_value(p)?))).collect::<Result<_>>()?;
    let raw = matrix_sdk::ruma::serde::Raw::new(&ServerProfiles { servers })?.cast_unchecked();
    client.account().set_account_data_raw(GlobalAccountDataEventType::from(SERVER_PROFILES), raw).await?;
    Ok(())
}

/// Where we remember each server's name colour, by space ID, so it can be
/// put back: the homeserver drops it from our memberships whenever our
/// name or avatar changes.
const SERVER_NAME_COLORS: &str = "com.miscord.server_name_colors";

#[derive(Default, Serialize, Deserialize)]
struct ServerNameColors {
    #[serde(default)]
    servers: std::collections::BTreeMap<String, Value>,
}

/// The name colour picked for each server, by space ID.
pub async fn server_name_colors(client: &Client) -> std::collections::BTreeMap<String, NameColor> {
    use matrix_sdk::ruma::events::GlobalAccountDataEventType;
    let Ok(Some(raw)) = client.account().account_data_raw(GlobalAccountDataEventType::from(SERVER_NAME_COLORS)).await
    else {
        return Default::default();
    };
    let stored: ServerNameColors = serde_json::from_str(raw.json().get()).unwrap_or_default();
    stored.servers.into_iter().filter_map(|(space, value)| Some((space, name_color(Some(value))?))).collect()
}

/// Remembers (or, for `None`, forgets) a server's name colour.
pub async fn remember_server_name_color(client: &Client, space_id: &str, name: Option<NameColor>) -> Result<()> {
    use matrix_sdk::ruma::events::GlobalAccountDataEventType;
    let value = name_color_value(name)?;
    let mut servers: std::collections::BTreeMap<String, Value> = server_name_colors(client)
        .await
        .into_iter()
        .filter_map(|(space, name)| Some((space, name_color_value(Some(name)).ok()??)))
        .collect();
    match value {
        Some(value) => servers.insert(space_id.to_owned(), value),
        None => servers.remove(space_id),
    };
    let raw = matrix_sdk::ruma::serde::Raw::new(&ServerNameColors { servers })?.cast_unchecked();
    client.account().set_account_data_raw(GlobalAccountDataEventType::from(SERVER_NAME_COLORS), raw).await?;
    Ok(())
}

/// Exactly two `#rrggbb` colours, or none.
fn theme(value: Option<&Value>) -> Vec<String> {
    let colors: Vec<String> = value
        .and_then(Value::as_array)
        .map(|a| a.iter().filter_map(Value::as_str).filter_map(color).collect())
        .unwrap_or_default();
    if colors.len() == 2 { colors } else { Vec::new() }
}

/// A decoration or nameplate id: a short run of lowercase letters, digits
/// and dashes.
pub fn decoration_id(value: &str) -> Option<String> {
    let id = value.trim();
    (!id.is_empty() && id.len() <= 32 && id.chars().all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '-'))
        .then(|| id.to_owned())
}

fn mxc(value: Option<&Value>) -> Option<String> {
    text(value).filter(|s| s.starts_with("mxc://"))
}

/// Offset from UTC now, in minutes, for an IANA time zone name.
pub fn utc_offset_minutes(zone: &str) -> Option<i32> {
    let tz = jiff::tz::TimeZone::get(zone).ok()?;
    Some(tz.to_offset(jiff::Timestamp::now()).seconds() / 60)
}

/// Pronouns from MSC4247's list, most preferred first, or older Miscords'
/// plain text.
fn pronouns(value: Option<Value>) -> Option<String> {
    match value? {
        Value::Array(list) => {
            let all: Vec<String> = list.iter().filter_map(|p| text(p.get("summary"))).collect();
            (!all.is_empty()).then(|| all.join(", "))
        }
        other => text(Some(&other)),
    }
}

/// A bio from MSC4440's `m.text` list, plain text preferred, or older
/// Miscords' plain text.
fn bio(value: Option<Value>) -> Option<String> {
    let value = value?;
    let Some(texts) = value.get("m.text").and_then(Value::as_array) else {
        return text(Some(&value));
    };
    let plain = texts
        .iter()
        .find(|t| t.get("mimetype").and_then(Value::as_str).is_none_or(|m| m == "text/plain"));
    match plain {
        Some(t) => text(t.get("body")),
        // Only HTML: show its words.
        None => texts.first().and_then(|t| text(t.get("body"))).map(|html| strip_html(&html)),
    }
}

fn strip_html(html: &str) -> String {
    let mut out = String::new();
    let mut in_tag = false;
    let mut tag = String::new();
    for ch in html.chars() {
        match (in_tag, ch) {
            (false, '<') => {
                in_tag = true;
                tag.clear();
            }
            (true, '>') => {
                in_tag = false;
                let name = tag.trim_start_matches('/').split_whitespace().next().unwrap_or("").to_ascii_lowercase();
                if matches!(name.as_str(), "br" | "br/" | "p" | "li" | "div") {
                    out.push('\n');
                }
            }
            (true, c) => tag.push(c),
            (false, c) => out.push(c),
        }
    }
    let out = out.replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&#39;", "'").replace("&amp;", "&");
    out.lines().map(str::trim_end).collect::<Vec<_>>().join("\n").trim().to_owned()
}

/// Builds a card from a profile's fields, keyed by field name.
pub fn card(user_id: &str, get: impl Fn(&str) -> Option<Value>) -> UserCard {
    let status = STATUS
        .read(&get)
        .and_then(|v| serde_json::from_value::<Status>(v).ok())
        .map(|s| Status {
            emoji: s.emoji.trim().to_owned(),
            text: s.text.trim().to_owned(),
            expires_ts: s.expires_ts,
        })
        .filter(|s| !s.emoji.is_empty() || !s.text.is_empty())
        .filter(|s| s.expires_ts.is_none_or(|t| t > now_ms()));
    let time_zone = text(get(TIME_ZONE).as_ref());
    UserCard {
        user_id: user_id.to_owned(),
        display_name: text(get("displayname").as_ref()),
        avatar_url: mxc(get("avatar_url").as_ref()),
        pronouns: pronouns(PRONOUNS.read(&get)),
        bio: bio(BIO.read(&get)),
        // Only a server has one: [`crate::session::Session::user_card_in`].
        label: None,
        banner_url: mxc(BANNER.read(&get).as_ref()),
        accent_color: get(ACCENT).as_ref().and_then(Value::as_str).and_then(color),
        theme_colors: theme(get(THEME).as_ref()),
        avatar_decoration: get(DECORATION).as_ref().and_then(Value::as_str).and_then(decoration_id),
        nameplate: get(NAMEPLATE).as_ref().and_then(Value::as_str).and_then(decoration_id),
        profile_effect: get(PROFILE_EFFECT).as_ref().and_then(Value::as_str).and_then(decoration_id),
        server_tag: get(SERVER_TAG).as_ref().and_then(WornTag::from_json),
        name_color: name_color(NAME_COLOR.read(&get)),
        status,
        utc_offset_minutes: time_zone.as_deref().and_then(utc_offset_minutes),
        time_zone,
        activity: crate::activity::from_profile(&get, now_ms()),
        activity_until: crate::activity::profile_until(&get, now_ms()),
        activity_by_server: crate::activity_servers::by_server(&get),
        links: crate::linked_accounts::from_value(get(crate::linked_accounts::FIELD).as_ref()),
    }
}

/// Someone's whole profile, as the server has it.
pub async fn fetch(client: &Client, user_id: &UserId) -> Result<UserCard> {
    Ok(card_of(user_id.as_str(), &fetch_fields(client, user_id).await?))
}

/// Someone's profile's fields, as the server has them.
pub async fn fetch_fields(client: &Client, user_id: &UserId) -> Result<crate::profile_cache::Fields> {
    let profile = client.account().fetch_user_profile_of(user_id).await?;
    Ok(profile.iter().map(|(k, v)| (k.clone(), v.clone())).collect())
}

/// A card from a profile's fields.
pub fn card_of(user_id: &str, fields: &crate::profile_cache::Fields) -> UserCard {
    card(user_id, |field| fields.get(field).cloned())
}

/// Clears our status if its time is up, so clients that don't know the
/// expiry stop showing it too. Returns when the status there now clears.
pub async fn clear_expired_status(client: &Client) -> Result<Option<u64>> {
    let Some(me) = client.user_id().map(|u| u.to_owned()) else { return Ok(None) };
    let profile = client.account().fetch_user_profile_of(&me).await?;
    let expires = STATUS
        .read(&|field| profile.get(field).cloned())
        .and_then(|v| serde_json::from_value::<Status>(v).ok())
        .and_then(|s| s.expires_ts);
    match expires {
        Some(t) if t <= now_ms() => {
            set_field(client, &STATUS, None).await?;
            Ok(None)
        }
        other => Ok(other),
    }
}

/// Whether the server lets us set our own extended fields.
pub async fn can_edit_extras(client: &Client) -> bool {
    match client.homeserver_capabilities().extended_profile_fields().await {
        Ok(cap) => cap.can_set_field(&ProfileFieldName::from(BIO.write)),
        Err(e) => {
            tracing::warn!("profile field capability: {e}");
            false
        }
    }
}

/// A field of our own profile to change.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ProfileEdit {
    DisplayName(Option<String>),
    Pronouns(Option<String>),
    Bio(Option<String>),
    /// `#rrggbb`.
    AccentColor(Option<String>),
    /// Two `#rrggbb` colours, top then bottom; empty clears it.
    ThemeColors(Vec<String>),
    AvatarDecoration(Option<String>),
    Nameplate(Option<String>),
    ProfileEffect(Option<String>),
    /// Each side `#rrggbb`; `None`, or both sides empty, clears it.
    NameColor(Option<NameColor>),
    Status(Option<Status>),
    /// Shows this device's time zone on our profile (`m.tz`), kept up to
    /// date as we travel ([`follow_time_zone`]), or stops showing it.
    ShareTimeZone(bool),
    /// Our accounts elsewhere, in order; each tidied as it's kept.
    Links(Vec<crate::linked_accounts::Link>),
}

/// This device's time zone, by its IANA name, when it says.
pub fn device_time_zone() -> Option<String> {
    jiff::tz::TimeZone::system().iana_name().filter(|name| *name != "UTC" || std::env::var_os("TZ").is_some()).map(str::to_owned)
}

/// Moves the time zone on our profile to this device's, when we share it
/// and it's another: a phone that's travelled, or a second device's zone.
pub async fn follow_time_zone(client: &Client) -> Result<()> {
    let Some(here) = device_time_zone() else { return Ok(()) };
    let Some(me) = client.user_id().map(|u| u.to_owned()) else { return Ok(()) };
    let profile = client.account().fetch_user_profile_of(&me).await?;
    match text(profile.get(TIME_ZONE)) {
        Some(shown) if shown != here => set(client, TIME_ZONE, Some(Value::String(here))).await,
        _ => Ok(()),
    }
}

/// Sets one field of our profile by its key, or removes it.
pub(crate) async fn set_raw(client: &Client, field: &str, value: Option<Value>) -> Result<()> {
    set(client, field, value).await
}

async fn set(client: &Client, field: &str, value: Option<Value>) -> Result<()> {
    let account = client.account();
    match value {
        Some(value) => {
            let value = ProfileFieldValue::new(field, value).map_err(|e| Error::Profile(e.to_string()))?;
            account.set_profile_field(value).await?
        }
        None => match account.delete_profile_field(ProfileFieldName::from(field)).await {
            // Deleting a field that was never set.
            Err(e) if e.client_api_error_kind() == Some(&matrix_sdk::ruma::api::error::ErrorKind::NotFound) => {}
            other => other?,
        },
    }
    Ok(())
}

/// Writes a field under its key, and drops what older Miscords wrote.
async fn set_field(client: &Client, field: &Field, value: Option<Value>) -> Result<()> {
    set(client, field.write, value).await?;
    if let Some(legacy) = field.legacy {
        set(client, legacy, None).await?;
    }
    Ok(())
}

fn trimmed(value: Option<String>) -> Option<String> {
    value.map(|v| v.trim().to_owned()).filter(|v| !v.is_empty())
}

pub async fn edit(client: &Client, edit: ProfileEdit) -> Result<()> {
    match edit {
        ProfileEdit::DisplayName(name) => {
            client.account().set_display_name(trimmed(name).as_deref()).await?;
            Ok(())
        }
        ProfileEdit::Pronouns(p) => {
            let p = trimmed(p).map(|p| json!([{ "language": PRONOUNS_LANGUAGE, "summary": p }]));
            set_field(client, &PRONOUNS, p).await
        }
        ProfileEdit::Bio(bio) => {
            let bio = trimmed(bio).map(|b| b.chars().take(BIO_MAX).collect::<String>());
            set_field(client, &BIO, bio.map(|b| json!({ "m.text": [{ "body": b }] }))).await
        }
        ProfileEdit::AccentColor(c) => {
            let c = match c.as_deref().map(str::trim).filter(|c| !c.is_empty()) {
                Some(c) => Some(color(c).ok_or_else(|| Error::Profile(format!("{c} isn't a #rrggbb colour")))?),
                None => None,
            };
            set(client, ACCENT, c.map(Value::String)).await
        }
        ProfileEdit::ThemeColors(colors) => {
            let colors = colors
                .iter()
                .map(|c| color(c).ok_or_else(|| Error::Profile(format!("{c} isn't a #rrggbb colour"))))
                .collect::<Result<Vec<_>>>()?;
            match colors.len() {
                0 => set(client, THEME, None).await,
                2 => set(client, THEME, Some(Value::from(colors))).await,
                n => Err(Error::Profile(format!("a profile theme has two colours, not {n}"))),
            }
        }
        ProfileEdit::AvatarDecoration(id) => {
            let id = match id.as_deref().map(str::trim).filter(|d| !d.is_empty()) {
                Some(d) => Some(decoration_id(d).ok_or_else(|| Error::Profile(format!("{d} isn't a decoration")))?),
                None => None,
            };
            set(client, DECORATION, id.map(Value::String)).await
        }
        ProfileEdit::Nameplate(id) => {
            let id = match id.as_deref().map(str::trim).filter(|d| !d.is_empty()) {
                Some(d) => Some(decoration_id(d).ok_or_else(|| Error::Profile(format!("{d} isn't a nameplate")))?),
                None => None,
            };
            set(client, NAMEPLATE, id.map(Value::String)).await
        }
        ProfileEdit::ProfileEffect(id) => {
            let id = match id.as_deref().map(str::trim).filter(|d| !d.is_empty()) {
                Some(d) => Some(decoration_id(d).ok_or_else(|| Error::Profile(format!("{d} isn't an effect")))?),
                None => None,
            };
            set(client, PROFILE_EFFECT, id.map(Value::String)).await
        }
        ProfileEdit::NameColor(name) => set_field(client, &NAME_COLOR, name_color_value(name)?).await,
        ProfileEdit::Status(status) => {
            let status = status
                .map(|s| Status {
                    emoji: s.emoji.trim().to_owned(),
                    text: s.text.trim().to_owned(),
                    expires_ts: s.expires_ts,
                })
                .filter(|s| !s.emoji.is_empty() || !s.text.is_empty());
            let value = status
                .map(serde_json::to_value)
                .transpose()
                .map_err(|e| Error::Profile(e.to_string()))?;
            set_field(client, &STATUS, value).await
        }
        ProfileEdit::Links(links) => set(client, crate::linked_accounts::FIELD, crate::linked_accounts::to_value(&links)?).await,
        ProfileEdit::ShareTimeZone(false) => set(client, TIME_ZONE, None).await,
        ProfileEdit::ShareTimeZone(true) => {
            let zone = device_time_zone().ok_or_else(|| Error::Profile("this device doesn't say its time zone".into()))?;
            set(client, TIME_ZONE, Some(Value::String(zone))).await
        }
    }
}

/// Which picture to change.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ProfileImage {
    Avatar,
    Banner,
}

/// Upload a new avatar or banner, or remove it with `None`.
pub async fn set_image(client: &Client, which: ProfileImage, image: Option<(Vec<u8>, String)>) -> Result<()> {
    let url: Option<OwnedMxcUri> = match image {
        Some((data, filename)) => Some(crate::media::upload_picture(client, data, &filename).await?),
        None => None,
    };
    match which {
        ProfileImage::Avatar => client.account().set_avatar_url(url.as_deref()).await?,
        ProfileImage::Banner => set_field(client, &BANNER, url.map(|u| Value::String(u.to_string()))).await?,
    }
    Ok(())
}

/// The server tag we wear, as our profile has it.
pub async fn own_worn_tag(client: &Client) -> Result<Option<WornTag>> {
    let Some(me) = client.user_id().map(ToOwned::to_owned) else { return Ok(None) };
    let profile = client.account().fetch_user_profile_of(&me).await?;
    Ok(profile.get(SERVER_TAG).and_then(WornTag::from_json))
}

/// Wears a server's tag, or none.
pub async fn set_worn_tag(client: &Client, worn: Option<&WornTag>) -> Result<()> {
    set(client, SERVER_TAG, worn.map(WornTag::to_json)).await
}

/// Keeps the copy of the tag we wear in step with the server's: a changed
/// tag is copied again, and one the server dropped, or a server we left,
/// is taken off.
pub async fn refresh_worn_tag(client: &Client) -> Result<()> {
    let Some(worn) = own_worn_tag(client).await? else { return Ok(()) };
    let Ok(room_id) = matrix_sdk::ruma::OwnedRoomId::try_from(worn.server_id.as_str()) else { return Ok(()) };
    // Not known yet; leave it be.
    let Some(room) = client.get_room(&room_id) else { return Ok(()) };
    let live = match room.state() {
        matrix_sdk::RoomState::Joined => crate::servers::fetch_look(client, &room_id).await?.look().tag,
        matrix_sdk::RoomState::Left | matrix_sdk::RoomState::Banned => None,
        _ => return Ok(()),
    };
    match live {
        Some(tag) if tag == worn.tag => Ok(()),
        Some(tag) => set_worn_tag(client, Some(&WornTag { server_id: worn.server_id, tag })).await,
        None => set_worn_tag(client, None).await,
    }
}

/// Moves our own fields that older Miscords saved under `com.miscord.*`
/// names to the proposals' keys, where other clients look. Fields already
/// set under the new keys win, and the old names are removed either way.
pub async fn migrate(client: &Client) -> Result<()> {
    let Some(me) = client.user_id().map(ToOwned::to_owned) else { return Ok(()) };
    let profile = client.account().fetch_user_profile_of(&me).await?;
    let get = |key: &str| profile.get(key).cloned();
    for field in [&BIO, &BANNER, &PRONOUNS] {
        let Some(legacy) = field.legacy else { continue };
        let Some(old) = get(legacy) else { continue };
        let already = field.stable.into_iter().chain([field.write]).any(|k| get(k).is_some());
        if !already {
            let new = match field.write {
                w if w == BIO.write => bio(Some(old)).map(|b| json!({ "m.text": [{ "body": b }] })),
                w if w == PRONOUNS.write => {
                    pronouns(Some(old)).map(|p| json!([{ "language": PRONOUNS_LANGUAGE, "summary": p }]))
                }
                _ => mxc(Some(&old)).map(Value::String),
            };
            set(client, field.write, new).await?;
        }
        set(client, legacy, None).await?;
        tracing::info!("moved profile field {legacy} to {}", field.write);
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    fn from(fields: Value) -> UserCard {
        card("@a:x", |f| fields.get(f).cloned())
    }

    #[test]
    fn server_profiles_are_tidied_and_put_in_memberships() {
        let long = "n".repeat(40);
        let p = ServerProfile { name: Some(format!("  {long} ")), bio: Some("  ".into()), ..Default::default() };
        let p = p.checked().unwrap();
        assert_eq!(p.name.as_deref().map(str::len), Some(NICKNAME_MAX));
        assert_eq!(p.bio, None);
        assert!(ServerProfile { avatar_url: Some("https://x/a.png".into()), ..Default::default() }.checked().is_err());
        assert!(ServerProfile { name: Some(" ".into()), ..Default::default() }.checked().unwrap().is_empty());

        let global = (Some("Sam".to_owned()), Some("mxc://x/sam".to_owned()));
        let mut content = json!({"membership": "join", "displayname": "Sam", "avatar_url": "mxc://x/sam"});
        let mut map = content.as_object().unwrap().clone();
        let p = ServerProfile {
            name: Some("Captain".into()),
            bio: Some("Here for raids".into()),
            label: Some("GM".into()),
            ..Default::default()
        };
        p.put(&mut map, &global);
        content = Value::Object(map.clone());
        assert_eq!(content["displayname"], "Captain");
        assert_eq!(content["avatar_url"], "mxc://x/sam");
        assert_eq!(ServerProfile::extras_of(&content).bio.as_deref(), Some("Here for raids"));
        assert_eq!(ServerProfile::extras_of(&content).label.as_deref(), Some("GM"));
        let long = ServerProfile { label: Some(format!(" {} ", "l".repeat(40))), ..Default::default() };
        assert_eq!(long.checked().unwrap().label.map(|l| l.len()), Some(LABEL_MAX));

        // Emptied, it goes back to the profile's name and drops the extras.
        ServerProfile::default().put(&mut map, &global);
        assert_eq!(Value::Object(map.clone()), json!({"membership": "join", "displayname": "Sam", "avatar_url": "mxc://x/sam"}));
        ServerProfile::default().put(&mut map, &(None, None));
        assert_eq!(Value::Object(map), json!({"membership": "join"}));
        assert!(ServerProfile::extras_of(&json!({SERVER_PROFILE: {"bio": 5, "banner_url": "http://x"}})).is_empty());
    }

    #[test]
    fn fields_are_read_and_tidied() {
        let c = from(json!({
            "displayname": " Ada ",
            "avatar_url": "mxc://x/a",
            "io.fsky.nyx.pronouns": [{ "language": "en", "summary": "she/her" }],
            "gay.fomx.biography": { "m.text": [{ "body": "<b>hi</b>", "mimetype": "text/html" }, { "body": "  hi  " }] },
            "chat.commet.profile_banner": "https://not-mxc",
            "com.miscord.accent_color": "#FF8800",
            "com.miscord.profile_theme": ["#112233", "#AABBCC"],
            "com.miscord.avatar_decoration": "aurora",
            "com.miscord.nameplate": " tide ",
            "com.miscord.profile_effect": "snowfall",
            "com.miscord.server_tag": { "server": "!hq:x", "text": "HQ", "badge": "star" },
            "org.matrix.msc4426.status": { "emoji": "🎮", "text": "raiding" },
            "eu.she-a.color": { "on_dark": "#FFD9F5", "on_light": "#400" },
            "m.tz": "Europe/Berlin",
        }));
        assert_eq!(c.display_name.as_deref(), Some("Ada"));
        assert_eq!(c.pronouns.as_deref(), Some("she/her"));
        assert_eq!(c.bio.as_deref(), Some("hi"));
        assert_eq!(c.banner_url, None, "only mxc banners");
        assert_eq!(c.accent_color.as_deref(), Some("#ff8800"));
        assert_eq!(c.theme_colors, ["#112233", "#aabbcc"]);
        assert_eq!(c.avatar_decoration.as_deref(), Some("aurora"));
        assert_eq!(c.nameplate.as_deref(), Some("tide"));
        assert_eq!(c.profile_effect.as_deref(), Some("snowfall"));
        let worn = c.server_tag.unwrap();
        assert_eq!((worn.server_id.as_str(), worn.tag.text.as_str()), ("!hq:x", "HQ"));
        assert_eq!(WornTag::from_json(&worn.to_json()).unwrap(), worn);
        assert_eq!(
            c.name_color,
            Some(NameColor {
                on_dark: Some("#ffd9f5".into()),
                on_light: Some("#440000".into())
            })
        );
        assert_eq!(
            c.status,
            Some(Status {
                emoji: "🎮".into(),
                text: "raiding".into(),
                expires_ts: None
            })
        );
        let offset = c.utc_offset_minutes.unwrap();
        assert!(offset == 60 || offset == 120, "Berlin is UTC+1 or +2, got {offset}");
    }

    #[test]
    fn stable_keys_win_once_the_proposals_land() {
        let c = from(json!({
            "m.pronouns": [{ "language": "en", "summary": "it/its" }, { "language": "en", "summary": "she/her" }],
            "io.fsky.nyx.pronouns": [{ "language": "en", "summary": "they/them" }],
            "m.biography": { "m.text": [{ "body": "stable" }] },
            "gay.fomx.biography": { "m.text": [{ "body": "unstable" }] },
            "m.banner_url": "mxc://x/stable",
            "chat.commet.profile_banner": "mxc://x/unstable",
            "m.status": { "emoji": "🌴", "text": "away" },
            "m.color_preference": { "on_dark": "#82f2a3" },
            "eu.she-a.color": { "on_dark": "#ffffff", "on_light": "#000000" },
        }));
        assert_eq!(c.pronouns.as_deref(), Some("it/its, she/her"));
        assert_eq!(c.bio.as_deref(), Some("stable"));
        assert_eq!(c.banner_url.as_deref(), Some("mxc://x/stable"));
        assert_eq!(c.status.map(|s| s.text).as_deref(), Some("away"));
        let name = c.name_color.unwrap();
        assert_eq!((name.on_dark.as_deref(), name.on_light), (Some("#82f2a3"), None));
    }

    #[test]
    fn older_miscords_profiles_still_read() {
        let c = from(json!({
            "com.miscord.pronouns": "she/her",
            "com.miscord.bio": "hi",
            "com.miscord.banner": "mxc://x/b",
        }));
        assert_eq!(c.pronouns.as_deref(), Some("she/her"));
        assert_eq!(c.bio.as_deref(), Some("hi"));
        assert_eq!(c.banner_url.as_deref(), Some("mxc://x/b"));
    }

    #[test]
    fn an_html_only_bio_shows_its_words() {
        let c = from(json!({
            "gay.fomx.biography": { "m.text": [{ "body": "hello<br/>a &amp; b<ul><li>cats</li></ul>", "mimetype": "text/html" }] },
        }));
        assert_eq!(c.bio.as_deref(), Some("hello\na & b\ncats"));
    }

    #[test]
    fn a_status_past_its_time_is_gone() {
        let status = |expires: u64| {
            from(json!({ "m.status": { "emoji": "🌴", "text": "away", "com.miscord.expires_ts": expires } })).status
        };
        let now = now_ms();
        assert_eq!(status(now - 1000), None);
        assert_eq!(status(now + 60_000).and_then(|s| s.expires_ts), Some(now + 60_000));
    }

    #[test]
    fn junk_is_ignored() {
        let c = from(json!({
            "com.miscord.accent_color": "orange",
            "com.miscord.profile_theme": ["#112233"],
            "com.miscord.avatar_decoration": "../../etc",
            "com.miscord.nameplate": "Big Plate",
            "com.miscord.server_tag": { "server": "not a room", "text": "HQ" },
            "org.matrix.msc4426.status": { "emoji": " ", "text": "" },
            "m.tz": "Mars/Olympus",
            "eu.she-a.color": { "on_dark": "pink", "on_light": "#12345" },
        }));
        assert_eq!((c.accent_color, c.status, c.utc_offset_minutes), (None, None, None));
        assert!(c.theme_colors.is_empty(), "a theme needs both colours");
        assert_eq!(c.avatar_decoration, None);
        assert_eq!(c.nameplate, None);
        assert_eq!(c.server_tag, None);
        assert_eq!(c.name_color, None);
    }
}
