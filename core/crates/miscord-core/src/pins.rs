//! Pinned messages: the IDs a room keeps in `m.room.pinned_events`, and
//! pinning or unpinning one. The messages themselves come from a timeline
//! opened with [`crate::timeline::RoomTimeline::open_pinned`].

use futures_util::{Stream, StreamExt};
use matrix_sdk::Room;
use matrix_sdk::ruma::OwnedEventId;
use matrix_sdk::ruma::events::StateEventType;

use crate::session::Result;

fn strings(ids: Vec<OwnedEventId>) -> Vec<String> {
    ids.into_iter().map(|id| id.to_string()).collect()
}

/// The room's pinned event IDs now, then each time they change. The
/// open room's subscription brings the pinned events in with it.
pub fn watch(room: &Room) -> (Vec<String>, impl Stream<Item = Vec<String>> + use<>) {
    let now = strings(room.pinned_event_ids().unwrap_or_default());
    let mut last = now.clone();
    // Every change to the room's info comes through; only pass on new pins.
    let stream = room.pinned_event_ids_stream().filter_map(move |ids| {
        let ids = strings(ids);
        let changed = ids != last;
        if changed {
            last = ids.clone();
        }
        std::future::ready(changed.then_some(ids))
    });
    (now, stream)
}

/// Whether we may pin and unpin messages here.
pub async fn can_pin(room: &Room) -> bool {
    match room.power_levels().await {
        Ok(levels) => levels.user_can_send_state(room.own_user_id(), StateEventType::RoomPinnedEvents),
        Err(_) => false,
    }
}

/// Pin `event_id`, or unpin it. Nothing happens if it's already that way.
pub async fn set_pinned(room: &Room, event_id: &str, pinned: bool) -> Result<()> {
    let id = OwnedEventId::try_from(event_id)?;
    if pinned {
        room.pin_event(&id).await?;
    } else {
        room.unpin_event(&id).await?;
    }
    Ok(())
}
