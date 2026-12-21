//! Who is in a channel, grouped the way Discord's member list groups them:
//! by their most senior role, highest first.
//!
//! When the server has Miscord roles, those name the groups. Otherwise the
//! groups come from plain Matrix power levels, so servers made in other
//! clients still get Owner / Admin / Moderator sections.

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};

use crate::roles::{EVERYONE, RolesConfig};

/// A user's power in a room. Room creators have unlimited power from room
/// version 12 onwards.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum Power {
    Infinite,
    Level(i64),
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MemberRole {
    pub name: String,
    /// `#rrggbb`
    pub color: Option<String>,
    /// Sort key: higher is more senior.
    pub rank: i64,
}

/// The colour someone wants their name in (MSC4522): one for dark themes,
/// which should be light, and one for light themes, which should be dark.
/// Either may be missing; at least one is there.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct NameColor {
    /// `#rrggbb`.
    pub on_dark: Option<String>,
    /// `#rrggbb`.
    pub on_light: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Member {
    pub user_id: String,
    pub name: String,
    pub avatar_url: Option<String>,
    pub role: Option<MemberRole>,
    /// The name colour they picked for this server, from their membership.
    pub name_color: Option<NameColor>,
    /// The label they put on themselves in this server ("GM").
    #[serde(default)]
    pub label: Option<String>,
    /// We may kick them from the server, or ban them.
    #[serde(default)]
    pub can_kick: bool,
    #[serde(default)]
    pub can_ban: bool,
    /// We may time them out, or lift their timeout.
    #[serde(default)]
    pub can_timeout: bool,
    /// Timed out until then (ms since the epoch): they can only read.
    #[serde(default)]
    pub timed_out_until: Option<u64>,
    /// Someone on Discord who has since moved over: who they are here now.
    #[serde(default)]
    pub now_known_as: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MemberGroup {
    pub name: String,
    pub color: Option<String>,
    pub members: Vec<Member>,
}

/// Rank above every Miscord role position, for the room creator.
const OWNER_RANK: i64 = i64::MAX;

/// The role badge to show for a user.
///
/// A creator is the owner. After that, the highest-positioned Miscord role
/// the user holds wins; without one, the power level picks Admin (100) or
/// Moderator (50+).
pub fn member_role(roles: Option<&RolesConfig>, user_id: &str, power: Power, creator: bool) -> Option<MemberRole> {
    if creator || power == Power::Infinite {
        return Some(MemberRole { name: "Owner".into(), color: None, rank: OWNER_RANK });
    }
    if let Some(role) = roles.and_then(|config| {
        let ids = config.members.get(user_id)?;
        config.roles.iter().filter(|r| r.id != EVERYONE && ids.contains(&r.id)).max_by_key(|r| r.position)
    }) {
        return Some(MemberRole { name: role.name.clone(), color: role.color.clone(), rank: role.position.into() });
    }
    // Power-level fallbacks rank below any explicit role at the same seniority
    // by staying negative, so a server's own roles always list first.
    match power {
        Power::Level(l) if l >= 100 => Some(MemberRole { name: "Admin".into(), color: None, rank: -1 }),
        Power::Level(l) if l >= 50 => Some(MemberRole { name: "Moderator".into(), color: None, rank: -2 }),
        _ => None,
    }
}

/// Group members by role, most senior group first, members sorted by name.
/// Members without a role go last under "Members".
pub fn group_members(members: Vec<Member>) -> Vec<MemberGroup> {
    let mut by_role: BTreeMap<(i64, String), MemberGroup> = BTreeMap::new();
    let mut rest = Vec::new();
    for member in members {
        match member.role.clone() {
            Some(role) => by_role
                .entry((-role.rank, role.name.clone()))
                .or_insert_with(|| MemberGroup { name: role.name, color: role.color, members: Vec::new() })
                .members
                .push(member),
            None => rest.push(member),
        }
    }
    let mut groups: Vec<MemberGroup> = by_role.into_values().collect();
    if !rest.is_empty() {
        groups.push(MemberGroup { name: "Members".into(), color: None, members: rest });
    }
    for group in &mut groups {
        group.members.sort_by_cached_key(|m| (m.name.to_lowercase(), m.user_id.clone()));
    }
    groups
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::roles::{Permissions, Role};

    fn member(id: &str, name: &str, role: Option<MemberRole>) -> Member {
        Member {
            user_id: id.into(),
            name: name.into(),
            avatar_url: None,
            role,
            name_color: None,
            label: None,
            can_kick: false,
            can_ban: false,
            can_timeout: false,
            timed_out_until: None,
            now_known_as: None,
        }
    }

    #[test]
    fn power_levels_name_the_groups() {
        assert_eq!(member_role(None, "@a:x", Power::Level(100), true).unwrap().name, "Owner");
        assert_eq!(member_role(None, "@a:x", Power::Infinite, false).unwrap().name, "Owner");
        assert_eq!(member_role(None, "@a:x", Power::Level(100), false).unwrap().name, "Admin");
        assert_eq!(member_role(None, "@a:x", Power::Level(50), false).unwrap().name, "Moderator");
        assert_eq!(member_role(None, "@a:x", Power::Level(0), false), None);
    }

    #[test]
    fn miscord_roles_win_over_power_levels() {
        let config = RolesConfig {
            roles: vec![
                Role { id: "dev".into(), name: "Developer".into(), color: Some("#3ba55d".into()), position: 2, permissions: Permissions::empty(), room: None, mentionable: false, manage_events: false, linked: None, pickable: false },
                Role { id: "vip".into(), name: "VIP".into(), color: None, position: 5, permissions: Permissions::empty(), room: None, mentionable: false, manage_events: false, linked: None, pickable: false },
            ],
            members: BTreeMap::from([("@a:x".to_string(), vec!["dev".to_string(), "vip".to_string()])]),
            timeouts: Default::default(),
        };
        let role = member_role(Some(&config), "@a:x", Power::Level(50), false).unwrap();
        assert_eq!((role.name.as_str(), role.rank), ("VIP", 5));
        assert_eq!(member_role(Some(&config), "@b:x", Power::Level(50), false).unwrap().name, "Moderator");
    }

    #[test]
    fn groups_are_ordered_by_seniority_then_name() {
        let owner = || member_role(None, "", Power::Infinite, false);
        let admin = || member_role(None, "", Power::Level(100), false);
        let mod_ = || member_role(None, "", Power::Level(50), false);
        let groups = group_members(vec![
            member("@z:x", "zed", None),
            member("@m2:x", "Bea", mod_()),
            member("@m1:x", "anna", mod_()),
            member("@o:x", "Olga", owner()),
            member("@a:x", "Al", admin()),
        ]);
        let names: Vec<_> = groups.iter().map(|g| (g.name.as_str(), g.members.len())).collect();
        assert_eq!(names, [("Owner", 1), ("Admin", 1), ("Moderator", 2), ("Members", 1)]);
        assert_eq!(groups[2].members[0].name, "anna");
    }
}
