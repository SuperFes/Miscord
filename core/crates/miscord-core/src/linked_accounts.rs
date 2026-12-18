//! Linked accounts on a profile: Steam, Twitch, YouTube, GitHub, Mastodon,
//! Bluesky or a website, shown on the profile card.
//!
//! No proposal has a field for them yet, so they're ours,
//! `com.miscord.links`, among Matrix 1.16's profile fields (MSC4133): a
//! list of `{"kind", "url"}`, each url the account's page, tidied from
//! whatever was typed (a name, a handle or an address).
//!
//! Anyone can claim any account, so a card shows a ✓ only where the
//! account says it back: their Matrix ID (or a matrix.to link to it) in
//! the GitHub, Mastodon, Bluesky or Steam profile's own words, or a
//! `rel="me"` link on the website. The person looking asks the site, from
//! their device, as code cards do. Twitch and YouTube say nothing without
//! keys of our own, so they're never checked.

use std::time::Duration;

use matrix_sdk::reqwest::{self, Url};
use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::session::{Error, Result};

/// The profile field.
pub const FIELD: &str = "com.miscord.links";

/// The most a profile shows.
pub const MAX: usize = 8;

/// The most of a page read looking for a link back.
const PAGE_MAX: usize = 1024 * 1024;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Kind {
    Steam,
    Twitch,
    Youtube,
    Github,
    Mastodon,
    Bluesky,
    Website,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Link {
    pub kind: Kind,
    /// The account's page, `https://`.
    pub url: String,
}

/// Whether an account says it's theirs.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Check {
    LinksBack,
    DoesNot,
    /// The site can't be asked (Twitch, YouTube), or didn't answer.
    CantTell,
}

/// A link from what was typed: a name, a handle or the page's address.
pub fn tidy(kind: Kind, typed: &str) -> Result<Link> {
    let typed = typed.trim();
    let bad = || Error::Invalid(format!("That isn't a {} account or its address.", kind_name(kind)));
    let url = match kind {
        Kind::Github => format!(
            "https://github.com/{}",
            name_on(typed, &["github.com"], 1, 39, "-").ok_or_else(bad)?
        ),
        Kind::Twitch => format!(
            "https://www.twitch.tv/{}",
            name_on(typed, &["twitch.tv", "www.twitch.tv", "m.twitch.tv"], 3, 25, "_").ok_or_else(bad)?
        ),
        Kind::Youtube => youtube(typed).ok_or_else(bad)?,
        Kind::Steam => steam(typed).ok_or_else(bad)?,
        Kind::Mastodon => {
            let (user, host) = fediverse(typed).ok_or_else(bad)?;
            format!("https://{host}/@{user}")
        }
        Kind::Bluesky => {
            let handle = page_path(typed, &["bsky.app"])
                .and_then(|p| p.strip_prefix("profile/").map(|h| h.trim_end_matches('/').to_owned()))
                .unwrap_or_else(|| typed.trim_start_matches('@').to_owned())
                .to_ascii_lowercase();
            if !hostname(&handle) {
                return Err(bad());
            }
            format!("https://bsky.app/profile/{handle}")
        }
        Kind::Website => {
            let with = if typed.contains("://") {
                typed.to_owned()
            } else {
                format!("https://{typed}")
            };
            let url = Url::parse(&with).map_err(|_| bad())?;
            let host = url.host_str().unwrap_or_default();
            if url.scheme() != "https"
                || !url.username().is_empty()
                || url.password().is_some()
                || !hostname(host)
                || with.len() > 200
            {
                return Err(bad());
            }
            url.to_string()
        }
    };
    Ok(Link { kind, url })
}

fn kind_name(kind: Kind) -> &'static str {
    match kind {
        Kind::Steam => "Steam",
        Kind::Twitch => "Twitch",
        Kind::Youtube => "YouTube",
        Kind::Github => "GitHub",
        Kind::Mastodon => "Mastodon",
        Kind::Bluesky => "Bluesky",
        Kind::Website => "website",
    }
}

/// A name of `min` to `max` letters, digits and `extra`, typed alone or as
/// the first part of a page's path on one of `hosts`.
fn name_on(typed: &str, hosts: &[&str], min: usize, max: usize, extra: &str) -> Option<String> {
    let name = match page_path(typed, hosts) {
        Some(path) => path.split('/').next()?.to_owned(),
        None if !typed.contains('/') && !typed.contains('.') => typed.trim_start_matches('@').to_owned(),
        None => return None,
    };
    let fits =
        (min..=max).contains(&name.len()) && name.chars().all(|c| c.is_ascii_alphanumeric() || extra.contains(c));
    fits.then_some(name)
}

/// The path after the host when `typed` is an address on one of `hosts`
/// (with or without `https://`).
fn page_path(typed: &str, hosts: &[&str]) -> Option<String> {
    let with = if typed.contains("://") {
        typed.to_owned()
    } else {
        format!("https://{typed}")
    };
    let url = Url::parse(&with).ok()?;
    let host = url.host_str()?.to_ascii_lowercase();
    if !matches!(url.scheme(), "https" | "http") || !hosts.contains(&host.as_str()) {
        return None;
    }
    Some(url.path().trim_start_matches('/').to_owned())
}

fn hostname(host: &str) -> bool {
    host.len() <= 253
        && host.contains('.')
        && host.split('.').all(|part| {
            !part.is_empty()
                && part.len() <= 63
                && part.chars().all(|c| c.is_ascii_alphanumeric() || c == '-')
                && !part.starts_with('-')
                && !part.ends_with('-')
        })
}

fn youtube(typed: &str) -> Option<String> {
    let hosts = ["youtube.com", "www.youtube.com", "m.youtube.com"];
    let path = page_path(typed, &hosts).unwrap_or_else(|| typed.to_owned());
    let path = path.trim_end_matches('/');
    if let Some(id) = path.strip_prefix("channel/") {
        let fits =
            id.len() == 24 && id.starts_with("UC") && id.chars().all(|c| c.is_ascii_alphanumeric() || "-_".contains(c));
        return fits.then(|| format!("https://www.youtube.com/channel/{id}"));
    }
    let handle = path.strip_prefix('@')?;
    let fits =
        (3..=30).contains(&handle.len()) && handle.chars().all(|c| c.is_ascii_alphanumeric() || "._-".contains(c));
    fits.then(|| format!("https://www.youtube.com/@{handle}"))
}

fn steam(typed: &str) -> Option<String> {
    let path = page_path(typed, &["steamcommunity.com"]);
    let (which, name) = match &path {
        Some(p) => {
            let mut parts = p.trim_end_matches('/').splitn(2, '/');
            (parts.next()?.to_owned(), parts.next()?.to_owned())
        }
        None if typed.len() == 17 && typed.starts_with("7656") && typed.chars().all(|c| c.is_ascii_digit()) => {
            ("profiles".to_owned(), typed.to_owned())
        }
        None => ("id".to_owned(), typed.to_owned()),
    };
    match which.as_str() {
        "profiles" if name.len() == 17 && name.chars().all(|c| c.is_ascii_digit()) => {
            Some(format!("https://steamcommunity.com/profiles/{name}"))
        }
        "id" if (2..=32).contains(&name.len())
            && name.chars().all(|c| c.is_ascii_alphanumeric() || "_-".contains(c)) =>
        {
            Some(format!("https://steamcommunity.com/id/{name}"))
        }
        _ => None,
    }
}

/// `@user@host`, `user@host` or `https://host/@user`.
fn fediverse(typed: &str) -> Option<(String, String)> {
    let (user, host) = if typed.contains("://") {
        let url = Url::parse(typed).ok()?;
        let user = url.path().trim_matches('/').strip_prefix('@')?.to_owned();
        (user, url.host_str()?.to_owned())
    } else {
        let (user, host) = typed.trim_start_matches('@').split_once('@')?;
        (user.to_owned(), host.to_owned())
    };
    let host = host.to_ascii_lowercase();
    let fits = (1..=30).contains(&user.len())
        && user.chars().all(|c| c.is_ascii_alphanumeric() || c == '_')
        && hostname(&host);
    fits.then_some((user, host))
}

/// The links a profile's field holds, those that still tidy to themselves:
/// someone else's app may have written anything there.
pub fn from_value(value: Option<&Value>) -> Vec<Link> {
    let Some(Value::Array(items)) = value else {
        return Vec::new();
    };
    items
        .iter()
        .filter_map(|item| serde_json::from_value::<Link>(item.clone()).ok())
        .filter(|link| tidy(link.kind, &link.url).is_ok_and(|t| t.url == link.url))
        .take(MAX)
        .collect()
}

/// The field's value for `links`, each tidied; `None` for none.
pub fn to_value(links: &[Link]) -> Result<Option<Value>> {
    if links.len() > MAX {
        return Err(Error::Invalid(format!("A profile shows up to {MAX} linked accounts.")));
    }
    let tidied = links.iter().map(|l| tidy(l.kind, &l.url)).collect::<Result<Vec<_>>>()?;
    Ok((!tidied.is_empty()).then(|| serde_json::to_value(tidied).expect("plain data")))
}

/// How a page may say a Matrix ID: as it is, or in a link with its `@` and
/// `:` escaped.
fn says(text: &str, user_id: &str) -> bool {
    let text = text.to_ascii_lowercase();
    let id = user_id.to_ascii_lowercase();
    let escaped = id.replace('@', "%40").replace(':', "%3a");
    text.contains(&id) || text.contains(&escaped)
}

/// Whether a page has a `rel="me"` link (`<a>` or `<link>`) to `user_id`.
fn rel_me(html: &str, user_id: &str) -> bool {
    let lower = html.to_ascii_lowercase();
    lower.match_indices('<').any(|(at, _)| {
        let tag = &lower[at + 1..];
        if !(tag.starts_with("a ") || tag.starts_with("link ")) {
            return false;
        }
        let tag = &tag[..tag.find('>').unwrap_or(tag.len())];
        let rel_me = tag.split("rel=").skip(1).any(|rest| {
            let quote = rest.chars().next().filter(|c| *c == '"' || *c == '\'');
            let value = match quote {
                Some(q) => rest[1..].split(q).next().unwrap_or(""),
                None => rest.split(|c: char| c.is_whitespace()).next().unwrap_or(""),
            };
            value.split_whitespace().any(|v| v == "me")
        });
        rel_me && says(tag, user_id)
    })
}

/// Asks the account's site whether it says it's `user_id`'s.
pub async fn check(link: &Link, user_id: &str) -> Check {
    let http = match crate::net::builder()
        .user_agent("Miscord")
        .timeout(Duration::from_secs(10))
        .build()
    {
        Ok(http) => http,
        Err(_) => return Check::CantTell,
    };
    let said = match link.kind {
        Kind::Twitch | Kind::Youtube => None,
        Kind::Github => {
            let name = link.url.trim_start_matches("https://github.com/");
            let user = json(&http, &format!("https://api.github.com/users/{name}")).await;
            let socials = json(&http, &format!("https://api.github.com/users/{name}/social_accounts")).await;
            user.map(|u| {
                let mut words = format!(
                    "{} {}",
                    u["bio"].as_str().unwrap_or(""),
                    u["blog"].as_str().unwrap_or("")
                );
                for s in socials.as_ref().and_then(Value::as_array).into_iter().flatten() {
                    words.push(' ');
                    words.push_str(s["url"].as_str().unwrap_or(""));
                }
                says(&words, user_id)
            })
        }
        Kind::Mastodon => match fediverse(&link.url) {
            Some((user, host)) => json(&http, &format!("https://{host}/api/v1/accounts/lookup?acct={user}"))
                .await
                .map(|a| {
                    let mut words = a["note"].as_str().unwrap_or("").to_owned();
                    for f in a["fields"].as_array().into_iter().flatten() {
                        words.push(' ');
                        words.push_str(f["value"].as_str().unwrap_or(""));
                    }
                    says(&words, user_id)
                }),
            None => None,
        },
        Kind::Bluesky => {
            let handle = link.url.trim_start_matches("https://bsky.app/profile/");
            json(
                &http,
                &format!("https://public.api.bsky.app/xrpc/app.bsky.actor.getProfile?actor={handle}"),
            )
            .await
            .map(|p| says(p["description"].as_str().unwrap_or(""), user_id))
        }
        Kind::Steam => page(&http, &format!("{}/?xml=1", link.url))
            .await
            .map(|xml| says(&xml, user_id)),
        Kind::Website => page(&http, &link.url).await.map(|html| rel_me(&html, user_id)),
    };
    match said {
        Some(true) => Check::LinksBack,
        Some(false) => Check::DoesNot,
        None => Check::CantTell,
    }
}

async fn page(http: &reqwest::Client, url: &str) -> Option<String> {
    let mut response = http.get(url).send().await.ok()?;
    if !response.status().is_success() {
        return None;
    }
    let mut body = Vec::new();
    while let Some(chunk) = response.chunk().await.ok()? {
        body.extend_from_slice(&chunk);
        if body.len() > PAGE_MAX {
            body.truncate(PAGE_MAX);
            break;
        }
    }
    Some(String::from_utf8_lossy(&body).into_owned())
}

async fn json(http: &reqwest::Client, url: &str) -> Option<Value> {
    serde_json::from_str(&page(http, url).await?).ok()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn url(kind: Kind, typed: &str) -> Option<String> {
        tidy(kind, typed).ok().map(|l| l.url)
    }

    #[test]
    fn what_was_typed_becomes_the_accounts_page() {
        assert_eq!(
            url(Kind::Github, "octocat").as_deref(),
            Some("https://github.com/octocat")
        );
        assert_eq!(
            url(Kind::Github, "https://github.com/octocat/").as_deref(),
            Some("https://github.com/octocat")
        );
        assert_eq!(
            url(Kind::Github, "github.com/octocat").as_deref(),
            Some("https://github.com/octocat")
        );
        assert_eq!(url(Kind::Github, "https://gitlab.com/octocat"), None);
        assert_eq!(
            url(Kind::Twitch, "twitch.tv/some_streamer").as_deref(),
            Some("https://www.twitch.tv/some_streamer")
        );
        assert_eq!(url(Kind::Twitch, "ab"), None);
        assert_eq!(
            url(Kind::Youtube, "@sam.plays").as_deref(),
            Some("https://www.youtube.com/@sam.plays")
        );
        assert_eq!(
            url(
                Kind::Youtube,
                "https://www.youtube.com/channel/UC1234567890123456789012"
            )
            .as_deref(),
            Some("https://www.youtube.com/channel/UC1234567890123456789012")
        );
        assert_eq!(url(Kind::Youtube, "sam"), None, "a handle starts with @");
        assert_eq!(
            url(Kind::Steam, "gabelogannewell").as_deref(),
            Some("https://steamcommunity.com/id/gabelogannewell")
        );
        assert_eq!(
            url(Kind::Steam, "76561197960287930").as_deref(),
            Some("https://steamcommunity.com/profiles/76561197960287930")
        );
        assert_eq!(
            url(Kind::Steam, "https://steamcommunity.com/profiles/76561197960287930/").as_deref(),
            Some("https://steamcommunity.com/profiles/76561197960287930")
        );
        assert_eq!(
            url(Kind::Mastodon, "@kai@mastodon.social").as_deref(),
            Some("https://mastodon.social/@kai")
        );
        assert_eq!(
            url(Kind::Mastodon, "https://Fosstodon.org/@kai").as_deref(),
            Some("https://fosstodon.org/@kai")
        );
        assert_eq!(url(Kind::Mastodon, "kai"), None);
        assert_eq!(
            url(Kind::Bluesky, "@kai.bsky.social").as_deref(),
            Some("https://bsky.app/profile/kai.bsky.social")
        );
        assert_eq!(
            url(Kind::Bluesky, "https://bsky.app/profile/Kai.example.com").as_deref(),
            Some("https://bsky.app/profile/kai.example.com")
        );
        assert_eq!(
            url(Kind::Website, "kai.example.com/about").as_deref(),
            Some("https://kai.example.com/about")
        );
        assert_eq!(url(Kind::Website, "http://kai.example.com"), None, "https only");
        assert_eq!(url(Kind::Website, "https://user:pw@kai.example.com"), None);
        assert_eq!(url(Kind::Website, "https://localhost"), None);
    }

    #[test]
    fn a_profiles_field_keeps_only_what_tidies_to_itself() {
        let value = serde_json::json!([
            {"kind": "github", "url": "https://github.com/octocat"},
            {"kind": "website", "url": "javascript:alert(1)"},
            {"kind": "twitch", "url": "https://evil.example/twitch"},
            {"kind": "fax", "url": "https://example.com"},
            "nonsense",
        ]);
        assert_eq!(
            from_value(Some(&value)),
            vec![Link {
                kind: Kind::Github,
                url: "https://github.com/octocat".into()
            }]
        );
        assert_eq!(to_value(&[]).unwrap(), None);
        let typed = [Link {
            kind: Kind::Mastodon,
            url: "@kai@mastodon.social".into(),
        }];
        assert_eq!(
            to_value(&typed).unwrap(),
            Some(serde_json::json!([{"kind": "mastodon", "url": "https://mastodon.social/@kai"}]))
        );
        assert!(to_value(&vec![typed[0].clone(); MAX + 1]).is_err());
    }

    #[test]
    fn an_account_says_a_matrix_id_plainly_or_in_a_link() {
        let me = "@kai:example.org";
        assert!(says("Find me on Matrix: @Kai:example.org", me));
        assert!(says(r#"<a href="https://matrix.to/#/%40kai%3Aexample.org">"#, me));
        assert!(!says("@kai:example.net", me));
    }

    #[test]
    fn a_website_must_say_it_with_rel_me() {
        let me = "@kai:example.org";
        assert!(rel_me(
            r#"<p>hi</p><a rel="me" href="https://matrix.to/#/@kai:example.org">Matrix</a>"#,
            me
        ));
        assert!(rel_me(
            r#"<link href='https://matrix.to/#/@kai:example.org' rel='me noopener'>"#,
            me
        ));
        assert!(rel_me("<a href=https://matrix.to/#/@kai:example.org rel=me>", me));
        // Said, but not as theirs: a comment, or a link without rel="me".
        assert!(!rel_me("<p>@kai:example.org was here</p>", me));
        assert!(!rel_me(
            r#"<a href="https://matrix.to/#/@kai:example.org">them</a>"#,
            me
        ));
        assert!(!rel_me(
            r#"<a rel="nofollow me-too" href="https://matrix.to/#/@kai:example.org">"#,
            me
        ));
    }

    /// The real sites, by hand: `cargo test -- --ignored sites_answer`.
    /// None of these says this ID, so each should answer that it doesn't,
    /// not that it couldn't tell.
    #[tokio::test]
    #[ignore = "asks the real sites"]
    async fn sites_answer() {
        let me = "@nobody-here:example.org";
        for (kind, typed) in [
            (Kind::Github, "octocat"),
            (Kind::Mastodon, "@Gargron@mastodon.social"),
            (Kind::Bluesky, "bsky.app"),
            (Kind::Steam, "gabelogannewell"),
            (Kind::Website, "https://www.rust-lang.org/"),
        ] {
            let link = tidy(kind, typed).unwrap();
            assert_eq!(check(&link, me).await, Check::DoesNot, "{link:?}");
        }
        assert_eq!(check(&tidy(Kind::Twitch, "twitch").unwrap(), me).await, Check::CantTell);
    }
}
