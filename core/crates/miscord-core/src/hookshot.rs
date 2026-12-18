//! A channel's webhooks and feeds, kept by hookshot (the box runs it) and
//! managed through its widget API, as Element's integration widget does:
//! we trade a Matrix OpenID token for one of hookshot's, then list, make,
//! rename and remove the channel's connections. Hookshot checks that we
//! may (the level to change room state), and only shows a webhook's
//! secret URL to whoever may change it.
//!
//! The homeserver says where the API is in its bot list (`"api"` on
//! hookshot's entry, see [`crate::bots`]).

use std::collections::HashMap;
use std::sync::Mutex;
use std::time::{Duration, Instant};

use matrix_sdk::Client;
use serde_json::{Value, json};

use crate::session::{Error, Result};

/// The state event types hookshot keeps its connections as.
pub const WEBHOOK: &str = "uk.half-shot.matrix-hookshot.generic.hook";
pub const FEED: &str = "uk.half-shot.matrix-hookshot.feed";

/// Where hookshot is: its bot, and its widget API.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Hookshot {
    pub bot: String,
    pub api: String,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum HookKind {
    Webhook,
    Feed,
}

/// A webhook or feed of a channel.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Hook {
    pub id: String,
    pub kind: HookKind,
    /// A webhook's name, or a feed's label (its URL when it has none).
    pub name: String,
    /// A webhook's secret URL, for those who may change it; a feed's URL.
    pub url: Option<String>,
    /// Whether we may rename or remove it.
    pub can_edit: bool,
}

/// Hookshot's tokens, by our user and its API, until a little before
/// they end (a day, as it gives them).
/// A token, and when we got it, by our user and hookshot's API.
type Tokens = HashMap<(String, String), (String, Instant)>;

static TOKENS: std::sync::LazyLock<Mutex<Tokens>> = std::sync::LazyLock::new(Default::default);

/// Hookshot isn't in the channel (yet).
const NOT_IN_ROOM: &str = "Hookshot isn't in this channel.";

const TOKEN_FOR: Duration = Duration::from_secs(20 * 60 * 60);

/// The homeserver's hookshot, if its bot list has one with an API.
pub async fn find(client: &Client) -> Option<Hookshot> {
    let bot = crate::bots::offered(client)
        .await
        .into_iter()
        .find(|b| b.api.is_some())?;
    let api = bot.api?;
    let api = if api.starts_with("http://") || api.starts_with("https://") {
        api
    } else {
        format!(
            "{}/{}",
            client.homeserver().as_str().trim_end_matches('/'),
            api.trim_start_matches('/')
        )
    };
    Some(Hookshot {
        bot: bot.user_id,
        api: api.trim_end_matches('/').to_owned(),
    })
}

async fn token(client: &Client, hookshot: &Hookshot, fresh: bool) -> Result<String> {
    use matrix_sdk::ruma::api::client::account::request_openid_token;
    let user = client.user_id().ok_or(Error::NotLoggedIn)?.to_owned();
    let key = (user.to_string(), hookshot.api.clone());
    if !fresh
        && let Some((token, at)) = TOKENS.lock().unwrap().get(&key)
        && at.elapsed() < TOKEN_FOR
    {
        return Ok(token.clone());
    }
    let openid = client
        .send(request_openid_token::v3::Request::new(user.clone()))
        .await?;
    let json = send(
        crate::net::http()
            .post(format!("{}/v1/exchange_openid", hookshot.api))
            .header("Content-Type", "application/json")
            .body(json!({"matrixServer": user.server_name().as_str(), "openIdToken": openid.access_token}).to_string()),
    )
    .await?;
    let token = json["token"]
        .as_str()
        .ok_or_else(|| Error::Timeline("hookshot gave no token".into()))?
        .to_owned();
    TOKENS.lock().unwrap().insert(key, (token.clone(), Instant::now()));
    Ok(token)
}

/// Sends a request to hookshot; its refusal as the error, in its words.
async fn send(request: matrix_sdk::reqwest::RequestBuilder) -> Result<Value> {
    let failed = |e: matrix_sdk::reqwest::Error| Error::Timeline(format!("hookshot: {e}"));
    let response = request.send().await.map_err(failed)?;
    let status = response.status();
    let json: Value = serde_json::from_slice(&response.bytes().await.map_err(failed)?).unwrap_or(Value::Null);
    if status.is_success() {
        return Ok(json);
    }
    Err(match json["errcode"].as_str() {
        Some("M_UNKNOWN_TOKEN" | "M_AS_BAD_TOKEN") => Error::NotLoggedIn,
        Some("HS_NOT_IN_ROOM") => Error::Invalid(NOT_IN_ROOM.into()),
        _ => Error::Invalid(
            json["error"]
                .as_str()
                .map_or_else(|| format!("Hookshot: {status}"), str::to_owned),
        ),
    })
}

/// Asks hookshot, with a new token if the one we had has ended.
async fn ask(
    client: &Client,
    hookshot: &Hookshot,
    method: matrix_sdk::reqwest::Method,
    path: &str,
    body: Option<Value>,
) -> Result<Value> {
    let attempt = |token: String| {
        let mut request = crate::net::http()
            .request(method.clone(), format!("{}/v1/{path}", hookshot.api))
            .bearer_auth(token);
        if let Some(body) = &body {
            request = request
                .header("Content-Type", "application/json")
                .body(body.to_string());
        }
        send(request)
    };
    let mut fresh = false;
    // Hookshot just invited takes a moment to count itself in.
    for _ in 0..20 {
        match attempt(token(client, hookshot, fresh).await?).await {
            Err(Error::NotLoggedIn) if !fresh => fresh = true,
            Err(Error::Invalid(e)) if e == NOT_IN_ROOM => tokio::time::sleep(Duration::from_millis(500)).await,
            other => return other,
        }
    }
    Err(Error::Invalid("Hookshot didn't join the channel.".into()))
}

/// A path segment, as hookshot's routes take it.
fn segment(s: &str) -> String {
    s.bytes()
        .map(|b| match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' => (b as char).to_string(),
            _ => format!("%{b:02X}"),
        })
        .collect()
}

fn room_path(room_id: &str) -> String {
    segment(room_id)
}

/// Reads one of hookshot's connections; `None` for kinds we don't show.
pub fn parse(json: &Value) -> Option<Hook> {
    let id = json["id"].as_str()?.to_owned();
    let config = &json["config"];
    let can_edit = json["canEdit"].as_bool().unwrap_or(true);
    match json["eventType"].as_str()? {
        WEBHOOK => Some(Hook {
            id,
            kind: HookKind::Webhook,
            name: config["name"].as_str().unwrap_or_default().to_owned(),
            url: json["secrets"]["url"].as_str().map(str::to_owned),
            can_edit,
        }),
        FEED => {
            let url = config["url"].as_str().map(str::to_owned);
            let label = config["label"].as_str().filter(|l| !l.trim().is_empty());
            Some(Hook {
                id,
                kind: HookKind::Feed,
                name: label.map(str::to_owned).or_else(|| url.clone()).unwrap_or_default(),
                url,
                can_edit,
            })
        }
        _ => None,
    }
}

/// The channel's webhooks and feeds. Hookshot has to be in it.
pub async fn list(client: &Client, hookshot: &Hookshot, room_id: &str) -> Result<Vec<Hook>> {
    let json: Value = ask(
        client,
        hookshot,
        matrix_sdk::reqwest::Method::GET,
        &format!("{}/connections", room_path(room_id)),
        None,
    )
    .await?;
    Ok(json
        .as_array()
        .map(|all| all.iter().filter_map(parse).collect())
        .unwrap_or_default())
}

/// A name hookshot takes for a webhook: 3 to 64 characters.
pub fn webhook_name(name: &str) -> Result<String> {
    let name = name.trim();
    match name.chars().count() {
        0..3 => Err(Error::Invalid("A webhook's name needs at least 3 characters.".into())),
        65.. => Err(Error::Invalid("A webhook's name can be at most 64 characters.".into())),
        _ => Ok(name.to_owned()),
    }
}

/// Makes a webhook in the channel; its URL comes with it.
pub async fn create_webhook(client: &Client, hookshot: &Hookshot, room_id: &str, name: &str) -> Result<Hook> {
    let body = json!({ "name": webhook_name(name)? });
    create(client, hookshot, room_id, WEBHOOK, body).await
}

/// Has the channel follow a feed; hookshot reads it first, and refuses
/// one it can't.
pub async fn create_feed(client: &Client, hookshot: &Hookshot, room_id: &str, url: &str, label: &str) -> Result<Hook> {
    let url = url.trim();
    if !(url.starts_with("https://") || url.starts_with("http://")) {
        return Err(Error::Invalid("A feed's address starts with https://.".into()));
    }
    let mut body = json!({ "url": url });
    if !label.trim().is_empty() {
        body["label"] = json!(label.trim());
    }
    create(client, hookshot, room_id, FEED, body).await
}

async fn create(client: &Client, hookshot: &Hookshot, room_id: &str, kind: &str, body: Value) -> Result<Hook> {
    let path = format!("{}/connections/{kind}", room_path(room_id));
    let json = ask(client, hookshot, matrix_sdk::reqwest::Method::POST, &path, Some(body)).await?;
    parse(&json).ok_or_else(|| Error::Timeline("hookshot's answer wasn't a connection".into()))
}

/// Renames a webhook, or relabels a feed.
pub async fn rename(client: &Client, hookshot: &Hookshot, room_id: &str, hook: &Hook, name: &str) -> Result<Hook> {
    let body = match hook.kind {
        HookKind::Webhook => json!({ "name": webhook_name(name)? }),
        HookKind::Feed => json!({ "url": hook.url, "label": name.trim() }),
    };
    let path = format!("{}/connections/{}", room_path(room_id), segment(&hook.id));
    let json = ask(client, hookshot, matrix_sdk::reqwest::Method::PATCH, &path, Some(body)).await?;
    parse(&json).ok_or_else(|| Error::Timeline("hookshot's answer wasn't a connection".into()))
}

/// Removes a webhook (its URL stops working) or a feed.
pub async fn remove(client: &Client, hookshot: &Hookshot, room_id: &str, id: &str) -> Result<()> {
    let path = format!("{}/connections/{}", room_path(room_id), segment(id));
    ask(client, hookshot, matrix_sdk::reqwest::Method::DELETE, &path, None).await?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn webhooks_and_feeds_are_read_and_the_rest_left() {
        let hook = parse(&json!({
            "eventType": WEBHOOK, "id": "a1", "config": {"name": "builds"},
            "secrets": {"url": "https://matrix.box.test/hookshot/webhook/x"}, "canEdit": true,
        }))
        .unwrap();
        assert_eq!(hook.kind, HookKind::Webhook);
        assert_eq!(hook.name, "builds");
        assert_eq!(hook.url.as_deref(), Some("https://matrix.box.test/hookshot/webhook/x"));
        let hidden =
            parse(&json!({"eventType": WEBHOOK, "id": "a2", "config": {"name": "ops"}, "canEdit": false})).unwrap();
        assert_eq!(hidden.url, None, "no secret for those who can't change it");
        assert!(!hidden.can_edit);
        let feed = parse(&json!({"eventType": FEED, "id": "b", "config": {"url": "https://x.test/feed"}})).unwrap();
        assert_eq!(feed.name, "https://x.test/feed", "no label, its URL");
        let labelled =
            parse(&json!({"eventType": FEED, "id": "c", "config": {"url": "https://x.test/f", "label": "News"}}));
        assert_eq!(labelled.unwrap().name, "News");
        assert_eq!(
            parse(&json!({"eventType": "uk.half-shot.matrix-hookshot.github.repository", "id": "d"})),
            None
        );
    }

    #[test]
    fn webhook_names_are_what_hookshot_takes() {
        assert!(webhook_name(" ci ").is_err());
        assert_eq!(webhook_name(" CI builds ").unwrap(), "CI builds");
        assert!(webhook_name(&"x".repeat(65)).is_err());
        assert!(webhook_name(&"é".repeat(64)).is_ok());
    }
}
