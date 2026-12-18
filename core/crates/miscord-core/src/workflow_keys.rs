//! The keys a server's admins give its Workflows bot for live alerts: their
//! own Twitch application's client ID and secret, and their own YouTube
//! Data API key. Neither Miscord nor the box has any, and nobody else's are
//! used.
//!
//! They go to the bot alone, at the address the homeserver's client
//! well-known gives (`com.miscord.workflows`), with an OpenID token to say
//! who we are; the bot checks we may change the server's workflows, and
//! keeps them in its own account data, never in the server's state, which
//! every member can read. Only whether each is set comes back.

use matrix_sdk::Client;
use serde_json::{Value, json};

use crate::session::{Error, Result};

/// Which keys the bot has for a server.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct KeysSet {
    pub twitch: bool,
    pub youtube: bool,
}

/// What to change: keys to keep (each only if given) and which to forget.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct KeysChange {
    pub twitch: Option<(String, String)>,
    pub youtube: Option<String>,
    pub forget_twitch: bool,
    pub forget_youtube: bool,
}

/// The keys endpoint, if the homeserver's box has one.
pub async fn service_url(client: &Client) -> Option<String> {
    crate::calls::from_well_known(client, |json| {
        json.get("com.miscord.workflows")?["url"]
            .as_str()
            .map(|u| format!("{}/keys", u.trim_end_matches('/')))
    })
    .await
}

/// The request's body for `server`: the OpenID token, and the change.
pub fn body(server: &str, openid: Value, change: &KeysChange) -> Value {
    let mut body = json!({ "server": server, "openid_token": openid });
    if let Some((id, secret)) = &change.twitch {
        body["twitch"] = json!({ "client_id": id.trim(), "client_secret": secret.trim() });
    }
    if let Some(key) = &change.youtube {
        body["youtube"] = json!({ "key": key.trim() });
    }
    let clear: Vec<&str> = [("twitch", change.forget_twitch), ("youtube", change.forget_youtube)]
        .into_iter()
        .filter_map(|(p, on)| on.then_some(p))
        .collect();
    if !clear.is_empty() {
        body["clear"] = json!(clear);
    }
    body
}

/// Asks the bot which keys it has for `server`, changing them first.
pub async fn ask(client: &Client, server: &str, change: &KeysChange) -> Result<KeysSet> {
    use matrix_sdk::ruma::api::client::account::request_openid_token;
    let url = service_url(client)
        .await
        .ok_or_else(|| Error::Invalid("This server's box has no Workflows bot to give keys to.".into()))?;
    // Keys are secrets: only over https (or this machine, for tests).
    if !url.starts_with("https://") && !url.starts_with("http://localhost") && !url.starts_with("http://127.0.0.1") {
        return Err(Error::Invalid("The Workflows bot isn't at a safe address.".into()));
    }
    let user = client.user_id().ok_or(Error::NotLoggedIn)?.to_owned();
    let openid = client.send(request_openid_token::v3::Request::new(user)).await?;
    let token = json!({
        "access_token": openid.access_token,
        "token_type": openid.token_type.to_string(),
        "matrix_server_name": openid.matrix_server_name,
        "expires_in": openid.expires_in.as_secs(),
    });
    let failed = |e: matrix_sdk::reqwest::Error| Error::Timeline(format!("the Workflows bot: {e}"));
    let response = crate::net::http()
        .post(&url)
        .header("Content-Type", "application/json")
        .body(body(server, token, change).to_string())
        .send()
        .await
        .map_err(failed)?;
    let status = response.status();
    let answer: Value = serde_json::from_str(&response.text().await.map_err(failed)?).unwrap_or_default();
    if status == 403 {
        return Err(Error::Invalid(
            "Only those who can change the server's workflows can give it keys.".into(),
        ));
    }
    if !status.is_success() {
        let why = answer["error"].as_str().unwrap_or("it said no");
        return Err(Error::Timeline(format!("the Workflows bot: {why}")));
    }
    Ok(KeysSet {
        twitch: answer["twitch"].as_bool().unwrap_or(false),
        youtube: answer["youtube"].as_bool().unwrap_or(false),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_whats_changed_is_sent() {
        let token = json!({"access_token": "t"});
        assert_eq!(
            body("!s", token.clone(), &KeysChange::default()),
            json!({"server": "!s", "openid_token": {"access_token": "t"}})
        );
        let change = KeysChange {
            twitch: Some((" cid ".into(), "secret ".into())),
            forget_youtube: true,
            ..Default::default()
        };
        assert_eq!(
            body("!s", token, &change),
            json!({"server": "!s", "openid_token": {"access_token": "t"},
                   "twitch": {"client_id": "cid", "client_secret": "secret"}, "clear": ["youtube"]})
        );
    }
}
