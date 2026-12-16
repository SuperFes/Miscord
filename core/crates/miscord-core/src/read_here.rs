//! Rooms read here a moment ago, shown read straight away. matrix-sdk
//! counts a room's unread messages again only once our receipt comes back
//! through sync, and the server's counts change only then too, so every
//! count and badge would wait a round trip (or, offline, until the
//! connection's back) after a room was read. A room marked here keeps its
//! counts at what they were then; while nothing's come in past them it shows
//! as read, and once sync agrees, or something new arrives, its own counts
//! stand again.

use std::collections::HashMap;
use std::sync::{LazyLock, Mutex};

use matrix_sdk::Room;
use matrix_sdk::ruma::{OwnedRoomId, OwnedUserId};

/// A room's counts, as they stood when it was read.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub struct Counts {
    pub messages: u64,
    pub notifications: u64,
    pub highlights: u64,
}

impl Counts {
    pub fn of(room: &Room) -> Self {
        let server = room.unread_notification_counts();
        Self {
            messages: room.num_unread_messages(),
            notifications: server.notification_count.max(room.num_unread_notifications()),
            highlights: server.highlight_count.max(room.num_unread_mentions()),
        }
    }

    fn is_zero(self) -> bool {
        self == Self::default()
    }

    /// Nothing here that wasn't when it was read.
    fn within(self, then: Self) -> bool {
        self.messages <= then.messages && self.notifications <= then.notifications && self.highlights <= then.highlights
    }
}

/// Per account and room, as an account's rooms are its own.
static READ: LazyLock<Mutex<HashMap<(OwnedUserId, OwnedRoomId), Counts>>> = LazyLock::new(Mutex::default);

/// Wakes whatever publishes the counts, to show the read at once.
pub static CHANGED: tokio::sync::Notify = tokio::sync::Notify::const_new();

fn key(room: &Room) -> Option<(OwnedUserId, OwnedRoomId)> {
    Some((room.client().user_id()?.to_owned(), room.room_id().to_owned()))
}

/// `room` was read here just now, up to its newest event.
pub fn mark(room: &Room) {
    let Some(key) = key(room) else { return };
    READ.lock().unwrap().insert(key, Counts::of(room));
    CHANGED.notify_waiters();
}

/// Whether `room` shows as read for having been read here, though its own
/// counts haven't caught up yet. Forgets it once they have, or once
/// something new has come in.
pub fn is_read(room: &Room) -> bool {
    let Some(key) = key(room) else { return false };
    let mut read = READ.lock().unwrap();
    let Some(&then) = read.get(&key) else { return false };
    let now = Counts::of(room);
    if keeps(now, then) {
        return true;
    }
    read.remove(&key);
    false
}

/// Whether a read at `then` still stands with the room's counts at `now`.
fn keeps(now: Counts, then: Counts) -> bool {
    !now.is_zero() && now.within(then)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn counts(messages: u64, notifications: u64, highlights: u64) -> Counts {
        Counts {
            messages,
            notifications,
            highlights,
        }
    }

    #[test]
    fn a_read_stands_till_sync_agrees_or_something_new_comes() {
        let then = counts(3, 3, 1);
        // Sync hasn't brought our receipt back yet: read.
        assert!(keeps(then, then));
        // Part of it counted again already: still read.
        assert!(keeps(counts(1, 1, 0), then));
        // Sync agrees: the room's own zero stands, and it's forgotten.
        assert!(!keeps(counts(0, 0, 0), then));
        // A new message, or a new mention: the room's own counts again.
        assert!(!keeps(counts(4, 4, 1), then));
        assert!(!keeps(counts(3, 3, 2), then));
    }
}
