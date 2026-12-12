//! Miscord's own API on this computer, for the desktop and scripts: see
//! [`miscord_core::desktop`]. The app does what's asked and says how
//! things stand.

use std::sync::{Arc, Mutex};

use flutter_rust_bridge::frb;
use miscord_core::desktop::{self, Command, Event, State};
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

static SERVING: Mutex<Option<JoinHandle<()>>> = Mutex::new(None);

/// Starts the API, handing what's asked to `commands`; started again, the
/// newest listener has them.
pub fn start_desktop_api(commands: StreamSink<DesktopCommand>) {
    desktop::desktop().set_handler(Some(Arc::new(move |c: Command| {
        let _ = commands.add(c.into());
    })));
    let mut serving = SERVING.lock().unwrap();
    if serving.as_ref().is_none_or(|t| t.is_finished()) {
        *serving = Some(RUNTIME.spawn(desktop::serve()));
    }
}

/// Stops the API: off the bus, or the pipe closed.
#[frb(sync)]
pub fn stop_desktop_api() {
    desktop::desktop().set_handler(None);
    desktop::desktop().set_state(State::default());
    if let Some(task) = SERVING.lock().unwrap().take() {
        task.abort();
    }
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
