//! Updating in place: checking a release is signed with Miscord's key
//! (miscord_core::update_signature), and the AppImage by its changed pieces
//! (miscord_core::zsync), where what the running one already has is
//! copied and only the rest downloaded.

use std::sync::atomic::{AtomicU64, Ordering};

use flutter_rust_bridge::frb;

use crate::api::client::RUNTIME;
use crate::frb_generated::StreamSink;

/// How an update by pieces is going.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PieceUpdate {
    /// Bytes downloaded so far, of those to download (known once the old
    /// file's been looked through).
    Progress {
        got: i64,
        total: i64,
    },
    /// Written and checked against the piece list's own checksum.
    Done {
        fetched: i64,
        length: i64,
    },
    Failed {
        reason: String,
    },
}

/// Which update is the one wanted: stopping moves it on.
static RUN: AtomicU64 = AtomicU64::new(0);

/// Writes the release described by the `.zsync` at `control_url` to `out`,
/// from `seed` (the AppImage running) and the pieces it lacks. `events`
/// hears how it goes, ending with Done or Failed; `out` is removed if it
/// fails or is stopped.
#[frb(sync)]
pub fn update_by_pieces(control_url: String, seed: String, out: String, events: StreamSink<PieceUpdate>) {
    let run = RUN.fetch_add(1, Ordering::Relaxed) + 1;
    RUNTIME.spawn(async move {
        let sink = events.clone();
        let result = miscord_core::zsync::update(&control_url, seed.as_ref(), out.as_ref(), move |got, total| {
            RUN.load(Ordering::Relaxed) == run
                && sink.add(PieceUpdate::Progress { got: got as i64, total: total as i64 }).is_ok()
        })
        .await;
        let _ = events.add(match result {
            Ok(o) => PieceUpdate::Done { fetched: o.fetched as i64, length: o.length as i64 },
            Err(e) => PieceUpdate::Failed { reason: e.to_string() },
        });
    });
}

/// Stops the update by pieces under way.
#[frb(sync)]
pub fn stop_update_by_pieces() {
    RUN.fetch_add(1, Ordering::Relaxed);
}

/// Whether `signature` (SHA256SUMS.sig) is Miscord's own over `sums`
/// (SHA256SUMS), so the checksums can be trusted.
#[frb(sync)]
pub fn release_signed(sums: String, signature: String) -> bool {
    miscord_core::update_signature::verify(sums.as_bytes(), &signature)
}
