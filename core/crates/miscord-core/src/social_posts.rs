//! Cards for links to posts on the open social networks: Bluesky, through
//! its public AppView, and Mastodon and the fediverse servers that speak its
//! API (Pleroma, Akkoma, GoToSocial), each through the post's own server; and
//! videos on PeerTube (through its server's API) and Streamable; and Reddit
//! and Imgur posts, through their APIs with a key the user brings; and
//! YouTube, Vimeo, TikTok, Spotify and SoundCloud, through their oEmbed; and
//! X posts, through FxTwitter (a third party, when the user lets it) or X's
//! own oEmbed, which only has the text; and Lemmy and PieFed, Misskey and
//! its forks through their APIs, and anything else on the fediverse
//! (Pixelfed) as ActivityPub. Links through the open-source sites that show
//! another's posts (Nitter, Invidious, Piped, Redlib, ProxiTok, Bluesky's
//! other apps) get the post's card. Asked
//! straight from the device without an account, as code cards are; answers
//! are kept for a while.

use std::collections::HashMap;
use std::net::IpAddr;
use std::sync::Mutex;
use std::time::{Duration, Instant};

use matrix_sdk::reqwest::{self, Url, redirect};
use serde::Serialize;
use serde_json::Value;

mod apps;
mod sites;
mod stores;
pub use apps::*;
pub use sites::*;
pub use stores::*;

const KEEP_FOR: Duration = Duration::from_secs(10 * 60);
const KEEP_MISSING_FOR: Duration = Duration::from_secs(2 * 60);

/// The most a post's answer may be.
const MAX_BYTES: usize = 2 << 20;

/// The most pictures and videos a card carries, and characters of text.
const MAX_MEDIA: usize = 10;
const MAX_TEXT: usize = 4000;

const BLUESKY_API: &str = "https://public.api.bsky.app/xrpc";

/// Where a post lives.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PostLink {
    /// `actor` is a handle or a DID; `rkey` the post's record key.
    Bluesky { actor: String, rkey: String },
    /// A post on a server with Mastodon's API, by that server's ID for it.
    Fediverse { host: String, id: String },
    /// A video on a PeerTube server, by its UUID or short UUID.
    PeerTube { host: String, id: String },
    /// A Streamable video, by its short code.
    Streamable { code: String },
    /// A Reddit post, by its ID (the part after `t3_`).
    Reddit { id: String },
    /// A Reddit share link (`/r/…/s/…`) or a bare `v.redd.it` video, which
    /// Reddit redirects to its post.
    RedditShare { url: String },
    /// An Imgur picture or album (a gallery post is an album).
    Imgur { id: String, album: bool },
    /// A video or song on a site that only allows its own player, described
    /// through its oEmbed: the link as the site's oEmbed wants it.
    Embed { site: EmbedSite, url: String },
    /// A post on X (Twitter), by its author's handle and its ID.
    X { user: String, id: String },
    /// A note on Misskey or a server that speaks its API (Sharkey,
    /// Firefish, Iceshrimp), by its ID.
    Misskey { host: String, id: String },
    /// A post or comment on Lemmy or PieFed, by that server's ID for it.
    Lemmy { host: String, id: String, comment: bool },
    /// A post anywhere else on the fediverse (Pixelfed's, say), asked for as
    /// ActivityPub, the way servers ask each other.
    ActivityPub { url: String },
    /// An Instagram post or reel, by its short code.
    Instagram { code: String, reel: bool },
    /// A game on Steam's store, by its app ID.
    SteamApp { id: String },
    /// A Steam Workshop item, by its ID.
    SteamWorkshop { id: String },
    /// A pin, by its ID.
    Pinterest { id: String },
    /// A deviation, as DeviantArt's oEmbed wants its link.
    DeviantArt { url: String },
    /// A Medal clip: its link, or a short one Medal redirects to it.
    Medal { url: String, short: bool },
    /// A Twitch clip or video: the link its player knows it by, and the
    /// channel, when the link says.
    Twitch {
        link: String,
        channel: Option<String>,
        clip: bool,
    },
    /// An album or track on Bandcamp.
    Bandcamp { url: String },
    /// A pixiv work, by its ID.
    Pixiv { id: String },
    /// A Tumblr post, by its blog and ID.
    Tumblr { blog: String, id: String },
    /// A game on a store besides Steam: what the store knows it by, and
    /// what else the link says (a locale, an itch.io creator).
    GameStore {
        store: GameStore,
        id: String,
        extra: Option<String>,
    },
    /// An app on an app store: what the store knows it by, and what else
    /// the link says (the App Store's country).
    AppStore {
        store: AppStore,
        id: String,
        extra: Option<String>,
    },
}

/// The sites whose links get a card from their oEmbed.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum EmbedSite {
    YouTube,
    Vimeo,
    TikTok,
    Spotify,
    SoundCloud,
}

impl EmbedSite {
    fn oembed(self, url: &str) -> String {
        let url = encode(url);
        match self {
            EmbedSite::YouTube => format!("https://www.youtube.com/oembed?format=json&url={url}"),
            EmbedSite::Vimeo => format!("https://vimeo.com/api/oembed.json?url={url}"),
            EmbedSite::TikTok => format!("https://www.tiktok.com/oembed?url={url}"),
            EmbedSite::Spotify => format!("https://open.spotify.com/oembed?url={url}"),
            EmbedSite::SoundCloud => format!("https://soundcloud.com/oembed?format=json&url={url}"),
        }
    }

    fn name(self) -> &'static str {
        match self {
            EmbedSite::YouTube => "YouTube",
            EmbedSite::Vimeo => "Vimeo",
            EmbedSite::TikTok => "TikTok",
            EmbedSite::Spotify => "Spotify",
            EmbedSite::SoundCloud => "SoundCloud",
        }
    }
}

/// A link to a YouTube, Vimeo, TikTok, Spotify or SoundCloud video or song,
/// as the site's oEmbed wants it.
fn embed_link(url: &Url, host: &str, parts: &[&str]) -> Option<PostLink> {
    let embed = |site, url: String| Some(PostLink::Embed { site, url });
    let youtube_id = |s: &str| s.len() == 11 && s.chars().all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_'));
    let digits = |s: &str| (1..=20).contains(&s.len()) && s.chars().all(|c| c.is_ascii_digit());
    match host {
        "youtube.com" | "www.youtube.com" | "m.youtube.com" | "music.youtube.com" => {
            let id = match parts {
                ["watch"] => url.query_pairs().find(|(k, _)| k == "v").map(|(_, v)| v.into_owned())?,
                ["shorts" | "live" | "embed", id] => (*id).to_owned(),
                _ => return None,
            };
            if !youtube_id(&id) {
                return None;
            }
            match parts {
                ["shorts", _] => embed(EmbedSite::YouTube, format!("https://www.youtube.com/shorts/{id}")),
                _ => embed(EmbedSite::YouTube, format!("https://www.youtube.com/watch?v={id}")),
            }
        }
        "youtu.be" => match parts {
            [id] if youtube_id(id) => embed(EmbedSite::YouTube, format!("https://www.youtube.com/watch?v={id}")),
            _ => None,
        },
        "vimeo.com" | "www.vimeo.com" | "player.vimeo.com" => {
            let id = match parts {
                [id] | ["video", id] | ["channels", _, id] | ["groups", _, "videos", id] => *id,
                _ => return None,
            };
            digits(id).then(|| PostLink::Embed {
                site: EmbedSite::Vimeo,
                url: format!("https://vimeo.com/{id}"),
            })
        }
        "tiktok.com" | "www.tiktok.com" | "m.tiktok.com" => match parts {
            [user, "video", id] if user.starts_with('@') && digits(id) => {
                embed(EmbedSite::TikTok, format!("https://www.tiktok.com/{user}/video/{id}"))
            }
            _ => None,
        },
        "open.spotify.com" => {
            // A country first, sometimes: /intl-de/track/….
            let parts = match parts {
                [intl, rest @ ..] if intl.starts_with("intl-") => rest,
                _ => parts,
            };
            match parts {
                [
                    kind @ ("track" | "album" | "playlist" | "episode" | "show" | "artist"),
                    id,
                ] if (10..=40).contains(&id.len()) && id.chars().all(|c| c.is_ascii_alphanumeric()) => {
                    embed(EmbedSite::Spotify, format!("https://open.spotify.com/{kind}/{id}"))
                }
                _ => None,
            }
        }
        "soundcloud.com" | "www.soundcloud.com" | "m.soundcloud.com" => {
            // Its own pages aren't someone's tracks.
            const PAGES: [&str; 12] = [
                "discover",
                "search",
                "you",
                "stream",
                "upload",
                "settings",
                "pages",
                "charts",
                "messages",
                "notifications",
                "people",
                "terms-of-use",
            ];
            let ok = |s: &str| !s.is_empty() && s.chars().all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_'));
            match parts {
                [user, track] | [user, "sets", track] if !PAGES.contains(user) && ok(user) && ok(track) => {
                    let path = parts.join("/");
                    embed(EmbedSite::SoundCloud, format!("https://soundcloud.com/{path}"))
                }
                _ => None,
            }
        }
        _ => None,
    }
}

/// A PeerTube video's ID: a UUID, or the 22-character short form.
fn is_video_id(s: &str) -> bool {
    let uuid = s.len() == 36
        && s.char_indices().all(|(i, c)| {
            if matches!(i, 8 | 13 | 18 | 23) {
                c == '-'
            } else {
                c.is_ascii_hexdigit()
            }
        });
    let short = (20..=24).contains(&s.len()) && s.chars().all(|c| c.is_ascii_alphanumeric());
    uuid || short
}

fn is_rkey(s: &str) -> bool {
    (1..=64).contains(&s.len())
        && s.chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | '.' | '~'))
}

fn is_actor(s: &str) -> bool {
    (3..=253).contains(&s.len())
        && s.contains(['.', ':'])
        && s.chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | '.' | ':' | '%'))
}

/// A host the device may ask about a post: a name, never an address, and
/// never this machine.
fn is_public_host(host: &str) -> bool {
    host.contains('.')
        && host.parse::<IpAddr>().is_err()
        && !host.starts_with('[')
        && !host.ends_with(".local")
        && !host.ends_with(".localhost")
        && !host.ends_with(".internal")
}

/// Open-source sites that show X's posts at X's addresses: FxTwitter's and
/// vxTwitter's fix-ups, and Nitter's instances.
const X_MIRRORS: [&str; 10] = [
    "fxtwitter.com",
    "fixupx.com",
    "vxtwitter.com",
    "fixvx.com",
    "twittpr.com",
    "xcancel.com",
    "nitter.net",
    "nitter.poast.org",
    "nitter.privacydev.net",
    "nitter.space",
];

/// Links to Instagram, Steam, Pinterest, DeviantArt, Medal, Twitch,
/// Bandcamp, pixiv and Tumblr.
fn site_link(url: &Url, host: &str, parts: &[&str]) -> Option<PostLink> {
    let digits = |s: &str, max: usize| (1..=max).contains(&s.len()) && s.chars().all(|c| c.is_ascii_digit());
    let word = |s: &str, max: usize| {
        (1..=max).contains(&s.len()) && s.chars().all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_'))
    };
    let query = |key: &str| url.query_pairs().find(|(k, _)| k == key).map(|(_, v)| v.into_owned());
    match host {
        "instagram.com" | "www.instagram.com" | "m.instagram.com" | "ddinstagram.com" | "www.ddinstagram.com"
        | "d.ddinstagram.com" | "kkinstagram.com" | "www.kkinstagram.com" => {
            let (kind, code) = match parts {
                [kind @ ("p" | "reel" | "reels" | "tv"), code, ..] | [_, kind @ ("p" | "reel"), code, ..] => (*kind, *code),
                _ => return None,
            };
            word(code, 40).then(|| PostLink::Instagram {
                code: code.to_owned(),
                reel: kind != "p",
            })
        }
        "store.steampowered.com" => match parts {
            ["app", id, ..] if digits(id, 10) => Some(PostLink::SteamApp { id: (*id).to_owned() }),
            _ => None,
        },
        "steamcommunity.com" => match parts {
            ["sharedfiles" | "workshop", "filedetails"] => {
                let id = query("id")?;
                digits(&id, 20).then_some(PostLink::SteamWorkshop { id })
            }
            _ => None,
        },
        "medal.tv" | "www.medal.tv" => match parts {
            ["games", game, "clips" | "clip", id, ..] if word(game, 80) && word(id, 40) => Some(PostLink::Medal {
                url: format!("https://medal.tv/games/{game}/clips/{id}"),
                short: false,
            }),
            ["clips" | "clip", id, ..] if word(id, 40) => Some(PostLink::Medal {
                url: format!("https://medal.tv/clips/{id}"),
                short: true,
            }),
            _ => None,
        },
        "clips.twitch.tv" => match parts {
            [slug] if word(slug, 100) && *slug != "embed" => Some(PostLink::Twitch {
                link: format!("https://clips.twitch.tv/{slug}"),
                channel: None,
                clip: true,
            }),
            _ => None,
        },
        "twitch.tv" | "www.twitch.tv" | "m.twitch.tv" => match parts {
            [channel, "clip", slug] if word(channel, 25) && word(slug, 100) => Some(PostLink::Twitch {
                link: format!("https://clips.twitch.tv/{slug}"),
                channel: Some((*channel).to_owned()),
                clip: true,
            }),
            ["videos", id] if digits(id, 20) => Some(PostLink::Twitch {
                link: format!("https://www.twitch.tv/videos/{id}"),
                channel: None,
                clip: false,
            }),
            _ => None,
        },
        "pixiv.net" | "www.pixiv.net" | "phixiv.net" | "www.phixiv.net" | "ppxiv.net" | "www.ppxiv.net" => {
            let id = match parts {
                ["artworks", id] | [_, "artworks", id] => (*id).to_owned(),
                ["member_illust.php"] => query("illust_id")?,
                _ => return None,
            };
            digits(&id, 12).then_some(PostLink::Pixiv { id })
        }
        "tumblr.com" | "www.tumblr.com" => match parts {
            [blog, id, ..] | ["blog", "view", blog, id, ..] if word(blog, 32) && digits(id, 24) && id.len() >= 6 => {
                Some(PostLink::Tumblr {
                    blog: (*blog).to_owned(),
                    id: (*id).to_owned(),
                })
            }
            _ => None,
        },
        "deviantart.com" | "www.deviantart.com" | "fxdeviantart.com" | "www.fxdeviantart.com" => match parts {
            [user, "art", slug] if word(user, 40) && word(slug, 200) && slug.rsplit('-').next().is_some_and(|i| digits(i, 12)) => {
                Some(PostLink::DeviantArt {
                    url: format!("https://www.deviantart.com/{user}/art/{slug}"),
                })
            }
            _ => None,
        },
        _ => {
            let sub = |suffix: &str| host.strip_suffix(suffix).filter(|s| word(s, 63));
            if let Some(blog) = sub(".tumblr.com") {
                return match parts {
                    ["post", id, ..] if digits(id, 24) => Some(PostLink::Tumblr {
                        blog: blog.to_owned(),
                        id: (*id).to_owned(),
                    }),
                    _ => None,
                };
            }
            if let Some(artist) = sub(".bandcamp.com") {
                return match parts {
                    [kind @ ("album" | "track"), slug] if word(slug, 200) && artist != "www" => Some(PostLink::Bandcamp {
                        url: format!("https://{artist}.bandcamp.com/{kind}/{slug}"),
                    }),
                    _ => None,
                };
            }
            if let Some(user) = sub(".deviantart.com") {
                return match parts {
                    ["art", slug] if word(slug, 200) && slug.rsplit('-').next().is_some_and(|i| digits(i, 12)) => {
                        Some(PostLink::DeviantArt {
                            url: format!("https://www.deviantart.com/{user}/art/{slug}"),
                        })
                    }
                    _ => None,
                };
            }
            // Pinterest's countries: pinterest.co.uk, de.pinterest.com, ….
            let labels: Vec<&str> = host.split('.').collect();
            let pinterest = labels.iter().position(|l| *l == "pinterest").is_some_and(|at| {
                let rest = labels.len() - at - 1;
                (1..=2).contains(&rest) && at <= 1
            });
            if pinterest {
                return match parts {
                    ["pin", id, ..] if word(id, 40) => Some(PostLink::Pinterest { id: (*id).to_owned() }),
                    _ => None,
                };
            }
            None
        }
    }
}

/// The post a link points at, when it's one Miscord makes a card for.
pub fn parse(url: &str) -> Option<PostLink> {
    let url = Url::parse(url).ok()?;
    if url.scheme() != "https" || url.port().is_some() {
        return None;
    }
    let host = url.host_str()?.to_lowercase();
    let parts: Vec<&str> = url.path_segments()?.filter(|s| !s.is_empty()).collect();
    if let Some(embed) = embed_link(&url, &host, &parts) {
        return Some(embed);
    }
    if matches!(
        host.as_str(),
        "x.com" | "www.x.com" | "mobile.x.com" | "twitter.com" | "www.twitter.com" | "mobile.twitter.com"
    ) || X_MIRRORS.contains(&host.as_str())
    {
        let digits = |s: &str| (1..=20).contains(&s.len()) && s.chars().all(|c| c.is_ascii_digit());
        let handle = |s: &str| (1..=15).contains(&s.len()) && s.chars().all(|c| c.is_ascii_alphanumeric() || c == '_');
        return match parts.as_slice() {
            // A post, its photos or video (/photo/1), or the handle-less /i/status/….
            [user, "status" | "statuses", id, ..] if handle(user) && digits(id) => Some(PostLink::X {
                user: (*user).to_owned(),
                id: (*id).to_owned(),
            }),
            ["i", "web", "status", id, ..] if digits(id) => Some(PostLink::X {
                user: "i".into(),
                id: (*id).to_owned(),
            }),
            _ => None,
        };
    }
    if host == "bsky.app" {
        return match parts.as_slice() {
            ["profile", actor, "post", rkey] if is_actor(actor) && is_rkey(rkey) => Some(PostLink::Bluesky {
                actor: (*actor).to_owned(),
                rkey: (*rkey).to_owned(),
            }),
            _ => None,
        };
    }
    if host == "streamable.com" || host == "www.streamable.com" {
        let code = match parts.as_slice() {
            [code] | ["e" | "o", code] => *code,
            _ => return None,
        };
        let ok = (3..=12).contains(&code.len()) && code.chars().all(|c| c.is_ascii_alphanumeric());
        return ok.then(|| PostLink::Streamable { code: code.to_owned() });
    }
    if let Some(link) = site_link(&url, &host, &parts).or_else(|| stores::store_link(&host, &parts)).or_else(|| apps::app_link(&host, &parts)) {
        return Some(link);
    }
    let code = |s: &str| (5..=16).contains(&s.len()) && s.chars().all(|c| c.is_ascii_alphanumeric());
    if host == "v.redd.it" {
        return match parts.as_slice() {
            [id] if code(id) => Some(PostLink::RedditShare {
                url: format!("https://v.redd.it/{id}"),
            }),
            _ => None,
        };
    }
    if matches!(host.as_str(), "reddit.com" | "www.reddit.com")
        && let ["r", sub, "s", share] = parts.as_slice()
    {
        let sub_ok = sub.chars().all(|c| c.is_ascii_alphanumeric() || c == '_');
        return (sub_ok && code(share)).then(|| PostLink::RedditShare {
            url: format!("https://www.reddit.com/r/{sub}/s/{share}"),
        });
    }
    if matches!(
        host.as_str(),
        "reddit.com" | "www.reddit.com" | "old.reddit.com" | "new.reddit.com" | "redd.it" | "rxddit.com" | "vxreddit.com"
    ) {
        let post_id = |s: &str| (4..=12).contains(&s.len()) && s.chars().all(|c| c.is_ascii_alphanumeric());
        let id = match parts.as_slice() {
            [id] if host == "redd.it" => *id,
            ["r", _, "comments", id, ..] | ["comments", id, ..] if host != "redd.it" => *id,
            _ => return None,
        };
        return post_id(id).then(|| PostLink::Reddit { id: id.to_lowercase() });
    }
    if host == "imgur.com" || host == "www.imgur.com" || host == "m.imgur.com" {
        // Imgur's IDs mix in capitals or digits, its own pages (/upload) don't.
        let image_id = |s: &str| {
            (5..=10).contains(&s.len())
                && s.chars().all(|c| c.is_ascii_alphanumeric())
                && s.chars().any(|c| c.is_ascii_uppercase() || c.is_ascii_digit())
        };
        // Newer addresses put the title first: /gallery/a-cat-on-a-shelf-AbC12.
        let last_word = |s: &'_ str| s.rsplit('-').next().unwrap_or(s).to_owned();
        let (id, album) = match parts.as_slice() {
            [id] if image_id(id) => ((*id).to_owned(), false),
            ["a" | "gallery", id] => (last_word(id), true),
            _ => return None,
        };
        return image_id(&id).then_some(PostLink::Imgur { id, album });
    }
    if !is_public_host(&host) {
        return None;
    }
    let digits = |s: &str| (1..=24).contains(&s.len()) && s.chars().all(|c| c.is_ascii_digit());
    let owned = |s: &str| s.to_owned();
    match parts.as_slice() {
        ["w", id] | ["videos", "watch", id] if is_video_id(id) => {
            return Some(PostLink::PeerTube { host, id: owned(id) });
        }
        // Bluesky's other apps, forks of its own, keep its addresses.
        ["profile", actor, "post", rkey] if is_actor(actor) && is_rkey(rkey) => {
            return Some(PostLink::Bluesky {
                actor: owned(actor),
                rkey: owned(rkey),
            });
        }
        // Invidious and Piped, which show YouTube's videos.
        ["watch"] => {
            let id = url.query_pairs().find(|(k, _)| k == "v")?.1;
            let ok = id.len() == 11 && id.chars().all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_'));
            return ok.then(|| PostLink::Embed {
                site: EmbedSite::YouTube,
                url: format!("https://www.youtube.com/watch?v={id}"),
            });
        }
        // ProxiTok, which shows TikTok's.
        [user, "video", id] if user.starts_with('@') && user.len() > 1 && digits(id) => {
            return Some(PostLink::Embed {
                site: EmbedSite::TikTok,
                url: format!("https://www.tiktok.com/{user}/video/{id}"),
            });
        }
        // Redlib, which shows Reddit's posts.
        ["r", _, "comments", id, ..] => {
            let ok = (4..=12).contains(&id.len()) && id.chars().all(|c| c.is_ascii_alphanumeric());
            return ok.then(|| PostLink::Reddit { id: id.to_lowercase() });
        }
        // Misskey and its forks.
        ["notes", id] if (8..=32).contains(&id.len()) && id.chars().all(|c| c.is_ascii_alphanumeric()) => {
            return Some(PostLink::Misskey { host, id: owned(id) });
        }
        // Lemmy, and PieFed's /c/community/p/123/a-title too.
        ["post", id] | ["c", _, "p", id, ..] if digits(id) => {
            return Some(PostLink::Lemmy {
                host,
                id: owned(id),
                comment: false,
            });
        }
        ["comment", id] if digits(id) => {
            return Some(PostLink::Lemmy {
                host,
                id: owned(id),
                comment: true,
            });
        }
        // Pixelfed.
        ["p", user, id] if !user.starts_with('@') && digits(id) => {
            return Some(PostLink::ActivityPub { url: url.to_string() });
        }
        ["i", "web", "post", id] if digits(id) => {
            return Some(PostLink::ActivityPub { url: url.to_string() });
        }
        _ => {}
    }
    let id = match parts.as_slice() {
        // Mastodon: /@user/123, and /@user@other.server/123 for a post from
        // elsewhere seen on this one; GoToSocial's /@user/statuses/01ABC….
        [user, id] if user.starts_with('@') && user.len() > 1 && digits(id) => *id,
        [user, "statuses", id] if user.starts_with('@') && is_rkey(id) => *id,
        // Mastodon's ActivityPub address for a post, and Pleroma's and
        // Akkoma's /notice/….
        ["users", _, "statuses", id] if digits(id) => *id,
        ["notice", id] if is_rkey(id) => *id,
        _ => return None,
    };
    Some(PostLink::Fediverse {
        host,
        id: id.to_owned(),
    })
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum PostNetwork {
    Bluesky,
    Fediverse,
    PeerTube,
    Streamable,
    Reddit,
    Imgur,
    YouTube,
    Vimeo,
    TikTok,
    Spotify,
    SoundCloud,
    X,
    Lemmy,
    Misskey,
    Instagram,
    Steam,
    Pinterest,
    DeviantArt,
    Medal,
    Twitch,
    Bandcamp,
    Pixiv,
    Tumblr,
    /// A game on a store besides Steam: `site` says which.
    GameStore,
    /// An app on an app store: `site` says which.
    AppStore,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum PostMediaKind {
    Image,
    Video,
    /// A short silent loop: Mastodon's GIFs, which are videos.
    Gif,
    Audio,
    /// A picture of a video or song that plays on its site: `url` is the link.
    Embed,
}

/// A picture, video or sound on a post.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct PostMedia {
    pub kind: PostMediaKind,
    /// The whole thing: a picture, a video file or an HLS playlist.
    pub url: String,
    /// A smaller picture of it, to show before it's opened or played.
    pub preview: Option<String>,
    pub alt: Option<String>,
    pub width: Option<u32>,
    pub height: Option<u32>,
    /// A video's length, when the site says.
    pub duration_secs: Option<u32>,
}

/// A post another one quotes.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct QuotedPost {
    pub author_name: String,
    pub author_handle: String,
    pub text: String,
}

/// What a card shows.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct PostCard {
    pub url: String,
    pub network: PostNetwork,
    /// "Bluesky", or the fediverse server's name.
    pub site: String,
    pub author_name: String,
    /// `@handle`, or `@user@server` on the fediverse.
    pub author_handle: String,
    pub author_avatar: Option<String>,
    pub text: String,
    /// A content warning the text sits behind.
    pub warning: Option<String>,
    /// The pictures and videos are marked sensitive (or labelled so on
    /// Bluesky), to be shown blurred until asked for.
    pub sensitive: bool,
    pub created_ms: Option<u64>,
    pub media: Vec<PostMedia>,
    pub quote: Option<QuotedPost>,
    pub replies: Option<u32>,
    pub reposts: Option<u32>,
    pub likes: Option<u32>,
    /// A video's title, over its description in `text`.
    pub title: Option<String>,
    pub views: Option<u32>,
    /// A game's store details: its price, sale and reviews (Steam).
    pub game: Option<GameInfo>,
    /// An app's store details: who makes it, its version, rating and installs.
    pub app: Option<AppInfo>,
}

fn text(v: &Value, key: &str) -> Option<String> {
    v.get(key)?
        .as_str()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

fn count(v: &Value, key: &str) -> Option<u32> {
    v.get(key)?.as_u64().and_then(|n| u32::try_from(n).ok())
}

fn time_ms(v: &Value, key: &str) -> Option<u64> {
    let ts: jiff::Timestamp = v.get(key)?.as_str()?.parse().ok()?;
    u64::try_from(ts.as_millisecond()).ok()
}

/// Only web addresses, for what the app will fetch.
fn web_url(v: &Value, key: &str) -> Option<String> {
    text(v, key).filter(|u| u.starts_with("https://"))
}

fn clip(s: &str) -> String {
    let s = s.trim();
    match s.char_indices().nth(MAX_TEXT) {
        Some((end, _)) => format!("{}…", &s[..end]),
        None => s.to_owned(),
    }
}

fn aspect(v: &Value) -> (Option<u32>, Option<u32>) {
    match v.get("aspectRatio") {
        Some(a) => (count(a, "width"), count(a, "height")),
        None => (None, None),
    }
}

/// The labels Bluesky's moderation puts on pictures that are blurred by default.
const BLUESKY_SENSITIVE: [&str; 5] = ["porn", "sexual", "nudity", "graphic-media", "gore"];

fn bluesky_media(view: &Value, media: &mut Vec<PostMedia>) {
    let kind = view.get("$type").and_then(Value::as_str).unwrap_or_default();
    let image = |i: &Value| {
        let (width, height) = aspect(i);
        Some(PostMedia {
            kind: PostMediaKind::Image,
            url: web_url(i, "fullsize")?,
            preview: web_url(i, "thumb").or_else(|| web_url(i, "thumbnail")),
            alt: text(i, "alt"),
            width,
            height,
            duration_secs: None,
        })
    };
    let video = |v: &Value| {
        let (width, height) = aspect(v);
        Some(PostMedia {
            kind: PostMediaKind::Video,
            url: web_url(v, "playlist")?,
            preview: web_url(v, "thumbnail"),
            alt: text(v, "alt"),
            width,
            height,
            duration_secs: None,
        })
    };
    match kind {
        "app.bsky.embed.images#view" => {
            for i in view.get("images").and_then(Value::as_array).into_iter().flatten() {
                media.extend(image(i));
            }
        }
        "app.bsky.embed.video#view" => media.extend(video(view)),
        "app.bsky.embed.gallery#view" => {
            for i in view.get("items").and_then(Value::as_array).into_iter().flatten() {
                media.extend(if i.get("playlist").is_some() {
                    video(i)
                } else {
                    image(i)
                });
            }
        }
        "app.bsky.embed.recordWithMedia#view" => {
            if let Some(m) = view.get("media") {
                bluesky_media(m, media);
            }
        }
        _ => {}
    }
}

/// The post a Bluesky post quotes, from its embed.
fn bluesky_quote(view: &Value) -> Option<QuotedPost> {
    let record = match view.get("$type").and_then(Value::as_str)? {
        "app.bsky.embed.record#view" => view.get("record")?,
        "app.bsky.embed.recordWithMedia#view" => view.pointer("/record/record")?,
        _ => return None,
    };
    if record.get("$type").and_then(Value::as_str) != Some("app.bsky.embed.record#viewRecord") {
        return None;
    }
    let author = record.get("author")?;
    let handle = text(author, "handle")?;
    Some(QuotedPost {
        author_name: text(author, "displayName").unwrap_or_else(|| handle.clone()),
        author_handle: format!("@{handle}"),
        text: clip(&record.get("value").and_then(|v| text(v, "text")).unwrap_or_default()),
    })
}

/// A post from Bluesky's `app.bsky.feed.getPosts`.
pub fn bluesky_card(url: &str, post: &Value) -> Option<PostCard> {
    let author = post.get("author")?;
    let handle = text(author, "handle")?;
    let record = post.get("record")?;
    let mut media = Vec::new();
    let embed = post.get("embed");
    if let Some(embed) = embed {
        bluesky_media(embed, &mut media);
    }
    media.truncate(MAX_MEDIA);
    let labelled = |v: &Value| {
        v.get("labels").and_then(Value::as_array).is_some_and(|labels| {
            labels.iter().any(|l| {
                l.get("val")
                    .and_then(Value::as_str)
                    .is_some_and(|v| BLUESKY_SENSITIVE.contains(&v))
            })
        })
    };
    Some(PostCard {
        url: url.to_owned(),
        network: PostNetwork::Bluesky,
        site: "Bluesky".into(),
        author_name: text(author, "displayName").unwrap_or_else(|| handle.clone()),
        author_handle: format!("@{handle}"),
        author_avatar: web_url(author, "avatar"),
        text: clip(&text(record, "text").unwrap_or_default()),
        warning: None,
        sensitive: labelled(post),
        created_ms: time_ms(record, "createdAt").or_else(|| time_ms(post, "indexedAt")),
        media,
        quote: embed.and_then(bluesky_quote),
        replies: count(post, "replyCount"),
        reposts: count(post, "repostCount"),
        likes: count(post, "likeCount"),
        title: None,
        views: None,
        game: None,
        app: None,
    })
}

/// A post's HTML (Mastodon's: paragraphs, line breaks, links and mentions) as
/// plain text. A link's hidden parts are left out and the shortened ones end
/// in "…", as Mastodon shows them.
pub fn html_text(html: &str) -> String {
    let mut out = String::new();
    // Inside a span to leave out, and how many tags deep inside it.
    let mut hidden = 0usize;
    let mut ellipsis = 0usize;
    let mut rest = html;
    while let Some(lt) = rest.find('<') {
        if hidden == 0 {
            out.push_str(&rest[..lt]);
        }
        let Some(gt) = rest[lt..].find('>') else {
            rest = "";
            break;
        };
        let tag = &rest[lt + 1..lt + gt];
        rest = &rest[lt + gt + 1..];
        let closing = tag.starts_with('/');
        let name: String = tag
            .trim_start_matches('/')
            .chars()
            .take_while(|c| c.is_ascii_alphanumeric())
            .collect::<String>()
            .to_ascii_lowercase();
        let self_closing = tag.ends_with('/') || matches!(name.as_str(), "br" | "img" | "hr");
        if hidden > 0 {
            if !self_closing {
                if closing {
                    hidden -= 1;
                } else {
                    hidden += 1;
                }
            }
            continue;
        }
        if ellipsis > 0 && !self_closing {
            if closing {
                ellipsis -= 1;
                if ellipsis == 0 {
                    out.push('…');
                }
            } else {
                ellipsis += 1;
            }
        }
        match (name.as_str(), closing) {
            ("br", _) => out.push('\n'),
            ("p", false) if !out.is_empty() => out.push_str("\n\n"),
            ("li", false) => out.push_str(if out.is_empty() { "• " } else { "\n• " }),
            ("span", false) if tag.contains("invisible") => hidden = 1,
            ("span", false) if tag.contains("ellipsis") && ellipsis == 0 => ellipsis = 1,
            _ => {}
        }
    }
    if hidden == 0 {
        out.push_str(rest);
    }
    decode_entities(out.trim())
}

fn decode_entities(s: &str) -> String {
    if !s.contains('&') {
        return s.to_owned();
    }
    let mut out = String::with_capacity(s.len());
    let mut rest = s;
    while let Some(amp) = rest.find('&') {
        out.push_str(&rest[..amp]);
        rest = &rest[amp..];
        let decoded = rest.find(';').filter(|semi| *semi <= 10).and_then(|semi| {
            let entity = &rest[1..semi];
            let c = match entity {
                "amp" => Some('&'),
                "lt" => Some('<'),
                "gt" => Some('>'),
                "quot" => Some('"'),
                "apos" => Some('\''),
                "nbsp" => Some('\u{a0}'),
                _ => entity
                    .strip_prefix("#x")
                    .or_else(|| entity.strip_prefix("#X"))
                    .and_then(|hex| u32::from_str_radix(hex, 16).ok())
                    .or_else(|| entity.strip_prefix('#').and_then(|dec| dec.parse().ok()))
                    .and_then(char::from_u32),
            }?;
            Some((c, semi))
        });
        match decoded {
            Some((c, semi)) => {
                out.push(c);
                rest = &rest[semi + 1..];
            }
            None => {
                out.push('&');
                rest = &rest[1..];
            }
        }
    }
    out.push_str(rest);
    out
}

fn fediverse_handle(account: &Value, host: &str) -> Option<String> {
    let acct = text(account, "acct")?;
    Some(if acct.contains('@') {
        format!("@{acct}")
    } else {
        format!("@{acct}@{host}")
    })
}

fn fediverse_media(attachment: &Value) -> Option<PostMedia> {
    let kind = match text(attachment, "type")?.as_str() {
        "image" => PostMediaKind::Image,
        "video" => PostMediaKind::Video,
        "gifv" => PostMediaKind::Gif,
        "audio" => PostMediaKind::Audio,
        _ => return None,
    };
    let original = attachment.pointer("/meta/original");
    Some(PostMedia {
        kind,
        url: web_url(attachment, "url").or_else(|| web_url(attachment, "remote_url"))?,
        preview: web_url(attachment, "preview_url"),
        alt: text(attachment, "description"),
        width: original.and_then(|o| count(o, "width")),
        height: original.and_then(|o| count(o, "height")),
        duration_secs: None,
    })
}

/// A post from Mastodon's `GET /api/v1/statuses/:id`; a boost is shown as
/// the post it boosts.
pub fn fediverse_card(url: &str, host: &str, status: &Value) -> Option<PostCard> {
    let status = match status.get("reblog") {
        Some(boosted) if boosted.is_object() => boosted,
        _ => status,
    };
    let account = status.get("account")?;
    let handle = fediverse_handle(account, host)?;
    let media = status
        .get("media_attachments")
        .and_then(Value::as_array)
        .map(|all| all.iter().filter_map(fediverse_media).take(MAX_MEDIA).collect())
        .unwrap_or_default();
    // Mastodon 4.5's quotes, when the quoted post may be shown.
    let quote = status
        .get("quote")
        .filter(|q| q.get("state").and_then(Value::as_str) == Some("accepted"))
        .and_then(|q| q.get("quoted_status"))
        .and_then(|q| {
            let account = q.get("account")?;
            let handle = fediverse_handle(account, host)?;
            Some(QuotedPost {
                author_name: text(account, "display_name")
                    .unwrap_or_else(|| text(account, "username").unwrap_or_default()),
                author_handle: handle,
                text: clip(&html_text(&text(q, "content").unwrap_or_default())),
            })
        });
    Some(PostCard {
        url: url.to_owned(),
        network: PostNetwork::Fediverse,
        site: host.to_owned(),
        author_name: text(account, "display_name").unwrap_or_else(|| text(account, "username").unwrap_or_default()),
        author_handle: handle,
        author_avatar: web_url(account, "avatar"),
        text: clip(&html_text(&text(status, "content").unwrap_or_default())),
        warning: text(status, "spoiler_text"),
        sensitive: status.get("sensitive").and_then(Value::as_bool).unwrap_or(false),
        created_ms: time_ms(status, "created_at"),
        media,
        quote,
        replies: count(status, "replies_count"),
        reposts: count(status, "reblogs_count"),
        likes: count(status, "favourites_count"),
        title: None,
        views: None,
        game: None,
        app: None,
    })
}

/// The most of a video's description a card shows.
const MAX_DESCRIPTION: usize = 300;

/// A PeerTube address on the server that answered, made whole.
fn on_host(host: &str, path: Option<String>) -> Option<String> {
    let path = path?;
    if path.starts_with("https://") {
        Some(path)
    } else if path.starts_with('/') {
        Some(format!("https://{host}{path}"))
    } else {
        None
    }
}

/// A video from PeerTube's `GET /api/v1/videos/:id`, played from its HLS
/// playlist, or else its largest file up to 1080p.
pub fn peertube_card(url: &str, host: &str, video: &Value) -> Option<PostCard> {
    let title = text(video, "name")?;
    let hls = video
        .get("streamingPlaylists")
        .and_then(Value::as_array)
        .and_then(|lists| lists.iter().find_map(|p| web_url(p, "playlistUrl")));
    let file = || {
        video
            .get("files")
            .and_then(Value::as_array)?
            .iter()
            .filter_map(|f| {
                let height = f.pointer("/resolution/id").and_then(Value::as_u64)?;
                (1..=1080).contains(&height).then_some((height, web_url(f, "fileUrl")?))
            })
            .max_by_key(|(height, _)| *height)
            .map(|(_, url)| url)
    };
    let stream = hls.or_else(file)?;
    let preview = on_host(host, text(video, "previewPath")).or_else(|| on_host(host, text(video, "thumbnailPath")));
    let account = video.get("account");
    let channel = video.get("channel");
    let owner = channel.or(account)?;
    let name = text(owner, "name")?;
    let owner_host = text(owner, "host").unwrap_or_else(|| host.to_owned());
    // The smallest picture of the channel (or account) that's at least 48 pixels.
    let avatar = [channel, account].into_iter().flatten().find_map(|o| {
        o.get("avatars")
            .and_then(Value::as_array)?
            .iter()
            .filter(|a| count(a, "width").unwrap_or(0) >= 48)
            .min_by_key(|a| count(a, "width").unwrap_or(u32::MAX))
            .and_then(|a| web_url(a, "fileUrl").or_else(|| on_host(host, text(a, "path"))))
    });
    let description = text(video, "description").unwrap_or_default();
    let description = match description.char_indices().nth(MAX_DESCRIPTION) {
        Some((end, _)) => format!("{}…", description[..end].trim_end()),
        None => description,
    };
    // PeerTube gives an aspect ratio rather than a size.
    let (width, height) = match video.get("aspectRatio").and_then(Value::as_f64) {
        Some(ratio) if ratio > 0.0 => (Some((720.0 * ratio).round() as u32), Some(720)),
        _ => (None, None),
    };
    Some(PostCard {
        url: url.to_owned(),
        network: PostNetwork::PeerTube,
        site: host.to_owned(),
        author_name: text(owner, "displayName").unwrap_or_else(|| name.clone()),
        author_handle: format!("@{name}@{owner_host}"),
        author_avatar: avatar,
        text: description,
        warning: None,
        sensitive: video.get("nsfw").and_then(Value::as_bool).unwrap_or(false),
        created_ms: time_ms(video, "publishedAt"),
        media: vec![PostMedia {
            kind: PostMediaKind::Video,
            url: stream,
            preview,
            alt: Some(title.clone()),
            width,
            height,
            duration_secs: count(video, "duration").filter(|d| *d > 0),
        }],
        quote: None,
        replies: None,
        reposts: None,
        likes: count(video, "likes"),
        title: Some(title),
        views: count(video, "views"),
        game: None,
        app: None,
    })
}

/// Streamable's addresses, which sometimes come as `//cdn…` or `https:https://cdn…`.
fn streamable_url(s: Option<String>) -> Option<String> {
    let s = s?;
    let rest = s.trim_start_matches("https:").trim_start_matches("http:");
    let rest = rest.strip_prefix("//")?;
    Some(format!("https://{rest}"))
}

/// A video from Streamable's `GET https://api.streamable.com/videos/:code`;
/// none until it's done processing.
pub fn streamable_card(url: &str, video: &Value) -> Option<PostCard> {
    if video.get("status").and_then(Value::as_u64) != Some(2) {
        return None;
    }
    let files = video.get("files")?;
    let file = ["mp4", "mp4-mobile"].iter().find_map(|k| {
        let f = files.get(*k)?;
        Some((streamable_url(text(f, "url"))?, f))
    });
    let (stream, file) = file?;
    let title = text(video, "title");
    let duration = file.get("duration").and_then(Value::as_f64).filter(|d| *d > 0.0);
    Some(PostCard {
        url: url.to_owned(),
        network: PostNetwork::Streamable,
        site: "Streamable".into(),
        author_name: String::new(),
        author_handle: String::new(),
        author_avatar: None,
        text: String::new(),
        warning: None,
        sensitive: false,
        created_ms: None,
        media: vec![PostMedia {
            kind: PostMediaKind::Video,
            url: stream,
            preview: streamable_url(text(video, "thumbnail_url")),
            alt: title.clone(),
            width: count(file, "width").filter(|w| *w > 0),
            height: count(file, "height").filter(|h| *h > 0),
            duration_secs: duration.map(|d| d.round() as u32),
        }],
        quote: None,
        replies: None,
        reposts: None,
        likes: None,
        title,
        views: None,
        game: None,
        app: None,
    })
}

/// A Reddit post from `GET /api/info?id=t3_…&raw_json=1`'s listing child:
/// its picture, gallery or video (with sound, from its HLS playlist), and
/// a crosspost's from the post it shares.
pub fn reddit_card(url: &str, post: &Value) -> Option<PostCard> {
    let title = text(post, "title")?;
    let shared = post
        .get("crosspost_parent_list")
        .and_then(Value::as_array)
        .and_then(|l| l.first());
    let source = shared.unwrap_or(post);
    let mut media = Vec::new();
    if let Some(video) = source
        .pointer("/media/reddit_video")
        .or_else(|| source.pointer("/secure_media/reddit_video"))
    {
        if let Some(stream) = web_url(video, "hls_url").or_else(|| web_url(video, "fallback_url")) {
            media.push(PostMedia {
                kind: PostMediaKind::Video,
                url: stream,
                preview: source
                    .pointer("/preview/images/0/source")
                    .and_then(|s| web_url(s, "url")),
                alt: Some(title.clone()),
                width: count(video, "width"),
                height: count(video, "height"),
                duration_secs: count(video, "duration"),
            });
        }
    } else if let (Some(items), Some(meta)) = (
        source.pointer("/gallery_data/items").and_then(Value::as_array),
        source.get("media_metadata"),
    ) {
        for item in items.iter().take(MAX_MEDIA) {
            let Some(m) = item.get("media_id").and_then(Value::as_str).and_then(|id| meta.get(id)) else {
                continue;
            };
            if m.get("status").and_then(Value::as_str) != Some("valid") {
                continue;
            }
            let Some(big) = m.get("s") else { continue };
            // Animated ones carry an mp4; pictures a `u`.
            let (kind, full) = match web_url(big, "mp4") {
                Some(mp4) => (PostMediaKind::Gif, mp4),
                None => match web_url(big, "u").or_else(|| web_url(big, "gif")) {
                    Some(u) => (PostMediaKind::Image, u),
                    None => continue,
                },
            };
            let preview = m
                .get("p")
                .and_then(Value::as_array)
                .and_then(|sizes| sizes.iter().rfind(|p| count(p, "x").unwrap_or(0) <= 640))
                .and_then(|p| web_url(p, "u"));
            media.push(PostMedia {
                kind,
                url: full,
                preview,
                alt: text(item, "caption"),
                width: count(big, "x"),
                height: count(big, "y"),
                duration_secs: None,
            });
        }
    } else if text(source, "post_hint").as_deref() == Some("image")
        && let Some(full) = web_url(source, "url_overridden_by_dest").or_else(|| web_url(source, "url"))
    {
        let picture = source.pointer("/preview/images/0");
        let src = picture.and_then(|p| p.get("source"));
        // A GIF's preview carries an mp4 of it.
        let mp4 = picture
            .and_then(|p| p.pointer("/variants/mp4/source"))
            .and_then(|v| web_url(v, "url"));
        media.push(PostMedia {
            kind: if mp4.is_some() {
                PostMediaKind::Gif
            } else {
                PostMediaKind::Image
            },
            url: mp4.unwrap_or(full),
            preview: picture
                .and_then(|p| p.get("resolutions"))
                .and_then(Value::as_array)
                .and_then(|sizes| sizes.iter().rfind(|r| count(r, "width").unwrap_or(0) <= 640))
                .and_then(|r| web_url(r, "url"))
                .or_else(|| src.and_then(|s| web_url(s, "url"))),
            alt: Some(title.clone()),
            width: src.and_then(|s| count(s, "width")),
            height: src.and_then(|s| count(s, "height")),
            duration_secs: None,
        });
    }
    let body = text(post, "selftext").unwrap_or_default();
    let body = match body.char_indices().nth(MAX_DESCRIPTION * 2) {
        Some((end, _)) => format!("{}…", body[..end].trim_end()),
        None => body,
    };
    let created = post
        .get("created_utc")
        .and_then(Value::as_f64)
        .filter(|t| *t > 0.0)
        .map(|t| (t * 1000.0) as u64);
    Some(PostCard {
        url: url.to_owned(),
        network: PostNetwork::Reddit,
        site: "Reddit".into(),
        author_name: text(post, "subreddit_name_prefixed").unwrap_or_else(|| "Reddit".into()),
        author_handle: text(post, "author").map(|a| format!("u/{a}")).unwrap_or_default(),
        author_avatar: None,
        text: body,
        warning: post
            .get("spoiler")
            .and_then(Value::as_bool)
            .unwrap_or(false)
            .then(|| "Spoiler".to_owned()),
        sensitive: post.get("over_18").and_then(Value::as_bool).unwrap_or(false),
        created_ms: created,
        media,
        quote: None,
        replies: count(post, "num_comments"),
        reposts: None,
        likes: post
            .get("score")
            .and_then(Value::as_i64)
            .and_then(|n| u32::try_from(n).ok()),
        title: Some(title),
        views: None,
        game: None,
        app: None,
    })
}

fn imgur_media(image: &Value) -> Option<PostMedia> {
    let link = web_url(image, "link")?;
    let animated = image.get("animated").and_then(Value::as_bool).unwrap_or(false);
    let mp4 = web_url(image, "mp4");
    let kind = match (text(image, "type").as_deref(), &mp4) {
        (Some(t), _) if t.starts_with("video/") => PostMediaKind::Video,
        (_, Some(_)) if animated => PostMediaKind::Gif,
        _ => PostMediaKind::Image,
    };
    let url = match kind {
        PostMediaKind::Image => link,
        _ => mp4.unwrap_or(link),
    };
    // Imgur's sizes are the same address with a letter on the name: `l` is 640 pixels.
    let id = text(image, "id");
    let preview = id.map(|id| format!("https://i.imgur.com/{id}l.jpg"));
    Some(PostMedia {
        kind,
        url,
        preview,
        alt: text(image, "description").or_else(|| text(image, "title")),
        width: count(image, "width"),
        height: count(image, "height"),
        duration_secs: None,
    })
}

/// An Imgur picture (`GET /3/image/:id`) or album (`GET /3/album/:id`),
/// from the answer's `data`.
pub fn imgur_card(url: &str, data: &Value) -> Option<PostCard> {
    let media: Vec<PostMedia> = match data.get("images").and_then(Value::as_array) {
        Some(images) => images.iter().filter_map(imgur_media).take(MAX_MEDIA).collect(),
        None => imgur_media(data).into_iter().collect(),
    };
    if media.is_empty() {
        return None;
    }
    let is_album = data.get("images").is_some();
    Some(PostCard {
        url: url.to_owned(),
        network: PostNetwork::Imgur,
        site: "Imgur".into(),
        author_name: text(data, "account_url").unwrap_or_default(),
        author_handle: String::new(),
        author_avatar: None,
        // A single picture's description is its alt text.
        text: if is_album {
            clip(&text(data, "description").unwrap_or_default())
        } else {
            String::new()
        },
        warning: None,
        sensitive: data.get("nsfw").and_then(Value::as_bool).unwrap_or(false),
        created_ms: data.get("datetime").and_then(Value::as_u64).map(|t| t * 1000),
        media,
        quote: None,
        replies: None,
        reposts: None,
        likes: None,
        title: text(data, "title"),
        views: count(data, "views"),
        game: None,
        app: None,
    })
}

/// A video or song from its site's oEmbed answer: a picture of it to open on
/// the site, its title, and who made it. The card opens [url], the link as
/// posted; its picture carries [link], the tidied one (embed_link's), which
/// is what the app knows the site's player by: a posted link has share
/// codes (`?si=`), times and other forms (youtu.be, m.youtube.com) besides.
pub fn embed_card(url: &str, link: &str, site: EmbedSite, oembed: &Value) -> Option<PostCard> {
    let title = text(oembed, "title")?;
    let thumbnail = web_url(oembed, "thumbnail_url")?;
    // YouTube's thumbnails are 4:3 with bars; the video is 16:9.
    let (width, height) = match site {
        EmbedSite::YouTube => (Some(1280), Some(720)),
        _ => (count(oembed, "thumbnail_width"), count(oembed, "thumbnail_height")),
    };
    let description = text(oembed, "description").map(|d| html_text(&d)).unwrap_or_default();
    let description = match description.char_indices().nth(MAX_DESCRIPTION) {
        Some((end, _)) => format!("{}…", description[..end].trim_end()),
        None => description,
    };
    Some(PostCard {
        url: url.to_owned(),
        network: match site {
            EmbedSite::YouTube => PostNetwork::YouTube,
            EmbedSite::Vimeo => PostNetwork::Vimeo,
            EmbedSite::TikTok => PostNetwork::TikTok,
            EmbedSite::Spotify => PostNetwork::Spotify,
            EmbedSite::SoundCloud => PostNetwork::SoundCloud,
        },
        site: site.name().into(),
        author_name: text(oembed, "author_name").unwrap_or_default(),
        author_handle: text(oembed, "author_unique_id")
            .map(|h| format!("@{h}"))
            .unwrap_or_default(),
        author_avatar: None,
        text: description,
        warning: None,
        sensitive: false,
        created_ms: None,
        media: vec![PostMedia {
            kind: PostMediaKind::Embed,
            url: link.to_owned(),
            preview: Some(thumbnail),
            alt: Some(title.clone()),
            width,
            height,
            duration_secs: count(oembed, "duration").filter(|d| *d > 0),
        }],
        quote: None,
        replies: None,
        reposts: None,
        likes: None,
        title: Some(title),
        views: None,
        game: None,
        app: None,
    })
}

/// When X made a post, from its ID (a snowflake, since late 2010).
fn x_post_ms(id: &str) -> Option<u64> {
    const EPOCH_MS: u64 = 1_288_834_974_657;
    let id: u64 = id.parse().ok()?;
    // The older, counted IDs say nothing of when.
    (id >= 1 << 40).then(|| (id >> 22) + EPOCH_MS)
}

/// An X post from X's oEmbed answer: who wrote it and what it says. The
/// answer has no pictures, so links to them are left out of the text.
pub fn x_card(url: &str, id: &str, oembed: &Value) -> Option<PostCard> {
    let html = text(oembed, "html")?;
    let open = html.find("<p")?;
    let start = open + html[open..].find('>')? + 1;
    let end = start + html[start..].find("</p>")?;
    let body = html_text(&html[start..end]);
    let body = body
        .lines()
        .map(|line| {
            line.split(' ')
                .filter(|word| !word.starts_with("pic.twitter.com/") && !word.starts_with("pic.x.com/"))
                .collect::<Vec<_>>()
                .join(" ")
        })
        .collect::<Vec<_>>()
        .join("\n");
    // After the text: "&mdash; Name (@handle) <a …>date</a>".
    let signature = html_text(&html[end..]);
    let author_handle = signature
        .rfind("(@")
        .and_then(|at| {
            let handle = &signature[at + 1..];
            Some(handle[..handle.find(')')?].to_owned())
        })
        .unwrap_or_default();
    let author_name = text(oembed, "author_name").unwrap_or_default();
    if author_name.is_empty() && body.trim().is_empty() {
        return None;
    }
    Some(PostCard {
        url: url.to_owned(),
        network: PostNetwork::X,
        site: "X".into(),
        author_name,
        author_handle,
        author_avatar: None,
        text: clip(body.trim()),
        warning: None,
        sensitive: false,
        created_ms: x_post_ms(id),
        media: Vec::new(),
        quote: None,
        replies: None,
        reposts: None,
        likes: None,
        title: None,
        views: None,
        game: None,
        app: None,
    })
}

/// The best way to play an X video: its HLS stream, else its largest MP4 up
/// to 1080p.
fn fx_video_url(video: &Value) -> Option<String> {
    let formats = video.get("formats").and_then(Value::as_array);
    let hls = formats.into_iter().flatten().find(|f| {
        f.get("container").and_then(Value::as_str) == Some("m3u8")
    });
    if let Some(url) = hls.and_then(|f| web_url(f, "url")) {
        return Some(url);
    }
    formats
        .into_iter()
        .flatten()
        .filter(|f| f.get("container").and_then(Value::as_str) == Some("mp4"))
        .filter(|f| {
            // The size is in the address: …/vid/avc1/1280x720/….
            let url = f.get("url").and_then(Value::as_str).unwrap_or_default();
            let small_side = url
                .split('/')
                .find_map(|part| {
                    let (w, h) = part.split_once('x')?;
                    Some(w.parse::<u32>().ok()?.min(h.parse::<u32>().ok()?))
                })
                .unwrap_or(0);
            small_side <= 1080
        })
        .max_by_key(|f| f.get("bitrate").and_then(Value::as_u64).unwrap_or(0))
        .and_then(|f| web_url(f, "url"))
        .or_else(|| web_url(video, "url"))
}

/// A picture on X's server at another size: `orig` may be many megabytes.
fn x_picture(url: &str, size: &str) -> String {
    match url.split_once("?name=") {
        Some((base, _)) => format!("{base}?name={size}"),
        None => url.to_owned(),
    }
}

fn fx_media(item: &Value) -> Option<PostMedia> {
    let (width, height) = (count(item, "width"), count(item, "height"));
    let thumbnail = web_url(item, "thumbnail_url");
    let duration = item.get("duration").and_then(Value::as_f64).map(|d| d.round() as u32);
    match item.get("type")?.as_str()? {
        "photo" => {
            let url = web_url(item, "url")?;
            Some(PostMedia {
                kind: PostMediaKind::Image,
                preview: Some(x_picture(&url, "medium")),
                url: x_picture(&url, "large"),
                alt: text(item, "altText"),
                width,
                height,
                duration_secs: None,
            })
        }
        "video" => Some(PostMedia {
            kind: PostMediaKind::Video,
            url: fx_video_url(item)?,
            preview: thumbnail,
            alt: text(item, "altText"),
            width,
            height,
            duration_secs: duration.filter(|d| *d > 0),
        }),
        // X's GIFs are short silent MP4s.
        "gif" => Some(PostMedia {
            kind: PostMediaKind::Gif,
            url: web_url(item, "url")?,
            preview: thumbnail,
            alt: text(item, "altText"),
            width,
            height,
            duration_secs: None,
        }),
        _ => None,
    }
}

/// An X post from FxTwitter's answer (its API's `status`): the author, the
/// text, pictures, video, a quoted post and the counts.
pub fn fx_twitter_card(url: &str, status: &Value) -> Option<PostCard> {
    if status.get("type").and_then(Value::as_str) != Some("status") {
        return None;
    }
    let author = status.get("author")?;
    let handle = text(author, "screen_name")?;
    let media = status
        .pointer("/media/all")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(fx_media)
        .take(MAX_MEDIA)
        .collect();
    let quote = status
        .get("quote")
        .filter(|q| q.get("type").and_then(Value::as_str) == Some("status"))
        .and_then(|q| {
            let author = q.get("author")?;
            Some(QuotedPost {
                author_name: text(author, "name").unwrap_or_default(),
                author_handle: format!("@{}", text(author, "screen_name")?),
                text: clip(&text(q, "text").unwrap_or_default()),
            })
        });
    Some(PostCard {
        url: url.to_owned(),
        network: PostNetwork::X,
        site: "X".into(),
        author_name: text(author, "name").unwrap_or_else(|| handle.clone()),
        author_handle: format!("@{handle}"),
        author_avatar: web_url(author, "avatar_url"),
        text: clip(&text(status, "text").unwrap_or_default()),
        warning: None,
        sensitive: status.get("possibly_sensitive").and_then(Value::as_bool).unwrap_or(false),
        created_ms: status
            .get("created_timestamp")
            .and_then(Value::as_u64)
            .map(|s| s * 1000),
        media,
        quote,
        replies: count(status, "replies"),
        reposts: count(status, "reposts").or_else(|| count(status, "retweets")),
        likes: count(status, "likes"),
        title: None,
        views: count(status, "views"),
        game: None,
        app: None,
    })
}

/// A picture, video or sound by its MIME type.
fn media_kind(mime: &str) -> Option<PostMediaKind> {
    match mime.split('/').next()? {
        "image" => Some(PostMediaKind::Image),
        "video" => Some(PostMediaKind::Video),
        "audio" => Some(PostMediaKind::Audio),
        _ => None,
    }
}

fn misskey_handle(user: &Value, host: &str) -> Option<String> {
    let name = text(user, "username")?;
    Some(format!("@{name}@{}", text(user, "host").unwrap_or_else(|| host.to_owned())))
}

fn misskey_name(user: &Value) -> String {
    text(user, "name").unwrap_or_else(|| text(user, "username").unwrap_or_default())
}

/// A note from Misskey's `POST /api/notes/show`; a renote with nothing of
/// its own is shown as the note it renotes, one with words as a quote.
pub fn misskey_card(url: &str, host: &str, note: &Value) -> Option<PostCard> {
    let files = |n: &Value| n.get("files").and_then(Value::as_array).cloned().unwrap_or_default();
    let renote = note.get("renote").filter(|r| r.is_object());
    let note = match renote {
        Some(r) if text(note, "text").is_none() && files(note).is_empty() => r,
        _ => note,
    };
    let quote = match renote {
        Some(r) if !std::ptr::eq(r, note) => r.get("user").and_then(|user| {
            Some(QuotedPost {
                author_name: misskey_name(user),
                author_handle: misskey_handle(user, host)?,
                text: clip(&text(r, "text").unwrap_or_default()),
            })
        }),
        _ => None,
    };
    let user = note.get("user")?;
    let files = files(note);
    let media = files
        .iter()
        .filter_map(|f| {
            let props = f.get("properties");
            Some(PostMedia {
                kind: media_kind(&text(f, "type")?)?,
                url: web_url(f, "url")?,
                preview: web_url(f, "thumbnailUrl"),
                alt: text(f, "comment"),
                width: props.and_then(|p| count(p, "width")),
                height: props.and_then(|p| count(p, "height")),
                duration_secs: None,
            })
        })
        .take(MAX_MEDIA)
        .collect();
    Some(PostCard {
        url: url.to_owned(),
        network: PostNetwork::Misskey,
        site: host.to_owned(),
        author_name: misskey_name(user),
        author_handle: misskey_handle(user, host)?,
        author_avatar: web_url(user, "avatarUrl"),
        text: clip(&text(note, "text").unwrap_or_default()),
        warning: text(note, "cw"),
        sensitive: files.iter().any(|f| f.get("isSensitive").and_then(Value::as_bool) == Some(true)),
        created_ms: time_ms(note, "createdAt"),
        media,
        quote,
        replies: count(note, "repliesCount"),
        reposts: count(note, "renoteCount"),
        likes: count(note, "reactionCount"),
        title: None,
        views: None,
        game: None,
        app: None,
    })
}

/// Lemmy's times, which older servers send without their `Z`.
fn lemmy_time(v: &Value, key: &str) -> Option<u64> {
    time_ms(v, key).or_else(|| {
        let ts: jiff::Timestamp = format!("{}Z", v.get(key)?.as_str()?).parse().ok()?;
        u64::try_from(ts.as_millisecond()).ok()
    })
}

fn host_of(address: Option<String>) -> Option<String> {
    Url::parse(&address?).ok()?.host_str().map(str::to_owned)
}

/// `@name@server` for a Lemmy person, `!name@server` for a community.
fn lemmy_handle(sigil: char, actor: &Value, host: &str) -> Option<String> {
    let name = text(actor, "name").or_else(|| text(actor, "user_name"))?;
    let home = host_of(text(actor, "actor_id").or_else(|| text(actor, "ap_id"))).unwrap_or_else(|| host.to_owned());
    Some(format!("{sigil}{name}@{home}"))
}

/// A Lemmy (or PieFed) post's or comment's score, from its counts, or the
/// thing itself on newer servers.
fn lemmy_count(view: &Value, thing: &str, key: &str) -> Option<u32> {
    view.get("counts")
        .and_then(|c| count(c, key))
        .or_else(|| view.get(thing).and_then(|t| count(t, key)))
}

fn non_negative(view: &Value, thing: &str) -> Option<u32> {
    let score = |v: &Value| v.get("score").and_then(Value::as_i64);
    let n = view
        .get("counts")
        .and_then(score)
        .or_else(|| view.get(thing).and_then(score))?;
    Some(u32::try_from(n.max(0)).unwrap_or(u32::MAX))
}

/// A Lemmy post from `GET /api/v3/post?id=…` (or PieFed's `/api/alpha/…`):
/// its title, community and text, its picture or video, and a link it
/// shares at the end of the text.
pub fn lemmy_card(url: &str, host: &str, view: &Value) -> Option<PostCard> {
    let post = view.get("post")?;
    let community = view.get("community")?;
    let creator = view.get("creator")?;
    // PieFed calls it the title.
    let title = text(post, "name").or_else(|| text(post, "title"))?;
    let mut body = text(post, "body").unwrap_or_default();
    if let Some((end, _)) = body.char_indices().nth(MAX_DESCRIPTION * 2) {
        body = format!("{}…", body[..end].trim_end());
    }
    let mut media = Vec::new();
    if let Some(link) = web_url(post, "url") {
        let mime = text(post, "url_content_type").unwrap_or_default();
        let picture = [".jpg", ".jpeg", ".png", ".webp", ".gif", ".avif"]
            .iter()
            .any(|e| link.to_lowercase().split('?').next().unwrap_or_default().ends_with(e));
        let picture = picture || text(post, "post_type").as_deref() == Some("Image");
        let kind = media_kind(&mime).or(picture.then_some(PostMediaKind::Image));
        match kind {
            Some(kind @ (PostMediaKind::Image | PostMediaKind::Video)) => {
                let details = view.get("image_details").or_else(|| post.get("image_details"));
                media.push(PostMedia {
                    kind,
                    url: link,
                    preview: web_url(post, "thumbnail_url"),
                    alt: text(post, "alt_text"),
                    width: details.and_then(|d| count(d, "width")),
                    height: details.and_then(|d| count(d, "height")),
                    duration_secs: None,
                });
            }
            _ if !body.contains(&link) => {
                body = if body.is_empty() { link } else { format!("{body}\n\n{link}") };
            }
            _ => {}
        }
    }
    let nsfw = |v: &Value| v.get("nsfw").and_then(Value::as_bool).unwrap_or(false);
    Some(PostCard {
        url: url.to_owned(),
        network: PostNetwork::Lemmy,
        site: host.to_owned(),
        author_name: lemmy_handle('!', community, host)?,
        author_handle: lemmy_handle('@', creator, host).unwrap_or_default(),
        author_avatar: web_url(community, "icon"),
        text: body,
        warning: None,
        sensitive: nsfw(post) || nsfw(community),
        created_ms: lemmy_time(post, "published"),
        media,
        quote: None,
        replies: lemmy_count(view, "post", "comments"),
        reposts: None,
        likes: non_negative(view, "post"),
        title: Some(title),
        views: None,
        game: None,
        app: None,
    })
}

/// A Lemmy comment from `GET /api/v3/comment?id=…`, under its post's title.
pub fn lemmy_comment_card(url: &str, host: &str, view: &Value) -> Option<PostCard> {
    let comment = view.get("comment")?;
    let creator = view.get("creator")?;
    let post = view.get("post")?;
    Some(PostCard {
        url: url.to_owned(),
        network: PostNetwork::Lemmy,
        site: host.to_owned(),
        author_name: ["display_name", "title", "name", "user_name"]
            .iter()
            .find_map(|k| text(creator, k))
            .unwrap_or_default(),
        author_handle: lemmy_handle('@', creator, host)?,
        author_avatar: web_url(creator, "avatar"),
        text: clip(&text(comment, "content").unwrap_or_default()),
        warning: None,
        sensitive: post.get("nsfw").and_then(Value::as_bool).unwrap_or(false),
        created_ms: lemmy_time(comment, "published"),
        media: Vec::new(),
        quote: None,
        replies: lemmy_count(view, "comment", "child_count"),
        reposts: None,
        likes: non_negative(view, "comment"),
        title: text(post, "name").or_else(|| text(post, "title")),
        views: None,
        game: None,
        app: None,
    })
}

/// The first of a value that may be one thing or a list of them.
fn first(v: &Value) -> Option<&Value> {
    match v {
        Value::Array(all) => all.first(),
        Value::Null => None,
        one => Some(one),
    }
}

/// An ActivityPub link's address: a bare string, or a Link's `href`, or an
/// Image's `url`.
fn ap_href(v: &Value) -> Option<String> {
    let v = first(v)?;
    let address = match v {
        Value::String(s) => s.clone(),
        _ => text(v, "href").or_else(|| v.get("url").and_then(ap_href))?,
    };
    address.starts_with("https://").then_some(address)
}

fn ap_total(object: &Value, key: &str) -> Option<u32> {
    object.get(key).and_then(|c| count(c, "totalItems"))
}

/// Who posted an ActivityPub object: the first of `attributedTo` that's a
/// person (PeerTube's also name the channel).
pub fn ap_author(object: &Value) -> Option<String> {
    let by = object.get("attributedTo")?;
    let all = match by {
        Value::Array(all) => all.iter().collect(),
        one => vec![one],
    };
    all.iter()
        .find(|a| text(a, "type").as_deref() == Some("Person"))
        .or(all.first())
        .and_then(|a| ap_href(a).or_else(|| web_url(a, "id")))
}

/// A post as its server tells other servers: an ActivityPub object, and the
/// actor who posted it.
pub fn activity_pub_card(url: &str, object: &Value, actor: &Value) -> Option<PostCard> {
    let kind = text(object, "type")?;
    if !matches!(
        kind.as_str(),
        "Note" | "Article" | "Page" | "Question" | "Image" | "Video" | "Audio" | "Event"
    ) {
        return None;
    }
    let host = Url::parse(url).ok()?.host_str()?.to_owned();
    let content = text(object, "content").or_else(|| {
        let map = object.get("contentMap")?.as_object()?;
        map.values().find_map(|v| v.as_str()).map(str::to_owned)
    });
    let mut body = clip(&html_text(&content.unwrap_or_default()));
    let mut media = Vec::new();
    let attachments = match object.get("attachment") {
        Some(Value::Array(all)) => all.clone(),
        Some(one @ Value::Object(_)) => vec![one.clone()],
        _ => Vec::new(),
    };
    for a in &attachments {
        let Some(address) = ap_href(&a["url"]).or_else(|| ap_href(a)) else {
            continue;
        };
        let mime = text(a, "mediaType").unwrap_or_default();
        let kind = media_kind(&mime).or(match text(a, "type").as_deref() {
            Some("Image") => Some(PostMediaKind::Image),
            Some("Video") => Some(PostMediaKind::Video),
            Some("Audio") => Some(PostMediaKind::Audio),
            _ => None,
        });
        match kind {
            Some(kind) if media.len() < MAX_MEDIA => media.push(PostMedia {
                kind,
                url: address,
                preview: None,
                alt: text(a, "name").or_else(|| text(a, "summary")),
                width: count(a, "width"),
                height: count(a, "height"),
                duration_secs: None,
            }),
            // A link a Lemmy post shares.
            None if text(a, "type").as_deref() == Some("Link") && !body.contains(&address) => {
                body = if body.is_empty() { address } else { format!("{body}\n\n{address}") };
            }
            _ => {}
        }
    }
    let actor_host = host_of(text(actor, "id")).unwrap_or_else(|| host.clone());
    let username = text(actor, "preferredUsername")?;
    let note_like = matches!(kind.as_str(), "Note" | "Question");
    Some(PostCard {
        url: url.to_owned(),
        network: PostNetwork::Fediverse,
        site: host,
        author_name: text(actor, "name").unwrap_or_else(|| username.clone()),
        author_handle: format!("@{username}@{actor_host}"),
        author_avatar: actor.get("icon").and_then(ap_href),
        text: body,
        warning: if note_like { text(object, "summary") } else { None },
        sensitive: object.get("sensitive").and_then(Value::as_bool).unwrap_or(false),
        created_ms: time_ms(object, "published"),
        media,
        quote: None,
        replies: ap_total(object, "replies"),
        reposts: ap_total(object, "shares"),
        likes: ap_total(object, "likes"),
        title: if note_like { None } else { text(object, "name") },
        views: None,
        game: None,
        app: None,
    })
}

/// The keys people bring for the sites that ask every app for one, and
/// whether a third party may be asked in a site's place.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct SiteKeys {
    /// An Imgur app's Client ID.
    pub imgur_client_id: Option<String>,
    /// A Reddit "installed app"'s ID, which has no secret.
    pub reddit_client_id: Option<String>,
    /// Ask FxTwitter about X posts (it has their pictures and video), before
    /// X's own oEmbed (which only has the text).
    pub fx_twitter: bool,
    /// Show pixiv's pictures through pixiv.re, which fetches them as pixiv's
    /// site does (pixiv shows them only on its own pages).
    pub pixiv_proxy: bool,
    /// Where the user is, as an ISO 3166 code ("US"), for the stores that
    /// price a game by country rather than by where the device seems to be.
    pub country: Option<String>,
}

impl SiteKeys {
    fn country(&self) -> String {
        self.country
            .as_deref()
            .filter(|c| c.len() == 2 && c.chars().all(|c| c.is_ascii_alphabetic()))
            .unwrap_or("US")
            .to_ascii_uppercase()
    }
}

/// What Reddit asks every app to send: what it is, and its version.
fn reddit_user_agent() -> String {
    format!(
        "{}:app.miscord:{} (Miscord)",
        std::env::consts::OS,
        env!("CARGO_PKG_VERSION")
    )
}

/// A Reddit token for an app, and when it runs out.
struct RedditToken {
    client_id: String,
    token: String,
    until: Instant,
}

/// Fetches cards and keeps them for a while.
pub struct PostCards {
    http: reqwest::Client,
    kept: Mutex<HashMap<String, (Instant, Option<PostCard>)>>,
    reddit_token: tokio::sync::Mutex<Option<RedditToken>>,
    /// Who we are to Reddit for this run: it asks installed apps for one.
    device_id: String,
}

impl Default for PostCards {
    fn default() -> Self {
        Self {
            http: crate::net::builder()
                .user_agent("Miscord")
                .timeout(Duration::from_secs(10))
                // A server's answer is its own: not wherever it points.
                .redirect(redirect::Policy::none())
                .build()
                .unwrap_or_default(),
            kept: Mutex::default(),
            reddit_token: tokio::sync::Mutex::default(),
            device_id: {
                let mut bytes = [0u8; 15];
                let _ = getrandom::fill(&mut bytes);
                bytes.iter().map(|b| format!("{b:02x}")).collect()
            },
        }
    }
}

impl PostCards {
    /// The card for `url`, or none when it isn't a link to a post, the
    /// server doesn't show it to everyone, or it can't be asked just now.
    pub async fn card(&self, url: &str, keys: &SiteKeys) -> Option<PostCard> {
        let link = parse(url)?;
        let key = match &link {
            PostLink::Reddit { .. } | PostLink::RedditShare { .. } => Some(keys.reddit_client_id.clone()?),
            PostLink::Imgur { .. } => Some(keys.imgur_client_id.clone()?),
            PostLink::X { .. } if keys.fx_twitter => Some("fx".to_owned()),
            PostLink::Pixiv { .. } if keys.pixiv_proxy => Some("pixiv.re".to_owned()),
            PostLink::GameStore { .. } => Some(keys.country()),
            // Priced in the link's country, or the device's.
            PostLink::AppStore { store: AppStore::AppStore, extra, .. } => {
                Some(extra.clone().map(|c| c.to_ascii_uppercase()).unwrap_or_else(|| keys.country()))
            }
            _ => None,
        };
        // A link asked about with one key is asked again with another.
        let kept_as = match &key {
            Some(key) => format!("{key}|{url}"),
            None => url.to_owned(),
        };
        let url = url.to_owned();
        let url = url.as_str();
        if let Some((at, card)) = self.kept.lock().unwrap().get(&kept_as)
            && at.elapsed() < if card.is_some() { KEEP_FOR } else { KEEP_MISSING_FOR }
        {
            return card.clone();
        }
        let card = self.fetch(url, &link, key.as_deref()).await;
        self.kept
            .lock()
            .unwrap()
            .insert(kept_as, (Instant::now(), card.clone()));
        card
    }

    async fn fetch(&self, url: &str, link: &PostLink, key: Option<&str>) -> Option<PostCard> {
        match link {
            PostLink::Bluesky { actor, rkey } => {
                let did = if actor.starts_with("did:") {
                    actor.clone()
                } else {
                    let resolved = self
                        .json(&format!(
                            "{BLUESKY_API}/com.atproto.identity.resolveHandle?handle={}",
                            encode(actor)
                        ))
                        .await?;
                    text(&resolved, "did")?
                };
                let uri = format!("at://{did}/app.bsky.feed.post/{rkey}");
                let posts = self
                    .json(&format!("{BLUESKY_API}/app.bsky.feed.getPosts?uris={}", encode(&uri)))
                    .await?;
                bluesky_card(url, posts.get("posts")?.as_array()?.first()?)
            }
            PostLink::Fediverse { host, id } => {
                if let Some(status) = self.json(&format!("https://{host}/api/v1/statuses/{id}")).await
                    && let Some(card) = fediverse_card(url, host, &status)
                {
                    return Some(card);
                }
                // GoToSocial, and servers that keep their API to accounts.
                self.activity_pub(url).await
            }
            PostLink::Misskey { host, id } => {
                let note = self
                    .send(
                        self.http
                            .post(format!("https://{host}/api/notes/show"))
                            .header("content-type", "application/json")
                            .body(serde_json::json!({ "noteId": id }).to_string()),
                    )
                    .await;
                if let Some(card) = note.and_then(|note| misskey_card(url, host, &note)) {
                    return Some(card);
                }
                self.activity_pub(url).await
            }
            PostLink::Lemmy { host, id, comment } => {
                let (kind, view) = if *comment {
                    ("comment", "comment_view")
                } else {
                    ("post", "post_view")
                };
                // Lemmy's API, then PieFed's, which answers in Lemmy's shape.
                for api in ["v3", "alpha"] {
                    if let Some(answer) = self.json(&format!("https://{host}/api/{api}/{kind}?id={id}")).await
                        && let Some(view) = answer.get(view)
                    {
                        let card = if *comment {
                            lemmy_comment_card(url, host, view)
                        } else {
                            lemmy_card(url, host, view)
                        };
                        if card.is_some() {
                            return card;
                        }
                    }
                }
                self.activity_pub(url).await
            }
            PostLink::ActivityPub { .. } => self.activity_pub(url).await,
            PostLink::PeerTube { host, id } => {
                let video = self.json(&format!("https://{host}/api/v1/videos/{id}")).await?;
                peertube_card(url, host, &video)
            }
            PostLink::Streamable { code } => {
                let video = self.json(&format!("https://api.streamable.com/videos/{code}")).await?;
                streamable_card(url, &video)
            }
            PostLink::Reddit { id } => self.reddit(url, id, key?).await,
            PostLink::RedditShare { url: link } => {
                let id = self.reddit_post_behind(link).await?;
                self.reddit(url, &id, key?).await
            }
            PostLink::Embed { site, url: link } => {
                let oembed = self.json(&site.oembed(link)).await?;
                embed_card(url, link, *site, &oembed)
            }
            PostLink::X { user, id } => {
                if key == Some("fx")
                    && let Some(answer) = self.json(&format!("https://api.fxtwitter.com/2/status/{id}")).await
                    && let Some(card) = answer.get("status").and_then(|status| fx_twitter_card(url, status))
                {
                    return Some(card);
                }
                let post = format!("https://x.com/{user}/status/{id}");
                let oembed = self
                    .json(&format!(
                        "https://publish.x.com/oembed?omit_script=1&dnt=true&url={}",
                        encode(&post)
                    ))
                    .await?;
                x_card(url, id, &oembed)
            }
            PostLink::Instagram { code, reel } => self.instagram(url, code, *reel).await,
            PostLink::SteamApp { id } => self.steam(url, id).await,
            PostLink::SteamWorkshop { id } => {
                let answer = self
                    .send(
                        self.http
                            .post("https://api.steampowered.com/ISteamRemoteStorage/GetPublishedFileDetails/v1/")
                            .header("content-type", "application/x-www-form-urlencoded")
                            .body(format!("itemcount=1&publishedfileids%5B0%5D={id}")),
                    )
                    .await?;
                steam_workshop_card(url, answer.pointer("/response/publishedfiledetails/0")?)
            }
            PostLink::Pinterest { id } => {
                let pin = format!("https://www.pinterest.com/pin/{id}/");
                let oembed = self
                    .json(&format!("https://www.pinterest.com/oembed.json?url={}", encode(&pin)))
                    .await?;
                pinterest_card(url, &oembed)
            }
            PostLink::DeviantArt { url: link } => {
                let oembed = self
                    .json(&format!("https://backend.deviantart.com/oembed?url={}", encode(link)))
                    .await?;
                deviantart_card(url, &oembed)
            }
            PostLink::Medal { url: link, short } => {
                let link = if *short {
                    // medal.tv/clips/… redirects to the clip under its game.
                    let next = self.redirect(link).await?;
                    match parse(next.as_str()) {
                        Some(PostLink::Medal { url, short: false }) => url,
                        _ => return None,
                    }
                } else {
                    link.clone()
                };
                let oembed = self
                    .json(&format!("https://medal.tv/api/oembed?url={}", encode(&link)))
                    .await?;
                let video = match self.page(&link).await {
                    Some(page) => meta(&page, "og:video:secure_url").or_else(|| meta(&page, "og:video")),
                    None => None,
                };
                medal_card(url, &oembed, video)
            }
            PostLink::Twitch { link, channel, clip } => Some(twitch_card(url, link, channel.as_deref(), *clip)),
            PostLink::Bandcamp { url: link } => bandcamp_card(url, &self.page(link).await?),
            PostLink::Pixiv { id } => {
                let proxy = key == Some("pixiv.re");
                let illust = self.json(&format!("https://www.pixiv.net/ajax/illust/{id}?lang=en")).await?;
                let illust = illust.get("body")?;
                let pages = if proxy && count(illust, "pageCount").is_some_and(|n| n > 1) {
                    self.json(&format!("https://www.pixiv.net/ajax/illust/{id}/pages?lang=en")).await
                } else {
                    None
                };
                let user = match (proxy, text(illust, "userId")) {
                    (true, Some(user)) if user.chars().all(|c| c.is_ascii_digit()) => {
                        self.json(&format!("https://www.pixiv.net/ajax/user/{user}?lang=en")).await
                    }
                    _ => None,
                };
                pixiv_card(
                    url,
                    illust,
                    pages.as_ref().and_then(|p| p.get("body")),
                    user.as_ref().and_then(|u| u.get("body")),
                    proxy,
                )
            }
            PostLink::GameStore { store, id, extra } => {
                self.game_store(url, *store, id, extra.as_deref(), key.unwrap_or("US")).await
            }
            PostLink::AppStore { store, id, .. } => self.app_store(url, *store, id, key.unwrap_or("US")).await,
            PostLink::Tumblr { blog, id } => {
                let page = self.page(&format!("https://www.tumblr.com/{blog}/{id}")).await?;
                tumblr_card(url, &tumblr_post(&page, id)?)
            }
            PostLink::Imgur { id, album } => {
                let kind = if *album { "album" } else { "image" };
                let answer = self
                    .send(
                        self.http
                            .get(format!("https://api.imgur.com/3/{kind}/{id}"))
                            .header("authorization", format!("Client-ID {}", key?)),
                    )
                    .await?;
                imgur_card(url, answer.get("data")?)
            }
        }
    }

    /// An Instagram post from its public embed page: a reel's carries the
    /// post as JSON; a photo's only its HTML; a video's, asked for as a post,
    /// only its picture, so it's asked for again as a reel.
    async fn instagram(&self, url: &str, code: &str, reel: bool) -> Option<PostCard> {
        let kind = if reel { "reel" } else { "p" };
        let page = self
            .page(&format!("https://www.instagram.com/{kind}/{code}/embed/captioned/"))
            .await?;
        if let Some(post) = instagram_context(&page) {
            return instagram_card(url, &post);
        }
        if !reel
            && instagram_page_is_video(&page)
            && let Some(again) = self
                .page(&format!("https://www.instagram.com/reel/{code}/embed/captioned/"))
                .await
            && let Some(post) = instagram_context(&again)
        {
            return instagram_card(url, &post);
        }
        instagram_page_card(url, &page)
    }

    /// A game on Steam from its store details, priced where this device is,
    /// and its store item, asked for in the country of that price, for the
    /// sale's end, the reviews and the Deck.
    async fn steam(&self, url: &str, id: &str) -> Option<PostCard> {
        let answer = self
            .json(&format!("https://store.steampowered.com/api/appdetails?appids={id}&l=english"))
            .await?;
        let app = answer.get(id)?;
        if app.get("success").and_then(Value::as_bool) != Some(true) {
            return None;
        }
        let app = app.get("data")?;
        let currency = app
            .pointer("/price_overview/currency")
            .and_then(Value::as_str)
            .unwrap_or("USD");
        let request = serde_json::json!({
            "ids": [{ "appid": id.parse::<u64>().ok()? }],
            "context": { "language": "english", "country_code": steam_country(currency) },
            "data_request": {
                "include_all_purchase_options": true,
                "include_reviews": true,
                "include_platforms": true,
                "include_basic_info": true,
            },
        });
        let item = self
            .json(&format!(
                "https://api.steampowered.com/IStoreBrowseService/GetItems/v1/?input_json={}",
                encode(&request.to_string())
            ))
            .await;
        steam_card(url, app, item.as_ref().and_then(|i| i.pointer("/response/store_items/0")))
    }

    /// A game on a store besides Steam, priced in `country` where the store
    /// asks which.
    async fn game_store(&self, url: &str, store: GameStore, id: &str, extra: Option<&str>, country: &str) -> Option<PostCard> {
        match store {
            GameStore::Epic => {
                let answer = self
                    .send(
                        self.http
                            .post("https://store.epicgames.com/graphql")
                            .header("content-type", "application/json")
                            .body(epic_query(id, country).to_string()),
                    )
                    .await?;
                epic_card(url, &answer)
            }
            GameStore::Gog => {
                let page = self.page_following(&format!("https://www.gog.com/en/game/{id}"), "www.gog.com").await?;
                gog_card(url, &page)
            }
            GameStore::Microsoft => {
                let answer = self
                    .json(&format!(
                        "https://displaycatalog.mp.microsoft.com/v7.0/products?bigIds={id}&market={country}&languages=en-us"
                    ))
                    .await;
                match answer.as_ref().and_then(|a| a.pointer("/Products/0")) {
                    Some(product) if !microsoft_is_app(product) => microsoft_card(url, product),
                    // Apps, and the desktop apps (XP…) the catalog doesn't
                    // hold: the Store's own API.
                    _ => self.microsoft_app(url, id, country).await,
                }
            }
            GameStore::PlayStation => {
                let mine = format!("en-{}", country.to_ascii_lowercase());
                let mut tried = Vec::new();
                for locale in [Some(mine.as_str()), extra, Some("en-us")].into_iter().flatten() {
                    if tried.contains(&locale) {
                        continue;
                    }
                    tried.push(locale);
                    if let Some(page) = self.page(&format!("https://store.playstation.com/{locale}/{id}")).await
                        && let Some(card) = playstation_card(url, id, &page)
                    {
                        return Some(card);
                    }
                }
                None
            }
            GameStore::NintendoUs => {
                let page = self.page(&format!("https://www.nintendo.com/us/store/products/{id}/")).await?;
                let (mut card, nsuid) = nintendo_us_card(url, id, &page, None)?;
                if let Some(nsuid) = nsuid.filter(|n| n.chars().all(|c| c.is_ascii_digit())) {
                    let prices = self
                        .json(&format!("https://api.ec.nintendo.com/v1/price?country=US&lang=en&ids={nsuid}"))
                        .await;
                    if let Some(prices) = prices
                        && let Some((priced, _)) = nintendo_us_card(url, id, &page, Some(&prices))
                    {
                        card = priced;
                    }
                }
                Some(card)
            }
            GameStore::NintendoEu => {
                let locale = extra.unwrap_or("en-gb").to_ascii_lowercase();
                let (lang, region) = locale.split_once('-').unwrap_or(("en", "gb"));
                let answer = self
                    .json(&format!(
                        "https://searching.nintendo-europe.com/{lang}/select?q=fs_id:{id}&wt=json&rows=1"
                    ))
                    .await?;
                let doc = answer.pointer("/response/docs/0")?;
                let prices = match doc.pointer("/nsuid_txt/0").and_then(Value::as_str) {
                    Some(nsuid) if nsuid.chars().all(|c| c.is_ascii_digit()) => {
                        let region = region.to_ascii_uppercase();
                        self.json(&format!(
                            "https://api.ec.nintendo.com/v1/price?country={region}&lang={lang}&ids={nsuid}"
                        ))
                        .await
                    }
                    _ => None,
                };
                nintendo_eu_card(url, doc, prices.as_ref())
            }
            GameStore::Humble => {
                let page = self.page(&format!("https://www.humblebundle.com/store/{id}")).await?;
                humble_card(url, &humble_payload(&page))
            }
            GameStore::HumbleBundle => {
                let page = self.page(&format!("https://www.humblebundle.com/games/{id}")).await?;
                humble_bundle_card(url, &humble_payload(&page))
            }
            GameStore::Itch => {
                let user = extra?;
                let data = self.json(&format!("https://{user}.itch.io/{id}/data.json")).await?;
                let page = self.page(&format!("https://{user}.itch.io/{id}")).await;
                itch_card(url, &data, page.as_deref())
            }
            GameStore::GamersGate => {
                let page = self.page(&format!("https://www.gamersgate.com/product/{id}/")).await?;
                gamersgate_card(url, &page)
            }
        }
    }

    /// A page, following its redirects (up to three) while they stay on `host`.
    /// An app on the Microsoft Store.
    async fn microsoft_app(&self, url: &str, id: &str, country: &str) -> Option<PostCard> {
        let answer = self
            .json(&format!(
                "https://storeedgefd.dsx.mp.microsoft.com/v9.0/products/{id}?market={country}&locale=en-us&deviceFamily=Windows.Desktop"
            ))
            .await?;
        microsoft_app_card(url, id, &answer)
    }

    /// An app on an app store; the App Store's priced in `country`.
    async fn app_store(&self, url: &str, store: AppStore, id: &str, country: &str) -> Option<PostCard> {
        match store {
            AppStore::AppStore => {
                let answer = self.json(&format!("https://itunes.apple.com/lookup?id={id}&country={country}")).await?;
                apple_card(url, &answer)
            }
            AppStore::Flathub => {
                let (appstream, stats) = (
                    format!("https://flathub.org/api/v2/appstream/{id}"),
                    format!("https://flathub.org/api/v2/stats/{id}"),
                );
                let (appstream, stats) = tokio::join!(self.json(&appstream), self.json(&stats));
                flathub_card(url, id, &appstream?, stats.as_ref())
            }
            AppStore::Snap => {
                let answer = self
                    .send(
                        self.http
                            .get(format!("https://api.snapcraft.io/v2/snaps/info/{id}?fields={SNAP_FIELDS}"))
                            .header("Snap-Device-Series", "16"),
                    )
                    .await?;
                snap_card(url, id, &answer)
            }
            AppStore::FDroid => fdroid_card(url, &self.page(&format!("https://f-droid.org/en/packages/{id}/")).await?),
            AppStore::IzzyOnDroid => {
                izzy_card(url, &self.page(&format!("https://apt.izzysoft.de/fdroid/index/apk/{id}")).await?)
            }
            AppStore::Homebrew | AppStore::HomebrewCask => {
                let cask = store == AppStore::HomebrewCask;
                let kind = if cask { "cask" } else { "formula" };
                homebrew_card(url, cask, &self.json(&format!("https://formulae.brew.sh/api/{kind}/{id}.json")).await?)
            }
            AppStore::Aur => {
                aur_card(url, &self.json(&format!("https://aur.archlinux.org/rpc/v5/info?arg[]={}", encode(id))).await?)
            }
            AppStore::OpenVsx => open_vsx_card(url, &self.json(&format!("https://open-vsx.org/api/{id}")).await?),
            AppStore::JetBrains => {
                let base = format!("https://plugins.jetbrains.com/api/plugins/{id}");
                let (rating, updates) = (format!("{base}/rating"), format!("{base}/updates?size=1"));
                let (plugin, rating, updates) =
                    tokio::join!(self.json(&base), self.json(&rating), self.json(&updates));
                jetbrains_card(url, &plugin?, rating.as_ref(), updates.as_ref().and_then(|u| u.get(0)))
            }
            AppStore::Microsoft => self.microsoft_app(url, id, country).await,
        }
    }

    async fn page_following(&self, link: &str, host: &str) -> Option<String> {
        let mut at = link.to_owned();
        for _ in 0..3 {
            match self.redirect(&at).await {
                Some(next) if next.scheme() == "https" && next.host_str() == Some(host) => at = next.to_string(),
                Some(_) => return None,
                None => break,
            }
        }
        self.page(&at).await
    }

    /// Where a link redirects, read rather than followed.
    async fn redirect(&self, link: &str) -> Option<Url> {
        let at = Url::parse(link).ok()?;
        let response = self.http.head(at.clone()).send().await.ok()?;
        if !response.status().is_redirection() {
            return None;
        }
        at.join(response.headers().get("location")?.to_str().ok()?).ok()
    }

    /// A page's HTML, for the sites whose pages carry what their cards need.
    async fn page(&self, url: &str) -> Option<String> {
        let mut response = match self.http.get(url).header("accept", "text/html").send().await {
            Ok(response) if response.status().is_success() => response,
            Ok(response) => {
                tracing::debug!("post card page {}: {}", response.url().path(), response.status());
                return None;
            }
            Err(e) => {
                tracing::debug!("post card page: {e}");
                return None;
            }
        };
        let mut body = Vec::new();
        while let Some(chunk) = response.chunk().await.ok()? {
            body.extend_from_slice(&chunk);
            if body.len() > MAX_BYTES {
                return None;
            }
        }
        String::from_utf8(body).ok()
    }

    async fn reddit(&self, url: &str, id: &str, client_id: &str) -> Option<PostCard> {
        let token = self.reddit_token(client_id).await?;
        let listing = self
            .send(
                self.http
                    .get(format!("https://oauth.reddit.com/api/info?id=t3_{id}&raw_json=1"))
                    .header("user-agent", reddit_user_agent())
                    .bearer_auth(token),
            )
            .await?;
        reddit_card(url, listing.pointer("/data/children/0/data")?)
    }

    /// The post a share link or `v.redd.it` video goes to, from where Reddit
    /// redirects it (`v.redd.it` by way of `/video/…`), never leaving Reddit.
    async fn reddit_post_behind(&self, link: &str) -> Option<String> {
        let mut at = Url::parse(link).ok()?;
        for _ in 0..3 {
            let response = self.http.head(at.clone()).send().await.ok()?;
            if !response.status().is_redirection() {
                tracing::debug!("reddit link {}: {}", at.path(), response.status());
                return None;
            }
            let next = at.join(response.headers().get("location")?.to_str().ok()?).ok()?;
            if let Some(PostLink::Reddit { id }) = parse(next.as_str()) {
                return Some(id);
            }
            if next.scheme() != "https"
                || !matches!(next.host_str(), Some("www.reddit.com" | "reddit.com" | "v.redd.it"))
            {
                return None;
            }
            at = next;
        }
        None
    }

    /// A token for Reddit's API as an installed app with no account, asked
    /// for again an hour on (it lasts an hour).
    async fn reddit_token(&self, client_id: &str) -> Option<String> {
        let mut kept = self.reddit_token.lock().await;
        if let Some(t) = kept.as_ref()
            && t.client_id == client_id
            && Instant::now() < t.until
        {
            return Some(t.token.clone());
        }
        let answer = self
            .send(
                self.http
                    .post("https://www.reddit.com/api/v1/access_token")
                    .header("user-agent", reddit_user_agent())
                    .basic_auth(client_id, Some(""))
                    .header("content-type", "application/x-www-form-urlencoded")
                    .body(format!(
                        "grant_type={}&device_id={}",
                        encode("https://oauth.reddit.com/grants/installed_client"),
                        encode(&self.device_id)
                    )),
            )
            .await?;
        let token = text(&answer, "access_token")?;
        let lasts = answer.get("expires_in").and_then(Value::as_u64).unwrap_or(3600);
        *kept = Some(RedditToken {
            client_id: client_id.to_owned(),
            token: token.clone(),
            until: Instant::now() + Duration::from_secs(lasts.saturating_sub(60)),
        });
        Some(token)
    }

    /// A post asked for as ActivityPub, and who posted it, both from the
    /// link's own server: one server can't speak for another's people.
    async fn activity_pub(&self, url: &str) -> Option<PostCard> {
        let host = Url::parse(url).ok()?.host_str()?.to_owned();
        let object = self.activity(url).await?;
        if host_of(text(&object, "id")).as_deref() != Some(&host) {
            return None;
        }
        let actor_url = ap_author(&object)?;
        if host_of(Some(actor_url.clone())).as_deref() != Some(&host) {
            return None;
        }
        // Servers that only show people to other servers (signed requests)
        // still say who posted, in the address.
        let actor = match self.activity(&actor_url).await {
            Some(actor) => actor,
            None => {
                let name = actor_url.trim_end_matches('/').rsplit('/').next()?;
                serde_json::json!({ "id": actor_url, "preferredUsername": name })
            }
        };
        activity_pub_card(url, &object, &actor)
    }

    async fn activity(&self, url: &str) -> Option<Value> {
        self.read(self.http.get(url).header(
            "accept",
            "application/activity+json, application/ld+json; profile=\"https://www.w3.org/ns/activitystreams\"",
        ))
        .await
    }

    async fn json(&self, url: &str) -> Option<Value> {
        self.send(self.http.get(url)).await
    }

    async fn send(&self, request: reqwest::RequestBuilder) -> Option<Value> {
        self.read(request.header("accept", "application/json")).await
    }

    async fn read(&self, request: reqwest::RequestBuilder) -> Option<Value> {
        let mut response = match request.send().await {
            Ok(response) if response.status().is_success() => response,
            Ok(response) => {
                tracing::debug!("post card {}: {}", response.url().path(), response.status());
                return None;
            }
            Err(e) => {
                tracing::debug!("post card: {e}");
                return None;
            }
        };
        let mut body = Vec::new();
        while let Some(chunk) = response.chunk().await.ok()? {
            body.extend_from_slice(&chunk);
            if body.len() > MAX_BYTES {
                return None;
            }
        }
        serde_json::from_slice(&body).ok()
    }
}

/// Encodes a query value for a URL.
fn encode(s: &str) -> String {
    s.bytes()
        .map(|b| match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'.' | b'_' | b'~' => (b as char).to_string(),
            _ => format!("%{b:02X}"),
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn links_to_posts() {
        assert_eq!(
            parse("https://bsky.app/profile/bsky.app/post/3n2opitysuc2j"),
            Some(PostLink::Bluesky {
                actor: "bsky.app".into(),
                rkey: "3n2opitysuc2j".into()
            })
        );
        assert_eq!(
            parse("https://bsky.app/profile/did:plc:z72i7hdynmk6r22z27h6tvur/post/3n2opitysuc2j"),
            Some(PostLink::Bluesky {
                actor: "did:plc:z72i7hdynmk6r22z27h6tvur".into(),
                rkey: "3n2opitysuc2j".into()
            })
        );
        let fedi = |host: &str, id: &str| {
            Some(PostLink::Fediverse {
                host: host.into(),
                id: id.into(),
            })
        };
        assert_eq!(
            parse("https://mastodon.social/@Mastodon/116929144390213579"),
            fedi("mastodon.social", "116929144390213579")
        );
        assert_eq!(
            parse("https://Mastodon.Social/@someone@example.org/1234"),
            fedi("mastodon.social", "1234")
        );
        assert_eq!(
            parse("https://example.org/users/a/statuses/99"),
            fedi("example.org", "99")
        );
        assert_eq!(
            parse("https://pleroma.example/notice/AbC123"),
            fedi("pleroma.example", "AbC123")
        );
        assert_eq!(
            parse("https://gts.example/@me/statuses/01HXYZ"),
            fedi("gts.example", "01HXYZ")
        );
        assert_eq!(
            parse("https://framatube.org/w/xqB8CSkHKC6BiNP245scrf"),
            Some(PostLink::PeerTube {
                host: "framatube.org".into(),
                id: "xqB8CSkHKC6BiNP245scrf".into()
            })
        );
        assert_eq!(
            parse("https://tube.example/videos/watch/fe7accb1-c856-4589-a065-c1a0f21de334"),
            Some(PostLink::PeerTube {
                host: "tube.example".into(),
                id: "fe7accb1-c856-4589-a065-c1a0f21de334".into()
            })
        );
        assert_eq!(
            parse("https://streamable.com/moo"),
            Some(PostLink::Streamable { code: "moo".into() })
        );
        assert_eq!(
            parse("https://streamable.com/e/abc123"),
            Some(PostLink::Streamable { code: "abc123".into() })
        );
        let reddit = |id: &str| Some(PostLink::Reddit { id: id.into() });
        assert_eq!(
            parse("https://www.reddit.com/r/aww/comments/1abcdef/a_cat/"),
            reddit("1abcdef")
        );
        assert_eq!(parse("https://old.reddit.com/comments/1abcdef"), reddit("1abcdef"));
        assert_eq!(parse("https://redd.it/1abcdef"), reddit("1abcdef"));
        let imgur = |id: &str, album| Some(PostLink::Imgur { id: id.into(), album });
        assert_eq!(parse("https://imgur.com/AbC1234"), imgur("AbC1234", false));
        assert_eq!(parse("https://imgur.com/a/XyZ98"), imgur("XyZ98", true));
        assert_eq!(
            parse("https://imgur.com/gallery/a-cat-on-a-shelf-XyZ98"),
            imgur("XyZ98", true)
        );
        let embed = |site, url: &str| Some(PostLink::Embed { site, url: url.into() });
        let watch = "https://www.youtube.com/watch?v=dQw4w9WgXcQ";
        assert_eq!(
            parse("https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=42"),
            embed(EmbedSite::YouTube, watch)
        );
        assert_eq!(
            parse("https://youtu.be/dQw4w9WgXcQ?si=x"),
            embed(EmbedSite::YouTube, watch)
        );
        assert_eq!(
            parse("https://music.youtube.com/watch?v=dQw4w9WgXcQ"),
            embed(EmbedSite::YouTube, watch)
        );
        assert_eq!(
            parse("https://youtube.com/shorts/aqz-KE-bpKQ"),
            embed(EmbedSite::YouTube, "https://www.youtube.com/shorts/aqz-KE-bpKQ")
        );
        assert_eq!(
            parse("https://player.vimeo.com/video/76979871"),
            embed(EmbedSite::Vimeo, "https://vimeo.com/76979871")
        );
        assert_eq!(
            parse("https://www.tiktok.com/@scout2015/video/6718335390845095173?lang=en"),
            embed(
                EmbedSite::TikTok,
                "https://www.tiktok.com/@scout2015/video/6718335390845095173"
            )
        );
        assert_eq!(
            parse("https://open.spotify.com/intl-de/track/4cOdK2wGLETKBW3PvgPWqT?si=abc"),
            embed(
                EmbedSite::Spotify,
                "https://open.spotify.com/track/4cOdK2wGLETKBW3PvgPWqT"
            )
        );
        assert_eq!(
            parse("https://soundcloud.com/forss/flickermood"),
            embed(EmbedSite::SoundCloud, "https://soundcloud.com/forss/flickermood")
        );
        for url in [
            "https://www.youtube.com/@RickAstleyYT",
            "https://www.youtube.com/watch?v=short",
            "https://vimeo.com/staff",
            "https://open.spotify.com/user/someone",
            "https://soundcloud.com/discover/sets",
            "https://soundcloud.com/forss",
            "https://www.reddit.com/r/aww/",
            "https://imgur.com/upload",
            "https://en.wikipedia.org/w/index.php",
            "https://streamable.com/login/x",
            "https://bsky.app/profile/bsky.app",
            "http://mastodon.social/@Mastodon/1",
            "https://mastodon.social/@Mastodon",
            "https://medium.com/@someone/a-story-1a2b3c",
            "https://192.168.1.1/@x/1",
            "https://localhost/@x/1",
            "https://printer.local/@x/1",
            "https://example.org:8443/@x/1",
            "https://example.org/@/1",
        ] {
            assert_eq!(parse(url), None, "{url}");
        }
    }

    #[test]
    fn mastodon_html_becomes_text() {
        assert_eq!(
            html_text(
                "<p>New in 4.6 &amp; more</p><p>Line<br />two: <a href=\"https://x.org/a/b/c\"><span \
                 class=\"invisible\">https://</span><span class=\"ellipsis\">x.org/a/</span><span \
                 class=\"invisible\">b/c</span></a></p>"
            ),
            "New in 4.6 & more\n\nLine\ntwo: x.org/a/…"
        );
        assert_eq!(
            html_text("<p>We&#39;re <span class=\"h-card\"><a href=\"u\">@<span>al</span></a></span> &#x1F600;</p>"),
            "We're @al 😀"
        );
        assert_eq!(html_text("a & b &bogus c"), "a & b &bogus c");
    }

    #[test]
    fn bluesky_posts_become_cards() {
        let post = json!({
            "author": {"handle": "bsky.app", "displayName": "Bluesky", "avatar": "https://cdn.bsky.app/a"},
            "record": {"text": "Hello", "createdAt": "2026-11-19T18:33:36.814Z"},
            "embed": {
                "$type": "app.bsky.embed.recordWithMedia#view",
                "media": {"$type": "app.bsky.embed.video#view", "playlist": "https://video.bsky.app/p.m3u8",
                          "thumbnail": "https://video.bsky.app/t.jpg", "aspectRatio": {"width": 1080, "height": 1620}},
                "record": {"record": {"$type": "app.bsky.embed.record#viewRecord",
                                      "author": {"handle": "kiki.cat"}, "value": {"text": "meow"}}}
            },
            "labels": [{"val": "graphic-media"}],
            "replyCount": 49, "repostCount": 112, "likeCount": 1857
        });
        let card = bluesky_card("https://bsky.app/profile/bsky.app/post/x", &post).unwrap();
        assert_eq!(card.author_name, "Bluesky");
        assert_eq!(card.author_handle, "@bsky.app");
        assert_eq!(card.text, "Hello");
        assert!(card.sensitive);
        assert_eq!(card.media.len(), 1);
        assert_eq!(card.media[0].kind, PostMediaKind::Video);
        assert_eq!(card.media[0].url, "https://video.bsky.app/p.m3u8");
        assert_eq!(card.media[0].preview.as_deref(), Some("https://video.bsky.app/t.jpg"));
        assert_eq!((card.media[0].width, card.media[0].height), (Some(1080), Some(1620)));
        let quote = card.quote.unwrap();
        assert_eq!((quote.author_name.as_str(), quote.text.as_str()), ("kiki.cat", "meow"));
        assert_eq!(card.likes, Some(1857));
        assert_eq!(card.created_ms, Some(1_795_113_216_814));

        let gallery = json!({
            "author": {"handle": "a.b"}, "record": {"text": ""},
            "embed": {"$type": "app.bsky.embed.gallery#view", "items": [
                {"fullsize": "https://cdn.bsky.app/f1", "thumbnail": "https://cdn.bsky.app/t1", "alt": "one"},
                {"fullsize": "http://insecure/f2"},
                {"fullsize": "https://cdn.bsky.app/f3"}
            ]}
        });
        let card = bluesky_card("u", &gallery).unwrap();
        assert_eq!(card.author_name, "a.b");
        assert_eq!(card.media.len(), 2, "plain http pictures are left out");
        assert_eq!(card.media[0].preview.as_deref(), Some("https://cdn.bsky.app/t1"));
        assert!(!card.sensitive);
    }

    #[test]
    fn videos_become_cards() {
        let video = json!({
            "name": "Myra", "description": "A song", "duration": 173, "views": 7, "likes": 2, "nsfw": false,
            "publishedAt": "2026-12-02T21:13:31.027Z", "aspectRatio": 1.7778,
            "previewPath": "/lazy-static/previews/p.jpg",
            "channel": {"displayName": "ZIKMU", "name": "eloi_channel", "host": "tube.example",
                        "avatars": [{"width": 1500, "fileUrl": "https://framatube.org/big.png"},
                                    {"width": 48, "path": "/lazy-static/avatars/small.png"}]},
            "files": [{"resolution": {"id": 0}, "fileUrl": "https://tube.example/audio.mp4"},
                      {"resolution": {"id": 720}, "fileUrl": "https://tube.example/720.mp4"},
                      {"resolution": {"id": 2160}, "fileUrl": "https://tube.example/4k.mp4"}],
            "streamingPlaylists": []
        });
        let card = peertube_card("https://framatube.org/w/x", "framatube.org", &video).unwrap();
        assert_eq!(card.title.as_deref(), Some("Myra"));
        assert_eq!(card.author_name, "ZIKMU");
        assert_eq!(card.author_handle, "@eloi_channel@tube.example");
        assert_eq!(
            card.author_avatar.as_deref(),
            Some("https://framatube.org/lazy-static/avatars/small.png")
        );
        assert_eq!(
            card.media[0].url, "https://tube.example/720.mp4",
            "the largest file up to 1080p"
        );
        assert_eq!(
            card.media[0].preview.as_deref(),
            Some("https://framatube.org/lazy-static/previews/p.jpg")
        );
        assert_eq!((card.media[0].width, card.media[0].height), (Some(1280), Some(720)));
        assert_eq!(card.media[0].duration_secs, Some(173));
        assert_eq!((card.views, card.likes), (Some(7), Some(2)));

        let mut with_hls = video.clone();
        with_hls["streamingPlaylists"] = json!([{"playlistUrl": "https://tube.example/master.m3u8"}]);
        let card = peertube_card("u", "framatube.org", &with_hls).unwrap();
        assert_eq!(card.media[0].url, "https://tube.example/master.m3u8");

        let streamable = json!({
            "status": 2, "title": "Please don't eat me!",
            "thumbnail_url": "//cdn.streamable.com/image/t.jpg",
            "files": {"mp4": {"url": "https:https://cdn.streamable.com/video/v.mp4?sig=1",
                              "width": 852, "height": 480, "duration": 12.4}}
        });
        let card = streamable_card("https://streamable.com/moo", &streamable).unwrap();
        assert_eq!(card.title.as_deref(), Some("Please don't eat me!"));
        assert_eq!(card.media[0].url, "https://cdn.streamable.com/video/v.mp4?sig=1");
        assert_eq!(
            card.media[0].preview.as_deref(),
            Some("https://cdn.streamable.com/image/t.jpg")
        );
        assert_eq!(card.media[0].duration_secs, Some(12));
        assert!(
            streamable_card("u", &json!({"status": 1, "files": {}})).is_none(),
            "still processing"
        );
    }

    #[test]
    fn reddit_and_imgur_posts_become_cards() {
        let video = json!({
            "title": "Cat meets cucumber", "subreddit_name_prefixed": "r/aww", "author": "someone",
            "created_utc": 1795113216.0, "score": 4200, "num_comments": 87, "over_18": false, "spoiler": true,
            "selftext": "",
            "media": {"reddit_video": {"hls_url": "https://v.redd.it/x/HLSPlaylist.m3u8",
                                       "fallback_url": "https://v.redd.it/x/DASH_720.mp4",
                                       "width": 720, "height": 1280, "duration": 14}},
            "preview": {"images": [{"source": {"url": "https://preview.redd.it/x.jpg", "width": 720, "height": 1280}}]}
        });
        let card = reddit_card("https://redd.it/x", &video).unwrap();
        assert_eq!(card.title.as_deref(), Some("Cat meets cucumber"));
        assert_eq!(
            (card.author_name.as_str(), card.author_handle.as_str()),
            ("r/aww", "u/someone")
        );
        assert_eq!(card.warning.as_deref(), Some("Spoiler"));
        assert_eq!(card.media[0].url, "https://v.redd.it/x/HLSPlaylist.m3u8");
        assert_eq!(card.media[0].preview.as_deref(), Some("https://preview.redd.it/x.jpg"));
        assert_eq!(card.media[0].duration_secs, Some(14));
        assert_eq!((card.replies, card.likes), (Some(87), Some(4200)));
        assert_eq!(card.created_ms, Some(1_795_113_216_000));

        let gallery = json!({
            "title": "Window cats", "over_18": true,
            "gallery_data": {"items": [{"media_id": "a", "caption": "one"}, {"media_id": "b"}, {"media_id": "c"}]},
            "media_metadata": {
                "a": {"status": "valid", "s": {"u": "https://preview.redd.it/a.jpg", "x": 1000, "y": 800},
                      "p": [{"u": "https://preview.redd.it/a108.jpg", "x": 108}, {"u": "https://preview.redd.it/a640.jpg", "x": 640},
                            {"u": "https://preview.redd.it/a960.jpg", "x": 960}]},
                "b": {"status": "valid", "s": {"mp4": "https://preview.redd.it/b.mp4", "gif": "https://preview.redd.it/b.gif"}},
                "c": {"status": "failed"}
            }
        });
        let card = reddit_card("u", &gallery).unwrap();
        assert!(card.sensitive);
        assert_eq!(card.media.len(), 2);
        assert_eq!(
            card.media[0].preview.as_deref(),
            Some("https://preview.redd.it/a640.jpg")
        );
        assert_eq!(card.media[0].alt.as_deref(), Some("one"));
        assert_eq!(card.media[1].kind, PostMediaKind::Gif);
        assert_eq!(card.media[1].url, "https://preview.redd.it/b.mp4");

        let album = json!({
            "title": "Shelf", "description": "Built it", "views": 900, "nsfw": false, "account_url": "maker",
            "images": [
                {"id": "AbC1234", "type": "image/jpeg", "link": "https://i.imgur.com/AbC1234.jpg", "width": 800, "height": 600},
                {"id": "Gif5678", "type": "image/gif", "animated": true, "link": "https://i.imgur.com/Gif5678.gif",
                 "mp4": "https://i.imgur.com/Gif5678.mp4"}
            ]
        });
        let card = imgur_card("https://imgur.com/a/x", &album).unwrap();
        assert_eq!((card.title.as_deref(), card.text.as_str()), (Some("Shelf"), "Built it"));
        assert_eq!(card.author_name, "maker");
        assert_eq!(
            card.media[0].preview.as_deref(),
            Some("https://i.imgur.com/AbC1234l.jpg")
        );
        assert_eq!(card.media[1].kind, PostMediaKind::Gif);
        assert_eq!(card.media[1].url, "https://i.imgur.com/Gif5678.mp4");
        assert_eq!(card.views, Some(900));
        assert!(imgur_card("u", &json!({"images": []})).is_none());
    }

    #[test]
    fn oembeds_become_cards() {
        let youtube = json!({"title": "Never Gonna Give You Up", "author_name": "Rick Astley",
                             "thumbnail_url": "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg",
                             "thumbnail_width": 480, "thumbnail_height": 360});
        let card = embed_card(
            "https://youtu.be/dQw4w9WgXcQ?si=share",
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
            EmbedSite::YouTube,
            &youtube,
        ).unwrap();
        assert_eq!(
            (card.title.as_deref(), card.author_name.as_str()),
            (Some("Never Gonna Give You Up"), "Rick Astley")
        );
        assert_eq!(card.network, PostNetwork::YouTube);
        assert_eq!(card.media[0].kind, PostMediaKind::Embed);
        // The card opens the link as posted; its player is the tidied link's.
        assert_eq!(card.url, "https://youtu.be/dQw4w9WgXcQ?si=share");
        assert_eq!(card.media[0].url, "https://www.youtube.com/watch?v=dQw4w9WgXcQ");
        assert_eq!((card.media[0].width, card.media[0].height), (Some(1280), Some(720)));

        let vimeo = json!({"title": "The New Vimeo Player", "author_name": "Vimeo", "duration": 62,
                           "description": "Rebuilt &amp; faster", "thumbnail_url": "https://i.vimeocdn.com/video/1.jpg",
                           "thumbnail_width": 295, "thumbnail_height": 166});
        let card = embed_card("https://vimeo.com/76979871", "https://vimeo.com/76979871", EmbedSite::Vimeo, &vimeo).unwrap();
        assert_eq!(card.text, "Rebuilt & faster");
        assert_eq!(card.media[0].duration_secs, Some(62));
        assert_eq!((card.media[0].width, card.media[0].height), (Some(295), Some(166)));

        // A TikTok that's gone answers with neither.
        assert!(embed_card("u", "u", EmbedSite::TikTok, &json!({"type": "video"})).is_none());
    }

    #[test]
    fn x_posts_become_cards() {
        let x = |user: &str, id: &str| Some(PostLink::X { user: user.into(), id: id.into() });
        assert_eq!(parse("https://x.com/jack/status/20"), x("jack", "20"));
        assert_eq!(
            parse("https://twitter.com/NASA/status/1856750476430725455/photo/1?s=20"),
            x("NASA", "1856750476430725455")
        );
        assert_eq!(parse("https://mobile.x.com/i/web/status/123"), x("i", "123"));
        for url in ["https://x.com/jack", "https://x.com/jack/status/abc", "http://x.com/jack/status/20"] {
            assert_eq!(parse(url), None, "{url}");
        }

        let oembed = json!({"author_name": "jack", "html": "<blockquote class=\"twitter-tweet\" data-dnt=\"true\"><p lang=\"en\" dir=\"ltr\">just setting up my twttr<br>&amp; more <a href=\"https://t.co/abc\">pic.x.com/abc</a></p>&mdash; jack (@jack) <a href=\"https://x.com/jack/status/20\">March 21, 2006</a></blockquote>\n"});
        let card = x_card("https://x.com/jack/status/20", "20", &oembed).unwrap();
        assert_eq!(card.text, "just setting up my twttr\n& more");
        assert_eq!((card.author_name.as_str(), card.author_handle.as_str()), ("jack", "@jack"));
        assert_eq!(card.network, PostNetwork::X);
        // Too old to say when from the ID.
        assert_eq!(card.created_ms, None);
        // 2024-11-13T17:26:24 UTC, from the snowflake.
        assert_eq!(x_post_ms("1856750476430725455").map(|ms| ms / 1000), Some(1731518784));
        assert!(x_card("u", "1", &json!({"html": ""})).is_none());
    }

    #[test]
    fn fx_twitter_posts_become_cards() {
        let status = json!({
            "type": "status", "text": "Hubble on your birthday\n\nTake a look", "created_timestamp": 1142974214,
            "possibly_sensitive": false, "replies": 3, "reposts": 12, "likes": 1857, "views": 90000,
            "author": {"name": "NASA", "screen_name": "NASA", "avatar_url": "https://pbs.twimg.com/profile_images/1/a_200x200.jpg"},
            "media": {"all": [
                {"type": "photo", "url": "https://pbs.twimg.com/media/HYk.jpg?name=orig", "width": 2948, "height": 2321,
                 "altText": "A swirling galaxy"},
                {"type": "video", "url": "https://video.twimg.com/v/vid/avc1/3840x2160/big.mp4", "width": 3840, "height": 2160,
                 "thumbnail_url": "https://pbs.twimg.com/thumb.jpg", "duration": 27.12, "formats": [
                    {"url": "https://video.twimg.com/v/vid/avc1/1920x1080/hd.mp4?tag=29", "bitrate": 10368000, "container": "mp4"},
                    {"url": "https://video.twimg.com/v/vid/avc1/3840x2160/big.mp4?tag=29", "bitrate": 25128000, "container": "mp4"},
                    {"url": "https://video.twimg.com/v/vid/avc1/1280x720/sd.mp4?tag=29", "bitrate": 2176000, "container": "mp4"}]},
                {"type": "gif", "url": "https://video.twimg.com/tweet_video/loop.mp4", "width": 480, "height": 270,
                 "thumbnail_url": "https://pbs.twimg.com/loop.jpg"},
                {"type": "mosaic_photo", "formats": {"webp": "https://mosaic.example/x.webp"}}
            ]},
            "quote": {"type": "status", "text": "the quoted one", "author": {"name": "Hubble", "screen_name": "NASAHubble"}}
        });
        let card = fx_twitter_card("https://x.com/NASA/status/1", &status).unwrap();
        assert_eq!((card.author_name.as_str(), card.author_handle.as_str()), ("NASA", "@NASA"));
        assert_eq!(card.text, "Hubble on your birthday\n\nTake a look");
        assert_eq!(card.created_ms, Some(1_142_974_214_000));
        assert_eq!((card.replies, card.reposts, card.likes, card.views), (Some(3), Some(12), Some(1857), Some(90000)));
        let kinds: Vec<_> = card.media.iter().map(|m| m.kind).collect();
        assert_eq!(kinds, [PostMediaKind::Image, PostMediaKind::Video, PostMediaKind::Gif]);
        assert_eq!(card.media[0].url, "https://pbs.twimg.com/media/HYk.jpg?name=large");
        assert_eq!(card.media[0].preview.as_deref(), Some("https://pbs.twimg.com/media/HYk.jpg?name=medium"));
        assert_eq!(card.media[0].alt.as_deref(), Some("A swirling galaxy"));
        // No HLS here: the biggest MP4 up to 1080p.
        assert_eq!(card.media[1].url, "https://video.twimg.com/v/vid/avc1/1920x1080/hd.mp4?tag=29");
        assert_eq!(card.media[1].duration_secs, Some(27));
        let quote = card.quote.unwrap();
        assert_eq!((quote.author_handle.as_str(), quote.text.as_str()), ("@NASAHubble", "the quoted one"));

        // With HLS, that.
        let video = json!({"url": "https://video.twimg.com/a.mp4", "formats": [
            {"url": "https://video.twimg.com/pl/a.m3u8", "container": "m3u8"},
            {"url": "https://video.twimg.com/vid/avc1/640x360/a.mp4", "bitrate": 832000, "container": "mp4"}]});
        assert_eq!(fx_video_url(&video).as_deref(), Some("https://video.twimg.com/pl/a.m3u8"));
        // A post that's gone.
        assert!(fx_twitter_card("u", &json!({"type": "tombstone", "reason": "deleted"})).is_none());
    }

    #[test]
    fn mastodon_posts_become_cards() {
        let status = json!({
            "created_at": "2026-07-16T10:19:09.512Z",
            "sensitive": true,
            "spoiler_text": "cat pics",
            "content": "<p>Look</p>",
            "account": {"username": "Mastodon", "acct": "Mastodon", "display_name": "",
                        "avatar": "https://files.mastodon.social/a.png"},
            "media_attachments": [
                {"type": "image", "url": "https://files.mastodon.social/o.png",
                 "preview_url": "https://files.mastodon.social/s.png", "description": "a cat",
                 "meta": {"original": {"width": 734, "height": 517}}},
                {"type": "gifv", "url": "https://files.mastodon.social/g.mp4"},
                {"type": "unknown", "url": "https://files.mastodon.social/x"}
            ],
            "replies_count": 20, "reblogs_count": 361, "favourites_count": 521,
            "quote": {"state": "accepted", "quoted_status": {
                "content": "<p>first</p>", "account": {"acct": "al@example.org", "display_name": "Al"}}}
        });
        let card = fediverse_card("https://mastodon.social/@Mastodon/1", "mastodon.social", &status).unwrap();
        assert_eq!(card.author_name, "Mastodon");
        assert_eq!(card.author_handle, "@Mastodon@mastodon.social");
        assert_eq!(card.site, "mastodon.social");
        assert_eq!(card.text, "Look");
        assert_eq!(card.warning.as_deref(), Some("cat pics"));
        assert!(card.sensitive);
        assert_eq!(card.media.len(), 2);
        assert_eq!(card.media[0].alt.as_deref(), Some("a cat"));
        assert_eq!(card.media[0].width, Some(734));
        assert_eq!(card.media[1].kind, PostMediaKind::Gif);
        let quote = card.quote.unwrap();
        assert_eq!(
            (
                quote.author_name.as_str(),
                quote.author_handle.as_str(),
                quote.text.as_str()
            ),
            ("Al", "@al@example.org", "first")
        );
        assert_eq!(
            (card.replies, card.reposts, card.likes),
            (Some(20), Some(361), Some(521))
        );

        // A boost shows the boosted post.
        let boost = json!({"account": {"acct": "booster"}, "content": "",
                           "reblog": {"account": {"acct": "orig"}, "content": "<p>original</p>"}});
        let card = fediverse_card("u", "example.org", &boost).unwrap();
        assert_eq!(
            (card.author_handle.as_str(), card.text.as_str()),
            ("@orig@example.org", "original")
        );
    }

    #[test]
    fn open_source_sites_become_cards() {
        let lemmy = |host: &str, id: &str, comment| PostLink::Lemmy {
            host: host.into(),
            id: id.into(),
            comment,
        };
        assert_eq!(parse("https://lemmy.world/post/55147696"), Some(lemmy("lemmy.world", "55147696", false)));
        assert_eq!(parse("https://lemmy.world/comment/11305203"), Some(lemmy("lemmy.world", "11305203", true)));
        assert_eq!(
            parse("https://piefed.example/c/memes@lemmy.world/p/1102522/ha"),
            Some(lemmy("piefed.example", "1102522", false))
        );
        assert_eq!(
            parse("https://misskey.io/notes/auaopvdp7gs802a1"),
            Some(PostLink::Misskey {
                host: "misskey.io".into(),
                id: "auaopvdp7gs802a1".into()
            })
        );
        assert_eq!(
            parse("https://pixelfed.social/p/Laszlo/1033661198965978088"),
            Some(PostLink::ActivityPub {
                url: "https://pixelfed.social/p/Laszlo/1033661198965978088".into()
            })
        );
        // The sites that show another's posts get that post's card.
        assert_eq!(
            parse("https://xcancel.com/jack/status/20#m"),
            Some(PostLink::X {
                user: "jack".into(),
                id: "20".into()
            })
        );
        assert_eq!(
            parse("https://yewtu.be/watch?v=dQw4w9WgXcQ&t=5"),
            Some(PostLink::Embed {
                site: EmbedSite::YouTube,
                url: "https://www.youtube.com/watch?v=dQw4w9WgXcQ".into()
            })
        );
        assert_eq!(
            parse("https://proxitok.example/@scout2015/video/6718335390845095173"),
            Some(PostLink::Embed {
                site: EmbedSite::TikTok,
                url: "https://www.tiktok.com/@scout2015/video/6718335390845095173".into()
            })
        );
        let share = |url: &str| Some(PostLink::RedditShare { url: url.into() });
        assert_eq!(parse("https://v.redd.it/60z6plfyqyih1"), share("https://v.redd.it/60z6plfyqyih1"));
        assert_eq!(
            parse("https://reddit.com/r/aww/s/AbCdEf1234?utm=x"),
            share("https://www.reddit.com/r/aww/s/AbCdEf1234")
        );
        assert_eq!(parse("https://v.redd.it/60z6plfyqyih1/DASH_720.mp4"), None);
        assert_eq!(parse("https://www.reddit.com/r/aww/s/"), None);
        assert_eq!(
            parse("https://redlib.example/r/aww/comments/1abcdef/a_cat/"),
            Some(PostLink::Reddit { id: "1abcdef".into() })
        );
        assert_eq!(
            parse("https://deer.social/profile/bsky.app/post/3n2opitysuc2j"),
            Some(PostLink::Bluesky {
                actor: "bsky.app".into(),
                rkey: "3n2opitysuc2j".into()
            })
        );
        for url in [
            "https://yewtu.be/watch?v=short",
            "https://lemmy.world/post/abc",
            "https://misskey.io/notes/a",
            "https://10.0.0.1/post/1",
            "https://pixelfed.social/p/@me/1",
        ] {
            assert_eq!(parse(url), None, "{url}");
        }
    }

    #[test]
    fn lemmy_posts_and_comments_become_cards() {
        let view = json!({
            "post": {"name": "Pen and ink", "body": "9 x 5 inches", "url": "https://lemmy.world/pictrs/image/a.jpeg",
                     "url_content_type": "image/jpeg", "thumbnail_url": "https://lemmy.world/pictrs/image/t.jpeg",
                     "nsfw": false, "published": "2026-12-03T05:55:22.247429"},
            "community": {"name": "artshare", "actor_id": "https://lemmy.world/c/artshare", "icon": "https://lemmy.world/i.png"},
            "creator": {"name": "Hawanja", "actor_id": "https://lemmy.ml/u/Hawanja"},
            "image_details": {"width": 410, "height": 512},
            "counts": {"comments": 3, "score": -2}
        });
        let card = lemmy_card("u", "lemmy.world", &view).unwrap();
        assert_eq!(card.network, PostNetwork::Lemmy);
        assert_eq!(card.title.as_deref(), Some("Pen and ink"));
        assert_eq!(card.author_name, "!artshare@lemmy.world");
        assert_eq!(card.author_handle, "@Hawanja@lemmy.ml");
        assert_eq!(card.media[0].kind, PostMediaKind::Image);
        assert_eq!(card.media[0].width, Some(410));
        assert_eq!((card.replies, card.likes), (Some(3), Some(0)));
        assert_eq!(card.created_ms, Some(1_796_277_322_247));

        // A link post shares its link at the end of the text; PieFed's names.
        let piefed = json!({
            "post": {"title": "News", "url": "https://example.org/story", "url_content_type": "text/html"},
            "community": {"name": "news", "actor_id": "https://piefed.example/c/news"},
            "creator": {"user_name": "kim", "actor_id": "https://piefed.example/u/kim"},
            "counts": {"comments": 1, "score": 9}
        });
        let card = lemmy_card("u", "piefed.example", &piefed).unwrap();
        assert_eq!(card.text, "https://example.org/story");
        assert!(card.media.is_empty());
        assert_eq!(card.author_handle, "@kim@piefed.example");

        let comment = json!({
            "comment": {"content": "Hope is permitted.", "published": "2024-07-08T10:00:00Z"},
            "creator": {"name": "Plume", "display_name": "Plume (She/Her)", "actor_id": "https://lemmy.blahaj.zone/u/Plume"},
            "post": {"name": "Elections"},
            "counts": {"score": 120, "child_count": 4}
        });
        let card = lemmy_comment_card("u", "lemmy.world", &comment).unwrap();
        assert_eq!(card.author_name, "Plume (She/Her)");
        assert_eq!(card.author_handle, "@Plume@lemmy.blahaj.zone");
        assert_eq!(card.title.as_deref(), Some("Elections"));
        assert_eq!((card.replies, card.likes), (Some(4), Some(120)));
    }

    #[test]
    fn misskey_notes_become_cards() {
        let user = json!({"username": "kiki", "name": "Kiki", "host": null, "avatarUrl": "https://m.example/a.webp"});
        let note = json!({
            "text": "a cat", "cw": "cats", "createdAt": "2026-12-03T05:34:50.653Z", "user": user,
            "repliesCount": 1, "renoteCount": 2, "reactionCount": 3,
            "files": [{"type": "image/webp", "url": "https://m.example/1.webp", "thumbnailUrl": "https://m.example/t.webp",
                       "isSensitive": true, "comment": "a cat", "properties": {"width": 900, "height": 1500}},
                      {"type": "application/pdf", "url": "https://m.example/x.pdf"}],
            "renote": {"text": "dogs", "user": {"username": "rex", "host": "other.example"}}
        });
        let card = misskey_card("u", "misskey.io", &note).unwrap();
        assert_eq!(card.author_handle, "@kiki@misskey.io");
        assert_eq!(card.warning.as_deref(), Some("cats"));
        assert!(card.sensitive);
        assert_eq!(card.media.len(), 1);
        assert_eq!(card.media[0].alt.as_deref(), Some("a cat"));
        assert_eq!(card.quote.as_ref().unwrap().author_handle, "@rex@other.example");
        assert_eq!((card.replies, card.reposts, card.likes), (Some(1), Some(2), Some(3)));

        // A renote with nothing of its own is the note it renotes.
        let renote = json!({"text": null, "files": [], "user": user, "renote": {"text": "dogs", "user": {"username": "rex", "host": "other.example"}}});
        let card = misskey_card("u", "misskey.io", &renote).unwrap();
        assert_eq!(card.text, "dogs");
        assert_eq!(card.author_handle, "@rex@other.example");
        assert!(card.quote.is_none());
    }

    #[test]
    fn activity_pub_posts_become_cards() {
        let object = json!({
            "id": "https://pixelfed.social/p/Laszlo/1", "type": "Note", "summary": null, "sensitive": false,
            "content": "Waldbaumläufer<br />\n<a href=\"https://pixelfed.social/discover/tags/birds\">#birds</a>",
            "published": "2026-12-02T08:40:34Z",
            "attributedTo": "https://pixelfed.social/users/Laszlo",
            "attachment": [{"type": "Image", "mediaType": "image/jpeg", "url": "https://pxscdn.com/a.jpg", "name": "A bird", "width": 1080}],
            "likes": {"totalItems": 250}, "shares": {"totalItems": 61}
        });
        assert_eq!(ap_author(&object).as_deref(), Some("https://pixelfed.social/users/Laszlo"));
        let actor = json!({"id": "https://pixelfed.social/users/Laszlo", "preferredUsername": "Laszlo", "name": "László",
                           "icon": {"type": "Image", "url": "https://pxscdn.com/avatar.jpg"}});
        let card = activity_pub_card("https://pixelfed.social/p/Laszlo/1", &object, &actor).unwrap();
        assert_eq!(card.network, PostNetwork::Fediverse);
        assert_eq!(card.author_name, "László");
        assert_eq!(card.author_handle, "@Laszlo@pixelfed.social");
        assert_eq!(card.author_avatar.as_deref(), Some("https://pxscdn.com/avatar.jpg"));
        assert!(card.text.starts_with("Waldbaumläufer"));
        assert_eq!(card.media[0].alt.as_deref(), Some("A bird"));
        assert_eq!((card.likes, card.reposts), (Some(250), Some(61)));

        // PeerTube's name the channel too: the person is who posted.
        let video = json!({"attributedTo": [{"type": "Group", "id": "https://t.example/c/ch"}, {"type": "Person", "id": "https://t.example/a/me"}]});
        assert_eq!(ap_author(&video).as_deref(), Some("https://t.example/a/me"));
        // Only posts.
        assert!(activity_pub_card("https://x.example/p/a/1", &json!({"type": "Person"}), &actor).is_none());
    }
}

