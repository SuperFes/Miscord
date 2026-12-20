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
    /// Something on a Jellyfin server.
    pub jellyfin: Option<JellyfinSource>,
    pub title: String,
    pub playing: bool,
    pub position_ms: u64,
}

/// Something on a Jellyfin server, as shared in a call: each of us
/// streams it with our own sign-in.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct JellyfinSource {
    pub server_id: String,
    /// Where whoever put it on reaches the server.
    pub url: String,
    pub item: String,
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
        let (url, room_source, filename, jellyfin) = match w.source {
            Source::Link { url } => (Some(url), None, None, None),
            Source::Room { source, filename } => (None, Some(source), Some(filename), None),
            Source::Jellyfin { server_id, url, item } => {
                (None, None, None, Some(JellyfinSource { server_id, url, item }))
            }
        };
        Self {
            url,
            room_source,
            filename,
            jellyfin,
            title: w.title,
            playing: w.playing,
            position_ms: w.position_ms,
        }
    }
}

impl WatchState {
    fn into_watching(self) -> anyhow::Result<Watching> {
        let source = match (self.url, self.room_source, self.jellyfin) {
            (Some(url), None, None) => Source::Link { url },
            (None, Some(source), None) => Source::Room {
                source,
                filename: self.filename.unwrap_or_default(),
            },
            (None, None, Some(j)) => Source::Jellyfin {
                server_id: j.server_id,
                url: j.url,
                item: j.item,
            },
            _ => anyhow::bail!("a link, a video in the room or something on Jellyfin, one of them"),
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

/// A Jellyfin server we're signed in to.
#[derive(Debug, Clone)]
pub struct JellyfinServer {
    pub server_id: String,
    pub url: String,
    pub name: String,
    pub user_name: String,
}

impl From<miscord_core::jellyfin::Server> for JellyfinServer {
    fn from(s: miscord_core::jellyfin::Server) -> Self {
        Self {
            server_id: s.server_id,
            url: s.url,
            name: s.name,
            user_name: s.user_name,
        }
    }
}

/// Something in a Jellyfin library.
#[derive(Debug, Clone)]
pub struct JellyfinItem {
    pub id: String,
    pub name: String,
    /// Jellyfin's word for it: `Movie`, `Series`, `Episode`, ...
    pub kind: String,
    /// It holds more, rather than playing.
    pub folder: bool,
    pub year: Option<u32>,
    pub detail: Option<String>,
    pub overview: Option<String>,
    pub length_ms: Option<u64>,
    pub image_url: Option<String>,
}

impl From<miscord_core::jellyfin::Item> for JellyfinItem {
    fn from(i: miscord_core::jellyfin::Item) -> Self {
        Self {
            id: i.id,
            name: i.name,
            kind: i.kind,
            folder: i.folder,
            year: i.year,
            detail: i.detail,
            overview: i.overview,
            length_ms: i.length_ms,
            image_url: i.image_url,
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

    /// The Jellyfin servers we're signed in to.
    pub async fn jellyfin_servers(&self) -> Vec<JellyfinServer> {
        let session = self.session();
        on_runtime(async move { session.jellyfin_servers().await }).await.into_iter().map(Into::into).collect()
    }

    /// Signs in to the Jellyfin server at `address` as `name`.
    pub async fn jellyfin_sign_in(
        &self,
        address: String,
        name: String,
        password: String,
    ) -> anyhow::Result<JellyfinServer> {
        let session = self.session();
        let server = on_runtime(async move { session.jellyfin_sign_in(&address, &name, &password).await }).await?;
        Ok(server.into())
    }

    /// Signs out of the Jellyfin server `server_id`.
    pub async fn jellyfin_sign_out(&self, server_id: String) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.jellyfin_sign_out(&server_id).await }).await?)
    }

    /// What's in a Jellyfin library or folder (`parent`), the server's
    /// libraries with none, or what matches `search` anywhere in it.
    pub async fn jellyfin_items(
        &self,
        server_id: String,
        parent: Option<String>,
        search: Option<String>,
    ) -> anyhow::Result<Vec<JellyfinItem>> {
        let session = self.session();
        let items = on_runtime(async move {
            session.jellyfin_items(&server_id, parent.as_deref(), search.as_deref()).await
        })
        .await?;
        Ok(items.into_iter().map(Into::into).collect())
    }

    /// Where we stream a Jellyfin item from, with our own sign-in.
    pub async fn jellyfin_stream(&self, server_id: String, item: String) -> anyhow::Result<String> {
        let session = self.session();
        Ok(on_runtime(async move { session.jellyfin_stream(&server_id, &item).await }).await?)
    }

    /// What a link to watch plays, and its title.
    pub async fn resolve_watch_link(&self, link: String) -> anyhow::Result<WatchLink> {
        let (url, title) = on_runtime(async move { miscord_core::call_watch::resolve(&link).await }).await?;
        Ok(WatchLink { url, title })
    }
}
