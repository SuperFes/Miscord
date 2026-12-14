//! Games that only say what they're doing to Discord, heard as Discord's
//! desktop app would hear them (as arRPC does): its local socket on Linux
//! (`discord-ipc-N` in the runtime directory) or named pipe on Windows,
//! taken only while games are shared and no Discord of any kind is open, so
//! Discord gets its games back when it starts.
//!
//! Or, if chosen, kept while Discord's open too: a game that connects is
//! passed on to Discord's own socket as it is, both ways, and what it says
//! is heard on the way. Discord takes the next socket when ours is taken,
//! so this needs Miscord to have started first; nothing of ours is said to
//! Discord, only what the game says. Only what a game says of
//! itself is used: never Discord's list of games, and nothing is asked of
//! Discord's servers. What's heard is kept per connection, as `Report`s,
//! for the games watcher to name (by the process that sent it) and show.
//!
//! Elsewhere (phones) only the reports are kept, always empty: no game
//! talks to a socket there, and joins ask nothing of them.
#![cfg_attr(not(any(target_os = "linux", windows)), allow(dead_code, unused_imports))]

use std::collections::{HashMap, HashSet};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use serde_json::{Value, json};
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt};
use tokio::sync::Notify;
use tokio::task::JoinSet;

use crate::activity::{ActivityHub, Kind};

const HANDSHAKE: u32 = 0;
const FRAME: u32 = 1;
const CLOSE: u32 = 2;
const PING: u32 = 3;
const PONG: u32 = 4;
/// Longer than anything a game says of itself.
const FRAME_MAX: usize = 64 * 1024;
/// How often we look for a Discord that's started, and at the settings.
const EVERY: Duration = Duration::from_secs(15);
/// Programs that answer games themselves: Discord's own builds, and those
/// that carry arRPC or a listener like it.
const DISCORDS: [&str; 9] = [
    "discord",
    "discordcanary",
    "discordptb",
    "discorddevelopment",
    "vesktop",
    "equibop",
    "legcord",
    "armcord",
    "webcord",
];

/// What a game said it's doing, the last time it said.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Report {
    /// The process that said it, if known.
    pub pid: Option<u32>,
    /// What the game calls itself, if it does (Discord would use the
    /// application's own name, which we don't ask for).
    pub name: Option<String>,
    pub details: Option<String>,
    pub state: Option<String>,
    /// When it started (ms since the epoch).
    pub start: Option<u64>,
    pub end: Option<u64>,
    /// Its picture, when the game gives one on the web.
    pub image: Option<String>,
    /// When it was said (ms since the epoch), the newest winning.
    pub at: u64,
    /// The Discord application it says it is, from its handshake.
    pub app_id: Option<String>,
    /// What lets others join it, when it offers that: kept here, given
    /// only to friends who ask ([`crate::join`]).
    pub join: Option<String>,
}

/// What each connected game has said, shared with the games watcher.
#[derive(Default)]
pub struct Reports {
    by_conn: Mutex<HashMap<u64, Report>>,
    changed: Notify,
    /// Games answered here, not passed on: each one's application ID.
    served: Mutex<HashMap<u64, Option<String>>>,
    /// Joins handed over for a game to take, by application ID.
    joins: Mutex<HashMap<String, (String, std::time::Instant)>>,
    join_waiting: Notify,
    /// Games are being answered here now.
    listening: std::sync::atomic::AtomicBool,
}

/// How long a join handed over waits for its game to start.
const JOIN_WAITS: Duration = Duration::from_secs(5 * 60);

impl Reports {
    /// Each game's report, newest first.
    pub fn newest_first(&self) -> Vec<Report> {
        let mut all: Vec<Report> = self.by_conn.lock().unwrap().values().cloned().collect();
        all.sort_by_key(|r| std::cmp::Reverse(r.at));
        all
    }

    /// What lets others join the game `app`, if one here offers it.
    pub fn join_secret(&self, app: &str) -> Option<String> {
        self.newest_first()
            .into_iter()
            .find(|r| r.app_id.as_deref() == Some(app) && r.join.is_some())
            .and_then(|r| r.join)
    }

    /// Says games are answered here, for tests that serve them by hand.
    #[doc(hidden)]
    pub fn set_listening(&self, on: bool) {
        self.listening.store(on, std::sync::atomic::Ordering::SeqCst);
    }

    /// Whether games are answered here now, so a join can be handed over.
    pub fn listening(&self) -> bool {
        self.listening.load(std::sync::atomic::Ordering::SeqCst)
    }

    /// Hands `secret` to the game `app` as Discord would, once it's
    /// connected and listens for joins. Returns whether it's connected
    /// already; if not, it's to be started.
    pub fn hand_join(&self, app: &str, secret: String) -> bool {
        self.joins
            .lock()
            .unwrap()
            .insert(app.to_owned(), (secret, std::time::Instant::now()));
        self.join_waiting.notify_waiters();
        self.served.lock().unwrap().values().any(|a| a.as_deref() == Some(app))
    }

    fn take_join(&self, app: &str) -> Option<String> {
        let mut joins = self.joins.lock().unwrap();
        joins.retain(|_, (_, at)| at.elapsed() < JOIN_WAITS);
        joins.remove(app).map(|(secret, _)| secret)
    }

    /// Waits for a game to say something new.
    pub async fn changed(&self) {
        self.changed.notified().await
    }

    fn set(&self, conn: u64, report: Option<Report>) {
        let changed = {
            let mut by = self.by_conn.lock().unwrap();
            let before = by.get(&conn).cloned();
            match report.clone() {
                Some(r) => by.insert(conn, r),
                None => by.remove(&conn),
            };
            before != report
        };
        if changed {
            self.changed.notify_one();
        }
    }

    fn clear(&self) {
        let had = {
            let mut by = self.by_conn.lock().unwrap();
            let had = !by.is_empty();
            by.clear();
            had
        };
        if had {
            self.changed.notify_one();
        }
    }
}

/// A time a game gave: milliseconds, or seconds from those that send
/// those.
fn ms_of(v: Option<&Value>) -> Option<u64> {
    let t = v?.as_u64().or_else(|| v?.as_f64().map(|f| f as u64))?;
    if t == 0 {
        None
    } else if t < 100_000_000_000 {
        Some(t * 1000)
    } else {
        Some(t)
    }
}

/// A picture's address from what a game gave for one: a web address, or
/// one in Discord's media proxy's form (`mp:external/<hash>/https/host/…`).
/// The keys of pictures uploaded to Discord for the game mean nothing
/// here.
pub fn image_of(key: &str) -> Option<String> {
    let key = key.trim();
    let lower = key.get(..8).unwrap_or(key).to_ascii_lowercase();
    if lower.starts_with("https://") {
        return Some(key.to_owned());
    }
    let rest = key.strip_prefix("mp:external/")?;
    let (_, rest) = rest.split_once('/')?;
    let rest = rest.strip_prefix("https/")?;
    (!rest.is_empty()).then(|| format!("https://{rest}"))
}

/// What `SET_ACTIVITY`'s arguments say: `None` when the game says it's
/// stopped, or says it's listening (music comes from the players), or
/// gives nothing to show.
pub fn report_of(args: &Value, pid: Option<u32>, now: u64) -> Option<Report> {
    let a = args.get("activity").filter(|a| a.is_object())?;
    if a.get("type").and_then(Value::as_u64).is_some_and(|t| t == 2) {
        return None;
    }
    let text = |v: Option<&Value>| {
        v.and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    };
    let times = a.get("timestamps");
    let assets = a.get("assets");
    let report = Report {
        // The system's word first: a game under Wine gives a Windows number.
        pid: pid.or_else(|| {
            args.get("pid")
                .and_then(Value::as_u64)
                .and_then(|p| u32::try_from(p).ok())
                .filter(|p| *p != 0)
        }),
        name: text(a.get("name")),
        details: text(a.get("details")),
        state: text(a.get("state")),
        start: ms_of(times.and_then(|t| t.get("start"))),
        end: ms_of(times.and_then(|t| t.get("end"))),
        image: ["large_image", "small_image"]
            .iter()
            .find_map(|k| image_of(assets?.get(k)?.as_str()?)),
        at: now,
        app_id: None,
        join: text(a.get("secrets").and_then(|s| s.get("join"))),
    };
    Some(report)
}

/// The first thing a game hears: that it's connected. The user is no one
/// in particular, as there's no Discord account behind it.
fn ready() -> Value {
    json!({
        "cmd": "DISPATCH",
        "evt": "READY",
        "nonce": null,
        "data": {
            "v": 1,
            "config": {
                "cdn_host": "cdn.discordapp.com",
                "api_endpoint": "//discord.com/api",
                "environment": "production"
            },
            "user": {
                "id": "0",
                "username": "player",
                "discriminator": "0",
                "global_name": "Player",
                "avatar": null,
                "bot": false,
                "flags": 0,
                "premium_type": 0
            }
        }
    })
}

/// The answer to a command, and what it says of the game, if anything.
fn answer(msg: &Value, pid: Option<u32>, now: u64) -> (Value, Option<Option<Report>>) {
    let cmd = msg.get("cmd").and_then(Value::as_str).unwrap_or_default();
    let nonce = msg.get("nonce").cloned().unwrap_or(Value::Null);
    let args = msg.get("args").cloned().unwrap_or(Value::Null);
    match cmd {
        "SET_ACTIVITY" => {
            let report = report_of(&args, pid, now);
            let data = args.get("activity").cloned().unwrap_or(Value::Null);
            (
                json!({ "cmd": cmd, "evt": null, "nonce": nonce, "data": data }),
                Some(report),
            )
        }
        // Joining and invites are Discord's; games are told they're
        // listened for, and nothing comes.
        "SUBSCRIBE" | "UNSUBSCRIBE" => {
            let evt = msg.get("evt").cloned().unwrap_or(Value::Null);
            (
                json!({ "cmd": cmd, "evt": null, "nonce": nonce, "data": { "evt": evt } }),
                None,
            )
        }
        _ => (
            json!({
                "cmd": cmd, "evt": "ERROR", "nonce": nonce,
                "data": { "code": 1000, "message": "Not something Miscord does" }
            }),
            None,
        ),
    }
}

async fn read_frame<S: AsyncRead + Unpin>(s: &mut S) -> std::io::Result<(u32, Value)> {
    let mut head = [0u8; 8];
    s.read_exact(&mut head).await?;
    let op = u32::from_le_bytes(head[..4].try_into().unwrap());
    let len = u32::from_le_bytes(head[4..].try_into().unwrap()) as usize;
    if len > FRAME_MAX {
        return Err(std::io::Error::other("frame too long"));
    }
    let mut body = vec![0u8; len];
    s.read_exact(&mut body).await?;
    let value = if body.is_empty() {
        Value::Null
    } else {
        serde_json::from_slice(&body).map_err(std::io::Error::other)?
    };
    Ok((op, value))
}

/// A frame as it came: its op and body, untouched, to pass on.
async fn read_raw<S: AsyncRead + Unpin>(s: &mut S) -> std::io::Result<(u32, Vec<u8>)> {
    let mut head = [0u8; 8];
    s.read_exact(&mut head).await?;
    let op = u32::from_le_bytes(head[..4].try_into().unwrap());
    let len = u32::from_le_bytes(head[4..].try_into().unwrap()) as usize;
    if len > FRAME_MAX {
        return Err(std::io::Error::other("frame too long"));
    }
    let mut frame = vec![0u8; 8 + len];
    frame[..8].copy_from_slice(&head);
    s.read_exact(&mut frame[8..]).await?;
    Ok((op, frame))
}

async fn write_frame<S: AsyncWrite + Unpin>(s: &mut S, op: u32, value: &Value) -> std::io::Result<()> {
    let body = serde_json::to_vec(value).map_err(std::io::Error::other)?;
    let mut frame = Vec::with_capacity(8 + body.len());
    frame.extend_from_slice(&op.to_le_bytes());
    frame.extend_from_slice(&(body.len() as u32).to_le_bytes());
    frame.extend_from_slice(&body);
    s.write_all(&frame).await?;
    s.flush().await
}

/// One game's connection, for as long as it stays: what it says is kept
/// as `conn`'s report, and forgotten when it goes. A join handed over for
/// it ([`Reports::hand_join`]) is passed on once it listens for joins.
pub async fn serve<S: AsyncRead + AsyncWrite + Unpin>(s: S, conn: u64, pid: Option<u32>, reports: Arc<Reports>) {
    struct Gone<'a>(&'a Reports, u64);
    impl Drop for Gone<'_> {
        fn drop(&mut self) {
            self.0.served.lock().unwrap().remove(&self.1);
            self.0.set(self.1, None);
        }
    }
    let _gone = Gone(&reports, conn);
    let (mut r, mut w) = tokio::io::split(s);
    // Read on its own, as reading isn't safe to break off.
    let (frames, mut incoming) = tokio::sync::mpsc::channel(8);
    let reader = async move {
        loop {
            let frame = read_frame(&mut r).await;
            let end = frame.is_err();
            if frames.send(frame).await.is_err() || end {
                return;
            }
        }
    };
    let talk = async {
        let Some(Ok((HANDSHAKE, hello))) = incoming.recv().await else {
            return Ok(());
        };
        let app = hello.get("client_id").and_then(Value::as_str).map(str::to_owned);
        reports.served.lock().unwrap().insert(conn, app.clone());
        write_frame(&mut w, FRAME, &ready()).await?;
        let mut joins_heard = false;
        loop {
            // Listening before looking, so a join handed over between
            // isn't missed.
            let waiting = reports.join_waiting.notified();
            tokio::pin!(waiting);
            waiting.as_mut().enable();
            if joins_heard
                && let Some(app) = &app
                && let Some(secret) = reports.take_join(app)
            {
                write_frame(&mut w, FRAME, &json!({
                    "cmd": "DISPATCH", "evt": "ACTIVITY_JOIN", "nonce": null, "data": { "secret": secret },
                }))
                .await?;
            }
            let frame = tokio::select! {
                frame = incoming.recv() => frame,
                () = &mut waiting => continue,
            };
            let Some(frame) = frame else { return Ok(()) };
            let (op, msg) = frame?;
            match op {
                FRAME => {
                    if msg.get("cmd").and_then(Value::as_str) == Some("SUBSCRIBE")
                        && msg.get("evt").and_then(Value::as_str) == Some("ACTIVITY_JOIN")
                    {
                        joins_heard = true;
                    }
                    let (reply, said) = answer(&msg, pid, crate::activity_players::now_ms());
                    if let Some(report) = said {
                        reports.set(conn, report.map(|r| Report { app_id: app.clone(), ..r }));
                    }
                    write_frame(&mut w, FRAME, &reply).await?;
                }
                PING => write_frame(&mut w, PONG, &msg).await?,
                CLOSE => return Ok(()),
                // Something we don't know: as Discord does, goodbye.
                _ => return Ok::<(), std::io::Error>(()),
            }
        }
    };
    let ended = tokio::select! {
        () = reader => Ok(()),
        r = talk => r,
    };
    if let Err(e) = ended
        && e.kind() != std::io::ErrorKind::UnexpectedEof
    {
        tracing::debug!("rpc: {e}");
    }
}

/// One game's connection passed on to Discord's, `discord`, for as long as
/// both stay: everything goes through as it is, both ways, and what the
/// game says of itself is kept as `conn`'s report on the way.
pub async fn relay<G, D>(game: G, discord: D, conn: u64, pid: Option<u32>, reports: Arc<Reports>)
where
    G: AsyncRead + AsyncWrite + Unpin,
    D: AsyncRead + AsyncWrite + Unpin,
{
    struct Gone<'a>(&'a Reports, u64);
    impl Drop for Gone<'_> {
        fn drop(&mut self) {
            self.0.set(self.1, None);
        }
    }
    let _gone = Gone(&reports, conn);
    let (mut game_r, mut game_w) = tokio::io::split(game);
    let (mut discord_r, mut discord_w) = tokio::io::split(discord);
    let up = pass_up(&mut game_r, &mut discord_w, conn, pid, &reports);
    let down = tokio::io::copy(&mut discord_r, &mut game_w);
    let ended = tokio::select! {
        r = up => r,
        r = down => r.map(drop),
    };
    if let Err(e) = ended
        && e.kind() != std::io::ErrorKind::UnexpectedEof
    {
        tracing::debug!("rpc: passing on: {e}");
    }
}

/// What a game says, passed on to Discord as it is, and heard.
async fn pass_up<R, W>(
    game: &mut R,
    discord: &mut W,
    conn: u64,
    pid: Option<u32>,
    reports: &Reports,
) -> std::io::Result<()>
where
    R: AsyncRead + Unpin,
    W: AsyncWrite + Unpin,
{
    loop {
        let (op, frame) = read_raw(game).await?;
        discord.write_all(&frame).await?;
        discord.flush().await?;
        if op == FRAME
            && let Ok(msg) = serde_json::from_slice::<Value>(&frame[8..])
            && msg.get("cmd").and_then(Value::as_str) == Some("SET_ACTIVITY")
        {
            let args = msg.get("args").cloned().unwrap_or(Value::Null);
            reports.set(conn, report_of(&args, pid, crate::activity_players::now_ms()));
        }
    }
}

/// The sockets or pipes this process has taken, never passed on to, as
/// another session of ours isn't Discord.
static OURS: Mutex<Option<HashSet<String>>> = Mutex::new(None);

fn mark_ours(name: &str, ours: bool) {
    let mut set = OURS.lock().unwrap();
    let set = set.get_or_insert_with(HashSet::new);
    if ours {
        set.insert(name.to_owned());
    } else {
        set.remove(name);
    }
}

fn is_ours(name: &str) -> bool {
    OURS.lock().unwrap().as_ref().is_some_and(|s| s.contains(name))
}

#[cfg(any(target_os = "linux", windows))]
/// Whether a Discord, or something answering games as it would, is open.
async fn discord_open() -> bool {
    tokio::task::spawn_blocking(|| {
        crate::activity_games::programs()
            .iter()
            .any(|p| DISCORDS.contains(&p.as_str()))
    })
    .await
    .unwrap_or(true)
}

#[cfg(any(target_os = "linux", windows))]
/// Whether to listen: games are shared, and no Discord is there to, or
/// it's chosen to pass games on to it.
async fn should_listen(hub: &ActivityHub) -> bool {
    hub.wants(Kind::Game) && (hub.with_discord() || !discord_open().await)
}

/// Where Discord's socket goes on Linux, as games look for it.
#[cfg(target_os = "linux")]
fn socket_dir() -> std::path::PathBuf {
    ["XDG_RUNTIME_DIR", "TMPDIR", "TMP", "TEMP"]
        .iter()
        .find_map(|k| std::env::var_os(k).filter(|v| !v.is_empty()))
        .map(Into::into)
        .unwrap_or_else(|| "/tmp".into())
}

/// Where Discords in sandboxes keep their sockets, under the runtime
/// directory, beside the runtime directory itself.
#[cfg(target_os = "linux")]
const SANDBOXED: [&str; 5] = [
    "app/com.discordapp.Discord",
    "app/com.discordapp.DiscordCanary",
    "app/dev.vencord.Vesktop",
    "app/io.github.equicord.equibop",
    "snap.discord",
];

/// A Discord answering on a socket that isn't ours: the runtime
/// directory's first, then those of Discords in sandboxes.
#[cfg(target_os = "linux")]
pub async fn find_discord(dir: &std::path::Path) -> Option<tokio::net::UnixStream> {
    let dirs = std::iter::once(dir.to_path_buf()).chain(SANDBOXED.iter().map(|s| dir.join(s)));
    for d in dirs {
        for n in 0..10 {
            let path = d.join(format!("discord-ipc-{n}"));
            // Ours, even through a link, is never passed on to.
            let real = std::fs::canonicalize(&path).unwrap_or_else(|_| path.clone());
            if is_ours(&path.to_string_lossy()) || is_ours(&real.to_string_lossy()) {
                continue;
            }
            if let Ok(stream) = tokio::net::UnixStream::connect(&path).await {
                return Some(stream);
            }
        }
    }
    None
}

/// The first of Discord's sockets in `dir` no one's answering on, taken;
/// one left behind by a program that's gone is cleared first.
#[cfg(target_os = "linux")]
pub async fn bind_in(dir: &std::path::Path) -> Option<(tokio::net::UnixListener, std::path::PathBuf)> {
    use std::os::unix::fs::FileTypeExt;
    for n in 0..10 {
        let path = dir.join(format!("discord-ipc-{n}"));
        if let Ok(meta) = std::fs::symlink_metadata(&path) {
            if !meta.file_type().is_socket() || tokio::net::UnixStream::connect(&path).await.is_ok() {
                continue;
            }
            let _ = std::fs::remove_file(&path);
        }
        if let Ok(listener) = tokio::net::UnixListener::bind(&path) {
            mark_ours(&path.to_string_lossy(), true);
            if let Ok(real) = std::fs::canonicalize(&path) {
                mark_ours(&real.to_string_lossy(), true);
            }
            return Some((listener, path));
        }
    }
    None
}

/// Answers games on `listener` until dropped, or passes them on to a
/// Discord found in `dir` when `pass_on`.
#[cfg(target_os = "linux")]
pub async fn accept(
    listener: tokio::net::UnixListener,
    reports: Arc<Reports>,
    dir: std::path::PathBuf,
    pass_on: impl Fn() -> bool,
) {
    let mut games = JoinSet::new();
    let mut conn = 0u64;
    loop {
        tokio::select! {
            got = listener.accept() => match got {
                Ok((stream, _)) => {
                    conn += 1;
                    // The sending process as the system knows it: a game
                    // under Wine says a Windows number of its own.
                    let pid = stream.peer_cred().ok().and_then(|c| c.pid()).and_then(|p| u32::try_from(p).ok());
                    let discord = if pass_on() { find_discord(&dir).await } else { None };
                    match discord {
                        Some(discord) => {
                            tracing::debug!("rpc: passing a game on to Discord");
                            games.spawn(relay(stream, discord, conn, pid, reports.clone()));
                        }
                        None => {
                            games.spawn(serve(stream, conn, pid, reports.clone()));
                        }
                    }
                }
                Err(e) => {
                    tracing::debug!("rpc: {e}");
                    tokio::time::sleep(Duration::from_secs(1)).await;
                }
            },
            Some(_) = games.join_next(), if !games.is_empty() => {}
        }
    }
}

/// Listens on Linux while it should, the socket removed when it stops.
#[cfg(target_os = "linux")]
async fn listen_once(hub: &ActivityHub, reports: Arc<Reports>, until: impl Future<Output = ()>) {
    let dir = socket_dir();
    let Some((listener, path)) = bind_in(&dir).await else {
        tracing::debug!("rpc: every socket's taken");
        return until.await;
    };
    tracing::debug!("rpc: listening on {}", path.display());
    tokio::select! {
        _ = accept(listener, reports, dir, || hub.with_discord()) => {}
        _ = until => {}
    }
    let _ = std::fs::remove_file(&path);
    let real = std::fs::canonicalize(&path).unwrap_or_else(|_| path.clone());
    mark_ours(&path.to_string_lossy(), false);
    mark_ours(&real.to_string_lossy(), false);
}

/// The first of Discord's pipes no one has, made.
#[cfg(windows)]
fn pipe() -> Option<(tokio::net::windows::named_pipe::NamedPipeServer, String)> {
    use tokio::net::windows::named_pipe::ServerOptions;
    (0..10).find_map(|n| {
        let name = format!(r"\\.\pipe\discord-ipc-{n}");
        let server = ServerOptions::new().first_pipe_instance(true).create(&name).ok()?;
        mark_ours(&name, true);
        Some((server, name))
    })
}

/// A Discord answering on a pipe that isn't ours.
#[cfg(windows)]
fn find_discord() -> Option<tokio::net::windows::named_pipe::NamedPipeClient> {
    use tokio::net::windows::named_pipe::ClientOptions;
    (0..10).find_map(|n| {
        let name = format!(r"\\.\pipe\discord-ipc-{n}");
        if is_ours(&name) {
            return None;
        }
        ClientOptions::new().open(&name).ok()
    })
}

/// Listens on Windows while it should; the pipe goes when its last
/// instance does.
#[cfg(windows)]
async fn listen_once(hub: &ActivityHub, reports: Arc<Reports>, until: impl Future<Output = ()>) {
    use tokio::net::windows::named_pipe::ServerOptions;
    let Some((mut server, name)) = pipe() else {
        tracing::debug!("rpc: every pipe's taken");
        return until.await;
    };
    let accept = async {
        let mut games = JoinSet::new();
        let mut conn = 0u64;
        loop {
            tokio::select! {
                got = server.connect() => {
                    if let Err(e) = got {
                        tracing::debug!("rpc: {e}");
                        tokio::time::sleep(Duration::from_secs(1)).await;
                        continue;
                    }
                    let Ok(next) = ServerOptions::new().create(&name) else { return };
                    conn += 1;
                    // The game says which process it is.
                    let game = std::mem::replace(&mut server, next);
                    match if hub.with_discord() { find_discord() } else { None } {
                        Some(discord) => {
                            tracing::debug!("rpc: passing a game on to Discord");
                            games.spawn(relay(game, discord, conn, None, reports.clone()));
                        }
                        None => {
                            games.spawn(serve(game, conn, None, reports.clone()));
                        }
                    }
                }
                Some(_) = games.join_next(), if !games.is_empty() => {}
            }
        }
    };
    tokio::select! {
        _ = accept => {}
        _ = until => {}
    }
    mark_ours(&name, false);
}

/// Answers games that talk to Discord while games are shared and no
/// Discord is open (or passes them on to it, if chosen), for as long as
/// the session lasts.
#[cfg(any(target_os = "linux", windows))]
pub async fn listen(hub: Arc<ActivityHub>, reports: Arc<Reports>) {
    loop {
        if !should_listen(&hub).await {
            reports.clear();
            tokio::time::sleep(EVERY).await;
            continue;
        }
        let until = async {
            loop {
                tokio::time::sleep(EVERY).await;
                if !should_listen(&hub).await {
                    return;
                }
            }
        };
        reports.listening.store(true, std::sync::atomic::Ordering::SeqCst);
        listen_once(&hub, reports.clone(), until).await;
        reports.listening.store(false, std::sync::atomic::Ordering::SeqCst);
        reports.clear();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_what_a_game_says() {
        let args = json!({
            "pid": 4242,
            "activity": {
                "details": "Competitive", "state": " In a group ",
                "timestamps": { "start": 1_700_000_000 },
                "assets": { "large_image": "map_dust", "small_image": "https://cdn.example/rank.png" }
            }
        });
        let r = report_of(&args, None, 99).unwrap();
        assert_eq!(r.pid, Some(4242));
        assert_eq!(r.details.as_deref(), Some("Competitive"));
        assert_eq!(r.state.as_deref(), Some("In a group"));
        // Seconds are taken as such.
        assert_eq!(r.start, Some(1_700_000_000_000));
        // A key of Discord's means nothing, so the next picture's used.
        assert_eq!(r.image.as_deref(), Some("https://cdn.example/rank.png"));
        assert_eq!(r.at, 99);
        // The system's word wins over the game's.
        assert_eq!(report_of(&args, Some(7), 0).unwrap().pid, Some(7));
        // Stopped, or listening.
        assert_eq!(report_of(&json!({ "pid": 1, "activity": null }), None, 0), None);
        assert_eq!(
            report_of(&json!({ "activity": { "type": 2, "details": "x" } }), None, 0),
            None
        );
    }

    #[test]
    fn finds_pictures_on_the_web_only() {
        assert_eq!(
            image_of("https://a.example/b.png").as_deref(),
            Some("https://a.example/b.png")
        );
        assert_eq!(
            image_of("mp:external/AbCd/https/a.example/b.png").as_deref(),
            Some("https://a.example/b.png")
        );
        assert_eq!(image_of("logo"), None);
        assert_eq!(image_of("http://a.example/b.png"), None);
        assert_eq!(image_of("mp:external/AbCd/http/a.example/b.png"), None);
    }

    #[tokio::test]
    async fn talks_to_a_game_as_it_expects() {
        let (mut game, ours) = tokio::io::duplex(4096);
        let reports = Arc::new(Reports::default());
        let served = tokio::spawn(serve(ours, 1, Some(42), reports.clone()));

        write_frame(&mut game, HANDSHAKE, &json!({ "v": 1, "client_id": "123" }))
            .await
            .unwrap();
        let (op, ready) = read_frame(&mut game).await.unwrap();
        assert_eq!(op, FRAME);
        assert_eq!(ready["evt"], "READY");

        let set = json!({ "cmd": "SET_ACTIVITY", "nonce": "n1",
            "args": { "activity": { "details": "Level 3" } } });
        write_frame(&mut game, FRAME, &set).await.unwrap();
        let (_, reply) = read_frame(&mut game).await.unwrap();
        assert_eq!(reply["nonce"], "n1");
        assert_eq!(reply["data"]["details"], "Level 3");
        let now = reports.newest_first();
        assert_eq!(now.len(), 1);
        assert_eq!(now[0].pid, Some(42));
        assert_eq!(now[0].details.as_deref(), Some("Level 3"));

        write_frame(&mut game, PING, &json!({ "x": 1 })).await.unwrap();
        let (op, pong) = read_frame(&mut game).await.unwrap();
        assert_eq!((op, pong), (PONG, json!({ "x": 1 })));

        let sub = json!({ "cmd": "SUBSCRIBE", "evt": "ACTIVITY_JOIN", "nonce": "n2" });
        write_frame(&mut game, FRAME, &sub).await.unwrap();
        let (_, reply) = read_frame(&mut game).await.unwrap();
        assert_eq!(reply["data"]["evt"], "ACTIVITY_JOIN");
        assert_eq!(reply["evt"], Value::Null);

        // It offers joining: kept, under its application.
        let set = json!({ "cmd": "SET_ACTIVITY", "nonce": "n3",
            "args": { "activity": { "details": "Level 3", "secrets": { "join": "host-secret" } } } });
        write_frame(&mut game, FRAME, &set).await.unwrap();
        read_frame(&mut game).await.unwrap();
        assert_eq!(reports.join_secret("123").as_deref(), Some("host-secret"));
        assert_eq!(reports.join_secret("456"), None);

        // A friend's handed over: passed on as Discord would.
        assert!(reports.hand_join("123", "their-secret".into()));
        let (_, join) = read_frame(&mut game).await.unwrap();
        assert_eq!(join["evt"], "ACTIVITY_JOIN");
        assert_eq!(join["data"]["secret"], "their-secret");
        // Not for a game that isn't here.
        assert!(!reports.hand_join("456", "x".into()));

        // Gone, and forgotten.
        drop(game);
        served.await.unwrap();
        assert!(reports.newest_first().is_empty());
    }

    #[tokio::test]
    #[cfg(target_os = "linux")]
    async fn takes_the_first_free_socket_and_clears_stale_ones() {
        let dir = std::env::temp_dir().join(format!("miscord-rpc-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        // Someone's answering on 0.
        let (_held, zero) = bind_in(&dir).await.unwrap();
        assert!(zero.ends_with("discord-ipc-0"));
        // One gone without clearing up on 1.
        let stale = dir.join("discord-ipc-1");
        drop(std::os::unix::net::UnixListener::bind(&stale).unwrap());
        let (listener, path) = bind_in(&dir).await.unwrap();
        assert_eq!(path, stale);

        let reports = Arc::new(Reports::default());
        let task = tokio::spawn(accept(listener, reports.clone(), dir.clone(), || false));
        let mut game = tokio::net::UnixStream::connect(&path).await.unwrap();
        write_frame(&mut game, HANDSHAKE, &json!({ "v": 1, "client_id": "1" }))
            .await
            .unwrap();
        read_frame(&mut game).await.unwrap();
        let set = json!({ "cmd": "SET_ACTIVITY", "nonce": "a", "args": { "activity": { "state": "Menu" } } });
        write_frame(&mut game, FRAME, &set).await.unwrap();
        read_frame(&mut game).await.unwrap();
        // The system says which process it was: this one.
        assert_eq!(reports.newest_first()[0].pid, Some(std::process::id()));
        task.abort();
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn passes_a_game_on_to_discord_as_it_is() {
        let (mut game, game_side) = tokio::io::duplex(4096);
        let (discord_side, mut discord) = tokio::io::duplex(4096);
        let reports = Arc::new(Reports::default());
        let task = tokio::spawn(relay(game_side, discord_side, 1, Some(9), reports.clone()));

        // Keys out of order, spaces and all: Discord gets the very bytes.
        let hello = br#"{"v":1, "client_id":"123"}"#;
        let mut frame = HANDSHAKE.to_le_bytes().to_vec();
        frame.extend_from_slice(&(hello.len() as u32).to_le_bytes());
        frame.extend_from_slice(hello);
        game.write_all(&frame).await.unwrap();
        let (op, got) = read_raw(&mut discord).await.unwrap();
        assert_eq!((op, got), (HANDSHAKE, frame));

        // Discord's answer comes back.
        write_frame(&mut discord, FRAME, &json!({ "evt": "READY" }))
            .await
            .unwrap();
        let (_, ready) = read_frame(&mut game).await.unwrap();
        assert_eq!(ready["evt"], "READY");

        // What the game says goes on, and is heard.
        let set =
            json!({ "cmd": "SET_ACTIVITY", "nonce": "n", "args": { "pid": 5, "activity": { "state": "Lobby" } } });
        write_frame(&mut game, FRAME, &set).await.unwrap();
        let (_, passed) = read_frame(&mut discord).await.unwrap();
        assert_eq!(passed, set);
        let heard = reports.newest_first();
        assert_eq!(heard[0].state.as_deref(), Some("Lobby"));
        assert_eq!(heard[0].pid, Some(9), "the system's word");

        // Discord gone: so is the game's connection, and what it said.
        drop(discord);
        task.await.unwrap();
        assert!(reports.newest_first().is_empty());
        let mut rest = Vec::new();
        assert_eq!(game.read_to_end(&mut rest).await.unwrap(), 0);
    }

    #[tokio::test]
    #[cfg(target_os = "linux")]
    async fn finds_discord_beside_us_and_never_ourselves() {
        let dir = std::env::temp_dir().join(format!("miscord-relay-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(dir.join("app/com.discordapp.Discord")).unwrap();
        // Ours on 0; nothing else yet.
        let (listener, ours) = bind_in(&dir).await.unwrap();
        assert!(find_discord(&dir).await.is_none(), "ours isn't Discord");

        // Discord, in its sandbox.
        let discord = tokio::net::UnixListener::bind(dir.join("app/com.discordapp.Discord/discord-ipc-0")).unwrap();
        let reports = Arc::new(Reports::default());
        let task = tokio::spawn(accept(listener, reports.clone(), dir.clone(), || true));
        let mut game = tokio::net::UnixStream::connect(&ours).await.unwrap();
        write_frame(&mut game, HANDSHAKE, &json!({ "v": 1, "client_id": "7" }))
            .await
            .unwrap();
        let (mut theirs, _) = discord.accept().await.unwrap();
        let (op, hello) = read_frame(&mut theirs).await.unwrap();
        assert_eq!((op, hello["client_id"].as_str()), (HANDSHAKE, Some("7")));
        write_frame(&mut theirs, FRAME, &json!({ "evt": "READY", "from": "discord" }))
            .await
            .unwrap();
        let (_, ready) = read_frame(&mut game).await.unwrap();
        assert_eq!(ready["from"], "discord");

        task.abort();
        mark_ours(&ours.to_string_lossy(), false);
        let _ = std::fs::remove_dir_all(&dir);
    }
}
