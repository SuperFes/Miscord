//! When we're in a meeting, from a calendar of ours: the private iCalendar
//! link Google Calendar, Outlook, Nextcloud, Proton and the rest give, read
//! every so often, so our status can say "In a meeting" until it ends.
//!
//! Only what decides busy is read from it: each event's times, how it
//! repeats (as far as [`crate::recurrence`] follows rules), the times it
//! skips or moved, and whether it's cancelled or marked free. All-day
//! events don't count; nor does anything that's only tentative. The link
//! stays on the device that has it; nothing from the calendar leaves it
//! but the status.

use std::collections::HashMap;
use std::sync::{LazyLock, Mutex};
use std::time::{Duration, Instant};

use jiff::civil::{Date, DateTime, Weekday};
use jiff::tz::TimeZone;
use jiff::{Timestamp, ZonedDateTime};

use crate::recurrence::{Every, NthDay, Repeat};
use crate::session::{Error, Result};

/// How often the calendar's read again.
pub const READ_EVERY: Duration = Duration::from_secs(10 * 60);

/// Meetings this close together count as one stretch.
const BACK_TO_BACK_MS: u64 = 5 * 60_000;

/// The biggest calendar read.
const MOST_BYTES: usize = 16 * 1024 * 1024;

/// One event that makes us busy.
#[derive(Debug, Clone, PartialEq)]
pub struct Meeting {
    pub title: String,
    /// Its first time.
    pub first: ZonedDateTime,
    pub length_ms: u64,
    pub repeat: Option<Repeat>,
}

/// Busy until then, in this.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Busy {
    pub until_ms: u64,
    pub title: String,
}

fn millis(at: &ZonedDateTime) -> u64 {
    at.timestamp().as_millisecond().max(0) as u64
}

/// A calendar's lines, unfolded: name, parameters, value.
/// A line: its name, parameters and value.
type Line = (String, Vec<(String, String)>, String);

fn lines(ics: &str) -> Vec<Line> {
    let mut unfolded: Vec<String> = Vec::new();
    for raw in ics.split('\n') {
        let line = raw.strip_suffix('\r').unwrap_or(raw);
        if let Some(rest) = line.strip_prefix(' ').or_else(|| line.strip_prefix('\t')) {
            if let Some(last) = unfolded.last_mut() {
                last.push_str(rest);
            }
        } else if !line.is_empty() {
            unfolded.push(line.to_owned());
        }
    }
    unfolded
        .into_iter()
        .filter_map(|line| {
            // The value starts at the first colon outside quotes.
            let mut quoted = false;
            let colon = line.char_indices().find(|&(_, c)| {
                if c == '"' {
                    quoted = !quoted;
                }
                c == ':' && !quoted
            })?;
            let (head, value) = (&line[..colon.0], &line[colon.0 + 1..]);
            let mut parts = head.split(';');
            let name = parts.next()?.to_ascii_uppercase();
            let params = parts
                .filter_map(|p| {
                    let (k, v) = p.split_once('=')?;
                    Some((k.to_ascii_uppercase(), v.trim_matches('"').to_owned()))
                })
                .collect();
            Some((name, params, value.to_owned()))
        })
        .collect()
}

fn param<'a>(params: &'a [(String, String)], name: &str) -> Option<&'a str> {
    params.iter().find(|(k, _)| k == name).map(|(_, v)| v.as_str())
}

fn unescape(text: &str) -> String {
    text.replace("\\n", " ")
        .replace("\\N", " ")
        .replace("\\,", ",")
        .replace("\\;", ";")
        .replace("\\\\", "\\")
}

/// A zone by its name: IANA's, or the Windows names Outlook writes.
fn zone(name: &str) -> Option<TimeZone> {
    if let Ok(tz) = TimeZone::get(name) {
        return Some(tz);
    }
    let iana = match name {
        "UTC" | "Coordinated Universal Time" => "Etc/UTC",
        "GMT Standard Time" => "Europe/London",
        "W. Europe Standard Time" => "Europe/Berlin",
        "Romance Standard Time" => "Europe/Paris",
        "Central Europe Standard Time" => "Europe/Budapest",
        "Central European Standard Time" => "Europe/Warsaw",
        "E. Europe Standard Time" => "Europe/Chisinau",
        "FLE Standard Time" => "Europe/Kiev",
        "GTB Standard Time" => "Europe/Bucharest",
        "Russian Standard Time" => "Europe/Moscow",
        "Turkey Standard Time" => "Europe/Istanbul",
        "Israel Standard Time" => "Asia/Jerusalem",
        "South Africa Standard Time" => "Africa/Johannesburg",
        "Arabian Standard Time" => "Asia/Dubai",
        "India Standard Time" => "Asia/Kolkata",
        "China Standard Time" => "Asia/Shanghai",
        "Singapore Standard Time" => "Asia/Singapore",
        "Tokyo Standard Time" => "Asia/Tokyo",
        "Korea Standard Time" => "Asia/Seoul",
        "AUS Eastern Standard Time" => "Australia/Sydney",
        "E. Australia Standard Time" => "Australia/Brisbane",
        "W. Australia Standard Time" => "Australia/Perth",
        "New Zealand Standard Time" => "Pacific/Auckland",
        "Eastern Standard Time" => "America/New_York",
        "Central Standard Time" => "America/Chicago",
        "Mountain Standard Time" => "America/Denver",
        "US Mountain Standard Time" => "America/Phoenix",
        "Pacific Standard Time" => "America/Los_Angeles",
        "Alaskan Standard Time" => "America/Anchorage",
        "Hawaiian Standard Time" => "Pacific/Honolulu",
        "Atlantic Standard Time" => "America/Halifax",
        "Newfoundland Standard Time" => "America/St_Johns",
        "Canada Central Standard Time" => "America/Regina",
        "Mexico Standard Time" | "Central Standard Time (Mexico)" => "America/Mexico_City",
        "SA Pacific Standard Time" => "America/Bogota",
        "E. South America Standard Time" => "America/Sao_Paulo",
        "Argentina Standard Time" => "America/Buenos_Aires",
        _ => return None,
    };
    TimeZone::get(iana).ok()
}

/// A time as written, in its zone (`TZID`), UTC (`Z`) or the calendar's own
/// (floating, taken as `local`); and whether it's a whole day.
fn time(value: &str, params: &[(String, String)], local: &TimeZone) -> Option<(ZonedDateTime, bool)> {
    if param(params, "VALUE") == Some("DATE") || (value.len() == 8 && value.bytes().all(|b| b.is_ascii_digit())) {
        let date = Date::strptime("%Y%m%d", value).ok()?;
        return Some((date.to_zoned_datetime(local.clone()).ok()?, true));
    }
    let (civil, utc) = match value.strip_suffix('Z') {
        Some(v) => (v, true),
        None => (value, false),
    };
    let civil = DateTime::strptime("%Y%m%dT%H%M%S", civil).ok()?;
    let tz = if utc {
        TimeZone::UTC
    } else {
        param(params, "TZID").and_then(zone).unwrap_or_else(|| local.clone())
    };
    Some((civil.to_zoned_datetime(tz).ok()?, false))
}

/// An ISO 8601 duration as RFC 5545 writes them: `PT1H30M`, `P1D`, `P1W`.
fn duration_ms(value: &str) -> Option<u64> {
    let v = value.strip_prefix('+').unwrap_or(value).strip_prefix('P')?;
    let (mut ms, mut number, mut in_time) = (0u64, String::new(), false);
    for c in v.chars() {
        match c {
            'T' => in_time = true,
            '0'..='9' => number.push(c),
            _ => {
                let n: u64 = number.parse().ok()?;
                number.clear();
                ms += n * match (c, in_time) {
                    ('W', false) => 7 * 86_400_000,
                    ('D', false) => 86_400_000,
                    ('H', true) => 3_600_000,
                    ('M', true) => 60_000,
                    ('S', true) => 1000,
                    _ => return None,
                };
            }
        }
    }
    number.is_empty().then_some(ms)
}

/// An `RRULE`, if it's one [`Repeat`] follows.
fn rule(value: &str, tz: &TimeZone) -> Option<Repeat> {
    let mut repeat: Option<Repeat> = None;
    let parts: Vec<(String, String)> = value
        .split(';')
        .filter_map(|p| p.split_once('=').map(|(k, v)| (k.to_ascii_uppercase(), v.to_owned())))
        .collect();
    let every = match parts.iter().find(|(k, _)| k == "FREQ")?.1.as_str() {
        "DAILY" => Every::Day,
        "WEEKLY" => Every::Week,
        "MONTHLY" => Every::Month,
        "YEARLY" => Every::Year,
        _ => return None,
    };
    let interval = parts
        .iter()
        .find(|(k, _)| k == "INTERVAL")
        .and_then(|(_, v)| v.parse().ok())
        .unwrap_or(1);
    let r = repeat.insert(Repeat::new(every, interval));
    for (k, v) in &parts {
        match k.as_str() {
            "FREQ" | "INTERVAL" | "WKST" => {}
            "COUNT" => r.count = Some(v.parse().ok()?),
            "UNTIL" => {
                let (at, _) = time(v, &[], tz)?;
                // A date alone runs to the end of that day.
                r.until_ms = Some(millis(&at) + if v.len() == 8 { 86_399_999 } else { 0 });
            }
            "BYDAY" => {
                for day in v.split(',') {
                    let split = day.len().checked_sub(2)?;
                    let (nth, code) = day.split_at(split);
                    let weekday = match code {
                        "MO" => Weekday::Monday,
                        "TU" => Weekday::Tuesday,
                        "WE" => Weekday::Wednesday,
                        "TH" => Weekday::Thursday,
                        "FR" => Weekday::Friday,
                        "SA" => Weekday::Saturday,
                        "SU" => Weekday::Sunday,
                        _ => return None,
                    };
                    let nth = if nth.is_empty() {
                        0
                    } else {
                        nth.trim_start_matches('+').parse().ok()?
                    };
                    r.days.push(NthDay {
                        weekday: weekday.to_monday_one_offset() as u8,
                        nth,
                    });
                }
            }
            "BYMONTHDAY" => {
                for d in v.split(',') {
                    r.month_days.push(d.parse().ok()?);
                }
            }
            "BYMONTH" => {
                for m in v.split(',') {
                    r.months.push(m.parse().ok()?);
                }
            }
            // By hour, week number, set position…: not followed.
            _ => return None,
        }
    }
    repeat
}

#[derive(Default)]
struct Draft {
    uid: String,
    title: String,
    start: Option<(ZonedDateTime, bool)>,
    end: Option<(ZonedDateTime, bool)>,
    duration_ms: Option<u64>,
    rrule: Option<String>,
    exdates: Vec<u64>,
    recurrence_id: Option<u64>,
    free: bool,
    cancelled: bool,
    tentative: bool,
}

/// What makes us busy in calendar `ics`, its floating times taken as
/// `local`'s.
pub fn meetings(ics: &str, local: &TimeZone) -> Vec<Meeting> {
    let mut drafts = Vec::new();
    let mut current: Option<Draft> = None;
    // Inside an alarm or a time zone's rules, lines aren't the event's.
    let mut nested = 0;
    for (name, params, value) in lines(ics) {
        match (name.as_str(), value.to_ascii_uppercase().as_str()) {
            ("BEGIN", "VEVENT") => current = Some(Draft::default()),
            ("END", "VEVENT") => drafts.extend(current.take()),
            ("BEGIN", _) if current.is_some() => nested += 1,
            ("END", _) if current.is_some() => nested -= 1,
            _ => {}
        }
        let Some(d) = current.as_mut() else { continue };
        if nested > 0 {
            continue;
        }
        match name.as_str() {
            "UID" => d.uid = value,
            "SUMMARY" => d.title = unescape(&value),
            "DTSTART" => d.start = time(&value, &params, local),
            "DTEND" => d.end = time(&value, &params, local),
            "DURATION" => d.duration_ms = duration_ms(&value),
            "RRULE" => d.rrule = Some(value),
            "EXDATE" => d.exdates.extend(
                value
                    .split(',')
                    .filter_map(|v| time(v, &params, local))
                    .map(|(t, _)| millis(&t)),
            ),
            "RECURRENCE-ID" => d.recurrence_id = time(&value, &params, local).map(|(t, _)| millis(&t)),
            "TRANSP" => d.free = value.eq_ignore_ascii_case("TRANSPARENT"),
            "STATUS" => {
                d.cancelled = value.eq_ignore_ascii_case("CANCELLED");
                d.tentative = value.eq_ignore_ascii_case("TENTATIVE");
            }
            "X-MICROSOFT-CDO-BUSYSTATUS" => d.free = value.eq_ignore_ascii_case("FREE"),
            _ => {}
        }
    }
    // A time moved or cancelled on its own is skipped in the series.
    let mut moved: HashMap<String, Vec<u64>> = HashMap::new();
    for d in &drafts {
        if let Some(at) = d.recurrence_id {
            moved.entry(d.uid.clone()).or_default().push(at);
        }
    }
    drafts
        .into_iter()
        .filter_map(|d| {
            let (first, all_day) = d.start?;
            if all_day || d.free || d.cancelled || d.tentative {
                return None;
            }
            let length_ms = match (d.end, d.duration_ms) {
                (Some((end, _)), _) => millis(&end).saturating_sub(millis(&first)),
                (None, Some(ms)) => ms,
                (None, None) => 0,
            };
            if length_ms == 0 {
                return None;
            }
            let repeat = match (&d.rrule, d.recurrence_id) {
                (Some(r), None) => {
                    let mut repeat = rule(r, first.time_zone())?;
                    repeat.skipped = d.exdates.clone();
                    repeat.skipped.extend(moved.get(&d.uid).into_iter().flatten());
                    Some(repeat)
                }
                _ => None,
            };
            Some(Meeting {
                title: d.title,
                first,
                length_ms,
                repeat,
            })
        })
        .collect()
}

/// The times `meeting` is on that overlap `from_ms` to `until_ms`.
fn times(meeting: &Meeting, from_ms: u64, until_ms: u64) -> Vec<(u64, u64)> {
    let starts = match &meeting.repeat {
        Some(repeat) => repeat.starts(&meeting.first, from_ms.saturating_sub(meeting.length_ms), until_ms),
        None => vec![millis(&meeting.first)],
    };
    starts
        .into_iter()
        .map(|s| (s, s + meeting.length_ms))
        .filter(|&(s, e)| s < until_ms && e > from_ms)
        .collect()
}

/// Whether we're in a meeting at `now_ms`, and until when: to the end of
/// the last one running on from it back to back.
pub fn busy(meetings: &[Meeting], now_ms: u64) -> Option<Busy> {
    let horizon = now_ms + 12 * 3_600_000;
    let mut spans: Vec<(u64, u64, &str)> = meetings
        .iter()
        .flat_map(|m| {
            times(m, now_ms, horizon)
                .into_iter()
                .map(move |(s, e)| (s, e, m.title.as_str()))
        })
        .collect();
    spans.sort_by_key(|&(s, _, _)| s);
    let (_, mut until, title) = *spans.iter().find(|&&(s, e, _)| s <= now_ms && e > now_ms)?;
    for &(s, e, _) in &spans {
        if s <= until + BACK_TO_BACK_MS && e > until {
            until = e;
        }
    }
    Some(Busy {
        until_ms: until,
        title: title.to_owned(),
    })
}

struct Read {
    at: Instant,
    etag: Option<String>,
    meetings: Vec<Meeting>,
}

static READ: LazyLock<Mutex<HashMap<String, Read>>> = LazyLock::new(Default::default);

/// Whether we're in a meeting now, by the calendar at `url`, read again
/// once it's [`READ_EVERY`] old (or not at all, while it hasn't changed).
pub async fn busy_now(url: &str) -> Result<Option<Busy>> {
    let url = url.trim().replacen("webcal://", "https://", 1);
    if !url.starts_with("https://") && !url.starts_with("http://") {
        return Err(Error::Invalid("That isn't a calendar link.".into()));
    }
    let (due, etag) = {
        let read = READ.lock().unwrap();
        match read.get(&url) {
            Some(r) => (r.at.elapsed() >= READ_EVERY, r.etag.clone()),
            None => (true, None),
        }
    };
    if due {
        let failed = |e: reqwest::Error| Error::Invalid(format!("The calendar couldn't be read: {e}"));
        let mut request = crate::net::builder().build().map_err(failed)?.get(&url);
        if let Some(etag) = &etag {
            request = request.header(reqwest::header::IF_NONE_MATCH, etag);
        }
        let response = request.send().await.map_err(failed)?;
        let status = response.status();
        if status == reqwest::StatusCode::NOT_MODIFIED {
            if let Some(r) = READ.lock().unwrap().get_mut(&url) {
                r.at = Instant::now();
            }
        } else if !status.is_success() {
            return Err(Error::Invalid(format!("The calendar couldn't be read ({status}).")));
        } else {
            let etag = response
                .headers()
                .get(reqwest::header::ETAG)
                .and_then(|v| v.to_str().ok())
                .map(str::to_owned);
            let bytes = response.bytes().await.map_err(failed)?;
            if bytes.len() > MOST_BYTES {
                return Err(Error::Invalid("That calendar is too big to read.".into()));
            }
            let text = String::from_utf8_lossy(&bytes);
            if !text.contains("BEGIN:VCALENDAR") {
                return Err(Error::Invalid("That isn't a calendar link.".into()));
            }
            let (local, _) = crate::server_events::local_zone();
            let meetings = meetings(&text, &local);
            READ.lock().unwrap().insert(
                url.clone(),
                Read {
                    at: Instant::now(),
                    etag,
                    meetings,
                },
            );
        }
    }
    let now = Timestamp::now().as_millisecond().max(0) as u64;
    Ok(READ.lock().unwrap().get(&url).and_then(|r| busy(&r.meetings, now)))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn at(s: &str) -> u64 {
        let (t, _) = time(s, &[], &TimeZone::UTC).unwrap();
        millis(&t)
    }

    const CALENDAR: &str = "BEGIN:VCALENDAR\r\n\
VERSION:2.0\r\n\
BEGIN:VTIMEZONE\r\n\
TZID:W. Europe Standard Time\r\n\
BEGIN:STANDARD\r\n\
DTSTART:16010101T030000\r\n\
END:STANDARD\r\n\
END:VTIMEZONE\r\n\
BEGIN:VEVENT\r\n\
UID:standup\r\n\
SUMMARY:Stand\r\n  up\r\n\
DTSTART;TZID=Europe/Berlin:20261207T093000\r\n\
DTEND;TZID=Europe/Berlin:20261207T094500\r\n\
RRULE:FREQ=WEEKLY;BYDAY=MO,WE,FR\r\n\
EXDATE;TZID=Europe/Berlin:20261216T093000\r\n\
BEGIN:VALARM\r\n\
TRIGGER:-PT10M\r\n\
DTSTART:20000101T000000Z\r\n\
END:VALARM\r\n\
END:VEVENT\r\n\
BEGIN:VEVENT\r\n\
UID:standup\r\n\
RECURRENCE-ID;TZID=Europe/Berlin:20261218T093000\r\n\
SUMMARY:Stand up (late)\r\n\
DTSTART;TZID=Europe/Berlin:20261218T113000\r\n\
DURATION:PT15M\r\n\
END:VEVENT\r\n\
BEGIN:VEVENT\r\n\
UID:review\r\n\
SUMMARY:Review\\, with Ann\r\n\
DTSTART;TZID=W. Europe Standard Time:20261211T094500\r\n\
DTEND;TZID=W. Europe Standard Time:20261211T103000\r\n\
END:VEVENT\r\n\
BEGIN:VEVENT\r\n\
UID:holiday\r\n\
SUMMARY:Holiday\r\n\
DTSTART;VALUE=DATE:20261211\r\n\
DTEND;VALUE=DATE:20261212\r\n\
END:VEVENT\r\n\
BEGIN:VEVENT\r\n\
UID:focus\r\n\
SUMMARY:Focus time\r\n\
DTSTART:20261211T130000Z\r\n\
DTEND:20261211T150000Z\r\n\
TRANSP:TRANSPARENT\r\n\
END:VEVENT\r\n\
BEGIN:VEVENT\r\n\
UID:off\r\n\
SUMMARY:Called off\r\n\
DTSTART:20261211T160000Z\r\n\
DTEND:20261211T170000Z\r\n\
STATUS:CANCELLED\r\n\
END:VEVENT\r\n\
END:VCALENDAR\r\n";

    #[test]
    fn busy_in_a_meeting_and_the_ones_straight_after() {
        let m = meetings(CALENDAR, &TimeZone::UTC);
        assert_eq!(
            m.len(),
            3,
            "the stand-up, its moved time and the review; not the day off, free time or one called off"
        );
        assert_eq!(m[0].title, "Stand up");
        assert_eq!(m[2].title, "Review, with Ann");
        // Friday 11 December, 09:35 in Berlin (UTC+1): the stand-up runs into
        // the review at 09:45, so busy until 10:30.
        assert_eq!(
            busy(&m, at("20261211T083500Z")),
            Some(Busy {
                until_ms: at("20261211T093000Z"),
                title: "Stand up".into()
            })
        );
        // Monday at 09:40: the stand-up alone.
        assert_eq!(
            busy(&m, at("20261214T084000Z")).map(|b| b.until_ms),
            Some(at("20261214T084500Z"))
        );
        // Wednesday 16th is skipped; Friday 18th moved to 11:30.
        assert_eq!(busy(&m, at("20261216T084000Z")), None);
        assert_eq!(busy(&m, at("20261218T084000Z")), None);
        assert_eq!(
            busy(&m, at("20261218T103500Z")).map(|b| b.title),
            Some("Stand up (late)".into())
        );
        // Free, cancelled and whole days don't count.
        assert_eq!(busy(&m, at("20261211T140000Z")), None);
        assert_eq!(busy(&m, at("20261211T163000Z")), None);
        assert_eq!(busy(&m, at("20261211T200000Z")), None);
    }

    #[test]
    fn rules_and_durations_as_calendars_write_them() {
        let r = rule("FREQ=MONTHLY;BYDAY=-1FR;UNTIL=20270101", &TimeZone::UTC).unwrap();
        assert_eq!(r.days, vec![NthDay { weekday: 5, nth: -1 }]);
        assert_eq!(r.until_ms, Some(at("20270101T235959Z") + 999));
        assert_eq!(
            rule("FREQ=WEEKLY;INTERVAL=2;BYDAY=TU,TH;COUNT=10;WKST=MO", &TimeZone::UTC)
                .unwrap()
                .count,
            Some(10)
        );
        assert_eq!(rule("FREQ=WEEKLY;BYSETPOS=1", &TimeZone::UTC), None, "not followed");
        assert_eq!(rule("FREQ=HOURLY", &TimeZone::UTC), None);
        assert_eq!(duration_ms("PT1H30M"), Some(5_400_000));
        assert_eq!(duration_ms("P1DT1S"), Some(86_401_000));
        assert_eq!(duration_ms("P2W"), Some(14 * 86_400_000));
        assert_eq!(duration_ms("1H"), None);
        assert!(zone("Pacific Standard Time").is_some());
        assert!(zone("Somewhere Standard Time").is_none());
    }
}
