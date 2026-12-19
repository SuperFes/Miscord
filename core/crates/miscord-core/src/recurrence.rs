//! When a repeating event comes round: JSCalendar's recurrence rules (RFC
//! 8984 §4.3.3), as far as Miscord follows them.
//!
//! A rule repeats every so many days, weeks, months or years. Within each,
//! it can pick weekdays (Tuesdays and Thursdays; the 3rd Saturday; the last
//! Friday), days of the month (the 1st; the last), and for yearly ones,
//! months. It ends never, after so many times, or at a time. Single times
//! can be skipped, as JSCalendar's `recurrenceOverrides` marking them
//! `excluded`. A rule with parts beyond these (by hour, by week number, by
//! set position…) isn't followed: the event shows at its first time, as
//! one that doesn't repeat.

use std::str::FromStr;

use jiff::civil::{Date, DateTime, Weekday};
use jiff::tz::TimeZone;
use jiff::{ToSpan, ZonedDateTime};
use serde_json::{Map, Value, json};

/// What a rule's repeats are counted in.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Every {
    Day,
    Week,
    Month,
    Year,
}

impl Every {
    fn frequency(self) -> &'static str {
        match self {
            Self::Day => "daily",
            Self::Week => "weekly",
            Self::Month => "monthly",
            Self::Year => "yearly",
        }
    }

    fn from_frequency(frequency: &str) -> Option<Self> {
        match frequency {
            "daily" => Some(Self::Day),
            "weekly" => Some(Self::Week),
            "monthly" => Some(Self::Month),
            "yearly" => Some(Self::Year),
            _ => None,
        }
    }

    /// The most time one can take, so that counting how many have gone by
    /// since the first never counts too many.
    fn longest_ms(self) -> u64 {
        const DAY: u64 = 86_400_000;
        match self {
            Self::Day => DAY + 3_600_000,
            Self::Week => 7 * DAY + 3_600_000,
            Self::Month => 31 * DAY + 3_600_000,
            Self::Year => 366 * DAY + 3_600_000,
        }
    }
}

/// A weekday a rule falls on: 1 for Monday to 7 for Sunday. With `nth`,
/// only that one of its month (of its year, for a yearly rule without
/// months): 3 for the third, -1 for the last. 0 is every one.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct NthDay {
    pub weekday: u8,
    pub nth: i8,
}

const DAY_CODES: [&str; 7] = ["mo", "tu", "we", "th", "fr", "sa", "su"];

impl NthDay {
    fn day(self) -> Option<Weekday> {
        Weekday::from_monday_one_offset(self.weekday as i8).ok()
    }
}

/// How often an event comes round, from its first time.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Repeat {
    pub every: Every,
    /// Every this many days, weeks, months or years.
    pub interval: u32,
    /// The weekdays it's on. None: the first's (for a weekly rule) or none
    /// picked (the first's day of the month, for a monthly one).
    pub days: Vec<NthDay>,
    /// The days of the month it's on: 1 to 31, or -1 for the last, -2 for
    /// the one before.
    pub month_days: Vec<i8>,
    /// For a yearly rule, the months it's in (1 to 12). None: the first's.
    pub months: Vec<u8>,
    /// Until this time (milliseconds), when it doesn't go on for ever.
    pub until_ms: Option<u64>,
    /// Only this many times, the first one and skipped ones included.
    pub count: Option<u32>,
    /// The times (their start, in milliseconds) it's not on.
    pub skipped: Vec<u64>,
    /// Times moved: from when it would have started to when it does
    /// (JSCalendar's override with a `start`).
    pub moved: Vec<(u64, u64)>,
}

impl Repeat {
    pub fn new(every: Every, interval: u32) -> Self {
        Self {
            every,
            interval: interval.max(1),
            days: Vec::new(),
            month_days: Vec::new(),
            months: Vec::new(),
            until_ms: None,
            count: None,
            skipped: Vec::new(),
            moved: Vec::new(),
        }
    }

    /// The event's rule, if it has one Miscord follows, its times in `tz`.
    pub fn of(content: &Value, tz: &TimeZone) -> Option<Self> {
        const FOLLOWED: [&str; 11] = [
            "@type",
            "frequency",
            "interval",
            "rscale",
            "skip",
            "firstDayOfWeek",
            "byDay",
            "byMonthDay",
            "byMonth",
            "count",
            "until",
        ];
        let rules = content["recurrenceRules"].as_array()?;
        let [rule] = rules.as_slice() else { return None };
        let rule = rule.as_object()?;
        if rule.keys().any(|k| !FOLLOWED.contains(&k.as_str())) {
            return None;
        }
        if rule.get("rscale").and_then(Value::as_str).is_some_and(|r| r != "gregorian")
            || rule.get("skip").and_then(Value::as_str).is_some_and(|s| s != "omit")
        {
            return None;
        }
        let every = Every::from_frequency(rule.get("frequency")?.as_str()?)?;
        let mut repeat = Self::new(every, rule.get("interval").and_then(Value::as_u64).unwrap_or(1).clamp(1, 1000) as u32);
        if let Some(days) = rule.get("byDay") {
            for day in days.as_array()? {
                let code = day["day"].as_str()?;
                let weekday = DAY_CODES.iter().position(|c| *c == code)? as u8 + 1;
                let nth = match day.get("nthOfPeriod") {
                    None | Some(Value::Null) => 0,
                    Some(n) => {
                        let n = n.as_i64()?;
                        if n == 0 || n.abs() > 53 {
                            return None;
                        }
                        n as i8
                    }
                };
                repeat.days.push(NthDay { weekday, nth });
            }
        }
        if let Some(month_days) = rule.get("byMonthDay") {
            for d in month_days.as_array()? {
                let d = d.as_i64()?;
                if d == 0 || d.abs() > 31 {
                    return None;
                }
                repeat.month_days.push(d as i8);
            }
        }
        if let Some(months) = rule.get("byMonth") {
            for m in months.as_array()? {
                // Strings in JSCalendar, "5L" for a leap month in other calendars.
                let m = m.as_str().and_then(|m| m.parse::<u8>().ok()).or_else(|| m.as_u64().map(|m| m as u8))?;
                if !(1..=12).contains(&m) {
                    return None;
                }
                repeat.months.push(m);
            }
        }
        repeat.count = rule.get("count").and_then(Value::as_u64).map(|c| c.clamp(1, 100_000) as u32);
        repeat.until_ms = rule
            .get("until")
            .and_then(Value::as_str)
            .and_then(|u| DateTime::from_str(u).ok())
            .and_then(|u| u.to_zoned_datetime(tz.clone()).ok())
            .map(|u| millis(&u));
        if let Some(overrides) = content["recurrenceOverrides"].as_object() {
            let zoned = |at: &str| DateTime::from_str(at).ok().and_then(|at| at.to_zoned_datetime(tz.clone()).ok());
            for (at, patch) in overrides {
                let Some(at) = zoned(at) else { continue };
                if patch["excluded"] == true {
                    repeat.skipped.push(millis(&at));
                } else if let Some(to) = patch["start"].as_str().and_then(zoned) {
                    repeat.moved.push((millis(&at), millis(&to)));
                }
            }
            repeat.skipped.sort_unstable();
            repeat.moved.sort_unstable();
        }
        Some(repeat)
    }

    /// The JSCalendar rule, and the overrides skipping times, in `tz`.
    pub fn to_jscalendar(&self, tz: &TimeZone) -> (Value, Option<Value>) {
        let local = |ms: u64| {
            jiff::Timestamp::from_millisecond(ms as i64)
                .ok()
                .map(|t| t.to_zoned_datetime(tz.clone()).datetime().strftime("%Y-%m-%dT%H:%M:%S").to_string())
        };
        let mut rule = json!({ "@type": "RecurrenceRule", "frequency": self.every.frequency() });
        if self.interval > 1 {
            rule["interval"] = self.interval.into();
        }
        if !self.days.is_empty() {
            let days: Vec<Value> = self
                .days
                .iter()
                .filter(|d| (1..=7).contains(&d.weekday))
                .map(|d| {
                    let mut day = json!({ "@type": "NDay", "day": DAY_CODES[d.weekday as usize - 1] });
                    if d.nth != 0 {
                        day["nthOfPeriod"] = d.nth.into();
                    }
                    day
                })
                .collect();
            rule["byDay"] = days.into();
        }
        if !self.month_days.is_empty() {
            rule["byMonthDay"] = self.month_days.clone().into();
        }
        if !self.months.is_empty() {
            rule["byMonth"] = self.months.iter().map(|m| m.to_string()).collect::<Vec<_>>().into();
        }
        if let Some(count) = self.count {
            rule["count"] = count.into();
        }
        if let Some(until) = self.until_ms.and_then(local) {
            rule["until"] = until.into();
        }
        let mut overrides: Map<String, Value> =
            self.skipped.iter().filter_map(|&ms| local(ms)).map(|at| (at, json!({ "excluded": true }))).collect();
        for &(from, to) in &self.moved {
            if let (Some(from), Some(to)) = (local(from), local(to)) {
                overrides.entry(from).or_insert_with(|| json!({ "start": to }));
            }
        }
        (rule, (!overrides.is_empty()).then_some(Value::Object(overrides)))
    }

    /// The time on now or next, from the first at `first` lasting
    /// `length_ms`; the last once they're over.
    pub fn next(&self, first: &ZonedDateTime, length_ms: u64, now_ms: u64) -> ZonedDateTime {
        let mut found = first.clone();
        let mut ahead = false;
        self.walk(first, now_ms.saturating_sub(length_ms), |at| {
            found = at.clone();
            ahead = millis(at) + length_ms > now_ms;
            !ahead
        });
        // A time moved to before it, or to when nothing else is left.
        let moved = self.moved.iter().map(|&(_, to)| to).filter(|&to| to + length_ms > now_ms).min();
        match moved {
            Some(to) if !ahead || to < millis(&found) => {
                jiff::Timestamp::from_millisecond(to as i64).map_or(found, |t| t.to_zoned_datetime(first.time_zone().clone()))
            }
            _ => found,
        }
    }

    /// When the time that would have started at `from_ms` does.
    pub fn moved_to(&self, from_ms: u64) -> Option<u64> {
        self.moved.iter().find(|(from, _)| *from == from_ms).map(|(_, to)| *to)
    }

    /// When the time starting at `start_ms` would have started, before any
    /// move: what it's known by.
    pub fn original(&self, start_ms: u64) -> u64 {
        self.moved.iter().find(|(_, to)| *to == start_ms).map_or(start_ms, |(from, _)| *from)
    }

    /// When it starts from `from_ms` until before `until_ms`, a thousand at
    /// most.
    pub fn starts(&self, first: &ZonedDateTime, from_ms: u64, until_ms: u64) -> Vec<u64> {
        let mut out = Vec::new();
        self.walk(first, from_ms, |at| {
            let ms = millis(at);
            if ms >= until_ms {
                return false;
            }
            if ms >= from_ms {
                out.push(ms);
            }
            out.len() < 1000
        });
        out.extend(self.moved.iter().map(|&(_, to)| to).filter(|to| (from_ms..until_ms).contains(to)));
        out.sort_unstable();
        out.dedup();
        out.truncate(1000);
        out
    }

    /// Each time it's on in order, from the first, though from about
    /// `from_ms` when that saves counting; `visit` says whether to go on.
    fn walk(&self, first: &ZonedDateTime, from_ms: u64, mut visit: impl FnMut(&ZonedDateTime) -> bool) {
        let tz = first.time_zone().clone();
        let start = first.datetime();
        let first_ms = millis(first);
        // Counting only from shortly before `from_ms`, unless every one
        // counts towards how many it has.
        let skip = match self.count {
            Some(_) => 0,
            None => (from_ms.saturating_sub(first_ms) / (self.every.longest_ms() * u64::from(self.interval))).saturating_sub(1),
        };
        let mut seen = 0u32;
        if skip == 0 {
            seen = 1;
            if !self.is_out(first_ms) && !visit(first) {
                return;
            }
        }
        let mut idle = 0;
        for period in skip as i64..skip as i64 + 100_000 {
            let dates = self.dates_in(start.date(), period);
            if dates.is_empty() {
                // A rule that never lands (the 31st of February) ends.
                idle += 1;
                if idle > 400 {
                    return;
                }
                continue;
            }
            idle = 0;
            for date in dates {
                let at = date.to_datetime(start.time());
                if at <= start {
                    continue;
                }
                let Ok(at) = at.to_zoned_datetime(tz.clone()) else { continue };
                let ms = millis(&at);
                if self.until_ms.is_some_and(|until| ms > until) || self.count.is_some_and(|c| seen >= c) {
                    return;
                }
                seen += 1;
                if self.is_out(ms) {
                    continue;
                }
                if !visit(&at) {
                    return;
                }
            }
        }
    }

    /// Whether the time starting at `ms` isn't where the rule puts it:
    /// skipped, or moved.
    fn is_out(&self, ms: u64) -> bool {
        self.skipped.contains(&ms) || self.moved.iter().any(|(from, _)| *from == ms)
    }

    /// The days it's on in the `period`th day, week, month or year after
    /// the first's, in order.
    fn dates_in(&self, first: Date, period: i64) -> Vec<Date> {
        let n = period * i64::from(self.interval);
        let mut dates = match self.every {
            Every::Day => first.checked_add(n.days()).ok().into_iter().collect(),
            Every::Week => {
                let Ok(monday) = first.checked_sub((first.weekday().to_monday_zero_offset() as i64).days()) else {
                    return Vec::new();
                };
                let Ok(monday) = monday.checked_add((n * 7).days()) else { return Vec::new() };
                let weekdays: Vec<Weekday> = match self.days.is_empty() {
                    true => vec![first.weekday()],
                    false => self.days.iter().filter_map(|d| d.day()).collect(),
                };
                weekdays
                    .into_iter()
                    .filter_map(|w| monday.checked_add((w.to_monday_zero_offset() as i64).days()).ok())
                    .collect()
            }
            Every::Month => {
                let months = i64::from(first.year()) * 12 + i64::from(first.month()) - 1 + n;
                let (Ok(year), month) = (i16::try_from(months.div_euclid(12)), (months.rem_euclid(12) + 1) as i8) else {
                    return Vec::new();
                };
                self.in_month(year, month, first)
            }
            Every::Year => {
                let Ok(year) = i16::try_from(i64::from(first.year()) + n) else { return Vec::new() };
                if !self.months.is_empty() {
                    self.months.iter().flat_map(|&m| self.in_month(year, m as i8, first)).collect()
                } else if !self.days.is_empty() {
                    self.in_year(year)
                } else if !self.month_days.is_empty() {
                    (1..=12).flat_map(|m| self.in_month(year, m, first)).collect()
                } else {
                    Date::new(year, first.month(), first.day()).ok().into_iter().collect()
                }
            }
        };
        // What a daily or weekly rule's parts narrow it to.
        if matches!(self.every, Every::Day) && !self.days.is_empty() {
            dates.retain(|d| self.days.iter().any(|nd| nd.day() == Some(d.weekday())));
        }
        if matches!(self.every, Every::Day | Every::Week) && !self.month_days.is_empty() {
            dates.retain(|d| self.on_month_day(*d));
        }
        if !matches!(self.every, Every::Year) && !self.months.is_empty() {
            dates.retain(|d| self.months.contains(&(d.month() as u8)));
        }
        dates.sort_unstable();
        dates.dedup();
        dates
    }

    /// The days it's on in a month: its weekdays (narrowed by its days of
    /// the month, if it has both), its days of the month, or the first's.
    fn in_month(&self, year: i16, month: i8, first: Date) -> Vec<Date> {
        let Ok(start) = Date::new(year, month, 1) else { return Vec::new() };
        let length = start.days_in_month();
        let mut dates = Vec::new();
        if !self.days.is_empty() {
            for nd in &self.days {
                let Some(weekday) = nd.day() else { continue };
                if nd.nth == 0 {
                    dates.extend((1..=length).filter_map(|d| Date::new(year, month, d).ok()).filter(|d| d.weekday() == weekday));
                } else if let Ok(d) = start.nth_weekday_of_month(nd.nth, weekday) {
                    dates.push(d);
                }
            }
            if !self.month_days.is_empty() {
                dates.retain(|d| self.on_month_day(*d));
            }
        } else if !self.month_days.is_empty() {
            for &md in &self.month_days {
                let day = if md > 0 { md } else { length + 1 + md };
                if (1..=length).contains(&day)
                    && let Ok(d) = Date::new(year, month, day)
                {
                    dates.push(d);
                }
            }
        } else if first.day() <= length
            && let Ok(d) = Date::new(year, month, first.day())
        {
            dates.push(d);
        }
        dates
    }

    /// The days it's on in a year, by weekday alone: the 20th Monday, or
    /// every Monday.
    fn in_year(&self, year: i16) -> Vec<Date> {
        let (Ok(start), Ok(end)) = (Date::new(year, 1, 1), Date::new(year, 12, 31)) else { return Vec::new() };
        let mut dates = Vec::new();
        for nd in &self.days {
            let Some(weekday) = nd.day() else { continue };
            let found = match nd.nth {
                0 => {
                    let mut d = start.checked_add((start.weekday().until(weekday) as i64).days()).ok();
                    while let Some(day) = d.filter(|d| *d <= end) {
                        dates.push(day);
                        d = day.checked_add(7.days()).ok();
                    }
                    continue;
                }
                n if n > 0 => start.yesterday().ok().and_then(|d| d.nth_weekday(n as i32, weekday).ok()),
                n => end.tomorrow().ok().and_then(|d| d.nth_weekday(n as i32, weekday).ok()),
            };
            if let Some(d) = found.filter(|d| *d >= start && *d <= end) {
                dates.push(d);
            }
        }
        if !self.month_days.is_empty() {
            dates.retain(|d| self.on_month_day(*d));
        }
        dates
    }

    fn on_month_day(&self, d: Date) -> bool {
        let length = d.days_in_month();
        self.month_days.iter().any(|&md| d.day() == if md > 0 { md } else { length + 1 + md })
    }
}

const WEEKDAYS: [&str; 7] = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];
const MONTHS: [&str; 12] =
    ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];

/// 1st, 2nd, 3rd, 4th…
pub fn ordinal(n: i64) -> String {
    let suffix = match (n % 100, n % 10) {
        (11..=13, _) => "th",
        (_, 1) => "st",
        (_, 2) => "nd",
        (_, 3) => "rd",
        _ => "th",
    };
    format!("{n}{suffix}")
}

/// "a, b and c".
fn and_list(items: &[String]) -> String {
    match items {
        [] => String::new(),
        [one] => one.clone(),
        [rest @ .., last] => format!("{} and {last}", rest.join(", ")),
    }
}

/// "first", "third", "last", "second to last".
fn nth_word(n: i8) -> String {
    match n {
        1 => "first".into(),
        2 => "second".into(),
        3 => "third".into(),
        4 => "fourth".into(),
        5 => "fifth".into(),
        -1 => "last".into(),
        -2 => "second to last".into(),
        n if n > 0 => ordinal(i64::from(n)),
        n => format!("{} to last", ordinal(i64::from(-n))),
    }
}

impl Repeat {
    /// How often it comes round, in words, from a first time at `first`:
    /// "Monthly on the third Saturday", "Every Tuesday and Thursday".
    pub fn describe(&self, first: &ZonedDateTime) -> String {
        let n = self.interval;
        let weekday = |w: u8| WEEKDAYS.get(usize::from(w.max(1)) - 1).copied().unwrap_or("day").to_owned();
        let plain_days = |days: &[NthDay]| and_list(&days.iter().map(|d| weekday(d.weekday)).collect::<Vec<_>>());
        // "the third Saturday", "the first and third Monday", "Saturdays".
        let picked_days = |days: &[NthDay]| {
            let mut groups: Vec<(u8, Vec<i8>)> = Vec::new();
            for d in days {
                match groups.iter_mut().find(|(w, _)| *w == d.weekday) {
                    Some((_, nths)) => nths.push(d.nth),
                    None => groups.push((d.weekday, vec![d.nth])),
                }
            }
            and_list(
                &groups
                    .into_iter()
                    .map(|(w, nths)| match nths.contains(&0) {
                        true => format!("every {}", weekday(w)),
                        false => format!("the {} {}", and_list(&nths.into_iter().map(nth_word).collect::<Vec<_>>()), weekday(w)),
                    })
                    .collect::<Vec<_>>(),
            )
        };
        let month_days = || {
            and_list(
                &self
                    .month_days
                    .iter()
                    .map(|&d| match d {
                        -1 => "the last day".to_owned(),
                        d if d < 0 => format!("the {} day", nth_word(d)),
                        d => format!("the {}", ordinal(i64::from(d))),
                    })
                    .collect::<Vec<_>>(),
            )
        };
        let mut text = match self.every {
            Every::Day => {
                let every = if n == 1 { "Every day".to_owned() } else { format!("Every {n} days") };
                let weekdays: Vec<u8> = self.days.iter().map(|d| d.weekday).collect();
                if n == 1 && weekdays.len() == 5 && (1..=5).all(|w| weekdays.contains(&w)) {
                    "Every weekday".to_owned()
                } else if self.days.is_empty() {
                    every
                } else {
                    format!("{every} on {}", plain_days(&self.days))
                }
            }
            Every::Week => {
                let days = if self.days.is_empty() { weekday(first.weekday().to_monday_one_offset() as u8) } else { plain_days(&self.days) };
                match n {
                    1 => format!("Every {days}"),
                    2 => format!("Every other {days}"),
                    n => format!("Every {n} weeks on {days}"),
                }
            }
            Every::Month => {
                let every = match n {
                    1 => "Monthly".to_owned(),
                    2 => "Every other month".to_owned(),
                    n => format!("Every {n} months"),
                };
                let on = if !self.days.is_empty() {
                    picked_days(&self.days)
                } else if !self.month_days.is_empty() {
                    month_days()
                } else {
                    format!("the {}", ordinal(i64::from(first.day())))
                };
                format!("{every} on {on}")
            }
            Every::Year => {
                let every = match n {
                    1 => "Every year".to_owned(),
                    n => format!("Every {n} years"),
                };
                let months = || {
                    let list: Vec<u8> = if self.months.is_empty() { vec![first.month() as u8] } else { self.months.clone() };
                    and_list(&list.iter().map(|&m| MONTHS[usize::from(m.clamp(1, 12)) - 1].to_owned()).collect::<Vec<_>>())
                };
                if !self.days.is_empty() {
                    format!("{every} on {} of {}", picked_days(&self.days), months())
                } else if !self.month_days.is_empty() {
                    format!("{every} on {} of {}", month_days(), months())
                } else {
                    format!("{every} on {} {}", months(), first.day())
                }
            }
        };
        if let Some(count) = self.count {
            text.push_str(&format!(", {count} times"));
        }
        if let Some(until) = self.until_ms.and_then(|u| jiff::Timestamp::from_millisecond(u as i64).ok()) {
            let until = until.to_zoned_datetime(first.time_zone().clone());
            text.push_str(&format!(", until {} {}, {}", &MONTHS[until.month() as usize - 1][..3], until.day(), until.year()));
        }
        text
    }
}

fn millis(at: &ZonedDateTime) -> u64 {
    at.timestamp().as_millisecond().max(0) as u64
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tz() -> TimeZone {
        TimeZone::get("America/Denver").unwrap()
    }

    fn at(local: &str) -> ZonedDateTime {
        DateTime::from_str(local).unwrap().to_zoned_datetime(tz()).unwrap()
    }

    fn ms(local: &str) -> u64 {
        millis(&at(local))
    }

    fn rule(first: &str, rule: Value) -> (ZonedDateTime, Repeat) {
        let content = json!({ "recurrenceRules": [rule] });
        (at(first), Repeat::of(&content, &tz()).expect("a rule Miscord follows"))
    }

    /// Its times from `first`, as local dates and times, up to `until`.
    fn times(first: &str, r: Value, until: &str) -> Vec<String> {
        let (first, repeat) = rule(first, r);
        repeat
            .starts(&first, 0, ms(until))
            .into_iter()
            .map(|t| jiff::Timestamp::from_millisecond(t as i64).unwrap().to_zoned_datetime(tz()).strftime("%Y-%m-%d %H:%M").to_string())
            .collect()
    }

    #[test]
    fn the_third_saturday_of_every_month() {
        let r = json!({ "frequency": "monthly", "byDay": [{ "day": "sa", "nthOfPeriod": 3 }] });
        assert_eq!(
            times("2026-12-19T19:00:00", r, "2027-04-01T00:00"),
            ["2026-12-19 19:00", "2027-01-16 19:00", "2027-02-20 19:00", "2027-03-20 19:00"],
        );
    }

    #[test]
    fn the_last_friday_and_the_last_day() {
        let r = json!({ "frequency": "monthly", "byDay": [{ "day": "fr", "nthOfPeriod": -1 }] });
        assert_eq!(
            times("2026-12-25T18:00:00", r, "2027-03-01T00:00"),
            ["2026-12-25 18:00", "2027-01-29 18:00", "2027-02-26 18:00"],
        );
        let r = json!({ "frequency": "monthly", "byMonthDay": [-1] });
        assert_eq!(
            times("2027-01-31T09:00:00", r, "2028-03-01T00:00").into_iter().skip(1).take(2).collect::<Vec<_>>(),
            ["2027-02-28 09:00", "2027-03-31 09:00"],
        );
        // A leap year's February.
        let r = json!({ "frequency": "monthly", "byMonthDay": [-1] });
        assert!(times("2027-01-31T09:00:00", r, "2028-03-01T00:00").contains(&"2028-02-29 09:00".to_owned()));
    }

    #[test]
    fn several_weekdays_and_every_other_week() {
        let r = json!({ "frequency": "weekly", "byDay": [{ "day": "tu" }, { "day": "th" }] });
        assert_eq!(
            times("2026-12-08T20:00:00", r, "2026-12-18T00:00"),
            ["2026-12-08 20:00", "2026-12-10 20:00", "2026-12-15 20:00", "2026-12-17 20:00"],
        );
        let r = json!({ "frequency": "weekly", "interval": 2, "byDay": [{ "day": "mo" }, { "day": "fr" }] });
        assert_eq!(
            times("2026-12-07T08:00:00", r, "2026-12-31T00:00"),
            ["2026-12-07 08:00", "2026-12-11 08:00", "2026-12-21 08:00", "2026-12-25 08:00"],
        );
    }

    #[test]
    fn the_first_and_third_mondays_every_other_month() {
        let r = json!({ "frequency": "monthly", "interval": 2, "byDay": [{ "day": "mo", "nthOfPeriod": 1 }, { "day": "mo", "nthOfPeriod": 3 }] });
        assert_eq!(
            times("2027-01-04T18:00:00", r, "2027-04-01T00:00"),
            ["2027-01-04 18:00", "2027-01-18 18:00", "2027-03-01 18:00", "2027-03-15 18:00"],
        );
    }

    #[test]
    fn yearly_on_the_last_thursday_of_november() {
        let r = json!({ "frequency": "yearly", "byMonth": ["11"], "byDay": [{ "day": "th", "nthOfPeriod": -1 }] });
        assert_eq!(times("2026-11-26T15:00:00", r, "2029-01-01T00:00"), ["2026-11-26 15:00", "2027-11-25 15:00", "2028-11-30 15:00"]);
    }

    #[test]
    fn a_count_until_and_a_skipped_time() {
        let r = json!({ "frequency": "monthly", "byDay": [{ "day": "sa", "nthOfPeriod": 3 }], "count": 3 });
        assert_eq!(times("2026-12-19T19:00:00", r, "2028-01-01T00:00").len(), 3);
        let r = json!({ "frequency": "weekly", "until": "2026-12-20T23:59:59" });
        assert_eq!(times("2026-12-06T19:00:00", r, "2028-01-01T00:00"), ["2026-12-06 19:00", "2026-12-13 19:00", "2026-12-20 19:00"]);
        let content = json!({
            "recurrenceRules": [{ "frequency": "weekly", "count": 3 }],
            "recurrenceOverrides": { "2026-12-13T19:00:00": { "excluded": true } },
        });
        let repeat = Repeat::of(&content, &tz()).unwrap();
        assert_eq!(repeat.skipped, [ms("2026-12-13T19:00")]);
        // The skipped one still counts towards the three.
        assert_eq!(repeat.starts(&at("2026-12-06T19:00:00"), 0, ms("2028-01-01T00:00")), [ms("2026-12-06T19:00"), ms("2026-12-20T19:00")]);
    }

    #[test]
    fn a_time_moved_is_on_at_its_new_time() {
        let content = json!({
            "recurrenceRules": [{ "frequency": "weekly" }],
            "recurrenceOverrides": {
                "2026-12-13T19:00:00": { "start": "2026-12-14T20:30:00" },
                "2026-12-20T19:00:00": { "excluded": true }
            },
        });
        let repeat = Repeat::of(&content, &tz()).unwrap();
        assert_eq!(repeat.moved, [(ms("2026-12-13T19:00"), ms("2026-12-14T20:30"))]);
        let first = at("2026-12-06T19:00:00");
        assert_eq!(
            repeat.starts(&first, 0, ms("2026-12-28T00:00")),
            [ms("2026-12-06T19:00"), ms("2026-12-14T20:30"), ms("2026-12-27T19:00")]
        );
        // From a window it was moved into, and not from one it left.
        assert_eq!(repeat.starts(&first, ms("2026-12-14T00:00"), ms("2026-12-15T00:00")), [ms("2026-12-14T20:30")]);
        assert!(repeat.starts(&first, ms("2026-12-13T00:00"), ms("2026-12-14T00:00")).is_empty());
        // Next: the moved one, while it's to come; then the next after it.
        let hour = 3_600_000;
        assert_eq!(millis(&repeat.next(&first, hour, ms("2026-12-10T12:00"))), ms("2026-12-14T20:30"));
        assert_eq!(millis(&repeat.next(&first, hour, ms("2026-12-15T12:00"))), ms("2026-12-27T19:00"));
        assert_eq!(repeat.original(ms("2026-12-14T20:30")), ms("2026-12-13T19:00"));
        assert_eq!(repeat.moved_to(ms("2026-12-13T19:00")), Some(ms("2026-12-14T20:30")));
        // Kept when it goes out again.
        let (_, overrides) = repeat.to_jscalendar(&tz());
        assert_eq!(overrides.unwrap(), content["recurrenceOverrides"]);
    }

    #[test]
    fn it_goes_out_as_it_came_in() {
        let content = json!({
            "recurrenceRules": [{
                "@type": "RecurrenceRule",
                "frequency": "monthly",
                "interval": 2,
                "byDay": [{ "@type": "NDay", "day": "sa", "nthOfPeriod": 3 }, { "@type": "NDay", "day": "su" }],
                "byMonthDay": [-1],
                "count": 10,
                "until": "2027-12-31T23:59:59",
            }],
            "recurrenceOverrides": { "2027-02-20T19:00:00": { "excluded": true } },
        });
        let repeat = Repeat::of(&content, &tz()).unwrap();
        let (rule, overrides) = repeat.to_jscalendar(&tz());
        assert_eq!(rule, content["recurrenceRules"][0]);
        assert_eq!(overrides, Some(content["recurrenceOverrides"].clone()));
        assert_eq!(Repeat::of(&json!({ "recurrenceRules": [rule], "recurrenceOverrides": overrides }), &tz()), Some(repeat));
    }

    #[test]
    fn it_says_how_often_in_words() {
        let say = |first: &str, r: Value| {
            let (first, repeat) = rule(first, r);
            repeat.describe(&first)
        };
        assert_eq!(say("2026-12-19T19:00:00", json!({ "frequency": "monthly", "byDay": [{ "day": "sa", "nthOfPeriod": 3 }] })), "Monthly on the third Saturday");
        assert_eq!(say("2026-12-25T19:00:00", json!({ "frequency": "monthly", "byDay": [{ "day": "fr", "nthOfPeriod": -1 }] })), "Monthly on the last Friday");
        assert_eq!(
            say("2027-01-04T19:00:00", json!({ "frequency": "monthly", "interval": 2, "byDay": [{ "day": "mo", "nthOfPeriod": 1 }, { "day": "mo", "nthOfPeriod": 3 }] })),
            "Every other month on the first and third Monday",
        );
        assert_eq!(say("2026-12-08T19:00:00", json!({ "frequency": "weekly", "byDay": [{ "day": "tu" }, { "day": "th" }] })), "Every Tuesday and Thursday");
        assert_eq!(say("2026-12-12T19:00:00", json!({ "frequency": "weekly", "interval": 2 })), "Every other Saturday");
        assert_eq!(say("2027-01-31T19:00:00", json!({ "frequency": "monthly", "byMonthDay": [-1] })), "Monthly on the last day");
        assert_eq!(say("2026-12-12T19:00:00", json!({ "frequency": "monthly" })), "Monthly on the 12th");
        assert_eq!(
            say("2026-11-26T15:00:00", json!({ "frequency": "yearly", "byMonth": ["11"], "byDay": [{ "day": "th", "nthOfPeriod": -1 }] })),
            "Every year on the last Thursday of November",
        );
        assert_eq!(
            say("2026-12-07T09:00:00", json!({ "frequency": "daily", "byDay": [{ "day": "mo" }, { "day": "tu" }, { "day": "we" }, { "day": "th" }, { "day": "fr" }] })),
            "Every weekday",
        );
        assert_eq!(say("2026-12-06T19:00:00", json!({ "frequency": "weekly", "count": 6 })), "Every Sunday, 6 times");
        assert_eq!(say("2026-12-06T19:00:00", json!({ "frequency": "weekly", "until": "2027-03-01T23:59:59" })), "Every Sunday, until Mar 1, 2027");
    }

    #[test]
    fn rules_beyond_these_arent_followed() {
        for r in [
            json!({ "frequency": "monthly", "bySetPosition": [-1], "byDay": [{ "day": "mo" }] }),
            json!({ "frequency": "hourly" }),
            json!({ "frequency": "yearly", "byWeekNo": [20] }),
            json!({ "frequency": "monthly", "skip": "forward" }),
        ] {
            assert_eq!(Repeat::of(&json!({ "recurrenceRules": [r.clone()] }), &tz()), None, "{r}");
        }
    }

    #[test]
    fn its_next_time_after_years_of_months() {
        // Counting ahead from now mustn't overshoot: ten years of the 31st.
        let (first, repeat) = rule("2027-01-31T19:00:00", json!({ "frequency": "monthly" }));
        let next = repeat.next(&first, 3_600_000, ms("2037-01-15T12:00"));
        assert_eq!(millis(&next), ms("2037-01-31T19:00"));
        let (first, repeat) = rule("2026-12-19T19:00:00", json!({ "frequency": "monthly", "byDay": [{ "day": "sa", "nthOfPeriod": 3 }] }));
        assert_eq!(millis(&repeat.next(&first, 3_600_000, ms("2030-06-01T00:00"))), ms("2030-06-15T19:00"));
    }
}
