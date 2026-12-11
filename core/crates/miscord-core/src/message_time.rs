//! Our local time on our messages, as it was when we wrote them: this
//! device's time zone and its offset from UTC then, in each message's
//! content as `com.miscord.local_time`, inside the encryption in encrypted
//! rooms. Only while we show our time zone on our profile (`m.tz`): someone
//! who keeps it to themselves doesn't have it given away by their messages.
//! Readers can show "9:40 PM their time" beside the message's own time; the
//! offset is the one it had then, so it stays right after they travel or the
//! clocks change. Other apps ignore it.

use serde::{Deserialize, Serialize};
use serde_json::Value;

/// The field in a message's content.
pub const FIELD: &str = "com.miscord.local_time";

/// No place on Earth is further than this from UTC (+14:00 is the most);
/// anything past it is nonsense.
const OFFSET_MAX: i32 = 18 * 60;
/// An IANA name, `America/Argentina/ComodRivadavia` and the like.
const ZONE_MAX: usize = 64;

/// The sender's clock when they sent a message.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct LocalTime {
    /// Minutes ahead of UTC (behind when negative) when they sent it.
    #[serde(rename = "offset")]
    pub offset_minutes: i32,
    /// Their time zone's IANA name, as their device knew it.
    #[serde(rename = "tz", default, skip_serializing_if = "Option::is_none")]
    pub zone: Option<String>,
}

impl LocalTime {
    /// This device's, now, if it says what time zone it's in.
    pub fn here() -> Option<Self> {
        let zone = crate::profiles::device_time_zone()?;
        let offset = jiff::tz::TimeZone::system().to_offset(jiff::Timestamp::now()).seconds() / 60;
        Some(Self {
            offset_minutes: offset,
            zone: Some(zone),
        })
    }

    /// The local time `content` (a message's) carries, if it carries a
    /// believable one.
    pub fn of(content: &Value) -> Option<Self> {
        let field = content.get(FIELD)?;
        let offset = i32::try_from(field.get("offset")?.as_i64()?).ok()?;
        if offset.abs() > OFFSET_MAX {
            return None;
        }
        let zone = field
            .get("tz")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|z| !z.is_empty() && z.len() <= ZONE_MAX && !z.chars().any(char::is_control))
            .map(str::to_owned);
        Some(Self {
            offset_minutes: offset,
            zone,
        })
    }

    /// What goes in a message.
    pub fn stamp(&self) -> Option<Value> {
        serde_json::to_value(self).ok()
    }
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    #[test]
    fn a_stamp_reads_back() {
        let time = LocalTime {
            offset_minutes: -360,
            zone: Some("America/Chicago".into()),
        };
        let stamp = time.stamp().unwrap();
        assert_eq!(stamp, json!({ "offset": -360, "tz": "America/Chicago" }));
        assert_eq!(LocalTime::of(&json!({ FIELD: stamp })), Some(time));
    }

    #[test]
    fn what_a_message_carries_is_read_carefully() {
        assert_eq!(LocalTime::of(&json!({ "body": "hi" })), None);
        assert_eq!(LocalTime::of(&json!({ FIELD: "noon" })), None);
        assert_eq!(LocalTime::of(&json!({ FIELD: { "offset": "330" } })), None);
        assert_eq!(LocalTime::of(&json!({ FIELD: { "offset": 5000 } })), None);
        assert_eq!(LocalTime::of(&json!({ FIELD: { "offset": 1.5 } })), None);
        let odd_zone = LocalTime::of(&json!({ FIELD: { "offset": 330, "tz": "x".repeat(200) } })).unwrap();
        assert_eq!(
            odd_zone,
            LocalTime {
                offset_minutes: 330,
                zone: None
            },
            "the offset is still good"
        );
        let no_zone = LocalTime::of(&json!({ FIELD: { "offset": 345 } })).unwrap();
        assert_eq!(no_zone.offset_minutes, 345);
    }
}
