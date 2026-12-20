//! Jellyfin: signing in to a Jellyfin server, looking through its
//! libraries, and watching something from it together in a call.
//!
//! Each of us signs in to the server ourselves, with our own name and
//! password there; what's shared in the call is the server and the item,
//! never a token, so everyone streams it with their own sign-in, as their
//! own Jellyfin lets them. It's streamed as it's stored (`static=true`), so
//! every audio track and subtitle in the file comes along and each viewer
//! picks their own.
//!
//! Sign-ins are kept in our account data (`com.miscord.jellyfin`), sealed
//! with the key our private tags are ([`crate::user_tags`]), as a token is
//! a password: every device of ours has them, and the homeserver can't read
//! them.

use std::time::Duration;

use matrix_sdk::Client;
use matrix_sdk::reqwest::{RequestBuilder, Url};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use crate::session::{Error, Result};
use crate::user_tags::{Private, TagKeys};

/// The account data holding our sign-ins, sealed.
pub const EVENT_TYPE: &str = "com.miscord.jellyfin";

/// How long Jellyfin gets to answer.
const TIMEOUT: Duration = Duration::from_secs(20);

/// The most items listed at once.
const PAGE: u32 = 300;

/// One sign-in, as kept.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
struct Login {
    /// The server's address, as it answered at: `https://media.example`,
    /// or with a path where it's served under one.
    url: String,
    /// The server's own id, which stays when its address changes.
    server_id: String,
    server_name: String,
    user_id: String,
    user_name: String,
    token: String,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
struct Saved {
    #[serde(default)]
    servers: Vec<Login>,
}

/// A server we're signed in to.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Server {
    pub server_id: String,
    pub url: String,
    pub name: String,
    /// Who we're signed in as.
    pub user_name: String,
}

/// Something in a server's library: a library itself, a folder, a series
/// or season, or something to watch.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Item {
    pub id: String,
    pub name: String,
    /// Jellyfin's own word for it: `Movie`, `Series`, `Episode`, ...
    pub kind: String,
    /// It holds more items, rather than playing.
    pub folder: bool,
    pub year: Option<u32>,
    /// An episode's series and place in it, as "Show · S1E2".
    pub detail: Option<String>,
    pub overview: Option<String>,
    pub length_ms: Option<u64>,
    /// Its poster, when it has one; Jellyfin hands pictures out without
    /// signing in.
    pub image_url: Option<String>,
}

impl From<&Login> for Server {
    fn from(l: &Login) -> Self {
        Self {
            server_id: l.server_id.clone(),
            url: l.url.clone(),
            name: l.server_name.clone(),
            user_name: l.user_name.clone(),
        }
    }
}

async fn saved(keys: &TagKeys, client: &Client) -> Result<Saved> {
    match keys.open_json(client, EVENT_TYPE).await {
        Private::Nothing => Ok(Saved::default()),
        Private::Locked => Err(Error::Invalid(
            "This device doesn't have the key to your Jellyfin sign-ins yet: open Miscord on another of your \
             devices, or enter your recovery key, and it gets it."
                .into(),
        )),
        Private::Open(v) => Ok(serde_json::from_value(v).unwrap_or_default()),
    }
}

async fn save(keys: &TagKeys, client: &Client, saved: &Saved) -> Result<()> {
    keys.seal_json(client, EVENT_TYPE, &serde_json::to_value(saved)?).await
}

/// The servers we're signed in to; none on a device without the key yet.
pub async fn servers(keys: &TagKeys, client: &Client) -> Vec<Server> {
    saved(keys, client).await.map(|s| s.servers.iter().map(Server::from).collect()).unwrap_or_default()
}

/// `address` as a server's base: https unless it says http, without a
/// trailing slash, and only http(s).
fn base(address: &str) -> Result<Url> {
    let address = address.trim();
    let with_scheme = if address.contains("://") { address.to_owned() } else { format!("https://{address}") };
    let mut url = Url::parse(&with_scheme).map_err(|_| Error::Invalid("That isn't a server's address.".into()))?;
    if !matches!(url.scheme(), "http" | "https") || url.host_str().is_none() {
        return Err(Error::Invalid("A Jellyfin server's address starts with https:// or http://.".into()));
    }
    url.set_query(None);
    url.set_fragment(None);
    let path = url.path().trim_end_matches('/').to_owned();
    url.set_path(&path);
    Ok(url)
}

/// `path` under the server at `base`.
fn at(base: &str, path: &str) -> String {
    format!("{}{path}", base.trim_end_matches('/'))
}

/// Jellyfin's header saying who's asking: this app on this device, and
/// with `token`, as whom.
fn authorization(client: &Client, token: Option<&str>) -> String {
    let device = client.device_id().map(|d| d.to_string()).unwrap_or_else(|| "miscord".into());
    let quote = |s: &str| s.replace('"', "");
    let mut header = format!(
        "MediaBrowser Client=\"Miscord\", Device=\"Miscord\", DeviceId=\"{}\", Version=\"{}\"",
        quote(&device),
        env!("CARGO_PKG_VERSION")
    );
    if let Some(token) = token {
        header.push_str(&format!(", Token=\"{}\"", quote(token)));
    }
    header
}

async fn answer(request: RequestBuilder, what: &str) -> Result<Value> {
    let failed = |e: matrix_sdk::reqwest::Error| Error::Invalid(format!("Couldn't reach Jellyfin {what}: {e}"));
    let response = request.timeout(TIMEOUT).send().await.map_err(failed)?;
    let status = response.status();
    if status == 401 || status == 403 {
        return Err(Error::Invalid(format!("Jellyfin said no {what}: check the name and password.")));
    }
    let body = response.error_for_status().map_err(failed)?.bytes().await.map_err(failed)?;
    serde_json::from_slice(&body).map_err(|_| Error::Invalid(format!("Jellyfin's answer {what} made no sense.")))
}

/// Signs in to the Jellyfin server at `address` as `name`, and keeps the
/// sign-in; a sign-in kept for the same server is replaced.
pub async fn sign_in(keys: &TagKeys, client: &Client, address: &str, name: &str, password: &str) -> Result<Server> {
    let mut all = saved(keys, client).await?;
    let base = base(address)?;
    let http = crate::net::http();
    let info = answer(http.get(at(base.as_str(), "/System/Info/Public")), "about the server").await?;
    let server_id = info["Id"]
        .as_str()
        .filter(|s| !s.is_empty())
        .ok_or_else(|| Error::Invalid("That doesn't look like a Jellyfin server: it didn't say which it is.".into()))?;
    let auth = answer(
        http.post(at(base.as_str(), "/Users/AuthenticateByName"))
            .header("Authorization", authorization(client, None))
            .header("Content-Type", "application/json")
            .body(json!({ "Username": name.trim(), "Pw": password }).to_string()),
        "signing in",
    )
    .await?;
    let (Some(token), Some(user_id)) = (auth["AccessToken"].as_str(), auth["User"]["Id"].as_str()) else {
        return Err(Error::Invalid("Jellyfin didn't sign us in.".into()));
    };
    let login = Login {
        url: base.as_str().trim_end_matches('/').to_owned(),
        server_id: server_id.to_owned(),
        server_name: info["ServerName"].as_str().unwrap_or("Jellyfin").to_owned(),
        user_id: user_id.to_owned(),
        user_name: auth["User"]["Name"].as_str().unwrap_or(name.trim()).to_owned(),
        token: token.to_owned(),
    };
    all.servers.retain(|l| l.server_id != login.server_id);
    all.servers.push(login.clone());
    save(keys, client, &all).await?;
    Ok(Server::from(&login))
}

/// Signs out of the server `server_id`, telling it so as well as we can.
pub async fn sign_out(keys: &TagKeys, client: &Client, server_id: &str) -> Result<()> {
    let mut all = saved(keys, client).await?;
    if let Some(login) = all.servers.iter().find(|l| l.server_id == server_id) {
        let _ = crate::net::http()
            .post(at(&login.url, "/Sessions/Logout"))
            .header("Authorization", authorization(client, Some(&login.token)))
            .timeout(TIMEOUT)
            .send()
            .await;
    }
    all.servers.retain(|l| l.server_id != server_id);
    save(keys, client, &all).await
}

async fn login(keys: &TagKeys, client: &Client, server_id: &str) -> Result<Login> {
    saved(keys, client).await?.servers.into_iter().find(|l| l.server_id == server_id).ok_or_else(|| {
        Error::Invalid("You're not signed in to that Jellyfin server: sign in from Watch together first.".into())
    })
}

/// What's in `parent` (a library or folder), or the server's libraries
/// with none; with `search`, what matches it anywhere in the server.
pub async fn items(
    keys: &TagKeys,
    client: &Client,
    server_id: &str,
    parent: Option<&str>,
    search: Option<&str>,
) -> Result<Vec<Item>> {
    let login = login(keys, client, server_id).await?;
    let search = search.map(str::trim).filter(|s| !s.is_empty());
    let mut query: Vec<(&str, String)> = vec![
        ("Fields", "Overview,ProductionYear".into()),
        ("Limit", PAGE.to_string()),
        ("EnableTotalRecordCount", "false".into()),
    ];
    let path = match (parent, search) {
        (_, Some(term)) => {
            query.push(("SearchTerm", term.to_owned()));
            query.push(("Recursive", "true".into()));
            query.push(("IncludeItemTypes", "Movie,Series,Episode,Video,MusicVideo".into()));
            format!("/Users/{}/Items", login.user_id)
        }
        (Some(parent), None) => {
            check_id(parent)?;
            query.push(("ParentId", parent.to_owned()));
            query.push(("SortBy", "SortName".into()));
            format!("/Users/{}/Items", login.user_id)
        }
        (None, None) => format!("/Users/{}/Views", login.user_id),
    };
    let mut url = Url::parse(&at(&login.url, &path))
        .map_err(|_| Error::Invalid("That Jellyfin server's address is broken.".into()))?;
    url.query_pairs_mut().extend_pairs(&query);
    let list = answer(
        crate::net::http()
            .get(url)
            .header("Authorization", authorization(client, Some(&login.token))),
        "about its library",
    )
    .await?;
    Ok(list["Items"].as_array().into_iter().flatten().filter_map(|v| item(&login.url, v)).collect())
}

/// An item as Jellyfin describes it.
fn item(base: &str, v: &Value) -> Option<Item> {
    let id = v["Id"].as_str()?.to_owned();
    check_id(&id).ok()?;
    let kind = v["Type"].as_str().unwrap_or_default().to_owned();
    // Books, music and photos aren't for watching together.
    if matches!(kind.as_str(), "Audio" | "MusicAlbum" | "MusicArtist" | "Book" | "Photo" | "PhotoAlbum" | "Playlist") {
        return None;
    }
    let detail = (kind == "Episode").then(|| {
        let series = v["SeriesName"].as_str().unwrap_or_default();
        match (v["ParentIndexNumber"].as_u64(), v["IndexNumber"].as_u64()) {
            (Some(s), Some(e)) => format!("{series} · S{s}E{e}"),
            _ => series.to_owned(),
        }
    });
    let image_url = v["ImageTags"]["Primary"]
        .as_str()
        .map(|tag| at(base, &format!("/Items/{id}/Images/Primary?maxHeight=360&tag={tag}")));
    Some(Item {
        name: v["Name"].as_str().unwrap_or("Untitled").to_owned(),
        folder: v["IsFolder"].as_bool().unwrap_or(false),
        year: v["ProductionYear"].as_u64().map(|y| y as u32),
        detail: detail.filter(|d| !d.is_empty()),
        overview: v["Overview"].as_str().map(str::to_owned),
        length_ms: v["RunTimeTicks"].as_u64().map(|t| t / 10_000),
        image_url,
        id,
        kind,
    })
}

/// Jellyfin's ids are hex, with dashes or without; nothing else goes into
/// a path.
pub fn check_id(id: &str) -> Result<()> {
    let ok = !id.is_empty() && id.len() <= 64 && id.chars().all(|c| c.is_ascii_hexdigit() || c == '-');
    if ok { Ok(()) } else { Err(Error::Invalid(format!("not a Jellyfin id: {id}"))) }
}

/// Where we stream `item` from the server `server_id`, with our own
/// sign-in: the file as it's stored, every track in it. `url` is where
/// whoever put it on reached the server, used when ours has no address.
pub async fn stream_url(keys: &TagKeys, client: &Client, server_id: &str, item: &str) -> Result<String> {
    check_id(item)?;
    let login = login(keys, client, server_id).await?;
    let mut url = Url::parse(&at(&login.url, &format!("/Videos/{item}/stream")))
        .map_err(|_| Error::Invalid("That Jellyfin server's address is broken.".into()))?;
    url.query_pairs_mut().append_pair("static", "true").append_pair("api_key", &login.token);
    Ok(url.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn addresses_become_bases() {
        assert_eq!(base("media.example").unwrap().as_str(), "https://media.example/");
        assert_eq!(base("http://10.0.0.2:8096/").unwrap().as_str(), "http://10.0.0.2:8096/");
        assert_eq!(base("https://x.example/jellyfin/?a=b#c").unwrap().as_str(), "https://x.example/jellyfin");
        assert!(base("file:///etc/passwd").is_err());
        assert!(base("").is_err());
        assert_eq!(at("https://x.example/jellyfin", "/Users"), "https://x.example/jellyfin/Users");
    }

    #[test]
    fn ids_are_hex() {
        assert!(check_id("2d1a3e0c8b8f4c5a9a7e1b0c3d4e5f60").is_ok());
        assert!(check_id("2d1a3e0c-8b8f-4c5a-9a7e-1b0c3d4e5f60").is_ok());
        assert!(check_id("../Users").is_err());
        assert!(check_id("").is_err());
    }

    #[test]
    fn items_read_as_jellyfin_says() {
        let episode = json!({
            "Id": "abc123", "Name": "Pilot", "Type": "Episode", "IsFolder": false,
            "SeriesName": "Show", "ParentIndexNumber": 1, "IndexNumber": 2,
            "RunTimeTicks": 26_000_000_000u64, "ImageTags": { "Primary": "t1" }
        });
        let read = item("https://j.example", &episode).unwrap();
        assert_eq!(read.detail.as_deref(), Some("Show · S1E2"));
        assert_eq!(read.length_ms, Some(2_600_000));
        assert_eq!(
            read.image_url.as_deref(),
            Some("https://j.example/Items/abc123/Images/Primary?maxHeight=360&tag=t1")
        );
        assert!(!read.folder);
        assert!(item("x", &json!({ "Id": "abc", "Type": "MusicAlbum" })).is_none());
        assert!(item("x", &json!({ "Id": "../x", "Type": "Movie" })).is_none());
    }
}
