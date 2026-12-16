//! Other chat apps, bridged in: WhatsApp, Signal, Telegram and Slack through
//! the homeserver's mautrix bridges (Miscord's server in a box has them with
//! `BRIDGES=` in its .env), found in the client well-known as
//! `com.miscord.bridges`, each name with the URL of its sign-in API (bridgev2's
//! provisioning API, `/_matrix/provision` behind the box's Caddy).
//!
//! We sign in to our own account on each, one step at a time as the bridge
//! asks: a code to scan with the phone, a phone number and the code sent to
//! it, a token. The bridge checks who we are with our own access token,
//! asking our homeserver, so it only ever answers for us. Once signed in,
//! the bridge brings that account's chats in as DMs and groups.

use std::collections::BTreeMap;

use matrix_sdk::Client;
use serde_json::{Value, json};

use crate::session::{Error, Result};

/// A bridge the homeserver offers: its name in the well-known (`whatsapp`)
/// and its sign-in API.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Offered {
    pub id: String,
    pub url: String,
}

/// A way of signing in that a bridge offers.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Flow {
    pub id: String,
    pub name: String,
    pub description: String,
}

/// An account of ours signed in on a bridge.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Login {
    pub id: String,
    /// As the app knows it: a phone number, a username.
    pub name: String,
    /// `CONNECTED`, `CONNECTING`, `BAD_CREDENTIALS`, `TRANSIENT_DISCONNECT`…
    pub state: String,
    /// Why, when it isn't connected.
    pub problem: Option<String>,
}

/// A bridge, and where we stand with it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Bridge {
    pub id: String,
    /// What the app is called: "WhatsApp".
    pub name: String,
    /// Its icon, an mxc:// URI, or empty.
    pub icon: String,
    pub flows: Vec<Flow>,
    pub logins: Vec<Login>,
}

/// Something to fill in, for a step that asks.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Field {
    pub id: String,
    /// `phone_number`, `password`, `2fa_code`, `token`, `email`, `username`,
    /// `url`, `domain`, `select`, `captcha_code`.
    pub kind: String,
    pub name: String,
    pub description: String,
    pub default_value: String,
    pub optional: bool,
    /// A regular expression the value must match, or empty.
    pub pattern: String,
    /// For `select`.
    pub options: Vec<String>,
}

/// What signing in asks of us next.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Ask {
    /// Fill these in.
    Fields(Vec<Field>),
    /// Show this, and wait: `qr` (data to make a QR code of), `code` (to
    /// type in on the phone), `emoji`, or `nothing` (just wait).
    Show {
        kind: String,
        data: String,
        image_url: String,
    },
    /// Signed in, as this login.
    Done { login_id: String },
    /// A step Miscord can't do here (a web page's cookies, a passkey): the
    /// bridge's own chat can.
    Unsupported { kind: String },
}

/// A step of signing in.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Step {
    /// The sign-in under way, for the next step.
    pub process: String,
    pub step_id: String,
    /// What the bridge says to do.
    pub instructions: String,
    pub ask: Ask,
}

/// The bridges the homeserver offers, by name.
pub async fn offered(client: &Client) -> Vec<Offered> {
    let found = crate::calls::from_well_known(client, |json| {
        json.get("com.miscord.bridges")
            .filter(|b| b.is_object())
            .map(Value::to_string)
    })
    .await;
    parse_offered(found.as_deref().unwrap_or("{}"))
}

fn parse_offered(json: &str) -> Vec<Offered> {
    let Ok(map) = serde_json::from_str::<BTreeMap<String, Value>>(json) else {
        return vec![];
    };
    map.into_iter()
        .filter_map(|(id, v)| {
            let url = v["url"].as_str()?.trim_end_matches('/').to_owned();
            (url.starts_with("https://") || url.starts_with("http://")).then_some(Offered { id, url })
        })
        .collect()
}

async fn url_of(client: &Client, bridge: &str) -> Result<String> {
    offered(client)
        .await
        .into_iter()
        .find(|b| b.id == bridge)
        .map(|b| b.url)
        .ok_or_else(|| Error::Invalid("Your server doesn't bridge that app.".into()))
}

/// Asks the bridge, as us: `path` under its sign-in API.
async fn ask(
    client: &Client,
    bridge: &str,
    method: &str,
    path: &[&str],
    body: Option<Value>,
    wait: bool,
) -> Result<Value> {
    let base = url_of(client, bridge).await?;
    let user = client.user_id().ok_or(Error::NotLoggedIn)?.to_string();
    let token = client.access_token().ok_or(Error::NotLoggedIn)?;
    // A code to scan waits until it's scanned, or the bridge gives up on it.
    let limit = std::time::Duration::from_secs(if wait { 330 } else { 60 });
    let http = crate::net::builder()
        .timeout(limit)
        .read_timeout(limit)
        .build()
        .map_err(|e| Error::Timeline(format!("bridge: {e}")))?;
    let failed = |e: matrix_sdk::reqwest::Error| Error::Timeline(format!("bridge: {e}"));
    let mut url = matrix_sdk::reqwest::Url::parse(&base).map_err(|e| Error::Invalid(format!("bridge: {e}")))?;
    // Each part as one segment, escaped: IDs come from the bridge.
    url.path_segments_mut()
        .map_err(|()| Error::Invalid("Your server's bridge for that app has no web address.".into()))?
        .pop_if_empty()
        .push("v3")
        .extend(path);
    url.query_pairs_mut().append_pair("user_id", &user);
    let request = match method {
        "GET" => http.get(url),
        _ => http
            .post(url)
            .header("Content-Type", "application/json")
            .body(body.unwrap_or(json!({})).to_string()),
    };
    let response = request.bearer_auth(token).send().await.map_err(failed)?;
    let status = response.status();
    let json: Value = serde_json::from_slice(&response.bytes().await.map_err(failed)?).unwrap_or(Value::Null);
    if !status.is_success() {
        return Err(Error::Invalid(
            json["error"].as_str().map_or_else(|| status.to_string(), str::to_owned),
        ));
    }
    Ok(json)
}

fn text(json: &Value, key: &str) -> String {
    json[key].as_str().unwrap_or_default().to_owned()
}

fn flows(json: &Value) -> Vec<Flow> {
    json.as_array()
        .into_iter()
        .flatten()
        .map(|f| Flow {
            id: text(f, "id"),
            name: text(f, "name"),
            description: text(f, "description"),
        })
        .filter(|f| !f.id.is_empty())
        .collect()
}

fn parse_bridge(id: &str, json: &Value) -> Bridge {
    let network = &json["network"];
    Bridge {
        id: id.to_owned(),
        name: network["displayname"]
            .as_str()
            .filter(|n| !n.is_empty())
            .unwrap_or(id)
            .to_owned(),
        icon: text(network, "network_icon"),
        flows: flows(&json["login_flows"]),
        logins: json["logins"]
            .as_array()
            .into_iter()
            .flatten()
            .map(|l| {
                let state = &l["state"];
                let name = [
                    &l["name"],
                    &l["profile"]["phone"],
                    &l["profile"]["username"],
                    &l["profile"]["name"],
                ]
                .into_iter()
                .find_map(|v| v.as_str().filter(|s| !s.is_empty()))
                .unwrap_or_default()
                .to_owned();
                Login {
                    id: text(l, "id"),
                    name,
                    state: state["state_event"].as_str().unwrap_or("UNKNOWN").to_owned(),
                    problem: state["message"]
                        .as_str()
                        .or(state["error"].as_str())
                        .filter(|m| !m.is_empty())
                        .map(str::to_owned),
                }
            })
            .collect(),
    }
}

fn parse_step(json: &Value) -> Step {
    let field = |f: &Value| Field {
        id: text(f, "id"),
        kind: text(f, "type"),
        name: text(f, "name"),
        description: text(f, "description"),
        default_value: text(f, "default_value"),
        optional: f["optional"].as_bool().unwrap_or(false),
        pattern: text(f, "pattern"),
        options: f["options"]
            .as_array()
            .into_iter()
            .flatten()
            .filter_map(|o| o.as_str().map(str::to_owned))
            .collect(),
    };
    let kind = text(json, "type");
    let ask = match kind.as_str() {
        "user_input" => Ask::Fields(
            json["user_input"]["fields"]
                .as_array()
                .into_iter()
                .flatten()
                .map(field)
                .collect(),
        ),
        "display_and_wait" => {
            let d = &json["display_and_wait"];
            Ask::Show {
                kind: text(d, "type"),
                data: text(d, "data"),
                image_url: text(d, "image_url"),
            }
        }
        "complete" => Ask::Done {
            login_id: text(&json["complete"], "user_login_id"),
        },
        _ => Ask::Unsupported { kind },
    };
    Step {
        process: text(json, "login_id"),
        step_id: text(json, "step_id"),
        instructions: text(json, "instructions"),
        ask,
    }
}

/// `bridge` and our accounts on it.
pub async fn status(client: &Client, bridge: &str) -> Result<Bridge> {
    Ok(parse_bridge(
        bridge,
        &ask(client, bridge, "GET", &["whoami"], None, false).await?,
    ))
}

/// Starts signing in to `bridge` the way `flow` does.
pub async fn start(client: &Client, bridge: &str, flow: &str) -> Result<Step> {
    Ok(parse_step(
        &ask(client, bridge, "POST", &["login", "start", flow], None, false).await?,
    ))
}

/// Answers a step that asked for `values` (by field ID).
pub async fn answer(client: &Client, bridge: &str, step: &Step, values: BTreeMap<String, String>) -> Result<Step> {
    let path = ["login", "step", &step.process, &step.step_id, "user_input"];
    Ok(parse_step(
        &ask(client, bridge, "POST", &path, Some(json!(values)), false).await?,
    ))
}

/// Waits for a step that showed something to be done with (a code
/// scanned): the next step.
pub async fn wait(client: &Client, bridge: &str, step: &Step) -> Result<Step> {
    let path = ["login", "step", &step.process, &step.step_id, "display_and_wait"];
    Ok(parse_step(&ask(client, bridge, "POST", &path, None, true).await?))
}

/// Gives up signing in.
pub async fn cancel(client: &Client, bridge: &str, process: &str) -> Result<()> {
    ask(client, bridge, "POST", &["login", "cancel", process], None, false).await?;
    Ok(())
}

/// Signs `login` out of the bridge: its chats stop coming.
pub async fn log_out(client: &Client, bridge: &str, login: &str) -> Result<()> {
    ask(client, bridge, "POST", &["logout", login], None, false).await?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_offered_bridges_come_from_the_well_known() {
        let offered = parse_offered(
            r#"{"whatsapp":{"url":"https://matrix.example.org/bridges/whatsapp/"},"signal":{"url":"javascript:x"},"slack":{}}"#,
        );
        assert_eq!(
            offered,
            vec![Offered {
                id: "whatsapp".into(),
                url: "https://matrix.example.org/bridges/whatsapp".into()
            }]
        );
        assert!(parse_offered("[]").is_empty());
    }

    #[test]
    fn a_bridge_and_our_accounts_on_it() {
        let json = json!({
            "network": {"displayname": "WhatsApp", "network_icon": "mxc://maunium.net/whatsapp"},
            "login_flows": [{"id": "qr", "name": "QR", "description": "Scan a QR code"}, {"name": "no id"}],
            "logins": [
                {"id": "123", "name": "", "profile": {"phone": "+15550100"}, "state": {"state_event": "CONNECTED"}},
                {"id": "456", "name": "Work", "state": {"state_event": "BAD_CREDENTIALS", "message": "Logged out from phone"}},
            ],
        });
        let bridge = parse_bridge("whatsapp", &json);
        assert_eq!(bridge.name, "WhatsApp");
        assert_eq!(
            bridge.flows,
            vec![Flow {
                id: "qr".into(),
                name: "QR".into(),
                description: "Scan a QR code".into()
            }]
        );
        assert_eq!(bridge.logins[0].name, "+15550100");
        assert_eq!(bridge.logins[0].problem, None);
        assert_eq!(bridge.logins[1].state, "BAD_CREDENTIALS");
        assert_eq!(bridge.logins[1].problem.as_deref(), Some("Logged out from phone"));
        assert_eq!(parse_bridge("signal", &json!({})).name, "signal");
    }

    #[test]
    fn each_kind_of_step() {
        let qr = parse_step(&json!({
            "login_id": "p1", "type": "display_and_wait", "step_id": "fi.mau.whatsapp.login.qr",
            "instructions": "Scan the QR code", "display_and_wait": {"type": "qr", "data": "2@abc"},
        }));
        assert_eq!(qr.process, "p1");
        assert_eq!(
            qr.ask,
            Ask::Show {
                kind: "qr".into(),
                data: "2@abc".into(),
                image_url: String::new()
            }
        );
        let phone = parse_step(&json!({
            "login_id": "p2", "type": "user_input", "step_id": "phone",
            "user_input": {"fields": [{"type": "phone_number", "id": "phone", "name": "Phone number", "pattern": "^\\+\\d+$"}]},
        }));
        let Ask::Fields(fields) = phone.ask else {
            panic!("fields")
        };
        assert_eq!(
            (fields[0].kind.as_str(), fields[0].pattern.as_str()),
            ("phone_number", "^\\+\\d+$")
        );
        let done = parse_step(&json!({"login_id": "p1", "type": "complete", "complete": {"user_login_id": "123"}}));
        assert_eq!(done.ask, Ask::Done { login_id: "123".into() });
        let cookies = parse_step(&json!({"login_id": "p3", "type": "cookies"}));
        assert_eq!(cookies.ask, Ask::Unsupported { kind: "cookies".into() });
    }
}
