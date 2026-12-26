//! Who's online. Our own status (online, idle, do not disturb or
//! invisible) is chosen in the app and kept in the account
//! (`com.miscord.presence`), so every Miscord device shows the same; while
//! the app is out of sight or untouched, online drops to idle. Do not
//! disturb silences notifications on every device, and shows as MSC3026's
//! busy on homeservers that take it (online on the rest). Notifications
//! can also be paused until a time, kept in the same place: every device
//! goes quiet together and comes back on its own when it's over.
//!
//! Other people's presence comes with `/sync`, but sliding sync leaves it
//! out, so the people on screen (a member list, the DM list) are asked
//! about directly every so often. Many homeservers (matrix.org among them)
//! turn presence off and report everyone offline; the app hides presence
//! until someone, us included, shows up as online.

use std::collections::HashMap;
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant};

use futures_util::StreamExt;
use matrix_sdk::Client;
use matrix_sdk::ruma::api::client::presence::{get_presence, set_presence as set_presence_status};
use matrix_sdk::ruma::events::GlobalAccountDataEventType;
use matrix_sdk::ruma::events::presence::PresenceEvent;
use matrix_sdk::ruma::presence::PresenceState;
use matrix_sdk::ruma::{MilliSecondsSinceUnixEpoch, OwnedUserId};
use serde::{Deserialize, Serialize};
use tokio::sync::broadcast;
use tracing::debug;

use crate::session::Result;

const EVENT_TYPE: &str = "com.miscord.presence";

/// MSC3026's busy presence, which homeservers without it refuse.
const BUSY: &str = "org.matrix.msc3026.busy";

/// How long our own change wins over what the store says, while waiting for
/// sync to bring it back.
const WRITE_WINS_FOR: Duration = Duration::from_secs(30);

/// How old a fetched presence may get before it's asked for again.
const FRESH_FOR: Duration = Duration::from_secs(90);

/// How often the people on screen are checked on, and our own presence
/// said again if it's due.
pub const REFRESH_EVERY: Duration = Duration::from_secs(20);

/// How often we say again that we're here. A homeserver counts us offline
/// once it hasn't heard from us for a while (Synapse: 30 seconds), and
/// sliding sync, unlike `/sync`, doesn't count as hearing from us.
const SAY_AGAIN_EVERY: Duration = Duration::from_secs(15);

/// Someone whose presence couldn't be had (no room shared, say) is left
/// this long before being asked again, rather than every few seconds.
const FAILED_WAIT: Duration = Duration::from_secs(600);

/// At most this many people are followed at once; a huge member list
/// would otherwise mean hundreds of requests a minute.
const MAX_TRACKED: usize = 150;

/// Requests in flight at once.
const CONCURRENT: usize = 6;

/// Our own status, as chosen.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Status {
    #[default]
    Online,
    Idle,
    /// Do not disturb: no notifications, on any device.
    Busy,
    /// Shown as offline to everyone, while still using the app.
    Invisible,
}

#[derive(Default, Serialize, Deserialize)]
struct Content {
    #[serde(default)]
    status: Status,
    /// Notifications are paused until then (ms since the epoch).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    paused_until: Option<u64>,
}

impl Content {
    /// The pause, while it lasts.
    fn paused_until(&self, now: u64) -> Option<u64> {
        self.paused_until.filter(|&until| until > now)
    }
}

fn now_ms() -> u64 {
    MilliSecondsSinceUnixEpoch::now().get().into()
}

/// What someone's presence says.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Activity {
    Online,
    Idle,
    /// Do not disturb, from clients and servers that have it.
    Busy,
    Offline,
}

impl From<&PresenceState> for Activity {
    fn from(state: &PresenceState) -> Self {
        match state {
            PresenceState::Online => Activity::Online,
            PresenceState::Unavailable => Activity::Idle,
            PresenceState::Offline => Activity::Offline,
            // MSC3026's `org.matrix.msc3026.busy` and its relatives.
            other if other.as_str().ends_with("busy") => Activity::Busy,
            _ => Activity::Online,
        }
    }
}

/// Someone's presence, as last heard.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct UserPresence {
    pub user_id: String,
    pub activity: Activity,
    /// When they last did something (ms since the epoch), if the server says.
    pub last_active_ts: Option<u64>,
    /// Using a client right now, rather than just connected.
    pub currently_active: bool,
    /// The free-text status the presence API carries; Miscord's own custom
    /// status lives in the profile instead.
    pub status_msg: Option<String>,
}

impl UserPresence {
    fn new(
        user_id: String,
        state: &PresenceState,
        last_active_ago: Option<Duration>,
        currently_active: Option<bool>,
        status_msg: Option<String>,
    ) -> Self {
        let now: u64 = MilliSecondsSinceUnixEpoch::now().get().into();
        Self {
            user_id,
            activity: state.into(),
            last_active_ts: last_active_ago.map(|ago| now.saturating_sub(ago.as_millis() as u64)),
            currently_active: currently_active.unwrap_or(false),
            status_msg: status_msg.filter(|s| !s.trim().is_empty()),
        }
    }

    /// The same as far as anyone could tell: "last active" times worked out
    /// from two answers differ by the time between them.
    fn same(&self, other: &Self) -> bool {
        let close = match (self.last_active_ts, other.last_active_ts) {
            (Some(a), Some(b)) => a.abs_diff(b) < 60_000,
            (a, b) => a == b,
        };
        close
            && self.activity == other.activity
            && self.currently_active == other.currently_active
            && self.status_msg == other.status_msg
    }
}

/// Presence for a session: our status, and what we've heard of others.
pub struct Presences {
    heard: Mutex<HashMap<String, (UserPresence, Instant)>>,
    /// Who couldn't be asked about, and when.
    failed: Mutex<HashMap<String, Instant>>,
    tracked: Mutex<Vec<OwnedUserId>>,
    changes: broadcast::Sender<Vec<UserPresence>>,
    written: Mutex<Option<(Status, Instant)>>,
    /// Our latest pause (or resume), likewise.
    paused: Mutex<Option<(Option<u64>, Instant)>>,
    /// The state last sent and when, so an unchanged one is only sent
    /// again to keep it from timing out.
    applied: Mutex<Option<(PresenceState, Instant)>>,
    /// The app is out of sight.
    away: AtomicBool,
    /// The homeserver refused busy once; do not disturb shows as online
    /// from then on without asking again (Synapse without MSC3026 refuses
    /// it every time, and asking each time doubled our requests).
    no_busy: AtomicBool,
}

impl Default for Presences {
    fn default() -> Self {
        Self {
            heard: Mutex::default(),
            failed: Mutex::default(),
            tracked: Mutex::default(),
            changes: broadcast::Sender::new(64),
            written: Mutex::default(),
            paused: Mutex::default(),
            applied: Mutex::default(),
            away: AtomicBool::new(false),
            no_busy: AtomicBool::new(false),
        }
    }
}

impl Presences {
    /// Our status as chosen, counting a change of ours sync hasn't brought
    /// back yet.
    pub async fn status(&self, client: &Client) -> Status {
        let stored = stored(client).await.status;
        let mut written = self.written.lock().unwrap();
        match *written {
            Some((ours, at)) if ours != stored && at.elapsed() < WRITE_WINS_FOR => ours,
            _ => {
                *written = None;
                stored
            }
        }
    }

    /// Chooses our status, for every device.
    pub async fn set_status(&self, client: &Client, status: Status) -> Result<()> {
        let paused_until = self.paused_until(client).await;
        save(client, &Content { status, paused_until }).await?;
        *self.written.lock().unwrap() = Some((status, Instant::now()));
        self.apply(client).await
    }

    /// When notifications come back, while they're paused, counting a
    /// change of ours sync hasn't brought back yet.
    pub async fn paused_until(&self, client: &Client) -> Option<u64> {
        let now = now_ms();
        let stored = stored(client).await.paused_until(now);
        let mut paused = self.paused.lock().unwrap();
        match *paused {
            Some((ours, at)) if ours != stored && at.elapsed() < WRITE_WINS_FOR => ours.filter(|&u| u > now),
            _ => {
                *paused = None;
                stored
            }
        }
    }

    /// Pauses notifications on every device until `until` (ms since the
    /// epoch), or brings them back with `None`. The status stays as it is.
    pub async fn pause(&self, client: &Client, until: Option<u64>) -> Result<()> {
        let until = until.filter(|&u| u > now_ms());
        let status = self.status(client).await;
        save(client, &Content { status, paused_until: until }).await?;
        *self.paused.lock().unwrap() = Some((until, Instant::now()));
        Ok(())
    }

    /// The app came into or went out of sight; online shows as idle while
    /// it's away.
    pub async fn set_away(&self, client: &Client, away: bool) -> Result<()> {
        self.away.store(away, Ordering::SeqCst);
        self.apply(client).await
    }

    /// Tells the homeserver our presence, if it changed: in every sync
    /// request from now on, and straight away. Called after each sync too,
    /// to follow a status chosen on another device.
    pub async fn apply(&self, client: &Client) -> Result<()> {
        let state = match self.status(client).await {
            Status::Online if self.away.load(Ordering::SeqCst) => PresenceState::Unavailable,
            Status::Online => PresenceState::Online,
            Status::Idle => PresenceState::Unavailable,
            Status::Busy => PresenceState::from(BUSY),
            Status::Invisible => PresenceState::Offline,
        };
        if let Some((sent, at)) = self.applied.lock().unwrap().as_ref()
            && *sent == state
            && (state == PresenceState::Offline || at.elapsed() < SAY_AGAIN_EVERY)
        {
            return Ok(());
        }
        // Remember it first, so syncs while the request is out don't repeat
        // it. A failed one stays remembered too, and is tried again when
        // it's next due rather than after every sync: a rate-limited
        // request repeated at once only gets limited again.
        let changed = self.applied.lock().unwrap().as_ref().is_none_or(|(sent, _)| *sent != state);
        // Saying away again only keeps this device from timing out, and the
        // homeserver shows the most present of an account's devices: while
        // another says online, this one's word changes nothing, and would
        // only use up the account's presence requests.
        if !changed && state == PresenceState::Unavailable && another_device_present(client).await {
            return Ok(());
        }
        *self.applied.lock().unwrap() = Some((state.clone(), Instant::now()));
        if state.as_str() == BUSY {
            set_busy(client, &self.no_busy).await?;
        } else {
            say(client, state).await?;
        }
        // Hear our own back: online here means the server keeps presence.
        // Once a change, not each time it's only said again.
        if changed && let Some(me) = client.user_id().map(|u| u.to_owned()) {
            self.fetch(client, vec![me]).await;
        }
        Ok(())
    }

    /// Syncs from now on leave our presence as it is, until the next
    /// [`Presences::apply`]: a background check isn't us coming online.
    pub async fn quiet(&self, client: &Client) {
        // Offline in a sync request means "don't mark me online".
        let _ = client.set_presence(PresenceState::Offline, None, false).await;
        *self.applied.lock().unwrap() = None;
    }

    /// Everything heard so far.
    pub fn all(&self) -> Vec<UserPresence> {
        self.heard.lock().unwrap().values().map(|(p, _)| p.clone()).collect()
    }

    /// Presence as it changes, a batch at a time.
    pub fn changes(&self) -> broadcast::Receiver<Vec<UserPresence>> {
        self.changes.subscribe()
    }

    /// Follows these people from now on, instead of whoever was followed
    /// before, and asks about any not heard of lately.
    pub async fn track(&self, client: &Client, user_ids: &[String]) {
        let ids: Vec<OwnedUserId> = user_ids
            .iter()
            .filter_map(|id| OwnedUserId::try_from(id.as_str()).ok())
            .take(MAX_TRACKED)
            .collect();
        *self.tracked.lock().unwrap() = ids;
        self.refresh(client).await;
    }

    /// Asks about followed people not heard of lately.
    pub async fn refresh(&self, client: &Client) {
        let stale: Vec<OwnedUserId> = {
            let heard = self.heard.lock().unwrap();
            let mut failed = self.failed.lock().unwrap();
            failed.retain(|_, at| at.elapsed() < FAILED_WAIT);
            self.tracked
                .lock()
                .unwrap()
                .iter()
                .filter(|id| heard.get(id.as_str()).is_none_or(|(_, at)| at.elapsed() >= FRESH_FOR))
                .filter(|id| !failed.contains_key(id.as_str()))
                .cloned()
                .collect()
        };
        if !stale.is_empty() {
            self.fetch(client, stale).await;
        }
    }

    async fn fetch(&self, client: &Client, ids: Vec<OwnedUserId>) {
        let heard: Vec<UserPresence> = futures_util::stream::iter(ids)
            .map(|id| async move {
                match client.send(get_presence::v3::Request::new(id.clone())).await {
                    Ok(r) => Some(UserPresence::new(
                        id.to_string(),
                        &r.presence,
                        r.last_active_ago,
                        r.currently_active,
                        r.status_msg,
                    )),
                    // Not sharing a room with them, say; leave them unknown,
                    // and unasked for a while.
                    Err(e) => {
                        debug!(%id, "presence unavailable: {e}");
                        self.failed.lock().unwrap().insert(id.to_string(), Instant::now());
                        None
                    }
                }
            })
            .buffer_unordered(CONCURRENT)
            .filter_map(|p| async { p })
            .collect()
            .await;
        self.heard_of(heard);
    }

    /// Records presence heard from a request or from sync, and passes on
    /// what changed.
    fn heard_of(&self, presences: Vec<UserPresence>) {
        let now = Instant::now();
        let changed: Vec<UserPresence> = {
            let mut heard = self.heard.lock().unwrap();
            let mut failed = self.failed.lock().unwrap();
            presences
                .into_iter()
                .filter(|p| {
                    let changed = heard.get(&p.user_id).is_none_or(|(old, _)| !old.same(p));
                    heard.insert(p.user_id.clone(), (p.clone(), now));
                    failed.remove(&p.user_id);
                    changed
                })
                .collect()
        };
        if !changed.is_empty() {
            let _ = self.changes.send(changed);
        }
    }

    /// Records presence events `/sync` brings (sliding sync brings none).
    pub fn handle_sync(&self, event: &PresenceEvent) {
        let c = &event.content;
        self.heard_of(vec![UserPresence::new(
            event.sender.to_string(),
            &c.presence,
            c.last_active_ago.map(|ms| Duration::from_millis(ms.into())),
            c.currently_active,
            c.status_msg.clone(),
        )]);
    }
}

/// Tries a presence request once. A homeserver limits how often an account
/// may say its presence (Synapse: once every ten seconds, across all its
/// devices), and the SDK otherwise tries a limited request again and
/// again for as long as it's refused, holding up whoever waits on it:
/// one turned away is said again when it's next due instead.
fn once() -> matrix_sdk::config::RequestConfig {
    matrix_sdk::config::RequestConfig::new().retry_limit(0)
}

/// Whether the homeserver has the account online or busy: with this
/// device away, another device is saying so.
async fn another_device_present(client: &Client) -> bool {
    let Some(me) = client.user_id().map(|u| u.to_owned()) else { return false };
    match client.send(get_presence::v3::Request::new(me)).with_request_config(once()).await {
        Ok(r) => r.presence == PresenceState::Online || r.presence.as_str() == BUSY,
        Err(_) => false,
    }
}

/// Says `state` straight away, tried once, and in every sync request from
/// now on.
async fn say(client: &Client, state: PresenceState) -> matrix_sdk::Result<()> {
    client.set_presence(state.clone(), None, false).await?;
    let me = client.user_id().ok_or(matrix_sdk::Error::AuthenticationRequired)?.to_owned();
    client.send(set_presence_status::v3::Request::new(me, state)).with_request_config(once()).await?;
    Ok(())
}

/// Busy where the homeserver takes it, online where it doesn't. Syncs say
/// online either way, which a homeserver with busy doesn't let override it.
async fn set_busy(client: &Client, no_busy: &AtomicBool) -> matrix_sdk::Result<()> {
    client.set_presence(PresenceState::Online, None, false).await?;
    if no_busy.load(Ordering::SeqCst) {
        return say(client, PresenceState::Online).await;
    }
    let Some(me) = client.user_id().map(|u| u.to_owned()) else {
        return Err(matrix_sdk::Error::AuthenticationRequired);
    };
    let request = set_presence_status::v3::Request::new(me, PresenceState::from(BUSY));
    match client.send(request).with_request_config(once()).await {
        Ok(_) => Ok(()),
        // Refused as a bad request: this homeserver has no busy.
        Err(e) if e.as_client_api_error().is_some_and(|e| e.status_code == 400) => {
            debug!("homeserver has no busy presence ({e}); showing online");
            no_busy.store(true, Ordering::SeqCst);
            say(client, PresenceState::Online).await
        }
        Err(e) => Err(e.into()),
    }
}

/// Do not disturb is on, or notifications are paused, as last synced:
/// notifications stay quiet.
pub(crate) async fn do_not_disturb(client: &Client) -> bool {
    let content = stored(client).await;
    content.status == Status::Busy || content.paused_until(now_ms()).is_some()
}

async fn stored(client: &Client) -> Content {
    let Ok(Some(raw)) = client
        .account()
        .account_data_raw(GlobalAccountDataEventType::from(EVENT_TYPE))
        .await
    else {
        return Content::default();
    };
    serde_json::from_str::<Content>(raw.json().get()).unwrap_or_default()
}

async fn save(client: &Client, content: &Content) -> Result<()> {
    let raw = matrix_sdk::ruma::serde::Raw::new(content)?.cast_unchecked();
    client
        .account()
        .set_account_data_raw(GlobalAccountDataEventType::from(EVENT_TYPE), raw)
        .await?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn states_map_to_activity() {
        assert_eq!(Activity::from(&PresenceState::Online), Activity::Online);
        assert_eq!(Activity::from(&PresenceState::Unavailable), Activity::Idle);
        assert_eq!(Activity::from(&PresenceState::Offline), Activity::Offline);
        assert_eq!(
            Activity::from(&PresenceState::from("org.matrix.msc3026.busy")),
            Activity::Busy
        );
    }

    #[test]
    fn only_changes_are_passed_on() {
        let presences = Presences::default();
        let mut changes = presences.changes();
        let mira = |activity| UserPresence {
            user_id: "@mira:example.org".into(),
            activity,
            last_active_ts: None,
            currently_active: false,
            status_msg: None,
        };
        presences.heard_of(vec![mira(Activity::Online)]);
        presences.heard_of(vec![mira(Activity::Online)]);
        presences.heard_of(vec![mira(Activity::Idle)]);
        assert_eq!(changes.try_recv().unwrap(), vec![mira(Activity::Online)]);
        assert_eq!(changes.try_recv().unwrap(), vec![mira(Activity::Idle)]);
        assert!(changes.try_recv().is_err());
        assert_eq!(presences.all(), vec![mira(Activity::Idle)]);
    }

    #[test]
    fn a_saved_status_reads_back() {
        let json = serde_json::to_string(&Content {
            status: Status::Invisible,
            paused_until: None,
        })
        .unwrap();
        assert_eq!(json, r#"{"status":"invisible"}"#);
        assert_eq!(serde_json::from_str::<Content>("{}").unwrap().status, Status::Online);
    }

    /// A homeserver that turns away every request as too many, counting
    /// those saying our presence.
    async fn refusing_homeserver() -> (String, std::sync::Arc<std::sync::atomic::AtomicUsize>) {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let url = format!("http://{}", listener.local_addr().unwrap());
        let asked = std::sync::Arc::new(std::sync::atomic::AtomicUsize::new(0));
        let counted = asked.clone();
        tokio::spawn(async move {
            while let Ok((mut socket, _)) = listener.accept().await {
                let mut request = [0u8; 4096];
                let read = socket.read(&mut request).await.unwrap_or(0);
                if String::from_utf8_lossy(&request[..read]).starts_with("PUT /_matrix/client/v3/presence/") {
                    counted.fetch_add(1, Ordering::SeqCst);
                }
                let body = r#"{"errcode":"M_LIMIT_EXCEEDED","error":"Too many requests","retry_after_ms":100}"#;
                let response = format!(
                    "HTTP/1.1 429 Too Many Requests\r\nContent-Type: application/json\r\n\
                     Content-Length: {}\r\nConnection: close\r\n\r\n{body}",
                    body.len()
                );
                let _ = socket.write_all(response.as_bytes()).await;
            }
        });
        (url, asked)
    }

    #[tokio::test]
    async fn presence_turned_away_is_given_up_on_at_once() {
        use matrix_sdk::authentication::matrix::MatrixSession;
        use matrix_sdk::ruma::api::MatrixVersion;
        use matrix_sdk::{SessionMeta, SessionTokens};
        let (url, asked) = refusing_homeserver().await;
        let client = Client::builder().homeserver_url(&url).server_versions([MatrixVersion::V1_11]).build().await.unwrap();
        client
            .restore_session(MatrixSession {
                meta: SessionMeta {
                    user_id: "@me:example.org".try_into().unwrap(),
                    device_id: "DEVICE".into(),
                },
                tokens: SessionTokens { access_token: "token".into(), refresh_token: None },
            })
            .await
            .unwrap();
        // Tried again for as long as it's refused, it would never end.
        let said = tokio::time::timeout(Duration::from_secs(5), say(&client, PresenceState::Online))
            .await
            .expect("a refused presence doesn't hold up whoever waits on it");
        assert!(said.is_err());
        assert_eq!(asked.load(Ordering::SeqCst), 1, "asked once, not again and again");
    }

    /// A homeserver that has the account `online` (or not) from another
    /// device, counting those saying our presence.
    async fn homeserver_with_another_device(
        online: std::sync::Arc<AtomicBool>,
    ) -> (String, std::sync::Arc<std::sync::atomic::AtomicUsize>) {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let url = format!("http://{}", listener.local_addr().unwrap());
        let said = std::sync::Arc::new(std::sync::atomic::AtomicUsize::new(0));
        let counted = said.clone();
        tokio::spawn(async move {
            while let Ok((mut socket, _)) = listener.accept().await {
                let mut request = [0u8; 4096];
                let read = socket.read(&mut request).await.unwrap_or(0);
                let request = String::from_utf8_lossy(&request[..read]).into_owned();
                let (status, body) = if request.starts_with("PUT /_matrix/client/v3/presence/") {
                    counted.fetch_add(1, Ordering::SeqCst);
                    ("200 OK", "{}".to_owned())
                } else if request.starts_with("GET /_matrix/client/v3/presence/") {
                    let state = if online.load(Ordering::SeqCst) { "online" } else { "unavailable" };
                    ("200 OK", format!(r#"{{"presence":"{state}"}}"#))
                } else {
                    ("404 Not Found", r#"{"errcode":"M_NOT_FOUND","error":"Not found"}"#.to_owned())
                };
                let response = format!(
                    "HTTP/1.1 {status}\r\nContent-Type: application/json\r\n\
                     Content-Length: {}\r\nConnection: close\r\n\r\n{body}",
                    body.len()
                );
                let _ = socket.write_all(response.as_bytes()).await;
            }
        });
        (url, said)
    }

    #[tokio::test]
    async fn away_is_said_again_only_with_no_other_device_online() {
        use matrix_sdk::authentication::matrix::MatrixSession;
        use matrix_sdk::ruma::api::MatrixVersion;
        use matrix_sdk::{SessionMeta, SessionTokens};
        let online = std::sync::Arc::new(AtomicBool::new(true));
        let (url, said) = homeserver_with_another_device(online.clone()).await;
        let client = Client::builder().homeserver_url(&url).server_versions([MatrixVersion::V1_11]).build().await.unwrap();
        client
            .restore_session(MatrixSession {
                meta: SessionMeta {
                    user_id: "@me:example.org".try_into().unwrap(),
                    device_id: "PHONE".into(),
                },
                tokens: SessionTokens { access_token: "token".into(), refresh_token: None },
            })
            .await
            .unwrap();
        let presences = Presences::default();
        presences.set_away(&client, true).await.unwrap();
        assert_eq!(said.load(Ordering::SeqCst), 1, "going away is a change, so it's said");
        let due = || {
            *presences.applied.lock().unwrap() =
                Some((PresenceState::Unavailable, Instant::now() - SAY_AGAIN_EVERY - Duration::from_secs(1)));
        };
        due();
        presences.apply(&client).await.unwrap();
        assert_eq!(said.load(Ordering::SeqCst), 1, "the desktop's online: nothing to keep up");
        online.store(false, Ordering::SeqCst);
        presences.apply(&client).await.unwrap();
        assert_eq!(said.load(Ordering::SeqCst), 2, "no one else is: away is kept from timing out");
        online.store(true, Ordering::SeqCst);
        presences.set_away(&client, false).await.unwrap();
        assert_eq!(said.load(Ordering::SeqCst), 3, "back online is said, whoever else is");
    }

    #[test]
    fn a_pause_lasts_until_its_end() {
        let content: Content = serde_json::from_str(r#"{"status":"online","paused_until":2000}"#).unwrap();
        assert_eq!(content.paused_until(1999), Some(2000));
        assert_eq!(content.paused_until(2000), None, "over: notifications are back");
        assert_eq!(content.status, Status::Online, "a pause leaves the status alone");
    }
}
