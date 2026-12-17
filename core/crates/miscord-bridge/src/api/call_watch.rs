//! Watching a video together in a call; see miscord_core::call_watch.

use miscord_core::call_watch::{Source, Watch, WatchEvent, Watching};

use crate::api::calls::active_call;
use crate::api::client::{MiscordClient, RUNTIME, on_runtime};
use crate::frb_generated::StreamSink;

/// What's watched together, and where it's got to.
#[derive(Debug, Clone, PartialEq)]
pub struct WatchState {
    /// A link to the video itself; or none, for one in the room.
    pub url: Option<String>,
    /// A video in the room: its message's source and file name.
    pub room_source: Option<String>,
    pub filename: Option<String>,
    pub title: String,
    pub playing: bool,
    pub position_ms: u64,
}

/// One message about watching together, from `from` (a participant).
#[derive(Debug, Clone, PartialEq)]
pub enum WatchHeard {
    /// Change `seq`: what's watched, or nothing (it stopped).
    State {
        from: String,
        seq: u64,
        state: Option<WatchState>,
    },
    /// Someone's asking what's on.
    Ask { from: String },
    /// Someone came into the call.
    Joined { identity: String },
}

impl From<Watching> for WatchState {
    fn from(w: Watching) -> Self {
        let (url, room_source, filename) = match w.source {
            Source::Link { url } => (Some(url), None, None),
            Source::Room { source, filename } => (None, Some(source), Some(filename)),
        };
        Self {
            url,
            room_source,
            filename,
            title: w.title,
            playing: w.playing,
            position_ms: w.position_ms,
        }
    }
}

impl WatchState {
    fn into_watching(self) -> anyhow::Result<Watching> {
        let source = match (self.url, self.room_source) {
            (Some(url), None) => Source::Link { url },
            (None, Some(source)) => Source::Room {
                source,
                filename: self.filename.unwrap_or_default(),
            },
            _ => anyhow::bail!("a link or a video in the room, one of them"),
        };
        Ok(Watching {
            source,
            title: self.title,
            playing: self.playing,
            position_ms: self.position_ms,
        })
    }
}

impl From<WatchEvent> for WatchHeard {
    fn from(e: WatchEvent) -> Self {
        match e {
            WatchEvent::Watch {
                from,
                watch: Watch::State { seq, watching },
            } => WatchHeard::State {
                from,
                seq,
                state: watching.map(Into::into),
            },
            WatchEvent::Watch {
                from,
                watch: Watch::Ask,
            } => WatchHeard::Ask { from },
            WatchEvent::Joined { identity } => WatchHeard::Joined { identity },
        }
    }
}

/// A link as what's played and its title: a PeerTube page's video file
/// and name, or the link itself, named after its file.
pub struct WatchLink {
    pub url: String,
    pub title: String,
}

impl MiscordClient {
    /// Says what's watched (none: nothing, it's stopped) as change `seq`,
    /// to everyone in the call or to participant `to` alone.
    pub async fn send_call_watch(&self, seq: u64, state: Option<WatchState>, to: Option<String>) -> anyhow::Result<()> {
        let call = active_call().ok_or_else(|| anyhow::anyhow!("Not in a call"))?;
        let watching = state.map(WatchState::into_watching).transpose()?;
        let watch = Watch::State { seq, watching };
        on_runtime(async move { call.send_watch(&watch, to.as_deref()).await }).await?;
        Ok(())
    }

    /// Asks the call what's being watched.
    pub async fn ask_call_watch(&self) -> anyhow::Result<()> {
        let call = active_call().ok_or_else(|| anyhow::anyhow!("Not in a call"))?;
        on_runtime(async move { call.send_watch(&Watch::Ask, None).await }).await?;
        Ok(())
    }

    /// What's heard about watching together in the call we're in, until
    /// it's over.
    pub fn watch_call_together(&self, sink: StreamSink<WatchHeard>) {
        // On the runtime, as hearing it starts a task there.
        let _runtime = RUNTIME.enter();
        let Some(call) = active_call() else { return };
        let mut heard = call.watch_together();
        drop(call);
        RUNTIME.spawn(async move {
            while let Some(event) = heard.recv().await {
                if sink.add(event.into()).is_err() {
                    return;
                }
            }
        });
    }

    /// What a link to watch plays, and its title.
    pub async fn resolve_watch_link(&self, link: String) -> anyhow::Result<WatchLink> {
        let (url, title) = on_runtime(async move { miscord_core::call_watch::resolve(&link).await }).await?;
        Ok(WatchLink { url, title })
    }
}
