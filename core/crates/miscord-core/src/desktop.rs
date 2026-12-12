//! Miscord's own API on this computer, for the rest of the desktop: on the
//! session bus on Linux ([`crate::desktop_dbus`]) and a named pipe on
//! Windows ([`crate::desktop_pipe`]), both reached by `miscord-ctl`.
//!
//! Only for the user's own programs, and only for controls and counts:
//! mute, deafen, push-to-talk, leave the call, status and what's playing,
//! opening a room or starting a call; how many unread and mentions,
//! whether in a call and muted. Never what's written in messages. Messages,
//! rooms and bots already have Matrix's API on the homeserver.
//!
//! The app does what's asked, as its own buttons would, and says how
//! things stand; events are what changed, and what the app tells of (a
//! mention, a DM, a ring). See `docs/desktop-api.md`.

use std::collections::BTreeMap;
use std::sync::{Arc, LazyLock, Mutex};

use serde::{Deserialize, Serialize};
use tokio::sync::{broadcast, watch};

/// The name on the session bus. The app's own (`app.miscord.miscord`) is
/// GTK's, which keeps one Miscord running.
pub const BUS_NAME: &str = "app.miscord.miscord.Api";
pub const PATH: &str = "/app/miscord/miscord/Api";
pub const INTERFACE: &str = "app.miscord.miscord.Api1";
/// The pipe on Windows, one JSON object a line each way.
pub const PIPE: &str = r"\\.\pipe\miscord-api";

/// Statuses as they're named here.
pub const STATUSES: [&str; 4] = ["online", "idle", "dnd", "invisible"];

/// How things stand, as the app last said.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct State {
    /// Whether the app is up and signed in, saying how things stand.
    pub ready: bool,
    /// What wants us: mentions, DMs and invites, as the badge counts them.
    pub unread: u32,
    /// Mentions alone.
    pub mentions: u32,
    pub in_call: bool,
    /// The call's room, and its name, while in one.
    pub call_room: String,
    pub call_name: String,
    pub muted: bool,
    pub deafened: bool,
    /// Push-to-talk's key is held (or `Talk` said so).
    pub talking: bool,
    /// One of [`STATUSES`].
    pub status: String,
}

/// What a program asks of the app.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "call", rename_all = "snake_case")]
pub enum Command {
    /// `None` turns it the other way.
    Mute {
        #[serde(default)]
        on: Option<bool>,
    },
    Deafen {
        #[serde(default)]
        on: Option<bool>,
    },
    /// Push-to-talk, held down or let go.
    Talk {
        on: bool,
    },
    Leave,
    Status {
        status: String,
    },
    /// A game (or anything) played, shown as ours while nothing else is.
    Playing {
        name: String,
        #[serde(default)]
        details: Option<String>,
    },
    StopPlaying,
    /// A room by ID, address or matrix.to link.
    Open {
        room: String,
    },
    /// Joins a room's call, and opens it.
    Call {
        room: String,
    },
    /// Brings the window forward.
    Show,
    /// The phone's ringing or in a call (KDE Connect), or that's over;
    /// from the desktop, never asked through the API.
    #[serde(skip)]
    Phone {
        on: bool,
        caller: String,
    },
    /// The desktop's Do Not Disturb went on or off.
    #[serde(skip)]
    DesktopQuiet {
        on: bool,
    },
    /// The screen was locked, or unlocked.
    #[serde(skip)]
    Locked {
        on: bool,
    },
    /// The desktop's media controls: what's playing here played (`true`),
    /// paused, or the other way (`None`).
    #[serde(skip)]
    Media {
        play: Option<bool>,
    },
    /// A room picked in Plasma's search (KRunner), with the token that
    /// lets the window come forward.
    #[serde(skip)]
    Found {
        room: String,
        token: Option<String>,
    },
}

/// A room or DM, for Plasma's search.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Room {
    pub id: String,
    /// As shown: `#general`, or the person's name.
    pub name: String,
    /// Where it is: the server's name, or "Direct message".
    pub place: String,
    pub direct: bool,
}

/// A voice message or video playing here, for the desktop's media
/// controls.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Media {
    pub title: String,
    pub playing: bool,
    /// How long it is, and how far in, in ms; 0 when not known.
    pub length_ms: u64,
    pub position_ms: u64,
}

impl Command {
    /// The command, tidied, or why it can't be.
    pub fn check(self) -> Result<Self, String> {
        match self {
            Command::Status { status } => {
                let status = status.trim().to_ascii_lowercase();
                let status = match status.as_str() {
                    "busy" | "do-not-disturb" | "do_not_disturb" => "dnd".to_owned(),
                    "away" => "idle".to_owned(),
                    _ => status,
                };
                if STATUSES.contains(&status.as_str()) {
                    Ok(Command::Status { status })
                } else {
                    Err(format!("no such status; one of {}", STATUSES.join(", ")))
                }
            }
            Command::Playing { name, details } => {
                let name = name.trim().to_owned();
                if name.is_empty() {
                    return Err("playing what? a name's needed".to_owned());
                }
                let details = details.map(|d| d.trim().to_owned()).filter(|d| !d.is_empty());
                Ok(Command::Playing { name, details })
            }
            Command::Open { room } => match room.trim() {
                "" => Err("which room?".to_owned()),
                r => Ok(Command::Open { room: r.to_owned() }),
            },
            Command::Call { room } => match room.trim() {
                "" => Err("which room?".to_owned()),
                r => Ok(Command::Call { room: r.to_owned() }),
            },
            other => Ok(other),
        }
    }
}

/// Something that happened.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Event {
    pub kind: String,
    pub details: BTreeMap<String, String>,
}

impl Event {
    pub fn new(kind: &str, details: &[(&str, &str)]) -> Self {
        Self {
            kind: kind.to_owned(),
            details: details
                .iter()
                .map(|(k, v)| ((*k).to_owned(), (*v).to_owned()))
                .collect(),
        }
    }

    /// As one line on the pipe: `{"event":"muted", …}`.
    pub fn to_json(&self) -> serde_json::Value {
        let mut map = serde_json::Map::new();
        map.insert("event".to_owned(), self.kind.clone().into());
        for (k, v) in &self.details {
            map.insert(k.clone(), v.clone().into());
        }
        map.into()
    }
}

/// The events in going from `before` to `after`.
pub fn changes(before: &State, after: &State) -> Vec<Event> {
    let mut out = Vec::new();
    if before.ready != after.ready {
        out.push(Event::new(if after.ready { "ready" } else { "gone" }, &[]));
    }
    if before.in_call && (!after.in_call || before.call_room != after.call_room) {
        out.push(Event::new(
            "call-left",
            &[("room", &before.call_room), ("name", &before.call_name)],
        ));
    }
    if after.in_call && (!before.in_call || before.call_room != after.call_room) {
        out.push(Event::new(
            "call-joined",
            &[("room", &after.call_room), ("name", &after.call_name)],
        ));
    }
    if before.muted != after.muted {
        out.push(Event::new(if after.muted { "muted" } else { "unmuted" }, &[]));
    }
    if before.deafened != after.deafened {
        out.push(Event::new(if after.deafened { "deafened" } else { "undeafened" }, &[]));
    }
    if before.talking != after.talking {
        out.push(Event::new(if after.talking { "talking" } else { "not-talking" }, &[]));
    }
    if before.status != after.status && !after.status.is_empty() {
        out.push(Event::new("status", &[("status", &after.status)]));
    }
    if before.unread != after.unread || before.mentions != after.mentions {
        out.push(Event::new(
            "counts",
            &[
                ("unread", &after.unread.to_string()),
                ("mentions", &after.mentions.to_string()),
            ],
        ));
    }
    out
}

type Handler = Arc<dyn Fn(Command) + Send + Sync>;

/// Settings → Desktop, as the app says.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Settings {
    /// Programs here may use the API.
    pub api: bool,
    /// The screen saver and sleep are held off during calls.
    pub awake: bool,
    /// The phone's calls are looked for, through KDE Connect.
    pub phone: bool,
    /// The desktop's Do Not Disturb is looked at, for ours to follow.
    pub follow_quiet: bool,
    /// Ours puts the desktop's on.
    pub share_quiet: bool,
    /// Locking the screen makes us idle at once.
    pub idle_on_lock: bool,
    /// What's playing here, and the call, in the desktop's media controls.
    pub media_controls: bool,
    /// Rooms and people found from Plasma's search (KRunner).
    pub runner: bool,
}

/// The app's side: what it does with commands, and how things stand.
pub struct Desktop {
    handler: Mutex<Option<Handler>>,
    state: watch::Sender<State>,
    events: broadcast::Sender<Event>,
    settings: watch::Sender<Settings>,
    media: watch::Sender<Option<Media>>,
    rooms: Mutex<Arc<Vec<Room>>>,
}

static DESKTOP: LazyLock<Desktop> = LazyLock::new(|| Desktop {
    handler: Mutex::new(None),
    state: watch::Sender::new(State::default()),
    events: broadcast::Sender::new(64),
    settings: watch::Sender::new(Settings::default()),
    media: watch::Sender::new(None),
    rooms: Mutex::new(Arc::new(Vec::new())),
});

/// The one there is.
pub fn desktop() -> &'static Desktop {
    &DESKTOP
}

impl Desktop {
    /// What the app does with commands; `None` while it can't.
    pub fn set_handler(&self, handler: Option<Handler>) {
        *self.handler.lock().unwrap() = handler;
    }

    /// Settings → Desktop changed.
    pub fn set_settings(&self, settings: Settings) {
        self.settings.send_if_modified(|s| {
            let changed = *s != settings;
            *s = settings;
            changed
        });
    }

    /// What's playing here now, if anything.
    pub fn set_media(&self, media: Option<Media>) {
        self.media.send_if_modified(|m| {
            let changed = *m != media;
            *m = media;
            changed
        });
    }

    pub fn watch_media(&self) -> watch::Receiver<Option<Media>> {
        self.media.subscribe()
    }

    /// The rooms and DMs there are, for Plasma's search.
    pub fn set_rooms(&self, rooms: Vec<Room>) {
        *self.rooms.lock().unwrap() = Arc::new(rooms);
    }

    pub fn rooms(&self) -> Arc<Vec<Room>> {
        self.rooms.lock().unwrap().clone()
    }

    pub fn settings(&self) -> Settings {
        self.settings.borrow().clone()
    }

    /// Tells the app of something the desktop did (the phone, its Do Not
    /// Disturb, the lock), when there's an app to tell.
    pub fn from_desktop(&self, command: Command) {
        let handler = self.handler.lock().unwrap().clone();
        if let Some(handle) = handler {
            handle(command);
        }
    }

    /// Asks the app for `command`.
    pub fn ask(&self, command: Command) -> Result<(), String> {
        let command = command.check()?;
        let handler = self.handler.lock().unwrap().clone();
        match handler {
            Some(handle) if self.state.borrow().ready => {
                handle(command);
                Ok(())
            }
            _ => Err("Miscord isn't signed in yet".to_owned()),
        }
    }

    /// How things stand now.
    pub fn state(&self) -> State {
        self.state.borrow().clone()
    }

    /// The app says how things stand; what changed goes out as events.
    pub fn set_state(&self, state: State) {
        let before = self.state();
        if before == state {
            return;
        }
        let changed = changes(&before, &state);
        self.state.send_replace(state);
        for event in changed {
            let _ = self.events.send(event);
        }
    }

    /// Something the app tells of: a mention, a DM, a ring.
    pub fn tell(&self, event: Event) {
        let _ = self.events.send(event);
    }

    pub fn events(&self) -> broadcast::Receiver<Event> {
        self.events.subscribe()
    }

    pub fn watch_state(&self) -> watch::Receiver<State> {
        self.state.subscribe()
    }
}

/// Everything of ours on the desktop, as the settings say, for as long as
/// the app runs: the API, staying awake in calls, the phone, Do Not
/// Disturb and the lock. Started again as the settings change.
pub async fn run() {
    let mut settings = desktop().settings.subscribe();
    loop {
        let now = settings.borrow_and_update().clone();
        let api = async {
            if now.api {
                serve().await
            } else {
                std::future::pending().await
            }
        };
        tokio::select! {
            () = api => {}
            () = crate::desktop_awake::run(now.awake) => {}
            () = crate::desktop_watch::run(now.clone()) => {}
            () = media_controls(now.media_controls) => {}
            () = runner(now.runner) => {}
            changed = settings.changed() => if changed.is_err() { return },
        }
    }
}

async fn runner(on: bool) {
    #[cfg(target_os = "linux")]
    crate::desktop_krunner::run(on).await;
    let _ = on;
    std::future::pending::<()>().await
}

async fn media_controls(on: bool) {
    #[cfg(target_os = "linux")]
    if on {
        crate::desktop_mpris::run().await;
    }
    let _ = on;
    std::future::pending::<()>().await
}

/// Serves the API until dropped: on the session bus, or the pipe.
pub async fn serve() {
    #[cfg(target_os = "linux")]
    crate::desktop_dbus::serve().await;
    #[cfg(windows)]
    crate::desktop_pipe::serve().await;
    #[cfg(not(any(target_os = "linux", windows)))]
    std::future::pending::<()>().await;
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn statuses_by_other_names() {
        let ok = |s: &str| Command::Status { status: s.into() }.check();
        assert_eq!(ok("DND"), Ok(Command::Status { status: "dnd".into() }));
        assert_eq!(ok("busy"), Ok(Command::Status { status: "dnd".into() }));
        assert_eq!(ok(" away"), Ok(Command::Status { status: "idle".into() }));
        assert!(ok("asleep").is_err());
    }

    #[test]
    fn playing_needs_a_name() {
        let play = |n: &str, d: Option<&str>| {
            Command::Playing {
                name: n.into(),
                details: d.map(Into::into),
            }
            .check()
        };
        assert!(play("  ", None).is_err());
        assert_eq!(
            play(" Celeste ", Some(" ")),
            Ok(Command::Playing {
                name: "Celeste".into(),
                details: None
            })
        );
    }

    #[test]
    fn commands_from_the_pipe() {
        let c: Command = serde_json::from_str(r#"{"call":"mute"}"#).unwrap();
        assert_eq!(c, Command::Mute { on: None });
        let c: Command = serde_json::from_str(r#"{"call":"deafen","on":false}"#).unwrap();
        assert_eq!(c, Command::Deafen { on: Some(false) });
        let c: Command = serde_json::from_str(r#"{"call":"stop_playing"}"#).unwrap();
        assert_eq!(c, Command::StopPlaying);
        assert!(serde_json::from_str::<Command>(r#"{"call":"send","text":"hi"}"#).is_err());
        // Only the desktop says these.
        assert!(serde_json::from_str::<Command>(r#"{"call":"phone","on":true,"caller":"x"}"#).is_err());
    }

    #[test]
    fn what_changed() {
        let before = State {
            ready: true,
            status: "online".into(),
            ..State::default()
        };
        let joined = State {
            in_call: true,
            call_room: "!a:x".into(),
            call_name: "General".into(),
            muted: true,
            ..before.clone()
        };
        let kinds = |e: Vec<Event>| e.into_iter().map(|e| e.kind).collect::<Vec<_>>();
        assert_eq!(kinds(changes(&before, &joined)), ["call-joined", "muted"]);
        let moved = State {
            call_room: "!b:x".into(),
            call_name: "Games".into(),
            ..joined.clone()
        };
        let e = changes(&joined, &moved);
        assert_eq!(kinds(e.clone()), ["call-left", "call-joined"]);
        assert_eq!(e[0].details["room"], "!a:x");
        assert_eq!(e[1].details["name"], "Games");
        let counted = State {
            unread: 3,
            mentions: 1,
            ..before.clone()
        };
        let e = changes(&before, &counted);
        assert_eq!(
            e[0].to_json(),
            serde_json::json!({"event": "counts", "unread": "3", "mentions": "1"})
        );
        assert!(changes(&before, &before).is_empty());
    }

    #[test]
    fn nothing_asked_before_ready() {
        // Its own, not the shared one.
        let d = Desktop {
            handler: Mutex::new(None),
            state: watch::Sender::new(State::default()),
            events: broadcast::Sender::new(4),
            settings: watch::Sender::new(Settings::default()),
            media: watch::Sender::new(None),
            rooms: Mutex::new(Arc::new(Vec::new())),
        };
        let asked = Arc::new(Mutex::new(Vec::new()));
        let seen = asked.clone();
        d.set_handler(Some(Arc::new(move |c| seen.lock().unwrap().push(c))));
        assert!(d.ask(Command::Leave).is_err());
        d.set_state(State {
            ready: true,
            ..State::default()
        });
        assert_eq!(d.ask(Command::Leave), Ok(()));
        assert!(d.ask(Command::Open { room: " ".into() }).is_err());
        assert_eq!(*asked.lock().unwrap(), [Command::Leave]);
    }
}
