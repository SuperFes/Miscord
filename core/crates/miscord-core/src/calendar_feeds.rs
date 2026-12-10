//! Calendar feeds: a link to a server's events that calendar apps (Google
//! Calendar, Apple Calendar, Outlook, Thunderbird) subscribe to, made by the
//! homeserver's calendar service (Miscord's server in a box has one,
//! `CALENDAR=true`), found in its client well-known as
//! `com.miscord.calendar`. The link is private to whoever asked, for one
//! server, and stops working when they leave it or ask for a new one.

use matrix_sdk::Client;
use serde_json::{Value, json};

use crate::session::{Error, Result};

/// A server's events as a feed: its `https` link, and the `webcal` one
/// calendar apps open.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CalendarFeed {
    pub url: String,
    pub webcal: String,
}

/// The calendar service, if the homeserver has one.
pub async fn service_url(client: &Client) -> Option<String> {
    crate::calls::from_well_known(client, |json| json.get("com.miscord.calendar")?["url"].as_str().map(str::to_owned)).await
}

async fn ask(client: &Client, action: &str, mut body: Value) -> Result<Value> {
    use matrix_sdk::ruma::api::client::account::request_openid_token;
    let url = service_url(client)
        .await
        .ok_or_else(|| Error::Invalid("Your server doesn't make calendar feeds.".into()))?;
    let user = client.user_id().ok_or(Error::NotLoggedIn)?.to_owned();
    let openid = client.send(request_openid_token::v3::Request::new(user)).await?;
    body["openid_token"] = json!({
        "access_token": openid.access_token,
        "token_type": openid.token_type.to_string(),
        "matrix_server_name": openid.matrix_server_name,
        "expires_in": openid.expires_in.as_secs(),
    });
    let failed = |e: matrix_sdk::reqwest::Error| Error::Timeline(format!("calendar feeds: {e}"));
    let response = matrix_sdk::reqwest::Client::new()
        .post(format!("{}/{action}", url.trim_end_matches('/')))
        .header("Content-Type", "application/json")
        .body(body.to_string())
        .send()
        .await
        .map_err(failed)?;
    let status = response.status();
    let json: Value = serde_json::from_slice(&response.bytes().await.map_err(failed)?).unwrap_or(Value::Null);
    if !status.is_success() {
        return Err(Error::Timeline(json["error"].as_str().map_or_else(|| status.to_string(), str::to_owned)));
    }
    Ok(json)
}

/// Our feed of `server_id`'s events: the one we have, or with `reset` a
/// new one, the old link ending.
pub async fn feed(client: &Client, server_id: &str, reset: bool) -> Result<CalendarFeed> {
    let json = ask(client, "feed", json!({ "server_id": server_id, "reset": reset })).await?;
    match (json["url"].as_str(), json["webcal"].as_str()) {
        (Some(url), Some(webcal)) => Ok(CalendarFeed { url: url.to_owned(), webcal: webcal.to_owned() }),
        _ => Err(Error::Timeline("the calendar service answered oddly".into())),
    }
}

/// Ends our feed of `server_id`'s events.
pub async fn revoke(client: &Client, server_id: &str) -> Result<()> {
    ask(client, "revoke", json!({ "server_id": server_id })).await.map(|_| ())
}

/// A link that adds `feed` to Google Calendar, in a browser.
pub fn google_calendar_link(feed: &CalendarFeed) -> String {
    let encoded: String = feed
        .webcal
        .bytes()
        .map(|b| match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'.' | b'_' | b'~' => (b as char).to_string(),
            _ => format!("%{b:02X}"),
        })
        .collect();
    format!("https://calendar.google.com/calendar/r?cid={encoded}")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn google_calendar_takes_the_webcal_link() {
        let feed = CalendarFeed {
            url: "https://matrix.example.org/calendar/f/abc.ics".into(),
            webcal: "webcal://matrix.example.org/calendar/f/abc.ics".into(),
        };
        assert_eq!(
            google_calendar_link(&feed),
            "https://calendar.google.com/calendar/r?cid=webcal%3A%2F%2Fmatrix.example.org%2Fcalendar%2Ff%2Fabc.ics"
        );
    }
}
