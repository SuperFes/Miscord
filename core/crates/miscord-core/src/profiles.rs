//! Profile cards: the standard name and avatar plus the extended profile
//! fields of Matrix 1.16 (MSC4133).
//!
//! Pronouns, bio, banner, accent colour and the free extras (a profile theme's
//! two colours, an avatar decoration) have no spec'd names yet, so they live
//! under `com.miscord.*`; other clients ignore them. Status uses
//! MSC4426's field, which Element writes too, and local time comes from the
//! spec's `m.tz`.

use matrix_sdk::Client;
use matrix_sdk::ruma::api::client::profile::{ProfileFieldName, ProfileFieldValue};
use matrix_sdk::ruma::{OwnedMxcUri, UserId};
use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::session::{Error, Result};

pub const PRONOUNS: &str = "com.miscord.pronouns";
pub const BIO: &str = "com.miscord.bio";
pub const BANNER: &str = "com.miscord.banner";
pub const ACCENT: &str = "com.miscord.accent_color";
/// `["#primary", "#accent"]`: the card's gradient, top to bottom.
pub const THEME: &str = "com.miscord.profile_theme";
/// The id of a decoration from Miscord's built-in set.
pub const DECORATION: &str = "com.miscord.avatar_decoration";
pub const STATUS: &str = "org.matrix.msc4426.status";
pub const TIME_ZONE: &str = "m.tz";
/// MSC4247's pronouns, read when ours aren't set.
const NYX_PRONOUNS: &str = "io.fsky.nyx.pronouns";

/// Longest bio we send, in characters; Discord's is 190.
pub const BIO_MAX: usize = 400;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Status {
    pub emoji: String,
    pub text: String,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize)]
pub struct UserCard {
    pub user_id: String,
    pub display_name: Option<String>,
    pub avatar_url: Option<String>,
    pub pronouns: Option<String>,
    pub bio: Option<String>,
    pub banner_url: Option<String>,
    /// `#rrggbb`.
    pub accent_color: Option<String>,
    /// A profile theme's two colours, `#rrggbb`, top then bottom; empty for none.
    pub theme_colors: Vec<String>,
    /// A built-in avatar decoration's id.
    pub avatar_decoration: Option<String>,
    pub status: Option<Status>,
    /// IANA name, such as `Europe/Berlin`.
    pub time_zone: Option<String>,
    /// The time zone's current offset from UTC, for showing their local time.
    pub utc_offset_minutes: Option<i32>,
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

/// Exactly two `#rrggbb` colours, or none.
fn theme(value: Option<&Value>) -> Vec<String> {
    let colors: Vec<String> = value
        .and_then(Value::as_array)
        .map(|a| a.iter().filter_map(Value::as_str).filter_map(color).collect())
        .unwrap_or_default();
    if colors.len() == 2 { colors } else { Vec::new() }
}

/// A decoration id: a short run of lowercase letters, digits and dashes.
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

/// Builds a card from a profile's fields, keyed by field name.
pub fn card(user_id: &str, get: impl Fn(&str) -> Option<Value>) -> UserCard {
    let pronouns = text(get(PRONOUNS).as_ref()).or_else(|| {
        // MSC4247: [{"language": "en", "summary": "she/her"}, ...]
        get(NYX_PRONOUNS)?
            .as_array()?
            .iter()
            .find_map(|p| text(p.get("summary")))
    });
    let status = get(STATUS)
        .and_then(|v| serde_json::from_value::<Status>(v).ok())
        .map(|s| Status {
            emoji: s.emoji.trim().to_owned(),
            text: s.text.trim().to_owned(),
        })
        .filter(|s| !s.emoji.is_empty() || !s.text.is_empty());
    let time_zone = text(get(TIME_ZONE).as_ref());
    UserCard {
        user_id: user_id.to_owned(),
        display_name: text(get("displayname").as_ref()),
        avatar_url: mxc(get("avatar_url").as_ref()),
        pronouns,
        bio: text(get(BIO).as_ref()),
        banner_url: mxc(get(BANNER).as_ref()),
        accent_color: get(ACCENT).as_ref().and_then(Value::as_str).and_then(color),
        theme_colors: theme(get(THEME).as_ref()),
        avatar_decoration: get(DECORATION).as_ref().and_then(Value::as_str).and_then(decoration_id),
        status,
        utc_offset_minutes: time_zone.as_deref().and_then(utc_offset_minutes),
        time_zone,
    }
}

/// Someone's whole profile, as the server has it.
pub async fn fetch(client: &Client, user_id: &UserId) -> Result<UserCard> {
    let profile = client.account().fetch_user_profile_of(user_id).await?;
    Ok(card(user_id.as_str(), |field| profile.get(field).cloned()))
}

/// Whether the server lets us set our own extended fields.
pub async fn can_edit_extras(client: &Client) -> bool {
    match client.homeserver_capabilities().extended_profile_fields().await {
        Ok(cap) => cap.can_set_field(&ProfileFieldName::from(BIO)),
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
    Status(Option<Status>),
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

fn trimmed(value: Option<String>) -> Option<String> {
    value.map(|v| v.trim().to_owned()).filter(|v| !v.is_empty())
}

pub async fn edit(client: &Client, edit: ProfileEdit) -> Result<()> {
    match edit {
        ProfileEdit::DisplayName(name) => {
            client.account().set_display_name(trimmed(name).as_deref()).await?;
            Ok(())
        }
        ProfileEdit::Pronouns(p) => set(client, PRONOUNS, trimmed(p).map(Value::String)).await,
        ProfileEdit::Bio(bio) => {
            let bio = trimmed(bio).map(|b| b.chars().take(BIO_MAX).collect::<String>());
            set(client, BIO, bio.map(Value::String)).await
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
        ProfileEdit::Status(status) => {
            let status = status
                .map(|s| Status {
                    emoji: s.emoji.trim().to_owned(),
                    text: s.text.trim().to_owned(),
                })
                .filter(|s| !s.emoji.is_empty() || !s.text.is_empty());
            let value = status
                .map(serde_json::to_value)
                .transpose()
                .map_err(|e| Error::Profile(e.to_string()))?;
            set(client, STATUS, value).await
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
        ProfileImage::Banner => set(client, BANNER, url.map(|u| Value::String(u.to_string()))).await?,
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
    fn fields_are_read_and_tidied() {
        let c = from(json!({
            "displayname": " Ada ",
            "avatar_url": "mxc://x/a",
            "com.miscord.pronouns": "she/her",
            "com.miscord.bio": "  hi  ",
            "com.miscord.banner": "https://not-mxc",
            "com.miscord.accent_color": "#FF8800",
            "com.miscord.profile_theme": ["#112233", "#AABBCC"],
            "com.miscord.avatar_decoration": "aurora",
            "org.matrix.msc4426.status": { "emoji": "🎮", "text": "raiding" },
            "m.tz": "Europe/Berlin",
        }));
        assert_eq!(c.display_name.as_deref(), Some("Ada"));
        assert_eq!(c.pronouns.as_deref(), Some("she/her"));
        assert_eq!(c.bio.as_deref(), Some("hi"));
        assert_eq!(c.banner_url, None, "only mxc banners");
        assert_eq!(c.accent_color.as_deref(), Some("#ff8800"));
        assert_eq!(c.theme_colors, ["#112233", "#aabbcc"]);
        assert_eq!(c.avatar_decoration.as_deref(), Some("aurora"));
        assert_eq!(
            c.status,
            Some(Status {
                emoji: "🎮".into(),
                text: "raiding".into()
            })
        );
        let offset = c.utc_offset_minutes.unwrap();
        assert!(offset == 60 || offset == 120, "Berlin is UTC+1 or +2, got {offset}");
    }

    #[test]
    fn other_clients_pronouns_fill_in() {
        let c = from(json!({ "io.fsky.nyx.pronouns": [{ "language": "en", "summary": "they/them" }] }));
        assert_eq!(c.pronouns.as_deref(), Some("they/them"));
    }

    #[test]
    fn junk_is_ignored() {
        let c = from(json!({
            "com.miscord.accent_color": "orange",
            "com.miscord.profile_theme": ["#112233"],
            "com.miscord.avatar_decoration": "../../etc",
            "org.matrix.msc4426.status": { "emoji": " ", "text": "" },
            "m.tz": "Mars/Olympus",
        }));
        assert_eq!((c.accent_color, c.status, c.utc_offset_minutes), (None, None, None));
        assert!(c.theme_colors.is_empty(), "a theme needs both colours");
        assert_eq!(c.avatar_decoration, None);
    }
}
