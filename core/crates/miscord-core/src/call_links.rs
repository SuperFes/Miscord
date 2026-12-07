//! Call links: a link anyone can join a voice channel's call from, in a
//! browser, without an account, made by the homeserver's call-link service
//! (Miscord's server in a box has one, `CALL_LINKS=true`), found in its
//! client well-known as `com.miscord.call_links`. Guests join the call's
//! LiveKit room as `guest:...` participants, named as they chose; they
//! can't take part in end-to-end encryption, so only unencrypted channels
//! get links.

use matrix_sdk::Client;
use serde_json::{Value, json};

use crate::session::{Error, Result};

/// A link made for a call.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CallLink {
    pub url: String,
    /// What ends it.
    pub code: String,
    /// Milliseconds since the epoch.
    pub expires_at: u64,
}

/// The call-link service, if the homeserver has one.
pub async fn service_url(client: &Client) -> Option<String> {
    crate::calls::from_well_known(client, |json| json.get("com.miscord.call_links")?["url"].as_str().map(str::to_owned))
        .await
}

/// Whether a participant is a guest from a call link, not a Matrix user.
pub fn is_guest(identity: &str) -> bool {
    identity.starts_with("guest:")
}

async fn ask(client: &Client, method: &str, mut body: Value) -> Result<Value> {
    use matrix_sdk::ruma::api::client::account::request_openid_token;
    let url = service_url(client).await.ok_or_else(|| Error::Invalid("Your server can't make call links.".into()))?;
    let user = client.user_id().ok_or(Error::NotLoggedIn)?.to_owned();
    let openid = client.send(request_openid_token::v3::Request::new(user)).await?;
    body["openid_token"] = json!({
        "access_token": openid.access_token,
        "token_type": openid.token_type.to_string(),
        "matrix_server_name": openid.matrix_server_name,
        "expires_in": openid.expires_in.as_secs(),
    });
    let http = matrix_sdk::reqwest::Client::new();
    let target = format!("{}/create", url.trim_end_matches('/'));
    let request = match method {
        "DELETE" => http.delete(target),
        _ => http.post(target),
    };
    let failed = |e: matrix_sdk::reqwest::Error| Error::Timeline(format!("call links: {e}"));
    let response = request.header("Content-Type", "application/json").body(body.to_string()).send().await.map_err(failed)?;
    let status = response.status();
    let json: Value = serde_json::from_slice(&response.bytes().await.map_err(failed)?).unwrap_or(Value::Null);
    if !status.is_success() {
        return Err(Error::Timeline(json["error"].as_str().map_or_else(|| status.to_string(), str::to_owned)));
    }
    Ok(json)
}

/// Makes a link to `room`'s call, lasting `hours`.
pub async fn create(room: &matrix_sdk::Room, hours: u32) -> Result<CallLink> {
    if room.latest_encryption_state().await.map(|s| s.is_encrypted()).unwrap_or(true) {
        return Err(Error::Invalid(
            "This channel is encrypted, and guests from a link can't take part in an encrypted call.".into(),
        ));
    }
    let json = ask(&room.client(), "POST", json!({ "room_id": room.room_id(), "hours": hours })).await?;
    match (json["url"].as_str(), json["code"].as_str(), json["expires_at"].as_u64()) {
        (Some(url), Some(code), Some(expires_at)) => {
            Ok(CallLink { url: url.to_owned(), code: code.to_owned(), expires_at })
        }
        _ => Err(Error::Timeline("the call-link service answered oddly".into())),
    }
}

/// Ends a link we made.
pub async fn end(client: &Client, code: &str) -> Result<()> {
    ask(client, "DELETE", json!({ "code": code })).await.map(|_| ())
}
