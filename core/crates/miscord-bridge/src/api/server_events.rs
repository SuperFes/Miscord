//! A server's scheduled events; see [`miscord_core::server_events`].

use flutter_rust_bridge::frb;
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
    /// How often it comes round; its start and end are then the next
    /// time's, or the one on now.
    pub repeat: Option<EventRepeat>,
    /// When it first was, for a repeating one (its `start_ms` otherwise).
    pub first_start_ms: u64,
}

/// What an event's repeats are counted in.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RepeatEvery {
    Day,
    Week,
    Month,
    Year,
}

/// A weekday an event repeats on: 1 for Monday to 7 for Sunday. With
/// `nth`, only that one of its month: 3 for the third, -1 for the last;
/// 0 for every one.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct RepeatDay {
    pub weekday: u8,
    pub nth: i8,
}

/// How often an event comes round: every `interval` days, weeks, months
/// or years, on the weekdays or days of the month picked (none: the
/// first's), until a time or for so many times, some times skipped.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct EventRepeat {
    pub every: RepeatEvery,
    pub interval: u32,
    pub days: Vec<RepeatDay>,
    /// 1 to 31, or -1 for the last day.
    pub month_days: Vec<i8>,
    /// For a yearly one, the months (1 to 12).
    pub months: Vec<u8>,
    pub until_ms: Option<u64>,
    pub count: Option<u32>,
    /// The times (their starts) it's not on.
    pub skipped: Vec<u64>,
    /// Times moved, from where the rule puts them to when they are.
    pub moved: Vec<MovedTime>,
}

/// One time of a repeating event, moved.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct MovedTime {
    pub from_ms: u64,
    pub to_ms: u64,
}

impl From<core::Repeat> for EventRepeat {
    fn from(r: core::Repeat) -> Self {
        let every = match r.every {
            core::Every::Day => RepeatEvery::Day,
            core::Every::Week => RepeatEvery::Week,
            core::Every::Month => RepeatEvery::Month,
            core::Every::Year => RepeatEvery::Year,
        };
        Self {
            every,
            interval: r.interval,
            days: r.days.into_iter().map(|d| RepeatDay { weekday: d.weekday, nth: d.nth }).collect(),
            month_days: r.month_days,
            months: r.months,
            until_ms: r.until_ms,
            count: r.count,
            skipped: r.skipped,
            moved: r.moved.into_iter().map(|(from_ms, to_ms)| MovedTime { from_ms, to_ms }).collect(),
        }
    }
}

impl From<EventRepeat> for core::Repeat {
    fn from(r: EventRepeat) -> Self {
        let every = match r.every {
            RepeatEvery::Day => core::Every::Day,
            RepeatEvery::Week => core::Every::Week,
            RepeatEvery::Month => core::Every::Month,
            RepeatEvery::Year => core::Every::Year,
        };
        Self {
            days: r.days.into_iter().map(|d| core::NthDay { weekday: d.weekday, nth: d.nth }).collect(),
            month_days: r.month_days,
            months: r.months,
            until_ms: r.until_ms,
            count: r.count,
            skipped: r.skipped,
            moved: r.moved.into_iter().map(|m| (m.from_ms, m.to_ms)).collect(),
            ..core::Repeat::new(every, r.interval)
        }
    }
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
            repeat: e.repeat.map(Into::into),
            first_start_ms: e.first_start_ms,
            announcement_room,
            announcement_event,
        }
    }
}

impl From<ServerEvent> for core::ServerEvent {
    fn from(e: ServerEvent) -> Self {
        let announcement = e.announcement_room.zip(e.announcement_event);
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
            event_id: String::new(),
            sequence: 0,
            announcement,
            repeat: e.repeat.map(Into::into),
            first_start_ms: e.first_start_ms,
        }
    }
}

/// A server's events as a feed calendar apps subscribe to.
#[derive(Debug, Clone)]
pub struct CalendarFeed {
    pub url: String,
    /// The `webcal://` link a calendar app opens.
    pub webcal: String,
    /// A link that adds it to Google Calendar, in a browser.
    pub google: String,
}

impl From<miscord_core::calendar_feeds::CalendarFeed> for CalendarFeed {
    fn from(f: miscord_core::calendar_feeds::CalendarFeed) -> Self {
        let google = miscord_core::calendar_feeds::google_calendar_link(&f);
        Self { url: f.url, webcal: f.webcal, google }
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
    pub repeat: Option<EventRepeat>,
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
            repeat: d.repeat.map(Into::into),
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

    /// Leaves out one time of a repeating event, the one starting at
    /// `start_ms`.
    pub async fn skip_server_event_time(&self, server_id: String, id: String, start_ms: u64) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.skip_server_event_time(&server_id, &id, start_ms).await }).await?)
    }

    /// When `event` starts from `from_ms` until before `until_ms`: its one
    /// time, or its repeats'.
    #[frb(sync)]
    pub fn server_event_starts(&self, event: ServerEvent, from_ms: u64, until_ms: u64) -> Vec<u64> {
        core::starts(&event.into(), from_ms, until_ms)
    }

    /// Whether our server makes calendar feeds.
    pub async fn can_subscribe_calendar(&self) -> bool {
        let session = self.session();
        on_runtime(async move { session.can_subscribe_calendar().await }).await
    }

    /// Our calendar feed of a server's events; with `reset`, a new link,
    /// the old one ending.
    pub async fn calendar_feed(&self, server_id: String, reset: bool) -> anyhow::Result<CalendarFeed> {
        let session = self.session();
        Ok(on_runtime(async move { session.calendar_feed(&server_id, reset).await }).await?.into())
    }

    /// Ends our calendar feed of a server's events.
    pub async fn revoke_calendar_feed(&self, server_id: String) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.revoke_calendar_feed(&server_id).await }).await?)
    }

    pub async fn cancel_server_event(&self, server_id: String, id: String) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.cancel_server_event(&server_id, &id).await }).await?)
    }

    /// Who's going and who's interested; with `at_ms`, to the time of a
    /// repeating event starting then (their answer to every time, unless
    /// they gave one for it).
    pub async fn server_event_rsvps(
        &self,
        server_id: String,
        id: String,
        at_ms: Option<u64>,
    ) -> anyhow::Result<Vec<EventRsvp>> {
        let session = self.session();
        let rsvps = on_runtime(async move { session.server_event_rsvps(&server_id, &id, at_ms).await }).await?;
        Ok(rsvps.into_iter().map(|(user_id, going)| EventRsvp { user_id, going: going.into() }).collect())
    }

    /// Says we're going, interested, or neither; with `at_ms`, to the time
    /// of a repeating event starting then only.
    pub async fn rsvp_server_event(
        &self,
        server_id: String,
        id: String,
        going: Option<Going>,
        at_ms: Option<u64>,
    ) -> anyhow::Result<()> {
        let session = self.session();
        let going = going.map(Into::into);
        Ok(on_runtime(async move { session.rsvp_server_event(&server_id, &id, going, at_ms).await }).await?)
    }

    /// Moves one time of a repeating event, the one starting at
    /// `start_ms`, to `to_ms`; to where the rule puts it, it's back.
    pub async fn move_server_event_time(
        &self,
        server_id: String,
        id: String,
        start_ms: u64,
        to_ms: u64,
    ) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.move_server_event_time(&server_id, &id, start_ms, to_ms).await }).await?)
    }
}
