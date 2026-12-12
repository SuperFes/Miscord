//! Games on Linux: anything Steam started (native or through Proton) carries
//! `SteamAppId` in its environment, so the running processes say which game
//! is on, and the library's manifest says what it's called. Asked every so
//! often, and only while games are shared at all.

use std::collections::HashMap;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use crate::activity::{Activity, ActivityHub, Kind, Seen};

/// How often the processes are looked through.
const EVERY: Duration = Duration::from_secs(15);
/// Clock ticks a second in `/proc/<pid>/stat`, fixed for user space.
const TICKS: u64 = 100;
/// Steam's own pieces, which have manifests like games do.
const TOOLS: [&str; 4] = [
    "Proton",
    "Steam Linux Runtime",
    "Steamworks Common",
    "Steamworks Shared",
];

/// A process Steam started: which game, and when it started (ms).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Running {
    pub app: u32,
    pub started: u64,
}

/// The value of `key` in a process's environment, as `/proc/<pid>/environ`
/// has it.
fn env_of<'a>(environ: &'a [u8], key: &str) -> Option<&'a str> {
    environ
        .split(|b| *b == 0)
        .filter_map(|kv| std::str::from_utf8(kv).ok())
        .find_map(|kv| kv.strip_prefix(key)?.strip_prefix('='))
}

/// When a process started, in ticks since boot, from `/proc/<pid>/stat`.
fn started_ticks(stat: &str) -> Option<u64> {
    // The name is in brackets and may hold spaces; the fields after it are
    // counted from the state, the third field.
    let rest = &stat[stat.rfind(')')? + 2..];
    rest.split(' ').nth(19)?.parse().ok()
}

fn boot_ms() -> Option<u64> {
    let stat = std::fs::read_to_string("/proc/stat").ok()?;
    let secs: u64 = stat
        .lines()
        .find_map(|l| l.strip_prefix("btime "))?
        .trim()
        .parse()
        .ok()?;
    Some(secs * 1000)
}

/// Every process of ours Steam started a game in.
fn running() -> Vec<Running> {
    let Some(boot) = boot_ms() else { return Vec::new() };
    let Ok(dir) = std::fs::read_dir("/proc") else {
        return Vec::new();
    };
    let mut found = Vec::new();
    for entry in dir.flatten() {
        let name = entry.file_name();
        if !name.to_string_lossy().bytes().all(|b| b.is_ascii_digit()) {
            continue;
        }
        let path = entry.path();
        // Others' processes can't be read, and needn't be.
        let Ok(environ) = std::fs::read(path.join("environ")) else {
            continue;
        };
        let Some(app) = env_of(&environ, "SteamAppId").and_then(|a| a.parse::<u32>().ok()) else {
            continue;
        };
        if app == 0 {
            continue;
        }
        let Some(ticks) = std::fs::read_to_string(path.join("stat"))
            .ok()
            .as_deref()
            .and_then(started_ticks)
        else {
            continue;
        };
        found.push(Running {
            app,
            started: boot + ticks * 1000 / TICKS,
        });
    }
    found
}

/// The value of `key` on a line of a Valve key-value file: `"key"  "value"`.
fn vdf_value<'a>(line: &'a str, key: &str) -> Option<&'a str> {
    let rest = line.trim().strip_prefix('"')?.strip_prefix(key)?.strip_prefix('"')?;
    let rest = rest.trim_start().strip_prefix('"')?;
    rest.strip_suffix('"')
}

/// Where Steam keeps itself: the usual place, the old link, or Flatpak's.
fn steam_roots() -> Vec<PathBuf> {
    let Some(home) = std::env::var_os("HOME").map(PathBuf::from) else {
        return Vec::new();
    };
    let mut roots: Vec<PathBuf> = [
        home.join(".local/share/Steam"),
        home.join(".steam/steam"),
        home.join(".var/app/com.valvesoftware.Steam/.local/share/Steam"),
    ]
    .into_iter()
    .filter_map(|p| p.canonicalize().ok())
    .collect();
    roots.dedup();
    roots
}

/// Every library, from each root's list of them.
fn libraries() -> Vec<PathBuf> {
    let mut found = Vec::new();
    for root in steam_roots() {
        found.push(root.join("steamapps"));
        let Ok(list) = std::fs::read_to_string(root.join("steamapps/libraryfolders.vdf")) else {
            continue;
        };
        for path in list.lines().filter_map(|l| vdf_value(l, "path")) {
            found.push(Path::new(&path.replace("\\\\", "\\")).join("steamapps"));
        }
    }
    let mut seen = std::collections::HashSet::new();
    found.retain(|p| seen.insert(p.canonicalize().unwrap_or_else(|_| p.clone())));
    found
}

/// A game's name from its manifest in one of `libraries`; `None` for
/// Steam's own tools, or one that isn't there.
fn game_name(app: u32, libraries: &[PathBuf]) -> Option<String> {
    let manifest = libraries
        .iter()
        .find_map(|l| std::fs::read_to_string(l.join(format!("appmanifest_{app}.acf"))).ok())?;
    let name = manifest.lines().find_map(|l| vdf_value(l, "name"))?.trim().to_owned();
    (!name.is_empty() && !TOOLS.iter().any(|t| name.starts_with(t))).then_some(name)
}

/// What's on, from `running`: the game started last, as of its first
/// process.
pub fn pick(running: &[Running], mut name: impl FnMut(u32) -> Option<String>) -> Option<Seen> {
    let mut first: HashMap<u32, u64> = HashMap::new();
    for r in running {
        let at = first.entry(r.app).or_insert(r.started);
        *at = (*at).min(r.started);
    }
    let mut games: Vec<(u64, u32)> = first.into_iter().map(|(app, at)| (at, app)).collect();
    games.sort_unstable_by(|a, b| b.cmp(a));
    games.into_iter().find_map(|(since, app)| {
        Some(Seen {
            activity: Activity {
                kind: Kind::Game,
                name: name(app)?,
                artist: None,
                album: None,
                app: Some("Steam".into()),
                details: None,
                since: Some(since),
                ends: None,
                picture: None,
            },
            playing: true,
        })
    })
}

/// Tells `hub` what game is on here, for as long as the session lasts.
pub async fn watch(hub: Arc<ActivityHub>) {
    let mut names: HashMap<u32, Option<String>> = HashMap::new();
    loop {
        if !hub.wants(Kind::Game) {
            hub.set_here(Kind::Game, None);
            tokio::time::sleep(Duration::from_secs(10)).await;
            continue;
        }
        let looked = tokio::task::spawn_blocking(move || {
            let found = running();
            let mut libs: Option<Vec<PathBuf>> = None;
            let mut name = |app: u32| -> Option<String> {
                if let Some(n) = names.get(&app) {
                    return n.clone();
                }
                let n = game_name(app, libs.get_or_insert_with(libraries));
                names.insert(app, n.clone());
                n
            };
            let seen = pick(&found, &mut name);
            (seen, names)
        })
        .await;
        match looked {
            Ok((seen, kept)) => {
                names = kept;
                hub.set_here(Kind::Game, seen);
            }
            Err(e) => {
                tracing::debug!("games: {e}");
                names = HashMap::new();
            }
        }
        tokio::time::sleep(EVERY).await;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_a_processs_environment_and_start() {
        let environ = b"HOME=/home/a\0SteamAppId=620\0SteamAppIdX=1\0";
        assert_eq!(env_of(environ, "SteamAppId"), Some("620"));
        assert_eq!(env_of(environ, "HOME"), Some("/home/a"));
        assert_eq!(env_of(environ, "Steam"), None);
        let stat = "4242 (Portal 2 (game)) S 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 123456 99 100";
        assert_eq!(started_ticks(stat), Some(123456));
    }

    #[test]
    fn reads_valve_key_values() {
        assert_eq!(vdf_value("\t\"name\"\t\t\"Portal 2\"", "name"), Some("Portal 2"));
        assert_eq!(vdf_value("\t\"path\"\t\t\"/Games\"", "path"), Some("/Games"));
        assert_eq!(vdf_value("\t\"namespace\"\t\t\"x\"", "name"), None);
    }

    #[test]
    fn the_game_started_last_wins_from_its_first_process() {
        let names = |app| match app {
            620 => Some("Portal 2".to_owned()),
            400 => Some("Portal".to_owned()),
            _ => None,
        };
        let running = [
            Running {
                app: 400,
                started: 1_000,
            },
            Running {
                app: 620,
                started: 9_000,
            },
            Running {
                app: 620,
                started: 5_000,
            },
            // Not a game anyone knows by name: passed over.
            Running {
                app: 7,
                started: 20_000,
            },
        ];
        let seen = pick(&running, names).unwrap();
        assert_eq!(seen.activity.name, "Portal 2");
        assert_eq!(seen.activity.since, Some(5_000));
        assert_eq!(seen.activity.kind, Kind::Game);
        assert!(seen.playing);
        assert_eq!(pick(&[], names), None);
    }

    /// A look at this machine's games: `cargo test -p miscord-core
    /// activity_games -- --ignored --nocapture`.
    #[test]
    #[ignore]
    fn this_machines_games() {
        let libs = libraries();
        println!("libraries: {libs:?}");
        let found = running();
        println!("running: {found:?}");
        println!("picked: {:?}", pick(&found, |app| game_name(app, &libs)));
    }
}
