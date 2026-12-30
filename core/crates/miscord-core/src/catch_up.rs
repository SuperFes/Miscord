//! Catching up quietly. A message that arrives long after it was sent is
//! catching up, not news: a bridge bringing in a service's history (each
//! message keeps the time it was sent there), or a phone back after hours
//! offline. Those don't notify one by one; they're counted by where they
//! are (a server, or a bridge's space), and each place's count goes out
//! now and then as one summary, which the app shows quietly, updating it.
//! They're still unread. Anything sent just now notifies as ever.

use std::collections::{HashMap, HashSet};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use tokio::sync::broadcast;

/// A message sent longer ago than this when it arrives is catching up.
pub const LATE_MS: u64 = 5 * 60 * 1000;

/// A place quiet this long starts counting again from nothing.
const FRESH_MS: u64 = 10 * 60 * 1000;

/// A place's summary goes out at most this often (in tests, sooner).
const EVERY: Duration = if cfg!(test) { Duration::from_millis(50) } else { Duration::from_secs(3) };

/// Whether a message sent at `sent` (milliseconds) and arriving at `now` is
/// catching up. One without a time isn't.
pub fn late(sent: u64, now: u64) -> bool {
    sent > 0 && now.saturating_sub(sent) > LATE_MS
}

/// What's come in late in one place, so far.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CatchUp {
    /// The server or bridge space it's in, by name; none for direct
    /// messages and rooms outside any.
    pub place: Option<String>,
    pub messages: u64,
    /// The chats (rooms) they came in.
    pub chats: u64,
}

#[derive(Default)]
struct Tally {
    chats: HashSet<String>,
    messages: u64,
    last: u64,
    /// A summary's on its way.
    sending: bool,
}

/// The late messages counted, and their summaries.
pub(crate) struct CatchingUp {
    tallies: Mutex<HashMap<Option<String>, Tally>>,
    pub(crate) summaries: broadcast::Sender<CatchUp>,
}

impl CatchingUp {
    pub(crate) fn new() -> Arc<Self> {
        Arc::new(Self {
            tallies: Mutex::default(),
            summaries: broadcast::Sender::new(16),
        })
    }

    /// Counts a late message in `room`, in `place`, at `now`; true when a
    /// summary should be sent (none is on its way).
    fn count(&self, place: &Option<String>, room: &str, now: u64) -> bool {
        let mut tallies = self.tallies.lock().unwrap_or_else(|e| e.into_inner());
        let tally = tallies.entry(place.clone()).or_default();
        if now.saturating_sub(tally.last) > FRESH_MS {
            let sending = tally.sending;
            *tally = Tally { sending, ..Tally::default() };
        }
        tally.chats.insert(room.to_owned());
        tally.messages += 1;
        tally.last = now;
        !std::mem::replace(&mut tally.sending, true)
    }

    /// `place`'s count as it stands, for its summary.
    fn summary(&self, place: &Option<String>) -> Option<CatchUp> {
        let mut tallies = self.tallies.lock().unwrap_or_else(|e| e.into_inner());
        let tally = tallies.get_mut(place)?;
        tally.sending = false;
        Some(CatchUp {
            place: place.clone(),
            messages: tally.messages,
            chats: tally.chats.len() as u64,
        })
    }

    /// Counts a late message, its place's summary following shortly with
    /// whatever else comes meanwhile.
    pub(crate) fn note(self: &Arc<Self>, place: Option<String>, room: &str, now: u64) {
        if !self.count(&place, room, now) {
            return;
        }
        let me = self.clone();
        tokio::spawn(async move {
            tokio::time::sleep(EVERY).await;
            if let Some(summary) = me.summary(&place) {
                let _ = me.summaries.send(summary);
            }
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn late_is_sent_long_before_it_came() {
        let now = 1_000_000_000;
        assert!(!late(now - 60_000, now), "a minute's just slow");
        assert!(late(now - LATE_MS - 1, now));
        assert!(!late(0, now), "no time, no telling");
        assert!(!late(now + 5_000, now), "a clock a little ahead");
    }

    #[test]
    fn counted_by_place_and_chat_and_started_over_after_a_quiet_spell() {
        let c = CatchingUp::new();
        let gm = Some("Google Messages".to_owned());
        let now = 1_000_000_000;
        assert!(c.count(&gm, "!a", now), "the first sends a summary");
        assert!(!c.count(&gm, "!a", now + 1), "one's on its way already");
        assert!(!c.count(&gm, "!b", now + 2));
        assert!(c.count(&None, "!dm", now + 3), "another place, its own summary");
        assert_eq!(c.summary(&gm), Some(CatchUp { place: gm.clone(), messages: 3, chats: 2 }));
        assert!(c.count(&gm, "!c", now + 4), "sent, the next starts another");
        assert_eq!(c.summary(&gm).map(|s| (s.messages, s.chats)), Some((4, 3)));
        c.count(&gm, "!z", now + 4 + FRESH_MS + 1);
        assert_eq!(c.summary(&gm).map(|s| (s.messages, s.chats)), Some((1, 1)), "a new catching up");
    }

    #[tokio::test]
    async fn a_burst_is_one_summary() {
        let c = CatchingUp::new();
        let mut rx = c.summaries.subscribe();
        for i in 0..40 {
            c.note(Some("Slack".into()), &format!("!r{}", i % 7), 1_000 + i);
        }
        tokio::time::sleep(EVERY * 6).await;
        assert_eq!(rx.try_recv().unwrap(), CatchUp { place: Some("Slack".into()), messages: 40, chats: 7 });
        assert!(rx.try_recv().is_err());
    }
}
