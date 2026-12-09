//! Bringing a Discord server over, through the homeserver's Discord bridge
//! (Miscord's server in a box has one, `DISCORD=true`): its guide, found in
//! the client well-known as `com.miscord.discord_bridge`, stands in front of
//! mautrix-discord for us, and we prove who we are with an OpenID token. The
//! bridge takes a bot of the Discord server's own, never a person's account.
//!
//! Once brought over, the server is ours to run (the guide gives us the
//! bridge's power in it) and every channel is suggested, so joining the
//! server joins them.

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
    fn signed_out_status_parses() {
        let status = parse_status(&json!({"signed_in": false, "connected": false, "bot": null, "invite_url": null, "guilds": []}));
        assert_eq!(status, DiscordBridgeStatus::default());
    }
}
