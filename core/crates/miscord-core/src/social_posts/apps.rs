//! Cards for apps on the app stores, each from what it tells everyone
//! without an account: the App Store through Apple's lookup, Flathub, the
//! Snap Store, Homebrew, the AUR, Open VSX and JetBrains Marketplace through
//! their APIs, F-Droid and IzzyOnDroid through their pages, and the
//! Microsoft Store's apps through the API its own app and winget ask.

use serde::Serialize;
use serde_json::Value;

use super::stores::{day, number, short};
use super::{PostCard, PostLink, PostMedia, PostMediaKind, PostNetwork, decode_entities, html_text, text};

/// The app stores that apps get cards from.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum AppStore {
    AppStore,
    Flathub,
    Snap,
    FDroid,
    IzzyOnDroid,
    /// A formula; casks are [`AppStore::HomebrewCask`].
    Homebrew,
    HomebrewCask,
    Aur,
    OpenVsx,
    JetBrains,
    Microsoft,
}

impl AppStore {
    pub fn name(self) -> &'static str {
        match self {
            AppStore::AppStore => "App Store",
            AppStore::Flathub => "Flathub",
            AppStore::Snap => "Snap Store",
            AppStore::FDroid => "F-Droid",
            AppStore::IzzyOnDroid => "IzzyOnDroid",
            AppStore::Homebrew | AppStore::HomebrewCask => "Homebrew",
            AppStore::Aur => "AUR",
            AppStore::OpenVsx => "Open VSX",
            AppStore::JetBrains => "JetBrains Marketplace",
            AppStore::Microsoft => "Microsoft Store",
        }
    }
}

/// An app's store details, under its name on the card.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize)]
pub struct AppInfo {
    pub icon: Option<String>,
    /// Who makes it, or who keeps the package.
    pub developer: Option<String>,
    /// The store vouches for who [developer] is.
    pub verified: bool,
    pub version: Option<String>,
    /// When the version came out: "Dec 10, 2026".
    pub updated: Option<String>,
    /// "Free", "$4.99".
    pub price: Option<String>,
    /// Out of five, in tenths: 47 is 4.7.
    pub rating_tenths: Option<u32>,
    pub rating_count: Option<u32>,
    /// Installs or downloads, as the store counts them.
    pub installs: Option<u64>,
    /// The AUR's votes.
    pub votes: Option<u32>,
    pub license: Option<String>,
    pub categories: Vec<String>,
    /// Where it runs, when the store says and it isn't the store's own.
    pub platforms: Vec<String>,
    /// How to install it from a terminal, where there's a way.
    pub install: Option<String>,
    /// "12+", "Everyone".
    pub age_rating: Option<String>,
}

/// A link to an app on one of the stores: what the store knows it by, and
/// for the App Store the country in the link.
pub(super) fn app_link(host: &str, parts: &[&str]) -> Option<PostLink> {
    let name = |s: &str, max: usize| {
        (1..=max).contains(&s.len())
            && s.chars()
                .all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | '.' | '+' | '@'))
    };
    // Android's and Flathub's reverse-DNS IDs.
    let package = |s: &str| name(s, 255) && s.contains('.') && !s.starts_with('.') && !s.ends_with('.');
    let link = |store, id: &str, extra: Option<&str>| {
        Some(PostLink::AppStore {
            store,
            id: id.to_owned(),
            extra: extra.map(str::to_owned),
        })
    };
    match host {
        "apps.apple.com" | "itunes.apple.com" => {
            let id = parts
                .last()?
                .strip_prefix("id")
                .filter(|d| (1..=12).contains(&d.len()))?;
            if !id.chars().all(|c| c.is_ascii_digit()) || !parts.contains(&"app") {
                return None;
            }
            let country = parts
                .first()
                .filter(|c| c.len() == 2 && c.chars().all(|c| c.is_ascii_alphabetic()));
            link(AppStore::AppStore, id, country.copied())
        }
        "flathub.org" | "www.flathub.org" => match parts {
            ["apps", "details", id] | ["apps", id] | [_, "apps", id] if package(id) => {
                link(AppStore::Flathub, id, None)
            }
            _ => None,
        },
        "snapcraft.io" => {
            let snap = |s: &str| {
                name(s, 40)
                    && s.chars()
                        .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '-')
                    && !matches!(
                        s,
                        "store"
                            | "docs"
                            | "blog"
                            | "about"
                            | "search"
                            | "publisher"
                            | "account"
                            | "login"
                            | "snaps"
                            | "build"
                            | "first-snap"
                            | "iot"
                            | "tutorials"
                            | "install"
                            | "publisher-tools"
                            | "admin"
                    )
            };
            match parts {
                [id] | ["install", id, ..] | [_, id] if snap(id) && parts.len() <= 3 => link(AppStore::Snap, id, None),
                _ => None,
            }
        }
        "f-droid.org" | "www.f-droid.org" => match parts {
            ["packages", id] | [_, "packages", id] if package(id) => link(AppStore::FDroid, id, None),
            _ => None,
        },
        "apt.izzysoft.de" => match parts {
            ["fdroid", "index", "apk", id] if package(id) => link(AppStore::IzzyOnDroid, id, None),
            _ => None,
        },
        "formulae.brew.sh" => match parts {
            ["formula", id] if name(id, 100) => link(AppStore::Homebrew, id, None),
            ["cask", id] if name(id, 100) => link(AppStore::HomebrewCask, id, None),
            _ => None,
        },
        "aur.archlinux.org" => match parts {
            ["packages", id] if name(id, 100) => link(AppStore::Aur, id, None),
            _ => None,
        },
        "open-vsx.org" => match parts {
            ["extension", ns, id] if name(ns, 100) && name(id, 100) => {
                link(AppStore::OpenVsx, &format!("{ns}/{id}"), None)
            }
            _ => None,
        },
        "plugins.jetbrains.com" => match parts {
            ["plugin", slug] | [_, "plugin", slug] => {
                let id = slug.split('-').next()?;
                (!id.is_empty() && id.len() <= 9 && id.chars().all(|c| c.is_ascii_digit())).then(|| {
                    PostLink::AppStore {
                        store: AppStore::JetBrains,
                        id: id.to_owned(),
                        extra: None,
                    }
                })
            }
            _ => None,
        },
        _ => None,
    }
}

/// The card, with its screenshots.
fn app_card(url: &str, store: AppStore, title: String, summary: &str, shots: Vec<String>, app: AppInfo) -> PostCard {
    PostCard {
        url: url.to_owned(),
        network: PostNetwork::AppStore,
        site: store.name().to_owned(),
        author_name: String::new(),
        author_handle: String::new(),
        author_avatar: None,
        text: short(html_text(summary).trim()),
        warning: None,
        sensitive: false,
        created_ms: None,
        media: shots
            .into_iter()
            .filter(|s| s.starts_with("https://"))
            .take(4)
            .map(|url| PostMedia {
                kind: PostMediaKind::Image,
                url,
                preview: None,
                alt: Some(format!("{title}, a screenshot")),
                width: None,
                height: None,
                duration_secs: None,
            })
            .collect(),
        quote: None,
        replies: None,
        reposts: None,
        likes: None,
        title: Some(title),
        views: None,
        game: None,
        app: Some(app),
    }
}

fn tenths(rating: f64) -> Option<u32> {
    (rating > 0.0 && rating <= 5.0).then(|| (rating * 10.0).round() as u32)
}

fn https(url: Option<String>) -> Option<String> {
    url.filter(|u| u.starts_with("https://"))
}

fn free(price: f64, formatted: Option<String>) -> Option<String> {
    if price == 0.0 { Some("Free".into()) } else { formatted }
}

/// "1796169600" (seconds) → "Dec 10, 2026".
fn day_of_secs(secs: &str) -> Option<String> {
    let secs: i64 = secs.trim().parse().ok()?;
    let ts = jiff::Timestamp::from_second(secs).ok()?;
    Some(ts.strftime("%b %-d, %Y").to_string())
}

// ── App Store ───────────────────────────────────────────────────────────

/// An app on the App Store, from Apple's lookup.
pub fn apple_card(url: &str, lookup: &Value) -> Option<PostCard> {
    let app = lookup.pointer("/results/0")?;
    if !matches!(
        app.get("kind").and_then(Value::as_str),
        Some("software" | "mac-software")
    ) {
        return None;
    }
    let title = text(app, "trackName")?;
    let devices = app.get("supportedDevices").and_then(Value::as_array);
    let has = |prefix: &str| {
        devices
            .into_iter()
            .flatten()
            .filter_map(Value::as_str)
            .any(|d| d.starts_with(prefix))
    };
    let mut platforms = Vec::new();
    for (prefix, name) in [
        ("iPhone", "iPhone"),
        ("iPad", "iPad"),
        ("MacDesktop", "Mac"),
        ("AppleTV", "Apple TV"),
        ("Watch", "Apple Watch"),
        ("AppleVision", "Vision Pro"),
    ] {
        if has(prefix) {
            platforms.push(name.to_owned());
        }
    }
    if app.get("kind").and_then(Value::as_str) == Some("mac-software") && platforms.is_empty() {
        platforms.push("Mac".into());
    }
    let mut shots: Vec<String> = Vec::new();
    for key in ["screenshotUrls", "ipadScreenshotUrls"] {
        if shots.is_empty() {
            shots = app
                .get(key)
                .and_then(Value::as_array)
                .into_iter()
                .flatten()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect();
        }
    }
    let info = AppInfo {
        icon: https(text(app, "artworkUrl512").or_else(|| text(app, "artworkUrl100"))),
        developer: text(app, "artistName").or_else(|| text(app, "sellerName")),
        version: text(app, "version"),
        updated: app
            .get("currentVersionReleaseDate")
            .and_then(Value::as_str)
            .and_then(day),
        price: free(number(app.get("price")).unwrap_or(-1.0), text(app, "formattedPrice")),
        rating_tenths: number(app.get("averageUserRating")).and_then(tenths),
        rating_count: app
            .get("userRatingCount")
            .and_then(Value::as_u64)
            .and_then(|n| u32::try_from(n).ok())
            .filter(|n| *n > 0),
        categories: app
            .get("genres")
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
            .filter_map(Value::as_str)
            .take(3)
            .map(str::to_owned)
            .collect(),
        platforms,
        age_rating: text(app, "contentAdvisoryRating"),
        ..Default::default()
    };
    let description = text(app, "description").unwrap_or_default();
    Some(app_card(url, AppStore::AppStore, title, &description, shots, info))
}

// ── Flathub ─────────────────────────────────────────────────────────────

/// An app on Flathub, from its appstream and, when they came, its stats.
pub fn flathub_card(url: &str, id: &str, appstream: &Value, stats: Option<&Value>) -> Option<PostCard> {
    let title = text(appstream, "name")?;
    let shots = appstream
        .get("screenshots")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(|s| {
            // The biggest no wider than 1248.
            let sizes = s.get("sizes")?.as_array()?;
            let width = |v: &Value| {
                v.get("width")
                    .and_then(|w| w.as_str()?.parse::<u32>().ok())
                    .unwrap_or(0)
            };
            sizes
                .iter()
                .filter(|v| width(v) <= 1248)
                .max_by_key(|v| width(v))
                .and_then(|v| text(v, "src"))
        })
        .collect();
    let release = appstream.pointer("/releases/0");
    let metadata = appstream.get("metadata");
    let info = AppInfo {
        icon: https(text(appstream, "icon")),
        developer: text(appstream, "developer_name"),
        verified: metadata
            .and_then(|m| m.get("flathub::verification::verified"))
            .and_then(Value::as_bool)
            .unwrap_or(false),
        version: release.and_then(|r| text(r, "version")),
        updated: release
            .and_then(|r| text(r, "timestamp"))
            .as_deref()
            .and_then(day_of_secs),
        price: Some("Free".into()),
        installs: stats.and_then(|s| s.get("installs_total")?.as_u64()).filter(|n| *n > 0),
        license: text(appstream, "project_license").filter(|l| !l.starts_with("LicenseRef")),
        categories: appstream
            .get("categories")
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
            .filter_map(Value::as_str)
            .take(2)
            .map(str::to_owned)
            .collect(),
        install: Some(format!("flatpak install flathub {id}")),
        ..Default::default()
    };
    let summary = text(appstream, "summary").unwrap_or_default();
    Some(app_card(url, AppStore::Flathub, title, &summary, shots, info))
}

// ── Snap Store ──────────────────────────────────────────────────────────

/// What the Snap Store is asked about a snap.
pub const SNAP_FIELDS: &str = "title,summary,publisher,media,license,categories,version";

/// A snap, from the store's info.
pub fn snap_card(url: &str, id: &str, answer: &Value) -> Option<PostCard> {
    let snap = answer.get("snap")?;
    let title = text(snap, "title").or_else(|| text(answer, "name"))?;
    let media = snap.get("media").and_then(Value::as_array);
    let of = |kind: &'static str| {
        media
            .into_iter()
            .flatten()
            .filter(move |m| m.get("type").and_then(Value::as_str) == Some(kind))
            .filter_map(|m| text(m, "url"))
    };
    let stable = answer
        .get("channel-map")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .find(|c| c.pointer("/channel/risk").and_then(Value::as_str) == Some("stable"));
    let publisher = snap.get("publisher");
    let info = AppInfo {
        icon: https(of("icon").next()),
        developer: publisher.and_then(|p| text(p, "display-name")),
        verified: publisher
            .and_then(|p| p.get("validation")?.as_str())
            .is_some_and(|v| v == "verified" || v == "starred"),
        version: stable.and_then(|c| text(c, "version")),
        updated: stable
            .and_then(|c| c.pointer("/channel/released-at")?.as_str())
            .and_then(day),
        price: Some("Free".into()),
        license: text(snap, "license").filter(|l| l != "unset"),
        categories: snap
            .get("categories")
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
            .filter_map(|c| text(c, "name"))
            .map(|c| {
                let mut words = c.replace('-', " ");
                if let Some(first) = words.get_mut(..1) {
                    first.make_ascii_uppercase();
                }
                words
            })
            .take(2)
            .collect(),
        install: Some(format!("sudo snap install {id}")),
        ..Default::default()
    };
    let summary = text(snap, "summary").unwrap_or_default();
    Some(app_card(
        url,
        AppStore::Snap,
        title,
        &summary,
        of("screenshot").collect(),
        info,
    ))
}

// ── F-Droid ─────────────────────────────────────────────────────────────

/// The text between `open`'s tag and the next `<`.
fn after_tag(html: &str, open: &str) -> Option<String> {
    let at = html.find(open)?;
    let start = at + html[at..].find('>')? + 1;
    let end = start + html[start..].find('<')?;
    let text = decode_entities(html[start..end].trim());
    (!text.is_empty()).then_some(text)
}

/// Every `src` of an `<img` after `marker`, until `until`.
fn images_after(html: &str, marker: &str, until: &str) -> Vec<String> {
    let Some(at) = html.find(marker) else { return Vec::new() };
    let rest = &html[at..];
    let rest = &rest[..rest.find(until).unwrap_or(rest.len())];
    let mut out = Vec::new();
    let mut from = rest;
    while let Some(i) = from.find("<img") {
        from = &from[i..];
        let end = from.find('>').unwrap_or(from.len());
        let tag = &from[..end];
        for q in ['"', '\''] {
            if let Some(s) = tag.find(&format!("src={q}")) {
                let v = &tag[s + 5..];
                if let Some(e) = v.find(q) {
                    out.push(decode_entities(&v[..e]));
                }
                break;
            }
        }
        from = &from[end..];
    }
    out
}

/// An app on F-Droid, from its page.
pub fn fdroid_card(url: &str, html: &str) -> Option<PostCard> {
    let title = after_tag(html, "class=\"package-name\"")?;
    let icon = images_after(html, "class=\"package-header\"", "</header>")
        .into_iter()
        .next();
    let version_header = html.find("class=\"package-version-header\"").map(|at| &html[at..]);
    let version = version_header
        .and_then(|h| after_tag(h, "<b>"))
        .map(|v| v.trim_start_matches("Version ").to_owned());
    let updated = version_header
        .and_then(|h| h.find("Added on").map(|i| &h[i + 9..]))
        .and_then(|h| h.split('<').next())
        .and_then(|s| jiff::fmt::strtime::parse("%b %d, %Y", s.trim()).ok()?.to_date().ok())
        .map(|d| d.strftime("%b %-d, %Y").to_string());
    let license_block = html.find("id=\"license\"").map(|at| &html[at..]);
    let info = AppInfo {
        icon: https(icon),
        developer: html.find("id=\"author\"").and_then(|at| after_tag(&html[at..], "<a ")),
        version,
        updated,
        price: Some("Free".into()),
        license: license_block.and_then(|b| after_tag(b, "<a ")),
        platforms: vec!["Android".into()],
        install: None,
        ..Default::default()
    };
    let summary = after_tag(html, "class=\"package-summary\"").unwrap_or_default();
    let shots = images_after(html, "class=\"js_slide screenshot\"", "</ul>");
    Some(app_card(url, AppStore::FDroid, title, &summary, shots, info))
}

/// An app in IzzyOnDroid's repository, from its page.
pub fn izzy_card(url: &str, html: &str) -> Option<PostCard> {
    let base = "https://apt.izzysoft.de";
    let absolute = |s: String| if s.starts_with('/') { format!("{base}{s}") } else { s };
    // „Name“ – IzzyOnDroid Repository
    let marker = "property=\"og:title\" content=\"";
    let og = html
        .find(marker)
        .map(|at| &html[at + marker.len()..])
        .and_then(|rest| rest.split('"').next())
        .map(decode_entities)?;
    let title = og
        .split(" – ")
        .next()?
        .trim()
        .trim_start_matches(['„', '“', '"'])
        .trim_end_matches(['“', '”', '"'])
        .trim()
        .to_owned();
    if title.is_empty() {
        return None;
    }
    let row = |label: &str| {
        let at = html.find(&format!("<b>{label}:</b>"))?;
        after_tag(&html[at..], "<a ")
    };
    let version = html
        .find("<h4 class='toggle'")
        .and_then(|at| after_tag(&html[at..], "<h4"));
    let (version, updated) = match version.as_deref().and_then(|v| v.strip_prefix("Version ")) {
        Some(v) => match v.split_once(" (") {
            Some((v, date)) => (Some(v.to_owned()), Some(date.trim_end_matches(')').to_owned())),
            None => (Some(v.to_owned()), None),
        },
        None => (None, None),
    };
    let info = AppInfo {
        icon: https(
            images_after(html, "id='desc'", "</div>")
                .into_iter()
                .next()
                .map(absolute),
        ),
        developer: row("Author"),
        version,
        updated: updated.and_then(|d| day(&format!("{d}T00:00:00Z"))),
        price: Some("Free".into()),
        license: row("License"),
        platforms: vec!["Android".into()],
        ..Default::default()
    };
    let summary = after_tag(html, "id='summary'").unwrap_or_default();
    let shots = images_after(html, "class='screenshots'", "</div>")
        .into_iter()
        .map(absolute)
        .collect();
    Some(app_card(url, AppStore::IzzyOnDroid, title, &summary, shots, info))
}

// ── Homebrew ────────────────────────────────────────────────────────────

/// A formula or cask, from Homebrew's API: a year's installs.
pub fn homebrew_card(url: &str, cask: bool, answer: &Value) -> Option<PostCard> {
    let (store, id, title) = if cask {
        let token = text(answer, "token")?;
        let name = answer
            .get("name")
            .and_then(Value::as_array)
            .and_then(|n| n.first()?.as_str().map(str::to_owned));
        (AppStore::HomebrewCask, token.clone(), name.unwrap_or(token))
    } else {
        let name = text(answer, "name")?;
        (AppStore::Homebrew, name.clone(), name)
    };
    let version = if cask {
        text(answer, "version")
    } else {
        answer
            .pointer("/versions/stable")
            .and_then(Value::as_str)
            .map(str::to_owned)
    };
    let installs = answer
        .pointer("/analytics/install/365d")
        .and_then(Value::as_object)
        .and_then(|m| m.get(&id))
        .and_then(Value::as_u64);
    let info = AppInfo {
        version,
        price: Some("Free".into()),
        installs: installs.filter(|n| *n > 0),
        license: text(answer, "license"),
        categories: vec![if cask { "Cask".into() } else { "Formula".into() }],
        platforms: if cask { vec!["macOS".into()] } else { Vec::new() },
        install: Some(if cask {
            format!("brew install --cask {id}")
        } else {
            format!("brew install {id}")
        }),
        ..Default::default()
    };
    let desc = text(answer, "desc").unwrap_or_default();
    Some(app_card(url, store, title, &desc, Vec::new(), info))
}

// ── AUR ─────────────────────────────────────────────────────────────────

/// A package in the AUR, from its RPC: its votes, and whether it's
/// flagged out of date.
pub fn aur_card(url: &str, answer: &Value) -> Option<PostCard> {
    let pkg = answer.pointer("/results/0")?;
    let title = text(pkg, "Name")?;
    let out_of_date = pkg.get("OutOfDate").is_some_and(|v| !v.is_null());
    let info = AppInfo {
        developer: text(pkg, "Maintainer"),
        version: text(pkg, "Version").map(|v| if out_of_date { format!("{v} (out of date)") } else { v }),
        updated: pkg
            .get("LastModified")
            .and_then(Value::as_i64)
            .and_then(|s| day_of_secs(&s.to_string())),
        price: Some("Free".into()),
        votes: count_of(pkg.get("NumVotes")),
        license: pkg
            .get("License")
            .and_then(Value::as_array)
            .and_then(|l| l.first()?.as_str().map(str::to_owned)),
        platforms: vec!["Arch Linux".into()],
        install: Some(format!("yay -S {title}")),
        ..Default::default()
    };
    let desc = text(pkg, "Description").unwrap_or_default();
    Some(app_card(url, AppStore::Aur, title, &desc, Vec::new(), info))
}

fn count_of(v: Option<&Value>) -> Option<u32> {
    v?.as_u64().and_then(|n| u32::try_from(n).ok())
}

// ── Open VSX ────────────────────────────────────────────────────────────

/// An extension on Open VSX, for VSCodium and the editors that use it.
pub fn open_vsx_card(url: &str, answer: &Value) -> Option<PostCard> {
    let ns = text(answer, "namespace")?;
    let name = text(answer, "name")?;
    let title = text(answer, "displayName").unwrap_or_else(|| name.clone());
    let info = AppInfo {
        icon: https(answer.pointer("/files/icon").and_then(Value::as_str).map(str::to_owned)),
        developer: text(answer, "namespaceDisplayName").or_else(|| Some(ns.clone())),
        verified: answer.get("verified").and_then(Value::as_bool).unwrap_or(false),
        version: text(answer, "version"),
        updated: answer.get("timestamp").and_then(Value::as_str).and_then(day),
        price: Some("Free".into()),
        rating_tenths: number(answer.get("averageRating")).and_then(tenths),
        rating_count: count_of(answer.get("reviewCount")).filter(|n| *n > 0),
        installs: answer.get("downloadCount").and_then(Value::as_u64).filter(|n| *n > 0),
        license: text(answer, "license"),
        categories: answer
            .get("categories")
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
            .filter_map(Value::as_str)
            .take(2)
            .map(str::to_owned)
            .collect(),
        install: Some(format!("codium --install-extension {ns}.{name}")),
        ..Default::default()
    };
    let desc = text(answer, "description").unwrap_or_default();
    Some(app_card(url, AppStore::OpenVsx, title, &desc, Vec::new(), info))
}

// ── JetBrains Marketplace ───────────────────────────────────────────────

/// A plugin on JetBrains Marketplace, with its rating and latest version
/// when they came.
pub fn jetbrains_card(url: &str, plugin: &Value, rating: Option<&Value>, update: Option<&Value>) -> Option<PostCard> {
    let title = text(plugin, "name")?;
    let base = "https://plugins.jetbrains.com";
    let votes: u32 = rating
        .and_then(|r| r.get("votes")?.as_object())
        .map(|v| v.values().filter_map(|n| n.as_u64()).map(|n| n as u32).sum())
        .unwrap_or(0);
    let info = AppInfo {
        icon: text(plugin, "icon")
            .map(|i| if i.starts_with('/') { format!("{base}{i}") } else { i })
            .filter(|i| i.starts_with("https://")),
        developer: plugin
            .pointer("/vendor/name")
            .and_then(Value::as_str)
            .map(str::to_owned),
        verified: plugin
            .pointer("/vendor/isVerified")
            .and_then(Value::as_bool)
            .unwrap_or(false),
        version: update.and_then(|u| text(u, "version")),
        updated: update
            .and_then(|u| u.get("cdate"))
            .and_then(|c| {
                c.as_str()
                    .map(str::to_owned)
                    .or_else(|| c.as_u64().map(|n| n.to_string()))
            })
            .and_then(|ms| ms.parse::<i64>().ok())
            .and_then(|ms| day_of_secs(&(ms / 1000).to_string())),
        price: match plugin.get("pricingModel").and_then(Value::as_str) {
            Some("FREE") => Some("Free".into()),
            Some("PAID") => Some("Paid".into()),
            Some("FREEMIUM") => Some("Free, with paid features".into()),
            _ => None,
        },
        rating_tenths: rating
            .and_then(|r| number(r.get("meanRating")))
            .and_then(tenths)
            .filter(|_| votes > 0),
        rating_count: Some(votes).filter(|n| *n > 0),
        installs: plugin.get("downloads").and_then(Value::as_u64).filter(|n| *n > 0),
        categories: plugin
            .get("tags")
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
            .filter_map(|t| text(t, "name"))
            .take(2)
            .collect(),
        ..Default::default()
    };
    let preview = text(plugin, "preview")
        .or_else(|| text(plugin, "description"))
        .unwrap_or_default();
    Some(app_card(url, AppStore::JetBrains, title, &preview, Vec::new(), info))
}

// ── Microsoft Store ─────────────────────────────────────────────────────

/// An app on the Microsoft Store, from the API its app and winget ask.
pub fn microsoft_app_card(url: &str, id: &str, answer: &Value) -> Option<PostCard> {
    let p = answer.get("Payload")?;
    let title = text(p, "Title")?;
    let images = p.get("Images").and_then(Value::as_array);
    let of = |kind: &'static str| {
        images
            .into_iter()
            .flatten()
            .filter(move |i| {
                i.get("ImageType")
                    .and_then(Value::as_str)
                    .is_some_and(|t| t.eq_ignore_ascii_case(kind))
            })
            .filter_map(|i| text(i, "Url"))
            .map(|u| if u.starts_with("//") { format!("https:{u}") } else { u })
    };
    let price = free(number(p.get("Price")).unwrap_or(-1.0), text(p, "DisplayPrice"));
    let info = AppInfo {
        icon: https(of("logo").next().or_else(|| of("tile").next())),
        developer: text(p, "PublisherName").or_else(|| text(p, "DeveloperName")),
        updated: p.get("LastUpdateDateUtc").and_then(Value::as_str).and_then(day),
        price,
        rating_tenths: number(p.get("AverageRating")).and_then(tenths),
        rating_count: count_of(p.get("RatingCount")).filter(|n| *n > 0),
        categories: p
            .get("Categories")
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
            .filter_map(Value::as_str)
            .take(2)
            .map(str::to_owned)
            .collect(),
        platforms: vec!["Windows".into()],
        install: Some(format!("winget install --id {id} --source msstore")),
        // "TEEN" → "Teen".
        age_rating: p
            .pointer("/ProductRatings/0/LongName")
            .and_then(Value::as_str)
            .map(|r| {
                let lower = r.to_lowercase();
                let mut chars = lower.chars();
                chars
                    .next()
                    .map(|c| c.to_uppercase().chain(chars).collect())
                    .unwrap_or_default()
            }),
        ..Default::default()
    };
    let desc = text(p, "ShortDescription")
        .or_else(|| text(p, "Description"))
        .unwrap_or_default();
    Some(app_card(
        url,
        AppStore::Microsoft,
        title,
        &desc,
        of("screenshot").collect(),
        info,
    ))
}

/// Whether a product in Microsoft's display catalog is an app rather than
/// a game, so it gets an app's card.
pub fn microsoft_is_app(product: &Value) -> bool {
    product
        .get("ProductType")
        .and_then(Value::as_str)
        .is_some_and(|t| t.eq_ignore_ascii_case("Application"))
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;
    use crate::social_posts::parse;

    fn store(url: &str) -> Option<(AppStore, String, Option<String>)> {
        match parse(url)? {
            PostLink::AppStore { store, id, extra } => Some((store, id, extra)),
            _ => None,
        }
    }

    #[test]
    fn app_links_are_known() {
        let s = |u| store(u).map(|(s, id, extra)| (s, id, extra.unwrap_or_default()));
        let a = |s: AppStore, id: &str, extra: &str| Some((s, id.to_owned(), extra.to_owned()));
        assert_eq!(
            s("https://apps.apple.com/us/app/whatsapp-messenger/id310633997"),
            a(AppStore::AppStore, "310633997", "us")
        );
        assert_eq!(
            s("https://apps.apple.com/app/id310633997"),
            a(AppStore::AppStore, "310633997", "")
        );
        assert_eq!(
            s("https://flathub.org/apps/org.mozilla.firefox"),
            a(AppStore::Flathub, "org.mozilla.firefox", "")
        );
        assert_eq!(
            s("https://flathub.org/en/apps/org.mozilla.firefox"),
            a(AppStore::Flathub, "org.mozilla.firefox", "")
        );
        assert_eq!(
            s("https://flathub.org/apps/details/org.gimp.GIMP"),
            a(AppStore::Flathub, "org.gimp.GIMP", "")
        );
        assert_eq!(s("https://snapcraft.io/vlc"), a(AppStore::Snap, "vlc", ""));
        assert_eq!(
            s("https://snapcraft.io/install/vlc/ubuntu"),
            a(AppStore::Snap, "vlc", "")
        );
        assert_eq!(s("https://snapcraft.io/store"), None);
        assert_eq!(
            s("https://f-droid.org/packages/org.fdroid.fdroid/"),
            a(AppStore::FDroid, "org.fdroid.fdroid", "")
        );
        assert_eq!(
            s("https://f-droid.org/en/packages/org.fdroid.fdroid/"),
            a(AppStore::FDroid, "org.fdroid.fdroid", "")
        );
        assert_eq!(
            s("https://apt.izzysoft.de/fdroid/index/apk/in.sunilpaulmathew.izzyondroid"),
            a(AppStore::IzzyOnDroid, "in.sunilpaulmathew.izzyondroid", "")
        );
        assert_eq!(
            s("https://formulae.brew.sh/formula/wget"),
            a(AppStore::Homebrew, "wget", "")
        );
        assert_eq!(
            s("https://formulae.brew.sh/cask/firefox"),
            a(AppStore::HomebrewCask, "firefox", "")
        );
        assert_eq!(s("https://aur.archlinux.org/packages/yay"), a(AppStore::Aur, "yay", ""));
        assert_eq!(
            s("https://open-vsx.org/extension/redhat/java"),
            a(AppStore::OpenVsx, "redhat/java", "")
        );
        assert_eq!(
            s("https://plugins.jetbrains.com/plugin/164-ideavim"),
            a(AppStore::JetBrains, "164", "")
        );
        assert_eq!(s("https://example.org/apps/org.mozilla.firefox"), None);
        // Microsoft's apps go the game stores' way, to the app card from there.
        assert!(matches!(
            parse("https://apps.microsoft.com/detail/xp89dcgq3k6vld"),
            Some(PostLink::GameStore { store: crate::social_posts::GameStore::Microsoft, id, .. }) if id == "XP89DCGQ3K6VLD"
        ));
        assert!(matches!(
            parse("https://apps.microsoft.com/store/detail/netflix/9WZDNCRFJ3TJ"),
            Some(PostLink::GameStore { id, .. }) if id == "9WZDNCRFJ3TJ"
        ));
    }

    #[test]
    fn app_store_apps() {
        let lookup = json!({"results": [{"kind": "software", "trackName": "WhatsApp", "artistName": "WhatsApp Inc.",
            "version": "26.48.76", "averageUserRating": 4.68191, "userRatingCount": 19141251, "price": 0.0,
            "formattedPrice": "Free", "artworkUrl512": "https://is1-ssl.mzstatic.com/icon.jpg",
            "genres": ["Social Networking", "Utilities"], "currentVersionReleaseDate": "2026-12-10T07:30:00Z",
            "contentAdvisoryRating": "12+", "supportedDevices": ["iPhone5s-iPhone5s", "iPadAir-iPadAir", "MacDesktop-MacDesktop"],
            "screenshotUrls": ["https://is1-ssl.mzstatic.com/1.jpg", "https://is1-ssl.mzstatic.com/2.jpg"],
            "description": "Simple. Reliable. Private."}]});
        let card = apple_card("u", &lookup).unwrap();
        assert_eq!(
            (card.network, card.site.as_str(), card.title.as_deref()),
            (PostNetwork::AppStore, "App Store", Some("WhatsApp"))
        );
        assert_eq!(card.media.len(), 2);
        let app = card.app.unwrap();
        assert_eq!(app.rating_tenths, Some(47));
        assert_eq!(app.rating_count, Some(19_141_251));
        assert_eq!(app.price.as_deref(), Some("Free"));
        assert_eq!(app.updated.as_deref(), Some("Dec 10, 2026"));
        assert_eq!(app.platforms, ["iPhone", "iPad", "Mac"]);
        assert_eq!(app.age_rating.as_deref(), Some("12+"));
        // Music and films aren't apps.
        assert!(apple_card("u", &json!({"results": [{"kind": "song", "trackName": "x"}]})).is_none());
    }

    #[test]
    fn flathub_apps() {
        let appstream = json!({"name": "Firefox", "summary": "Fast, Private & Safe Web Browser", "developer_name": "Mozilla",
            "icon": "https://dl.flathub.org/media/icons/128x128/org.mozilla.firefox.png", "project_license": "MPL-2.0",
            "categories": ["Network", "WebBrowser"], "releases": [{"timestamp": "1796169600", "version": "162.0"}],
            "screenshots": [{"sizes": [{"width": "624", "src": "https://dl.flathub.org/small.png"},
                {"width": "1248", "src": "https://dl.flathub.org/big.png"}, {"width": "2496", "src": "https://dl.flathub.org/huge.png"}]}],
            "metadata": {"flathub::verification::verified": true}});
        let card = flathub_card(
            "u",
            "org.mozilla.firefox",
            &appstream,
            Some(&json!({"installs_total": 12820561})),
        )
        .unwrap();
        assert_eq!(card.media[0].url, "https://dl.flathub.org/big.png");
        let app = card.app.unwrap();
        assert!(app.verified);
        assert_eq!(
            (app.version.as_deref(), app.updated.as_deref()),
            (Some("162.0"), Some("Dec 2, 2026"))
        );
        assert_eq!(app.installs, Some(12_820_561));
        assert_eq!(
            app.install.as_deref(),
            Some("flatpak install flathub org.mozilla.firefox")
        );
    }

    #[test]
    fn snaps() {
        let answer = json!({"name": "vlc", "snap": {"title": "VLC", "summary": "The ultimate media player", "license": "GPL-2.0+",
            "publisher": {"display-name": "VideoLAN", "validation": "verified"},
            "categories": [{"name": "photo-and-video"}],
            "media": [{"type": "icon", "url": "https://dashboard.snapcraft.io/vlc.png"}, {"type": "screenshot", "url": "https://dashboard.snapcraft.io/1.png"}]},
            "channel-map": [{"channel": {"risk": "edge", "released-at": "2026-12-01T00:00:00+00:00"}, "version": "4.0"},
                {"channel": {"risk": "stable", "released-at": "2026-09-22T13:42:44.025641+00:00"}, "version": "3.0.24"}]});
        let app = snap_card("u", "vlc", &answer).unwrap().app.unwrap();
        assert_eq!((app.developer.as_deref(), app.verified), (Some("VideoLAN"), true));
        assert_eq!(
            (app.version.as_deref(), app.updated.as_deref()),
            (Some("3.0.24"), Some("Sep 22, 2026"))
        );
        assert_eq!(app.categories, ["Photo and video"]);
        assert_eq!(app.install.as_deref(), Some("sudo snap install vlc"));
    }

    #[test]
    fn f_droid_and_izzy_pages() {
        let page = r#"<header class="package-header">
            <img class="package-icon" src="https://f-droid.org/repo/org.fdroid.fdroid/en-US/icon.png" alt="package icon" />
            <h3 class="package-name">
                F-Droid
            </h3>
            <div class="package-summary">
                The app store that respects freedom and privacy
            </div></header>
            <ul class="js_slide screenshot"><li class="js_slide screenshot"><img src="https://f-droid.org/repo/org.fdroid.fdroid/en-US/phoneScreenshots/01.png" alt="app screenshot" /></li></ul>
            <li class="package-link" id="author">Author: <a href="mailto:team@f-droid.org">
                F-Droid
            </a></li>
            <li class="package-link" id="license">License: <a href="https://spdx.org/licenses/GPL-3.0-or-later.html">GNU General Public License v3.0 or later</a></li>
            <div class="package-version-header"><a name="2.0.3"></a><b>Version 2.0.3</b> (2000053)
                <span class="suggested-badge">suggested</span>
                Added on Nov 06, 2026
            </div>"#;
        let card = fdroid_card("u", page).unwrap();
        assert_eq!(card.title.as_deref(), Some("F-Droid"));
        assert_eq!(card.text, "The app store that respects freedom and privacy");
        assert_eq!(card.media.len(), 1);
        let app = card.app.unwrap();
        assert_eq!(
            app.icon.as_deref(),
            Some("https://f-droid.org/repo/org.fdroid.fdroid/en-US/icon.png")
        );
        assert_eq!(
            (app.developer.as_deref(), app.version.as_deref(), app.updated.as_deref()),
            (Some("F-Droid"), Some("2.0.3"), Some("Nov 6, 2026"))
        );
        assert_eq!(app.license.as_deref(), Some("GNU General Public License v3.0 or later"));

        let page = "<META property=\"og:title\" content=\"„IzzyOnDroid (unofficial)“ – IzzyOnDroid Repository\" />
            <div id='summary' class='minor-details'>An unofficial client for IzzyOnDroid F-Droid Repository!</div>
            <tr><td><b>Author:</b></td><td><a href='/fdroid?author=sunilpaulmathew'>sunilpaulmathew</a></td></tr>
            <tr><td><b>License:</b></td><td><a href='/fdroid?license=GPL-3.0-or-later'>GPL-3.0-or-later</a></td></tr>
            <div id='desc'><img class='appicon' src='/fdroid/repo/x/en-US/icon.png' alt='icon' align='left'><p>Text</p></div>
            <div class='screenshots'><a href='/1.jpg'><img src='/fdroid/repo/x/1.jpg' alt='1.jpg'></a></div>
            <h4 class='toggle' toggle='pkg14'>Version v0.14 (2025-11-03) <a href='x'></a></h4>";
        let card = izzy_card("u", page).unwrap();
        assert_eq!(card.title.as_deref(), Some("IzzyOnDroid (unofficial)"));
        assert_eq!(card.media[0].url, "https://apt.izzysoft.de/fdroid/repo/x/1.jpg");
        let app = card.app.unwrap();
        assert_eq!(
            app.icon.as_deref(),
            Some("https://apt.izzysoft.de/fdroid/repo/x/en-US/icon.png")
        );
        assert_eq!(
            (app.version.as_deref(), app.updated.as_deref()),
            (Some("v0.14"), Some("Nov 3, 2025"))
        );
        assert_eq!(
            (app.developer.as_deref(), app.license.as_deref()),
            (Some("sunilpaulmathew"), Some("GPL-3.0-or-later"))
        );
    }

    #[test]
    fn homebrew_aur_open_vsx_and_jetbrains() {
        let formula = json!({"name": "wget", "desc": "Internet file retriever", "license": "GPL-3.0-or-later",
            "versions": {"stable": "1.25.0"}, "analytics": {"install": {"365d": {"wget": 317491, "wget --HEAD": 570}}}});
        let app = homebrew_card("u", false, &formula).unwrap().app.unwrap();
        assert_eq!((app.version.as_deref(), app.installs), (Some("1.25.0"), Some(317_491)));
        assert_eq!(app.install.as_deref(), Some("brew install wget"));
        let cask = json!({"token": "firefox", "name": ["Mozilla Firefox"], "desc": "Web browser", "version": "162.0",
            "analytics": {"install": {"365d": {"firefox": 213680}}}});
        let card = homebrew_card("u", true, &cask).unwrap();
        assert_eq!(card.title.as_deref(), Some("Mozilla Firefox"));
        assert_eq!(
            card.app.unwrap().install.as_deref(),
            Some("brew install --cask firefox")
        );

        let aur = json!({"results": [{"Name": "yay", "Version": "13.1.0-1", "Description": "Yet another yogurt.",
            "Maintainer": "jguer", "NumVotes": 2652, "LastModified": 1793196922, "License": ["GPL-3.0-or-later"], "OutOfDate": null}]});
        let app = aur_card("u", &aur).unwrap().app.unwrap();
        assert_eq!((app.votes, app.version.as_deref()), (Some(2652), Some("13.1.0-1")));
        assert_eq!(app.install.as_deref(), Some("yay -S yay"));
        let stale = json!({"results": [{"Name": "old", "Version": "1-1", "OutOfDate": 1700000000}]});
        assert_eq!(
            aur_card("u", &stale).unwrap().app.unwrap().version.as_deref(),
            Some("1-1 (out of date)")
        );

        let ext = json!({"namespace": "redhat", "name": "java", "displayName": "Language Support for Java(TM) by Red Hat",
            "description": "Java Linting", "version": "1.60.0", "averageRating": 5.0, "reviewCount": 16,
            "downloadCount": 49579688, "namespaceDisplayName": "Red Hat", "license": "EPL-2.0", "verified": true,
            "timestamp": "2026-12-11T08:17:13.363125Z", "files": {"icon": "https://open-vsx.org/icon.png"}});
        let app = open_vsx_card("u", &ext).unwrap().app.unwrap();
        assert_eq!(
            (app.rating_tenths, app.rating_count, app.installs),
            (Some(50), Some(16), Some(49_579_688))
        );
        assert_eq!(app.install.as_deref(), Some("codium --install-extension redhat.java"));

        let plugin = json!({"name": "IdeaVim", "preview": "Vim in your IDE.", "icon": "/files/164/icon/default.svg",
            "downloads": 22761670, "pricingModel": "FREE", "vendor": {"name": "JetBrains", "isVerified": true},
            "tags": [{"name": "Editor"}, {"name": "Keymap"}]});
        let rating = json!({"votes": {"5": 257, "4": 43, "3": 15, "1": 25, "2": 8}, "meanRating": 4.06624});
        let update = json!({"version": "2.49.1", "cdate": "1795175571000"});
        let app = jetbrains_card("u", &plugin, Some(&rating), Some(&update))
            .unwrap()
            .app
            .unwrap();
        assert_eq!(
            app.icon.as_deref(),
            Some("https://plugins.jetbrains.com/files/164/icon/default.svg")
        );
        assert_eq!((app.rating_tenths, app.rating_count), (Some(41), Some(348)));
        assert_eq!(
            (app.version.as_deref(), app.updated.as_deref()),
            (Some("2.49.1"), Some("Nov 20, 2026"))
        );
    }

    #[test]
    fn microsoft_store_apps() {
        let answer = json!({"Payload": {"Title": "Microsoft PowerToys", "PublisherName": "Microsoft Corporation",
            "AverageRating": 4.4, "RatingCount": 3661, "Price": 0.0, "DisplayPrice": "Free", "Categories": ["Developer tools"],
            "ShortDescription": "Utilities for power users.",
            "Images": [{"ImageType": "logo", "Url": "https://images-eds-ssl.xboxlive.com/logo"},
                {"ImageType": "screenshot", "Url": "https://images-eds-ssl.xboxlive.com/shot"}]}});
        let card = microsoft_app_card("u", "XP89DCGQ3K6VLD", &answer).unwrap();
        assert_eq!((card.site.as_str(), card.media.len()), ("Microsoft Store", 1));
        let app = card.app.unwrap();
        assert_eq!((app.rating_tenths, app.price.as_deref()), (Some(44), Some("Free")));
        assert_eq!(
            app.install.as_deref(),
            Some("winget install --id XP89DCGQ3K6VLD --source msstore")
        );
        assert!(microsoft_is_app(&json!({"ProductType": "Application"})));
        assert!(!microsoft_is_app(&json!({"ProductType": "Game"})));
    }

    /// Against the stores themselves; run by hand when one changes its API:
    /// `cargo test -p miscord-core app_stores_answer -- --ignored --nocapture`.
    #[tokio::test]
    #[ignore]
    async fn app_stores_answer() {
        let cards = crate::social_posts::PostCards::default();
        let keys = crate::social_posts::SiteKeys::default();
        for url in [
            "https://apps.apple.com/us/app/whatsapp-messenger/id310633997",
            "https://flathub.org/apps/org.mozilla.firefox",
            "https://snapcraft.io/vlc",
            "https://f-droid.org/en/packages/org.fdroid.fdroid/",
            "https://apt.izzysoft.de/fdroid/index/apk/in.sunilpaulmathew.izzyondroid",
            "https://formulae.brew.sh/formula/wget",
            "https://formulae.brew.sh/cask/firefox",
            "https://aur.archlinux.org/packages/yay",
            "https://open-vsx.org/extension/redhat/java",
            "https://plugins.jetbrains.com/plugin/164-ideavim",
            "https://apps.microsoft.com/detail/9WZDNCRFJ3TJ",
            "https://apps.microsoft.com/detail/XP89DCGQ3K6VLD",
        ] {
            let card = cards.card(url, &keys).await;
            let card = card.unwrap_or_else(|| panic!("no card for {url}"));
            let app = card.app.clone().unwrap_or_else(|| panic!("not an app: {url}"));
            println!(
                "{url}\n  {:?} · {:?} · {} shots\n  {app:?}",
                card.title,
                card.text,
                card.media.len()
            );
        }
    }
}
