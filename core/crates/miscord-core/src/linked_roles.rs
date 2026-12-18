//! Linked roles, as Discord's: a server's role given to whoever has a
//! Connection of a kind (a GitHub, a Steam…) that names their Matrix ID
//! back, and taken when it stops. Nobody can give themselves a role, so a
//! keyholder's Miscord does it, from time to time, asking the sites itself
//! as a profile card's ✓ does ([`crate::linked_accounts::check`]).
//!
//! Twitch and YouTube can't be asked without keys, so a role can't be
//! linked to them.

use std::collections::HashMap;

use crate::linked_accounts::{Check, Kind, Link};
use crate::model::roles::RolesConfig;

/// The kinds a role can be linked to: those a site can be asked about.
pub const KINDS: [Kind; 5] = [Kind::Github, Kind::Steam, Kind::Mastodon, Kind::Bluesky, Kind::Website];

/// The kind `name` names (`github`…), when a role can be linked to it.
pub fn kind(name: &str) -> Option<Kind> {
    let kind: Kind = serde_json::from_value(serde_json::Value::String(name.to_owned())).ok()?;
    KINDS.contains(&kind).then_some(kind)
}

/// What a member's links of a kind say: yes if any links back, no if
/// none does (or they have none), and nothing when a site didn't answer
/// and none said yes, which leaves the role as it is.
pub fn verdict(checks: &[Check]) -> Option<bool> {
    if checks.contains(&Check::LinksBack) {
        Some(true)
    } else if checks.contains(&Check::CantTell) {
        None
    } else {
        Some(false)
    }
}

/// Who should be given `role_id` and who should lose it, from each member's
/// verdict.
pub fn changes(config: &RolesConfig, role_id: &str, verdicts: &[(String, Option<bool>)]) -> (Vec<String>, Vec<String>) {
    let mut give = Vec::new();
    let mut take = Vec::new();
    for (user, verdict) in verdicts {
        let has = config.has_role(user, role_id);
        match verdict {
            Some(true) if !has => give.push(user.clone()),
            Some(false) if has => take.push(user.clone()),
            _ => {}
        }
    }
    (give, take)
}

/// The answers to one sweep's questions, so a member in several servers,
/// or with a role linked twice, has their site asked once.
#[derive(Default)]
pub struct Asked(HashMap<(String, String), Check>);

impl Asked {
    pub async fn check(&mut self, link: &Link, user_id: &str) -> Check {
        let key = (user_id.to_owned(), link.url.clone());
        if let Some(check) = self.0.get(&key) {
            return *check;
        }
        let check = crate::linked_accounts::check(link, user_id).await;
        self.0.insert(key, check);
        check
    }
}

#[cfg(test)]
mod tests {
    use std::collections::BTreeMap;

    use super::*;

    #[test]
    fn only_kinds_a_site_can_be_asked_about_link() {
        assert_eq!(kind("github"), Some(Kind::Github));
        assert_eq!(kind("website"), Some(Kind::Website));
        assert_eq!(kind("twitch"), None);
        assert_eq!(kind("youtube"), None);
        assert_eq!(kind("nonsense"), None);
    }

    #[test]
    fn a_link_back_gives_none_takes_and_no_answer_leaves_it() {
        assert_eq!(verdict(&[Check::DoesNot, Check::LinksBack]), Some(true));
        assert_eq!(verdict(&[Check::DoesNot]), Some(false));
        assert_eq!(verdict(&[]), Some(false));
        assert_eq!(verdict(&[Check::DoesNot, Check::CantTell]), None);

        let config = RolesConfig {
            roles: Vec::new(),
            members: BTreeMap::from([("@has:x".to_string(), vec!["dev".to_string()])]),
            timeouts: Default::default(),
        };
        let verdicts = [
            ("@has:x".to_string(), Some(false)),
            ("@new:x".to_string(), Some(true)),
            ("@away:x".to_string(), None),
        ];
        assert_eq!(
            changes(&config, "dev", &verdicts),
            (vec!["@new:x".to_string()], vec!["@has:x".to_string()])
        );
        let verdicts = [("@has:x".to_string(), None), ("@has:x".to_string(), Some(true))];
        assert_eq!(changes(&config, "dev", &verdicts), (vec![], vec![]));
    }
}
