//! The API on the session bus (Linux): `app.miscord.miscord.Api` at
//! `/app/miscord/miscord/Api`, interface `app.miscord.miscord.Api1`.
//! Methods ask, properties say how things stand (with PropertiesChanged),
//! and `Event(s kind, a{ss} details)` tells what happened.

use std::collections::HashMap;

use tokio::sync::broadcast::error::RecvError;
use zbus::fdo;
use zbus::object_server::SignalEmitter;

use crate::desktop::{BUS_NAME, Command, PATH, State, desktop};

struct Api;

fn ask(command: Command) -> fdo::Result<()> {
    desktop().ask(command).map_err(fdo::Error::Failed)
}

fn state() -> State {
    desktop().state()
}

#[zbus::interface(name = "app.miscord.miscord.Api1")]
impl Api {
    fn mute(&self) -> fdo::Result<()> {
        ask(Command::Mute { on: Some(true) })
    }
    fn unmute(&self) -> fdo::Result<()> {
        ask(Command::Mute { on: Some(false) })
    }
    fn toggle_mute(&self) -> fdo::Result<()> {
        ask(Command::Mute { on: None })
    }
    fn deafen(&self) -> fdo::Result<()> {
        ask(Command::Deafen { on: Some(true) })
    }
    fn undeafen(&self) -> fdo::Result<()> {
        ask(Command::Deafen { on: Some(false) })
    }
    fn toggle_deafen(&self) -> fdo::Result<()> {
        ask(Command::Deafen { on: None })
    }
    /// Push-to-talk: true while held.
    fn talk(&self, on: bool) -> fdo::Result<()> {
        ask(Command::Talk { on })
    }
    fn leave_call(&self) -> fdo::Result<()> {
        ask(Command::Leave)
    }
    /// online, idle, dnd or invisible.
    fn set_status(&self, status: String) -> fdo::Result<()> {
        ask(Command::Status { status })
    }
    /// What we're playing, while nothing else is; details may be empty.
    fn set_playing(&self, name: String, details: String) -> fdo::Result<()> {
        ask(Command::Playing {
            name,
            details: Some(details),
        })
    }
    fn stop_playing(&self) -> fdo::Result<()> {
        ask(Command::StopPlaying)
    }
    /// A room's ID, address (#room:server) or matrix.to link.
    fn open(&self, room: String) -> fdo::Result<()> {
        ask(Command::Open { room })
    }
    fn start_call(&self, room: String) -> fdo::Result<()> {
        ask(Command::Call { room })
    }
    fn show(&self) -> fdo::Result<()> {
        ask(Command::Show)
    }

    #[zbus(property)]
    fn ready(&self) -> bool {
        state().ready
    }
    #[zbus(property)]
    fn unread(&self) -> u32 {
        state().unread
    }
    #[zbus(property)]
    fn mentions(&self) -> u32 {
        state().mentions
    }
    #[zbus(property)]
    fn in_call(&self) -> bool {
        state().in_call
    }
    #[zbus(property)]
    fn call_room(&self) -> String {
        state().call_room
    }
    #[zbus(property)]
    fn call_name(&self) -> String {
        state().call_name
    }
    #[zbus(property)]
    fn muted(&self) -> bool {
        state().muted
    }
    #[zbus(property)]
    fn deafened(&self) -> bool {
        state().deafened
    }
    #[zbus(property)]
    fn talking(&self) -> bool {
        state().talking
    }
    #[zbus(property)]
    fn status(&self) -> String {
        state().status
    }

    #[zbus(signal)]
    async fn event(emitter: &SignalEmitter<'_>, kind: &str, details: HashMap<&str, &str>) -> zbus::Result<()>;
}

/// The properties that differ, told as changed.
async fn tell_changed(api: &Api, to: &SignalEmitter<'_>, before: &State, now: &State) -> zbus::Result<()> {
    if before.ready != now.ready {
        api.ready_changed(to).await?;
    }
    if before.unread != now.unread {
        api.unread_changed(to).await?;
    }
    if before.mentions != now.mentions {
        api.mentions_changed(to).await?;
    }
    if before.in_call != now.in_call {
        api.in_call_changed(to).await?;
    }
    if before.call_room != now.call_room {
        api.call_room_changed(to).await?;
    }
    if before.call_name != now.call_name {
        api.call_name_changed(to).await?;
    }
    if before.muted != now.muted {
        api.muted_changed(to).await?;
    }
    if before.deafened != now.deafened {
        api.deafened_changed(to).await?;
    }
    if before.talking != now.talking {
        api.talking_changed(to).await?;
    }
    if before.status != now.status {
        api.status_changed(to).await?;
    }
    Ok(())
}

async fn run() -> zbus::Result<()> {
    let mut events = desktop().events();
    let mut states = desktop().watch_state();
    let conn = zbus::connection::Builder::session()?
        .name(BUS_NAME)?
        .serve_at(PATH, Api)?
        .build()
        .await?;
    let iface = conn.object_server().interface::<_, Api>(PATH).await?;
    let mut before = states.borrow_and_update().clone();
    loop {
        tokio::select! {
            changed = states.changed() => {
                if changed.is_err() {
                    return Ok(());
                }
                let now = states.borrow_and_update().clone();
                if let Err(e) = tell_changed(&*iface.get().await, iface.signal_emitter(), &before, &now).await {
                    tracing::debug!("desktop api: {e}");
                }
                before = now;
            }
            event = events.recv() => match event {
                Ok(event) => {
                    let details = event.details.iter().map(|(k, v)| (k.as_str(), v.as_str())).collect();
                    if let Err(e) = Api::event(iface.signal_emitter(), &event.kind, details).await {
                        tracing::debug!("desktop api: {e}");
                    }
                }
                Err(RecvError::Lagged(_)) => {}
                Err(RecvError::Closed) => return Ok(()),
            },
        }
    }
}

/// Serves until dropped. With no session bus, or the name taken (another
/// Miscord's), there's nothing to do.
pub async fn serve() {
    if let Err(e) = run().await {
        tracing::info!("desktop api: not on the session bus: {e}");
        std::future::pending::<()>().await;
    }
}

#[cfg(test)]
mod tests {
    use std::sync::{Arc, Mutex};

    use super::*;

    /// On a bus of its own: `dbus-run-session -- cargo test -p miscord-core
    /// desktop_dbus -- --ignored`.
    #[tokio::test]
    #[ignore = "needs a session bus"]
    async fn on_the_bus() {
        let asked = Arc::new(Mutex::new(Vec::new()));
        let seen = asked.clone();
        desktop().set_handler(Some(Arc::new(move |c| seen.lock().unwrap().push(c))));
        desktop().set_state(State { ready: true, status: "online".into(), ..State::default() });
        tokio::spawn(serve());
        let conn = zbus::Connection::session().await.unwrap();
        let call = |name: &'static str| {
            let conn = conn.clone();
            async move { conn.call_method(Some(BUS_NAME), PATH, Some(crate::desktop::INTERFACE), name, &()).await }
        };
        for _ in 0..50 {
            if call("ToggleMute").await.is_ok() {
                break;
            }
            tokio::time::sleep(std::time::Duration::from_millis(50)).await;
        }
        assert_eq!(*asked.lock().unwrap(), [Command::Mute { on: None }]);
        let refused = conn
            .call_method(Some(BUS_NAME), PATH, Some(crate::desktop::INTERFACE), "SetStatus", &("asleep",))
            .await;
        assert!(refused.is_err());

        let rule = zbus::MatchRule::builder()
            .msg_type(zbus::message::Type::Signal)
            .interface(crate::desktop::INTERFACE)
            .unwrap()
            .member("Event")
            .unwrap()
            .build();
        let mut events = zbus::MessageStream::for_match_rule(rule, &conn, None).await.unwrap();
        desktop().set_state(State { ready: true, status: "online".into(), muted: true, ..State::default() });
        use futures_util::StreamExt;
        let msg = events.next().await.unwrap().unwrap();
        let (kind, _): (String, HashMap<String, String>) = msg.body().deserialize().unwrap();
        assert_eq!(kind, "muted");
        let props = zbus::fdo::PropertiesProxy::builder(&conn)
            .destination(BUS_NAME)
            .unwrap()
            .path(PATH)
            .unwrap()
            .build()
            .await
            .unwrap();
        let muted = props
            .get(zbus::names::InterfaceName::from_static_str_unchecked(crate::desktop::INTERFACE), "Muted")
            .await
            .unwrap();
        assert_eq!(bool::try_from(&muted), Ok(true));
    }
}
