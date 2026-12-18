//! Bots the homeserver offers for servers to add, Discord's "Add to
//! server": the list comes from its client well-known, as
//! `com.miscord.bots` with the URL of a JSON list (Miscord's server in a
//! box has one, with hookshot and the maubot bots its admin offers).
//! Adding a bot to channels raises it to the level it needs there and
//! invites it; bots on the box join by themselves. Removing it takes it
//! out and back down.
//!
//! A bot's level is set on its own, outside the server's roles, which
//! leave users they don't manage at the level they have (see
//! [`miscord_model::roles`]).

use matrix_sdk::ruma::events::room::member::MembershipState;
use matrix_sdk::ruma::events::room::power_levels::UserPowerLevel;
use matrix_sdk::ruma::{Int, OwnedUserId, UserId};
use matrix_sdk::{Client, Room};
use serde_json::Value;
use std::collections::HashSet;
use tracing::warn;

use crate::session::{Error, Result};

/// A bot the homeserver offers.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Bot {
    pub user_id: String,
    pub name: String,
    /// What it does, in a sentence or two.
    pub description: String,
    /// How to use it once it's in a channel: its commands, say.
    pub usage: String,
    /// The power level it needs in a channel: 50 to moderate, or to keep
    /// its own state (hookshot's webhooks), 0 to just chat.
    pub level: i64,
    /// Its avatar, from its profile.
    pub avatar_url: Option<String>,
    /// Where its API for apps is, if it has one: hookshot's widget API,
    /// for managing a channel's webhooks and feeds. A whole URL, or a path
    /// on the homeserver.
    pub api: Option<String>,
}

/// An offered bot, and the channels of a server it's in or invited to.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ServerBot {
    pub bot: Bot,
    pub channels: Vec<String>,
}

/// The highest level a bot may ask for: an admin's, never an owner's.
const MAX_LEVEL: i64 = 100;

/// Reads the list: `{"bots": [{"user_id", "name", "description", "usage",
/// "level"}]}`. Entries without a valid user ID are skipped.
pub fn parse(json: &Value) -> Vec<Bot> {
    let Some(bots) = json["bots"].as_array() else { return Vec::new() };
    bots.iter()
        .filter_map(|b| {
            let user_id = b["user_id"].as_str()?;
            UserId::parse(user_id).ok()?;
            let text = |key: &str| b[key].as_str().unwrap_or_default().trim().to_owned();
            let name = Some(text("name")).filter(|n| !n.is_empty()).unwrap_or_else(|| user_id.to_owned());
            Some(Bot {
                user_id: user_id.to_owned(),
                name,
                description: text("description"),
                usage: text("usage"),
                level: b["level"].as_i64().unwrap_or(0).clamp(0, MAX_LEVEL),
                avatar_url: None,
                api: Some(text("api")).filter(|a| !a.is_empty()),
            })
        })
        .collect()
}

/// The bots our homeserver offers; none when it offers none, or the list
/// can't be had.
pub async fn offered(client: &Client) -> Vec<Bot> {
    let Some(url) =
        crate::calls::from_well_known(client, |json| json.get("com.miscord.bots")?["url"].as_str().map(str::to_owned))
            .await
    else {
        return Vec::new();
    };
    let json = async {
        let response = crate::net::http().get(&url).send().await.ok()?;
        if !response.status().is_success() {
            return None;
        }
        serde_json::from_slice::<Value>(&response.bytes().await.ok()?).ok()
    }
    .await;
    let Some(json) = json else {
        warn!(%url, "couldn't read the server's bots");
        return Vec::new();
    };
    let mut bots = parse(&json);
    vouch_for(client, &bots).await;
    for bot in &mut bots {
        let Ok(user) = UserId::parse(&bot.user_id) else { continue };
        if let Ok(profile) = client.account().fetch_user_profile_of(&user).await {
            bot.avatar_url = profile.get("avatar_url").and_then(|v| v.as_str()).map(str::to_owned);
        }
    }
    bots
}

/// Bots our homeserver offers, by user ID: its own users, which it runs,
/// so their messages aren't flagged as from a device its owner hasn't
/// verified. A bot can't verify its device as a person does (hookshot's is
/// made by the homeserver for it), and the warning would only say that the
/// homeserver vouches for its own bot, which it does by listing it.
static VOUCHED: std::sync::LazyLock<std::sync::RwLock<HashSet<OwnedUserId>>> =
    std::sync::LazyLock::new(Default::default);

const VOUCHED_KEY: &[u8] = b"miscord.bots.vouched";

/// Whether our homeserver (or another account's) offers `user` as a bot of
/// its own.
pub fn vouched(user: &UserId) -> bool {
    VOUCHED.read().unwrap().contains(user)
}

/// The bots `client`'s homeserver offers of its own: on its server, as a
/// list on another can't vouch for someone else's users.
fn own(server: &matrix_sdk::ruma::ServerName, bots: &[Bot]) -> Vec<OwnedUserId> {
    bots.iter()
        .filter_map(|b| UserId::parse(&b.user_id).ok())
        .filter(|u| u.server_name() == server)
        .collect()
}

/// Takes `client`'s homeserver's bots as vouched for, in place of what it
/// listed before, and keeps them for the next start.
async fn vouch_for(client: &Client, bots: &[Bot]) {
    let Some(server) = client.user_id().map(|u| u.server_name().to_owned()) else { return };
    let own = own(&server, bots);
    {
        let mut vouched = VOUCHED.write().unwrap();
        vouched.retain(|u| u.server_name() != server);
        vouched.extend(own.iter().cloned());
    }
    let ids: Vec<&str> = own.iter().map(|u| u.as_str()).collect();
    if let Ok(bytes) = serde_json::to_vec(&ids)
        && let Err(e) = client.state_store().set_custom_value(VOUCHED_KEY, bytes).await
    {
        warn!("couldn't keep the server's bots: {e}");
    }
}

/// The bots `client`'s homeserver vouched for when last asked, from the
/// store, then asked again: messages shown before the list comes are
/// already right.
pub async fn load_vouched(client: &Client) {
    if let Ok(Some(bytes)) = client.state_store().get_custom_value(VOUCHED_KEY).await
        && let Ok(ids) = serde_json::from_slice::<Vec<String>>(&bytes)
    {
        let server = client.user_id().map(|u| u.server_name().to_owned());
        let mut vouched = VOUCHED.write().unwrap();
        vouched.extend(
            ids.iter().filter_map(|id| UserId::parse(id).ok()).filter(|u| Some(u.server_name()) == server.as_deref()),
        );
    }
    let client = client.clone();
    tokio::spawn(async move { offered(&client).await });
}

/// Whether `user` is in `room` or invited to it: from the store, asking
/// the homeserver when it doesn't know.
pub async fn in_or_invited(room: &Room, user: &UserId) -> bool {
    let member = match room.get_member_no_sync(user).await {
        Ok(Some(m)) => Some(m),
        _ => room.get_member(user).await.ok().flatten(),
    };
    member.is_some_and(|m| matches!(m.membership(), MembershipState::Join | MembershipState::Invite))
}

/// `user`'s level in `room`.
async fn level_of(room: &Room, user: &UserId) -> Result<Option<i64>> {
    let levels = room.power_levels().await.map_err(matrix_sdk::Error::from)?;
    Ok(match levels.for_user(user) {
        UserPowerLevel::Int(l) => Some(i64::from(l)),
        _ => None,
    })
}

/// Raises `bot` to `level` in `room` (never lowers it) and invites it.
pub async fn add(room: &Room, bot: &UserId, level: i64) -> Result<()> {
    if level > 0 && level_of(room, bot).await?.is_some_and(|l| l < level) {
        let level = Int::try_from(level).map_err(|_| Error::Invalid("that level".into()))?;
        room.update_power_levels(vec![(bot, level)]).await?;
    }
    if !in_or_invited(room, bot).await {
        room.invite_user_by_id(bot).await?;
    }
    Ok(())
}

/// Takes `bot` out of `room` and back to everyone's level.
pub async fn remove(room: &Room, bot: &UserId) -> Result<()> {
    if in_or_invited(room, bot).await {
        room.kick_user(bot, Some("Removed from the server's bots")).await?;
    }
    let levels = room.power_levels().await.map_err(matrix_sdk::Error::from)?;
    if levels.users.contains_key(bot) {
        room.update_power_levels(vec![(bot, levels.users_default)]).await?;
    }
    Ok(())
}

/// Does `job` for each room, carrying on past failures; an error naming
/// how many failed and the first reason, if any did.
pub async fn each<'a, F, Fut>(rooms: &'a [Room], job: F) -> Result<()>
where
    F: Fn(&'a Room) -> Fut,
    Fut: std::future::Future<Output = Result<()>>,
{
    let mut failed = Vec::new();
    for room in rooms {
        if let Err(e) = job(room).await {
            warn!(room = %room.room_id(), "bot: {e}");
            failed.push(format!("#{}: {e}", room.name().unwrap_or_else(|| room.room_id().to_string())));
        }
    }
    match failed.len() {
        0 => Ok(()),
        1 => Err(Error::Invalid(failed.remove(0))),
        n => Err(Error::Invalid(format!("{n} channels didn't take it; {}", failed[0]))),
    }
}

/// `user_id` as a user ID.
pub fn user(user_id: &str) -> Result<OwnedUserId> {
    Ok(OwnedUserId::try_from(user_id)?)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn only_our_servers_own_bots_are_vouched_for() {
        let bots = parse(&json!({"bots": [
            {"user_id": "@hookshot:miscord.me"},
            {"user_id": "@someone:matrix.org"},
        ]}));
        let server = matrix_sdk::ruma::ServerName::parse("miscord.me").unwrap();
        assert_eq!(own(&server, &bots), vec![UserId::parse("@hookshot:miscord.me").unwrap()]);
    }

    #[test]
    fn the_list_is_read_leniently() {
        let bots = parse(&json!({"bots": [
            {"user_id": "@hookshot:box.test", "name": "Hookshot", "description": "Webhooks", "usage": "!hookshot help", "level": 50},
            {"user_id": "@quiet:box.test"},
            {"user_id": "not a user", "name": "Broken"},
            {"user_id": "@greedy:box.test", "level": 9000},
        ]}));
        assert_eq!(bots.len(), 3);
        assert_eq!(bots[0].name, "Hookshot");
        assert_eq!(bots[0].level, 50);
        assert_eq!(bots[0].usage, "!hookshot help");
        assert_eq!(bots[1].name, "@quiet:box.test", "no name, its ID");
        assert_eq!(bots[1].level, 0);
        assert_eq!(bots[2].level, 100, "never above an admin");
        assert!(parse(&json!({})).is_empty());
    }
}
