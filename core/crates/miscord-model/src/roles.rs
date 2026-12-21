//! Discord-style named roles, compiled down to Matrix power levels.
//!
//! The role definitions live in a `com.miscord.roles` state event in the
//! server's space room, and per-channel overrides live in a
//! `com.miscord.overrides` state event in each channel. An admin's client
//! compiles them into `m.room.power_levels` for every channel, so other
//! Matrix clients see ordinary power levels.
//!
//! Each role can also have a hidden room of its own, its *role room*: having
//! the role means being in it. A private channel restricted to a role room
//! is then open to exactly the role's members, in every Matrix client.
//!
//! Matrix power is a single number per user, so permissions are cumulative:
//! if a lower role can do something, every higher role can too. The compiler
//! reports that as a [`Warning`] rather than pretending otherwise.

use std::collections::{BTreeMap, BTreeSet};

use bitflags::bitflags;
use serde::{Deserialize, Serialize};

pub const ROLES_EVENT_TYPE: &str = "com.miscord.roles";
pub const OVERRIDES_EVENT_TYPE: &str = "com.miscord.overrides";
/// A server's scheduled event, as state in its space (MSC4569, unstable).
pub const SERVER_EVENT_TYPE: &str = "de.connect2x.msc4569.jscalendar.event";
/// An RSVP or other change to one, as a message in the space (MSC4569).
pub const SERVER_EVENT_PATCH_TYPE: &str = "de.connect2x.msc4569.jscalendar.patch";
pub const EVERYONE: &str = "everyone";
/// The room type of a role room, so clients can keep it out of room lists.
pub const ROLE_ROOM_TYPE: &str = "com.miscord.role";

const CALL_MEMBER_EVENT: &str = "org.matrix.msc3401.call.member";
/// A voice channel's status, set by whoever may be in its call.
const VOICE_STATUS_EVENT: &str = "com.miscord.voice_status";
const ADMIN_LEVEL: i64 = 100;
const MAX_ROLE_LEVEL: i64 = 90;

/// The level of someone timed out: below every threshold, so they can't
/// post, react or join a call until it's lifted.
pub const TIMEOUT_LEVEL: i64 = -1;

/// Someone timed out: until when (ms since the epoch), and why.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Timeout {
    pub until: u64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub reason: Option<String>,
}

/// Now, in ms since the epoch.
pub fn now_ms() -> u64 {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_millis() as u64)
}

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
        /// Others in a call are lowered while they speak. Miscord's own:
        /// it's not in power levels, and Administrator doesn't bring it.
        const PRIORITY_SPEAKER = 1 << 11;
    }
}

impl Permissions {
    /// What Discord gives everyone in a new server.
    pub fn everyone_default() -> Self {
        Self::SEND_MESSAGES | Self::ADD_REACTIONS | Self::CONNECT_VOICE | Self::INVITE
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
    /// The role's hidden room, which its members are in.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub room: Option<String>,
    /// Anyone may `@mention` it, notifying its members; otherwise only
    /// those who may mention everyone can.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub mentionable: bool,
    /// May create, change and cancel the server's events. A field of its
    /// own rather than a flag in `permissions`, which Miscords from before
    /// it would refuse to read.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub manage_events: bool,
    /// A linked role: given to whoever has a Connection of this kind
    /// (`github`, `steam`…) that names their Matrix ID back, and taken when
    /// it stops; a keyholder's Miscord sees to it.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub linked: Option<String>,
    /// Members may pick it for themselves, as Discord's reaction roles: its
    /// room lets anyone in the server join, and a keyholder's Miscord gives
    /// the role to whoever's in it and takes it from whoever left.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub pickable: bool,
}

/// Content of the `com.miscord.roles` state event.
#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize)]
pub struct RolesConfig {
    pub roles: Vec<Role>,
    /// User ID → role IDs.
    pub members: BTreeMap<String, Vec<String>>,
    /// User ID → their timeout, as Discord's: a while they can only read.
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    pub timeouts: BTreeMap<String, Timeout>,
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
            room: None,
            mentionable: false,
            manage_events: false,
            linked: None,
            pickable: false,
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
        self.compile_at(overrides, existing, now_ms())
    }

    /// When `user`'s timeout ends, if they're timed out at `now`.
    pub fn timed_out(&self, user: &str, now: u64) -> Option<u64> {
        self.timeouts.get(user).map(|t| t.until).filter(|until| *until > now)
    }

    /// Timeouts that have run out by `now`, to lift.
    pub fn expired_timeouts(&self, now: u64) -> Vec<String> {
        self.timeouts.iter().filter(|(_, t)| t.until <= now).map(|(u, _)| u.clone()).collect()
    }

    /// [`Self::compile`] at `now`: who's timed out goes to
    /// [`TIMEOUT_LEVEL`], and back to their roles' level once it's over.
    pub fn compile_at(&self, overrides: &ChannelOverrides, existing: &PowerLevels, now: u64) -> Compiled {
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

        // The level needed for a permission is that of the lowest role
        // granting it. When only administrators have it, what the room had
        // stays, raised above every other role: people given power by
        // other clients keep it, and no role gets it by accident.
        let top = roles.iter().map(|r| levels[&r.id]).filter(|l| *l < ADMIN_LEVEL).max().unwrap_or(0);
        let required = |perm: Permissions, had: i64| -> i64 {
            roles
                .iter()
                .filter(|r| levels[&r.id] < ADMIN_LEVEL && effective(r).intersects(perm | Permissions::ADMINISTRATOR))
                .map(|r| levels[&r.id])
                .min()
                .unwrap_or_else(|| had.clamp(top + 1, ADMIN_LEVEL))
        };

        for perm in Permissions::all().iter().filter(|p| *p != Permissions::ADMINISTRATOR) {
            let needed = required(perm, ADMIN_LEVEL);
            for role in &roles {
                let level = levels[&role.id];
                let perms = effective(role);
                if level >= needed && level < ADMIN_LEVEL && !perms.contains(perm) {
                    warnings.push(Warning::ImpliedPermission { role_id: role.id.clone(), permission: perm });
                }
            }
        }

        let mut pl = existing.clone();
        let event = |pl: &PowerLevels, ty: &str| pl.events.get(ty).copied().unwrap_or(pl.state_default);
        pl.events_default = required(Permissions::SEND_MESSAGES, existing.events_default);
        pl.redact = required(Permissions::MANAGE_MESSAGES, existing.redact);
        pl.state_default = required(Permissions::MANAGE_CHANNELS, existing.state_default);
        pl.invite = required(Permissions::INVITE, existing.invite);
        pl.kick = required(Permissions::KICK, existing.kick);
        pl.ban = required(Permissions::BAN, existing.ban);
        pl.notifications_room = required(Permissions::MENTION_EVERYONE, existing.notifications_room);

        let manage_channels = pl.state_default;
        let manage_roles = required(Permissions::MANAGE_ROLES, event(existing, "m.room.power_levels"));
        let reactions = required(Permissions::ADD_REACTIONS, existing.events.get("m.reaction").copied().unwrap_or(existing.events_default));
        // Unset, a membership is like any state: moderators only.
        let voice = required(Permissions::CONNECT_VOICE, event(existing, CALL_MEMBER_EVENT));
        pl.events.insert("m.reaction".into(), reactions);
        pl.events.insert(CALL_MEMBER_EVENT.into(), voice);
        pl.events.insert(VOICE_STATUS_EVENT.into(), voice);
        pl.events.insert("m.room.name".into(), manage_channels);
        pl.events.insert("m.room.topic".into(), manage_channels);
        pl.events.insert("m.room.avatar".into(), manage_channels);
        pl.events.insert(OVERRIDES_EVENT_TYPE.into(), manage_roles);
        pl.events.insert(ROLES_EVENT_TYPE.into(), manage_roles);
        pl.events.insert("m.room.power_levels".into(), manage_roles);
        // Events: the lowest role that may manage them, administrators else.
        let manage_events = roles
            .iter()
            .filter(|r| levels[&r.id] < ADMIN_LEVEL && (r.manage_events || effective(r).contains(Permissions::ADMINISTRATOR)))
            .map(|r| levels[&r.id])
            .min()
            .unwrap_or_else(|| event(existing, SERVER_EVENT_TYPE).clamp(top + 1, ADMIN_LEVEL));
        pl.events.insert(SERVER_EVENT_TYPE.into(), manage_events);
        // Anyone who may post may say they're going.
        pl.events.insert(SERVER_EVENT_PATCH_TYPE.into(), pl.events_default);

        let role_level = |user: &str| {
            self.members
                .get(user)
                .map_or(0, |ids| ids.iter().filter_map(|id| levels.get(id)).copied().max().unwrap_or(0))
        };
        let set = |pl: &mut PowerLevels, user: &str, level: i64| {
            if level == 0 {
                pl.users.remove(user);
            } else {
                pl.users.insert(user.to_owned(), level);
            }
        };
        for user in self.members.keys() {
            set(&mut pl, user, role_level(user));
        }
        // A timeout over (lifted, or run out) gives back what roles give.
        let ended: Vec<String> = existing
            .users
            .iter()
            .filter(|(user, level)| **level == TIMEOUT_LEVEL && self.timed_out(user, now).is_none())
            .map(|(user, _)| user.clone())
            .collect();
        for user in ended {
            set(&mut pl, &user, role_level(&user));
        }
        for user in self.timeouts.keys().filter(|u| self.timed_out(u, now).is_some()) {
            pl.users.insert(user.clone(), TIMEOUT_LEVEL);
        }

        Compiled { power_levels: pl, warnings }
    }

    /// The level that may change roles, by these roles alone.
    pub fn manage_roles_level(&self) -> i64 {
        let roles = self.ordered_roles();
        let levels = Self::role_levels(&roles);
        roles
            .iter()
            .filter(|r| r.permissions.intersects(Permissions::MANAGE_ROLES | Permissions::ADMINISTRATOR))
            .map(|r| levels[&r.id])
            .min()
            .unwrap_or(ADMIN_LEVEL)
    }

    pub fn role(&self, id: &str) -> Option<&Role> {
        self.roles.iter().find(|r| r.id == id)
    }

    /// The role whose room is `room_id`.
    pub fn role_by_room(&self, room_id: &str) -> Option<&Role> {
        self.roles.iter().find(|r| r.room.as_deref() == Some(room_id))
    }

    pub fn has_role(&self, user_id: &str, role_id: &str) -> bool {
        self.members.get(user_id).is_some_and(|ids| ids.iter().any(|id| id == role_id))
    }

    /// Who has a role with [`Permissions::PRIORITY_SPEAKER`], sorted. It's
    /// left out of `@everyone`, where it would lower nobody.
    pub fn priority_speakers(&self) -> Vec<String> {
        let roles: Vec<&str> = self
            .roles
            .iter()
            .filter(|r| r.id != EVERYONE && r.permissions.contains(Permissions::PRIORITY_SPEAKER))
            .map(|r| r.id.as_str())
            .collect();
        self.members
            .iter()
            .filter(|(_, ids)| ids.iter().any(|id| roles.contains(&id.as_str())))
            .map(|(u, _)| u.clone())
            .collect()
    }

    /// Who has a role, sorted.
    /// Who should be given a pickable role and who should lose it, from
    /// who's in its room (joined or invited): keyholders are in every role
    /// room to hand roles out, so theirs counts for nothing either way.
    pub fn picked_changes(
        &self,
        role_id: &str,
        in_room: &BTreeSet<String>,
        keyholders: &BTreeSet<String>,
    ) -> (Vec<String>, Vec<String>) {
        let give = in_room
            .iter()
            .filter(|u| !keyholders.contains(*u) && !self.has_role(u, role_id))
            .cloned()
            .collect();
        let take = self
            .holders(role_id)
            .into_iter()
            .filter(|u| !keyholders.contains(u) && !in_room.contains(u))
            .collect();
        (give, take)
    }

    pub fn holders(&self, role_id: &str) -> Vec<String> {
        self.members.iter().filter(|(_, ids)| ids.iter().any(|id| id == role_id)).map(|(u, _)| u.clone()).collect()
    }

    /// Gives `user_id` a role, or takes it away. A user left without roles
    /// stays listed with none, so their power goes back to the default.
    pub fn set_role(&mut self, user_id: &str, role_id: &str, has: bool) {
        let ids = self.members.entry(user_id.to_owned()).or_default();
        ids.retain(|id| id != role_id);
        if has {
            ids.push(role_id.to_owned());
        }
    }

    /// Removes a role, from everyone who had it too.
    pub fn remove_role(&mut self, role_id: &str) {
        self.roles.retain(|r| r.id != role_id);
        for ids in self.members.values_mut() {
            ids.retain(|id| id != role_id);
        }
    }

    /// Puts roles in the order given, most senior first; `everyone` stays lowest.
    pub fn reorder(&mut self, senior_first: &[String]) {
        let n = senior_first.len() as u32;
        for role in self.roles.iter_mut().filter(|r| r.id != EVERYONE) {
            if let Some(i) = senior_first.iter().position(|id| *id == role.id) {
                role.position = n - i as u32;
            }
        }
    }

    /// The roles other than `everyone`, most senior first.
    pub fn senior_first(&self) -> Vec<&Role> {
        let mut roles: Vec<&Role> = self.roles.iter().filter(|r| r.id != EVERYONE).collect();
        roles.sort_by(|a, b| b.position.cmp(&a.position).then_with(|| a.id.cmp(&b.id)));
        roles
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
        Role { id: id.into(), name: id.into(), color: None, position, permissions, room: None, mentionable: false, manage_events: false, linked: None, pickable: false }
    }

    #[test]
    fn picked_roles_follow_who_is_in_their_room() {
        let config = community();
        let set = |users: &[&str]| users.iter().map(|u| u.to_string()).collect::<BTreeSet<String>>();
        // Dave joined; Carol left; Alice is a keyholder, in every role room.
        let (give, take) = config.picked_changes("member", &set(&["@alice:x", "@bob:x", "@dave:x"]), &set(&["@alice:x"]));
        assert_eq!(give, vec!["@dave:x".to_owned()]);
        assert_eq!(take, vec!["@carol:x".to_owned()]);
        // A keyholder holding it keeps it out of the room too.
        let (give, take) = config.picked_changes("admin", &set(&[]), &set(&["@alice:x"]));
        assert!(give.is_empty() && take.is_empty());
        // Unpicked, and not saved that way.
        let json = serde_json::to_value(role("x", 1, Permissions::empty())).unwrap();
        assert!(json.get("pickable").is_none());
        let back: Role = serde_json::from_value(serde_json::json!({
            "id": "x", "name": "X", "position": 1, "permissions": "", "pickable": true
        }))
        .unwrap();
        assert!(back.pickable);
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
            timeouts: Default::default(),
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
        assert_eq!(pl.invite, 0);
        assert_eq!((pl.redact, pl.kick, pl.notifications_room), (20, 20, 20));
        assert_eq!((pl.ban, pl.state_default), (50, 50), "only admins: what the room had");
        assert_eq!(pl.events["m.room.power_levels"], 50);
        assert!(out.warnings.is_empty(), "{:?}", out.warnings);
    }

    #[test]
    fn admin_only_powers_stay_above_every_other_role() {
        let mut cfg = community();
        for i in 4..=8 {
            cfg.roles.push(role(&format!("r{i}"), i, Permissions::everyone_default()));
        }
        let pl = cfg.compile(&ChannelOverrides::default(), &PowerLevels::default()).power_levels;
        assert_eq!(pl.users["@bob:x"], 20);
        assert_eq!((pl.ban, pl.state_default), (71, 71), "seven roles reach 70");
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
            timeouts: Default::default(),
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

    #[test]
    fn timeouts_hold_people_below_everything_until_they_end() {
        let mut cfg = community();
        let now = 1_000_000;
        cfg.timeouts.insert("@troll:x".into(), Timeout { until: now + 60_000, reason: Some("spam".into()) });
        cfg.members.insert("@troll:x".into(), vec!["mod".into()]);
        let held = cfg.compile_at(&ChannelOverrides::default(), &PowerLevels::default(), now).power_levels;
        assert_eq!(held.users["@troll:x"], TIMEOUT_LEVEL);
        assert!(held.users["@troll:x"] < held.events_default);
        assert_eq!(cfg.timed_out("@troll:x", now), Some(now + 60_000));
        assert!(cfg.expired_timeouts(now).is_empty());

        // Run out: their role's level comes back, even before it's lifted.
        let later = now + 61_000;
        assert_eq!(cfg.expired_timeouts(later), ["@troll:x"]);
        let back = cfg.compile_at(&ChannelOverrides::default(), &held, later).power_levels;
        assert!(back.users["@troll:x"] > 0);

        // Lifted from someone with no roles: back to the default.
        cfg.members.remove("@troll:x");
        cfg.timeouts.clear();
        let plain = cfg.compile_at(&ChannelOverrides::default(), &held, now).power_levels;
        assert!(!plain.users.contains_key("@troll:x"));
    }

    #[test]
    fn priority_speakers_are_given_it_by_a_role_not_by_administrator() {
        let mut cfg = community();
        assert!(cfg.priority_speakers().is_empty(), "admins aren't priority speakers by default");
        cfg.roles.iter_mut().find(|r| r.id == "mod").unwrap().permissions |= Permissions::PRIORITY_SPEAKER;
        cfg.roles.iter_mut().find(|r| r.id == EVERYONE).unwrap().permissions |= Permissions::PRIORITY_SPEAKER;
        assert_eq!(cfg.priority_speakers(), ["@bob:x"]);
        let levels = cfg.compile(&ChannelOverrides::default(), &PowerLevels::default()).power_levels;
        assert_eq!(levels, community().compile(&ChannelOverrides::default(), &PowerLevels::default()).power_levels);
    }
}
