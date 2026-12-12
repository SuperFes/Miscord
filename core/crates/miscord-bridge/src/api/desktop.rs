//! Miscord's own API on this computer, for the desktop and scripts: see
//! [`miscord_core::desktop`]. The app does what's asked and says how
//! things stand.

use std::sync::{Arc, Mutex};

use flutter_rust_bridge::frb;
use miscord_core::desktop::{self, Command, Event, Media, Room, Settings, State};
use tokio::task::JoinHandle;

use crate::api::client::RUNTIME;
use crate::frb_generated::StreamSink;

/// What a program asks of the app.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum DesktopCommand {
    /// `None` turns it the other way.
    Mute {
        on: Option<bool>,
    },
    Deafen {
        on: Option<bool>,
    },
    /// Push-to-talk, held down or let go.
    Talk {
        on: bool,
    },
    Leave,
    /// online, idle, dnd or invisible.
    Status {
        status: String,
    },
    Playing {
        name: String,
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
    Show,
    /// The phone's ringing or in a call (KDE Connect), or that's over.
    Phone {
        on: bool,
        caller: String,
    },
    /// The desktop's Do Not Disturb went on or off.
    DesktopQuiet {
        on: bool,
    },
    /// The screen was locked, or unlocked.
    Locked {
        on: bool,
    },
    /// The desktop's media controls: play (`true`), pause, or the other way.
    Media {
        play: Option<bool>,
    },
    /// A room picked in Plasma's search, with the token that lets the
    /// window come forward.
    Found {
        room: String,
        token: Option<String>,
    },
}

impl From<Command> for DesktopCommand {
    fn from(c: Command) -> Self {
        match c {
            Command::Mute { on } => Self::Mute { on },
            Command::Deafen { on } => Self::Deafen { on },
            Command::Talk { on } => Self::Talk { on },
            Command::Leave => Self::Leave,
            Command::Status { status } => Self::Status { status },
            Command::Playing { name, details } => Self::Playing { name, details },
            Command::StopPlaying => Self::StopPlaying,
            Command::Open { room } => Self::Open { room },
            Command::Call { room } => Self::Call { room },
            Command::Show => Self::Show,
            Command::Phone { on, caller } => Self::Phone { on, caller },
            Command::DesktopQuiet { on } => Self::DesktopQuiet { on },
            Command::Locked { on } => Self::Locked { on },
            Command::Media { play } => Self::Media { play },
            Command::Found { room, token } => Self::Found { room, token },
        }
    }
}

/// How things stand, as the app says.
#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct DesktopState {
    pub ready: bool,
    pub unread: u32,
    pub mentions: u32,
    pub in_call: bool,
    pub call_room: String,
    pub call_name: String,
    pub muted: bool,
    pub deafened: bool,
    pub talking: bool,
    /// online, idle, dnd or invisible.
    pub status: String,
}

/// One of an event's details.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DesktopDetail {
    pub key: String,
    pub value: String,
}

/// Settings → Desktop.
#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct DesktopSettings {
    /// Programs here may use the API.
    pub api: bool,
    /// The screen saver and sleep are held off during calls.
    pub awake: bool,
    /// The phone's calls are looked for, through KDE Connect.
    pub phone: bool,
    /// The desktop's Do Not Disturb is followed.
    pub follow_quiet: bool,
    /// Ours puts the desktop's on (Plasma).
    pub share_quiet: bool,
    /// Locking the screen makes us idle at once.
    pub idle_on_lock: bool,
    /// What's playing here, and the call, in the desktop's media controls.
    pub media_controls: bool,
    /// Rooms and people found from Plasma's search.
    pub runner: bool,
}

/// A room or DM, for Plasma's search.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DesktopRoom {
    pub id: String,
    /// As shown: `#general`, or the person's name.
    pub name: String,
    /// The server's name, or "Direct message".
    pub place: String,
    pub direct: bool,
}

/// The rooms and DMs there are, for Plasma's search.
#[frb(sync)]
pub fn set_desktop_rooms(rooms: Vec<DesktopRoom>) {
    desktop::desktop().set_rooms(
        rooms
            .into_iter()
            .map(|r| Room {
                id: r.id,
                name: r.name,
                place: r.place,
                direct: r.direct,
            })
            .collect(),
    );
}

/// A voice message or video playing here.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DesktopMedia {
    pub title: String,
    pub playing: bool,
    /// How long it is, and how far in, in ms; 0 when not known.
    pub length_ms: u64,
    pub position_ms: u64,
}

/// What's playing here, for the desktop's media controls; `None` when
/// nothing is.
#[frb(sync)]
pub fn set_desktop_media(media: Option<DesktopMedia>) {
    desktop::desktop().set_media(media.map(|m| Media {
        title: m.title,
        playing: m.playing,
        length_ms: m.length_ms,
        position_ms: m.position_ms,
    }));
}

static RUNNING: Mutex<Option<JoinHandle<()>>> = Mutex::new(None);

/// Miscord on the desktop, as `settings` say, with what's asked (and what
/// the desktop does) handed to `commands`; started again, the newest
/// listener has them.
pub fn start_desktop(settings: DesktopSettings, commands: StreamSink<DesktopCommand>) {
    set_desktop_settings(settings);
    desktop::desktop().set_handler(Some(Arc::new(move |c: Command| {
        let _ = commands.add(c.into());
    })));
    let mut running = RUNNING.lock().unwrap();
    if running.as_ref().is_none_or(|t| t.is_finished()) {
        *running = Some(RUNTIME.spawn(desktop::run()));
    }
}

/// The app's gone (signed out, or another account's screen): nothing's
/// asked of it, and nothing stands; the API says Miscord isn't ready.
#[frb(sync)]
pub fn stop_desktop() {
    desktop::desktop().set_handler(None);
    desktop::desktop().set_state(State::default());
}

/// Settings → Desktop changed.
#[frb(sync)]
pub fn set_desktop_settings(settings: DesktopSettings) {
    desktop::desktop().set_settings(Settings {
        api: settings.api,
        awake: settings.awake,
        phone: settings.phone,
        follow_quiet: settings.follow_quiet,
        share_quiet: settings.share_quiet,
        idle_on_lock: settings.idle_on_lock,
        media_controls: settings.media_controls,
        runner: settings.runner,
    });
}

/// How things stand now; what changed goes out as events.
#[frb(sync)]
pub fn set_desktop_state(state: DesktopState) {
    desktop::desktop().set_state(State {
        ready: state.ready,
        unread: state.unread,
        mentions: state.mentions,
        in_call: state.in_call,
        call_room: state.call_room,
        call_name: state.call_name,
        muted: state.muted,
        deafened: state.deafened,
        talking: state.talking,
        status: state.status,
    });
}

/// Tells of something that happened: a mention, a DM, a ring.
#[frb(sync)]
pub fn tell_desktop(kind: String, details: Vec<DesktopDetail>) {
    desktop::desktop().tell(Event {
        kind,
        details: details.into_iter().map(|d| (d.key, d.value)).collect(),
    });
}
