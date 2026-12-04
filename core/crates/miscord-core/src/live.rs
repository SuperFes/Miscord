//! Going live from OBS: a stream key for a room's call, from the server's
//! stream-key service (Miscord's server in a box has one, `LIVE=true`),
//! found in its client well-known as `com.miscord.live`. The service learns
//! who we are from an OpenID token, as the JWT service does, and makes the
//! key a WHIP ingress into the call as `@user:server:obs` (see
//! [`crate::calls::STREAM`]). OBS sends to `url` with the key as its bearer
//! token.

use matrix_sdk::Client;
use serde_json::{Value, json};

use crate::session::{Error, Result};

/// Where OBS sends its stream, and the key it sends with it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StreamKey {
    /// The WHIP server URL.
    pub url: String,
    /// The bearer token: the key itself.
    pub key: String,
}

/// The stream-key service, if the homeserver has one.
pub async fn service_url(client: &Client) -> Option<String> {
    crate::calls::from_well_known(client, |json| {
        json.get("com.miscord.live")?["stream_key_url"].as_str().map(str::to_owned)
    })
    .await
}

fn failed(e: matrix_sdk::reqwest::Error) -> Error {
    Error::Timeline(format!("the stream key: {e}"))
}

/// Asks the service for `method` on our key for `room_id`'s call.
async fn ask(client: &Client, method: &str, room_id: &str, reset: bool) -> Result<Value> {
    use matrix_sdk::ruma::api::client::account::request_openid_token;
    let url = service_url(client).await.ok_or_else(|| Error::Timeline("this server can't take streams".into()))?;
    let user = client.user_id().ok_or(Error::NotLoggedIn)?.to_owned();
    let openid = client.send(request_openid_token::v3::Request::new(user)).await?;
    let body = json!({
        "room_id": room_id,
        "reset": reset,
        "openid_token": {
            "access_token": openid.access_token,
            "token_type": openid.token_type.to_string(),
            "matrix_server_name": openid.matrix_server_name,
            "expires_in": openid.expires_in.as_secs(),
        },
    });
    let http = matrix_sdk::reqwest::Client::new();
    let request = match method {
        "DELETE" => http.delete(&url),
        _ => http.post(&url),
    };
    let response = request
        .header("Content-Type", "application/json")
        .body(body.to_string())
        .send()
        .await
        .map_err(failed)?;
    let status = response.status();
    let json: Value = serde_json::from_slice(&response.bytes().await.map_err(failed)?).unwrap_or(Value::Null);
    if !status.is_success() {
        let why = json["error"].as_str().map_or_else(|| status.to_string(), str::to_owned);
        return Err(Error::Timeline(why));
    }
    Ok(json)
}

/// Our stream key for `room_id`'s call, the same each time until `reset`,
/// which makes a new one and stops the old one working.
pub async fn stream_key(client: &Client, room_id: &str, reset: bool) -> Result<StreamKey> {
    let json = ask(client, "POST", room_id, reset).await?;
    match (json["url"].as_str(), json["stream_key"].as_str()) {
        (Some(url), Some(key)) => Ok(StreamKey { url: url.to_owned(), key: key.to_owned() }),
        _ => Err(Error::Timeline("the stream-key service answered oddly".into())),
    }
}

/// Takes our stream key for `room_id`'s call away.
pub async fn remove_stream_key(client: &Client, room_id: &str) -> Result<()> {
    ask(client, "DELETE", room_id, false).await.map(|_| ())
}
