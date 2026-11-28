//! Discord-style named roles, compiled down to Matrix power levels.
//!
//! The role definitions live in a `com.miscord.roles` state event in the
//! server's space room, and per-channel overrides live in a
//! `com.miscord.overrides` state event in each channel. An admin's client
//! compiles them into `m.room.power_levels` for every channel, so other
//! Matrix clients see ordinary power levels.
//!
//! Matrix power is a single number per user, so permissions are cumulative:
//! if a lower role can do something, every higher role can too. The compiler
//! reports that as a [`Warning`] rather than pretending otherwise.

use std::collections::BTreeMap;

use bitflags::bitflags;
use serde::{Deserialize, Serialize};

pub const ROLES_EVENT_TYPE: &str = "com.miscord.roles";
pub const OVERRIDES_EVENT_TYPE: &str = "com.miscord.overrides";
pub const EVERYONE: &str = "everyone";

const CALL_MEMBER_EVENT: &str = "org.matrix.msc3401.call.member";
const ADMIN_LEVEL: i64 = 100;
const MAX_ROLE_LEVEL: i64 = 90;

bitflags! {
    #[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Default, Serialize, Deserialize)]
    pub struct Permissions: u32 {
        const SEND_MESSAGES    = 1 << 0;
        const ADD_REACTIONS    = 1 << 1;
        const CONNECT_VOICE    = 1 << 2;
        const MANAGE_MESSAGES  = 1 << 3;
        const MANAGE_CHANNELS  = 1 << 4;
        const MENTION_EVERYONE = 1 << 5;
        const INVITE           = 1 << 6;
        const KICK             = 1 << 7;
        const BAN              = 1 << 8;
        const MANAGE_ROLES     = 1 << 9;
        /// Power level 100: everything, including things Miscord doesn't model.
        const ADMINISTRATOR    = 1 << 10;
    }
}

impl Permissions {
    pub fn everyone_default() -> Self {
        Self::SEND_MESSAGES | Self::ADD_REACTIONS | Self::CONNECT_VOICE
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Role {
    pub id: String,
    pub name: String,
    /// `#rrggbb`
    pub color: Option<String>,
    /// Higher is more senior. `everyone` is always the lowest.
    pub position: u32,
    pub permissions: Permissions,
}

/// Content of the `com.miscord.roles` state event.
#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize)]
pub struct RolesConfig {
    pub roles: Vec<Role>,
    /// User ID → role IDs.
    pub members: BTreeMap<String, Vec<String>>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Override {
    pub role_id: String,
    #[serde(default)]
    pub allow: Permissions,
    #[serde(default)]
    pub deny: Permissions,
}

/// Content of the `com.miscord.overrides` state event.
#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize)]
pub struct ChannelOverrides {
    pub overrides: Vec<Override>,
}

/// The subset of `m.room.power_levels` that Miscord manages.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PowerLevels {
    pub users: BTreeMap<String, i64>,
    pub users_default: i64,
    pub events: BTreeMap<String, i64>,
    pub events_default: i64,
    pub state_default: i64,
    pub ban: i64,
    pub kick: i64,
    pub redact: i64,
    pub invite: i64,
    pub notifications_room: i64,
}

impl Default for PowerLevels {
    /// The spec defaults for a room with a power levels event.
    fn default() -> Self {
        Self {
            users: BTreeMap::new(),
            users_default: 0,
            events: BTreeMap::new(),
            events_default: 0,
            state_default: 50,
            ban: 50,
            kick: 50,
            redact: 50,
            invite: 0,
            notifications_room: 50,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Warning {
    /// `role` doesn't grant `permission`, but a lower role does, so it gets it anyway.
    ImpliedPermission { role_id: String, permission: Permissions },
    /// A member or override refers to a role that doesn't exist.
    UnknownRole { role_id: String },
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Compiled {
    pub power_levels: PowerLevels,
    pub warnings: Vec<Warning>,
}

impl RolesConfig {
    /// Roles sorted from lowest to highest, with `everyone` first (added if missing).
    fn ordered_roles(&self) -> Vec<Role> {
        let mut roles: Vec<Role> = self.roles.iter().filter(|r| r.id != EVERYONE).cloned().collect();
        roles.sort_by(|a, b| a.position.cmp(&b.position).then_with(|| a.id.cmp(&b.id)));
        let everyone = self.roles.iter().find(|r| r.id == EVERYONE).cloned().unwrap_or_else(|| Role {
            id: EVERYONE.into(),
            name: "@everyone".into(),
            color: None,
            position: 0,
            permissions: Permissions::everyone_default(),
        });
        roles.insert(0, everyone);
        roles
    }

    /// Power level for each role. `everyone` is 0, administrators 100, the
    /// rest spread across 1..=90 by position (10, 20, … while there are few).
    fn role_levels(roles: &[Role]) -> BTreeMap<String, i64> {
        let ranked: Vec<&Role> = roles[1..]
            .iter()
            .filter(|r| !r.permissions.contains(Permissions::ADMINISTRATOR))
            .collect();
        let n = ranked.len() as i64;
        let mut levels = BTreeMap::from([(EVERYONE.to_string(), 0)]);
        for (i, role) in ranked.iter().enumerate() {
            let rank = i as i64 + 1;
            let level = if n <= 9 { rank * 10 } else { (rank * MAX_ROLE_LEVEL / n).max(rank) };
            levels.insert(role.id.clone(), level);
        }
        for role in roles.iter().filter(|r| r.permissions.contains(Permissions::ADMINISTRATOR)) {
            levels.insert(role.id.clone(), ADMIN_LEVEL);
        }
        levels
    }

    /// Compile roles plus one channel's overrides into that channel's power levels.
    ///
    /// `existing` is the channel's current power levels. Users not managed by
    /// any role keep their existing level, so the space creator and anyone
    /// promoted by another client aren't demoted.
    pub fn compile(&self, overrides: &ChannelOverrides, existing: &PowerLevels) -> Compiled {
        let roles = self.ordered_roles();
        let levels = Self::role_levels(&roles);
        let mut warnings = Vec::new();

        for id in overrides.overrides.iter().map(|o| &o.role_id).chain(self.members.values().flatten()) {
            if !levels.contains_key(id) && !warnings.contains(&Warning::UnknownRole { role_id: id.clone() }) {
                warnings.push(Warning::UnknownRole { role_id: id.clone() });
            }
        }

        let effective = |role: &Role| -> Permissions {
            let mut perms = role.permissions;
            for o in overrides.overrides.iter().filter(|o| o.role_id == role.id) {
                perms = (perms | o.allow) - o.deny;
            }
            perms
        };

        // The level needed for a permission is that of the lowest role granting it.
        let required = |perm: Permissions| -> i64 {
            roles
                .iter()
                .filter(|r| effective(r).intersects(perm | Permissions::ADMINISTRATOR))
                .map(|r| levels[&r.id])
                .min()
                .unwrap_or(ADMIN_LEVEL)
        };

        for perm in Permissions::all().iter().filter(|p| *p != Permissions::ADMINISTRATOR) {
            let needed = required(perm);
            for role in &roles {
                let level = levels[&role.id];
                let perms = effective(role);
                if level >= needed && level < ADMIN_LEVEL && !perms.contains(perm) {
                    warnings.push(Warning::ImpliedPermission { role_id: role.id.clone(), permission: perm });
                }
            }
        }

        let mut pl = existing.clone();
        pl.users_default = 0;
        pl.events_default = required(Permissions::SEND_MESSAGES);
        pl.redact = required(Permissions::MANAGE_MESSAGES);
        pl.state_default = required(Permissions::MANAGE_CHANNELS);
        pl.invite = required(Permissions::INVITE);
        pl.kick = required(Permissions::KICK);
        pl.ban = required(Permissions::BAN);
        pl.notifications_room = required(Permissions::MENTION_EVERYONE);

        let manage_channels = pl.state_default;
        let manage_roles = required(Permissions::MANAGE_ROLES);
        pl.events.insert("m.reaction".into(), required(Permissions::ADD_REACTIONS));
        pl.events.insert(CALL_MEMBER_EVENT.into(), required(Permissions::CONNECT_VOICE));
        pl.events.insert("m.room.name".into(), manage_channels);
        pl.events.insert("m.room.topic".into(), manage_channels);
        pl.events.insert("m.room.avatar".into(), manage_channels);
        pl.events.insert(OVERRIDES_EVENT_TYPE.into(), manage_roles);
        pl.events.insert(ROLES_EVENT_TYPE.into(), manage_roles);
        pl.events.insert("m.room.power_levels".into(), manage_roles);

        for (user, role_ids) in &self.members {
            let level = role_ids.iter().filter_map(|id| levels.get(id)).copied().max().unwrap_or(0);
            if level == 0 {
                pl.users.remove(user);
            } else {
                pl.users.insert(user.clone(), level);
            }
        }

        Compiled { power_levels: pl, warnings }
    }

    /// The highest-positioned role a user has that sets a colour, for name rendering.
    pub fn display_color(&self, user_id: &str) -> Option<&str> {
        let ids = self.members.get(user_id)?;
        self.roles
            .iter()
            .filter(|r| ids.contains(&r.id) && r.color.is_some())
            .max_by_key(|r| r.position)
            .and_then(|r| r.color.as_deref())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn role(id: &str, position: u32, permissions: Permissions) -> Role {
        Role { id: id.into(), name: id.into(), color: None, position, permissions }
    }

    fn community() -> RolesConfig {
        let base = Permissions::everyone_default();
        RolesConfig {
            roles: vec![
                role(EVERYONE, 0, base),
                role("member", 1, base | Permissions::INVITE),
                role("mod", 2, base | Permissions::INVITE | Permissions::MANAGE_MESSAGES | Permissions::KICK | Permissions::MENTION_EVERYONE),
                role("admin", 3, Permissions::ADMINISTRATOR),
            ],
            members: BTreeMap::from([
                ("@alice:x".into(), vec!["admin".into()]),
                ("@bob:x".into(), vec!["member".into(), "mod".into()]),
                ("@carol:x".into(), vec!["member".into()]),
            ]),
        }
    }

    #[test]
    fn compiles_levels_and_thresholds() {
        let out = community().compile(&ChannelOverrides::default(), &PowerLevels::default());
        let pl = &out.power_levels;
        assert_eq!(pl.users["@alice:x"], 100);
        assert_eq!(pl.users["@bob:x"], 20, "highest role wins");
        assert_eq!(pl.users["@carol:x"], 10);
        assert_eq!(pl.events_default, 0);
        assert_eq!(pl.invite, 10);
        assert_eq!((pl.redact, pl.kick, pl.notifications_room), (20, 20, 20));
        assert_eq!((pl.ban, pl.state_default), (100, 100), "only admins");
        assert_eq!(pl.events["m.room.power_levels"], 100);
        assert!(out.warnings.is_empty(), "{:?}", out.warnings);
    }

    #[test]
    fn read_only_channel_override() {
        let overrides = ChannelOverrides {
            overrides: vec![
                Override { role_id: EVERYONE.into(), allow: Permissions::empty(), deny: Permissions::SEND_MESSAGES },
                Override { role_id: "member".into(), allow: Permissions::empty(), deny: Permissions::SEND_MESSAGES },
            ],
        };
        let pl = community().compile(&overrides, &PowerLevels::default()).power_levels;
        assert_eq!(pl.events_default, 20, "only mods and up can post");
        assert_eq!(pl.events["m.reaction"], 0, "everyone can still react");
    }

    #[test]
    fn non_monotonic_permissions_warn() {
        let mut cfg = community();
        // Members can kick but mods can't: impossible with one number per user.
        cfg.roles[1].permissions |= Permissions::KICK;
        cfg.roles[2].permissions -= Permissions::KICK;
        let out = cfg.compile(&ChannelOverrides::default(), &PowerLevels::default());
        assert_eq!(out.power_levels.kick, 10);
        assert_eq!(out.warnings, [Warning::ImpliedPermission { role_id: "mod".into(), permission: Permissions::KICK }]);
    }

    #[test]
    fn unmanaged_users_keep_their_level_and_unknown_roles_warn() {
        let mut existing = PowerLevels::default();
        existing.users.insert("@creator:x".into(), 100);
        existing.users.insert("@carol:x".into(), 50);
        let mut cfg = community();
        cfg.members.insert("@dave:x".into(), vec!["ghost".into()]);

        let out = cfg.compile(&ChannelOverrides::default(), &existing);
        assert_eq!(out.power_levels.users["@creator:x"], 100);
        assert_eq!(out.power_levels.users["@carol:x"], 10, "managed users follow their roles");
        assert!(!out.power_levels.users.contains_key("@dave:x"));
        assert_eq!(out.warnings, [Warning::UnknownRole { role_id: "ghost".into() }]);
    }

    #[test]
    fn many_roles_spread_below_90() {
        let cfg = RolesConfig {
            roles: (1..=12).map(|i| role(&format!("r{i}"), i, Permissions::empty())).collect(),
            members: BTreeMap::new(),
        };
        let levels = RolesConfig::role_levels(&cfg.ordered_roles());
        let values: Vec<i64> = (1..=12).map(|i| levels[&format!("r{i}")]).collect();
        assert!(values.windows(2).all(|w| w[0] < w[1]), "{values:?}");
        assert_eq!(*values.last().unwrap(), 90);
    }

    #[test]
    fn display_color_uses_highest_coloured_role() {
        let mut cfg = community();
        cfg.roles[1].color = Some("#2ecc71".into());
        cfg.roles[2].color = Some("#e67e22".into());
        assert_eq!(cfg.display_color("@bob:x"), Some("#e67e22"));
        assert_eq!(cfg.display_color("@carol:x"), Some("#2ecc71"));
        assert_eq!(cfg.display_color("@alice:x"), None);
    }

    #[test]
    fn roles_event_round_trips_as_json() {
        let json = serde_json::to_string(&community()).unwrap();
        assert!(json.contains("MANAGE_MESSAGES | MENTION_EVERYONE | INVITE | KICK\""), "{json}");
        let back: RolesConfig = serde_json::from_str(&json).unwrap();
        assert_eq!(back, community());
    }
}
