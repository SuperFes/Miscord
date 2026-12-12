//! Games on Linux, from what the launchers put in their games' environments:
//! anything Steam started (native or through Proton) carries `SteamAppId`,
//! named by the library's manifest; Lutris gives its games `GAME_NAME` beside
//! `LUTRIS_GAME_UUID`; Heroic gives `HEROIC_APP_NAME`, its store's id, named
//! from Heroic's own copies of the stores' libraries. On Windows, Steam says
//! which of its games is on in the registry (`RunningAppID`). Asked every so
//! often, and only while games are shared at all.

use std::collections::HashMap;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use crate::activity::{Activity, ActivityHub, Kind, Seen};
use crate::activity_art::Art;

/// How often the processes are looked through.
const EVERY: Duration = Duration::from_secs(15);
/// Clock ticks a second in `/proc/<pid>/stat`, fixed for user space.
#[cfg(target_os = "linux")]
const TICKS: u64 = 100;
/// Steam's own pieces, which have manifests like games do.
const TOOLS: [&str; 4] = [
    "Proton",
    "Steam Linux Runtime",
    "Steamworks Common",
    "Steamworks Shared",
];

/// A game as its launcher knows it.
#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum Game {
    /// Steam's app id.
    Steam(u32),
    /// Lutris says the name itself.
    Lutris(String),
    /// Heroic's id for it in its store: an Epic or Amazon codename, a GOG
    /// number, a sideloaded app's own.
    Heroic(String),
}

impl Game {
    fn launcher(&self) -> &'static str {
        match self {
            Game::Steam(_) => "Steam",
            Game::Lutris(_) => "Lutris",
            Game::Heroic(_) => "Heroic",
        }
    }

    /// Which game a process is part of, from its environment, if a launcher
    /// started it.
    #[cfg(target_os = "linux")]
    fn of(environ: &[u8]) -> Option<Game> {
        if let Some(app) = env_of(environ, "SteamAppId").and_then(|a| a.parse::<u32>().ok())
            && app != 0
        {
            return Some(Game::Steam(app));
        }
        if env_of(environ, "LUTRIS_GAME_UUID").is_some()
            && let Some(name) = env_of(environ, "GAME_NAME").map(str::trim)
            && !name.is_empty()
        {
            return Some(Game::Lutris(name.to_owned()));
        }
        env_of(environ, "HEROIC_APP_NAME")
            .map(str::trim)
            .filter(|a| !a.is_empty())
            .map(|a| Game::Heroic(a.to_owned()))
    }
}

/// A process a launcher started: which game, and when it started (ms).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Running {
    pub game: Game,
    pub started: u64,
}

/// The value of `key` in a process's environment, as `/proc/<pid>/environ`
/// has it.
#[cfg(target_os = "linux")]
fn env_of<'a>(environ: &'a [u8], key: &str) -> Option<&'a str> {
    environ
        .split(|b| *b == 0)
        .filter_map(|kv| std::str::from_utf8(kv).ok())
        .find_map(|kv| kv.strip_prefix(key)?.strip_prefix('='))
}

/// When a process started, in ticks since boot, from `/proc/<pid>/stat`.
#[cfg(target_os = "linux")]
fn started_ticks(stat: &str) -> Option<u64> {
    // The name is in brackets and may hold spaces; the fields after it are
    // counted from the state, the third field.
    let rest = &stat[stat.rfind(')')? + 2..];
    rest.split(' ').nth(19)?.parse().ok()
}

#[cfg(target_os = "linux")]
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

/// Every process of ours a launcher started a game in.
#[cfg(target_os = "linux")]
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
        let Some(game) = Game::of(&environ) else {
            continue;
        };
        let Some(ticks) = std::fs::read_to_string(path.join("stat"))
            .ok()
            .as_deref()
            .and_then(started_ticks)
        else {
            continue;
        };
        found.push(Running {
            game,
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
#[cfg(target_os = "linux")]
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

/// Where Steam keeps itself, as it told the registry.
#[cfg(windows)]
fn steam_roots() -> Vec<PathBuf> {
    registry::string("Software\\Valve\\Steam", "SteamPath")
        .map(PathBuf::from)
        .filter(|p| p.is_dir())
        .into_iter()
        .collect()
}

/// Steam's word in the registry on Windows.
#[cfg(windows)]
mod registry {
    use windows::Win32::System::Registry::{HKEY_CURRENT_USER, RRF_RT_REG_DWORD, RRF_RT_REG_SZ, RegGetValueW};
    use windows::core::HSTRING;

    /// A number under `HKEY_CURRENT_USER\<key>`.
    pub fn dword(key: &str, value: &str) -> Option<u32> {
        let mut data = 0u32;
        let mut size = size_of::<u32>() as u32;
        // SAFETY: the buffer is a u32, and its size says so.
        let err = unsafe {
            RegGetValueW(
                HKEY_CURRENT_USER,
                &HSTRING::from(key),
                &HSTRING::from(value),
                RRF_RT_REG_DWORD,
                None,
                Some((&raw mut data).cast()),
                Some(&mut size),
            )
        };
        err.is_ok().then_some(data)
    }

    /// Text under `HKEY_CURRENT_USER\<key>`.
    pub fn string(key: &str, value: &str) -> Option<String> {
        let (key, value) = (HSTRING::from(key), HSTRING::from(value));
        let mut size = 0u32;
        // SAFETY: asked for the size alone, with no buffer.
        let err = unsafe {
            RegGetValueW(
                HKEY_CURRENT_USER,
                &key,
                &value,
                RRF_RT_REG_SZ,
                None,
                None,
                Some(&mut size),
            )
        };
        if err.is_err() || size == 0 {
            return None;
        }
        let mut buf = vec![0u16; (size as usize).div_ceil(2)];
        // SAFETY: the buffer holds `size` bytes, as the registry asked.
        let err = unsafe {
            RegGetValueW(
                HKEY_CURRENT_USER,
                &key,
                &value,
                RRF_RT_REG_SZ,
                None,
                Some(buf.as_mut_ptr().cast()),
                Some(&mut size),
            )
        };
        if err.is_err() {
            return None;
        }
        buf.truncate((size as usize / 2).min(buf.len()));
        while buf.last() == Some(&0) {
            buf.pop();
        }
        Some(String::from_utf16_lossy(&buf)).filter(|s| !s.trim().is_empty())
    }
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
    let name = manifest.lines().find_map(|l| vdf_value(l, "name"))?;
    a_game(name)
}

/// `name`, unless it's one of Steam's own tools.
fn a_game(name: &str) -> Option<String> {
    let name = name.trim();
    (!name.is_empty() && !TOOLS.iter().any(|t| name.starts_with(t))).then(|| name.to_owned())
}

/// Steam's copy of a game's art from its store page, the cover first: in
/// a folder of the game's own (and maybe one inside that), or as Steam
/// used to keep it, beside the others.
fn steam_art(app: u32) -> Option<Art> {
    const NAMES: [&str; 4] = [
        "library_600x900.jpg",
        "library_capsule.jpg",
        "header.jpg",
        "library_header.jpg",
    ];
    for root in steam_roots() {
        let cache = root.join("appcache/librarycache");
        let own = cache.join(app.to_string());
        let mut dirs = vec![own.clone()];
        dirs.extend(
            std::fs::read_dir(&own)
                .into_iter()
                .flatten()
                .flatten()
                .map(|e| e.path())
                .filter(|p| p.is_dir()),
        );
        for name in NAMES {
            if let Some(found) = dirs.iter().map(|d| d.join(name)).find(|p| p.is_file()) {
                return Some(Art::File(found));
            }
            let old = cache.join(format!("{app}_{name}"));
            if old.is_file() {
                return Some(Art::File(old));
            }
        }
    }
    None
}

/// What Lutris makes of a game's name for its files, as its `slugify`
/// does: "Baldur's Gate 3", "baldurs-gate-3". Letters with accents, which
/// it keeps without them, are left out here; such a game goes without.
fn lutris_slug(name: &str) -> String {
    let mut slug = String::new();
    for c in name.trim().to_lowercase().chars() {
        if c.is_ascii_alphanumeric() || c == '_' {
            slug.push(c);
        } else if (c.is_whitespace() || c == '-') && !slug.ends_with('-') {
            slug.push('-');
        }
    }
    slug
}

/// Lutris's cover for a game, or its icon, or its banner.
fn lutris_art(name: &str) -> Option<Art> {
    let slug = lutris_slug(name);
    let home = PathBuf::from(std::env::var_os("HOME")?);
    let data = std::env::var_os("XDG_DATA_HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .unwrap_or_else(|| home.join(".local/share"));
    let cache = std::env::var_os("XDG_CACHE_HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .unwrap_or_else(|| home.join(".cache"));
    let flatpak = home.join(".var/app/net.lutris.Lutris");
    let mut places = Vec::new();
    for (data, cache) in [(data, cache), (flatpak.join("data"), flatpak.join("cache"))] {
        places.push(cache.join("lutris/coverart").join(format!("{slug}.jpg")));
        places.push(data.join("lutris/coverart").join(format!("{slug}.jpg")));
        places.push(
            data.join("icons/hicolor/128x128/apps")
                .join(format!("lutris_{slug}.png")),
        );
        places.push(cache.join("lutris/banners").join(format!("{slug}.jpg")));
        places.push(data.join("lutris/banners").join(format!("{slug}.jpg")));
    }
    places.into_iter().find(|p| p.is_file()).map(Art::File)
}

/// What's on, as far as the system lets us see.
#[derive(Default)]
struct Look {
    /// The game Steam last said was on, and when it was first seen; the
    /// registry doesn't say when it started.
    #[cfg(windows)]
    first: Option<(u32, u64)>,
}

impl Look {
    #[cfg(target_os = "linux")]
    fn running(&mut self) -> Vec<Running> {
        running()
    }

    #[cfg(windows)]
    fn running(&mut self) -> Vec<Running> {
        let Some(app) = registry::dword("Software\\Valve\\Steam", "RunningAppID").filter(|a| *a != 0) else {
            self.first = None;
            return Vec::new();
        };
        let started = match self.first {
            Some((was, at)) if was == app => at,
            _ => {
                let at = crate::activity_players::now_ms();
                self.first = Some((app, at));
                at
            }
        };
        vec![Running {
            game: Game::Steam(app),
            started,
        }]
    }
}

/// Where Heroic keeps itself: its own config, or Flatpak's.
#[cfg(target_os = "linux")]
fn heroic_roots() -> Vec<PathBuf> {
    let home = std::env::var_os("HOME").map(PathBuf::from);
    let config = std::env::var_os("XDG_CONFIG_HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .or_else(|| home.as_ref().map(|h| h.join(".config")));
    [
        config.map(|c| c.join("heroic")),
        home.map(|h| h.join(".var/app/com.heroicgameslauncher.hgl/config/heroic")),
    ]
    .into_iter()
    .flatten()
    .filter(|p| p.is_dir())
    .collect()
}

/// Heroic's games can't be told apart on Windows, where other processes'
/// environments aren't to be read.
#[cfg(windows)]
fn heroic_roots() -> Vec<PathBuf> {
    Vec::new()
}

/// A Heroic game's title, and the address of its art.
type Titled = (String, Option<String>);

/// Every `app_name` with a `title` beside it, anywhere in `value`, with its
/// square art or else its cover.
fn titles_in(value: &serde_json::Value, into: &mut HashMap<String, Titled>) {
    match value {
        serde_json::Value::Object(o) => {
            if let (Some(app), Some(title)) = (
                o.get("app_name").and_then(|v| v.as_str()),
                o.get("title").and_then(|v| v.as_str()),
            ) && !title.trim().is_empty()
            {
                let art = ["art_square", "art_cover"]
                    .iter()
                    .find_map(|k| o.get(*k).and_then(|v| v.as_str()).filter(|v| !v.is_empty()))
                    .map(str::to_owned);
                into.entry(app.to_owned())
                    .or_insert_with(|| (title.trim().to_owned(), art));
            }
            o.values().for_each(|v| titles_in(v, into));
        }
        serde_json::Value::Array(a) => a.iter().for_each(|v| titles_in(v, into)),
        _ => {}
    }
}

/// What Heroic calls its games, from its copies of the stores' libraries
/// and the games added by hand.
fn heroic_titles() -> HashMap<String, Titled> {
    let mut titles = HashMap::new();
    for root in heroic_roots() {
        let mut files: Vec<PathBuf> = std::fs::read_dir(root.join("store_cache"))
            .into_iter()
            .flatten()
            .flatten()
            .map(|e| e.path())
            .filter(|p| p.extension().is_some_and(|e| e == "json"))
            .collect();
        files.push(root.join("sideload_apps/library.json"));
        for file in files {
            let Ok(text) = std::fs::read(&file) else { continue };
            if let Ok(value) = serde_json::from_slice(&text) {
                titles_in(&value, &mut titles);
            }
        }
    }
    titles
}

/// Looks up games' names, reading the libraries only once something needs
/// them.
#[derive(Default)]
struct Names {
    known: HashMap<Game, Option<String>>,
    steam: Option<Vec<PathBuf>>,
    heroic: Option<HashMap<String, Titled>>,
}

impl Names {
    fn of(&mut self, game: &Game) -> Option<String> {
        if let Some(n) = self.known.get(game) {
            return n.clone();
        }
        let n = match game {
            Game::Steam(app) => {
                let named = game_name(*app, self.steam.get_or_insert_with(libraries));
                // Steam keeps names of its own beside a game it's started.
                #[cfg(windows)]
                let named = named.or_else(|| {
                    registry::string(&format!("Software\\Valve\\Steam\\Apps\\{app}"), "Name").and_then(|n| a_game(&n))
                });
                named
            }
            Game::Lutris(name) => Some(name.clone()),
            Game::Heroic(app) => self
                .heroic
                .get_or_insert_with(heroic_titles)
                .get(app)
                .map(|(title, _)| title.clone()),
        };
        // A game Heroic hadn't heard of may be in its library next time.
        if n.is_some() || !matches!(game, Game::Heroic(_)) {
            self.known.insert(game.clone(), n.clone());
        }
        n
    }

    /// Where its art is: Steam's copy of the store's, Lutris's cover or
    /// icon, or Heroic's store's.
    fn art(&mut self, game: &Game) -> Option<Art> {
        match game {
            Game::Steam(app) => steam_art(*app),
            Game::Lutris(name) => lutris_art(name),
            Game::Heroic(app) => self
                .heroic
                .get_or_insert_with(heroic_titles)
                .get(app)
                .and_then(|(_, art)| Art::from_url(art.as_deref()?)),
        }
    }

    /// Libraries are read afresh on the next look.
    fn settle(&mut self) {
        self.steam = None;
        self.heroic = None;
    }
}

/// What's on, from `running`: the game started last, as of its first
/// process.
pub fn pick(
    running: &[Running],
    mut name: impl FnMut(&Game) -> Option<String>,
    mut art: impl FnMut(&Game) -> Option<Art>,
) -> Option<Seen> {
    let mut first: HashMap<&Game, u64> = HashMap::new();
    for r in running {
        let at = first.entry(&r.game).or_insert(r.started);
        *at = (*at).min(r.started);
    }
    let mut games: Vec<(u64, &Game)> = first.into_iter().map(|(game, at)| (at, game)).collect();
    games.sort_unstable_by(|a, b| b.cmp(a));
    games.into_iter().find_map(|(since, game)| {
        Some(Seen {
            activity: Activity {
                kind: Kind::Game,
                name: name(game)?,
                artist: None,
                album: None,
                app: Some(game.launcher().into()),
                details: None,
                since: Some(since),
                ends: None,
                picture: None,
            },
            playing: true,
            art: art(game),
        })
    })
}

/// Tells `hub` what game is on here, for as long as the session lasts.
pub async fn watch(hub: Arc<ActivityHub>) {
    let mut names = Names::default();
    let mut look = Look::default();
    loop {
        if !hub.wants(Kind::Game) {
            hub.set_here(Kind::Game, None);
            tokio::time::sleep(Duration::from_secs(10)).await;
            continue;
        }
        let looked = tokio::task::spawn_blocking(move || {
            let found = look.running();
            let names = std::cell::RefCell::new(names);
            let seen = pick(&found, |g| names.borrow_mut().of(g), |g| names.borrow_mut().art(g));
            let mut names = names.into_inner();
            names.settle();
            (seen, names, look)
        })
        .await;
        match looked {
            Ok((seen, kept, looked)) => {
                names = kept;
                look = looked;
                hub.set_here(Kind::Game, seen);
            }
            Err(e) => {
                tracing::debug!("games: {e}");
                names = Names::default();
                look = Look::default();
            }
        }
        tokio::time::sleep(EVERY).await;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    #[cfg(target_os = "linux")]
    fn reads_a_processs_environment_and_start() {
        let environ = b"HOME=/home/a\0SteamAppId=620\0SteamAppIdX=1\0";
        assert_eq!(env_of(environ, "SteamAppId"), Some("620"));
        assert_eq!(env_of(environ, "HOME"), Some("/home/a"));
        assert_eq!(env_of(environ, "Steam"), None);
        let stat = "4242 (Portal 2 (game)) S 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 123456 99 100";
        assert_eq!(started_ticks(stat), Some(123456));
    }

    #[test]
    #[cfg(target_os = "linux")]
    fn knows_each_launchers_games() {
        assert_eq!(Game::of(b"SteamAppId=620\0"), Some(Game::Steam(620)));
        assert_eq!(Game::of(b"SteamAppId=0\0"), None);
        assert_eq!(
            Game::of(b"LUTRIS_GAME_UUID=ab-cd\0GAME_NAME=Celeste\0"),
            Some(Game::Lutris("Celeste".into()))
        );
        // A name alone could be anyone's.
        assert_eq!(Game::of(b"GAME_NAME=Celeste\0"), None);
        assert_eq!(
            Game::of(b"HEROIC_APP_NAME=Fortnite\0HEROIC_APP_RUNNER=legendary\0"),
            Some(Game::Heroic("Fortnite".into()))
        );
        // Steam's own word wins over a launcher that started Steam's game.
        assert_eq!(
            Game::of(b"LUTRIS_GAME_UUID=x\0GAME_NAME=Portal 2\0SteamAppId=620\0"),
            Some(Game::Steam(620))
        );
    }

    #[test]
    fn finds_heroics_titles_wherever_they_are() {
        let value = serde_json::json!({
            "library": [
                {"app_name": "Fortnite", "title": "Fortnite", "runner": "legendary",
                 "art_cover": "https://cdn/fortnite-cover.jpg", "art_square": "https://cdn/fortnite-square.jpg"},
                {"app_name": "1207658924", "title": " Unreal Tournament GOTY ", "extra": {"about": {}},
                 "art_square": "", "art_cover": "https://cdn/ut-cover.jpg"},
            ],
            "games": [{"app_name": "x", "title": ""}],
        });
        let mut titles = HashMap::new();
        titles_in(&value, &mut titles);
        assert_eq!(
            titles.get("Fortnite"),
            Some(&(
                "Fortnite".to_owned(),
                Some("https://cdn/fortnite-square.jpg".to_owned())
            ))
        );
        assert_eq!(
            titles.get("1207658924"),
            Some(&(
                "Unreal Tournament GOTY".to_owned(),
                Some("https://cdn/ut-cover.jpg".to_owned())
            ))
        );
        assert_eq!(titles.get("x"), None);
    }

    #[test]
    fn names_lutris_files_as_lutris_does() {
        assert_eq!(lutris_slug("Celeste"), "celeste");
        assert_eq!(lutris_slug("Baldur's Gate 3"), "baldurs-gate-3");
        assert_eq!(lutris_slug("  Hollow Knight: Silksong "), "hollow-knight-silksong");
        assert_eq!(lutris_slug("Half-Life 2"), "half-life-2");
        assert_eq!(lutris_slug("A -- B_C"), "a-b_c");
    }

    #[test]
    fn reads_valve_key_values() {
        assert_eq!(vdf_value("\t\"name\"\t\t\"Portal 2\"", "name"), Some("Portal 2"));
        assert_eq!(vdf_value("\t\"path\"\t\t\"/Games\"", "path"), Some("/Games"));
        assert_eq!(vdf_value("\t\"namespace\"\t\t\"x\"", "name"), None);
    }

    #[test]
    fn the_game_started_last_wins_from_its_first_process() {
        let names = |game: &Game| match game {
            Game::Steam(620) => Some("Portal 2".to_owned()),
            Game::Steam(400) => Some("Portal".to_owned()),
            Game::Lutris(n) => Some(n.clone()),
            _ => None,
        };
        let running = [
            Running {
                game: Game::Steam(400),
                started: 1_000,
            },
            Running {
                game: Game::Steam(620),
                started: 9_000,
            },
            Running {
                game: Game::Steam(620),
                started: 5_000,
            },
            // Not a game anyone knows by name: passed over.
            Running {
                game: Game::Steam(7),
                started: 20_000,
            },
        ];
        let seen = pick(&running, names, |_| None).unwrap();
        assert_eq!(seen.activity.name, "Portal 2");
        assert_eq!(seen.activity.since, Some(5_000));
        assert_eq!(seen.activity.kind, Kind::Game);
        assert_eq!(seen.activity.app.as_deref(), Some("Steam"));
        assert!(seen.playing);
        assert_eq!(pick(&[], names, |_| None), None);

        let later = [
            running.as_slice(),
            &[Running {
                game: Game::Lutris("Celeste".into()),
                started: 30_000,
            }],
        ]
        .concat();
        let seen = pick(&later, names, |_| None).unwrap();
        assert_eq!(seen.activity.name, "Celeste");
        assert_eq!(seen.activity.app.as_deref(), Some("Lutris"));
    }

    /// A look at this machine's games: `cargo test -p miscord-core
    /// activity_games -- --ignored --nocapture`.
    #[test]
    #[ignore]
    fn this_machines_games() {
        println!("libraries: {:?}", libraries());
        println!("heroic: {:?}", heroic_roots());
        let found = Look::default().running();
        println!("running: {found:?}");
        let mut names = Names::default();
        let picked = pick(&found, |g| names.of(g), |_| None);
        println!("picked: {picked:?}");
        for game in found.iter().map(|r| &r.game) {
            println!("art for {game:?}: {:?}", names.art(game));
        }
        println!("Portal 2's art: {:?}", steam_art(620));
    }
}
