//! The Live mark: whether OBS on this computer is streaming, asked of its
//! own WebSocket server (obs-websocket 5, built into OBS since 28), which
//! its user turns on in Tools → WebSocket Server Settings.
//!
//! Only `127.0.0.1` is asked, at [`PORT`] unless another is set, and only
//! while the mark is chosen. The server's password, if it has one, is kept
//! on this device alone ([`PASSWORD_FILE`]), never in the account: it's
//! this computer's OBS's. No Twitch or YouTube key is needed, as OBS knows
//! whether it's live.

use std::path::Path;
use std::sync::Arc;
use std::time::Duration;

use base64::Engine;
use futures_util::{SinkExt, StreamExt};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use tokio_tungstenite::tungstenite::Message;
use tokio_tungstenite::tungstenite::protocol::frame::coding::CloseCode;

use crate::activity::{Activity, ActivityHub, Kind, Seen, now_ms};

/// OBS's WebSocket server's usual port.
pub const PORT: u16 = 4455;
/// Where the server's password is kept, in the data folder.
pub const PASSWORD_FILE: &str = "obs-websocket";
/// obs-websocket's event subscription for outputs, the stream's among them.
const OUTPUTS: u32 = 1 << 6;
/// How long between tries while OBS isn't there.
const RETRY: Duration = Duration::from_secs(15);
/// OBS's close code for a wrong password.
const AUTH_FAILED: u16 = 4009;

/// What the settings show of it.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum ObsState {
    /// The Live mark isn't chosen, so OBS isn't asked.
    #[default]
    Off,
    /// Nothing answers: OBS isn't running, or its server is off.
    NotFound,
    /// Its server has a password and we have none.
    NeedsPassword,
    /// Ours was refused.
    WrongPassword,
    /// Talking to it; whether it's streaming.
    Connected { live: bool },
}

/// The password kept in `data_dir`, if any.
pub fn password(data_dir: &Path) -> Option<String> {
    std::fs::read_to_string(data_dir.join(PASSWORD_FILE))
        .ok()
        .map(|p| p.trim_end_matches(['\r', '\n']).to_owned())
        .filter(|p| !p.is_empty())
}

/// Keeps `password` in `data_dir` (readable by us alone), or with None
/// forgets it.
pub fn set_password(data_dir: &Path, password: Option<&str>) -> std::io::Result<()> {
    let path = data_dir.join(PASSWORD_FILE);
    match password.filter(|p| !p.is_empty()) {
        None => match std::fs::remove_file(&path) {
            Err(e) if e.kind() != std::io::ErrorKind::NotFound => Err(e),
            _ => Ok(()),
        },
        Some(p) => {
            std::fs::create_dir_all(data_dir)?;
            let mut options = std::fs::OpenOptions::new();
            options.write(true).create(true).truncate(true);
            #[cfg(unix)]
            std::os::unix::fs::OpenOptionsExt::mode(&mut options, 0o600);
            std::io::Write::write_all(&mut options.open(&path)?, p.as_bytes())
        }
    }
}

/// obs-websocket's answer to its challenge: base64(sha256(base64(sha256(
/// password + salt)) + challenge)).
pub fn auth(password: &str, salt: &str, challenge: &str) -> String {
    let b64 = base64::engine::general_purpose::STANDARD;
    let secret = b64.encode(Sha256::digest(format!("{password}{salt}")));
    b64.encode(Sha256::digest(format!("{secret}{challenge}")))
}

/// What we're seeing, live since `since`, as the Live mark: named for
/// OBS, with the stream's link if one's set.
pub fn seen(since: u64, link: Option<String>) -> Seen {
    Seen {
        activity: Activity {
            kind: Kind::Live,
            name: "Live".into(),
            artist: None,
            album: None,
            app: Some("OBS".into()),
            details: None,
            since: Some(since),
            ends: None,
            picture: None,
            link,
            join: None,
        },
        playing: true,
        heard: false,
        art: None,
    }
}

/// Why a session with OBS ended.
enum Ended {
    Unreachable,
    NeedsPassword,
    WrongPassword,
    /// It went away, or the mark was turned off: try again soon.
    Gone,
}

/// Watches OBS while the Live mark is chosen, telling `hub` whether we're
/// streaming; for as long as Miscord runs.
pub async fn watch(hub: Arc<ActivityHub>) {
    loop {
        if !hub.wants(Kind::Live) {
            hub.set_here(Kind::Live, None);
            hub.set_obs_state(ObsState::Off);
            hub.wait_for_change(RETRY).await;
            continue;
        }
        let ended = session(&hub, &hub.data_dir(), PORT).await;
        hub.set_here(Kind::Live, None);
        hub.set_obs_state(match ended {
            Ended::Unreachable | Ended::Gone => ObsState::NotFound,
            Ended::NeedsPassword => ObsState::NeedsPassword,
            Ended::WrongPassword => ObsState::WrongPassword,
        });
        // A changed password or setting tries again at once.
        hub.wait_for_change(RETRY).await;
    }
}

async fn session(hub: &ActivityHub, data_dir: &Path, port: u16) -> Ended {
    let url = format!("ws://127.0.0.1:{port}");
    let Ok(Ok((mut ws, _))) =
        tokio::time::timeout(Duration::from_secs(5), tokio_tungstenite::connect_async(&url)).await
    else {
        return Ended::Unreachable;
    };
    let next = async |ws: &mut tokio_tungstenite::WebSocketStream<_>| -> Result<Value, Ended> {
        loop {
            match ws.next().await {
                Some(Ok(Message::Text(text))) => {
                    if let Ok(v) = serde_json::from_str::<Value>(&text) {
                        return Ok(v);
                    }
                }
                Some(Ok(Message::Close(Some(frame)))) if u16::from(frame.code) == AUTH_FAILED => {
                    return Err(Ended::WrongPassword);
                }
                Some(Ok(Message::Close(_))) | None | Some(Err(_)) => return Err(Ended::Gone),
                Some(Ok(_)) => {}
            }
        }
    };
    // Hello: its challenge, if it has a password.
    let hello = match tokio::time::timeout(Duration::from_secs(5), next(&mut ws)).await {
        Ok(Ok(v)) if v["op"] == 0 => v,
        Ok(Err(e)) => return e,
        _ => return Ended::Gone,
    };
    let mut identify = json!({"rpcVersion": 1, "eventSubscriptions": OUTPUTS});
    if let (Some(challenge), Some(salt)) = (
        hello["d"]["authentication"]["challenge"].as_str(),
        hello["d"]["authentication"]["salt"].as_str(),
    ) {
        let Some(password) = password(data_dir) else {
            let _ = ws.close(Some(close())).await;
            return Ended::NeedsPassword;
        };
        identify["authentication"] = auth(&password, salt, challenge).into();
    }
    if ws.send(text(json!({"op": 1, "d": identify}))).await.is_err() {
        return Ended::Gone;
    }
    match next(&mut ws).await {
        Ok(v) if v["op"] == 2 => {}
        Ok(_) => return Ended::Gone,
        Err(e) => return e,
    }
    let ask = json!({"op": 6, "d": {"requestType": "GetStreamStatus", "requestId": "live"}});
    if ws.send(text(ask)).await.is_err() {
        return Ended::Gone;
    }
    hub.set_obs_state(ObsState::Connected { live: false });
    let mut live_since: Option<u64> = None;
    let show = |hub: &ActivityHub, since: Option<u64>| {
        hub.set_here(Kind::Live, since.map(|s| seen(s, hub.live_link())));
        hub.set_obs_state(ObsState::Connected { live: since.is_some() });
    };
    loop {
        let message = tokio::select! {
            m = next(&mut ws) => m,
            // Turned off meanwhile: stop asking.
            () = hub.wait_for_change(Duration::from_secs(30)) => {
                if !hub.wants(Kind::Live) {
                    let _ = ws.close(Some(close())).await;
                    return Ended::Gone;
                }
                // The link may have changed.
                show(hub, live_since);
                continue;
            }
        };
        let v = match message {
            Ok(v) => v,
            Err(e) => return e,
        };
        let d = &v["d"];
        let active = match v["op"].as_u64() {
            Some(7) if d["requestId"] == "live" => {
                let duration = d["responseData"]["outputDuration"].as_u64().unwrap_or(0);
                d["responseData"]["outputActive"]
                    .as_bool()
                    .map(|on| on.then(|| now_ms().saturating_sub(duration)))
            }
            Some(5) if d["eventType"] == "StreamStateChanged" => d["eventData"]["outputActive"]
                .as_bool()
                .map(|on| on.then(|| live_since.unwrap_or_else(now_ms))),
            _ => None,
        };
        if let Some(since) = active {
            live_since = since;
            show(hub, live_since);
        }
    }
}

fn text(v: Value) -> Message {
    Message::Text(v.to_string().into())
}

fn close() -> tokio_tungstenite::tungstenite::protocol::CloseFrame {
    tokio_tungstenite::tungstenite::protocol::CloseFrame {
        code: CloseCode::Normal,
        reason: "".into(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A stand-in for OBS's server on `port`, with `password`: says hello
    /// with its challenge, checks the answer (closing with 4009 if it's
    /// wrong), answers that it's been streaming for a minute, then says
    /// the stream stopped.
    async fn stand_in(listener: tokio::net::TcpListener, password: &'static str) {
        let (tcp, _) = listener.accept().await.unwrap();
        let mut ws = tokio_tungstenite::accept_async(tcp).await.unwrap();
        let (salt, challenge) = ("c2FsdA==", "Y2hhbGxlbmdl");
        ws.send(text(json!({"op": 0, "d": {"rpcVersion": 1,
            "authentication": {"salt": salt, "challenge": challenge}}})))
            .await
            .unwrap();
        let read = async |ws: &mut tokio_tungstenite::WebSocketStream<_>| loop {
            if let Some(Ok(Message::Text(t))) = ws.next().await {
                return serde_json::from_str::<Value>(&t).unwrap();
            }
        };
        let identify = read(&mut ws).await;
        assert_eq!(identify["op"], 1);
        assert_eq!(identify["d"]["eventSubscriptions"], OUTPUTS);
        if identify["d"]["authentication"] != auth(password, salt, challenge) {
            let frame = tokio_tungstenite::tungstenite::protocol::CloseFrame {
                code: CloseCode::from(AUTH_FAILED),
                reason: "Authentication failed.".into(),
            };
            let _ = ws.close(Some(frame)).await;
            return;
        }
        ws.send(text(json!({"op": 2, "d": {"negotiatedRpcVersion": 1}})))
            .await
            .unwrap();
        let ask = read(&mut ws).await;
        assert_eq!(ask["d"]["requestType"], "GetStreamStatus");
        ws.send(text(
            json!({"op": 7, "d": {"requestType": "GetStreamStatus", "requestId": ask["d"]["requestId"],
            "requestStatus": {"result": true, "code": 100},
            "responseData": {"outputActive": true, "outputDuration": 60_000}}}),
        ))
        .await
        .unwrap();
        tokio::time::sleep(Duration::from_millis(300)).await;
        ws.send(text(
            json!({"op": 5, "d": {"eventType": "StreamStateChanged", "eventIntent": 64,
            "eventData": {"outputActive": false, "outputState": "OBS_WEBSOCKET_OUTPUT_STOPPED"}}}),
        ))
        .await
        .unwrap();
        tokio::time::sleep(Duration::from_millis(300)).await;
        let _ = ws.close(None).await;
    }

    #[tokio::test]
    async fn obs_is_asked_whether_it_streams_and_heard_when_it_stops() {
        let dir = std::env::temp_dir().join(format!("miscord-obs-stand-in-{}", std::process::id()));
        let hub = Arc::new(ActivityHub::new(&dir));
        let listen = async || {
            let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
            let port = listener.local_addr().unwrap().port();
            (listener, port)
        };
        let (listener, port) = listen().await;

        // Without the password, it says so.
        let server = tokio::spawn(stand_in(listener, "hunter2"));
        assert!(matches!(session(&hub, &dir, port).await, Ended::NeedsPassword));
        server.abort();

        // A wrong one is refused.
        set_password(&dir, Some("wrong")).unwrap();
        let (listener, port) = listen().await;
        let server = tokio::spawn(stand_in(listener, "hunter2"));
        assert!(matches!(session(&hub, &dir, port).await, Ended::WrongPassword));
        server.await.unwrap();

        // The right one: live for a minute already, then stopped.
        set_password(&dir, Some("hunter2")).unwrap();
        let (listener, port) = listen().await;
        let server = tokio::spawn(stand_in(listener, "hunter2"));
        let watching = {
            let hub = hub.clone();
            let dir = dir.clone();
            tokio::spawn(async move { session(&hub, &dir, port).await })
        };
        let deadline = tokio::time::Instant::now() + Duration::from_secs(5);
        while hub.obs_state() != (ObsState::Connected { live: true }) {
            assert!(
                tokio::time::Instant::now() < deadline,
                "never live: {:?}",
                hub.obs_state()
            );
            tokio::time::sleep(Duration::from_millis(20)).await;
        }
        let here = hub.here_of(Kind::Live).expect("live here");
        let since = here.activity.since.unwrap();
        assert!(
            now_ms().saturating_sub(since) >= 60_000,
            "since when it started, not when we asked"
        );
        assert_eq!(here.activity.app.as_deref(), Some("OBS"));
        while hub.obs_state() != (ObsState::Connected { live: false }) {
            assert!(tokio::time::Instant::now() < deadline, "never stopped");
            tokio::time::sleep(Duration::from_millis(20)).await;
        }
        assert!(hub.here_of(Kind::Live).is_none());
        assert!(matches!(watching.await.unwrap(), Ended::Gone));
        server.await.unwrap();
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn the_challenge_is_answered_as_obs_websocket_says() {
        // The protocol's formula, worked through separately (Python's
        // hashlib and base64) for these.
        assert_eq!(
            auth(
                "supersecretpassword",
                "lM1GncleQOaCu9lT1yeUZhFYnqhsLLP1G5lAGo3ixaI=",
                "+IxH4CnCiqpX1rM9scsNynZzbOe4KhDeYcTNS3PDaeY="
            ),
            "1Ct943GAT+6YQUUX47Ia/ncufilbe6+oD6lY+5kaCu4="
        );
    }

    #[test]
    fn the_password_stays_on_the_device() {
        let dir = std::env::temp_dir().join(format!("miscord-obs-{}", std::process::id()));
        assert_eq!(password(&dir), None);
        set_password(&dir, Some("hunter2")).unwrap();
        assert_eq!(password(&dir).as_deref(), Some("hunter2"));
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            let mode = std::fs::metadata(dir.join(PASSWORD_FILE)).unwrap().permissions().mode();
            assert_eq!(mode & 0o777, 0o600);
        }
        set_password(&dir, None).unwrap();
        assert_eq!(password(&dir), None);
        set_password(&dir, None).unwrap();
        let _ = std::fs::remove_dir_all(&dir);
    }
}
