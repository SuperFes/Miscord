//! What the desktop does that Miscord follows, told to the app as
//! commands it alone gets ([`Command::Phone`], [`Command::DesktopQuiet`],
//! [`Command::Locked`]), and our Do Not Disturb passed on to the desktop.
//!
//! - The phone, through KDE Connect: its telephony plugin says on the bus
//!   when the phone rings, and when a call was missed; nothing says when an
//!   answered call ends, but its "pause media during calls" plays paused
//!   players again then, us among them ([`crate::desktop_mpris`]).
//! - Do Not Disturb: Plasma's (`Inhibited` on its notification server, and
//!   its `Inhibit` for ours, which goes when we do), GNOME's (its
//!   notification banners setting, followed only);
//!   on Windows, presentation mode and quiet hours, which are what it tells
//!   apps of.
//! - The screen locked: the screen savers' `ActiveChanged`; on Windows, the
//!   input desktop going.

use std::sync::atomic::{AtomicBool, Ordering};

use crate::desktop::{Command, Settings, desktop};

/// Whether the phone's in a call as far as we know: rung, and not yet
/// missed or seen over.
static PHONE: AtomicBool = AtomicBool::new(false);

/// The phone's call is over, as far as can be told; true if it was on.
pub fn phone_over() -> bool {
    let was = PHONE.swap(false, Ordering::Relaxed);
    if was {
        desktop().from_desktop(Command::Phone {
            on: false,
            caller: String::new(),
        });
    }
    was
}

/// Whether the phone's in a call, as far as we know.
pub fn phone_on() -> bool {
    PHONE.load(Ordering::Relaxed)
}

fn phone_rang(caller: String) {
    PHONE.store(true, Ordering::Relaxed);
    desktop().from_desktop(Command::Phone { on: true, caller });
}

/// Tells the app when `on` changes, and not when it's the same again.
#[derive(Default)]
struct Teller(Option<bool>);

impl Teller {
    fn tell(&mut self, on: bool, command: impl FnOnce(bool) -> Command) {
        if self.0 != Some(on) {
            self.0 = Some(on);
            desktop().from_desktop(command(on));
        }
    }
}

#[cfg(target_os = "linux")]
mod linux {
    use std::collections::HashMap;

    use futures_util::StreamExt;
    use tokio::io::AsyncBufReadExt;
    use zbus::Connection;
    use zbus::fdo::PropertiesProxy;
    use zbus::names::InterfaceName;
    use zbus::zvariant::Value;

    use super::{Teller, phone_over, phone_rang};
    use crate::desktop::{Command, desktop};

    const NOTIFICATIONS: &str = "org.freedesktop.Notifications";
    const NOTIFICATIONS_PATH: &str = "/org/freedesktop/Notifications";
    const BANNERS: [&str; 2] = ["org.gnome.desktop.notifications", "show-banners"];

    fn signals(interface: &'static str, member: &'static str) -> zbus::Result<zbus::MatchRule<'static>> {
        Ok(zbus::MatchRule::builder()
            .msg_type(zbus::message::Type::Signal)
            .interface(interface)?
            .member(member)?
            .build())
    }

    /// KDE Connect's word of the phone, from every phone paired.
    pub async fn phone() -> zbus::Result<()> {
        let conn = Connection::session().await?;
        let rule = signals("org.kde.kdeconnect.device.telephony", "callReceived")?;
        let mut calls = zbus::MessageStream::for_match_rule(rule, &conn, None).await?;
        while let Some(msg) = calls.next().await {
            let Ok(msg) = msg else { continue };
            let Ok((event, number, name)) = msg.body().deserialize::<(String, String, String)>() else {
                continue;
            };
            let caller = if name.trim().is_empty() { number } else { name };
            match event.as_str() {
                // "callReceived" is what it says for a ring; the packet's own
                // words, in case a version says those.
                "callReceived" | "ringing" | "talking" => phone_rang(caller),
                "missedCall" => {
                    phone_over();
                }
                _ => {}
            }
        }
        Ok(())
    }

    async fn plasma(conn: &Connection) -> zbus::Result<PropertiesProxy<'_>> {
        PropertiesProxy::builder(conn)
            .destination(NOTIFICATIONS)?
            .path(NOTIFICATIONS_PATH)?
            .cache_properties(zbus::proxy::CacheProperties::No)
            .build()
            .await
    }

    /// Plasma's Do Not Disturb, if it has one: `Inhibited`.
    async fn plasma_quiet(props: &PropertiesProxy<'_>) -> Option<bool> {
        let v = props
            .get(InterfaceName::from_static_str_unchecked(NOTIFICATIONS), "Inhibited")
            .await
            .ok()?;
        bool::try_from(&v).ok()
    }

    /// GNOME's: its banners off.
    async fn gnome_quiet() -> Option<bool> {
        let out = tokio::process::Command::new("gsettings")
            .arg("get")
            .args(BANNERS)
            .output()
            .await
            .ok()?;
        match String::from_utf8_lossy(&out.stdout).trim() {
            "false" => Some(true),
            "true" => Some(false),
            _ => None,
        }
    }

    /// Follows the desktop's Do Not Disturb.
    pub async fn follow_quiet() -> zbus::Result<()> {
        let conn = Connection::session().await?;
        let props = plasma(&conn).await?;
        let mut teller = Teller::default();
        let tell = |teller: &mut Teller, on| teller.tell(on, |on| Command::DesktopQuiet { on });
        if let Some(on) = plasma_quiet(&props).await {
            tell(&mut teller, on);
            let mut changes = props.receive_properties_changed().await?;
            while let Some(change) = changes.next().await {
                let Ok(args) = change.args() else { continue };
                if args.interface_name.as_str() == NOTIFICATIONS
                    && let Some(v) = args.changed_properties.get("Inhibited")
                    && let Ok(on) = bool::try_from(v)
                {
                    tell(&mut teller, on);
                }
            }
            return Ok(());
        }
        let Some(on) = gnome_quiet().await else {
            tracing::debug!("desktop: no Do Not Disturb to follow here");
            return Ok(());
        };
        tell(&mut teller, on);
        let mut monitor = tokio::process::Command::new("gsettings")
            .arg("monitor")
            .args(BANNERS)
            .stdout(std::process::Stdio::piped())
            .kill_on_drop(true)
            .spawn()
            .map_err(|e| zbus::Error::Failure(e.to_string()))?;
        let Some(out) = monitor.stdout.take() else {
            return Ok(());
        };
        let mut lines = tokio::io::BufReader::new(out).lines();
        // "show-banners: false"
        while let Ok(Some(line)) = lines.next_line().await {
            match line.rsplit(':').next().map(str::trim) {
                Some("false") => tell(&mut teller, true),
                Some("true") => tell(&mut teller, false),
                _ => {}
            }
        }
        Ok(())
    }

    /// Ours put on the desktop's, while it's on: Plasma's `Inhibit`, held
    /// by our connection, so it goes when we do however we go. (GNOME's is
    /// a setting, which would stay off if we went first.) Not when the
    /// desktop's was on already, so it can still be turned off there.
    pub async fn share_quiet() -> zbus::Result<()> {
        let conn = Connection::session().await?;
        let props = plasma(&conn).await?;
        let mut states = desktop().watch_state();
        // Plasma's cookie, when we put it on.
        let mut held: Option<Option<u32>> = None;
        loop {
            let quiet = states.borrow_and_update().status == "dnd";
            if quiet && held.is_none() {
                if let Some(desktop_quiet) = plasma_quiet(&props).await {
                    if !desktop_quiet {
                        let hints: HashMap<&str, Value<'_>> = HashMap::new();
                        let reply = conn
                            .call_method(
                                Some(NOTIFICATIONS),
                                NOTIFICATIONS_PATH,
                                Some(NOTIFICATIONS),
                                "Inhibit",
                                &("app.miscord.miscord", "Do Not Disturb in Miscord", hints),
                            )
                            .await?;
                        held = Some(Some(reply.body().deserialize::<u32>()?));
                    } else {
                        held = Some(None);
                    }
                } else {
                    held = Some(None);
                }
            } else if !quiet && let Some(Some(cookie)) = held.take() {
                let _ = conn
                    .call_method(
                        Some(NOTIFICATIONS),
                        NOTIFICATIONS_PATH,
                        Some(NOTIFICATIONS),
                        "UnInhibit",
                        &(cookie,),
                    )
                    .await;
            }
            if states.changed().await.is_err() {
                return Ok(());
            }
        }
    }

    /// The screen locked and unlocked: Plasma's and the freedesktop screen
    /// saver's `ActiveChanged`, or GNOME's.
    pub async fn lock() -> zbus::Result<()> {
        let conn = Connection::session().await?;
        let fdo =
            zbus::MessageStream::for_match_rule(signals("org.freedesktop.ScreenSaver", "ActiveChanged")?, &conn, None)
                .await?;
        let gnome =
            zbus::MessageStream::for_match_rule(signals("org.gnome.ScreenSaver", "ActiveChanged")?, &conn, None)
                .await?;
        let mut both = futures_util::stream::select(fdo, gnome);
        let mut teller = Teller::default();
        while let Some(msg) = both.next().await {
            let Ok(msg) = msg else { continue };
            if let Ok(on) = msg.body().deserialize::<bool>() {
                teller.tell(on, |on| Command::Locked { on });
            }
        }
        Ok(())
    }
}

#[cfg(windows)]
mod windows_ {
    use std::time::Duration;

    use windows::Win32::System::StationsAndDesktops::{CloseDesktop, DESKTOP_SWITCHDESKTOP, OpenInputDesktop};
    use windows::Win32::UI::Shell::{QUNS_PRESENTATION_MODE, QUNS_QUIET_TIME, SHQueryUserNotificationState};

    use super::Teller;
    use crate::desktop::Command;

    /// Windows says no more than whether apps should keep quiet: in a
    /// presentation, or in the quiet hours after it's set up.
    pub async fn follow_quiet() {
        let mut teller = Teller::default();
        loop {
            if let Ok(state) = unsafe { SHQueryUserNotificationState() } {
                teller.tell(state == QUNS_PRESENTATION_MODE || state == QUNS_QUIET_TIME, |on| {
                    Command::DesktopQuiet { on }
                });
            }
            tokio::time::sleep(Duration::from_secs(10)).await;
        }
    }

    /// Locked: there's no input desktop of ours to open.
    fn locked() -> bool {
        match unsafe { OpenInputDesktop(Default::default(), false, DESKTOP_SWITCHDESKTOP) } {
            Ok(desk) => {
                unsafe {
                    let _ = CloseDesktop(desk);
                }
                false
            }
            Err(_) => true,
        }
    }

    pub async fn lock() {
        let mut teller = Teller::default();
        loop {
            // Asked apart from the waiting: the handle can't be held across it.
            let locked = locked();
            teller.tell(locked, |on| Command::Locked { on });
            tokio::time::sleep(Duration::from_secs(3)).await;
        }
    }
}

/// Follows what the settings say, until dropped.
pub async fn run(settings: Settings) {
    #[cfg(target_os = "linux")]
    {
        let on = |yes: bool, what: &'static str, f| async move {
            if yes {
                let f: std::pin::Pin<Box<dyn Future<Output = zbus::Result<()>> + Send>> = f;
                if let Err(e) = f.await {
                    tracing::info!("desktop: {what}: {e}");
                }
            }
            std::future::pending::<()>().await
        };
        tokio::join!(
            on(settings.phone, "the phone", Box::pin(linux::phone())),
            on(
                settings.follow_quiet,
                "following Do Not Disturb",
                Box::pin(linux::follow_quiet())
            ),
            on(
                settings.share_quiet,
                "sharing Do Not Disturb",
                Box::pin(linux::share_quiet())
            ),
            on(settings.idle_on_lock, "the lock", Box::pin(linux::lock())),
        );
    }
    #[cfg(windows)]
    {
        let follow = async {
            if settings.follow_quiet {
                windows_::follow_quiet().await
            }
            std::future::pending::<()>().await
        };
        let lock = async {
            if settings.idle_on_lock {
                windows_::lock().await
            }
            std::future::pending::<()>().await
        };
        tokio::join!(follow, lock);
    }
    let _ = settings;
    std::future::pending::<()>().await
}
