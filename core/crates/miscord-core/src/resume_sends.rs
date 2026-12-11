//! Sending again after the server or the connection comes back. At the
//! first error that may pass (the homeserver down or overloaded, the
//! network gone), matrix-sdk pauses that room's send queue and leaves it
//! paused: everything typed there after it waited, faded, until the app
//! was restarted. This turns the queue back on a little later, and later
//! each time it fails again in a row, so what was typed goes once the
//! server answers.

use std::collections::HashMap;
use std::time::{Duration, Instant};

use matrix_sdk::Client;
use matrix_sdk::ruma::OwnedRoomId;
use tokio::sync::broadcast::error::RecvError;
use tracing::{debug, info};

const FIRST: Duration = Duration::from_secs(2);
const LONGEST: Duration = Duration::from_secs(60);
/// A failure this long after the last one starts over from [`FIRST`].
const FORGET: Duration = Duration::from_secs(5 * 60);

/// How long to wait before trying a room's queue again, given the last
/// wait and when its failure came.
fn next_wait(last: Option<(Duration, Instant)>, now: Instant) -> Duration {
    match last {
        Some((wait, at)) if now.duration_since(at) < FORGET => (wait * 2).min(LONGEST),
        _ => FIRST,
    }
}

/// Runs for as long as the client: each paused room's queue is resumed.
pub async fn follow(client: Client) {
    let mut errors = client.send_queue().subscribe_errors();
    let mut last: HashMap<OwnedRoomId, (Duration, Instant)> = HashMap::new();
    loop {
        let error = match errors.recv().await {
            Ok(error) => error,
            Err(RecvError::Lagged(_)) => continue,
            Err(RecvError::Closed) => return std::future::pending().await,
        };
        if !error.is_recoverable {
            // Kept back for the person to retry or drop, as the message says.
            continue;
        }
        let now = Instant::now();
        let wait = next_wait(last.get(&error.room_id).copied(), now);
        last.insert(error.room_id.clone(), (wait, now));
        info!(room = %error.room_id, ?wait, "sending paused: {}; trying again soon", error.error);
        let client = client.clone();
        tokio::spawn(async move {
            tokio::time::sleep(wait).await;
            if let Some(room) = client.get_room(&error.room_id) {
                debug!(room = %error.room_id, "sending resumed");
                room.send_queue().set_enabled(true);
            }
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn waits_grow_while_failures_follow_each_other() {
        let start = Instant::now();
        assert_eq!(next_wait(None, start), FIRST);
        assert_eq!(next_wait(Some((FIRST, start)), start + Duration::from_secs(3)), FIRST * 2);
        assert_eq!(next_wait(Some((Duration::from_secs(40), start)), start + Duration::from_secs(41)), LONGEST);
        assert_eq!(next_wait(Some((LONGEST, start)), start + FORGET), FIRST, "a later outage starts over");
    }
}
