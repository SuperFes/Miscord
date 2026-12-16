//! Call links: a link anyone can join a voice channel's call from, in a
//! browser, without an account, made by the homeserver's call-link service
//! (Miscord's server in a box has one, `CALL_LINKS=true`), found in its
//! client well-known as `com.miscord.call_links`. Guests join the call's
//! LiveKit room as `guest:...` participants, named as they chose; they
//! can't take part in end-to-end encryption, so only unencrypted channels
//! get links. The links we make are kept in the room's account data, so
//! asking again (here or on another of our devices) finds the ones still
//! going rather than making another.

use matrix_sdk::Client;
use matrix_sdk::ruma::events::RoomAccountDataEventType;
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
    let http = crate::net::http();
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

/// Where our links for a room are kept, in its account data.
const KEPT: &str = "com.miscord.call_links";

fn now_ms() -> u64 {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_millis() as u64).unwrap_or(0)
}

/// Links from the kept list's content, those still going at `now`.
fn read_kept(content: &Value, now: u64) -> Vec<CallLink> {
    content["links"]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(|l| {
            Some(CallLink {
                url: l["url"].as_str()?.to_owned(),
                code: l["code"].as_str()?.to_owned(),
                expires_at: l["expires_at"].as_u64()?,
            })
        })
        .filter(|l| l.expires_at > now)
        .collect()
}

async fn kept(room: &matrix_sdk::Room) -> Vec<CallLink> {
    let Ok(Some(raw)) = room.account_data(RoomAccountDataEventType::from(KEPT)).await else {
        return Vec::new();
    };
    raw.deserialize_as::<Value>().map(|event| read_kept(&event["content"], now_ms())).unwrap_or_default()
}

async fn keep(room: &matrix_sdk::Room, links: &[CallLink]) -> Result<()> {
    let content = json!({
        "links": links
            .iter()
            .map(|l| json!({ "url": l.url, "code": l.code, "expires_at": l.expires_at }))
            .collect::<Vec<_>>(),
    });
    let raw = matrix_sdk::ruma::serde::Raw::new(&content)?.cast_unchecked();
    room.set_account_data_raw(RoomAccountDataEventType::from(KEPT), raw).await?;
    Ok(())
}

/// The links we made for `room`'s call that haven't ended, newest last.
pub async fn ours(room: &matrix_sdk::Room) -> Vec<CallLink> {
    kept(room).await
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
            let link = CallLink { url: url.to_owned(), code: code.to_owned(), expires_at };
            let mut links = kept(room).await;
            links.push(link.clone());
            // Made either way; only finding it again is lost.
            if let Err(e) = keep(room, &links).await {
                tracing::warn!("couldn't keep the call link: {e}");
            }
            Ok(link)
        }
        _ => Err(Error::Timeline("the call-link service answered oddly".into())),
    }
}

/// Ends a link we made for `room`.
pub async fn end(room: &matrix_sdk::Room, code: &str) -> Result<()> {
    ask(&room.client(), "DELETE", json!({ "code": code })).await?;
    let links: Vec<CallLink> = kept(room).await.into_iter().filter(|l| l.code != code).collect();
    keep(room, &links).await
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn kept_links_that_ended_are_left_out() {
        let content = json!({"links": [
            {"url": "https://x/call/#a", "code": "a", "expires_at": 100},
            {"url": "https://x/call/#b", "code": "b", "expires_at": 300},
            {"url": "odd"},
        ]});
        let links = read_kept(&content, 200);
        assert_eq!(links.iter().map(|l| l.code.as_str()).collect::<Vec<_>>(), ["b"]);
        assert!(read_kept(&json!({}), 0).is_empty());
    }
}
