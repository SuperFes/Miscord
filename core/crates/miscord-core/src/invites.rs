//! Invite links, as Discord's: a link to a server that lets anyone in, and
//! lets someone without an account sign up on its homeserver with it. Made
//! by the homeserver's invite-link service (Miscord's server in a box has
//! one, `INVITE_LINKS=true`), found in its client well-known as
//! `com.miscord.invites`; links look like `https://matrix.example.org/invite/CODE`.
//!
//! The service's bot ("Invite links") has to be in a server to make links
//! for it: it checks who may invite, and invites whoever uses a link to a
//! server not open to all. The first time, the service says so, and we
//! invite the bot (and give it the power to invite, when we may) before
//! asking again.
//!
//! Using a link is asked of the link's own service, wherever it is: someone
//! on another homeserver can use a link to a server here.

use matrix_sdk::Client;
use matrix_sdk::ruma::{OwnedUserId, RoomId, UserId};
use serde_json::{Value, json};

use crate::session::{Error, Result};

/// An invite link to a server.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct InviteLink {
    pub code: String,
    pub url: String,
    pub space: String,
    /// Who made it.
    pub creator: String,
    /// Milliseconds since the epoch.
    pub created_ms: u64,
    pub uses: u32,
    /// 0: no limit.
    pub max_uses: u32,
    /// Milliseconds since the epoch; None: never.
    pub expires_at_ms: Option<u64>,
    /// Someone without an account can sign up with it.
    pub signs_up: bool,
}

/// What a link says, read before signing in.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct InviteInfo {
    pub code: String,
    /// The link itself, for using it once signed in.
    pub link: String,
    /// The homeserver it's on, to sign up on.
    pub server: String,
    pub space: String,
    pub name: String,
    pub topic: String,
    pub members: u32,
    pub inviter_name: String,
    /// An https:// picture, or None.
    pub icon_url: Option<String>,
    /// The invite code for signing up, when the link has one.
    pub registration_token: Option<String>,
    pub expires_at_ms: Option<u64>,
}

/// The invite-link service, if the homeserver has one.
pub async fn service_url(client: &Client) -> Option<String> {
    crate::calls::from_well_known(client, |json| json.get("com.miscord.invites")?["url"].as_str().map(str::to_owned))
        .await
}

/// An invite link's service (`https://host/invites`) and code, from
/// `https://host/invite/CODE`; None when `link` isn't one.
pub fn parse_link(link: &str) -> Option<(String, String)> {
    let url = matrix_sdk::reqwest::Url::parse(link.trim()).ok()?;
    if !matches!(url.scheme(), "https" | "http") {
        return None;
    }
    let path = url.path().trim_end_matches('/');
    let (base, code) = path.rsplit_once("/invite/")?;
    let code = code.strip_suffix(".json").unwrap_or(code);
    if !(6..=32).contains(&code.len()) || !code.chars().all(|c| c.is_ascii_alphanumeric()) {
        return None;
    }
    let mut service = url.clone();
    service.set_path(&format!("{base}/invites"));
    service.set_query(None);
    service.set_fragment(None);
    Some((service.to_string(), code.to_owned()))
}

/// Asks `service` for `action` as us: the answer's status and JSON.
async fn ask_at(client: &Client, service: &str, action: &str, mut body: Value) -> Result<(u16, Value)> {
    use matrix_sdk::ruma::api::client::account::request_openid_token;
    let user = client.user_id().ok_or(Error::NotLoggedIn)?.to_owned();
    let openid = client.send(request_openid_token::v3::Request::new(user)).await?;
    body["openid_token"] = json!({
        "access_token": openid.access_token,
        "token_type": openid.token_type.to_string(),
        "matrix_server_name": openid.matrix_server_name,
        "expires_in": openid.expires_in.as_secs(),
    });
    let failed = |e: matrix_sdk::reqwest::Error| Error::Timeline(format!("invite links: {e}"));
    let response = crate::net::http()
        .post(format!("{}/{action}", service.trim_end_matches('/')))
        .header("Content-Type", "application/json")
        .body(body.to_string())
        .send()
        .await
        .map_err(failed)?;
    let status = response.status().as_u16();
    let json: Value = serde_json::from_slice(&response.bytes().await.map_err(failed)?).unwrap_or(Value::Null);
    Ok((status, json))
}

fn refused(status: u16, json: &Value) -> Error {
    Error::Invalid(json["error"].as_str().map_or_else(|| format!("invite links answered {status}"), str::to_owned))
}

async fn ask(client: &Client, action: &str, body: Value) -> Result<Value> {
    let service =
        service_url(client).await.ok_or_else(|| Error::Invalid("Your server can't make invite links.".into()))?;
    match ask_at(client, &service, action, body).await? {
        (200, json) => Ok(json),
        (status, json) => Err(refused(status, &json)),
    }
}

fn secs_to_ms(value: &Value) -> Option<u64> {
    value.as_u64().map(|s| s.saturating_mul(1000))
}

fn count(value: &Value) -> u32 {
    value.as_u64().unwrap_or(0).min(u64::from(u32::MAX)) as u32
}

fn parse_link_json(json: &Value) -> Option<InviteLink> {
    Some(InviteLink {
        code: json["code"].as_str()?.to_owned(),
        url: json["url"].as_str()?.to_owned(),
        space: json["space"].as_str()?.to_owned(),
        creator: json["creator"].as_str().unwrap_or_default().to_owned(),
        created_ms: secs_to_ms(&json["created"]).unwrap_or(0),
        uses: count(&json["uses"]),
        max_uses: count(&json["max_uses"]),
        expires_at_ms: secs_to_ms(&json["expires_at"]),
        signs_up: json["signs_up"].as_bool().unwrap_or(false),
    })
}

/// Lets the service's `bot` into `space`, able to invite when we may give
/// it that: what the service asks the first time.
async fn let_bot_in(client: &Client, space: &str, bot: &str) -> Result<()> {
    let room =
        client.get_room(&RoomId::parse(space)?).ok_or_else(|| Error::Invalid("You're not in that server.".into()))?;
    let bot: OwnedUserId = UserId::parse(bot)?;
    room.invite_user_by_id(&bot).await?;
    let levels = room.power_levels().await.map_err(|e| Error::Timeline(format!("power levels: {e}")))?;
    let needed = levels.invite;
    let theirs = levels.for_user(&bot);
    let me = client.user_id().ok_or(Error::NotLoggedIn)?;
    let may_change = levels.user_can_send_state(me, matrix_sdk::ruma::events::StateEventType::RoomPowerLevels);
    if theirs < needed && levels.for_user(me) >= needed && may_change {
        room.update_power_levels(vec![(&bot, needed)]).await?;
    }
    Ok(())
}

/// Makes a link to `space`: up to `max_uses` uses (0: no limit), for
/// `expires_in` seconds (0: forever), as the service allows.
pub async fn create(client: &Client, space: &str, max_uses: u32, expires_in: u32) -> Result<InviteLink> {
    let service =
        service_url(client).await.ok_or_else(|| Error::Invalid("Your server can't make invite links.".into()))?;
    let body = json!({ "space": space, "max_uses": max_uses, "expires_in": expires_in });
    let (mut status, mut json) = ask_at(client, &service, "create", body.clone()).await?;
    if status == 409 && json["errcode"] == "COM_MISCORD_INVITES_BOT_NEEDED" {
        let bot = json["bot"].as_str().ok_or_else(|| refused(status, &json))?.to_owned();
        let_bot_in(client, space, &bot).await?;
        (status, json) = ask_at(client, &service, "create", body).await?;
    }
    if status != 200 {
        return Err(refused(status, &json));
    }
    parse_link_json(&json).ok_or_else(|| Error::Timeline("invite links answered oddly".into()))
}

/// The live links to `space` we may see (everyone's, when we may change
/// the server's settings), and whether we may end others'.
pub async fn list(client: &Client, space: &str) -> Result<(Vec<InviteLink>, bool)> {
    let json = ask(client, "list", json!({ "space": space })).await?;
    let links = json["links"].as_array().into_iter().flatten().filter_map(parse_link_json).collect();
    Ok((links, json["may_manage"].as_bool().unwrap_or(false)))
}

/// Ends a link.
pub async fn revoke(client: &Client, code: &str) -> Result<()> {
    ask(client, "revoke", json!({ "code": code })).await.map(|_| ())
}

fn parse_info(link: &str, code: &str, json: &Value) -> Option<InviteInfo> {
    Some(InviteInfo {
        code: code.to_owned(),
        link: link.trim().to_owned(),
        server: json["server"].as_str()?.to_owned(),
        space: json["space"].as_str()?.to_owned(),
        name: json["name"].as_str().unwrap_or_default().to_owned(),
        topic: json["topic"].as_str().unwrap_or_default().to_owned(),
        members: count(&json["members"]),
        inviter_name: json["inviter_name"].as_str().unwrap_or_default().to_owned(),
        icon_url: json["icon_url"]
            .as_str()
            .filter(|u| u.starts_with("https://") || u.starts_with("http://"))
            .map(str::to_owned),
        registration_token: json["registration_token"].as_str().filter(|t| !t.is_empty()).map(str::to_owned),
        expires_at_ms: secs_to_ms(&json["expires_at"]),
    })
}

/// Reads an invite link, signed in or not; None when `link` isn't one.
pub async fn info(link: &str) -> Result<Option<InviteInfo>> {
    let Some((service, code)) = parse_link(link) else { return Ok(None) };
    let base = service.trim_end_matches('/').trim_end_matches("/invites");
    let failed = |e: matrix_sdk::reqwest::Error| Error::Timeline(format!("invite link: {e}"));
    let response = crate::net::builder()
        .timeout(std::time::Duration::from_secs(30))
        .build()
        .map_err(failed)?
        .get(format!("{base}/invite/{code}.json"))
        .send()
        .await
        .map_err(failed)?;
    let status = response.status();
    let json: Value = serde_json::from_slice(&response.bytes().await.map_err(failed)?).unwrap_or(Value::Null);
    if !status.is_success() {
        return Err(Error::Invalid(json["error"].as_str().map_or_else(|| status.to_string(), str::to_owned)));
    }
    parse_info(link, &code, &json).map(Some).ok_or_else(|| Error::Timeline("the invite link answered oddly".into()))
}

/// Uses an invite link, wherever its server is: we're invited to its
/// server when it isn't open to all. Its space, name, and servers to join
/// through.
pub async fn claim(client: &Client, link: &str) -> Result<(String, String, Vec<String>)> {
    let (service, code) = parse_link(link).ok_or_else(|| Error::Invalid("That isn't an invite link.".into()))?;
    let (status, json) = ask_at(client, &service, "claim", json!({ "code": code })).await?;
    if status != 200 {
        return Err(refused(status, &json));
    }
    let space = json["space"].as_str().ok_or_else(|| Error::Timeline("invite links answered oddly".into()))?;
    let via = json["via"].as_array().into_iter().flatten().filter_map(|v| v.as_str().map(str::to_owned)).collect();
    Ok((space.to_owned(), json["name"].as_str().unwrap_or_default().to_owned(), via))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn links_are_read_with_their_service() {
        assert_eq!(
            parse_link(" https://matrix.example.org/invite/AbCdEf2345?x=1#y "),
            Some(("https://matrix.example.org/invites".into(), "AbCdEf2345".into()))
        );
        assert_eq!(
            parse_link("http://localhost:8094/invite/AbCdEf2345.json"),
            Some(("http://localhost:8094/invites".into(), "AbCdEf2345".into()))
        );
        for not in [
            "https://matrix.example.org/invite/",
            "https://matrix.example.org/invite/a-b_c-d-e",
            "https://matrix.example.org/discord/join/AbCdEf2345",
            "matrix:roomid/x:y",
            "#den:example.org",
            "ftp://x.org/invite/AbCdEf2345",
        ] {
            assert_eq!(parse_link(not), None, "{not}");
        }
    }

    #[test]
    fn a_link_reads() {
        let link = parse_link_json(&json!({
            "code": "AbCdEf2345", "url": "https://m.x/invite/AbCdEf2345", "space": "!s:x", "creator": "@a:x",
            "created": 10, "uses": 2, "max_uses": 5, "expires_at": null, "signs_up": true,
        }))
        .unwrap();
        assert_eq!(
            (link.created_ms, link.uses, link.max_uses, link.expires_at_ms, link.signs_up),
            (10_000, 2, 5, None, true)
        );
        assert!(parse_link_json(&json!({"code": "x"})).is_none());
    }

    #[test]
    fn what_a_link_says_reads() {
        let info = parse_info(
            "https://m.x/invite/AbCdEf2345",
            "AbCdEf2345",
            &json!({
                "server": "x", "space": "!s:x", "name": "Den", "topic": "", "members": 3, "inviter_name": "Mira",
                "icon_url": "javascript:alert(1)", "registration_token": "", "expires_at": 5,
            }),
        )
        .unwrap();
        assert_eq!((info.name.as_str(), info.members, info.expires_at_ms), ("Den", 3, Some(5000)));
        assert_eq!((info.icon_url, info.registration_token), (None, None));
    }
}
