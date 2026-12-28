//! Shared locations, as Element and other apps send them: one place
//! (`m.location`, with MSC3488's fields where the sender gave them) or a
//! live one (MSC3672's beacons, which the SDK gathers under the event that
//! started them). Shown as a card with the place and a way to open it in a
//! maps app. Miscord sends both the same way: where you are once, or live
//! for a while (MSC3489: a `beacon_info` state event, then beacons).

use matrix_sdk::ruma::events::location::AssetType;
use matrix_sdk::ruma::events::room::message::LocationMessageEventContent;
use matrix_sdk_ui::timeline::LiveLocationState;
use serde::Serialize;

/// A place someone shared.
#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct Location {
    /// Where, in degrees; none for a live one with no place sent yet.
    pub latitude: Option<f64>,
    pub longitude: Option<f64>,
    /// How far off it may be, in metres, when the sender said.
    pub uncertainty_m: Option<f64>,
    /// What the place is, when the sender named it.
    pub description: Option<String>,
    /// Where the sender is (or was), not a pin they dropped somewhere.
    pub own: bool,
    /// When it was there (ms since the epoch), when said.
    pub at_ms: Option<u64>,
    /// Shared live: until when (ms since the epoch); none for one place.
    pub live_until: Option<u64>,
    /// Shared live and still going.
    pub live: bool,
}

// Coordinates are checked to be numbers, never NaN.
impl Eq for Location {}

/// Where this device is, as its location service said.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Position {
    pub latitude: f64,
    pub longitude: f64,
    /// How far off it may be, in metres.
    pub accuracy_m: Option<f64>,
}

impl Position {
    /// A position on Earth: numbers, in range.
    pub fn valid(&self) -> bool {
        self.latitude.is_finite()
            && self.longitude.is_finite()
            && (-90.0..=90.0).contains(&self.latitude)
            && (-180.0..=180.0).contains(&self.longitude)
            && self.accuracy_m.is_none_or(|a| a.is_finite() && a >= 0.0)
    }

    /// As a `geo:` URI (RFC 5870), to six places (about 10 cm).
    pub fn geo_uri(&self) -> String {
        let at = format!("geo:{:.6},{:.6}", self.latitude, self.longitude);
        match self.accuracy_m {
            Some(u) => format!("{at};u={}", u.round()),
            None => at,
        }
    }
}

/// An `m.location` message of where we are, with MSC3488's fields (it's us,
/// not a pin) and its plain text for apps without maps.
pub fn message(at: Position, description: Option<&str>, now_ms: u64) -> LocationMessageEventContent {
    use matrix_sdk::ruma::MilliSecondsSinceUnixEpoch;
    let description = description.map(str::trim).filter(|d| !d.is_empty());
    let body = match description {
        Some(d) => format!("{d} ({})", at.geo_uri()),
        None => format!("Location: {}", at.geo_uri()),
    };
    let mut content = LocationMessageEventContent::new(body, at.geo_uri()).with_asset_type(AssetType::Self_);
    if let Some(ts) = matrix_sdk::ruma::UInt::new(now_ms).map(MilliSecondsSinceUnixEpoch) {
        content = content.with_ts(ts);
    }
    if let (Some(d), Some(location)) = (description, content.location.as_mut()) {
        location.description = Some(d.to_owned());
    }
    content
}

/// A `geo:` URI's latitude, longitude and uncertainty (RFC 5870).
pub fn parse_geo(uri: &str) -> Option<(f64, f64, Option<f64>)> {
    let rest = uri
        .trim()
        .strip_prefix("geo:")
        .or_else(|| uri.trim().strip_prefix("GEO:"))?;
    let rest = rest.split('?').next()?;
    let mut parts = rest.split(';');
    let mut coords = parts.next()?.split(',');
    let lat: f64 = coords.next()?.trim().parse().ok()?;
    let lon: f64 = coords.next()?.trim().parse().ok()?;
    if !(-90.0..=90.0).contains(&lat) || !(-180.0..=180.0).contains(&lon) {
        return None;
    }
    let mut uncertainty = None;
    for param in parts {
        let (key, value) = param.split_once('=').unwrap_or((param, ""));
        match key.trim().to_ascii_lowercase().as_str() {
            // Only WGS 84 is a place on Earth's maps.
            "crs" if !value.trim().eq_ignore_ascii_case("wgs84") => return None,
            "u" => uncertainty = value.trim().parse::<f64>().ok().filter(|u| u.is_finite() && *u >= 0.0),
            _ => {}
        }
    }
    Some((lat, lon, uncertainty))
}

/// A description worth showing: not the body other apps write in its
/// place ("Location geo:… at …", a link to a map).
fn named(text: &str) -> Option<String> {
    let text = text.trim();
    let generic = text.is_empty()
        || text.contains("geo:")
        || text.starts_with("http://")
        || text.starts_with("https://")
        || text.eq_ignore_ascii_case("location")
        || text.eq_ignore_ascii_case("live location");
    (!generic).then(|| text.to_owned())
}

/// One place, from an `m.location` message.
pub fn of_message(content: &LocationMessageEventContent) -> Option<Location> {
    let extensible = content.location.as_ref();
    let (latitude, longitude, uncertainty_m) = extensible
        .and_then(|l| parse_geo(&l.uri))
        .or_else(|| parse_geo(&content.geo_uri))?;
    let description = extensible
        .and_then(|l| l.description.as_deref())
        .and_then(named)
        .or_else(|| named(&content.body));
    Some(Location {
        latitude: Some(latitude),
        longitude: Some(longitude),
        uncertainty_m,
        description,
        own: content.asset.as_ref().is_none_or(|a| a.type_ != AssetType::Pin),
        at_ms: content.ts.map(|t| t.get().into()),
        live_until: None,
        live: false,
    })
}

/// A live location: the newest place sent, and how long it's shared.
pub fn of_live(state: &LiveLocationState) -> Location {
    let latest = state.latest_location();
    let place = latest.and_then(|l| parse_geo(l.geo_uri()));
    let started: u64 = state.ts().get().into();
    let timeout = u64::try_from(state.timeout().as_millis()).unwrap_or(u64::MAX);
    Location {
        latitude: place.map(|p| p.0),
        longitude: place.map(|p| p.1),
        uncertainty_m: place.and_then(|p| p.2),
        description: latest
            .and_then(|l| l.description())
            .or(state.description())
            .and_then(named),
        own: state.asset_type() != AssetType::Pin,
        at_ms: latest.map(|l| l.ts().get().into()),
        live_until: Some(started.saturating_add(timeout)),
        live: state.is_live(),
    }
}

/// One line for previews and notifications.
pub fn summary(location: &Location) -> String {
    let what = if location.live_until.is_some() {
        "Live location"
    } else {
        "Location"
    };
    match &location.description {
        Some(d) => format!("📍 {what}: {d}"),
        None => format!("📍 {what}"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_geo_uris() {
        assert_eq!(parse_geo("geo:51.5008,-0.1247"), Some((51.5008, -0.1247, None)));
        assert_eq!(
            parse_geo("geo:51.5008,-0.1247,30;u=35"),
            Some((51.5008, -0.1247, Some(35.0)))
        );
        assert_eq!(
            parse_geo("geo:51.5,0.1;crs=wgs84;u=12.5"),
            Some((51.5, 0.1, Some(12.5)))
        );
        assert_eq!(parse_geo("geo:1,2?z=16"), Some((1.0, 2.0, None)));
        assert_eq!(parse_geo("geo:1,2;crs=Moon-2011"), None, "not on Earth");
        assert_eq!(parse_geo("geo:91,0"), None);
        assert_eq!(parse_geo("geo:NaN,0"), None);

        let here = Position { latitude: 51.50081234, longitude: -0.12470001, accuracy_m: Some(12.4) };
        assert!(here.valid());
        assert_eq!(here.geo_uri(), "geo:51.500812,-0.124700;u=12");
        assert_eq!(parse_geo(&here.geo_uri()), Some((51.500812, -0.1247, Some(12.0))));
        assert!(!Position { latitude: 91.0, ..here }.valid());
        assert!(!Position { accuracy_m: Some(f64::NAN), ..here }.valid());
        let sent = message(here, Some(" Pub "), 1_000);
        let read = of_message(&sent).unwrap();
        assert_eq!(read.description.as_deref(), Some("Pub"));
        assert!(read.own);
        assert_eq!(read.at_ms, Some(1_000));
        assert_eq!(of_message(&message(here, None, 1)).unwrap().description, None);
        assert_eq!(parse_geo("https://example.org"), None);
        assert_eq!(parse_geo("geo:12"), None);
    }

    #[test]
    fn reads_elements_message() {
        let content: LocationMessageEventContent = serde_json::from_value(serde_json::json!({
            "msgtype": "m.location",
            "body": "Location geo:51.5,-0.12;u=20 at 2026-12-14T10:00:00.000Z",
            "geo_uri": "geo:51.5,-0.12;u=20",
            "org.matrix.msc3488.location": {"uri": "geo:51.5,-0.12;u=20", "description": "Big Ben"},
            "org.matrix.msc3488.asset": {"type": "m.pin"},
            "org.matrix.msc3488.ts": 1_781_431_200_000_u64,
        }))
        .unwrap();
        let place = of_message(&content).unwrap();
        assert_eq!(
            (place.latitude, place.longitude, place.uncertainty_m),
            (Some(51.5), Some(-0.12), Some(20.0))
        );
        assert_eq!(place.description.as_deref(), Some("Big Ben"));
        assert!(!place.own, "a pin");
        assert_eq!(place.at_ms, Some(1_781_431_200_000));
        assert_eq!(summary(&place), "📍 Location: Big Ben");
    }

    #[test]
    fn an_old_message_has_its_body_and_uri_only() {
        let content: LocationMessageEventContent = serde_json::from_value(serde_json::json!({
            "msgtype": "m.location",
            "body": "Location geo:10,20 at 2026",
            "geo_uri": "geo:10,20",
        }))
        .unwrap();
        let place = of_message(&content).unwrap();
        assert_eq!((place.latitude, place.longitude), (Some(10.0), Some(20.0)));
        assert_eq!(place.description, None, "the generic body isn't a name");
        assert!(place.own);
        let named: LocationMessageEventContent = serde_json::from_value(serde_json::json!({
            "msgtype": "m.location",
            "body": "The pub",
            "geo_uri": "geo:10,20",
        }))
        .unwrap();
        assert_eq!(of_message(&named).unwrap().description.as_deref(), Some("The pub"));
    }
}
