//! Who may invite us, kept where the homeserver looks, so it can turn the
//! rest away before they reach us:
//!
//! - [`BLOCKING`] (MSC4380, `m.invite_permission_config`): all or nothing,
//!   `{"default_action": "block"}`. Synapse always honours it, and it comes
//!   before the lists below, so it's left empty unless it's "nobody".
//! - [`FILTERING`] (MSC4155, still unstable): lists of people and servers
//!   allowed, ignored or blocked, the first match winning, people before
//!   servers. Synapse honours it only with `msc4155_enabled` turned on.
//!
//! Neither is advertised, so whatever still arrives against them is kept
//! with the message requests, quietly, rather than shown as an invite.

use matrix_sdk::Client;
use matrix_sdk::ruma::UserId;
use serde::Serialize;
use serde_json::{Value, json};

pub const BLOCKING: &str = "m.invite_permission_config";
pub const FILTERING: &str = "org.matrix.msc4155.invite_permission_config";

/// Who may invite us, as Settings offers it.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum InviteMode {
    Anyone,
    /// Only the people and servers listed.
    Chosen,
    Nobody,
    /// Lists another app made that aren't one of these; kept as they are
    /// until changed here.
    Custom,
}

/// The rules, as kept.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Rules {
    pub block_all: bool,
    pub allowed_users: Vec<String>,
    pub ignored_users: Vec<String>,
    pub blocked_users: Vec<String>,
    pub allowed_servers: Vec<String>,
    pub ignored_servers: Vec<String>,
    pub blocked_servers: Vec<String>,
}

fn strings(value: &Value) -> Vec<String> {
    value
        .as_array()
        .map(|list| {
            list.iter()
                .filter_map(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}

impl Rules {
    /// From the two events' contents.
    pub fn parse(blocking: &Value, filtering: &Value) -> Self {
        // MSC4155 says `"enabled": false` switches its lists off.
        let lists = if filtering["enabled"] == json!(false) {
            &Value::Null
        } else {
            filtering
        };
        Self {
            block_all: blocking["default_action"] == "block",
            allowed_users: strings(&lists["allowed_users"]),
            ignored_users: strings(&lists["ignored_users"]),
            blocked_users: strings(&lists["blocked_users"]),
            allowed_servers: strings(&lists["allowed_servers"]),
            ignored_servers: strings(&lists["ignored_servers"]),
            blocked_servers: strings(&lists["blocked_servers"]),
        }
    }

    /// Who may invite us, as Settings shows it.
    pub fn mode(&self) -> InviteMode {
        let others =
            !self.ignored_users.is_empty() || !self.blocked_users.is_empty() || !self.ignored_servers.is_empty();
        if self.block_all {
            InviteMode::Nobody
        } else if others || !(self.blocked_servers.is_empty() || self.blocked_servers == ["*"]) {
            InviteMode::Custom
        } else if self.blocked_servers == ["*"] {
            InviteMode::Chosen
        } else {
            // Allowed lists with nothing turned away let everyone through.
            InviteMode::Anyone
        }
    }

    /// The rules for `mode`, with `users` and `servers` allowed for
    /// [`InviteMode::Chosen`].
    pub fn chosen(mode: InviteMode, users: Vec<String>, servers: Vec<String>) -> Self {
        let tidy = |list: Vec<String>| {
            let mut list: Vec<String> = list
                .into_iter()
                .map(|s| s.trim().to_owned())
                .filter(|s| !s.is_empty())
                .collect();
            list.sort();
            list.dedup();
            list
        };
        match mode {
            InviteMode::Nobody => Self {
                block_all: true,
                blocked_servers: vec!["*".into()],
                ..Self::default()
            },
            InviteMode::Chosen => Self {
                allowed_users: tidy(users),
                allowed_servers: tidy(servers),
                blocked_servers: vec!["*".into()],
                ..Self::default()
            },
            InviteMode::Anyone | InviteMode::Custom => Self::default(),
        }
    }

    /// The two events' contents.
    pub fn contents(&self) -> (Value, Value) {
        let blocking = if self.block_all {
            json!({"default_action": "block"})
        } else {
            json!({})
        };
        let mut filtering = serde_json::Map::new();
        for (key, list) in [
            ("allowed_users", &self.allowed_users),
            ("ignored_users", &self.ignored_users),
            ("blocked_users", &self.blocked_users),
            ("allowed_servers", &self.allowed_servers),
            ("ignored_servers", &self.ignored_servers),
            ("blocked_servers", &self.blocked_servers),
        ] {
            if !list.is_empty() {
                filtering.insert(key.into(), json!(list));
            }
        }
        (blocking, Value::Object(filtering))
    }

    /// Whether an invite from `sender` gets through, as the homeserver
    /// would judge it.
    pub fn allows(&self, sender: &UserId) -> bool {
        if self.block_all {
            return false;
        }
        let user = sender.as_str();
        for (list, allow) in [
            (&self.allowed_users, true),
            (&self.ignored_users, false),
            (&self.blocked_users, false),
        ] {
            if list.iter().any(|g| glob(g, user)) {
                return allow;
            }
        }
        // The server's name without a port.
        let server = sender.server_name().host();
        for (list, allow) in [
            (&self.allowed_servers, true),
            (&self.ignored_servers, false),
            (&self.blocked_servers, false),
        ] {
            if list.iter().any(|g| glob(g, server)) {
                return allow;
            }
        }
        true
    }
}

/// `*` for any run of characters, `?` for any one, as Matrix's globs.
pub fn glob(pattern: &str, text: &str) -> bool {
    let (p, t): (Vec<char>, Vec<char>) = (pattern.chars().collect(), text.chars().collect());
    let (mut pi, mut ti) = (0, 0);
    let mut star: Option<(usize, usize)> = None;
    while ti < t.len() {
        if pi < p.len() && (p[pi] == '?' || p[pi] == t[ti]) {
            pi += 1;
            ti += 1;
        } else if pi < p.len() && p[pi] == '*' {
            star = Some((pi, ti));
            pi += 1;
        } else if let Some((sp, st)) = star {
            pi = sp + 1;
            ti = st + 1;
            star = Some((sp, st + 1));
        } else {
            return false;
        }
    }
    while pi < p.len() && p[pi] == '*' {
        pi += 1;
    }
    pi == p.len()
}

/// Our rules as the store has them from sync.
pub async fn stored(client: &Client) -> Rules {
    let read = async |kind: &str| -> Value {
        client
            .account()
            .account_data_raw(kind.into())
            .await
            .ok()
            .flatten()
            .and_then(|raw| serde_json::from_str(raw.json().get()).ok())
            .unwrap_or_default()
    };
    Rules::parse(&read(BLOCKING).await, &read(FILTERING).await)
}

/// Our rules as the homeserver has them now.
pub async fn fetched(client: &Client) -> Rules {
    Rules::parse(
        &crate::notes::account_json(client, BLOCKING).await,
        &crate::notes::account_json(client, FILTERING).await,
    )
}

/// Keeps `rules` in both events.
pub async fn keep(client: &Client, rules: &Rules) -> crate::session::Result<()> {
    let (blocking, filtering) = rules.contents();
    for (kind, content) in [(FILTERING, filtering), (BLOCKING, blocking)] {
        let raw = matrix_sdk::ruma::serde::Raw::new(&content)?.cast_unchecked();
        client.account().set_account_data_raw(kind.into(), raw).await?;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use matrix_sdk::ruma::user_id;

    #[test]
    fn globs_match_as_matrix_does() {
        assert!(glob("*", "anything"));
        assert!(glob("@*:example.org", "@ann:example.org"));
        assert!(!glob("@*:example.org", "@ann:example.org.evil"));
        assert!(glob("*.example.org", "chat.example.org"));
        assert!(glob("@?nn:x", "@ann:x"));
        assert!(!glob("@?nn:x", "@annn:x"));
        assert!(glob("a*b*c", "aXXbYYc"));
        assert!(!glob("a*b*c", "aXXbYY"));
    }

    #[test]
    fn chosen_people_and_servers_get_through_and_nobody_else() {
        let rules = Rules::chosen(InviteMode::Chosen, vec!["@ann:x.org".into()], vec!["miscord.me".into()]);
        assert_eq!(rules.mode(), InviteMode::Chosen);
        assert!(rules.allows(user_id!("@ann:x.org")));
        assert!(rules.allows(user_id!("@bob:miscord.me")));
        assert!(!rules.allows(user_id!("@eve:x.org")));
        let (blocking, filtering) = rules.contents();
        assert_eq!(
            blocking,
            json!({}),
            "left empty, or Synapse would read it before the lists"
        );
        assert_eq!(
            filtering,
            json!({"allowed_users": ["@ann:x.org"], "allowed_servers": ["miscord.me"], "blocked_servers": ["*"]})
        );
        assert_eq!(Rules::parse(&blocking, &filtering), rules, "read back as written");
    }

    #[test]
    fn nobody_and_anyone() {
        let nobody = Rules::chosen(InviteMode::Nobody, vec!["@ann:x".into()], vec![]);
        assert_eq!(nobody.mode(), InviteMode::Nobody);
        assert!(!nobody.allows(user_id!("@ann:x")));
        assert_eq!(nobody.contents().0, json!({"default_action": "block"}));
        let anyone = Rules::chosen(InviteMode::Anyone, vec![], vec![]);
        assert_eq!(anyone.mode(), InviteMode::Anyone);
        assert!(anyone.allows(user_id!("@eve:x")));
        assert_eq!(anyone.contents(), (json!({}), json!({})));
    }

    #[test]
    fn another_apps_lists_are_followed_and_called_custom() {
        let rules = Rules::parse(
            &Value::Null,
            &json!({"blocked_users": ["@spam*:*"], "ignored_servers": ["bad.example"], "allowed_users": ["@spammy-friend:x"]}),
        );
        assert_eq!(rules.mode(), InviteMode::Custom);
        assert!(!rules.allows(user_id!("@spammer:y")));
        assert!(rules.allows(user_id!("@spammy-friend:x")), "allowed people come first");
        assert!(!rules.allows(user_id!("@ann:bad.example")));
        assert!(rules.allows(user_id!("@ann:good.example")));
        let off = Rules::parse(&Value::Null, &json!({"enabled": false, "blocked_servers": ["*"]}));
        assert_eq!(off.mode(), InviteMode::Anyone);
    }
}
