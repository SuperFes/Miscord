//! A server's scheduled events, as Discord has them: a title, a time, where
//! (a voice channel, a place, a link), and who's going.
//!
//! Each is MSC4569's: a JSCalendar 2.0 event as state in the server's space,
//! `de.connect2x.msc4569.jscalendar.event` under its `uid`, with what the
//! MSC leaves out (the voice channel, a cover, the announcement) in
//! `com.miscord.event` beside it. Going or interested is an MSC4569 patch,
//! a message in the space setting `participants/<user>/participationStatus`
//! to `accepted` or `tentative` (`declined` takes it back). Times are kept
//! as JSCalendar does, local to their time zone; Miscord writes the zone of
//! the device making the event. An event that comes round again has a
//! JSCalendar recurrence rule (see [`crate::recurrence`]: every so many
//! days, weeks, months or years, on picked weekdays or days of the month,
//! some times skipped), and is shown at its next time; going or interested
//! is for all of them.

use std::collections::BTreeMap;
use std::str::FromStr;

use jiff::civil::DateTime;
use jiff::tz::TimeZone;
use jiff::{Span, Timestamp};
use matrix_sdk::Room;
use matrix_sdk::ruma::events::StateEventType;
use matrix_sdk::ruma::{OwnedEventId, RoomId};
use serde_json::{Map, Value, json};

use crate::model::roles::{SERVER_EVENT_PATCH_TYPE, SERVER_EVENT_TYPE};
use crate::session::{Error, Result};

/// What Miscord keeps beside the JSCalendar event.
const MISCORD: &str = "com.miscord.event";

/// On an announcement message, which event it's about.
pub const ANNOUNCEMENT: &str = "com.miscord.server_event";

/// Where an event happens.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Place {
    /// One of the server's voice channels.
    Channel(String),
    /// Somewhere in the world, by name.
    Somewhere(String),
    /// A link: a stream, another app's call.
    Link(String),
}

pub use crate::recurrence::{Every, NthDay, Repeat};

/// One of a server's events.
#[derive(Debug, Clone, PartialEq)]
pub struct ServerEvent {
    /// Its `uid`, the state key.
    pub id: String,
    pub server_id: String,
    pub title: String,
    pub description: Option<String>,
    /// Milliseconds since the epoch.
    pub start_ms: u64,
    pub end_ms: Option<u64>,
    /// The IANA zone its times are in.
    pub time_zone: Option<String>,
    pub place: Option<Place>,
    /// An `mxc://` picture.
    pub cover: Option<String>,
    pub cancelled: bool,
    /// Who last set it.
    pub creator: String,
    /// The state event's ID, which RSVPs point at.
    pub event_id: String,
    pub sequence: u64,
    /// The message announcing it: room and event.
    pub announcement: Option<(String, String)>,
    /// How often it comes round; its start and end are then the next
    /// time's (or the one on now).
    pub repeat: Option<Repeat>,
    /// When it first was, for a repeating one (its `start_ms` otherwise).
    pub first_start_ms: u64,
}

/// An event as it's being made or changed.
#[derive(Debug, Clone, Default)]
pub struct EventDraft {
    pub title: String,
    pub description: Option<String>,
    pub start_ms: u64,
    pub end_ms: Option<u64>,
    pub place: Option<Place>,
    pub cover: Option<String>,
    pub repeat: Option<Repeat>,
}

/// Going or interested.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Going {
    Going,
    Interested,
}

impl Going {
    fn status(self) -> &'static str {
        match self {
            Self::Going => "accepted",
            Self::Interested => "tentative",
        }
    }

    fn from_status(status: &str) -> Option<Self> {
        match status {
            "accepted" => Some(Self::Going),
            "tentative" => Some(Self::Interested),
            _ => None,
        }
    }
}

/// The zone this device is in, by its IANA name; UTC when it has none.
pub fn local_zone() -> (TimeZone, String) {
    let tz = TimeZone::system();
    match tz.iana_name().map(str::to_owned) {
        Some(name) => (tz, name),
        None => (TimeZone::UTC, "Etc/UTC".to_owned()),
    }
}

/// `seconds` as an ISO 8601 duration, as JSCalendar writes them.
fn duration(seconds: u64) -> String {
    let (h, m, s) = (seconds / 3600, seconds / 60 % 60, seconds % 60);
    let mut out = "PT".to_owned();
    if h > 0 {
        out.push_str(&format!("{h}H"));
    }
    if m > 0 {
        out.push_str(&format!("{m}M"));
    }
    if s > 0 || out == "PT" {
        out.push_str(&format!("{s}S"));
    }
    out
}

fn timestamp(ms: u64) -> Result<Timestamp> {
    Timestamp::from_millisecond(ms as i64).map_err(|e| Error::Invalid(format!("not a time: {e}")))
}

/// The JSCalendar event for `draft`, in `zone`.
pub fn content(draft: &EventDraft, sequence: u64, zone: &(TimeZone, String), announcement: Option<&(String, String)>) -> Result<Value> {
    let title = draft.title.trim();
    if title.is_empty() {
        return Err(Error::Invalid("an event needs a name".into()));
    }
    let start = timestamp(draft.start_ms)?.to_zoned_datetime(zone.0.clone());
    let mut event = json!({
        "title": title,
        "start": start.datetime().strftime("%Y-%m-%dT%H:%M:%S").to_string(),
        "timeZone": zone.1,
        "updated": Timestamp::now().strftime("%Y-%m-%dT%H:%M:%SZ").to_string(),
        "sequence": sequence,
        "status": "confirmed",
    });
    let obj = event.as_object_mut().expect("an object");
    if let Some(end) = draft.end_ms {
        if end <= draft.start_ms {
            return Err(Error::Invalid("it has to end after it starts".into()));
        }
        obj.insert("duration".into(), duration((end - draft.start_ms) / 1000).into());
    }
    if let Some(description) = draft.description.as_deref().map(str::trim).filter(|d| !d.is_empty()) {
        obj.insert("description".into(), description.into());
    }
    if let Some(repeat) = &draft.repeat {
        let (rule, skipped) = repeat.to_jscalendar(&zone.0);
        obj.insert("recurrenceRules".into(), json!([rule]));
        if let Some(skipped) = skipped {
            obj.insert("recurrenceOverrides".into(), skipped);
        }
    }
    let mut miscord = Map::new();
    match &draft.place {
        Some(Place::Channel(room)) => {
            obj.insert(
                "virtualLocations".into(),
                json!({ "voice": {
                    "@type": "VirtualLocation",
                    "uri": format!("matrix:roomid/{}?action=join", room.trim_start_matches('!')),
                    "features": ["audio", "video", "screen"],
                }}),
            );
            miscord.insert("channel".into(), room.clone().into());
        }
        Some(Place::Somewhere(name)) => {
            obj.insert("locations".into(), json!({ "place": { "@type": "Location", "name": name.trim() } }));
        }
        Some(Place::Link(uri)) => {
            obj.insert("virtualLocations".into(), json!({ "link": { "@type": "VirtualLocation", "uri": uri.trim() } }));
        }
        None => {}
    }
    if let Some(cover) = &draft.cover {
        miscord.insert("cover".into(), cover.clone().into());
    }
    if let Some((room, event)) = announcement {
        miscord.insert("announcement".into(), json!({ "room_id": room, "event_id": event }));
    }
    if !miscord.is_empty() {
        obj.insert(MISCORD.into(), Value::Object(miscord));
    }
    Ok(event)
}

/// The event in a state event's content, if it's one Miscord can show; one
/// that repeats at its time on now or next after `now_ms`.
pub fn parse(server_id: &str, id: &str, content: &Value, creator: &str, event_id: &str, now_ms: u64) -> Option<ServerEvent> {
    let title = content["title"].as_str()?.trim();
    if title.is_empty() {
        return None;
    }
    let tz_name = content["timeZone"].as_str();
    // Without a zone, JSCalendar's time is floating: wherever you are.
    let tz = tz_name.and_then(|n| TimeZone::get(n).ok()).unwrap_or_else(TimeZone::system);
    let first = DateTime::from_str(content["start"].as_str()?).ok()?.to_zoned_datetime(tz.clone()).ok()?;
    let span = content["duration"].as_str().and_then(|d| Span::from_str(d).ok());
    let end_of = |start: &jiff::ZonedDateTime| span.and_then(|span| start.checked_add(span).ok()).filter(|end| end > start);
    let rule = Repeat::of(content, &tz);
    let start = match &rule {
        Some(rule) => {
            // An hour, for picking which is on, when it doesn't say.
            let length = end_of(&first).map_or(3_600_000, |end| end.duration_since(&first).as_millis().max(0) as u64);
            rule.next(&first, length, now_ms)
        }
        None => first.clone(),
    };
    let end = end_of(&start);
    let miscord = &content[MISCORD];
    let virtual_uri = content["virtualLocations"]
        .as_object()
        .and_then(|m| m.values().find_map(|l| l["uri"].as_str()));
    let place = if let Some(room) = miscord["channel"].as_str() {
        Some(Place::Channel(room.to_owned()))
    } else if let Some(name) = content["locations"].as_object().and_then(|m| m.values().find_map(|l| l["name"].as_str())) {
        Some(Place::Somewhere(name.to_owned()))
    } else {
        virtual_uri.map(|u| Place::Link(u.to_owned()))
    };
    let announcement = match (miscord["announcement"]["room_id"].as_str(), miscord["announcement"]["event_id"].as_str()) {
        (Some(room), Some(event)) => Some((room.to_owned(), event.to_owned())),
        _ => None,
    };
    Some(ServerEvent {
        id: id.to_owned(),
        server_id: server_id.to_owned(),
        title: title.to_owned(),
        description: content["description"].as_str().map(str::to_owned).filter(|d| !d.trim().is_empty()),
        start_ms: start.timestamp().as_millisecond().max(0) as u64,
        end_ms: end.map(|e| e.timestamp().as_millisecond().max(0) as u64),
        time_zone: tz_name.map(str::to_owned),
        place,
        cover: miscord["cover"].as_str().map(str::to_owned),
        cancelled: content["status"].as_str() == Some("cancelled"),
        creator: creator.to_owned(),
        event_id: event_id.to_owned(),
        sequence: content["sequence"].as_u64().unwrap_or(0),
        announcement,
        first_start_ms: first.timestamp().as_millisecond().max(0) as u64,
        repeat: rule,
    })
}

/// A server's events, fresh from the homeserver (sliding sync doesn't
/// bring the space's state of this kind), soonest first; past ones that
/// ended over a day ago and cancelled ones are left out unless `all`.
pub async fn list(server: &Room, all: bool) -> Result<Vec<ServerEvent>> {
    use matrix_sdk::ruma::api::client::state::get_state_events;
    let request = get_state_events::v3::Request::new(server.room_id().to_owned());
    let response = server.client().send(request).await?;
    let now = crate::model::roles::now_ms();
    let mut events: Vec<ServerEvent> = response
        .room_state
        .iter()
        .filter_map(|raw| serde_json::from_str::<Value>(raw.json().get()).ok())
        .filter(|e| e["type"] == SERVER_EVENT_TYPE)
        .filter_map(|e| {
            parse(
                server.room_id().as_str(),
                e["state_key"].as_str()?,
                &e["content"],
                e["sender"].as_str()?,
                e["event_id"].as_str()?,
                now,
            )
        })
        .filter(|e| all || (!e.cancelled && e.end_ms.unwrap_or(e.start_ms + 3_600_000) + 86_400_000 > now))
        .collect();
    events.sort_by_key(|e| e.start_ms);
    Ok(events)
}

/// One of `server`'s events, fresh from the homeserver: asked for by
/// itself, as a server's whole state can be too much to wait for.
pub async fn get(server: &Room, id: &str) -> Result<ServerEvent> {
    use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::{Request, StateEventFormat};
    let mut request = Request::new(server.room_id().to_owned(), SERVER_EVENT_TYPE.into(), id.to_owned());
    request.format = StateEventFormat::Event;
    let gone = || Error::Invalid("that event is gone".into());
    let response = server.client().send(request).await.map_err(|e| match e.as_client_api_error() {
        Some(api) if api.status_code == 404 => gone(),
        _ => e.into(),
    })?;
    let e: Value = serde_json::from_str(response.event_or_content.get())?;
    let now = crate::model::roles::now_ms();
    let (sender, event_id) = (e["sender"].as_str().unwrap_or_default(), e["event_id"].as_str().unwrap_or_default());
    parse(server.room_id().as_str(), id, &e["content"], sender, event_id, now)
        .filter(|e| !e.event_id.is_empty())
        .ok_or_else(gone)
}

/// Whether we may make, change and cancel `server`'s events.
pub async fn can_manage(server: &Room) -> bool {
    server
        .power_levels()
        .await
        .is_ok_and(|l| l.user_can_send_state(server.own_user_id(), StateEventType::from(SERVER_EVENT_TYPE)))
}

fn new_id() -> String {
    let mut bytes = [0u8; 16];
    let _ = getrandom::fill(&mut bytes);
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

/// The announcement's text, for every app: what, when (in the maker's
/// zone, said), and where.
fn announcement_text(draft: &EventDraft, zone: &(TimeZone, String), channel_name: Option<&str>) -> Result<String> {
    let start = timestamp(draft.start_ms)?.to_zoned_datetime(zone.0.clone());
    let when = start.strftime("%A, %B %-d at %-I:%M %p %Z").to_string();
    let place = match &draft.place {
        Some(Place::Channel(_)) => channel_name.map(|n| format!(" · 🔊 {n}")),
        Some(Place::Somewhere(name)) => Some(format!(" · 📍 {name}")),
        Some(Place::Link(uri)) => Some(format!(" · {uri}")),
        None => None,
    }
    .unwrap_or_default();
    let mut text = format!("📅 {}\n{when}{place}", draft.title.trim());
    if let Some(r) = &draft.repeat {
        text.push_str(&format!("\n🔁 {}", r.describe(&start)));
    }
    if let Some(d) = draft.description.as_deref().map(str::trim).filter(|d| !d.is_empty()) {
        text.push_str(&format!("\n\n{d}"));
    }
    Ok(text)
}

/// Makes an event (no `id`) or changes one, announcing a new one in
/// `announce_in` when given. Returns its ID.
pub async fn save(
    server: &Room,
    id: Option<&str>,
    draft: &EventDraft,
    announce_in: Option<&Room>,
    channel_name: Option<&str>,
) -> Result<String> {
    let zone = local_zone();
    let existing = match id {
        Some(id) => list(server, true).await?.into_iter().find(|e| e.id == id),
        None => None,
    };
    if id.is_some() && existing.is_none() {
        return Err(Error::Invalid("that event is gone".into()));
    }
    let id = id.map_or_else(new_id, str::to_owned);
    let mut announcement = existing.as_ref().and_then(|e| e.announcement.clone());
    if let (None, Some(channel)) = (&existing, announce_in) {
        let body = announcement_text(draft, &zone, channel_name)?;
        let message = json!({
            "msgtype": "m.text",
            "body": body,
            ANNOUNCEMENT: { "server": server.room_id(), "id": id },
        });
        let sent = channel.send_raw("m.room.message", message).await?;
        announcement = Some((channel.room_id().to_string(), sent.response.event_id.to_string()));
    }
    let sequence = existing.as_ref().map_or(0, |e| e.sequence + 1);
    let content = content(draft, sequence, &zone, announcement.as_ref())?;
    server.send_state_event_raw(SERVER_EVENT_TYPE, &id, content).await?;
    open_rsvps(server).await;
    Ok(id)
}

/// Lets every member answer the server's events, where only admins may
/// post in the space (as in servers from before events): done by whoever
/// makes one, as far as they may.
async fn open_rsvps(server: &Room) {
    use matrix_sdk::ruma::events::MessageLikeEventType;
    let Ok(levels) = server.power_levels().await else { return };
    let patch = MessageLikeEventType::from(SERVER_EVENT_PATCH_TYPE);
    let needed = levels.events.get(&patch.clone().into()).copied().unwrap_or(levels.events_default);
    if needed <= levels.users_default || !levels.user_can_send_state(server.own_user_id(), StateEventType::RoomPowerLevels) {
        return;
    }
    use matrix_sdk::deserialized_responses::SyncOrStrippedState;
    use matrix_sdk::ruma::events::SyncStateEvent;
    use matrix_sdk::ruma::events::room::power_levels::RoomPowerLevelsEventContent;
    let Ok(Some(raw)) = server.get_state_event_static::<RoomPowerLevelsEventContent>().await else { return };
    let Ok(SyncOrStrippedState::Sync(SyncStateEvent::Original(event))) = raw.deserialize() else { return };
    let mut content = event.content;
    content.events.insert(patch.into(), levels.users_default);
    if let Err(e) = server.send_state_event(content).await {
        tracing::warn!(room = %server.room_id(), "couldn't let members answer events: {e}");
    }
}

/// Cancels an event: it stays, marked cancelled, for whoever had it.
pub async fn cancel(server: &Room, id: &str) -> Result<()> {
    let mut content = stored(server, id).await?;
    content.as_object_mut().ok_or_else(gone)?.insert("status".into(), "cancelled".into());
    resend(server, id, content).await
}

/// Leaves out the time a repeating event starts at `start_ms`, as an
/// override of the stored event's, in its own time zone.
pub async fn skip(server: &Room, id: &str, start_ms: u64) -> Result<()> {
    let mut content = stored(server, id).await?;
    if content["recurrenceRules"].as_array().is_none_or(Vec::is_empty) {
        return Err(Error::Invalid("that event doesn't repeat".into()));
    }
    let tz = content["timeZone"].as_str().and_then(|n| TimeZone::get(n).ok()).unwrap_or_else(TimeZone::system);
    let at = timestamp(start_ms)?.to_zoned_datetime(tz).datetime().strftime("%Y-%m-%dT%H:%M:%S").to_string();
    let obj = content.as_object_mut().ok_or_else(gone)?;
    let overrides = obj.entry("recurrenceOverrides").or_insert_with(|| json!({}));
    if !overrides.is_object() {
        *overrides = json!({});
    }
    overrides[at] = json!({ "excluded": true });
    resend(server, id, content).await
}

/// Moves the time of a repeating event that starts at `start_ms` (where
/// it's on now, moved before or not) to `to_ms`, as an override of the
/// stored event's; back where the rule puts it, the override goes.
pub async fn move_time(server: &Room, id: &str, start_ms: u64, to_ms: u64) -> Result<()> {
    let mut content = stored(server, id).await?;
    if content["recurrenceRules"].as_array().is_none_or(Vec::is_empty) {
        return Err(Error::Invalid("that event doesn't repeat".into()));
    }
    let tz = content["timeZone"].as_str().and_then(|n| TimeZone::get(n).ok()).unwrap_or_else(TimeZone::system);
    let from = Repeat::of(&content, &tz).map_or(start_ms, |r| r.original(start_ms));
    let local = |ms: u64| -> Result<String> {
        Ok(timestamp(ms)?.to_zoned_datetime(tz.clone()).datetime().strftime("%Y-%m-%dT%H:%M:%S").to_string())
    };
    let (at, to) = (local(from)?, local(to_ms)?);
    let obj = content.as_object_mut().ok_or_else(gone)?;
    let overrides = obj.entry("recurrenceOverrides").or_insert_with(|| json!({}));
    if !overrides.is_object() {
        *overrides = json!({});
    }
    let overrides = overrides.as_object_mut().ok_or_else(gone)?;
    // Back where the rule puts it, to the second as it's kept.
    if at == to {
        overrides.remove(&at);
    } else {
        // Anything else said of that time stays.
        let patch = overrides.entry(at).or_insert_with(|| json!({}));
        if !patch.is_object() || patch["excluded"] == true {
            *patch = json!({});
        }
        patch["start"] = to.into();
    }
    if overrides.is_empty() {
        obj.remove("recurrenceOverrides");
    }
    resend(server, id, content).await
}

/// The key a time of `event` is known by in JSCalendar: when it would
/// have started, in the event's zone, as `2026-12-24T20:00:00`.
pub fn recurrence_id(event: &ServerEvent, start_ms: u64) -> Result<String> {
    let tz = event.time_zone.as_deref().and_then(|n| TimeZone::get(n).ok()).unwrap_or_else(TimeZone::system);
    let from = event.repeat.as_ref().map_or(start_ms, |r| r.original(start_ms));
    Ok(timestamp(from)?.to_zoned_datetime(tz).datetime().strftime("%Y-%m-%dT%H:%M:%S").to_string())
}

/// When `event` starts from `from_ms` until before `until_ms`: its one
/// time, or its repeats'.
pub fn starts(event: &ServerEvent, from_ms: u64, until_ms: u64) -> Vec<u64> {
    let Some(repeat) = &event.repeat else {
        return if (from_ms..until_ms).contains(&event.start_ms) { vec![event.start_ms] } else { Vec::new() };
    };
    let tz = event.time_zone.as_deref().and_then(|n| TimeZone::get(n).ok()).unwrap_or_else(TimeZone::system);
    let Ok(first) = timestamp(event.first_start_ms).map(|t| t.to_zoned_datetime(tz)) else { return Vec::new() };
    repeat.starts(&first, from_ms, until_ms)
}

fn gone() -> Error {
    Error::Invalid("that event is gone".into())
}

/// An event's content as stored, with whatever other apps put in it.
async fn stored(server: &Room, id: &str) -> Result<Value> {
    use matrix_sdk::ruma::api::client::state::get_state_event_for_key;
    let request = get_state_event_for_key::v3::Request::new(server.room_id().to_owned(), SERVER_EVENT_TYPE.into(), id.to_owned());
    let response = server.client().send(request).await?;
    let mut content: Value = serde_json::from_str(response.event_or_content.get())?;
    if content.get("content").is_some() {
        content = content["content"].take();
    }
    Ok(content)
}

/// Sends a changed event back, as the next version of it.
async fn resend(server: &Room, id: &str, mut content: Value) -> Result<()> {
    let obj = content.as_object_mut().ok_or_else(gone)?;
    let sequence = obj.get("sequence").and_then(Value::as_u64).unwrap_or(0) + 1;
    obj.insert("sequence".into(), sequence.into());
    obj.insert("updated".into(), Timestamp::now().strftime("%Y-%m-%dT%H:%M:%SZ").to_string().into());
    server.send_state_event_raw(SERVER_EVENT_TYPE, id, content).await?;
    Ok(())
}

/// The patch path for `user`'s answer: to the whole event, or with
/// `time` (a [`recurrence_id`]) to that time only, inside its override,
/// whose keys are paths themselves (so their `/` is `~1`).
fn status_path(user: &str, time: Option<&str>) -> String {
    match time {
        None => format!("participants/{user}/participationStatus"),
        Some(time) => format!("recurrenceOverrides/{time}/participants~1{user}~1participationStatus"),
    }
}

/// Says we're going, interested, or neither (`None`): to every time, or
/// with `at_ms` to the time of a repeating event starting then.
pub async fn rsvp(server: &Room, event: &ServerEvent, going: Option<Going>, at_ms: Option<u64>) -> Result<()> {
    let me = server.own_user_id().to_string();
    let status = going.map_or("declined", Going::status);
    let time = match at_ms {
        Some(at) if event.repeat.is_some() => Some(recurrence_id(event, at)?),
        _ => None,
    };
    let content = json!({
        "m.relates_to": { "rel_type": SERVER_EVENT_PATCH_TYPE, "event_id": event.event_id },
        "sequence": event.sequence,
        SERVER_EVENT_PATCH_TYPE: { status_path(&me, time.as_deref()): status },
    });
    server.send_raw(SERVER_EVENT_PATCH_TYPE, content).await?;
    Ok(())
}

/// The status a patch sets for its sender, to the whole event or to
/// `time`, if it sets one: only their own counts, as MSC4569 has it.
fn patch_status(content: &Value, sender: &str, time: Option<&str>) -> Option<String> {
    let patch = content[SERVER_EVENT_PATCH_TYPE].as_object()?;
    patch.get(&status_path(sender, time)).and_then(Value::as_str).map(str::to_owned)
}

/// Each answer by its latest word: to the whole event, and to `time` if
/// given, which wins for that time.
fn standing(events: &[Value], time: Option<&str>) -> BTreeMap<String, Going> {
    type Latest = BTreeMap<String, (u64, String)>;
    let keep = |map: &mut Latest, sender: &str, ts: u64, status: Option<String>| {
        if let Some(status) = status
            && map.get(sender).is_none_or(|(at, _)| *at < ts)
        {
            map.insert(sender.to_owned(), (ts, status));
        }
    };
    let (mut whole, mut once) = (Latest::new(), Latest::new());
    for json in events {
        let (Some(sender), Some(ts)) = (json["sender"].as_str(), json["origin_server_ts"].as_u64()) else { continue };
        keep(&mut whole, sender, ts, patch_status(&json["content"], sender, None));
        if time.is_some() {
            keep(&mut once, sender, ts, patch_status(&json["content"], sender, time));
        }
    }
    whole.extend(once);
    whole.into_iter().filter_map(|(user, (_, status))| Some((user, Going::from_status(&status)?))).collect()
}

/// Who's going and who's interested, by their latest word; with `at_ms`,
/// to the time of a repeating event starting then.
pub async fn rsvps(server: &Room, event: &ServerEvent, at_ms: Option<u64>) -> Result<BTreeMap<String, Going>> {
    use matrix_sdk::room::{IncludeRelations, RelationsOptions};
    use matrix_sdk::ruma::UInt;
    use matrix_sdk::ruma::events::relation::RelationType;

    let time = match at_ms {
        Some(at) if event.repeat.is_some() => Some(recurrence_id(event, at)?),
        _ => None,
    };
    let target = OwnedEventId::try_from(event.event_id.as_str())?;
    let mut events = Vec::new();
    let mut from = None;
    // A thousand answers at most.
    for _ in 0..10 {
        let options = RelationsOptions {
            from: from.take(),
            limit: Some(UInt::from(100u32)),
            include_relations: IncludeRelations::RelationsOfType(RelationType::from(SERVER_EVENT_PATCH_TYPE)),
            ..Default::default()
        };
        let page = server.relations(target.clone(), options).await?;
        events.extend(page.chunk.iter().filter_map(|e| serde_json::from_str::<Value>(e.raw().json().get()).ok()));
        match page.next_batch_token {
            Some(token) => from = Some(token),
            None => break,
        }
    }
    Ok(standing(&events, time.as_deref()))
}

/// The space an event's announcement points at, and the event: for showing
/// the message as the event's card.
pub fn announced(content: &Value) -> Option<(String, String)> {
    let a = &content[ANNOUNCEMENT];
    Some((a["server"].as_str()?.to_owned(), a["id"].as_str()?.to_owned()))
}

/// The server room for `id`, which must be joined.
pub fn server_room(client: &matrix_sdk::Client, id: &str) -> Result<Room> {
    let room_id = <&RoomId>::try_from(id)?;
    client.get_room(room_id).ok_or_else(|| Error::UnknownRoom(id.to_owned()))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn zone() -> (TimeZone, String) {
        (TimeZone::get("America/Denver").unwrap(), "America/Denver".to_owned())
    }

    #[test]
    fn an_event_brought_over_from_discord_is_shown() {
        // As the box's guide writes one (discordsetup.server_event).
        let content = json!({
            "@type": "Event",
            "uid": "discord-77",
            "title": "It's Christmas!",
            "start": "2026-12-25T16:00:00",
            "timeZone": "Etc/UTC",
            "updated": "2026-12-21T19:00:00Z",
            "sequence": 0,
            "status": "confirmed",
            "duration": "PT9000S",
            "recurrenceRules": [{"@type": "RecurrenceRule", "frequency": "weekly", "interval": 2,
                                 "byDay": [{"@type": "NDay", "day": "fr"}], "until": "2027-06-01T16:00:00"}],
            "virtualLocations": {"voice": {"@type": "VirtualLocation", "uri": "matrix:roomid/voice:x?action=join",
                                           "features": ["audio", "video", "screen"]}},
            "com.miscord.event": {"com.miscord.discord_id": "77", "channel": "!voice:x", "cover": "mxc://x/c"},
        });
        let start = 1_798_214_400_000; // 2026-12-25T16:00:00Z
        let event = parse("!s:x", "discord-77", &content, "@discordbot:x", "$e", start - 1).unwrap();
        assert_eq!(event.title, "It's Christmas!");
        assert_eq!(event.start_ms, start);
        assert_eq!(event.end_ms, Some(start + 9_000_000));
        assert_eq!(event.place, Some(Place::Channel("!voice:x".to_owned())));
        assert_eq!(event.cover.as_deref(), Some("mxc://x/c"));
        assert!(event.repeat.is_some());
    }

    #[test]
    fn an_event_goes_out_as_jscalendar_and_comes_back_the_same() {
        // 8 PM in Denver on 12 December 2026 is 03:00 UTC on the 13th.
        let start = 1_797_130_800_000;
        let draft = EventDraft {
            title: " Game night ".into(),
            description: Some("Bring snacks".into()),
            start_ms: start,
            end_ms: Some(start + 2 * 3_600_000 + 30 * 60_000),
            place: Some(Place::Channel("!voice:example.org".into())),
            cover: None,
            repeat: None,
        };
        let content = content(&draft, 3, &zone(), None).unwrap();
        assert_eq!(content["title"], "Game night");
        assert_eq!(content["start"], "2026-12-12T20:00:00");
        assert_eq!(content["timeZone"], "America/Denver");
        assert_eq!(content["duration"], "PT2H30M");
        assert_eq!(content["virtualLocations"]["voice"]["uri"], "matrix:roomid/voice:example.org?action=join");
        let back = parse("!s", "abc", &content, "@me:x", "$e", start).unwrap();
        assert_eq!((back.start_ms, back.end_ms), (start, draft.end_ms));
        assert_eq!(back.place, draft.place);
        assert_eq!(back.sequence, 3);
        assert!(!back.cancelled);
    }

    #[test]
    fn other_clients_events_read_too() {
        // As MSC4569's example: no Miscord fields, a place by name.
        let content = json!({
            "title": "Standup",
            "start": "2020-01-15T13:00:00",
            "timeZone": "America/New_York",
            "duration": "PT1H",
            "locations": { "1": { "name": "Room 4" } },
            "status": "cancelled",
        });
        let e = parse("!s", "x", &content, "@a:x", "$e", 0).unwrap();
        assert_eq!(e.start_ms, 1_579_111_200_000);
        assert_eq!(e.end_ms, Some(1_579_114_800_000));
        assert_eq!(e.place, Some(Place::Somewhere("Room 4".into())));
        assert!(e.cancelled);
        assert!(parse("!s", "x", &json!({ "title": " " , "start": "2020-01-15T13:00:00" }), "@a:x", "$e", 0).is_none());
    }

    /// Milliseconds at `local` in Denver.
    fn denver(local: &str) -> u64 {
        DateTime::from_str(local).unwrap().to_zoned_datetime(zone().0).unwrap().timestamp().as_millisecond() as u64
    }

    fn repeating(start: &str, rule: Value) -> Value {
        json!({
            "title": "Game night",
            "start": start,
            "timeZone": "America/Denver",
            "duration": "PT2H30M",
            "recurrenceRules": [rule],
        })
    }

    #[test]
    fn a_repeating_event_goes_out_with_its_rule() {
        let start = denver("2026-12-12T20:00");
        let draft = EventDraft {
            title: "Game night".into(),
            start_ms: start,
            repeat: Some(Repeat::new(Every::Week, 2)),
            ..Default::default()
        };
        let content = content(&draft, 0, &zone(), None).unwrap();
        assert_eq!(content["recurrenceRules"], json!([{ "@type": "RecurrenceRule", "frequency": "weekly", "interval": 2 }]));
        let back = parse("!s", "x", &content, "@a:x", "$e", start).unwrap();
        assert_eq!(back.repeat, draft.repeat);
        assert_eq!(back.start_ms, start, "the first is the next");
    }

    #[test]
    fn a_repeating_event_shows_its_next_time() {
        let every_other_week = repeating("2026-12-12T20:00:00", json!({ "frequency": "weekly", "interval": 2 }));
        // 12 and 26 December and 9 January have been.
        let e = parse("!s", "x", &every_other_week, "@a:x", "$e", denver("2027-01-10T12:00")).unwrap();
        assert_eq!(e.start_ms, denver("2027-01-23T20:00"));
        assert_eq!(e.end_ms, Some(denver("2027-01-23T22:30")));
        // While one's on, it's that one.
        let on = parse("!s", "x", &every_other_week, "@a:x", "$e", denver("2027-01-09T21:00")).unwrap();
        assert_eq!(on.start_ms, denver("2027-01-09T20:00"));
    }

    #[test]
    fn a_repeat_keeps_its_local_time_over_a_clock_change() {
        // Clocks go forward in Denver on 14 March 2027.
        let weekly = repeating("2027-03-06T20:00:00", json!({ "frequency": "weekly" }));
        let e = parse("!s", "x", &weekly, "@a:x", "$e", denver("2027-03-15T12:00")).unwrap();
        assert_eq!(e.start_ms, denver("2027-03-20T20:00"));
        assert_eq!(denver("2027-03-20T20:00") - denver("2027-03-06T20:00"), 14 * 86_400_000 - 3_600_000);
    }

    #[test]
    fn a_monthly_repeat_skips_months_without_its_day() {
        let monthly = repeating("2027-01-31T19:00:00", json!({ "frequency": "monthly" }));
        let e = parse("!s", "x", &monthly, "@a:x", "$e", denver("2027-02-15T12:00")).unwrap();
        assert_eq!(e.start_ms, denver("2027-03-31T19:00"));
    }

    #[test]
    fn a_repeat_that_has_run_out_shows_its_last() {
        let twice = repeating("2026-12-12T20:00:00", json!({ "frequency": "weekly", "count": 2 }));
        let e = parse("!s", "x", &twice, "@a:x", "$e", denver("2027-01-01T12:00")).unwrap();
        assert_eq!(e.start_ms, denver("2026-12-19T20:00"));
        let until = repeating("2026-12-12T20:00:00", json!({ "frequency": "weekly", "until": "2026-12-27T00:00:00" }));
        let e = parse("!s", "x", &until, "@a:x", "$e", denver("2027-01-01T12:00")).unwrap();
        assert_eq!(e.start_ms, denver("2026-12-26T20:00"));
    }

    #[test]
    fn a_rule_picking_days_is_followed_and_one_beyond_isnt() {
        let third_saturdays =
            repeating("2026-12-19T20:00:00", json!({ "frequency": "monthly", "byDay": [{ "day": "sa", "nthOfPeriod": 3 }] }));
        let e = parse("!s", "x", &third_saturdays, "@a:x", "$e", denver("2027-01-10T12:00")).unwrap();
        assert_eq!(e.start_ms, denver("2027-01-16T20:00"));
        assert_eq!(e.first_start_ms, denver("2026-12-19T20:00"));
        assert_eq!(starts(&e, denver("2027-01-01T00:00"), denver("2027-04-01T00:00")), [
            denver("2027-01-16T20:00"),
            denver("2027-02-20T20:00"),
            denver("2027-03-20T20:00"),
        ]);
        let by_position =
            repeating("2026-12-12T20:00:00", json!({ "frequency": "monthly", "bySetPosition": [-1], "byDay": [{ "day": "mo" }] }));
        let e = parse("!s", "x", &by_position, "@a:x", "$e", denver("2027-01-10T12:00")).unwrap();
        assert_eq!((e.repeat, e.start_ms), (None, denver("2026-12-12T20:00")));
    }

    #[test]
    fn a_skipped_time_is_passed_over() {
        let mut weekly = repeating("2026-12-12T20:00:00", json!({ "frequency": "weekly" }));
        weekly["recurrenceOverrides"] = json!({ "2026-12-19T20:00:00": { "excluded": true } });
        let e = parse("!s", "x", &weekly, "@a:x", "$e", denver("2026-12-14T12:00")).unwrap();
        assert_eq!(e.start_ms, denver("2026-12-26T20:00"));
        // And it goes out again with the event.
        let draft = EventDraft { title: "Game night".into(), start_ms: e.first_start_ms, repeat: e.repeat.clone(), ..Default::default() };
        let back = content(&draft, 1, &zone(), None).unwrap();
        assert_eq!(back["recurrenceOverrides"], weekly["recurrenceOverrides"]);
    }

    #[test]
    fn only_ones_own_rsvp_counts() {
        let content = json!({ SERVER_EVENT_PATCH_TYPE: {
            "participants/@a:x/participationStatus": "accepted",
            "participants/@b:x/participationStatus": "declined",
        }});
        assert_eq!(patch_status(&content, "@a:x", None).as_deref(), Some("accepted"));
        assert_eq!(patch_status(&content, "@c:x", None), None);
        assert_eq!(duration(0), "PT0S");
        assert_eq!(duration(3600), "PT1H");
    }

    #[test]
    fn an_answer_for_one_time_wins_for_that_time_only() {
        let patch = |sender: &str, ts: u64, path: String, status: &str| {
            json!({ "sender": sender, "origin_server_ts": ts, "content": { SERVER_EVENT_PATCH_TYPE: { path: status } } })
        };
        let time = "2026-12-24T20:00:00";
        let events = [
            patch("@a:x", 1, status_path("@a:x", None), "accepted"),
            patch("@a:x", 2, status_path("@a:x", Some(time)), "declined"),
            patch("@b:x", 3, status_path("@b:x", Some(time)), "tentative"),
            // Someone else's answer for @c counts for nothing.
            patch("@b:x", 4, status_path("@c:x", None), "accepted"),
        ];
        assert_eq!(
            status_path("@a:x", Some(time)),
            "recurrenceOverrides/2026-12-24T20:00:00/participants~1@a:x~1participationStatus"
        );
        let every = standing(&events, None);
        assert_eq!(every.into_iter().collect::<Vec<_>>(), [("@a:x".to_owned(), Going::Going)]);
        let then = standing(&events, Some(time));
        assert_eq!(then.into_iter().collect::<Vec<_>>(), [("@b:x".to_owned(), Going::Interested)], "@a isn't going then");
        let other = standing(&events, Some("2026-12-31T20:00:00"));
        assert_eq!(other.into_iter().collect::<Vec<_>>(), [("@a:x".to_owned(), Going::Going)]);
    }
}
