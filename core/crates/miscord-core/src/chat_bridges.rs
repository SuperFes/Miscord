//! Other chat apps, bridged in: WhatsApp, Signal, Telegram, Slack and Google
//! Messages (texts from an Android phone) through the homeserver's mautrix
//! bridges (Miscord's server in a box has them with `BRIDGES=` in its .env),
//! found in the client well-known as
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
    /// The space the bridge keeps this login's chats in, if any.
    pub space: Option<String>,
}

impl Login {
    /// Working, or on its way to: not signed out or broken.
    pub fn working(&self) -> bool {
        matches!(self.state.as_str(), "CONNECTED" | "CONNECTING" | "BACKFILLING" | "TRANSIENT_DISCONNECT")
    }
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
    /// The bridge's bot, whose people it names after it (`gmessages_…` for
    /// `@gmessagesbot`); empty when it didn't say.
    pub bot: String,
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
    /// For a step done on a web page: the cookie the value is, and its
    /// site (`d`, `slack.com`), or empty.
    pub cookie: String,
    pub cookie_domain: String,
    /// The page's local storage key the value is in, or empty.
    pub local_storage: String,
    /// Found by the step's script rather than a cookie: the bridge's name
    /// for it (`fi.mau.gmessages.botguard_token`), or empty.
    pub special: String,
}

/// A cookie a web page's step has the browser hold before it opens the
/// page, to carry on a sign-in begun elsewhere.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PageCookie {
    pub name: String,
    pub value: String,
    pub domain: String,
    pub path: String,
    pub secure: bool,
    pub http_only: bool,
}

/// How a step done on a web page is done: the page, and what the browser
/// running it needs.
#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct Page {
    /// Run at the start of every page, before its own scripts.
    pub init_script: String,
    pub cookies: Vec<PageCookie>,
    /// Run without being shown: a check the page makes by itself.
    pub hidden: bool,
    /// The step can't be done without running its script.
    pub script_required: bool,
    /// A regular expression the page's address matches once it's done, or
    /// empty.
    pub done_at: String,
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
    /// Sign in on this web page, then hand over what it left behind (a
    /// token, a cookie). Miscord can't open the page itself yet, so these are
    /// copied from a browser's developer tools; `script`, run in the page's
    /// console, finds what it can.
    Cookies { url: String, script: String, fields: Vec<Field>, page: Page },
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
    ask_with(client, bridge, method, path, &[], body, wait).await
}

/// [`ask`], with `query` added to the address.
async fn ask_with(
    client: &Client,
    bridge: &str,
    method: &str,
    path: &[&str],
    query: &[(&str, &str)],
    body: Option<Value>,
    wait: bool,
) -> Result<Value> {
    let base = url_of(client, bridge).await?;
    let user = client.user_id().ok_or(Error::NotLoggedIn)?.to_string();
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
    url.query_pairs_mut().append_pair("user_id", &user).extend_pairs(query);
    let body = body.unwrap_or(json!({})).to_string();
    let (status, json) = crate::net::send_authed(client, |token| {
        match method {
            "GET" => http.get(url.clone()),
            _ => http.post(url.clone()).header("Content-Type", "application/json").body(body.clone()),
        }
        .bearer_auth(token)
    })
    .await
    .map_err(|e| e.into_error(failed))?;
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
        bot: text(json, "bridge_bot"),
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
                    space: l["space_room"].as_str().filter(|s| !s.is_empty()).map(str::to_owned),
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
        cookie: String::new(),
        cookie_domain: String::new(),
        local_storage: String::new(),
        special: String::new(),
    };
    // A web page's: named only by ID, required unless it says not, and
    // found where its sources say.
    let cookie_field = |f: &Value| {
        let id = text(f, "id");
        let mut name = id.replace('_', " ");
        if let Some(first) = name.get(..1) {
            name = first.to_uppercase() + &name[1..];
        }
        let source = |kind: &str| {
            f["sources"]
                .as_array()
                .into_iter()
                .flatten()
                .find(|s| s["type"] == kind)
        };
        let cookie = source("cookie");
        Field {
            kind: "cookie".into(),
            name,
            description: String::new(),
            default_value: String::new(),
            optional: !f["required"].as_bool().unwrap_or(false),
            pattern: text(f, "pattern"),
            options: vec![],
            cookie: cookie.map(|c| text(c, "name")).unwrap_or_default(),
            cookie_domain: cookie.map(|c| text(c, "cookie_domain")).unwrap_or_default(),
            local_storage: source("local_storage").map(|c| text(c, "name")).unwrap_or_default(),
            special: source("special").map(|c| text(c, "name")).unwrap_or_default(),
            id,
        }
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
        "cookies" if json["cookies"]["fields"].as_array().is_some_and(|f| !f.is_empty()) => {
            let c = &json["cookies"];
            Ask::Cookies {
                url: text(c, "url"),
                script: text(c, "extract_js"),
                fields: c["fields"].as_array().into_iter().flatten().map(cookie_field).collect(),
                page: Page {
                    init_script: text(c, "init_js"),
                    cookies: c["initial_cookies"]
                        .as_array()
                        .into_iter()
                        .flatten()
                        .map(|k| PageCookie {
                            name: text(k, "name"),
                            value: text(k, "value"),
                            domain: text(k, "domain"),
                            path: text(k, "path"),
                            secure: k["secure"].as_bool().unwrap_or(false),
                            http_only: k["http_only"].as_bool().unwrap_or(false),
                        })
                        .collect(),
                    hidden: c["hidden"].as_bool().unwrap_or(false),
                    script_required: c["js_required"].as_bool().unwrap_or(false),
                    done_at: text(c, "wait_for_url_pattern"),
                },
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
/// `again` is a login to sign back in, rather than a new one.
pub async fn start(client: &Client, bridge: &str, flow: &str, again: Option<&str>) -> Result<Step> {
    let query: &[(&str, &str)] = match again {
        Some(login) => &[("login_id", login)],
        None => &[],
    };
    Ok(parse_step(
        &ask_with(client, bridge, "POST", &["login", "start", flow], query, None, false).await?,
    ))
}

/// Answers a step that asked for `values` (by field ID).
pub async fn answer(client: &Client, bridge: &str, step: &Step, values: BTreeMap<String, String>) -> Result<Step> {
    let path = ["login", "step", &step.process, &step.step_id, "user_input"];
    Ok(parse_step(
        &ask(client, bridge, "POST", &path, Some(json!(values)), false).await?,
    ))
}

/// Answers a web page's step with what it left behind, by field ID.
pub async fn answer_cookies(
    client: &Client,
    bridge: &str,
    step: &Step,
    values: BTreeMap<String, String>,
) -> Result<Step> {
    let path = ["login", "step", &step.process, &step.step_id, "cookies"];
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

/// The chats `bridge` brought in that we're still in: its logins' spaces
/// and what they hold, and rooms with its people (its bot, or those it
/// names after it, as `gmessages_…`), its DMs most of all.
pub async fn chats(client: &Client, bridge: &str) -> Result<Vec<matrix_sdk::ruma::OwnedRoomId>> {
    let b = status(client, bridge).await?;
    let Ok(bot) = matrix_sdk::ruma::UserId::parse(&b.bot) else {
        return Ok(Vec::new());
    };
    let prefix = bot.localpart().strip_suffix("bot").map(|n| format!("{}_", n.trim_end_matches('_')));
    let theirs = |user: &matrix_sdk::ruma::UserId| {
        user == bot
            || (user.server_name() == bot.server_name()
                && prefix.as_deref().is_some_and(|p| p.len() > 1 && user.localpart().starts_with(p)))
    };
    let mut spaces = std::collections::BTreeSet::new();
    let mut held = std::collections::BTreeSet::new();
    for space in b.logins.iter().filter_map(|l| l.space.as_deref()) {
        let Ok(id) = matrix_sdk::ruma::RoomId::parse(space) else { continue };
        if let Some(room) = client.get_room(&id) {
            held.extend(crate::snapshot::children(&room).await.into_iter().map(|c| c.room_id));
        }
        spaces.insert(id);
    }
    let mut found = Vec::new();
    for room in client.joined_rooms() {
        let id = room.room_id();
        if spaces.contains(id) {
            continue;
        }
        let dm_with_theirs = room.direct_targets().iter().any(|t| t.as_user_id().is_some_and(theirs));
        let heroes = room.clone_info().heroes().iter().any(|h| theirs(&h.user_id));
        let bot_in = !dm_with_theirs
            && !heroes
            && !held.contains(id.as_str())
            && room.get_member_no_sync(&bot).await.ok().flatten().is_some_and(|m| {
                matches!(m.membership(), matrix_sdk::ruma::events::room::member::MembershipState::Join)
            });
        if dm_with_theirs || heroes || bot_in || held.contains(id.as_str()) {
            found.push(id.to_owned());
        }
    }
    // The spaces last, once what's in them is gone.
    found.extend(spaces.into_iter().filter(|id| client.get_room(id).is_some_and(|r| r.state() == matrix_sdk::RoomState::Joined)));
    Ok(found)
}

/// Leaves (and forgets) every chat [`chats`] finds; how many were left.
pub async fn leave_chats(client: &Client, bridge: &str) -> Result<u32> {
    let mut left = 0;
    for id in chats(client, bridge).await? {
        let Some(room) = client.get_room(&id) else { continue };
        match room.leave().await {
            Ok(()) => {
                left += 1;
                if let Err(e) = room.forget().await {
                    tracing::debug!(room = %id, "left a bridged chat but couldn't forget it: {e}");
                }
            }
            Err(e) => tracing::warn!(room = %id, "couldn't leave a bridged chat: {e}"),
        }
    }
    Ok(left)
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
                {"id": "123", "name": "", "profile": {"phone": "+15550100"}, "state": {"state_event": "CONNECTED"}, "space_room": "!space:example.org"},
                {"id": "456", "name": "Work", "state": {"state_event": "BAD_CREDENTIALS", "message": "Logged out from phone"}},
            ],
            "bridge_bot": "@whatsappbot:example.org",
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
        assert_eq!(bridge.bot, "@whatsappbot:example.org");
        assert_eq!(bridge.logins[0].space.as_deref(), Some("!space:example.org"));
        assert_eq!(bridge.logins[1].space, None);
        assert!(bridge.logins[0].working());
        assert!(!bridge.logins[1].working(), "signed out");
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
        let empty = parse_step(&json!({"login_id": "p3", "type": "cookies"}));
        assert_eq!(empty.ask, Ask::Unsupported { kind: "cookies".into() });
        let slack = parse_step(&json!({
            "login_id": "p4", "type": "cookies", "step_id": "fi.mau.slack.login.enter_auth_token",
            "cookies": {"url": "https://slack.com/signin", "extract_js": "new Promise(r => r({}))", "fields": [
                {"id": "auth_token", "pattern": "^xoxc-.+$", "required": true,
                 "sources": [{"name": "fi.mau.slack.auth_token", "type": "special"}]},
                {"id": "cookie_token", "pattern": "^xoxd-[a-zA-Z0-9/+=]+$", "required": true,
                 "sources": [{"cookie_domain": "slack.com", "name": "d", "type": "cookie"}]},
            ]},
        }));
        let Ask::Cookies { url, script, fields, page } = slack.ask else {
            panic!("cookies")
        };
        assert_eq!(page, Page::default());
        assert_eq!((url.as_str(), script.as_str()), ("https://slack.com/signin", "new Promise(r => r({}))"));
        assert_eq!(
            fields.iter().map(|f| (f.name.as_str(), f.optional, f.cookie.as_str(), f.cookie_domain.as_str())).collect::<Vec<_>>(),
            [("Auth token", false, "", ""), ("Cookie token", false, "d", "slack.com")]
        );
        assert_eq!(fields[0].special, "fi.mau.slack.auth_token");
        // Google Messages' check, run unseen on a page with the cookies
        // already given.
        let check = parse_step(&json!({
            "login_id": "p5", "type": "cookies", "step_id": "fi.mau.gmessages.botguard",
            "cookies": {
                "url": "https://messages.google.com/web/config", "extract_js": "(async () => ({}))()",
                "hidden": true, "js_required": true, "user_agent_hints": ["native"],
                "initial_cookies": [
                    {"name": "SID", "value": "s", "domain": ".google.com", "secure": false, "http_only": false},
                    {"name": "OSID", "value": "o", "domain": "messages.google.com", "secure": true, "http_only": true},
                ],
                "fields": [{"id": "botguard_token", "required": true,
                    "sources": [{"type": "special", "name": "fi.mau.gmessages.botguard_token"}]}],
            },
        }));
        let Ask::Cookies { page, fields, .. } = check.ask else {
            panic!("cookies")
        };
        assert!(page.hidden && page.script_required);
        assert_eq!(page.cookies.len(), 2);
        assert_eq!(
            (page.cookies[1].domain.as_str(), page.cookies[1].secure, page.cookies[1].http_only),
            ("messages.google.com", true, true)
        );
        assert_eq!((fields[0].id.as_str(), fields[0].special.as_str()), ("botguard_token", "fi.mau.gmessages.botguard_token"));
    }
}
