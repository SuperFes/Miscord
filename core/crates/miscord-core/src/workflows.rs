//! A server's workflows, as Discord's: automations its admins make with no
//! code, run by the Workflows bot of Miscord's server in a box
//! (box/workflows). When someone joins, post this; every day or week at a
//! time, post that; a form in a channel whose answers are posted in
//! another. Kept in the server's own state, `com.miscord.workflows`, which
//! the bot reads; see box/workflows/workflows.py for the format.

use matrix_sdk::Room;
use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::session::{Error, Result};

pub const WORKFLOWS: &str = "com.miscord.workflows";

/// At most this many workflows a server.
const MOST: usize = 50;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Workflow {
    pub id: String,
    pub name: String,
    #[serde(default = "yes")]
    pub enabled: bool,
    pub when: When,
    pub then: Then,
}

fn yes() -> bool {
    true
}

/// What sets a workflow off.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "lowercase")]
pub enum When {
    /// Someone joins the server.
    Join,
    /// Every day, or every week on `weekday` (0 Monday to 6 Sunday), at
    /// `time` (`HH:MM`) in the IANA zone `tz`.
    Schedule {
        every: Every,
        #[serde(default)]
        weekday: u8,
        time: String,
        #[serde(default)]
        tz: String,
    },
    /// A form posted in `room`: `text`, and a `button` opening it, titled
    /// `title`, with up to five fields. Each answer sets the workflow off.
    Form {
        room: String,
        #[serde(default)]
        text: String,
        #[serde(default)]
        button: String,
        #[serde(default)]
        title: String,
        fields: Vec<FormField>,
    },
    /// Each message in another server's channel `room`, reposted, as
    /// Discord's "Follow": the bot joins it through `via`, and through its
    /// `server` first if only members may join; `source` names it.
    Follow {
        room: String,
        #[serde(default)]
        server: String,
        #[serde(default)]
        via: Vec<String>,
        #[serde(default)]
        source: String,
    },
    /// A game server's status, kept up to date in a card the bot posts
    /// (and pins, where it may) in the workflow's channel: up or down,
    /// players, map. `game` is `minecraft` (Java edition's status ping)
    /// or `source` (Steam's A2S, which Valve's games and most others on
    /// Steam answer); `address` is `host` or `host:port`, `name` what the
    /// card calls it.
    #[serde(rename = "gameserver")]
    GameServer {
        game: String,
        address: String,
        #[serde(default)]
        name: String,
    },
    /// A post each time a Twitch or YouTube channel goes live, with keys
    /// the server's admins gave the bot ([`crate::workflow_keys`]): never
    /// in here. `platform` is `twitch` or `youtube`; `channel` a Twitch
    /// login, or a YouTube `@handle` or `UC…` ID; `name` what the post
    /// calls them, theirs if empty.
    Live {
        platform: String,
        channel: String,
        #[serde(default)]
        name: String,
    },
}

/// Where live alerts can come from.
pub const PLATFORMS: [&str; 2] = ["twitch", "youtube"];

/// A channel as the bot asks for it (see box/workflows/livealerts.py): a
/// Twitch login, or a YouTube `@handle` or channel ID, also taken from the
/// channel's address; `None` if it isn't one.
pub fn live_channel(platform: &str, channel: &str) -> Option<String> {
    let mut channel = channel.trim().to_owned();
    if let Some((_, rest)) = channel.split_once("://") {
        let (host, path) = rest.split_once('/').unwrap_or((rest, ""));
        let parts: Vec<&str> = path.split(['/', '?', '#']).filter(|p| !p.is_empty()).collect();
        let host = host.to_ascii_lowercase();
        channel = match platform {
            "twitch" if matches!(host.as_str(), "twitch.tv" | "www.twitch.tv" | "m.twitch.tv") => parts.first()?.to_string(),
            "youtube" if matches!(host.as_str(), "youtube.com" | "www.youtube.com" | "m.youtube.com") => {
                if parts.first() == Some(&"channel") { parts.get(1)?.to_string() } else { parts.first()?.to_string() }
            }
            _ => return None,
        };
    }
    match platform {
        "twitch" => {
            let login = channel.to_ascii_lowercase();
            (!login.is_empty() && login.len() <= 25 && login.chars().all(|c| c.is_ascii_alphanumeric() || c == '_'))
                .then_some(login)
        }
        "youtube" => {
            let handle = channel.starts_with('@') && channel.len() > 1 && channel.len() <= 100 && !channel.contains(' ');
            let id = channel.starts_with("UC")
                && channel.len() == 24
                && channel.chars().all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_');
            (handle || id).then_some(channel)
        }
        _ => None,
    }
}

/// The games whose servers the bot can ask.
pub const GAMES: [&str; 2] = ["minecraft", "source"];

/// `host` or `host:port`, as typed: trimmed, without a scheme; `None` if
/// it isn't one.
pub fn server_address(address: &str) -> Option<String> {
    let address = address.trim();
    let address = address.strip_prefix("minecraft://").or_else(|| address.strip_prefix("steam://connect/")).unwrap_or(address);
    let address = address.trim_end_matches('/');
    let (host, port) = match address.rsplit_once(':') {
        Some((host, port)) if !host.contains(':') || host.ends_with(']') => (host, Some(port)),
        _ => (address, None),
    };
    let host_ok = !host.is_empty()
        && host.len() <= 253
        && host.chars().all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '-' | '[' | ']' | ':'));
    let port_ok = port.is_none_or(|p| p.parse::<u16>().is_ok_and(|p| p > 0));
    (host_ok && port_ok).then(|| address.to_owned())
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Every {
    Day,
    Week,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct FormField {
    pub id: String,
    pub label: String,
    /// `short` or `paragraph`.
    #[serde(default = "short")]
    pub style: String,
    #[serde(default = "yes")]
    pub required: bool,
}

fn short() -> String {
    "short".into()
}

/// What a workflow does: posts `text` in `room`, `{user}` being who joined
/// or answered, `{answers}` a form's answers.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "lowercase")]
pub enum Then {
    Post { room: String, text: String },
}

/// A server's workflows from its event's content; those Miscord can't read
/// (a newer kind) are left out.
pub fn from_content(content: &Value) -> Vec<Workflow> {
    content["workflows"]
        .as_array()
        .map(|all| {
            all.iter()
                .filter_map(|w| serde_json::from_value(w.clone()).ok())
                .collect()
        })
        .unwrap_or_default()
}

/// Whether `time` is `HH:MM` on a 24-hour clock.
fn is_time(time: &str) -> bool {
    let Some((h, m)) = time.split_once(':') else {
        return false;
    };
    matches!((h.parse::<u8>(), m.parse::<u8>()), (Ok(h), Ok(m)) if h < 24 && m < 60)
}

/// Checks `workflows` make sense, giving each a name and id it lacks.
pub fn tidy(mut workflows: Vec<Workflow>) -> Result<Vec<Workflow>> {
    if workflows.len() > MOST {
        return Err(Error::Invalid("A server can have 50 workflows at most.".into()));
    }
    let mut ids = std::collections::HashSet::new();
    for (i, w) in workflows.iter_mut().enumerate() {
        if w.id.trim().is_empty() || !ids.insert(w.id.clone()) {
            w.id = format!("w{}-{i}", crate::calls::now_ms());
            ids.insert(w.id.clone());
        }
        if w.name.trim().is_empty() {
            w.name = match w.when {
                When::Join => "Welcome",
                When::Schedule { .. } => "Scheduled post",
                When::Form { .. } => "Form",
                When::Follow { .. } => "Following",
                When::GameServer { .. } => "Game server",
                When::Live { .. } => "Live alert",
            }
            .to_owned();
        }
        let Then::Post { room, text } = &w.then;
        if room.is_empty() {
            return Err(Error::Invalid("Pick a channel for each workflow to post in.".into()));
        }
        // A follow's reposts say where they're from by themselves, a game
        // server's card says what it is, and a live alert has words of its
        // own unless it's given some.
        if text.trim().is_empty() && !matches!(w.when, When::Follow { .. } | When::GameServer { .. } | When::Live { .. }) {
            return Err(Error::Invalid("Write what each workflow posts.".into()));
        }
        match &mut w.when {
            When::Schedule { time, weekday, .. } => {
                if !is_time(time) {
                    return Err(Error::Invalid("A schedule's time is hours and minutes, 09:30.".into()));
                }
                *weekday %= 7;
            }
            When::Form { room, fields, .. } => {
                if room.is_empty() {
                    return Err(Error::Invalid("Pick a channel for each form.".into()));
                }
                fields.retain(|f| !f.label.trim().is_empty());
                if fields.is_empty() {
                    return Err(Error::Invalid("A form needs a field to fill in.".into()));
                }
                if fields.len() > 5 {
                    return Err(Error::Invalid("A form can have 5 fields at most.".into()));
                }
                for (j, f) in fields.iter_mut().enumerate() {
                    if f.id.trim().is_empty() {
                        f.id = format!("f{j}");
                    }
                    if f.style != "paragraph" {
                        f.style = short();
                    }
                }
            }
            When::Join => {}
            When::Follow { room, .. } => {
                if room.is_empty() {
                    return Err(Error::Invalid("Pick a channel to follow.".into()));
                }
            }
            When::GameServer { game, address, name } => {
                if !GAMES.contains(&game.as_str()) {
                    return Err(Error::Invalid("Pick which game the server is for.".into()));
                }
                *address = server_address(address).ok_or_else(|| {
                    Error::Invalid("A game server's address is its host, and its port if it isn't the usual one.".into())
                })?;
                *name = name.trim().to_owned();
            }
            When::Live { platform, channel, name } => {
                if !PLATFORMS.contains(&platform.as_str()) {
                    return Err(Error::Invalid("Pick Twitch or YouTube.".into()));
                }
                *channel = live_channel(platform, channel).ok_or_else(|| {
                    Error::Invalid(
                        "A channel is its Twitch name, or its YouTube @handle or channel ID, or its address.".into(),
                    )
                })?;
                *name = name.trim().to_owned();
            }
        }
    }
    Ok(workflows)
}

/// Keeps `server`'s workflows; what was kept, as the event's content.
pub async fn set(server: &Room, workflows: Vec<Workflow>) -> Result<Value> {
    let content = serde_json::json!({ "workflows": tidy(workflows)? });
    server.send_state_event_raw(WORKFLOWS, "", content.clone()).await?;
    Ok(content)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn a_live_alert_takes_a_channel_as_the_bot_does() {
        assert_eq!(live_channel("twitch", "https://www.twitch.tv/Kai_Plays/videos").as_deref(), Some("kai_plays"));
        assert_eq!(live_channel("twitch", " Kai ").as_deref(), Some("kai"));
        assert_eq!(live_channel("twitch", "no spaces"), None);
        assert_eq!(live_channel("twitch", "https://evil.example/kai"), None);
        assert_eq!(live_channel("youtube", "https://www.youtube.com/@sam").as_deref(), Some("@sam"));
        let id = format!("UC{}", "a".repeat(22));
        assert_eq!(live_channel("youtube", &format!("https://youtube.com/channel/{id}")), Some(id));
        assert_eq!(live_channel("youtube", "sam"), None);
        let live = |platform: &str, channel: &str| Workflow {
            id: String::new(),
            name: String::new(),
            enabled: true,
            when: When::Live { platform: platform.into(), channel: channel.into(), name: " Kai ".into() },
            then: Then::Post { room: "!streams".into(), text: String::new() },
        };
        let tidied = tidy(vec![live("twitch", "https://twitch.tv/Kai")]).unwrap();
        assert_eq!(tidied[0].name, "Live alert");
        assert_eq!(
            serde_json::to_value(&tidied[0].when).unwrap(),
            json!({"type": "live", "platform": "twitch", "channel": "kai", "name": "Kai"})
        );
        assert!(tidy(vec![live("kick", "kai")]).is_err());
        assert!(tidy(vec![live("youtube", "sam")]).is_err());
    }

    #[test]
    fn a_follow_needs_a_channel_but_no_text() {
        let follow = |room: &str| Workflow {
            id: String::new(),
            name: String::new(),
            enabled: true,
            when: When::Follow { room: room.into(), server: "!gn".into(), via: vec!["other.org".into()], source: "GN".into() },
            then: Then::Post { room: "!updates".into(), text: String::new() },
        };
        let tidied = tidy(vec![follow("!news")]).unwrap();
        assert_eq!(tidied[0].name, "Following");
        assert_eq!(
            serde_json::to_value(&tidied[0].when).unwrap(),
            json!({"type": "follow", "room": "!news", "server": "!gn", "via": ["other.org"], "source": "GN"})
        );
        assert!(tidy(vec![follow("")]).is_err());
    }

    #[test]
    fn read_as_the_bot_reads_them() {
        let content = json!({ "workflows": [
            { "id": "w1", "name": "Welcome", "when": { "type": "join" },
              "then": { "type": "post", "room": "!lobby", "text": "Hi {user}" } },
            { "id": "w2", "name": "Standup", "enabled": false,
              "when": { "type": "schedule", "every": "week", "weekday": 0, "time": "09:00", "tz": "Europe/Berlin" },
              "then": { "type": "post", "room": "!team", "text": "Go" } },
            { "id": "w3", "name": "Apply",
              "when": { "type": "form", "room": "!apply", "button": "Apply", "fields": [{ "id": "name", "label": "Name" }] },
              "then": { "type": "post", "room": "!mods", "text": "{answers}" } },
            { "id": "w4", "when": { "type": "something-new" }, "then": { "type": "post", "room": "!x", "text": "?" } }
        ]});
        let all = from_content(&content);
        assert_eq!(all.len(), 3, "one Miscord can't read is left out");
        assert!(all[0].enabled, "on unless said");
        assert!(!all[1].enabled);
        assert!(matches!(&all[2].when, When::Form { fields, .. } if fields[0].required && fields[0].style == "short"));
        // Written back as it was read.
        let written = serde_json::to_value(&all[1]).unwrap();
        assert_eq!(written["when"]["type"], "schedule");
        assert_eq!(written["when"]["every"], "week");
        assert_eq!(written["then"]["type"], "post");
    }

    #[test]
    fn tidied_before_theyre_kept() {
        let welcome = Workflow {
            id: String::new(),
            name: " ".into(),
            enabled: true,
            when: When::Join,
            then: Then::Post {
                room: "!lobby".into(),
                text: "Hi".into(),
            },
        };
        let kept = tidy(vec![welcome.clone(), welcome.clone()]).unwrap();
        assert_eq!(kept[0].name, "Welcome");
        assert!(!kept[0].id.is_empty());
        assert_ne!(kept[0].id, kept[1].id, "each its own id");

        let bad_time = Workflow {
            when: When::Schedule {
                every: Every::Day,
                weekday: 9,
                time: "9am".into(),
                tz: String::new(),
            },
            ..welcome.clone()
        };
        assert!(tidy(vec![bad_time]).is_err());
        let no_room = Workflow {
            then: Then::Post {
                room: String::new(),
                text: "Hi".into(),
            },
            ..welcome.clone()
        };
        assert!(tidy(vec![no_room]).is_err());
        let empty_form = Workflow {
            when: When::Form {
                room: "!apply".into(),
                text: String::new(),
                button: String::new(),
                title: String::new(),
                fields: vec![FormField {
                    id: String::new(),
                    label: " ".into(),
                    style: "short".into(),
                    required: true,
                }],
            },
            ..welcome
        };
        assert!(tidy(vec![empty_form]).is_err(), "a field needs a label");
    }

    #[test]
    fn a_game_server_needs_a_game_and_an_address() {
        let server = |game: &str, address: &str| Workflow {
            id: String::new(),
            name: String::new(),
            enabled: true,
            when: When::GameServer { game: game.into(), address: address.into(), name: " Survival ".into() },
            then: Then::Post { room: "!status".into(), text: String::new() },
        };
        let tidied = tidy(vec![server("minecraft", " mc.example.org ")]).unwrap();
        assert_eq!(tidied[0].name, "Game server");
        assert_eq!(
            tidied[0].when,
            When::GameServer { game: "minecraft".into(), address: "mc.example.org".into(), name: "Survival".into() },
            "no text needed, the address and name tidied"
        );
        assert!(tidy(vec![server("source", "203.0.113.5:27015")]).is_ok());
        assert!(tidy(vec![server("doom", "x.org")]).is_err(), "a game we can't ask");
        assert!(tidy(vec![server("minecraft", "")]).is_err());
        assert!(tidy(vec![server("minecraft", "x.org:99999")]).is_err(), "no such port");
        assert!(tidy(vec![server("minecraft", "x.org/admin?y")]).is_err());
        assert_eq!(server_address("steam://connect/203.0.113.5:27015").as_deref(), Some("203.0.113.5:27015"));
        assert_eq!(server_address("[2001:db8::1]:25565").as_deref(), Some("[2001:db8::1]:25565"));
        let json = serde_json::to_value(&tidied[0].when).unwrap();
        assert_eq!(json["type"], "gameserver");
    }
}
