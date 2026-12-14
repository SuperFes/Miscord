//! A proxy for everything Miscord sends, for networks that block Matrix and
//! for Tor: a SOCKS5 or HTTP proxy, set once as the app starts, before any
//! session is opened. The SDK's client and every other one here take it from
//! [`builder`] and [`matrix_builder`]; the app's own requests and the media
//! player go through [`relay`], a local HTTP proxy that carries them on
//! through the one set, since neither speaks SOCKS.
//!
//! SOCKS names are resolved by the proxy (socks5h), so no lookup leaves the
//! device on its own: with Tor, that's the point.

use std::sync::{Arc, OnceLock, RwLock};
use std::time::{Duration, Instant};

use base64::Engine as _;
use base64::engine::general_purpose::STANDARD as BASE64;
use matrix_sdk::reqwest::{self, Url};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};

/// Names that never go through it: the device itself.
const LOCAL: &str = "localhost,127.0.0.1,::1";

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Kind {
    Socks5,
    Http,
}

/// A proxy as it was given, checked.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Proxy {
    pub kind: Kind,
    pub host: String,
    pub port: u16,
    pub user: Option<String>,
    pub password: Option<String>,
}

#[derive(Debug, thiserror::Error, PartialEq, Eq)]
pub enum BadProxy {
    #[error("that isn't a proxy address")]
    Unreadable,
    #[error("only SOCKS5 and HTTP proxies are supported")]
    Scheme,
    #[error("the proxy's address needs its port")]
    NoPort,
}

impl Proxy {
    /// `socks5://`, `socks5h://` or `http://`, with a user and password if
    /// it takes them; a bare `host:port` is taken as SOCKS5, as Tor's is.
    pub fn parse(text: &str) -> Result<Self, BadProxy> {
        let text = text.trim();
        let text = if text.contains("://") {
            text.to_owned()
        } else {
            format!("socks5://{text}")
        };
        let url = Url::parse(&text).map_err(|_| BadProxy::Unreadable)?;
        let kind = match url.scheme() {
            "socks5" | "socks5h" => Kind::Socks5,
            "http" => Kind::Http,
            _ => return Err(BadProxy::Scheme),
        };
        let host = url.host_str().filter(|h| !h.is_empty()).ok_or(BadProxy::Unreadable)?;
        let host = host.trim_start_matches('[').trim_end_matches(']').to_owned();
        let port = url.port().ok_or(BadProxy::NoPort)?;
        let user = Some(url.username()).filter(|u| !u.is_empty()).map(percent_decode);
        let password = url.password().map(percent_decode);
        Ok(Self {
            kind,
            host,
            port,
            user,
            password,
        })
    }

    /// As reqwest and the SDK take it, names resolved by a SOCKS proxy.
    pub fn url(&self) -> String {
        let scheme = match self.kind {
            Kind::Socks5 => "socks5h",
            Kind::Http => "http",
        };
        let auth = match (&self.user, &self.password) {
            (Some(u), Some(p)) => format!("{}:{}@", encode(u), encode(p)),
            (Some(u), None) => format!("{}@", encode(u)),
            _ => String::new(),
        };
        let host = if self.host.contains(':') {
            format!("[{}]", self.host)
        } else {
            self.host.clone()
        };
        format!("{scheme}://{auth}{host}:{}", self.port)
    }

    fn reqwest(&self) -> reqwest::Result<reqwest::Proxy> {
        Ok(reqwest::Proxy::all(self.url())?.no_proxy(reqwest::NoProxy::from_string(LOCAL)))
    }
}

fn encode(s: &str) -> String {
    s.bytes()
        .map(|b| match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'.' | b'_' | b'~' => (b as char).to_string(),
            _ => format!("%{b:02X}"),
        })
        .collect()
}

fn percent_decode(s: &str) -> String {
    let bytes = s.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%'
            && i + 2 < bytes.len()
            && let Some(b) = std::str::from_utf8(&bytes[i + 1..i + 3])
                .ok()
                .and_then(|h| u8::from_str_radix(h, 16).ok())
        {
            out.push(b);
            i += 3;
        } else {
            out.push(bytes[i]);
            i += 1;
        }
    }
    String::from_utf8_lossy(&out).into_owned()
}

static PROXY: RwLock<Option<Proxy>> = RwLock::new(None);

/// Sets it, or takes it away; what's made afterwards uses it.
pub fn set_proxy(proxy: Option<Proxy>) {
    *PROXY.write().unwrap_or_else(|e| e.into_inner()) = proxy;
}

pub fn proxy() -> Option<Proxy> {
    PROXY.read().unwrap_or_else(|e| e.into_inner()).clone()
}

/// A client builder that goes through the proxy when there is one. Every
/// client here starts from this rather than `reqwest::Client::new()`.
pub fn builder() -> reqwest::ClientBuilder {
    with(reqwest::Client::builder(), proxy().as_ref())
}

fn with(builder: reqwest::ClientBuilder, proxy: Option<&Proxy>) -> reqwest::ClientBuilder {
    match proxy.map(Proxy::reqwest) {
        Some(Ok(p)) => builder.proxy(p),
        Some(Err(e)) => {
            // Checked when it was set, so this can't be; never go around it.
            tracing::error!("proxy: {e}");
            builder.proxy(reqwest::Proxy::all("socks5h://0.0.0.0:9").expect("a fixed address"))
        }
        None => builder,
    }
}

/// A plain client, through the proxy when there is one.
pub fn http() -> reqwest::Client {
    builder().build().unwrap_or_else(|e| {
        // Never a plain client in its place, which would go around it.
        tracing::error!("http client: {e}");
        reqwest::Client::builder()
            .proxy(reqwest::Proxy::all("socks5h://0.0.0.0:9").expect("a fixed address"))
            .build()
            .expect("a client with only a proxy set")
    })
}

/// The SDK's client builder, through the proxy when there is one.
pub fn matrix_builder() -> matrix_sdk::ClientBuilder {
    let builder = matrix_sdk::Client::builder();
    match proxy() {
        Some(p) => builder.proxy(p.url()),
        None => builder,
    }
}

/// Tries [proxy] by asking [server] which Matrix versions it speaks, as
/// signing in would; how long it took.
pub async fn check(proxy: &Proxy, server: &str) -> Result<Duration, String> {
    let client = with(reqwest::Client::builder(), Some(proxy))
        .timeout(Duration::from_secs(30))
        .build()
        .map_err(|e| e.to_string())?;
    let server = server.trim().trim_end_matches('/');
    let base = if server.contains("://") {
        server.to_owned()
    } else {
        format!("https://{server}")
    };
    let started = Instant::now();
    // A server name may point elsewhere, as signing in follows.
    let base = match client.get(format!("{base}/.well-known/matrix/client")).send().await {
        Ok(r) if r.status().is_success() => r
            .bytes()
            .await
            .ok()
            .and_then(|b| serde_json::from_slice::<serde_json::Value>(&b).ok())
            .and_then(|j| j["m.homeserver"]["base_url"].as_str().map(|u| u.trim_end_matches('/').to_owned()))
            .unwrap_or(base),
        Ok(_) => base,
        Err(e) => return Err(describe(&e)),
    };
    let response = client
        .get(format!("{base}/_matrix/client/versions"))
        .send()
        .await
        .map_err(|e| describe(&e))?;
    if !response.status().is_success() {
        return Err(format!("the server answered {}", response.status()));
    }
    Ok(started.elapsed())
}

fn describe(e: &reqwest::Error) -> String {
    use std::error::Error as _;
    let mut text = e.to_string();
    let mut source = e.source();
    while let Some(s) = source {
        text = format!("{text}: {s}");
        source = s.source();
    }
    text
}

/// The relay's address and the password it takes, as an HTTP proxy URL:
/// `http://miscord:<password>@127.0.0.1:<port>`.
#[derive(Debug, Clone)]
pub struct Relay {
    pub port: u16,
    pub password: String,
}

impl Relay {
    pub fn url(&self) -> String {
        format!("http://miscord:{}@127.0.0.1:{}", self.password, self.port)
    }
}

static RELAY: OnceLock<Relay> = OnceLock::new();
static STARTING: tokio::sync::Mutex<()> = tokio::sync::Mutex::const_new(());

/// The local HTTP proxy for the app's requests and the media player, which
/// carries each on through the proxy set; started the first time it's asked
/// for. None without a proxy.
pub async fn relay() -> std::io::Result<Option<Relay>> {
    if proxy().is_none() {
        return Ok(None);
    }
    let _starting = STARTING.lock().await;
    if let Some(relay) = RELAY.get() {
        return Ok(Some(relay.clone()));
    }
    let listener = TcpListener::bind(("127.0.0.1", 0)).await?;
    let mut key = [0u8; 18];
    getrandom::fill(&mut key).map_err(std::io::Error::other)?;
    let relay = Relay {
        port: listener.local_addr()?.port(),
        // Others on the device can't use it without this.
        password: BASE64.encode(key).replace(['+', '/', '='], "x"),
    };
    let expected = format!("Basic {}", BASE64.encode(format!("miscord:{}", relay.password)));
    let expected: Arc<str> = expected.into();
    tokio::spawn(async move {
        loop {
            let Ok((stream, _)) = listener.accept().await else {
                continue;
            };
            let expected = expected.clone();
            tokio::spawn(async move {
                if let Err(e) = carry(stream, &expected).await {
                    tracing::debug!("relay: {e}");
                }
            });
        }
    });
    let _ = RELAY.set(relay.clone());
    Ok(Some(relay))
}

/// One connection to the relay: a CONNECT tunnel, or one plain request.
async fn carry(mut client: TcpStream, expected: &str) -> std::io::Result<()> {
    let (head, rest) = read_head(&mut client).await?;
    let request = Request::parse(&head).ok_or_else(|| std::io::Error::other("unreadable request"))?;
    if request.authorization.as_deref() != Some(expected) {
        client
            .write_all(
                b"HTTP/1.1 407 Proxy Authentication Required\r\n\
                  Proxy-Authenticate: Basic realm=\"miscord\"\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
            )
            .await?;
        return Ok(());
    }
    let Some(proxy) = proxy() else { return Ok(()) };
    let mut upstream = match open(&proxy, &request.host, request.port).await {
        Ok(s) => s,
        Err(e) => {
            client
                .write_all(b"HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
                .await?;
            return Err(e);
        }
    };
    if request.connect {
        client.write_all(b"HTTP/1.1 200 Connection established\r\n\r\n").await?;
    } else {
        upstream.write_all(request.forwarded.as_bytes()).await?;
    }
    upstream.write_all(&rest).await?;
    tokio::io::copy_bidirectional(&mut client, &mut upstream).await?;
    Ok(())
}

/// Up to the blank line, and whatever came after it.
async fn read_head(stream: &mut TcpStream) -> std::io::Result<(String, Vec<u8>)> {
    let mut buffer = Vec::with_capacity(1024);
    let mut chunk = [0u8; 2048];
    loop {
        let n = stream.read(&mut chunk).await?;
        if n == 0 {
            return Err(std::io::ErrorKind::UnexpectedEof.into());
        }
        buffer.extend_from_slice(&chunk[..n]);
        if let Some(end) = buffer.windows(4).position(|w| w == b"\r\n\r\n") {
            let rest = buffer.split_off(end + 4);
            return Ok((String::from_utf8_lossy(&buffer).into_owned(), rest));
        }
        if buffer.len() > 32 * 1024 {
            return Err(std::io::Error::other("request head too long"));
        }
    }
}

/// What the relay was asked for.
#[derive(Debug, PartialEq, Eq)]
struct Request {
    connect: bool,
    host: String,
    port: u16,
    authorization: Option<String>,
    /// A plain request as it goes on: to the path, without the proxy's
    /// headers, and the connection closed after it.
    forwarded: String,
}

impl Request {
    fn parse(head: &str) -> Option<Self> {
        let mut lines = head.split("\r\n");
        let first = lines.next()?;
        let mut parts = first.split(' ');
        let (method, target, version) = (parts.next()?, parts.next()?, parts.next()?);
        let mut authorization = None;
        let mut headers = Vec::new();
        for line in lines.filter(|l| !l.is_empty()) {
            let (name, value) = line.split_once(':')?;
            match name.trim().to_ascii_lowercase().as_str() {
                "proxy-authorization" => authorization = Some(value.trim().to_owned()),
                "proxy-connection" | "connection" | "keep-alive" => {}
                _ => headers.push(line),
            }
        }
        if method.eq_ignore_ascii_case("CONNECT") {
            let (host, port) = target.rsplit_once(':')?;
            let host = host.trim_start_matches('[').trim_end_matches(']');
            return Some(Self {
                connect: true,
                host: host.to_owned(),
                port: port.parse().ok()?,
                authorization,
                forwarded: String::new(),
            });
        }
        let url = Url::parse(target).ok()?;
        if url.scheme() != "http" {
            return None;
        }
        let path = match url.query() {
            Some(q) => format!("{}?{q}", url.path()),
            None => url.path().to_owned(),
        };
        let mut forwarded = format!("{method} {path} {version}\r\n");
        for h in headers {
            forwarded.push_str(h);
            forwarded.push_str("\r\n");
        }
        forwarded.push_str("Connection: close\r\n\r\n");
        Some(Self {
            connect: false,
            host: url.host_str()?.trim_start_matches('[').trim_end_matches(']').to_owned(),
            port: url.port_or_known_default()?,
            authorization,
            forwarded,
        })
    }
}

/// A connection to [host]:[port] through [proxy].
async fn open(proxy: &Proxy, host: &str, port: u16) -> std::io::Result<TcpStream> {
    let at = (proxy.host.as_str(), proxy.port);
    match proxy.kind {
        Kind::Socks5 => {
            let target = (host, port);
            let stream = match (&proxy.user, &proxy.password) {
                (Some(u), p) => {
                    tokio_socks::tcp::Socks5Stream::connect_with_password(at, target, u, p.as_deref().unwrap_or(""))
                        .await
                }
                _ => tokio_socks::tcp::Socks5Stream::connect(at, target).await,
            };
            Ok(stream.map_err(std::io::Error::other)?.into_inner())
        }
        Kind::Http => {
            let mut stream = TcpStream::connect(at).await?;
            let host = if host.contains(':') {
                format!("[{host}]")
            } else {
                host.to_owned()
            };
            let mut ask = format!("CONNECT {host}:{port} HTTP/1.1\r\nHost: {host}:{port}\r\n");
            if let Some(user) = &proxy.user {
                let pair = format!("{user}:{}", proxy.password.as_deref().unwrap_or(""));
                ask.push_str(&format!("Proxy-Authorization: Basic {}\r\n", BASE64.encode(pair)));
            }
            ask.push_str("\r\n");
            stream.write_all(ask.as_bytes()).await?;
            let (head, rest) = read_head(&mut stream).await?;
            let status = head.split(' ').nth(1).unwrap_or("");
            if status != "200" || !rest.is_empty() {
                return Err(std::io::Error::other(format!(
                    "the proxy said {}",
                    head.lines().next().unwrap_or("")
                )));
            }
            Ok(stream)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn proxies_are_read_as_given() {
        let tor = Proxy::parse("127.0.0.1:9050").unwrap();
        assert_eq!(tor.kind, Kind::Socks5);
        assert_eq!(tor.url(), "socks5h://127.0.0.1:9050");
        let http = Proxy::parse(" http://me:p%40ss@proxy.example:3128 ").unwrap();
        assert_eq!(
            (http.kind.clone(), http.user.as_deref(), http.password.as_deref()),
            (Kind::Http, Some("me"), Some("p@ss"))
        );
        assert_eq!(http.url(), "http://me:p%40ss@proxy.example:3128");
        assert_eq!(
            Proxy::parse("socks5h://[::1]:1080").unwrap().url(),
            "socks5h://[::1]:1080"
        );
        assert_eq!(Proxy::parse("https://proxy.example:443"), Err(BadProxy::Scheme));
        assert_eq!(Proxy::parse("http://proxy.example"), Err(BadProxy::NoPort));
        assert_eq!(Proxy::parse("socks5://:1"), Err(BadProxy::Unreadable));
    }

    #[test]
    fn the_relay_reads_tunnels_and_plain_requests() {
        let tunnel = Request::parse(
            "CONNECT matrix.org:443 HTTP/1.1\r\nHost: matrix.org:443\r\nProxy-Authorization: Basic abc\r\n\r\n",
        )
        .unwrap();
        assert!(tunnel.connect);
        assert_eq!(
            (tunnel.host.as_str(), tunnel.port, tunnel.authorization.as_deref()),
            ("matrix.org", 443, Some("Basic abc"))
        );

        let plain = Request::parse(
            "GET http://example.org/a.mp3?x=1 HTTP/1.1\r\nHost: example.org\r\nProxy-Authorization: Basic abc\r\n\
             Connection: keep-alive\r\nRange: bytes=0-\r\n\r\n",
        )
        .unwrap();
        assert!(!plain.connect);
        assert_eq!((plain.host.as_str(), plain.port), ("example.org", 80));
        assert_eq!(
            plain.forwarded,
            "GET /a.mp3?x=1 HTTP/1.1\r\nHost: example.org\r\nRange: bytes=0-\r\nConnection: close\r\n\r\n"
        );
        assert!(Request::parse("GET /relative HTTP/1.1\r\n\r\n").is_none());
    }

    /// The relay through a SOCKS5 server of the test's own, to a server of
    /// its own: asked without the password it says so, and with it the
    /// bytes go through.
    #[tokio::test]
    async fn the_relay_carries_through_socks() {
        // The far end: says hello to whoever comes.
        let far = TcpListener::bind(("127.0.0.1", 0)).await.unwrap();
        let far_port = far.local_addr().unwrap().port();
        tokio::spawn(async move {
            let (mut s, _) = far.accept().await.unwrap();
            s.write_all(b"hello").await.unwrap();
        });
        // A bare SOCKS5 server, no auth, CONNECT by name or address.
        let socks = TcpListener::bind(("127.0.0.1", 0)).await.unwrap();
        let socks_port = socks.local_addr().unwrap().port();
        let asked = Arc::new(std::sync::Mutex::new(String::new()));
        let asked_by = asked.clone();
        tokio::spawn(async move {
            let (mut s, _) = socks.accept().await.unwrap();
            let mut b = [0u8; 2];
            s.read_exact(&mut b).await.unwrap();
            let mut methods = vec![0u8; b[1] as usize];
            s.read_exact(&mut methods).await.unwrap();
            s.write_all(&[5, 0]).await.unwrap();
            let mut head = [0u8; 4];
            s.read_exact(&mut head).await.unwrap();
            let name = match head[3] {
                3 => {
                    let mut len = [0u8; 1];
                    s.read_exact(&mut len).await.unwrap();
                    let mut name = vec![0u8; len[0] as usize];
                    s.read_exact(&mut name).await.unwrap();
                    String::from_utf8(name).unwrap()
                }
                _ => panic!("names go to the proxy unresolved"),
            };
            let mut port = [0u8; 2];
            s.read_exact(&mut port).await.unwrap();
            *asked_by.lock().unwrap() = format!("{name}:{}", u16::from_be_bytes(port));
            let mut far = TcpStream::connect(("127.0.0.1", u16::from_be_bytes(port)))
                .await
                .unwrap();
            s.write_all(&[5, 0, 0, 1, 127, 0, 0, 1, 0, 0]).await.unwrap();
            tokio::io::copy_bidirectional(&mut s, &mut far).await.ok();
        });

        set_proxy(Some(Proxy::parse(&format!("socks5://127.0.0.1:{socks_port}")).unwrap()));
        let relay = relay().await.unwrap().unwrap();

        let mut refused = TcpStream::connect(("127.0.0.1", relay.port)).await.unwrap();
        refused
            .write_all(format!("CONNECT far.test:{far_port} HTTP/1.1\r\n\r\n").as_bytes())
            .await
            .unwrap();
        let mut answer = String::new();
        refused.read_to_string(&mut answer).await.unwrap();
        assert!(answer.starts_with("HTTP/1.1 407"), "{answer}");

        let mut s = TcpStream::connect(("127.0.0.1", relay.port)).await.unwrap();
        let auth = BASE64.encode(format!("miscord:{}", relay.password));
        s.write_all(
            format!("CONNECT far.test:{far_port} HTTP/1.1\r\nProxy-Authorization: Basic {auth}\r\n\r\n").as_bytes(),
        )
        .await
        .unwrap();
        let mut answer = String::new();
        s.read_to_string(&mut answer).await.unwrap();
        assert_eq!(answer, "HTTP/1.1 200 Connection established\r\n\r\nhello");
        assert_eq!(*asked.lock().unwrap(), format!("far.test:{far_port}"));
        set_proxy(None);
    }
}
