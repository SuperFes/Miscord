//! A server's scheduled events; see [`miscord_core::server_events`].

use miscord_core::server_events as core;

use super::client::{MiscordClient, on_runtime};

/// Where an event happens.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum EventPlace {
    /// One of the server's voice channels, by room ID.
    Channel(String),
    /// Somewhere in the world, by name.
    Somewhere(String),
    /// A link.
    Link(String),
}

impl From<core::Place> for EventPlace {
    fn from(p: core::Place) -> Self {
        match p {
            core::Place::Channel(r) => Self::Channel(r),
            core::Place::Somewhere(n) => Self::Somewhere(n),
            core::Place::Link(u) => Self::Link(u),
        }
    }
}

impl From<EventPlace> for core::Place {
    fn from(p: EventPlace) -> Self {
        match p {
            EventPlace::Channel(r) => Self::Channel(r),
            EventPlace::Somewhere(n) => Self::Somewhere(n),
            EventPlace::Link(u) => Self::Link(u),
        }
    }
}

/// One of a server's events.
#[derive(Debug, Clone)]
pub struct ServerEvent {
    pub id: String,
    pub server_id: String,
    pub title: String,
    pub description: Option<String>,
    pub start_ms: u64,
    pub end_ms: Option<u64>,
    pub time_zone: Option<String>,
    pub place: Option<EventPlace>,
    pub cover: Option<String>,
    pub cancelled: bool,
    pub creator: String,
    /// The channel and message announcing it.
    pub announcement_room: Option<String>,
    pub announcement_event: Option<String>,
}

impl From<core::ServerEvent> for ServerEvent {
    fn from(e: core::ServerEvent) -> Self {
        let (announcement_room, announcement_event) = e.announcement.map_or((None, None), |(r, ev)| (Some(r), Some(ev)));
        Self {
            id: e.id,
            server_id: e.server_id,
            title: e.title,
            description: e.description,
            start_ms: e.start_ms,
            end_ms: e.end_ms,
            time_zone: e.time_zone,
            place: e.place.map(Into::into),
            cover: e.cover,
            cancelled: e.cancelled,
            creator: e.creator,
            announcement_room,
            announcement_event,
        }
    }
}

/// A server's events, and whether we may make and change them.
#[derive(Debug, Clone)]
pub struct ServerEvents {
    pub events: Vec<ServerEvent>,
    pub can_manage: bool,
}

/// An event as it's being made or changed.
#[derive(Debug, Clone)]
pub struct EventDraft {
    pub title: String,
    pub description: Option<String>,
    pub start_ms: u64,
    pub end_ms: Option<u64>,
    pub place: Option<EventPlace>,
    pub cover: Option<String>,
}

impl From<EventDraft> for core::EventDraft {
    fn from(d: EventDraft) -> Self {
        Self {
            title: d.title,
            description: d.description,
            start_ms: d.start_ms,
            end_ms: d.end_ms,
            place: d.place.map(Into::into),
            cover: d.cover,
        }
    }
}

/// Going, or interested.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Going {
    Going,
    Interested,
}

impl From<core::Going> for Going {
    fn from(g: core::Going) -> Self {
        match g {
            core::Going::Going => Self::Going,
            core::Going::Interested => Self::Interested,
        }
    }
}

impl From<Going> for core::Going {
    fn from(g: Going) -> Self {
        match g {
            Going::Going => Self::Going,
            Going::Interested => Self::Interested,
        }
    }
}

/// Someone's answer to an event.
#[derive(Debug, Clone)]
pub struct EventRsvp {
    pub user_id: String,
    pub going: Going,
}

impl MiscordClient {
    /// A server's events, soonest first; with `all`, past and cancelled
    /// ones too.
    pub async fn server_events(&self, server_id: String, all: bool) -> anyhow::Result<ServerEvents> {
        let session = self.session();
        let (events, can_manage) = on_runtime(async move { session.server_events(&server_id, all).await }).await?;
        Ok(ServerEvents { events: events.into_iter().map(Into::into).collect(), can_manage })
    }

    /// Makes an event (no `id`) or changes one, announcing a new one in
    /// `announce_in`. Returns its ID.
    pub async fn save_server_event(
        &self,
        server_id: String,
        id: Option<String>,
        draft: EventDraft,
        announce_in: Option<String>,
    ) -> anyhow::Result<String> {
        let session = self.session();
        let draft: core::EventDraft = draft.into();
        Ok(on_runtime(async move {
            session.save_server_event(&server_id, id.as_deref(), &draft, announce_in.as_deref()).await
        })
        .await?)
    }

    pub async fn cancel_server_event(&self, server_id: String, id: String) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.cancel_server_event(&server_id, &id).await }).await?)
    }

    /// Who's going and who's interested.
    pub async fn server_event_rsvps(&self, server_id: String, id: String) -> anyhow::Result<Vec<EventRsvp>> {
        let session = self.session();
        let rsvps = on_runtime(async move { session.server_event_rsvps(&server_id, &id).await }).await?;
        Ok(rsvps.into_iter().map(|(user_id, going)| EventRsvp { user_id, going: going.into() }).collect())
    }

    /// Says we're going, interested, or neither.
    pub async fn rsvp_server_event(&self, server_id: String, id: String, going: Option<Going>) -> anyhow::Result<()> {
        let session = self.session();
        let going = going.map(Into::into);
        Ok(on_runtime(async move { session.rsvp_server_event(&server_id, &id, going).await }).await?)
    }
}
