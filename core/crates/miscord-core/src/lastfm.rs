//! Last.fm's API (2.0), as scrobbling needs it: signing calls with the
//! app's secret, a session approved in the browser, now playing, scrobbles,
//! and what Last.fm says is playing now. Servers that speak the same API
//! (Libre.fm, GNU FM) work alike, with their own address.
//!
//! Every app needs its own API key and secret from Last.fm, so they're the
//! user's own, made at last.fm/api, and sealed in the account with the
//! session (see [`crate::scrobble`]).

use matrix_sdk::reqwest::{self, Url};
use md5::{Digest, Md5};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use tracing::debug;

use crate::scrobble::Play;

/// Last.fm's own API.
pub const API: &str = "https://ws.audioscrobbler.com/2.0";
/// Where Last.fm asks someone to let an app in.
const AUTH_PAGE: &str = "https://www.last.fm/api/auth/";
/// The most scrobbles sent at once.
pub const BATCH: usize = 50;
/// The picture Last.fm gives a track it has none for: a grey star.
const NO_PICTURE: &str = "2a96cbd8b46e442fc41c2b86b821562f";

/// A Last.fm account, or one on a server speaking its API.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct LastFm {
    /// The app's key and secret, as made at last.fm/api.
    pub key: String,
    pub secret: String,
    /// The session key, which doesn't run out.
    pub session: String,
    /// Who approved it.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub user: Option<String>,
    /// The API's root, when it isn't Last.fm's own.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub url: Option<String>,
}

impl LastFm {
    pub fn root(&self) -> &str {
        self.url.as_deref().unwrap_or(API)
    }
}

/// Where someone lets an app in on the server whose API is at `root`:
/// Last.fm's own page, or `/api/auth/` on another's site, as GNU FM has it.
pub fn auth_page(root: &str, key: &str, token: &str) -> String {
    let page = if root == API {
        AUTH_PAGE.to_owned()
    } else {
        match Url::parse(root) {
            Ok(u) => format!("{}/api/auth/", u.origin().ascii_serialization()),
            Err(_) => AUTH_PAGE.to_owned(),
        }
    };
    let mut url = Url::parse(&page).expect("an auth page");
    url.query_pairs_mut()
        .append_pair("api_key", key)
        .append_pair("token", token);
    url.into()
}

/// A call's signature: its parameters but `format` and `callback`, sorted,
/// each name then value, then the secret, MD5'd.
pub fn sign(params: &[(String, String)], secret: &str) -> String {
    let mut sorted: Vec<&(String, String)> = params
        .iter()
        .filter(|(k, _)| k != "format" && k != "callback")
        .collect();
    sorted.sort_by(|a, b| a.0.cmp(&b.0));
    let mut hash = Md5::new();
    for (k, v) in sorted {
        hash.update(k.as_bytes());
        hash.update(v.as_bytes());
    }
    hash.update(secret.as_bytes());
    hash.finalize().iter().map(|b| format!("{b:02x}")).collect()
}

/// Why a call didn't go.
#[derive(Debug)]
pub enum Failed {
    /// Didn't reach it, or it was busy: try later.
    Later(String),
    /// Last.fm's error, by its number, and what it said.
    Said(i64, String),
}

impl Failed {
    /// The key, secret or session is no good.
    pub fn rejected(&self) -> bool {
        // Bad session, bad key, bad signature (the secret), key suspended.
        matches!(self, Self::Said(9 | 10 | 13 | 26, _))
    }

    /// Worth trying again later.
    pub fn later(&self) -> bool {
        // Offline, unavailable, rate limited, and the like.
        matches!(self, Self::Later(_) | Self::Said(8 | 11 | 16 | 29, _))
    }

    pub fn message(&self) -> String {
        match self {
            Self::Later(m) | Self::Said(_, m) => m.clone(),
        }
    }
}

/// `method` on the API at `root`, with `params` (and `api_key`), signed
/// with `secret` when given, sent as a POST when `post`.
pub async fn call(
    http: &reqwest::Client,
    root: &str,
    method: &str,
    key: &str,
    mut params: Vec<(String, String)>,
    secret: Option<&str>,
    post: bool,
) -> Result<Value, Failed> {
    params.push(("method".into(), method.into()));
    params.push(("api_key".into(), key.into()));
    if let Some(secret) = secret {
        let sig = sign(&params, secret);
        params.push(("api_sig".into(), sig));
    }
    params.push(("format".into(), "json".into()));
    let mut form = Url::parse("x:").expect("a scratch url");
    form.query_pairs_mut().extend_pairs(&params);
    let form = form.query().unwrap_or_default().to_owned();
    let url = format!("{root}/");
    let request = if post {
        http.post(url)
            .header("Content-Type", "application/x-www-form-urlencoded")
            .body(form)
    } else {
        http.get(format!("{url}?{form}"))
    };
    let response = request.send().await.map_err(|e| Failed::Later(e.to_string()))?;
    let status = response.status();
    let body = response.bytes().await.map_err(|e| Failed::Later(e.to_string()))?;
    let body: Value = serde_json::from_slice(&body).unwrap_or_default();
    if let Some(code) = body["error"].as_i64() {
        let message = body["message"].as_str().unwrap_or_default().to_owned();
        debug!("lastfm: {method}: {code} {message}");
        return Err(Failed::Said(code, message));
    }
    if !status.is_success() {
        return Err(Failed::Later(format!("{status}")));
    }
    Ok(body)
}

/// A token to be approved, from `auth.getToken`.
pub async fn token(http: &reqwest::Client, root: &str, key: &str, secret: &str) -> Result<String, Failed> {
    let body = call(http, root, "auth.getToken", key, vec![], Some(secret), false).await?;
    body["token"]
        .as_str()
        .map(str::to_owned)
        .ok_or_else(|| Failed::Later("no token in the answer".into()))
}

/// The session (its key, and who), once `token` is approved; `Ok(None)`
/// while it isn't yet.
pub async fn session(
    http: &reqwest::Client,
    root: &str,
    key: &str,
    secret: &str,
    token: &str,
) -> Result<Option<(String, String)>, Failed> {
    let params = vec![("token".into(), token.into())];
    match call(http, root, "auth.getSession", key, params, Some(secret), false).await {
        Ok(body) => {
            let s = &body["session"];
            match (s["key"].as_str(), s["name"].as_str()) {
                (Some(k), Some(n)) => Ok(Some((k.to_owned(), n.to_owned()))),
                _ => Err(Failed::Later("no session in the answer".into())),
            }
        }
        // Not approved yet.
        Err(Failed::Said(14, _)) => Ok(None),
        Err(e) => Err(e),
    }
}

fn track_params(play: &Play, index: Option<usize>) -> Vec<(String, String)> {
    let name = |n: &str| match index {
        Some(i) => format!("{n}[{i}]"),
        None => n.to_owned(),
    };
    let mut p = vec![
        (name("artist"), play.artist.clone()),
        (name("track"), play.track.clone()),
    ];
    if let Some(album) = &play.album {
        p.push((name("album"), album.clone()));
    }
    if let Some(d) = play.duration_ms {
        p.push((name("duration"), (d / 1000).to_string()));
    }
    if index.is_some() {
        p.push((name("timestamp"), play.listened_at.to_string()));
    }
    p
}

/// Says `play` has started.
pub async fn now_playing(http: &reqwest::Client, lf: &LastFm, play: &Play) -> Result<(), Failed> {
    let mut params = track_params(play, None);
    params.push(("sk".into(), lf.session.clone()));
    call(
        http,
        lf.root(),
        "track.updateNowPlaying",
        &lf.key,
        params,
        Some(&lf.secret),
        true,
    )
    .await
    .map(drop)
}

/// Scrobbles `plays` (no more than [`BATCH`]); those it ignores are as
/// good as taken, as they'd be ignored again.
pub async fn scrobble(http: &reqwest::Client, lf: &LastFm, plays: &[Play]) -> Result<(), Failed> {
    let mut params: Vec<(String, String)> = plays
        .iter()
        .enumerate()
        .flat_map(|(i, p)| track_params(p, Some(i)))
        .collect();
    params.push(("sk".into(), lf.session.clone()));
    let body = call(
        http,
        lf.root(),
        "track.scrobble",
        &lf.key,
        params,
        Some(&lf.secret),
        true,
    )
    .await?;
    let ignored = &body["scrobbles"]["@attr"]["ignored"];
    if ignored.as_u64().or_else(|| ignored.as_str()?.parse().ok()).unwrap_or(0) > 0 {
        debug!("lastfm: some scrobbles ignored: {body}");
    }
    Ok(())
}

/// A track someone's scrobbler says is playing now.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Heard {
    pub track: String,
    pub artist: String,
    pub album: Option<String>,
    /// The player, when it's said.
    pub player: Option<String>,
    pub duration_ms: Option<u64>,
    /// A picture of it on the web.
    pub picture: Option<String>,
}

/// What Last.fm's recent tracks say is playing now: the first track, if
/// it's marked so.
pub fn now_playing_in(body: &Value) -> Option<Heard> {
    let tracks = &body["recenttracks"]["track"];
    // One track comes as itself, more as a list.
    let first = match tracks {
        Value::Array(list) => list.first()?,
        t @ Value::Object(_) => t,
        _ => return None,
    };
    if first["@attr"]["nowplaying"].as_str() != Some("true") {
        return None;
    }
    let text = |v: &Value| {
        v.as_str()
            .or_else(|| v["#text"].as_str())
            .or_else(|| v["name"].as_str())
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    };
    let picture = first["image"].as_array().and_then(|images| {
        ["extralarge", "large", "medium"].iter().find_map(|size| {
            images
                .iter()
                .find(|i| i["size"].as_str() == Some(size))
                .and_then(|i| i["#text"].as_str())
                .filter(|u| u.starts_with("https://") && !u.contains(NO_PICTURE))
                .map(str::to_owned)
        })
    });
    Some(Heard {
        track: text(&first["name"])?,
        artist: text(&first["artist"])?,
        album: text(&first["album"]),
        player: None,
        duration_ms: None,
        picture,
    })
}

/// What Last.fm says `lf`'s user is playing now.
pub async fn playing_now(http: &reqwest::Client, lf: &LastFm) -> Result<Option<Heard>, Failed> {
    let Some(user) = &lf.user else { return Ok(None) };
    let params = vec![
        ("user".into(), user.clone()),
        ("limit".into(), "1".into()),
        ("extended".into(), "0".into()),
    ];
    let body = call(http, lf.root(), "user.getRecentTracks", &lf.key, params, None, false).await?;
    Ok(now_playing_in(&body))
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn signs_as_last_fm_does() {
        let params = vec![
            ("method".to_owned(), "auth.getSession".to_owned()),
            ("api_key".to_owned(), "xxxxxxxxxx".to_owned()),
            ("token".to_owned(), "yyyyyy".to_owned()),
            ("format".to_owned(), "json".to_owned()),
        ];
        // md5("api_keyxxxxxxxxxxmethodauth.getSessiontokenyyyyyyilovecher")
        assert_eq!(sign(&params, "ilovecher"), "b87d61da3cda91a8b6746c4aef55d6f8");
    }

    #[test]
    fn auth_pages_are_the_servers_own() {
        let lastfm = auth_page(API, "k", "t");
        assert_eq!(lastfm, "https://www.last.fm/api/auth/?api_key=k&token=t");
        assert_eq!(
            auth_page("https://libre.fm/2.0", "k", "t a"),
            "https://libre.fm/api/auth/?api_key=k&token=t+a"
        );
    }

    #[test]
    fn reads_what_is_playing_now() {
        let body = json!({"recenttracks": {"track": [
            {
                "artist": {"#text": "Artist", "mbid": ""},
                "name": "Song",
                "album": {"#text": ""},
                "image": [
                    {"size": "small", "#text": "https://lastfm.freetls.fastly.net/i/u/34s/abc.png"},
                    {"size": "extralarge", "#text": "https://lastfm.freetls.fastly.net/i/u/300x300/abc.png"}
                ],
                "@attr": {"nowplaying": "true"}
            },
            {"artist": {"#text": "Old"}, "name": "Before", "date": {"uts": "1"}}
        ]}});
        let heard = now_playing_in(&body).unwrap();
        assert_eq!((heard.track.as_str(), heard.artist.as_str()), ("Song", "Artist"));
        assert_eq!(heard.album, None);
        assert_eq!(
            heard.picture.as_deref(),
            Some("https://lastfm.freetls.fastly.net/i/u/300x300/abc.png")
        );

        // One track, not playing: nothing.
        let done = json!({"recenttracks": {"track": {"artist": {"#text": "A"}, "name": "B"}}});
        assert_eq!(now_playing_in(&done), None);

        // The grey star isn't a picture.
        let star = json!({"recenttracks": {"track": {
            "artist": {"#text": "A"}, "name": "B", "@attr": {"nowplaying": "true"},
            "image": [{"size": "extralarge", "#text": format!("https://x/{NO_PICTURE}.png")}]
        }}});
        assert_eq!(now_playing_in(&star).unwrap().picture, None);
    }

    #[test]
    fn scrobbles_are_numbered() {
        let play = Play {
            track: "T".into(),
            artist: "A".into(),
            album: None,
            player: None,
            duration_ms: Some(200_500),
            listened_at: 7,
        };
        let p = track_params(&play, Some(3));
        assert!(p.contains(&("track[3]".into(), "T".into())));
        assert!(p.contains(&("duration[3]".into(), "200".into())));
        assert!(p.contains(&("timestamp[3]".into(), "7".into())));
        assert!(!track_params(&play, None).iter().any(|(k, _)| k == "timestamp"));
    }

    #[test]
    fn errors_are_sorted() {
        assert!(Failed::Said(9, String::new()).rejected());
        assert!(Failed::Said(29, String::new()).later());
        assert!(!Failed::Said(6, String::new()).later());
    }
}
