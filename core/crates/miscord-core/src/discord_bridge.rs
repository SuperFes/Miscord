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
//! the bridge's bot that's left once done, and [`catch_up`] once a
//! session for channels made on Discord since.
//!
//! The guide writes the server's roles (and changes them as people claim
//! their Discord selves) marked as from the bridge, and the owner's Miscord
//! writes them into every channel's power levels: as they come in, and
//! again in [`catch_up`].
//!
//! People move with a link of their own, from the bot's `/miscord` in
//! Discord or a DM: [`join_info`] reads one (before signing in, to know the
//! server and their invite code), [`claim`] makes their Discord self theirs.
//! The owner follows along with [`moved`], tells Discord with [`announce`],
//! sends everyone their link with [`send_links`] and closes Discord's side
//! with [`set_read_only`]. Once someone has claimed theirs, [`moved_people`]
//! says who each Discord person is here now, so their old messages can.

use std::collections::HashMap;
use std::sync::{Arc, LazyLock, Mutex};
use std::time::{Duration, Instant};

use matrix_sdk::Client;
use matrix_sdk::ruma::{OwnedRoomId, RoomId, UserId};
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
    let http = crate::net::builder()
        .timeout(std::time::Duration::from_secs(600))
        .read_timeout(std::time::Duration::from_secs(600))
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

/// Catches up on every server we brought over, once a session, quietly:
/// relays for channels made on Discord since, and the roles written into
/// every channel's power levels. Nothing to do (no bridge, not signed in,
/// nothing missing) costs a request or two.
pub async fn catch_up(client: &Client) {
    if service_url(client).await.is_none() {
        return;
    }
    let Ok(status) = status(client).await else { return };
    for space in status.guilds.iter().filter_map(|g| g.space.as_deref()) {
        if let Some(server) = matrix_sdk::ruma::RoomId::parse(space).ok().and_then(|id| client.get_room(&id)) {
            match crate::roles::fetch(client, server.room_id()).await {
                Ok(config) if !config.roles.is_empty() => crate::roles::apply_brought(server, config).await,
                Ok(_) => {}
                Err(e) => tracing::debug!(%space, "couldn't fetch a Discord server's roles: {e}"),
            }
        }
        match set_up_relays(client, space).await {
            Ok(0) => {}
            Ok(left) => tracing::warn!(%space, left, "Discord channels still without a relay"),
            // Someone else's server, brought over with our bot: theirs to set up.
            Err(e) => tracing::debug!(%space, "catching up on Discord relays: {e}"),
        }
    }
}

/// Setting up a server's relays, one run at a time for each: two at once
/// (opening it as the catch-up at start runs) would each send the bridge its
/// commands, and could make a webhook twice.
type Runs = std::collections::HashMap<String, std::sync::Arc<tokio::sync::Mutex<()>>>;
static SETTING_UP: std::sync::LazyLock<std::sync::Mutex<Runs>> = std::sync::LazyLock::new(Default::default);

/// Gives every channel of `space`, a server we brought over, its relay
/// webhook, so everyone's messages reach Discord and not only ours. Returns
/// how many channels are still without one. A run already going for it is
/// waited for, and this one then does only what's left.
pub async fn set_up_relays(client: &Client, space: &str) -> Result<usize> {
    let one = SETTING_UP.lock().unwrap().entry(space.to_owned()).or_default().clone();
    let _one = one.lock().await;
    set_up_relays_now(client, space).await
}

async fn set_up_relays_now(client: &Client, space: &str) -> Result<usize> {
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
    // Left, not forgotten: the SDK's forget drops the room's event cache
    // but keeps its state, so the leave arriving in the next sync can't
    // make the cache again and every sync after fails ("CacheStateAlreadyExists")
    // until Miscord restarts.
    let _ = room.leave().await;
    done
}

/// What each channel's webhook is called on Discord; messages through it
/// carry the sender's own name.
const WEBHOOK_NAME: &str = "Miscord";

/// How many of a server's Discord people have moved, for its owner.
#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct DiscordMoved {
    /// Discord's people in the server, bots left out.
    pub members: u32,
    /// How many have their own link.
    pub invited: u32,
    /// How many have claimed theirs.
    pub moved: u32,
    /// Who has moved, newest first: their Discord name and who they are here.
    pub people: Vec<(String, String)>,
    /// Discord's side is read only.
    pub read_only: bool,
    /// `/miscord` reaches the guide (Discord took its address).
    pub commands: bool,
}

fn number(json: &Value, key: &str) -> u32 {
    json[key].as_u64().unwrap_or(0).min(u64::from(u32::MAX)) as u32
}

fn parse_moved(json: &Value) -> DiscordMoved {
    DiscordMoved {
        members: number(json, "members"),
        invited: number(json, "invited"),
        moved: number(json, "moved"),
        people: json["people"]
            .as_array()
            .map(|people| people.iter().filter_map(|p| Some((text(p, "name"), p["user_id"].as_str()?.to_owned()))).collect())
            .unwrap_or_default(),
        read_only: json["read_only"].as_bool().unwrap_or(false),
        commands: json["commands"].as_bool().unwrap_or(false),
    }
}

/// How many of `space`'s Discord people have moved.
pub async fn moved(client: &Client, space: &str) -> Result<DiscordMoved> {
    Ok(parse_moved(&ask(client, "moved", json!({ "space": space })).await?))
}

/// Tells the Discord server it's moving, in its system channel: with
/// `/miscord` when Discord can reach the guide, else that links come by DM.
pub async fn announce(client: &Client, space: &str) -> Result<DiscordMoved> {
    Ok(parse_moved(&ask(client, "announce", json!({ "space": space })).await?))
}

/// Sends everyone on Discord who hasn't moved their own link by DM, a
/// second apart: how many it's sending.
pub async fn send_links(client: &Client, space: &str) -> Result<u32> {
    Ok(number(&ask(client, "send_links", json!({ "space": space })).await?, "sending"))
}

/// Makes the Discord server read only (only the bot and our webhooks still
/// post there), or opens it again as it was.
pub async fn set_read_only(client: &Client, space: &str, on: bool) -> Result<DiscordMoved> {
    Ok(parse_moved(&ask(client, "read_only", json!({ "space": space, "on": on })).await?))
}

/// A Discord person's own link to a server here: the guide's address and
/// their code, from `https://matrix.example.org/discord/join/CODE`.
pub fn parse_join_link(link: &str) -> Option<(String, String)> {
    let link = link.trim();
    let url = matrix_sdk::reqwest::Url::parse(link).ok()?;
    if !matches!(url.scheme(), "https" | "http") {
        return None;
    }
    let path = url.path().trim_end_matches('/');
    let (base, code) = path.rsplit_once("/join/")?;
    let code = code.strip_suffix(".json").unwrap_or(code);
    if code.is_empty() || code.contains('/') || !base.ends_with("/discord") {
        return None;
    }
    let mut origin = url.clone();
    origin.set_path(base);
    origin.set_query(None);
    origin.set_fragment(None);
    Some((origin.to_string(), code.to_owned()))
}

/// What a Discord person's link says, read before they've signed in.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DiscordJoinInfo {
    /// The code to claim once signed in.
    pub code: String,
    /// The homeserver to sign up on.
    pub server: String,
    /// The Discord server they're joining.
    pub guild: String,
    /// Their name on Discord.
    pub name: String,
    pub avatar_url: String,
    /// Their invite code for signing up, when the server hands them out.
    pub registration_token: Option<String>,
    /// Someone has used the link already.
    pub claimed: bool,
}

fn parse_join_info(code: &str, json: &Value) -> Option<DiscordJoinInfo> {
    Some(DiscordJoinInfo {
        code: code.to_owned(),
        server: json["server"].as_str()?.to_owned(),
        guild: text(json, "guild"),
        name: text(json, "name"),
        avatar_url: text(json, "avatar_url"),
        registration_token: json["registration_token"].as_str().filter(|t| !t.is_empty()).map(str::to_owned),
        claimed: json["claimed"].as_bool().unwrap_or(false),
    })
}

/// Reads a Discord person's link; None when `link` isn't one.
pub async fn join_info(link: &str) -> Result<Option<DiscordJoinInfo>> {
    let Some((base, code)) = parse_join_link(link) else { return Ok(None) };
    let failed = |e: matrix_sdk::reqwest::Error| Error::Timeline(format!("Discord link: {e}"));
    let response = crate::net::builder()
        .timeout(std::time::Duration::from_secs(30))
        .build()
        .map_err(failed)?
        .get(format!("{base}/join/{code}.json"))
        .send()
        .await
        .map_err(failed)?;
    let status = response.status();
    let json: Value = serde_json::from_slice(&response.bytes().await.map_err(failed)?).unwrap_or(Value::Null);
    if !status.is_success() {
        return Err(Error::Invalid(json["error"].as_str().map_or_else(|| status.to_string(), str::to_owned)));
    }
    parse_join_info(&code, &json).map(Some).ok_or_else(|| Error::Timeline("the Discord link answered oddly".into()))
}

/// Claims a Discord person's link (its code) for us: their roles become
/// ours and we're invited to the server, whose space ID and name it gives.
pub async fn claim(client: &Client, code: &str) -> Result<(String, String)> {
    let json = ask(client, "claim", json!({ "code": code })).await?;
    let space = json["space"].as_str().ok_or_else(|| Error::Timeline("the Discord bridge answered oddly".into()))?;
    Ok((space.to_owned(), text(&json, "guild")))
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
    fn join_links() {
        assert_eq!(
            parse_join_link(" https://matrix.example.org:8443/discord/join/AbC-12_x?utm=1 "),
            Some(("https://matrix.example.org:8443/discord".into(), "AbC-12_x".into()))
        );
        assert_eq!(
            parse_join_link("https://matrix.example.org/discord/join/c.json").map(|l| l.1),
            Some("c".into())
        );
        for not in ["https://matrix.example.org/discord/join/", "https://x.org/join/c", "matrix:r/x:y", "#den:example.org"] {
            assert_eq!(parse_join_link(not), None, "{not}");
        }
    }

    #[test]
    fn moved_and_join_info_parse() {
        let moved = parse_moved(&json!({
            "members": 40, "invited": 20, "moved": 2, "read_only": true, "commands": false,
            "people": [{"name": "Mira", "user_id": "@mira:x"}, {"name": "no id"}],
        }));
        assert_eq!((moved.members, moved.invited, moved.moved, moved.read_only), (40, 20, 2, true));
        assert_eq!(moved.people, [("Mira".to_owned(), "@mira:x".to_owned())]);
        let info = parse_join_info("c", &json!({
            "server": "example.org", "guild": "Den", "name": "Mira", "avatar_url": "",
            "registration_token": "tok", "claimed": false,
        }))
        .unwrap();
        assert_eq!((info.server.as_str(), info.registration_token.as_deref()), ("example.org", Some("tok")));
        assert_eq!(parse_join_info("c", &json!({"registration_token": ""})), None);
    }

    #[test]
    fn signed_out_status_parses() {
        let status = parse_status(&json!({"signed_in": false, "connected": false, "bot": null, "invite_url": null, "guilds": []}));
        assert_eq!(status, DiscordBridgeStatus::default());
    }
}

/// The guide's link from a Discord person's ghost to who claimed it, in the
/// server, keyed by their Discord ID (`ghost`, `user_id`).
pub const GHOST_LINK: &str = "com.miscord.discord.member";

/// How long a server's moves are kept before asking again; claims are rare.
const MOVES_FRESH: Duration = Duration::from_secs(10 * 60);
/// After a failed fetch, how long before trying again.
const MOVES_RETRY: Duration = Duration::from_secs(60);

type Moves = Arc<HashMap<String, String>>;

static MOVES: LazyLock<Mutex<HashMap<OwnedRoomId, (Instant, Moves)>>> = LazyLock::new(Default::default);

/// Whether `user_id` is a Discord person speaking through the bridge
/// (`@discord_<their Discord ID>:server`).
pub fn is_ghost(user_id: &str) -> bool {
    discord_id_of(user_id).is_some()
}

fn discord_id_of(user_id: &str) -> Option<&str> {
    let id = user_id.strip_prefix("@discord_")?.split_once(':')?.0;
    (!id.is_empty() && id.bytes().all(|b| b.is_ascii_digit())).then_some(id)
}

/// Who a link says the ghost became: only a link kept under the ghost's own
/// Discord ID counts, naming that ghost and a user on any server.
fn moved_from(state_key: &str, content: &Value) -> Option<(String, String)> {
    let ghost = content.get("ghost")?.as_str()?;
    let user = content.get("user_id")?.as_str()?;
    (discord_id_of(ghost) == Some(state_key) && UserId::parse(user).is_ok() && !is_ghost(user))
        .then(|| (ghost.to_owned(), user.to_owned()))
}

/// The Discord people in `space` who have claimed their ghost, as ghost to
/// who they are here now. Sliding sync doesn't bring this state, so it's
/// fetched from the homeserver and kept for a while.
pub async fn moved_people(client: &Client, space: &RoomId) -> Moves {
    if let Some((at, moves)) = MOVES.lock().unwrap().get(space)
        && at.elapsed() < MOVES_FRESH
    {
        return moves.clone();
    }
    let (moves, keep) = match fetch_moves(client, space).await {
        Ok(moves) => (Arc::new(moves), MOVES_FRESH),
        Err(e) => {
            tracing::debug!("Discord moves in {space}: {e}");
            (Moves::default(), MOVES_RETRY)
        }
    };
    // Kept as if fetched earlier, so a failure is asked again sooner.
    let at = Instant::now().checked_sub(MOVES_FRESH - keep).unwrap_or_else(Instant::now);
    MOVES.lock().unwrap().insert(space.to_owned(), (at, moves.clone()));
    moves
}

/// Who `user_id` is here now, when they're a Discord person in `space` who
/// has moved.
pub async fn now_known_as(client: &Client, space: &RoomId, user_id: &str) -> Option<String> {
    if !is_ghost(user_id) {
        return None;
    }
    moved_people(client, space).await.get(user_id).cloned()
}

async fn fetch_moves(client: &Client, space: &RoomId) -> Result<HashMap<String, String>> {
    use matrix_sdk::ruma::api::client::state::get_state_events;
    let response = client.send(get_state_events::v3::Request::new(space.to_owned())).await?;
    Ok(response
        .room_state
        .iter()
        .filter_map(|raw| {
            let event: Value = raw.deserialize_as_unchecked().ok()?;
            if event.get("type")?.as_str()? != GHOST_LINK {
                return None;
            }
            moved_from(event.get("state_key")?.as_str()?, event.get("content")?)
        })
        .collect())
}

#[cfg(test)]
mod moved_tests {
    use super::*;

    #[test]
    fn a_ghost_is_only_the_bridges_discord_people() {
        assert!(is_ghost("@discord_123456:miscord.me"));
        assert!(!is_ghost("@discord_bot:miscord.me"));
        assert!(!is_ghost("@discord_:miscord.me"));
        assert!(!is_ghost("@aaron:miscord.me"));
    }

    #[test]
    fn a_link_counts_only_under_its_ghosts_own_id() {
        let link = json!({"ghost": "@discord_42:miscord.me", "user_id": "@ann:miscord.me"});
        assert_eq!(
            moved_from("42", &link),
            Some(("@discord_42:miscord.me".to_owned(), "@ann:miscord.me".to_owned()))
        );
        // Kept under someone else's ID: a claim on another person's past.
        assert_eq!(moved_from("43", &link), None);
        assert_eq!(moved_from("42", &json!({"ghost": "@discord_42:miscord.me", "user_id": "not a user"})), None);
        assert_eq!(moved_from("42", &json!({"ghost": "@discord_42:miscord.me", "user_id": "@discord_7:miscord.me"})), None);
        assert_eq!(moved_from("42", &json!({"user_id": "@ann:miscord.me"})), None);
    }
}
