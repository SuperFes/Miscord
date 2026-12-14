//! Cards for games on the stores besides Steam, each from what it tells
//! everyone without an account: the Epic Games Store through the GraphQL its
//! store answers; GOG, PlayStation, Nintendo's US store, Humble, itch.io and
//! GamersGate through what their pages carry; Xbox and the Microsoft Store
//! through Microsoft's display catalog; and Nintendo's prices, with a sale's
//! end, through its price API. Priced in the user's country, where the store
//! asks which.

use serde::Serialize;
use serde_json::Value;

use super::sites::{GameInfo, attr_after, meta};
use super::{
    MAX_DESCRIPTION, PostCard, PostLink, PostMedia, PostMediaKind, PostNetwork, count, decode_entities, html_text,
    text, web_url,
};

/// The stores besides Steam that games get cards from.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum GameStore {
    Epic,
    Gog,
    /// Xbox's store and the Microsoft Store, one catalog.
    Microsoft,
    PlayStation,
    /// Nintendo's US store, by a product's address.
    NintendoUs,
    /// Nintendo's European stores, by a game's ID there.
    NintendoEu,
    Humble,
    HumbleBundle,
    Itch,
    GamersGate,
}

impl GameStore {
    pub fn name(self) -> &'static str {
        match self {
            GameStore::Epic => "Epic Games Store",
            GameStore::Gog => "GOG",
            GameStore::Microsoft => "Microsoft Store",
            GameStore::PlayStation => "PlayStation Store",
            GameStore::NintendoUs | GameStore::NintendoEu => "Nintendo eShop",
            GameStore::Humble => "Humble Store",
            GameStore::HumbleBundle => "Humble Bundle",
            GameStore::Itch => "itch.io",
            GameStore::GamersGate => "GamersGate",
        }
    }
}

/// A link to a game on one of the stores: what the store knows it by, and
/// for PlayStation the store's own locale from the link.
pub(super) fn store_link(host: &str, parts: &[&str]) -> Option<PostLink> {
    let slug = |s: &str, max: usize| {
        (1..=max).contains(&s.len())
            && s.chars()
                .all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | '.'))
    };
    let link = |store, id: &str, extra: Option<&str>| {
        Some(PostLink::GameStore {
            store,
            id: id.to_owned(),
            extra: extra.map(str::to_owned),
        })
    };
    match host {
        "store.epicgames.com" | "www.epicgames.com" => match parts {
            ["p", id, ..] | [_, "p", id, ..] | ["store", _, "p", id, ..] if slug(id, 120) => {
                link(GameStore::Epic, id, None)
            }
            _ => None,
        },
        "gog.com" | "www.gog.com" => match parts {
            ["game", id] | [_, "game", id] if slug(id, 120) => link(GameStore::Gog, id, None),
            _ => None,
        },
        "xbox.com" | "www.xbox.com" | "apps.microsoft.com" | "www.microsoft.com" => {
            // 9NBLGGH4NNS1, and desktop apps' XP89DCGQ3K6VLD.
            let big_id = |s: &str| matches!(s.len(), 12 | 14) && s.chars().all(|c| c.is_ascii_alphanumeric());
            match parts {
                [.., "games", "store", _, id] | [.., "detail", id] | [.., "detail", _, id] | [.., "p", _, id]
                    if big_id(id) =>
                {
                    link(GameStore::Microsoft, &id.to_ascii_uppercase(), None)
                }
                _ => None,
            }
        }
        "store.playstation.com" => match parts {
            [locale, kind @ ("concept" | "product"), id, ..] if slug(locale, 8) && slug(id, 60) => {
                link(GameStore::PlayStation, &format!("{kind}/{id}"), Some(locale))
            }
            [kind @ ("concept" | "product"), id, ..] if slug(id, 60) => {
                link(GameStore::PlayStation, &format!("{kind}/{id}"), None)
            }
            _ => None,
        },
        "nintendo.com" | "www.nintendo.com" => match parts {
            [_, "store", "products", key, ..] | ["store", "products", key, ..] if slug(key, 120) => {
                link(GameStore::NintendoUs, key, None)
            }
            [locale, "Games", .., page] if page.ends_with(".html") => {
                let id = page.trim_end_matches(".html").rsplit('-').next()?;
                (slug(locale, 8) && !id.is_empty() && id.len() <= 12 && id.chars().all(|c| c.is_ascii_digit())).then(
                    || PostLink::GameStore {
                        store: GameStore::NintendoEu,
                        id: id.to_owned(),
                        extra: Some((*locale).to_owned()),
                    },
                )
            }
            _ => None,
        },
        "humblebundle.com" | "www.humblebundle.com" => match parts {
            ["store", id] if slug(id, 120) && !matches!(*id, "search" | "promo" | "api") => {
                link(GameStore::Humble, id, None)
            }
            ["games", id] if slug(id, 120) => link(GameStore::HumbleBundle, id, None),
            _ => None,
        },
        "gamersgate.com" | "www.gamersgate.com" => match parts {
            ["product", id] if slug(id, 120) => link(GameStore::GamersGate, id, None),
            _ => None,
        },
        _ => {
            let user = host.strip_suffix(".itch.io").filter(|u| slug(u, 63) && *u != "www")?;
            match parts {
                [game] if slug(game, 120) => link(GameStore::Itch, game, Some(user)),
                _ => None,
            }
        }
    }
}

/// An amount in a currency, as people write it.
pub fn money(amount: f64, currency: &str) -> String {
    let whole = matches!(currency, "JPY" | "KRW" | "CLP" | "VND" | "IDR" | "HUF" | "ISK" | "TWD");
    let n = if whole {
        format!("{}", amount.round() as i64)
    } else {
        format!("{amount:.2}")
    };
    match currency {
        "USD" => format!("${n}"),
        "EUR" => format!("{n}€"),
        "GBP" => format!("£{n}"),
        "CAD" => format!("CA${n}"),
        "AUD" => format!("A${n}"),
        "NZD" => format!("NZ${n}"),
        "JPY" => format!("¥{n}"),
        "BRL" => format!("R${n}"),
        "INR" => format!("₹{n}"),
        "KRW" => format!("₩{n}"),
        "PLN" => format!("{n} zł"),
        "CHF" => format!("CHF {n}"),
        "MXN" => format!("Mex${n}"),
        _ => format!("{n} {currency}"),
    }
}

pub(super) fn ms_of(date: &str) -> Option<u64> {
    let ts: jiff::Timestamp = date.parse().ok()?;
    u64::try_from(ts.as_millisecond()).ok()
}

/// "2020-12-10T00:00:00.000Z" → "Dec 10, 2020".
pub(super) fn day(date: &str) -> Option<String> {
    let ts: jiff::Timestamp = date.parse().ok()?;
    Some(ts.strftime("%b %-d, %Y").to_string())
}

pub(super) fn short(s: &str) -> String {
    match s.char_indices().nth(MAX_DESCRIPTION) {
        Some((end, _)) => format!("{}…", s[..end].trim_end()),
        None => s.to_owned(),
    }
}

fn store_card(
    url: &str,
    store: GameStore,
    title: String,
    description: &str,
    picture: Option<String>,
    game: GameInfo,
) -> PostCard {
    PostCard {
        url: url.to_owned(),
        network: PostNetwork::GameStore,
        site: store.name().to_owned(),
        author_name: String::new(),
        author_handle: String::new(),
        author_avatar: None,
        text: short(description.trim()),
        warning: None,
        sensitive: false,
        created_ms: None,
        media: picture
            .filter(|p| p.starts_with("https://"))
            .map(|p| PostMedia {
                kind: PostMediaKind::Image,
                url: p,
                preview: None,
                alt: Some(title.clone()),
                width: Some(1280),
                height: Some(720),
                duration_secs: None,
            })
            .into_iter()
            .collect(),
        quote: None,
        replies: None,
        reposts: None,
        likes: None,
        title: Some(title),
        views: None,
        game: Some(game),
        app: None,
    }
}

/// A discount from what something cost and costs, when there's one.
fn percent_off(original: f64, now: f64) -> Option<u32> {
    (original > 0.0 && now < original)
        .then(|| ((1.0 - now / original) * 100.0).round() as u32)
        .filter(|p| *p > 0)
}

/// A rating out of five, as its card says it.
fn stars(rating: f64) -> String {
    format!("{:.1} ★", rating)
}

fn strings(v: Option<&Value>, field: &str) -> Vec<String> {
    v.and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(|v| match v {
            Value::String(s) => Some(s.trim().to_owned()),
            _ => text(v, field),
        })
        .filter(|s| !s.is_empty())
        .take(4)
        .collect()
}

// ── Epic ────────────────────────────────────────────────────────────────

/// What the Epic Games Store is asked, for a game's page by its address.
pub fn epic_query(slug: &str, country: &str) -> Value {
    serde_json::json!({
        "query": "query($slug:String!,$locale:String!,$country:String!){StorePageMapping{mapping(pageSlug:$slug){mappings{offer(locale:$locale){title description releaseDate developerDisplayName publisherDisplayName keyImages{type url} tags{name groupName} price(country:$country){totalPrice{discountPrice originalPrice currencyCode fmtPrice(locale:$locale){originalPrice discountPrice}} lineOffers{appliedRules{endDate}}}}}}}}",
        "variables": { "slug": slug, "locale": "en-US", "country": country },
    })
}

/// A game on the Epic Games Store, from its answer to [epic_query].
pub fn epic_card(url: &str, answer: &Value) -> Option<PostCard> {
    let offer = answer.pointer("/data/StorePageMapping/mapping/mappings/offer")?;
    let title = text(offer, "title")?;
    let images = offer.get("keyImages").and_then(Value::as_array);
    let image = |kind: &str| {
        images
            .into_iter()
            .flatten()
            .find(|i| i.get("type").and_then(Value::as_str) == Some(kind))
            .and_then(|i| web_url(i, "url"))
    };
    let tags = |group: &str| -> Vec<String> {
        offer
            .get("tags")
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
            .filter(|t| t.get("groupName").and_then(Value::as_str) == Some(group))
            .filter_map(|t| text(t, "name"))
            .take(4)
            .collect()
    };
    let total = offer.pointer("/price/totalPrice");
    let original = total.and_then(|t| t.get("originalPrice")?.as_u64());
    let now = total.and_then(|t| t.get("discountPrice")?.as_u64());
    let shown = |key: &str| total.and_then(|t| t.pointer(&format!("/fmtPrice/{key}"))?.as_str().map(str::to_owned));
    let discount = match (original, now) {
        (Some(o), Some(n)) => percent_off(o as f64, n as f64),
        _ => None,
    };
    let ends = offer
        .pointer("/price/lineOffers/0/appliedRules")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(|r| ms_of(r.get("endDate")?.as_str()?))
        .min();
    let release = text(offer, "releaseDate");
    let game = GameInfo {
        price: match now {
            Some(0) => Some("Free".into()),
            _ => shown("discountPrice"),
        },
        original_price: discount.and(shown("originalPrice")),
        discount_percent: discount,
        sale_ends_ms: ends.filter(|_| discount.is_some()),
        coming_soon: release.as_deref().and_then(ms_of).is_some_and(|ms| ms > now_ms()),
        release: release.as_deref().and_then(day),
        platforms: tags("platform")
            .into_iter()
            .map(|p| if p == "Mac OS" { "macOS".into() } else { p })
            .collect(),
        genres: tags("genre"),
        developers: text(offer, "developerDisplayName").into_iter().collect(),
        ..Default::default()
    };
    let picture = image("OfferImageWide").or_else(|| image("DieselStoreFrontWide"));
    Some(store_card(
        url,
        GameStore::Epic,
        title,
        &text(offer, "description").unwrap_or_default(),
        picture,
        game,
    ))
}

fn now_ms() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

// ── Pages' structured data ──────────────────────────────────────────────

/// The `<script type="application/ld+json">` blocks of a page, the
/// schema.org Product among them, read leniently.
fn ld_json(html: &str) -> Vec<Value> {
    let mut out = Vec::new();
    let mut rest = html;
    while let Some(at) = rest.find("application/ld+json") {
        rest = &rest[at..];
        let Some(open) = rest.find('>') else { break };
        let Some(close) = rest.find("</script>") else { break };
        if open < close
            && let Ok(v) = serde_json::from_str::<Value>(rest[open + 1..close].trim())
        {
            match v {
                Value::Array(items) => out.extend(items),
                v => out.push(v),
            }
        }
        rest = &rest[close..];
    }
    out
}

fn ld_product(html: &str) -> Option<Value> {
    ld_json(html).into_iter().find(|v| match v.get("@type") {
        Some(Value::String(t)) => t == "Product" || t == "VideoGame",
        Some(Value::Array(ts)) => ts.iter().any(|t| matches!(t.as_str(), Some("Product" | "VideoGame"))),
        _ => false,
    })
}

/// The JSON object that starts at `marker` in `s`.
fn object_at(s: &str, marker: &str) -> Option<Value> {
    let at = s.find(marker)?;
    let start = at + s[at..].find('{')?;
    serde_json::Deserializer::from_str(&s[start..])
        .into_iter::<Value>()
        .next()?
        .ok()
}

pub(super) fn number(v: Option<&Value>) -> Option<f64> {
    match v? {
        Value::Number(n) => n.as_f64(),
        Value::String(s) => s.trim().parse().ok(),
        _ => None,
    }
}

// ── GOG ─────────────────────────────────────────────────────────────────

/// A time GOG writes for when an offer ends, "01/03/2027 10:00 EET".
fn gog_offer_end(html: &str) -> Option<u64> {
    let at = html.find("class=\"product-actions__time\"")?;
    let start = at + html[at..].find('>')? + 1;
    let end = start + html[start..].find('<')?;
    let mut words = html[start..end].split_whitespace();
    let (date, time, zone) = (words.next()?, words.next()?, words.next().unwrap_or("UTC"));
    let mut d = date.split('/').map(|p| p.parse::<i32>().ok());
    let (month, day, year) = (d.next()??, d.next()??, d.next()??);
    let (hour, minute) = time.split_once(':')?;
    let offset = match zone {
        "UTC" | "GMT" => 0,
        "WET" => 0,
        "BST" | "CET" | "WEST" => 1,
        "CEST" | "EET" => 2,
        "EEST" | "MSK" => 3,
        "EST" => -5,
        "EDT" => -4,
        "PST" => -8,
        "PDT" => -7,
        _ => return None,
    };
    let local =
        jiff::civil::date(year as i16, month as i8, day as i8).at(hour.parse().ok()?, minute.parse().ok()?, 0, 0);
    let utc = jiff::tz::offset(offset).to_timestamp(local).ok()?;
    u64::try_from(utc.as_millisecond()).ok()
}

/// A game on GOG, from its page: the card's data the page keeps for its
/// script (`productcardData`), the schema.org Product for its price and
/// rating, and when an offer ends, as the page writes it.
pub fn gog_card(url: &str, html: &str) -> Option<PostCard> {
    let product = object_at(html, "cardProduct:")?;
    let title = text(&product, "title")?;
    let price = product.get("price");
    let ld = ld_product(html);
    let currency = ld
        .as_ref()
        .and_then(|l| {
            l.pointer("/offers/0/priceCurrency")
                .or_else(|| l.pointer("/offers/priceCurrency"))
        })
        .and_then(Value::as_str)
        .unwrap_or("USD")
        .to_owned();
    let final_amount = number(price.and_then(|p| p.get("finalAmount")));
    let base = number(price.and_then(|p| p.get("baseAmount")));
    let discount = number(price.and_then(|p| p.get("discountPercentage")))
        .map(|d| d.round() as u32)
        .filter(|d| *d > 0);
    let free = price.and_then(|p| p.get("isFree")).and_then(Value::as_bool) == Some(true);
    let rating = ld.as_ref().and_then(|l| l.get("aggregateRating"));
    let ends = gog_offer_end(html).or_else(|| {
        let until = ld
            .as_ref()?
            .pointer("/offers/0/priceValidUntil")
            .or_else(|| ld.as_ref()?.pointer("/offers/priceValidUntil"))?;
        ms_of(&format!("{}T23:59:59Z", until.as_str()?))
    });
    // The day as GOG writes it, not moved across time zones.
    let release = text(&product, "globalReleaseDate").and_then(|d| {
        let date: jiff::civil::Date = d.get(..10)?.parse().ok()?;
        Some(date.strftime("%b %-d, %Y").to_string())
    });
    let game = GameInfo {
        price: if free {
            Some("Free".into())
        } else {
            final_amount.map(|a| money(a, &currency))
        },
        original_price: discount.and(base).map(|a| money(a, &currency)),
        discount_percent: discount,
        sale_ends_ms: ends.filter(|_| discount.is_some()),
        release,
        coming_soon: product.get("isComingSoon").and_then(Value::as_bool) == Some(true),
        early_access: product
            .get("inDevelopment")
            .and_then(|d| d.get("active"))
            .and_then(Value::as_bool)
            == Some(true),
        reviews: number(rating.and_then(|r| r.get("ratingValue"))).map(stars),
        review_count: rating.and_then(|r| count(r, "ratingCount")),
        platforms: product
            .get("supportedOperatingSystems")
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
            .filter_map(|o| o.pointer("/operatingSystem/name")?.as_str())
            .map(|o| match o {
                "windows" => "Windows".to_owned(),
                "osx" | "mac" => "macOS".to_owned(),
                "linux" => "Linux".to_owned(),
                other => other.to_owned(),
            })
            .collect(),
        genres: strings(product.get("genres"), "name"),
        developers: strings(product.get("developers"), "name"),
        ..Default::default()
    };
    let description = ld.as_ref().and_then(|l| text(l, "description")).unwrap_or_default();
    let picture = web_url(&product, "galaxyBackgroundImage").or_else(|| web_url(&product, "backgroundImage"));
    Some(store_card(url, GameStore::Gog, title, &description, picture, game))
}

// ── Microsoft ───────────────────────────────────────────────────────────

/// A game on Xbox's store or the Microsoft Store, from Microsoft's display
/// catalog: the availability that's bought (not a Game Pass member's
/// price), its sale's end, the rating, and where it plays.
pub fn microsoft_card(url: &str, product: &Value) -> Option<PostCard> {
    let props = product.pointer("/LocalizedProperties/0")?;
    let title = text(props, "ProductTitle")?;
    let images = props.get("Images").and_then(Value::as_array);
    let image = |purpose: &str| {
        images
            .into_iter()
            .flatten()
            .find(|i| i.get("ImagePurpose").and_then(Value::as_str) == Some(purpose))
            .and_then(|i| i.get("Uri")?.as_str())
            .map(|u| {
                if u.starts_with("//") {
                    format!("https:{u}")
                } else {
                    u.to_owned()
                }
            })
    };
    let availability = product
        .get("DisplaySkuAvailabilities")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .flat_map(|s| s.get("Availabilities").and_then(Value::as_array).into_iter().flatten())
        .find(|a| {
            let buys = a
                .get("Actions")
                .and_then(Value::as_array)
                .is_some_and(|acts| acts.iter().any(|x| x.as_str() == Some("Purchase")));
            let member = a.get("RemediationRequired").and_then(Value::as_bool) == Some(true);
            buys && !member
        });
    let price = availability.and_then(|a| a.pointer("/OrderManagementData/Price"));
    let currency = price
        .and_then(|p| text(p, "CurrencyCode"))
        .unwrap_or_else(|| "USD".into());
    let list = number(price.and_then(|p| p.get("ListPrice")));
    let msrp = number(price.and_then(|p| p.get("MSRP")));
    let discount = match (msrp, list) {
        (Some(m), Some(l)) => percent_off(m, l),
        _ => None,
    };
    let ends = availability
        .and_then(|a| a.pointer("/Conditions/EndDate")?.as_str())
        .and_then(ms_of)
        .filter(|ms| *ms < 253_000_000_000_000);
    let usage = product
        .pointer("/MarketProperties/0/UsageData")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .find(|u| u.get("AggregateTimeSpan").and_then(Value::as_str) == Some("AllTime"));
    let mut platforms = Vec::new();
    for p in availability
        .and_then(|a| a.pointer("/Conditions/ClientConditions/AllowedPlatforms"))
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(|p| p.get("PlatformName")?.as_str())
    {
        let name = match p {
            "Windows.Desktop" => "Windows",
            "Windows.Xbox" => "Xbox",
            _ => continue,
        };
        if !platforms.iter().any(|x| x == name) {
            platforms.push(name.to_owned());
        }
    }
    let release = product
        .pointer("/MarketProperties/0/OriginalReleaseDate")
        .and_then(Value::as_str);
    let store = if platforms.iter().any(|p| p == "Xbox") {
        "Xbox"
    } else {
        "Microsoft Store"
    };
    let game = GameInfo {
        price: list.map(|l| if l == 0.0 { "Free".into() } else { money(l, &currency) }),
        original_price: discount.and(msrp).map(|m| money(m, &currency)),
        discount_percent: discount,
        sale_ends_ms: ends.filter(|_| discount.is_some()),
        coming_soon: release.and_then(ms_of).is_some_and(|ms| ms > now_ms()),
        release: release.and_then(day),
        reviews: number(usage.and_then(|u| u.get("AverageRating")))
            .filter(|r| *r > 0.0)
            .map(stars),
        review_count: usage.and_then(|u| count(u, "RatingCount")).filter(|n| *n > 0),
        platforms,
        genres: strings(product.pointer("/Properties/Categories"), ""),
        developers: text(props, "DeveloperName").into_iter().collect(),
        ..Default::default()
    };
    let picture = image("SuperHeroArt")
        .or_else(|| image("TitledHeroArt"))
        .or_else(|| image("BoxArt"));
    let mut card = store_card(
        url,
        GameStore::Microsoft,
        title,
        &text(props, "ShortDescription").unwrap_or_default(),
        picture,
        game,
    );
    card.site = store.to_owned();
    Some(card)
}

// ── PlayStation ─────────────────────────────────────────────────────────

/// The PlayStation Store page's cache, all its `env:` blocks merged: one
/// block may know a product's name and another its price.
pub fn playstation_cache(html: &str) -> serde_json::Map<String, Value> {
    fn merge(into: &mut Value, from: Value) {
        match (into, from) {
            (Value::Object(a), Value::Object(b)) => {
                for (k, v) in b {
                    match a.get_mut(&k) {
                        Some(existing) if !v.is_null() => merge(existing, v),
                        None => {
                            a.insert(k, v);
                        }
                        _ => {}
                    }
                }
            }
            (slot, from) if !from.is_null() => *slot = from,
            _ => {}
        }
    }
    let mut cache = Value::Object(serde_json::Map::new());
    let mut rest = html;
    while let Some(at) = rest.find("<script id=\"env:") {
        rest = &rest[at..];
        let Some(open) = rest.find('>') else { break };
        let Some(close) = rest.find("</script>") else { break };
        if let Ok(block) = serde_json::from_str::<Value>(&rest[open + 1..close])
            && let Some(c) = block.get("cache")
        {
            merge(&mut cache, c.clone());
        }
        rest = &rest[close..];
    }
    match cache {
        Value::Object(m) => m,
        _ => serde_json::Map::new(),
    }
}

/// A game on the PlayStation Store, from its page's cache: the concept or
/// product the link is to, and its price.
pub fn playstation_card(url: &str, id: &str, html: &str) -> Option<PostCard> {
    let cache = playstation_cache(html);
    let (kind, id) = id.split_once('/')?;
    let key = if kind == "concept" {
        format!("Concept:{id}")
    } else {
        format!("Product:{id}")
    };
    let item = cache.get(&key)?;
    let product = item
        .pointer("/defaultProduct/__ref")
        .and_then(Value::as_str)
        .and_then(|r| cache.get(r))
        .unwrap_or(item);
    let title = text(item, "name")?;
    let field = |key: &str| {
        item.get(key)
            .filter(|v| !v.is_null())
            .or_else(|| product.get(key).filter(|v| !v.is_null()))
    };
    let media = |role: &str| {
        [item, product].into_iter().find_map(|o| {
            o.get("media")
                .or_else(|| o.pointer("/personalizedMeta/media"))
                .and_then(Value::as_array)?
                .iter()
                .find(|m| {
                    m.get("role").and_then(Value::as_str) == Some(role)
                        && m.get("type").and_then(Value::as_str) == Some("IMAGE")
                })
                .and_then(|m| web_url(m, "url"))
        })
    };
    // The price of buying it outright; the first is the one shown.
    let cta = cache
        .iter()
        .filter(|(k, _)| k.starts_with("GameCTA:"))
        .filter_map(|(_, v)| v.get("local"))
        .find(|l| l.get("ctaType").and_then(Value::as_str) == Some("purchase") && text(l, "priceOrText").is_some());
    let discount = cta
        .and_then(|l| text(l, "discountBadgeText"))
        .and_then(|b| b.chars().filter(char::is_ascii_digit).collect::<String>().parse().ok())
        .filter(|d: &u32| *d > 0);
    let release = field("releaseDate").and_then(|r| match r {
        Value::String(s) => Some(s.clone()),
        other => text(other, "value"),
    });
    let rating = field("starRating");
    let description = [item, product]
        .into_iter()
        .find_map(|o| {
            o.get("descriptions")?
                .as_array()?
                .iter()
                .find_map(|d| match d.get("type")?.as_str()? {
                    "SHORT" | "LONG" => text(d, "value"),
                    _ => None,
                })
        })
        .map(|d| html_text(&d))
        .unwrap_or_default();
    let game = GameInfo {
        price: cta.and_then(|l| text(l, "priceOrText")),
        original_price: discount.and(cta.and_then(|l| text(l, "originalPrice"))),
        discount_percent: discount,
        sale_ends_ms: cta
            .and_then(|l| ms_of(&text(l, "offerAvailability")?))
            .filter(|_| discount.is_some()),
        coming_soon: release.as_deref().and_then(ms_of).is_some_and(|ms| ms > now_ms()),
        release: release.as_deref().and_then(day),
        reviews: number(rating.and_then(|r| r.get("averageRating")))
            .filter(|r| *r > 0.0)
            .map(stars),
        review_count: rating.and_then(|r| count(r, "totalRatingsCount")).filter(|n| *n > 0),
        platforms: strings(field("platforms"), ""),
        genres: strings(field("localizedGenres"), "value"),
        developers: field("publisherName")
            .and_then(Value::as_str)
            .map(str::to_owned)
            .into_iter()
            .collect(),
        ..Default::default()
    };
    let picture = media("GAMEHUB_COVER_ART")
        .or_else(|| media("BACKGROUND"))
        .or_else(|| media("FOUR_BY_THREE_BANNER"));
    Some(store_card(
        url,
        GameStore::PlayStation,
        title,
        &description,
        picture,
        game,
    ))
}

// ── Nintendo ────────────────────────────────────────────────────────────

/// A Nintendo game's price from its price API (`/v1/price`): the regular,
/// the sale's and when it ends.
fn nintendo_price(prices: Option<&Value>, game: &mut GameInfo) {
    let Some(price) = prices.and_then(|p| p.pointer("/prices/0")) else {
        return;
    };
    if price.get("sales_status").and_then(Value::as_str) == Some("not_found") {
        return;
    }
    let regular = price
        .pointer("/regular_price/amount")
        .and_then(Value::as_str)
        .map(str::to_owned);
    match price.get("discount_price") {
        Some(sale) => {
            let (r, s) = (
                number(price.pointer("/regular_price/raw_value")),
                number(sale.get("raw_value")),
            );
            game.discount_percent = match (r, s) {
                (Some(r), Some(s)) => percent_off(r, s),
                _ => None,
            };
            game.price = text(sale, "amount");
            game.original_price = regular;
            game.sale_ends_ms = text(sale, "end_datetime").and_then(|d| ms_of(&d));
        }
        None => game.price = regular,
    }
}

/// A game on Nintendo's US store, from its page's data (`__NEXT_DATA__`)
/// and its price.
pub fn nintendo_us_card(
    url: &str,
    key: &str,
    html: &str,
    prices: Option<&Value>,
) -> Option<(PostCard, Option<String>)> {
    let data = object_at(html, "id=\"__NEXT_DATA__\"")?;
    let state = data.pointer("/props/pageProps/initialApolloState")?.as_object()?;
    let product = state
        .iter()
        .filter(|(k, _)| k.starts_with("Product:"))
        .map(|(_, v)| v)
        .find(|v| v.get("urlKey").and_then(Value::as_str) == Some(key))?;
    let title = text(product, "name")?;
    let nsuid = text(product, "nsuid");
    let release = text(product, "releaseDate");
    let mut game = GameInfo {
        coming_soon: release.as_deref().and_then(ms_of).is_some_and(|ms| ms > now_ms()),
        release: release.as_deref().and_then(day),
        platforms: strings(product.get("platforms"), "label"),
        genres: strings(product.pointer("/tags/genres"), "label"),
        developers: text(product, "softwareDeveloper").into_iter().collect(),
        ..Default::default()
    };
    // The page's own price, until the price API says more.
    if let Some((_, p)) = product.as_object()?.iter().find(|(k, _)| k.starts_with("prices"))
        && let Some(currency) = text(p, "currency")
    {
        let (regular, final_) = (number(p.get("regularPrice")), number(p.get("finalPrice")));
        game.price = final_.map(|f| money(f, &currency));
        game.discount_percent = match (regular, final_) {
            (Some(r), Some(f)) => percent_off(r, f),
            _ => None,
        };
        game.original_price = game.discount_percent.and(regular).map(|r| money(r, &currency));
    }
    nintendo_price(prices, &mut game);
    let picture = product
        .pointer("/productImage/publicId")
        .and_then(Value::as_str)
        .map(|id| format!("https://assets.nintendo.com/image/upload/c_fill,w_1200/q_auto:best/f_auto/dpr_1.0/{id}"));
    let description = text(product, "description").map(|d| html_text(&d)).unwrap_or_default();
    Some((
        store_card(url, GameStore::NintendoUs, title, &description, picture, game),
        nsuid,
    ))
}

/// A game on Nintendo's European store, from its search (Solr) answer for
/// the game's ID, and its price.
pub fn nintendo_eu_card(url: &str, doc: &Value, prices: Option<&Value>) -> Option<PostCard> {
    let title = text(doc, "title")?;
    let release = doc.pointer("/dates_released_dts/0").and_then(Value::as_str);
    let mut game = GameInfo {
        coming_soon: release.and_then(ms_of).is_some_and(|ms| ms > now_ms()),
        release: release.and_then(day),
        platforms: strings(doc.get("system_names_txt"), ""),
        genres: strings(doc.get("pretty_game_categories_txt"), ""),
        developers: text(doc, "developer")
            .or_else(|| text(doc, "publisher"))
            .into_iter()
            .collect(),
        ..Default::default()
    };
    nintendo_price(prices, &mut game);
    let picture = web_url(doc, "wishlist_email_banner640w_image_url_s")
        .or_else(|| web_url(doc, "image_url_h2x1_s"))
        .or_else(|| web_url(doc, "image_url"));
    Some(store_card(
        url,
        GameStore::NintendoEu,
        title,
        &text(doc, "excerpt").unwrap_or_default(),
        picture,
        game,
    ))
}

// ── Humble ──────────────────────────────────────────────────────────────

/// What a Humble page's React server payload says, as one string: the
/// page's data is in it, not in its HTML.
pub fn humble_payload(html: &str) -> String {
    let mut out = String::new();
    let marker = "self.__next_f.push([1,";
    let mut rest = html;
    while let Some(at) = rest.find(marker) {
        rest = &rest[at + marker.len()..];
        if let Some(Ok(Value::String(s))) = serde_json::Deserializer::from_str(rest).into_iter::<Value>().next() {
            out.push_str(&s);
        }
    }
    out
}

fn cents(v: Option<&Value>) -> Option<(f64, String)> {
    let v = v?;
    let digits = v.get("fractionDigits").and_then(Value::as_i64).unwrap_or(2) as i32;
    let amount = v.get("centAmount")?.as_f64()? / 10f64.powi(digits);
    Some((amount, text(v, "currencyCode").unwrap_or_else(|| "USD".into())))
}

/// A game on the Humble Store, from its page's payload.
pub fn humble_card(url: &str, payload: &str) -> Option<PostCard> {
    let data = object_at(payload, "{\"storePage\":")?;
    let page = data.get("storePage")?;
    let title = text(page, "title")?;
    let price = data.get("displayPrice");
    let now = cents(price.and_then(|p| p.get("currentPrice")));
    let base = cents(price.and_then(|p| p.get("basePrice")));
    let sale = price.and_then(|p| p.get("isSale")).and_then(Value::as_bool) == Some(true);
    let discount = match (&base, &now) {
        (Some((b, _)), Some((n, _))) if sale => percent_off(*b, *n),
        _ => None,
    };
    let labels = |key: &str| strings(page.get(key), "label");
    let game = GameInfo {
        price: now
            .as_ref()
            .map(|(a, c)| if *a == 0.0 { "Free".into() } else { money(*a, c) }),
        original_price: discount.and(base.as_ref()).map(|(a, c)| money(*a, c)),
        discount_percent: discount,
        sale_ends_ms: price
            .and_then(|p| text(p, "validUntil"))
            .and_then(|d| ms_of(&d))
            .filter(|_| discount.is_some()),
        platforms: labels("operatingSystems")
            .into_iter()
            .map(|p| match p.to_ascii_lowercase().as_str() {
                "windows" => "Windows".into(),
                "mac" | "macos" | "mac os" => "macOS".into(),
                "linux" => "Linux".into(),
                _ => p,
            })
            .collect(),
        genres: strings(page.pointer("/storefrontProduct/genres"), "")
            .into_iter()
            .map(|g| {
                let mut c = g.chars();
                c.next()
                    .map(|f| f.to_uppercase().collect::<String>() + c.as_str())
                    .unwrap_or_default()
            })
            .collect(),
        developers: labels("developers"),
        ..Default::default()
    };
    let description = page
        .pointer("/meta/description")
        .and_then(Value::as_str)
        .unwrap_or_default();
    let picture = web_url(page, "heroImageUrl").or_else(|| {
        page.pointer("/storefrontProduct/mainImageUrl")?
            .as_str()
            .map(str::to_owned)
    });
    Some(store_card(url, GameStore::Humble, title, description, picture, game))
}

/// A Humble Bundle, from its page's payload: what's in it, the least it
/// costs and how much it's worth, and when it ends.
pub fn humble_bundle_card(url: &str, payload: &str) -> Option<PostCard> {
    let data = object_at(payload, "{\"bundlePage\":")?;
    let page = data.get("bundlePage")?;
    let title = text(page, "title")?;
    let tiers = page
        .get("tiers")
        .or_else(|| data.get("tiers"))
        .and_then(Value::as_array);
    let least = tiers
        .into_iter()
        .flatten()
        .filter_map(|t| number(t.pointer("/price/amount")))
        .fold(None::<f64>, |m, p| Some(m.map_or(p, |m| m.min(p))));
    let currency = tiers
        .and_then(|t| t.first())
        .and_then(|t| t.pointer("/price/currency"))
        .and_then(Value::as_str)
        .unwrap_or("USD")
        .to_owned();
    let worth = number(page.pointer("/value/amount"));
    let items: Vec<String> = page
        .get("bundleItems")
        .or_else(|| data.get("bundleItems"))
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(|i| text(i, "title"))
        .collect();
    let game = GameInfo {
        price: least.map(|l| format!("From {}", money(l, &currency))),
        original_price: worth.map(|w| format!("{} value", money(w, &currency))),
        sale_ends_ms: text(page, "endDate").and_then(|d| ms_of(&d)),
        ..Default::default()
    };
    let mut description = text(page, "headline").map(|h| html_text(&h)).unwrap_or_default();
    if !items.is_empty() {
        let shown: Vec<&str> = items.iter().take(6).map(String::as_str).collect();
        let more = items.len().saturating_sub(shown.len());
        description = format!(
            "{}{}{} item{}: {}{}",
            description,
            if description.is_empty() { "" } else { "\n" },
            items.len(),
            if items.len() == 1 { "" } else { "s" },
            shown.join(", "),
            if more > 0 {
                format!(" and {more} more")
            } else {
                String::new()
            }
        );
    }
    let picture = web_url(page, "logoImageUrl")
        .or_else(|| web_url(page, "heroImageUrl"))
        .or_else(|| web_url(page, "tileImageUrl"));
    Some(store_card(
        url,
        GameStore::HumbleBundle,
        title,
        &description,
        picture,
        game,
    ))
}

// ── itch.io ─────────────────────────────────────────────────────────────

/// The rows of an itch.io game page's information table ("Platforms",
/// "Genre", "Release date"), as text.
fn itch_info(html: &str, label: &str) -> Option<String> {
    let at = html.find(&format!("<td>{label}</td>"))?;
    let rest = &html[at + label.len() + 9..];
    let start = rest.find("<td")?;
    let open = start + rest[start..].find('>')? + 1;
    let end = open + rest[open..].find("</td>")?;
    let cell = &rest[open..end];
    // A date is in its abbr's title: "17 November 2026 @ 15:36 UTC".
    if let Some(title) = attr_after(cell, "<abbr", "title") {
        return Some(title.split(" @ ").next().unwrap_or(&title).to_owned());
    }
    Some(html_text(cell))
}

/// A game on itch.io, from its `data.json` (price, sale and its end) and
/// its page (platforms, genre, release, rating).
pub fn itch_card(url: &str, data: &Value, html: Option<&str>) -> Option<PostCard> {
    let title = text(data, "title")?;
    let sale = data.get("sale");
    let discount = sale.and_then(|s| count(s, "rate")).filter(|r| *r > 0);
    let ld = html.and_then(ld_product);
    let rating = ld.as_ref().and_then(|l| l.get("aggregateRating"));
    let info = |label: &str| html.and_then(|h| itch_info(h, label));
    let list = |label: &str| -> Vec<String> {
        info(label)
            .map(|s| {
                s.split(',')
                    .map(|p| p.trim().to_owned())
                    .filter(|p| !p.is_empty())
                    .take(4)
                    .collect()
            })
            .unwrap_or_default()
    };
    let game = GameInfo {
        price: text(data, "price").or_else(|| Some("Free".into())),
        original_price: discount.and(text(data, "original_price")),
        discount_percent: discount,
        sale_ends_ms: sale
            .and_then(|s| text(s, "end_date"))
            .and_then(|d| ms_of(&format!("{}Z", d.replace(' ', "T"))))
            .filter(|_| discount.is_some()),
        release: info("Release date").or_else(|| info("Published")),
        reviews: number(rating.and_then(|r| r.get("ratingValue"))).map(stars),
        review_count: rating.and_then(|r| number(r.get("ratingCount"))).map(|n| n as u32),
        platforms: list("Platforms")
            .into_iter()
            .map(|p| if p == "macOS" || p == "Mac" { "macOS".into() } else { p })
            .collect(),
        genres: list("Genre"),
        developers: data
            .get("authors")
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
            .filter_map(|a| text(a, "name"))
            .take(3)
            .collect(),
        ..Default::default()
    };
    let description = html.and_then(|h| meta(h, "og:description")).unwrap_or_default();
    let picture = web_url(data, "cover_image");
    Some(store_card(url, GameStore::Itch, title, &description, picture, game))
}

// ── GamersGate ──────────────────────────────────────────────────────────

fn after_class(html: &str, class: &str) -> Option<String> {
    let at = html.find(&format!("class=\"{class}\""))?;
    let start = at + html[at..].find('>')? + 1;
    let end = start + html[start..].find('<')?;
    let t = decode_entities(html[start..end].trim());
    (!t.is_empty()).then_some(t)
}

/// A sidebar row on a GamersGate page: "Game developer", "Release date".
fn gamersgate_row(html: &str, label: &str) -> Option<String> {
    // `<li>` and the label, whatever space is between.
    let at = html
        .match_indices(label)
        .map(|(i, _)| i)
        .find(|i| html[..*i].trim_end().ends_with("<li>"))?;
    let rest = &html[at..];
    let start = rest.find("class=\"value")?;
    let open = start + rest[start..].find('>')? + 1;
    let end = open + rest[open..].find("</div>")?;
    let t = html_text(&rest[open..end]);
    (!t.is_empty()).then_some(t.split_whitespace().collect::<Vec<_>>().join(" "))
}

/// A game on GamersGate, from its page.
pub fn gamersgate_card(url: &str, html: &str) -> Option<PostCard> {
    let ld = ld_product(html)?;
    let title = text(&ld, "name")?;
    let currency = ld
        .pointer("/offers/priceCurrency")
        .and_then(Value::as_str)
        .unwrap_or("USD")
        .to_owned();
    let now = number(ld.pointer("/offers/price"));
    let discount = after_class(html, "catalog-item--discount-value")
        .and_then(|d| d.chars().filter(char::is_ascii_digit).collect::<String>().parse().ok())
        .filter(|d: &u32| *d > 0);
    let ends = attr_after(html, "class=\"catalog-item--promo-countdown-value\"", "data-target")
        .and_then(|t| t.parse::<u64>().ok())
        .map(|s| s * 1000);
    let game = GameInfo {
        price: now.map(|n| money(n, &currency)),
        original_price: discount.and(after_class(html, "catalog-item--full-price")),
        discount_percent: discount,
        sale_ends_ms: ends.filter(|_| discount.is_some()),
        release: gamersgate_row(html, "Release date"),
        genres: gamersgate_row(html, "Genre")
            .map(|g| {
                g.split(',')
                    .map(|s| s.trim().to_owned())
                    .filter(|s| !s.is_empty())
                    .take(4)
                    .collect()
            })
            .unwrap_or_default(),
        developers: gamersgate_row(html, "Game developer").into_iter().collect(),
        platforms: vec!["Windows".into()]
            .into_iter()
            .filter(|_| html.contains("<span>Platform</span>PC"))
            .collect(),
        ..Default::default()
    };
    let picture = meta(html, "og:image").or_else(|| match ld.get("image") {
        Some(Value::Array(a)) => a.first().and_then(Value::as_str).map(str::to_owned),
        Some(Value::String(s)) => Some(s.clone()),
        _ => None,
    });
    let description = meta(html, "og:description").unwrap_or_default();
    Some(store_card(
        url,
        GameStore::GamersGate,
        title,
        &description,
        picture,
        game,
    ))
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn link(url: &str) -> Option<(GameStore, String, Option<String>)> {
        match super::super::parse(url)? {
            PostLink::GameStore { store, id, extra } => Some((store, id, extra)),
            _ => None,
        }
    }

    #[test]
    fn links_to_the_stores() {
        let s = |store, id: &str, extra: Option<&str>| Some((store, id.to_owned(), extra.map(str::to_owned)));
        assert_eq!(
            link("https://store.epicgames.com/en-US/p/cyberpunk-2077"),
            s(GameStore::Epic, "cyberpunk-2077", None)
        );
        assert_eq!(
            link("https://store.epicgames.com/p/hades"),
            s(GameStore::Epic, "hades", None)
        );
        assert_eq!(
            link("https://www.gog.com/en/game/the_witcher_3_wild_hunt"),
            s(GameStore::Gog, "the_witcher_3_wild_hunt", None)
        );
        assert_eq!(link("https://www.gog.com/game/hades"), s(GameStore::Gog, "hades", None));
        assert_eq!(
            link("https://www.xbox.com/en-US/games/store/ark-survival-ascended/9p33vjgvphvp"),
            s(GameStore::Microsoft, "9P33VJGVPHVP", None)
        );
        assert_eq!(
            link("https://apps.microsoft.com/detail/9NBLGGH4R32N?hl=en"),
            s(GameStore::Microsoft, "9NBLGGH4R32N", None)
        );
        assert_eq!(
            link("https://store.playstation.com/en-gb/concept/10001080"),
            s(GameStore::PlayStation, "concept/10001080", Some("en-gb"))
        );
        assert_eq!(
            link("https://www.nintendo.com/us/store/products/hades-ii-switch/"),
            s(GameStore::NintendoUs, "hades-ii-switch", None)
        );
        assert_eq!(
            link("https://www.nintendo.com/en-gb/Games/Nintendo-Switch-download-software/Hades-1821819.html"),
            s(GameStore::NintendoEu, "1821819", Some("en-gb"))
        );
        assert_eq!(
            link("https://www.humblebundle.com/store/hollow-knight"),
            s(GameStore::Humble, "hollow-knight", None)
        );
        assert_eq!(link("https://www.humblebundle.com/store/search"), None);
        assert_eq!(
            link("https://www.humblebundle.com/games/a-bundle"),
            s(GameStore::HumbleBundle, "a-bundle", None)
        );
        assert_eq!(
            link("https://turkraftgames.itch.io/trench-engr"),
            s(GameStore::Itch, "trench-engr", Some("turkraftgames"))
        );
        assert_eq!(link("https://itch.io/games"), None);
        assert_eq!(
            link("https://www.gamersgate.com/product/airship-climber/"),
            s(GameStore::GamersGate, "airship-climber", None)
        );
    }

    #[test]
    fn money_as_people_write_it() {
        assert_eq!(money(19.99, "USD"), "$19.99");
        assert_eq!(money(17.5, "EUR"), "17.50€");
        assert_eq!(money(1980.0, "JPY"), "¥1980");
        assert_eq!(money(5.0, "SEK"), "5.00 SEK");
    }

    #[test]
    fn epic_offers() {
        let answer = json!({"data": {"StorePageMapping": {"mapping": {"mappings": {"offer": {
            "title": "Cyberpunk 2077", "description": "Night City.", "releaseDate": "2020-12-10T00:00:00.000Z",
            "developerDisplayName": "CD PROJEKT RED",
            "keyImages": [{"type": "OfferImageTall", "url": "https://cdn1.epicgames.com/tall"}, {"type": "OfferImageWide", "url": "https://cdn1.epicgames.com/wide"}],
            "tags": [{"name": "RPG", "groupName": "genre"}, {"name": "Windows", "groupName": "platform"}, {"name": "Mac OS", "groupName": "platform"}, {"name": "Fun", "groupName": "usersay"}],
            "price": {"totalPrice": {"discountPrice": 1799, "originalPrice": 5999, "currencyCode": "USD",
                "fmtPrice": {"originalPrice": "$59.99", "discountPrice": "$17.99"}},
                "lineOffers": [{"appliedRules": [{"endDate": "2027-01-07T16:00:00.000Z"}]}]}
        }}}}}});
        let card = epic_card("u", &answer).unwrap();
        assert_eq!(card.network, PostNetwork::GameStore);
        assert_eq!(card.site, "Epic Games Store");
        assert_eq!(card.media[0].url, "https://cdn1.epicgames.com/wide");
        let game = card.game.unwrap();
        assert_eq!(
            (game.price.as_deref(), game.original_price.as_deref()),
            (Some("$17.99"), Some("$59.99"))
        );
        assert_eq!(game.discount_percent, Some(70));
        assert_eq!(game.sale_ends_ms, Some(1_799_337_600_000));
        assert_eq!(game.platforms, ["Windows", "macOS"]);
        assert_eq!(game.genres, ["RPG"]);
        assert_eq!(game.release.as_deref(), Some("Dec 10, 2020"));
    }

    #[test]
    fn microsoft_products_take_the_price_that_is_bought() {
        let product = json!({
            "LocalizedProperties": [{"ProductTitle": "ARK", "DeveloperName": "Wildcard", "ShortDescription": "Dinosaurs.",
                "Images": [{"ImagePurpose": "SuperHeroArt", "Uri": "//store-images.s-microsoft.com/hero"}]}],
            "Properties": {"Categories": ["Action & adventure"]},
            "MarketProperties": [{"OriginalReleaseDate": "2023-11-21T17:00:00.0000000Z",
                "UsageData": [{"AggregateTimeSpan": "AllTime", "AverageRating": 2.7, "RatingCount": 20990}]}],
            "DisplaySkuAvailabilities": [{"Availabilities": [
                {"Actions": ["Purchase"], "RemediationRequired": true, "OrderManagementData": {"Price": {"CurrencyCode": "USD", "ListPrice": 0.0, "MSRP": 0.0}}},
                {"Actions": ["Details", "Purchase"], "OrderManagementData": {"Price": {"CurrencyCode": "USD", "ListPrice": 11.24, "MSRP": 44.99}},
                 "Conditions": {"EndDate": "2026-12-16T19:59:59.0000000Z", "ClientConditions": {"AllowedPlatforms": [
                    {"PlatformName": "Windows.Desktop"}, {"PlatformName": "Windows.Xbox"}]}}}
            ]}]
        });
        let card = microsoft_card("u", &product).unwrap();
        assert_eq!(card.site, "Xbox");
        assert_eq!(card.media[0].url, "https://store-images.s-microsoft.com/hero");
        let game = card.game.unwrap();
        assert_eq!(
            (game.price.as_deref(), game.original_price.as_deref()),
            (Some("$11.24"), Some("$44.99"))
        );
        assert_eq!(game.discount_percent, Some(75));
        assert!(game.sale_ends_ms.is_some());
        assert_eq!(game.reviews.as_deref(), Some("2.7 ★"));
        assert_eq!(game.platforms, ["Windows", "Xbox"]);
    }

    #[test]
    fn store_pages() {
        let gog = r#"<script type="application/ld+json">{"@type": ["Product", "VideoGame"], "description": "Geralt.",
            "offers": [{"priceCurrency": "USD", "priceValidUntil": "2027-01-03"}],
            "aggregateRating": {"ratingCount": 14395, "ratingValue": 4.79}}</script>
            <script> window.productcardData = { cardProduct: {"title": "The Witcher 3", "globalReleaseDate": "2016-08-30T00:00:00+02:00",
              "galaxyBackgroundImage": "https://images.gog-statics.com/bg.jpg",
              "price": {"finalAmount": "19.99", "baseAmount": "49.99", "discountPercentage": "60", "isFree": false},
              "genres": [{"name": "Role-playing"}], "developers": [{"name": "CD PROJEKT RED"}],
              "supportedOperatingSystems": [{"operatingSystem": {"name": "windows"}}, {"operatingSystem": {"name": "linux"}}]} };</script>
            <span class="product-actions__time">01/03/2027 10:00 EET</span>"#;
        let game = gog_card("u", gog).unwrap().game.unwrap();
        assert_eq!(
            (game.price.as_deref(), game.original_price.as_deref()),
            (Some("$19.99"), Some("$49.99"))
        );
        assert_eq!(game.sale_ends_ms, Some(1_798_963_200_000));
        assert_eq!(game.release.as_deref(), Some("Aug 30, 2016"));
        assert_eq!(game.reviews.as_deref(), Some("4.8 ★"));
        assert_eq!(game.platforms, ["Windows", "Linux"]);

        let gamersgate = r#"<script type="application/ld+json">{"@type": "Product", "name": "Airship Climber",
            "offers": {"priceCurrency": "USD", "price": "2.50"}, "image": ["https://sttc.gamersgate.com/a.jpg"]}</script>
            <div class="catalog-item--discount-value">-50%</div>
            <div class="catalog-item--promo-countdown-value" data-target="1797803940" id="x"></div>
            <div class="catalog-item--full-price">$4.99</div>
            <li>
              Genre <div class="value"><a href="/a">Action</a>, <a href="/c">Casual</a></div></li>
            <li>Game developer<div class="value">Exis Games</div></li>"#;
        let card = gamersgate_card("u", gamersgate).unwrap();
        assert_eq!(card.media[0].url, "https://sttc.gamersgate.com/a.jpg");
        let game = card.game.unwrap();
        assert_eq!(
            (game.price.as_deref(), game.original_price.as_deref()),
            (Some("$2.50"), Some("$4.99"))
        );
        assert_eq!(game.sale_ends_ms, Some(1_797_803_940_000));
        assert_eq!(game.genres, ["Action", "Casual"]);
        assert_eq!(game.developers, ["Exis Games"]);

        let data = json!({"title": "Trench Engr.", "price": "$19.99", "original_price": "$24.99",
            "sale": {"rate": 20, "end_date": "2026-12-15 13:59:00"}, "authors": [{"name": "Turkraft Games"}],
            "cover_image": "https://img.itch.zone/cover.gif"});
        let itch = r#"<table><tr><td>Platforms</td><td><a>Windows</a>, <a>Linux</a></td></tr>
            <tr><td>Published</td><td><abbr title="17 November 2026 @ 15:36 UTC">Nov 17</abbr></td></tr></table>"#;
        let game = itch_card("u", &data, Some(itch)).unwrap().game.unwrap();
        assert_eq!(game.discount_percent, Some(20));
        assert_eq!(game.sale_ends_ms, Some(1_797_343_140_000));
        assert_eq!(game.platforms, ["Windows", "Linux"]);
        assert_eq!(game.release.as_deref(), Some("17 November 2026"));
    }

    #[test]
    fn humble_payloads() {
        // As Humble sends it: the page first.
        let store = r#"{"storePage": {"title": "Hollow Knight", "heroImageUrl": "https://hb-prd.imgix.net/hk.jpg",
                "storefrontProduct": {"genres": ["action", "indie"]}, "developers": [{"label": "Team Cherry"}],
                "operatingSystems": [{"label": "Windows"}, {"label": "Linux"}], "meta": {"description": "Bugs."}},
            "displayPrice": {"currentPrice": {"centAmount": 750, "currencyCode": "USD", "fractionDigits": 2},
                "basePrice": {"centAmount": 1499, "currencyCode": "USD", "fractionDigits": 2},
                "isSale": true, "validUntil": "2027-01-01T10:00:00.000Z"}}"#;
        let html = format!(
            "<script>self.__next_f.push([1,{}])</script>",
            serde_json::to_string(&format!("1:[\"$\",{store}]")).unwrap()
        );
        let payload = humble_payload(&html);
        let game = humble_card("u", &payload).unwrap().game.unwrap();
        assert_eq!(
            (game.price.as_deref(), game.original_price.as_deref()),
            (Some("$7.50"), Some("$14.99"))
        );
        assert_eq!(game.discount_percent, Some(50));
        assert_eq!(game.genres, ["Action", "Indie"]);
        assert_eq!(game.platforms, ["Windows", "Linux"]);

        let bundle = json!({"bundlePage": {"title": "Award Bundle", "headline": "Unlock it.", "endDate": "2026-12-26T05:00:00.000Z",
            "value": {"amount": 302.85}, "logoImageUrl": "https://hb-prd.imgix.net/logo.png",
            "tiers": [{"price": {"amount": 10, "currency": "USD"}}, {"price": {"amount": 5, "currency": "USD"}}],
            "bundleItems": [{"title": "A"}, {"title": "B"}]}});
        let payload = format!("x{bundle}");
        let card = humble_bundle_card("u", &payload).unwrap();
        assert_eq!(card.text, "Unlock it.\n2 items: A, B");
        let game = card.game.unwrap();
        assert_eq!(game.price.as_deref(), Some("From $5.00"));
        assert_eq!(game.original_price.as_deref(), Some("$302.85 value"));
        assert!(game.sale_ends_ms.is_some());
    }

    #[test]
    fn playstation_caches_merge() {
        let a = json!({"cache": {"Concept:1": {"name": "Bridge", "defaultProduct": {"__ref": "Product:P"},
            "releaseDate": {"value": "2020-11-19T14:00:00Z"}, "localizedGenres": [{"value": "Puzzle"}]}}});
        let b = json!({"cache": {"Product:P": {"platforms": ["PS4", "PS5"], "starRating": {"averageRating": 3.24, "totalRatingsCount": 153},
                "media": [{"role": "BACKGROUND", "type": "IMAGE", "url": "https://image.api.playstation.com/bg.png"}]},
            "GameCTA:X": {"local": {"ctaType": "purchase", "priceOrText": "$0.99", "originalPrice": "$9.99",
                "discountBadgeText": "Save 90%", "offerAvailability": "2026-12-22T07:59:00.000Z"}}}});
        let html = format!(
            "<script id=\"env:a\" type=\"application/json\">{a}</script><script id=\"env:b\" type=\"application/json\">{b}</script>"
        );
        let card = playstation_card("u", "concept/1", &html).unwrap();
        assert_eq!(card.title.as_deref(), Some("Bridge"));
        assert_eq!(card.media[0].url, "https://image.api.playstation.com/bg.png");
        let game = card.game.unwrap();
        assert_eq!(
            (game.price.as_deref(), game.original_price.as_deref()),
            (Some("$0.99"), Some("$9.99"))
        );
        assert_eq!(game.discount_percent, Some(90));
        assert_eq!(game.platforms, ["PS4", "PS5"]);
        assert_eq!(game.reviews.as_deref(), Some("3.2 ★"));
        assert_eq!(game.release.as_deref(), Some("Nov 19, 2020"));
    }

    #[test]
    fn nintendo_prices() {
        let prices = json!({"prices": [{"sales_status": "onsale",
            "regular_price": {"amount": "$29.99", "raw_value": "29.99"},
            "discount_price": {"amount": "$20.99", "raw_value": "20.99", "end_datetime": "2026-12-21T07:59:59Z"}}]});
        let mut game = GameInfo::default();
        nintendo_price(Some(&prices), &mut game);
        assert_eq!(
            (game.price.as_deref(), game.original_price.as_deref()),
            (Some("$20.99"), Some("$29.99"))
        );
        assert_eq!(game.discount_percent, Some(30));
        assert!(game.sale_ends_ms.is_some());
    }

    /// Asks the real stores: `cargo test -p miscord-core live_stores -- --ignored --nocapture`.
    #[tokio::test]
    #[ignore]
    async fn live_stores() {
        let cards = super::super::PostCards::default();
        let keys = super::super::SiteKeys {
            country: Some("US".into()),
            ..Default::default()
        };
        for url in [
            "https://store.epicgames.com/en-US/p/cyberpunk-2077",
            "https://www.gog.com/en/game/the_witcher_3_wild_hunt",
            "https://www.xbox.com/en-US/games/store/ark-survival-ascended/9P33VJGVPHVP",
            "https://store.playstation.com/en-us/concept/10001080",
            "https://www.nintendo.com/us/store/products/hades-ii-switch/",
            "https://www.nintendo.com/en-gb/Games/Nintendo-Switch-download-software/Hades-1821819.html",
            "https://www.humblebundle.com/store/hollow-knight",
            "https://www.humblebundle.com/games/award-nomination-bundle-2026",
            "https://turkraftgames.itch.io/trench-engr",
            "https://www.gamersgate.com/product/airship-climber/",
        ] {
            assert!(super::super::parse(url).is_some(), "{url}");
            match cards.card(url, &keys).await {
                Some(c) => println!(
                    "OK {url}\n   {} | {:?} | {:?}\n   {:?}\n   {:?}",
                    c.site,
                    c.title,
                    c.media.first().map(|m| m.url.chars().take(70).collect::<String>()),
                    c.text.chars().take(80).collect::<String>(),
                    c.game
                ),
                None => println!("NONE {url}"),
            }
        }
    }
}
