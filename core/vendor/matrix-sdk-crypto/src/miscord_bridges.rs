//! Miscord: which rooms' bridges may send for their own users.
//!
//! A bridge (mautrix's, say) encrypts with one device, its bot's, though its
//! messages come from its users (`@slack_…` for `@slackbot`). The crate takes
//! that as a sender who isn't who it claims to be. Miscord tells it here which
//! rooms have which bridge, from the room's own MSC2346 bridge state sent by
//! the bot, and a message keyed by that bot's device is then trusted as the
//! bot's device is, if it's from someone on its server: one of its own users,
//! or a person there it double-puppets (posting what they said on the other
//! side as them, as mautrix's bridges do once they've signed in through it).

use std::{
    collections::BTreeMap,
    sync::{LazyLock, RwLock},
};

use ruma::{OwnedRoomId, OwnedUserId, RoomId, UserId};

static BRIDGES: LazyLock<RwLock<BTreeMap<OwnedRoomId, OwnedUserId>>> = LazyLock::new(Default::default);

/// Notes that `bot` bridges `room`, sending for the users on its server.
pub fn set_room_bridge(room: &RoomId, bot: &UserId) {
    BRIDGES.write().unwrap_or_else(|e| e.into_inner()).insert(room.to_owned(), bot.to_owned());
}

/// Forgets `room`'s bridge.
pub fn remove_room_bridge(room: &RoomId) {
    BRIDGES.write().unwrap_or_else(|e| e.into_inner()).remove(room);
}

/// Whether `owner`'s device may send `sender`'s messages in `room`.
pub(crate) fn speaks_for(room: &RoomId, owner: &UserId, sender: &UserId) -> bool {
    let bridges = BRIDGES.read().unwrap_or_else(|e| e.into_inner());
    let Some(bot) = bridges.get(room) else { return false };
    bot == owner && sender != owner && sender.server_name() == owner.server_name()
}
