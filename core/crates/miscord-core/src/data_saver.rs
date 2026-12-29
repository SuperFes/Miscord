//! Data saver: whether it's on, for calls' video, and whether this device's
//! network is metered (mobile data, a hotspot, a capped plan), for the app
//! to turn it on by itself.
//!
//! The network is asked of NetworkManager (most Linux desktops), connman
//! (Sailfish OS) or Windows' own connection cost; elsewhere, and when
//! they can't say, it's not known. Android's own check is the app's.

use std::sync::atomic::{AtomicBool, Ordering};

static ON: AtomicBool = AtomicBool::new(false);

/// Whether data saver is on now.
pub fn on() -> bool {
    ON.load(Ordering::Relaxed)
}

/// Turns data saver on or off, from the app's setting and the network.
pub fn set(on: bool) {
    ON.store(on, Ordering::Relaxed);
}

/// The most a camera is sent at while data saver is on, in bits a second.
pub const CAMERA_BPS: u64 = 300_000;

/// The most frames a second a camera is sent at while data saver is on.
pub const CAMERA_FPS: f64 = 15.0;

/// NetworkManager's `NMMetered`: whether the network is metered, said or
/// guessed (1 and 3), or not (2 and 4); 0 isn't known.
pub fn nm_metered(value: u32) -> Option<bool> {
    match value {
        1 | 3 => Some(true),
        2 | 4 => Some(false),
        _ => None,
    }
}

/// From connman's services, best first, with their `Type` and `State`:
/// whether the one in use is a phone network's.
pub fn connman_metered<'a>(services: impl IntoIterator<Item = (&'a str, &'a str)>) -> Option<bool> {
    services
        .into_iter()
        .find(|(_, state)| matches!(*state, "online" | "ready"))
        .map(|(kind, _)| kind == "cellular")
}

/// Whether this device's network is metered, where that can be found out.
pub async fn metered() -> Option<bool> {
    #[cfg(target_os = "linux")]
    return linux::metered().await;
    #[cfg(windows)]
    return tokio::task::spawn_blocking(windows_metered).await.ok().flatten();
    #[cfg(not(any(target_os = "linux", windows)))]
    None
}

#[cfg(target_os = "linux")]
mod linux {
    use std::collections::HashMap;

    use zbus::zvariant::{OwnedObjectPath, OwnedValue};

    pub async fn metered() -> Option<bool> {
        let bus = zbus::Connection::system().await.ok()?;
        if let Some(m) = network_manager(&bus).await {
            return Some(m);
        }
        connman(&bus).await
    }

    async fn network_manager(bus: &zbus::Connection) -> Option<bool> {
        let proxy = zbus::Proxy::new(
            bus,
            "org.freedesktop.NetworkManager",
            "/org/freedesktop/NetworkManager",
            "org.freedesktop.NetworkManager",
        )
        .await
        .ok()?;
        let value: u32 = proxy.get_property("Metered").await.ok()?;
        super::nm_metered(value)
    }

    async fn connman(bus: &zbus::Connection) -> Option<bool> {
        let proxy = zbus::Proxy::new(bus, "net.connman", "/", "net.connman.Manager").await.ok()?;
        let services: Vec<(OwnedObjectPath, HashMap<String, OwnedValue>)> =
            proxy.call("GetServices", &()).await.ok()?;
        let text = |props: &HashMap<String, OwnedValue>, key: &str| {
            props.get(key).and_then(|v| String::try_from(v.try_clone().ok()?).ok()).unwrap_or_default()
        };
        let services: Vec<(String, String)> =
            services.iter().map(|(_, props)| (text(props, "Type"), text(props, "State"))).collect();
        super::connman_metered(services.iter().map(|(k, s)| (k.as_str(), s.as_str())))
    }
}

/// Windows' word on the internet connection's cost: metered unless it's
/// unrestricted.
#[cfg(windows)]
fn windows_metered() -> Option<bool> {
    use windows::Networking::Connectivity::{NetworkCostType, NetworkInformation};
    let profile = NetworkInformation::GetInternetConnectionProfile().ok()?;
    let cost = profile.GetConnectionCost().ok()?;
    let kind = cost.NetworkCostType().ok()?;
    if kind == NetworkCostType::Unknown {
        return None;
    }
    Some(kind != NetworkCostType::Unrestricted || cost.Roaming().unwrap_or(false))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn network_managers_word_said_or_guessed() {
        assert_eq!(nm_metered(1), Some(true));
        assert_eq!(nm_metered(3), Some(true));
        assert_eq!(nm_metered(2), Some(false));
        assert_eq!(nm_metered(4), Some(false));
        assert_eq!(nm_metered(0), None);
    }

    #[test]
    fn connmans_service_in_use_says() {
        assert_eq!(connman_metered([("wifi", "idle"), ("cellular", "online")]), Some(true));
        assert_eq!(connman_metered([("wifi", "online"), ("cellular", "ready")]), Some(false));
        assert_eq!(connman_metered([("wifi", "idle")]), None);
    }
}
