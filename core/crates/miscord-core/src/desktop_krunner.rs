//! Rooms and people from Plasma's search (KRunner): a D-Bus runner, as
//! NeoChat's is. KRunner learns of it from a file in
//! `~/.local/share/krunner/dbusplugins`, written while it's on (on Plasma)
//! and taken away when it's turned off; it asks us only while Miscord's
//! running. Picking a room opens it in Miscord.

use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::Mutex;

use zbus::zvariant::{OwnedValue, Value};

use crate::desktop::{Command, Room, desktop};

const BUS_NAME: &str = "app.miscord.miscord.Runner";
const PATH: &str = "/runner";
/// The most found at once.
const MOST: usize = 20;

/// KRunner's match types (KRunner::QueryMatch).
const POSSIBLE: i32 = 30;
const EXACT: i32 = 100;

const PLUGIN: &str = "[Desktop Entry]
Name=Miscord
Comment=Find rooms and people in Miscord
X-KDE-ServiceTypes=Plasma/Runner
Type=Service
Icon=app.miscord.miscord
X-Plasma-API=DBus
X-Plasma-DBusRunner-Service=app.miscord.miscord.Runner
X-Plasma-DBusRunner-Path=/runner
X-Plasma-Request-Actions-Once=true
X-Plasma-Runner-Min-Letter-Count=2
X-KDE-PluginInfo-Name=miscord
X-KDE-PluginInfo-EnabledByDefault=true
";

fn plugin_file() -> Option<PathBuf> {
    let data = std::env::var_os("XDG_DATA_HOME")
        .filter(|d| !d.is_empty())
        .map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".local/share")))?;
    Some(data.join("krunner/dbusplugins/app.miscord.miscord.desktop"))
}

fn on_plasma() -> bool {
    std::env::var("XDG_CURRENT_DESKTOP").is_ok_and(|d| d.split(':').any(|d| d.eq_ignore_ascii_case("KDE")))
}

/// What matches `query`, the best first: a name that is it, then one that
/// starts with it, then one with a word that does, then one holding it.
pub fn find<'a>(rooms: &'a [Room], query: &str) -> Vec<(&'a Room, f64, i32)> {
    let query = query.trim().trim_start_matches('#').to_lowercase();
    if query.chars().count() < 2 {
        return Vec::new();
    }
    let mut found: Vec<(&Room, f64, i32)> = rooms
        .iter()
        .filter_map(|room| {
            let name = room.name.trim_start_matches('#').to_lowercase();
            let (relevance, kind) = if name == query {
                (1.0, EXACT)
            } else if name.starts_with(&query) {
                (0.9, POSSIBLE)
            } else if name
                .split(|c: char| !c.is_alphanumeric())
                .any(|w| w.starts_with(&query))
            {
                (0.8, POSSIBLE)
            } else if name.contains(&query) {
                (0.6, POSSIBLE)
            } else {
                return None;
            };
            // People a little ahead of channels named the same.
            Some((room, if room.direct { relevance + 0.05 } else { relevance }, kind))
        })
        .collect();
    found.sort_by(|a, b| b.1.total_cmp(&a.1).then_with(|| a.0.name.cmp(&b.0.name)));
    found.truncate(MOST);
    found
}

/// The token KRunner gives just before a room's picked.
static TOKEN: Mutex<Option<String>> = Mutex::new(None);

struct Runner;

type Match = (String, String, String, i32, f64, HashMap<String, OwnedValue>);

#[zbus::interface(name = "org.kde.krunner1")]
impl Runner {
    fn actions(&self) -> Vec<(String, String, String)> {
        Vec::new()
    }

    #[zbus(name = "Match")]
    fn find(&self, query: &str) -> Vec<Match> {
        let rooms = desktop().rooms();
        find(&rooms, query)
            .into_iter()
            .map(|(room, relevance, kind)| {
                let mut props = HashMap::new();
                for (k, v) in [
                    ("subtext", Value::from(room.place.clone())),
                    ("actions", Value::from(Vec::<String>::new())),
                ] {
                    if let Ok(v) = OwnedValue::try_from(v) {
                        props.insert(k.to_owned(), v);
                    }
                }
                let icon = if room.direct { "im-user" } else { "app.miscord.miscord" };
                (
                    room.id.clone(),
                    room.name.clone(),
                    icon.to_owned(),
                    kind,
                    relevance,
                    props,
                )
            })
            .collect()
    }

    fn set_activation_token(&self, token: String) {
        *TOKEN.lock().unwrap() = Some(token);
    }

    fn run(&self, match_id: String, _action_id: String) {
        let token = TOKEN.lock().unwrap().take();
        desktop().from_desktop(Command::Found { room: match_id, token });
    }

    fn teardown(&self) {}
}

/// While `on` (and on Plasma), Miscord's in Plasma's search; until
/// dropped. Off, it's taken out.
pub async fn run(on: bool) {
    let file = plugin_file();
    if !on || !on_plasma() {
        if !on && let Some(file) = &file {
            // Ours alone: it names our service.
            if std::fs::read_to_string(file).is_ok_and(|s| s.contains(BUS_NAME)) {
                let _ = std::fs::remove_file(file);
            }
        }
        return std::future::pending().await;
    }
    if let Some(file) = &file
        && std::fs::read_to_string(file).ok().as_deref() != Some(PLUGIN)
    {
        let written = file
            .parent()
            .map(std::fs::create_dir_all)
            .transpose()
            .and_then(|_| std::fs::write(file, PLUGIN));
        if let Err(e) = written {
            tracing::info!("plasma search: couldn't add Miscord: {e}");
        }
    }
    let conn = zbus::connection::Builder::session()
        .and_then(|b| b.name(BUS_NAME))
        .and_then(|b| b.serve_at(PATH, Runner));
    match conn {
        Ok(b) => match b.build().await {
            // Held for as long as this runs.
            Ok(_conn) => std::future::pending().await,
            Err(e) => tracing::info!("plasma search: {e}"),
        },
        Err(e) => tracing::info!("plasma search: {e}"),
    }
    std::future::pending().await
}

#[cfg(test)]
mod tests {
    use super::*;

    fn room(name: &str, direct: bool) -> Room {
        Room {
            id: format!("!{name}"),
            name: name.into(),
            place: "x".into(),
            direct,
        }
    }

    #[test]
    fn the_best_first() {
        let rooms = [
            room("#general", false),
            room("#gen-z", false),
            room("#off-topic", false),
            room("Genevieve", true),
            room("#regenerate", false),
            room("#games", false),
        ];
        let names = |q| {
            find(&rooms, q)
                .iter()
                .map(|(r, ..)| r.name.as_str())
                .collect::<Vec<_>>()
        };
        assert_eq!(names("gen"), ["Genevieve", "#gen-z", "#general", "#regenerate"]);
        assert_eq!(names("#general"), ["#general"]);
        assert_eq!(find(&rooms, "general")[0].2, EXACT);
        assert_eq!(names("topic"), ["#off-topic"]);
        assert!(names("g").is_empty(), "too short to look");
    }
}
