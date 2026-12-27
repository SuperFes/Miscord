//! Miscord: which rooms' bridges may send for their own users.
//!
//! A bridge (mautrix's, say) encrypts with one device, its bot's, though its
//! messages come from its users (`@slack_…` for `@slackbot`). The crate takes
//! that as a sender who isn't who it claims to be. Miscord tells it here which
//! rooms have which bridge, from the room's own MSC2346 bridge state sent by
//! the bot, and a message keyed by that bot's device is then trusted as the
//! bot's device is, if it's from one of its users: on its server, named with
//! its prefix.

use std::{
    collections::BTreeMap,
    sync::{LazyLock, RwLock},
};

use ruma::{OwnedRoomId, OwnedUserId, RoomId, UserId};

struct Bridge {
    bot: OwnedUserId,
    prefix: String,
}

static BRIDGES: LazyLock<RwLock<BTreeMap<OwnedRoomId, Bridge>>> = LazyLock::new(Default::default);

/// Notes that `bot` bridges `room`, sending for the users on its server
/// whose names start with `prefix`.
pub fn set_room_bridge(room: &RoomId, bot: &UserId, prefix: &str) {
    if prefix.is_empty() {
        return;
    }
    let bridge = Bridge { bot: bot.to_owned(), prefix: prefix.to_owned() };
    BRIDGES.write().unwrap_or_else(|e| e.into_inner()).insert(room.to_owned(), bridge);
}

/// Forgets `room`'s bridge.
pub fn remove_room_bridge(room: &RoomId) {
    BRIDGES.write().unwrap_or_else(|e| e.into_inner()).remove(room);
}

/// Whether `owner`'s device may send `sender`'s messages in `room`.
pub(crate) fn speaks_for(room: &RoomId, owner: &UserId, sender: &UserId) -> bool {
    let bridges = BRIDGES.read().unwrap_or_else(|e| e.into_inner());
    let Some(bridge) = bridges.get(room) else { return false };
    bridge.bot == owner
        && sender != owner
        && sender.server_name() == owner.server_name()
        && sender.localpart().starts_with(&bridge.prefix)
}
