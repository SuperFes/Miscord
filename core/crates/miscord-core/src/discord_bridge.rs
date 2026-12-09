//! Bringing a Discord server over, through the homeserver's Discord bridge
//! (Miscord's server in a box has one, `DISCORD=true`): its guide, found in
//! the client well-known as `com.miscord.discord_bridge`, stands in front of
//! mautrix-discord for us, and we prove who we are with an OpenID token. The
//! bridge takes a bot of the Discord server's own, never a person's account.
//!
//! Once brought over, the server is ours to run (the guide gives us the
//! bridge's power in it) and every channel is suggested, so joining the
//! server joins them.
//!
//! Everyone else's messages reach Discord through a webhook in each channel,
//! under their own name and face. The bridge sets one up only on its owner's
//! command, so [`set_up_relays`] sends it for us, in a room of its own with
//! the bridge's bot that's left once done, and [`catch_up_relays`] once a
//! session for channels made on Discord since.

use matrix_sdk::Client;
use serde_json::{Value, json};

use crate::session::{Error, Result};

/// A Discord bot, as Discord describes it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DiscordBot {
    pub id: String,
    pub name: String,
}

/// A Discord server the bridge's bot is in.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DiscordGuild {
    pub id: String,
    pub name: String,
    /// An mxc:// URI, or empty.
    pub icon: String,
    /// The server's space once brought over.
    pub space: Option<String>,
}

/// Where we stand with the bridge.
#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct DiscordBridgeStatus {
    /// It has our bot.
    pub signed_in: bool,
    /// And is connected to Discord with it.
    pub connected: bool,
    pub bot: Option<DiscordBot>,
    /// The link that adds the bot to a Discord server.
    pub invite_url: Option<String>,
    pub guilds: Vec<DiscordGuild>,
}

/// A bot token, checked with Discord.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DiscordTokenCheck {
    pub bot: DiscordBot,
    /// The bot's switches still off in the Developer Portal:
    /// `server_members`, `message_content`.
    pub missing: Vec<String>,
    pub invite_url: String,
}

/// The guide, if the homeserver has a Discord bridge.
pub async fn service_url(client: &Client) -> Option<String> {
    crate::calls::from_well_known(client, |json| json.get("com.miscord.discord_bridge")?["url"].as_str().map(str::to_owned))
        .await
}

async fn ask(client: &Client, action: &str, mut body: Value) -> Result<Value> {
    use matrix_sdk::ruma::api::client::account::request_openid_token;
    let url = service_url(client)
        .await
        .ok_or_else(|| Error::Invalid("Your server can't bring Discord servers over.".into()))?;
    let user = client.user_id().ok_or(Error::NotLoggedIn)?.to_owned();
    let openid = client.send(request_openid_token::v3::Request::new(user)).await?;
    body["openid_token"] = json!({
        "access_token": openid.access_token,
        "token_type": openid.token_type.to_string(),
        "matrix_server_name": openid.matrix_server_name,
        "expires_in": openid.expires_in.as_secs(),
    });
    // Bringing a big server over makes a room for each channel.
    let http = matrix_sdk::reqwest::Client::builder()
        .timeout(std::time::Duration::from_secs(600))
        .build()
        .map_err(|e| Error::Timeline(format!("Discord bridge: {e}")))?;
    let failed = |e: matrix_sdk::reqwest::Error| Error::Timeline(format!("Discord bridge: {e}"));
    let response = http
        .post(format!("{}/{action}", url.trim_end_matches('/')))
        .header("Content-Type", "application/json")
        .body(body.to_string())
        .send()
        .await
        .map_err(failed)?;
    let status = response.status();
    let json: Value = serde_json::from_slice(&response.bytes().await.map_err(failed)?).unwrap_or(Value::Null);
    if !status.is_success() {
        return Err(Error::Invalid(json["error"].as_str().map_or_else(|| status.to_string(), str::to_owned)));
    }
    Ok(json)
}

fn text(json: &Value, key: &str) -> String {
    json[key].as_str().unwrap_or_default().to_owned()
}

fn bot(json: &Value) -> Option<DiscordBot> {
    json["id"].as_str().map(|id| DiscordBot { id: id.to_owned(), name: text(json, "name") })
}

fn parse_status(json: &Value) -> DiscordBridgeStatus {
    DiscordBridgeStatus {
        signed_in: json["signed_in"].as_bool().unwrap_or(false),
        connected: json["connected"].as_bool().unwrap_or(false),
        bot: bot(&json["bot"]),
        invite_url: json["invite_url"].as_str().map(str::to_owned),
        guilds: json["guilds"]
            .as_array()
            .map(|guilds| {
                guilds
                    .iter()
                    .filter_map(|g| {
                        Some(DiscordGuild {
                            id: g["id"].as_str()?.to_owned(),
                            name: text(g, "name"),
                            icon: text(g, "icon"),
                            space: g["space"].as_str().map(str::to_owned),
                        })
                    })
                    .collect()
            })
            .unwrap_or_default(),
    }
}

/// Where we stand with the bridge.
pub async fn status(client: &Client) -> Result<DiscordBridgeStatus> {
    Ok(parse_status(&ask(client, "status", json!({})).await?))
}

/// Checks a bot token with Discord, without giving it to the bridge.
pub async fn check(client: &Client, token: &str) -> Result<DiscordTokenCheck> {
    let json = ask(client, "check", json!({ "token": token })).await?;
    let found = bot(&json["bot"]).ok_or_else(|| Error::Timeline("the Discord bridge answered oddly".into()))?;
    Ok(DiscordTokenCheck {
        bot: found,
        missing: json["missing"]
            .as_array()
            .map(|m| m.iter().filter_map(|v| v.as_str().map(str::to_owned)).collect())
            .unwrap_or_default(),
        invite_url: text(&json, "invite_url"),
    })
}

/// Gives the bridge our bot.
pub async fn sign_in(client: &Client, token: &str) -> Result<DiscordBridgeStatus> {
    Ok(parse_status(&ask(client, "sign_in", json!({ "token": token })).await?))
}

/// Takes our bot back from the bridge.
pub async fn sign_out(client: &Client) -> Result<DiscordBridgeStatus> {
    Ok(parse_status(&ask(client, "sign_out", json!({})).await?))
}

/// Brings a Discord server over: its space's room ID, which we're invited
/// to.
pub async fn bring_over(client: &Client, guild_id: &str) -> Result<String> {
    let json = ask(client, "bring_over", json!({ "guild_id": guild_id })).await?;
    json["space"].as_str().map(str::to_owned).ok_or_else(|| Error::Timeline("the Discord bridge answered oddly".into()))
}

/// A channel of a server we brought over.
#[derive(Debug, Clone, PartialEq, Eq)]
struct RelayChannel {
    room: String,
    relay: bool,
}

fn parse_relays(json: &Value) -> (Option<String>, Vec<RelayChannel>) {
    let channels = json["channels"]
        .as_array()
        .map(|channels| {
            channels
                .iter()
                .filter_map(|c| {
                    Some(RelayChannel { room: c["room"].as_str()?.to_owned(), relay: c["relay"].as_bool().unwrap_or(false) })
                })
                .collect()
        })
        .unwrap_or_default();
    (json["bridge_bot"].as_str().map(str::to_owned), channels)
}

async fn relays(client: &Client, space: &str) -> Result<(Option<String>, Vec<RelayChannel>)> {
    Ok(parse_relays(&ask(client, "relays", json!({ "space": space })).await?))
}

fn without_relay(channels: &[RelayChannel]) -> Vec<&str> {
    channels.iter().filter(|c| !c.relay).map(|c| c.room.as_str()).collect()
}

/// Catches up on the relays of every server we brought over, for channels
/// made on Discord since: once a session, quietly. Nothing to do (no
/// bridge, not signed in, nothing missing) costs a request or two.
pub async fn catch_up_relays(client: &Client) {
    if service_url(client).await.is_none() {
        return;
    }
    let Ok(status) = status(client).await else { return };
    for space in status.guilds.iter().filter_map(|g| g.space.as_deref()) {
        match set_up_relays(client, space).await {
            Ok(0) => {}
            Ok(left) => tracing::warn!(%space, left, "Discord channels still without a relay"),
            // Someone else's server, brought over with our bot: theirs to set up.
            Err(e) => tracing::debug!(%space, "catching up on Discord relays: {e}"),
        }
    }
}

/// Gives every channel of `space`, a server we brought over, its relay
/// webhook, so everyone's messages reach Discord and not only ours. Returns
/// how many channels are still without one.
pub async fn set_up_relays(client: &Client, space: &str) -> Result<usize> {
    use matrix_sdk::ruma::api::client::membership::joined_members;
    use matrix_sdk::ruma::api::client::room::create_room::v3::{Request, RoomPreset};
    use matrix_sdk::ruma::events::room::message::RoomMessageEventContent;
    use matrix_sdk::ruma::{OwnedUserId, RoomId};
    use std::time::{Duration, Instant};

    let (bot, channels) = relays(client, space).await?;
    let missing: Vec<String> = without_relay(&channels).into_iter().map(str::to_owned).collect();
    if missing.is_empty() {
        return Ok(0);
    }
    let bot: OwnedUserId = bot
        .and_then(|b| b.try_into().ok())
        .ok_or_else(|| Error::Timeline("the Discord bridge answered oddly".into()))?;

    // Unencrypted: it's only commands, and the bridge answers them at once.
    // Version 11, as the bridge's own rooms: it checks we're the room's
    // admin from its power levels, which since version 12 leave out its
    // creator.
    let mut request = Request::new();
    request.name = Some("Discord bridge setup".to_owned());
    request.preset = Some(RoomPreset::PrivateChat);
    request.room_version = Some(matrix_sdk::ruma::RoomVersionId::V11);
    request.invite = vec![bot.clone()];
    let room = client.create_room(request).await?;
    let room_id = room.room_id().to_owned();

    let done = async {
        let joined = Instant::now();
        loop {
            let members = client.send(joined_members::v3::Request::new(room_id.clone())).await?;
            if members.joined.contains_key(&bot) {
                break;
            }
            if joined.elapsed() > Duration::from_secs(30) {
                return Err(Error::Timeline("the Discord bridge's bot didn't answer".into()));
            }
            tokio::time::sleep(Duration::from_millis(500)).await;
        }
        for channel in &missing {
            if RoomId::parse(channel).is_err() {
                continue;
            }
            room.send(RoomMessageEventContent::text_plain(format!("!discord set-relay {channel} --create {WEBHOOK_NAME}")))
                .await?;
        }
        // Each is a call to Discord; Discord paces webhook creation.
        let deadline = Instant::now() + Duration::from_secs(20 + 2 * missing.len() as u64);
        loop {
            tokio::time::sleep(Duration::from_secs(2)).await;
            let (_, channels) = relays(client, space).await?;
            let left = without_relay(&channels).len();
            if left == 0 || Instant::now() > deadline {
                return Ok(left);
            }
        }
    }
    .await;
    let _ = room.leave().await;
    if let Some(room) = client.get_room(&room_id) {
        let _ = room.forget().await;
    }
    done
}

/// What each channel's webhook is called on Discord; messages through it
/// carry the sender's own name.
const WEBHOOK_NAME: &str = "Miscord";

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn status_parses() {
        let status = parse_status(&json!({
            "signed_in": true, "connected": true,
            "bot": {"id": "1", "name": "Mover", "avatar_url": ""},
            "invite_url": "https://discord.com/oauth2/authorize?client_id=1",
            "guilds": [
                {"id": "10", "name": "Den", "icon": "mxc://x/y", "space": "!s:x"},
                {"id": "11", "name": "Lair", "icon": "", "space": null},
                {"name": "no id"},
            ],
        }));
        assert!(status.signed_in && status.connected);
        assert_eq!(status.bot, Some(DiscordBot { id: "1".into(), name: "Mover".into() }));
        assert_eq!(status.guilds.len(), 2);
        assert_eq!(status.guilds[0].space.as_deref(), Some("!s:x"));
        assert_eq!(status.guilds[1].space, None);
    }

    #[test]
    fn relays_parse() {
        let (bot, channels) = parse_relays(&json!({
            "bridge_bot": "@discordbot:x",
            "channels": [
                {"room": "!a:x", "name": "general", "relay": true},
                {"room": "!b:x", "name": "news", "relay": false},
                {"name": "no room"},
            ],
        }));
        assert_eq!(bot.as_deref(), Some("@discordbot:x"));
        assert_eq!(without_relay(&channels), ["!b:x"]);
    }

    #[test]
    fn signed_out_status_parses() {
        let status = parse_status(&json!({"signed_in": false, "connected": false, "bot": null, "invite_url": null, "guilds": []}));
        assert_eq!(status, DiscordBridgeStatus::default());
    }
}
