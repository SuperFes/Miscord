//! AutoMod and the join gate: a server's rules, written in its settings and
//! kept in its own state, which a bot of the homeserver's enforces (Miscord's
//! server in a box has one, offered under a server's Bots as AutoMod; see
//! `box/automod`).
//!
//! - [`AUTOMOD`]: what messages may say. Each rule finds something (words,
//!   phrases, links, invites, mass mentions) and does something about it:
//!   deletes the message, warns its sender, or tells the alert channel.
//! - [`JOIN_GATE`]: newcomers read the server's rules and agree before they
//!   can post, maybe waiting a while too, as Discord's membership screening.
//!   Agreeing is a field in their own membership of the server ([`AGREED`]),
//!   which anyone may set on themselves; the bot deletes what's posted
//!   before. Miscord keeps its own users from posting until then.

use matrix_sdk::Room;
use matrix_sdk::deserialized_responses::RawAnySyncOrStrippedState;
use matrix_sdk::ruma::events::StateEventType;
use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::session::{Error, Result};

pub const AUTOMOD: &str = "com.miscord.automod";
pub const JOIN_GATE: &str = "com.miscord.join_gate";
/// In a member's own `m.room.member` of the server: the version of the
/// join gate's rules they agreed to.
pub const AGREED: &str = "com.miscord.agreed";

/// What a rule looks for.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "snake_case")]
pub enum RuleKind {
    /// Whole words, or globs with `*`, or phrases.
    #[default]
    Words,
    /// Regular expressions.
    Patterns,
    /// Links to anywhere but the allowed domains.
    Links,
    /// Invites to other servers, Matrix rooms and chat apps.
    Invites,
    /// More than `max` people (or @room) mentioned.
    Mentions,
}

/// What a rule does with a message that breaks it.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "snake_case")]
pub enum RuleAction {
    /// Deletes it (and tells the alert channel).
    #[default]
    Block,
    /// Replies to it, saying it breaks a rule.
    Warn,
    /// Only tells the alert channel.
    Alert,
}

fn yes() -> bool {
    true
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, Default)]
pub struct Rule {
    #[serde(default)]
    pub name: String,
    #[serde(default)]
    pub kind: RuleKind,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub words: Vec<String>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub patterns: Vec<String>,
    /// Domains links may go to, for [`RuleKind::Links`].
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub allow: Vec<String>,
    /// Mentions allowed, for [`RuleKind::Mentions`].
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub max: Option<u32>,
    #[serde(default)]
    pub action: RuleAction,
    #[serde(default = "yes")]
    pub enabled: bool,
}

/// A server's AutoMod.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AutoMod {
    #[serde(default = "yes")]
    pub enabled: bool,
    #[serde(default)]
    pub rules: Vec<Rule>,
    /// Where it tells moderators what it did.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub alert_room: Option<String>,
}

impl Default for AutoMod {
    fn default() -> Self {
        Self { enabled: true, rules: Vec::new(), alert_room: None }
    }
}

/// A server's join gate.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct JoinGate {
    #[serde(default = "yes")]
    pub enabled: bool,
    /// The rules newcomers agree to, in Markdown.
    #[serde(default)]
    pub rules: String,
    /// Minutes a newcomer waits after joining before they can post.
    #[serde(default)]
    pub wait_minutes: u32,
    /// Goes up as the rules change, so everyone agrees again.
    #[serde(default = "first")]
    pub version: u32,
}

fn first() -> u32 {
    1
}

/// Where we stand with a server's join gate.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct GateStatus {
    pub rules: String,
    pub agreed: bool,
    /// Until when we wait, having agreed (ms since the epoch).
    pub wait_until: Option<u64>,
}

/// A state event's content in `room`, from the store.
pub(crate) async fn stored(room: &Room, kind: &str, key: &str) -> Option<(Value, Option<u64>)> {
    let raw = room.get_state_event(StateEventType::from(kind), key).await.ok()??;
    let json = match raw {
        RawAnySyncOrStrippedState::Sync(raw) => raw.json().get().to_owned(),
        RawAnySyncOrStrippedState::Stripped(raw) => raw.json().get().to_owned(),
    };
    let mut json: Value = serde_json::from_str(&json).ok()?;
    let ts = json["origin_server_ts"].as_u64();
    Some((json["content"].take(), ts))
}

/// A server's AutoMod from its event's content.
pub fn automod_from(content: Value) -> Option<AutoMod> {
    serde_json::from_value(content).ok()
}

/// A server's join gate from its event's content; none when taken away.
pub fn join_gate_from(content: Value) -> Option<JoinGate> {
    if content.as_object().is_none_or(|o| o.is_empty()) {
        return None;
    }
    serde_json::from_value(content).ok()
}

/// Keeps a server's AutoMod; rules without a name are given one. What was
/// kept, as the event's content.
pub async fn set_automod(server: &Room, mut config: AutoMod) -> Result<Value> {
    for rule in &mut config.rules {
        if rule.name.trim().is_empty() {
            rule.name = match rule.kind {
                RuleKind::Words => "Blocked words",
                RuleKind::Patterns => "Blocked phrases",
                RuleKind::Links => "Links",
                RuleKind::Invites => "Invites",
                RuleKind::Mentions => "Mass mentions",
            }
            .to_owned();
        }
        for pattern in &rule.patterns {
            if pattern.len() > 500 {
                return Err(Error::Invalid("A pattern can be 500 characters at most.".into()));
            }
        }
    }
    let content = serde_json::to_value(&config)?;
    server.send_state_event_raw(AUTOMOD, "", content.clone()).await?;
    Ok(content)
}

/// Keeps a server's join gate in place of `old`, or with `None` takes it
/// away. Changed rules go up a version, so everyone agrees to them again.
/// What was kept, as the event's content.
pub async fn set_join_gate(server: &Room, old: Option<JoinGate>, gate: Option<(String, u32)>) -> Result<Value> {
    let content = match gate {
        None => serde_json::json!({}),
        Some((rules, wait_minutes)) => {
            let rules = rules.trim().to_owned();
            if rules.is_empty() {
                return Err(Error::Invalid("Write the rules newcomers agree to.".into()));
            }
            let version = next_version(old.as_ref(), &rules);
            serde_json::to_value(JoinGate { enabled: true, rules, wait_minutes, version })?
        }
    };
    server.send_state_event_raw(JOIN_GATE, "", content.clone()).await?;
    Ok(content)
}

/// The version `rules` are kept as, after `old`.
fn next_version(old: Option<&JoinGate>, rules: &str) -> u32 {
    match old {
        Some(old) if old.rules == rules => old.version,
        Some(old) => old.version + 1,
        None => 1,
    }
}

/// Where we stand with `server`'s `gate`; `None` when it's off.
pub async fn status(server: &Room, gate: JoinGate) -> Option<GateStatus> {
    if !gate.enabled {
        return None;
    }
    let me = server.own_user_id().to_string();
    let (member, joined) = stored(server, "m.room.member", &me).await.unwrap_or((Value::Null, None));
    let agreed = member[AGREED].as_u64().is_some_and(|v| v >= u64::from(gate.version));
    let wait_until = match (gate.wait_minutes, joined) {
        (0, _) | (_, None) => None,
        (minutes, Some(joined)) => {
            let until = joined + u64::from(minutes) * 60_000;
            (until > crate::model::roles::now_ms()).then_some(until)
        }
    };
    Some(GateStatus { rules: gate.rules, agreed, wait_until })
}

/// Agrees to `server`'s join gate: its version goes in our membership
/// there, beside our name and picture.
pub async fn agree(server: &Room, gate: &JoinGate) -> Result<u32> {
    crate::profiles::edit_own_membership(server, |content| {
        content.insert(AGREED.into(), serde_json::json!(gate.version));
    })
    .await?;
    Ok(gate.version)
}

/// Where we keep which servers' rules we agreed to, by version, so an
/// agreement the homeserver drops from our membership (it rewrites them
/// when our name or picture changes) goes back by itself.
pub const AGREEMENTS: &str = "com.miscord.agreements";

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_what_the_bot_reads() {
        let config: AutoMod = serde_json::from_value(serde_json::json!({
            "rules": [{"kind": "mentions", "max": 3, "action": "warn"}, {"kind": "links", "allow": ["example.org"]}],
            "alert_room": "!mods:x",
        }))
        .unwrap();
        assert!(config.enabled);
        assert_eq!(config.rules[0].kind, RuleKind::Mentions);
        assert_eq!((config.rules[0].max, config.rules[0].action), (Some(3), RuleAction::Warn));
        assert_eq!(config.rules[1].action, RuleAction::Block, "blocks unless told otherwise");
        let json = serde_json::to_value(&config).unwrap();
        assert_eq!(json["rules"][1]["kind"], "links");
        assert!(json["rules"][1].get("words").is_none(), "empty lists left out");
    }
}
