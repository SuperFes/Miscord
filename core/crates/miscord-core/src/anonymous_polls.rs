//! Anonymous polls: votes counted by a service of the poll maker's server
//! (Miscord's server in a box has one, `POLLS=true`), found in its client
//! well-known as `com.miscord.polls`, instead of sent into the room where
//! everyone could see who voted for what. The service shows the room only
//! totals, and each person their own vote.
//!
//! The poll itself is an `m.room.message` carrying an ordinary poll's
//! content ([`crate::polls`]) and the counter's address ([`ANONYMOUS`]), so
//! voters on other servers use the same one. To other apps it's text, the
//! question and answers and where to vote: as a poll they'd let people vote
//! into the room, for everyone to see and the counter never to count.
//! People prove who they are to it with an OpenID token, as to the JWT
//! service for calls.

use std::collections::HashMap;
use std::time::{Duration, Instant};

use matrix_sdk::Client;
use serde_json::{Value, json};
use tokio::sync::Mutex;

use crate::session::{Error, Result};

/// In a poll's start content: `{"counter": url}`, where its votes go.
pub const ANONYMOUS: &str = "com.miscord.anonymous";

/// What an anonymous poll's counter says.
#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct Tally {
    /// Votes per answer ID; `None` while results are hidden.
    pub answers: Option<HashMap<String, u32>>,
    pub voters: u32,
    pub ended: bool,
    /// Our own vote.
    pub mine: Vec<String>,
}

impl Tally {
    fn of(json: &Value) -> Self {
        Self {
            answers: json["answers"].as_object().map(|a| {
                a.iter().map(|(k, v)| (k.clone(), v.as_u64().unwrap_or(0) as u32)).collect()
            }),
            voters: json["voters"].as_u64().unwrap_or(0) as u32,
            ended: json["ended"].as_bool().unwrap_or(false),
            mine: json["mine"]
                .as_array()
                .map(|m| m.iter().filter_map(|a| a.as_str().map(str::to_owned)).collect())
                .unwrap_or_default(),
        }
    }
}

/// Where our server counts anonymous votes, if it does.
pub async fn counter(client: &Client) -> Option<String> {
    crate::calls::from_well_known(client, |json| json.get("com.miscord.polls")?["url"].as_str().map(str::to_owned)).await
}

/// An OpenID token, kept until shortly before it runs out: every vote and
/// look at a tally needs one.
#[derive(Default)]
pub struct Tokens {
    token: Mutex<Option<(Value, Instant)>>,
}

impl Tokens {
    async fn get(&self, client: &Client) -> Result<Value> {
        use matrix_sdk::ruma::api::client::account::request_openid_token;
        let mut token = self.token.lock().await;
        if let Some((json, until)) = token.as_ref()
            && Instant::now() < *until
        {
            return Ok(json.clone());
        }
        let user = client.user_id().ok_or(Error::NotLoggedIn)?.to_owned();
        let openid = client.send(request_openid_token::v3::Request::new(user)).await?;
        let json = json!({
            "access_token": openid.access_token,
            "token_type": openid.token_type.to_string(),
            "matrix_server_name": openid.matrix_server_name,
            "expires_in": openid.expires_in.as_secs(),
        });
        let lasts = openid.expires_in.saturating_sub(Duration::from_secs(60));
        *token = Some((json.clone(), Instant::now() + lasts));
        Ok(json)
    }

    /// Asks the counter at `url` to `action` (register, vote, end, tally)
    /// on a poll.
    pub async fn ask(&self, client: &Client, url: &str, action: &str, room_id: &str, event_id: &str, mut body: Value) -> Result<Value> {
        if !url.starts_with("https://") && !url.starts_with("http://localhost") && !url.starts_with("http://127.0.0.1") {
            return Err(Error::Invalid("That poll's counter isn't a safe address.".into()));
        }
        body["room_id"] = json!(room_id);
        body["event_id"] = json!(event_id);
        body["openid_token"] = self.get(client).await?;
        let failed = |e: matrix_sdk::reqwest::Error| Error::Timeline(format!("the poll's counter: {e}"));
        let response = matrix_sdk::reqwest::Client::new()
            .post(format!("{}/{action}", url.trim_end_matches('/')))
            .header("Content-Type", "application/json")
            .timeout(Duration::from_secs(15))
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

    pub async fn tally(&self, client: &Client, url: &str, room_id: &str, event_id: &str) -> Result<Tally> {
        Ok(Tally::of(&self.ask(client, url, "tally", room_id, event_id, json!({})).await?))
    }

    pub async fn vote(&self, client: &Client, url: &str, room_id: &str, event_id: &str, answers: &[String]) -> Result<Tally> {
        Ok(Tally::of(&self.ask(client, url, "vote", room_id, event_id, json!({ "answers": answers })).await?))
    }

    pub async fn end(&self, client: &Client, url: &str, room_id: &str, event_id: &str) -> Result<Tally> {
        Ok(Tally::of(&self.ask(client, url, "end", room_id, event_id, json!({})).await?))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn tallies_hidden_or_shown() {
        let shown = Tally::of(&json!({"answers": {"a1": 2, "a2": 0}, "voters": 2, "ended": false, "mine": ["a1"]}));
        assert_eq!(shown.answers.as_ref().and_then(|a| a.get("a1")), Some(&2));
        assert_eq!((shown.voters, shown.ended, shown.mine.as_slice()), (2, false, &["a1".to_owned()][..]));
        let hidden = Tally::of(&json!({"answers": null, "voters": 3, "ended": false, "mine": []}));
        assert_eq!((hidden.answers, hidden.voters), (None, 3));
    }
}
