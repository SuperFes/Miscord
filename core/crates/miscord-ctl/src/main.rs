//! `miscord-ctl`: Miscord's API from the command line, for desktop
//! shortcuts, Stream Deck buttons and scripts. It speaks to the Miscord
//! running for this user: on the session bus on Linux, the named pipe on
//! Windows. See docs/desktop-api.md.

use serde_json::{Map, Value, json};

#[cfg(target_os = "linux")]
const BUS_NAME: &str = "app.miscord.miscord.Api";
#[cfg(target_os = "linux")]
const PATH: &str = "/app/miscord/miscord/Api";
#[cfg(target_os = "linux")]
const INTERFACE: &str = "app.miscord.miscord.Api1";
#[cfg(windows)]
const PIPE: &str = r"\\.\pipe\miscord-api";

const USAGE: &str = "\
Usage: miscord-ctl <command>

Calls:
  mute [on|off|toggle]       mute in calls (on if not said)
  unmute
  deafen [on|off|toggle]     deafen (on if not said)
  undeafen
  talk on|off                push-to-talk: on while held, off when let go
  leave                      leave the call
  status [STATUS]            say, or set, the status: online, idle, dnd, invisible
  playing NAME [DETAILS]     show NAME as what you're playing, while nothing else is
  playing --stop             stop showing it
  open ROOM                  open a room: its ID, #address:server, or a matrix.to link
  call ROOM                  join a room's call, and open it
  show                       bring Miscord's window forward

Counts and events:
  state [--json]             how things stand: unread, mentions, the call, mute
  watch                      each event as it happens, one JSON object a line

Exits 0 when done, 1 when Miscord said no, 2 for a mistake here, and 3
when Miscord isn't running (or its API is off in Settings).";

/// What's asked.
#[derive(Debug, PartialEq)]
enum Ask {
    /// A call, in the pipe's form: `{"call":"mute","on":true}`.
    Call(Value),
    State {
        json: bool,
    },
    /// The status alone, printed.
    Status,
    Watch,
}

fn on_off(word: Option<&str>) -> Result<Option<bool>, String> {
    match word {
        None | Some("on") | Some("true") | Some("1") => Ok(Some(true)),
        Some("off") | Some("false") | Some("0") => Ok(Some(false)),
        Some("toggle") => Ok(None),
        Some(other) => Err(format!("on, off or toggle, not {other:?}")),
    }
}

fn parse(args: &[String]) -> Result<Ask, String> {
    let words: Vec<&str> = args.iter().map(String::as_str).collect();
    let call = |v: Value| Ok(Ask::Call(v));
    match words.as_slice() {
        ["mute"] | ["mute", _] => call(json!({"call": "mute", "on": on_off(words.get(1).copied())?})),
        ["unmute"] => call(json!({"call": "mute", "on": false})),
        ["toggle-mute"] => call(json!({"call": "mute", "on": null})),
        ["deafen"] | ["deafen", _] => call(json!({"call": "deafen", "on": on_off(words.get(1).copied())?})),
        ["undeafen"] => call(json!({"call": "deafen", "on": false})),
        ["toggle-deafen"] => call(json!({"call": "deafen", "on": null})),
        ["talk", w] => match on_off(Some(w))? {
            Some(on) => call(json!({"call": "talk", "on": on})),
            None => Err("talk on, or talk off".into()),
        },
        ["leave"] => call(json!({"call": "leave"})),
        ["status"] => Ok(Ask::Status),
        ["status", s] => call(json!({"call": "status", "status": s})),
        ["playing", "--stop"] => call(json!({"call": "stop_playing"})),
        ["playing", name] => call(json!({"call": "playing", "name": name})),
        ["playing", name, details] => call(json!({"call": "playing", "name": name, "details": details})),
        ["open", room] => call(json!({"call": "open", "room": room})),
        ["call", room] => call(json!({"call": "call", "room": room})),
        ["show"] => call(json!({"call": "show"})),
        ["state"] => Ok(Ask::State { json: false }),
        ["state", "--json"] => Ok(Ask::State { json: true }),
        ["watch"] => Ok(Ask::Watch),
        [] => Err("what should Miscord do?".into()),
        [first, ..] => Err(format!("no such command: {first}")),
    }
}

/// How it went.
enum Failed {
    /// Miscord said no.
    Refused(String),
    NotRunning,
}

/// State as `key=value` lines.
fn print_state(state: &Map<String, Value>, as_json: bool) {
    if as_json {
        println!("{}", Value::Object(state.clone()));
        return;
    }
    for (k, v) in state {
        match v {
            Value::String(s) => println!("{k}={s}"),
            other => println!("{k}={other}"),
        }
    }
}

#[cfg(target_os = "linux")]
mod bus {
    use std::collections::HashMap;

    use futures_util::StreamExt;
    use serde_json::{Map, Value};
    use zbus::Connection;
    use zbus::names::InterfaceName;
    use zbus::zvariant::OwnedValue;

    use super::{BUS_NAME, Failed, INTERFACE, PATH};

    fn failed(e: zbus::Error) -> Failed {
        match e {
            zbus::Error::MethodError(name, msg, _)
                if name.as_str() == "org.freedesktop.DBus.Error.ServiceUnknown"
                    || name.as_str() == "org.freedesktop.DBus.Error.NameHasNoOwner" =>
            {
                let _ = msg;
                Failed::NotRunning
            }
            zbus::Error::MethodError(_, Some(msg), _) => Failed::Refused(msg),
            zbus::Error::FDO(e) => match *e {
                zbus::fdo::Error::ServiceUnknown(_) | zbus::fdo::Error::NameHasNoOwner(_) => Failed::NotRunning,
                zbus::fdo::Error::Failed(msg) => Failed::Refused(msg),
                other => Failed::Refused(other.to_string()),
            },
            other => Failed::Refused(other.to_string()),
        }
    }

    async fn conn() -> Result<Connection, Failed> {
        Connection::session()
            .await
            .map_err(|e| Failed::Refused(format!("no session bus: {e}")))
    }

    async fn method(
        conn: &Connection,
        name: &str,
        args: &(impl serde::Serialize + zbus::zvariant::DynamicType),
    ) -> Result<(), Failed> {
        conn.call_method(Some(BUS_NAME), PATH, Some(INTERFACE), name, args)
            .await
            .map(|_| ())
            .map_err(failed)
    }

    /// A call in the pipe's form, made on the bus.
    pub async fn call(v: &Value) -> Result<(), Failed> {
        let conn = conn().await?;
        let text = |k: &str| v[k].as_str().unwrap_or_default().to_owned();
        let flip = |on: &Value, yes: &'static str, no: &'static str, toggle: &'static str| match on.as_bool() {
            Some(true) => yes,
            Some(false) => no,
            None => toggle,
        };
        match v["call"].as_str().unwrap_or_default() {
            "mute" => method(&conn, flip(&v["on"], "Mute", "Unmute", "ToggleMute"), &()).await,
            "deafen" => method(&conn, flip(&v["on"], "Deafen", "Undeafen", "ToggleDeafen"), &()).await,
            "talk" => method(&conn, "Talk", &(v["on"].as_bool().unwrap_or(false),)).await,
            "leave" => method(&conn, "LeaveCall", &()).await,
            "status" => method(&conn, "SetStatus", &(text("status"),)).await,
            "playing" => method(&conn, "SetPlaying", &(text("name"), text("details"))).await,
            "stop_playing" => method(&conn, "StopPlaying", &()).await,
            "open" => method(&conn, "Open", &(text("room"),)).await,
            "call" => method(&conn, "StartCall", &(text("room"),)).await,
            "show" => method(&conn, "Show", &()).await,
            other => Err(Failed::Refused(format!("no such call: {other}"))),
        }
    }

    /// The properties as the pipe's state: `in_call`, `call_room`.
    pub async fn state() -> Result<Map<String, Value>, Failed> {
        let conn = conn().await?;
        let props = zbus::fdo::PropertiesProxy::builder(&conn)
            .destination(BUS_NAME)
            .and_then(|b| b.path(PATH))
            .map_err(failed)?
            .build()
            .await
            .map_err(failed)?;
        let all: HashMap<String, OwnedValue> = props
            .get_all(InterfaceName::from_static_str_unchecked(INTERFACE))
            .await
            .map_err(|e| failed(e.into()))?;
        let mut out = Map::new();
        let mut names: Vec<_> = all.keys().cloned().collect();
        names.sort();
        for name in names {
            let v = &all[&name];
            let value = if let Ok(b) = bool::try_from(v) {
                Value::from(b)
            } else if let Ok(n) = u32::try_from(v) {
                Value::from(n)
            } else if let Ok(s) = <&str>::try_from(v) {
                Value::from(s)
            } else {
                continue;
            };
            out.insert(super::snake(&name), value);
        }
        Ok(out)
    }

    /// Every event, as JSON lines, for as long as it's left running;
    /// through Miscord's restarts too.
    pub async fn watch() -> Result<(), Failed> {
        let conn = conn().await?;
        let rule = zbus::MatchRule::builder()
            .msg_type(zbus::message::Type::Signal)
            .interface(INTERFACE)
            .and_then(|r| r.member("Event"))
            .and_then(|r| r.path(PATH))
            .map_err(failed)?
            .build();
        let mut stream = zbus::MessageStream::for_match_rule(rule, &conn, None)
            .await
            .map_err(failed)?;
        while let Some(msg) = stream.next().await {
            let Ok(msg) = msg else { continue };
            let Ok((kind, details)) = msg.body().deserialize::<(String, HashMap<String, String>)>() else {
                continue;
            };
            super::print_event(kind, details.into_iter());
        }
        Ok(())
    }
}

#[cfg(windows)]
mod pipe {
    use serde_json::{Map, Value, json};
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
    use tokio::net::windows::named_pipe::{ClientOptions, NamedPipeClient};

    use super::{Failed, PIPE};

    async fn open() -> Result<NamedPipeClient, Failed> {
        for _ in 0..50 {
            match ClientOptions::new().open(PIPE) {
                Ok(client) => return Ok(client),
                // Every instance busy: another's being answered.
                Err(e) if e.raw_os_error() == Some(231) => {
                    tokio::time::sleep(std::time::Duration::from_millis(50)).await
                }
                Err(_) => return Err(Failed::NotRunning),
            }
        }
        Err(Failed::Refused("Miscord's busy".into()))
    }

    /// Sends `v`, and the answer; the pipe stays for more lines.
    async fn ask(v: &Value) -> Result<(Value, BufReader<NamedPipeClient>), Failed> {
        let mut pipe = BufReader::new(open().await?);
        let io = |e: std::io::Error| Failed::Refused(e.to_string());
        pipe.get_mut()
            .write_all(format!("{v}\n").as_bytes())
            .await
            .map_err(io)?;
        let mut line = String::new();
        pipe.read_line(&mut line).await.map_err(io)?;
        let reply: Value = serde_json::from_str(&line).map_err(|e| Failed::Refused(e.to_string()))?;
        if reply["ok"] != json!(true) {
            return Err(Failed::Refused(
                reply["error"].as_str().unwrap_or("it didn't say why").to_owned(),
            ));
        }
        Ok((reply, pipe))
    }

    pub async fn call(v: &Value) -> Result<(), Failed> {
        ask(v).await.map(|_| ())
    }

    pub async fn state() -> Result<Map<String, Value>, Failed> {
        let (reply, _) = ask(&json!({"call": "state"})).await?;
        Ok(reply["state"].as_object().cloned().unwrap_or_default())
    }

    pub async fn watch() -> Result<(), Failed> {
        let (_, mut pipe) = ask(&json!({"call": "watch"})).await?;
        let mut line = String::new();
        loop {
            line.clear();
            if pipe
                .read_line(&mut line)
                .await
                .map_err(|e| Failed::Refused(e.to_string()))?
                == 0
            {
                return Err(Failed::NotRunning);
            }
            print!("{line}");
        }
    }
}

#[cfg(target_os = "linux")]
use bus as api;
#[cfg(windows)]
use pipe as api;

#[cfg(not(any(target_os = "linux", windows)))]
mod api {
    use serde_json::{Map, Value};

    use super::Failed;

    pub async fn call(_: &Value) -> Result<(), Failed> {
        Err(Failed::NotRunning)
    }
    pub async fn state() -> Result<Map<String, Value>, Failed> {
        Err(Failed::NotRunning)
    }
    pub async fn watch() -> Result<(), Failed> {
        Err(Failed::NotRunning)
    }
}

/// `CallRoom` as `call_room`.
#[cfg_attr(not(target_os = "linux"), allow(dead_code))]
fn snake(name: &str) -> String {
    let mut out = String::new();
    for (i, c) in name.chars().enumerate() {
        if c.is_ascii_uppercase() {
            if i > 0 {
                out.push('_');
            }
            out.push(c.to_ascii_lowercase());
        } else {
            out.push(c);
        }
    }
    out
}

/// An event as one JSON line, as the pipe sends them.
#[cfg_attr(not(target_os = "linux"), allow(dead_code))]
fn print_event(kind: String, details: impl Iterator<Item = (String, String)>) {
    let mut map = Map::new();
    map.insert("event".into(), kind.into());
    let mut details: Vec<_> = details.collect();
    details.sort();
    for (k, v) in details {
        map.insert(k, v.into());
    }
    println!("{}", Value::Object(map));
}

#[tokio::main(flavor = "current_thread")]
async fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if matches!(args.first().map(String::as_str), Some("help" | "--help" | "-h")) {
        println!("{USAGE}");
        return;
    }
    let ask = match parse(&args) {
        Ok(ask) => ask,
        Err(e) => {
            eprintln!("miscord-ctl: {e}\n\n{USAGE}");
            std::process::exit(2);
        }
    };
    let done = match ask {
        Ask::Call(v) => api::call(&v).await,
        Ask::State { json } => api::state().await.map(|s| print_state(&s, json)),
        Ask::Status => api::state()
            .await
            .map(|s| println!("{}", s["status"].as_str().unwrap_or_default())),
        Ask::Watch => api::watch().await,
    };
    match done {
        Ok(()) => {}
        Err(Failed::Refused(why)) => {
            eprintln!("miscord-ctl: {why}");
            std::process::exit(1);
        }
        Err(Failed::NotRunning) => {
            eprintln!("miscord-ctl: Miscord isn't running, or its API is off (Settings → Desktop)");
            std::process::exit(3);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn p(line: &str) -> Result<Ask, String> {
        parse(&line.split_whitespace().map(String::from).collect::<Vec<_>>())
    }

    #[test]
    fn calls() {
        assert_eq!(p("mute"), Ok(Ask::Call(json!({"call": "mute", "on": true}))));
        assert_eq!(p("mute toggle"), Ok(Ask::Call(json!({"call": "mute", "on": null}))));
        assert_eq!(p("undeafen"), Ok(Ask::Call(json!({"call": "deafen", "on": false}))));
        assert_eq!(p("talk off"), Ok(Ask::Call(json!({"call": "talk", "on": false}))));
        assert!(p("talk toggle").is_err());
        assert_eq!(
            p("status dnd"),
            Ok(Ask::Call(json!({"call": "status", "status": "dnd"})))
        );
        assert_eq!(p("status"), Ok(Ask::Status));
        assert_eq!(p("playing --stop"), Ok(Ask::Call(json!({"call": "stop_playing"}))));
        assert_eq!(p("state --json"), Ok(Ask::State { json: true }));
        assert!(p("send hello").is_err());
        assert!(p("").is_err());
    }

    #[test]
    fn names() {
        assert_eq!(snake("CallRoom"), "call_room");
        assert_eq!(snake("Muted"), "muted");
    }
}
