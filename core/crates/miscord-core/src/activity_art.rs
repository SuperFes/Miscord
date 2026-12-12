//! Pictures for what's playing: a track's cover, a game's art. Sources say
//! where one is ([`Art`]): a file the player or launcher keeps, a web
//! address the player gives, or bytes it hands over. It's made small (and
//! stripped of anything but its pixels), uploaded once, and its `mxc://`
//! kept beside where it came from, on disk, so the same album's songs and a
//! game played again don't upload it again.
//!
//! What's kept lasts a month, after which it's uploaded afresh, in case the
//! server's let it go.

use std::collections::{BTreeMap, HashMap};
use std::io::Cursor;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use image::{DynamicImage, ImageFormat, imageops::FilterType};
use matrix_sdk::Client;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use tokio::sync::Mutex;
use tracing::debug;

/// Where it's kept, in the session's folder.
const FILE: &str = "activity_art.json";
/// The longest side of what's uploaded.
const SIDE: u32 = 320;
/// The most read of a picture before it's made small.
const MOST: usize = 12 * 1024 * 1024;
/// How long an upload is trusted to still be there.
const KEEP_MS: u64 = 30 * 24 * 60 * 60 * 1000;
/// How long before trying again one that wouldn't come.
const RETRY_MS: u64 = 10 * 60 * 1000;
/// The most kept.
const KEPT_MAX: usize = 1000;

/// Where a picture is.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Art {
    File(PathBuf),
    /// An `http(s)://` address.
    Web(String),
    /// Bytes a player handed over, with something that says which they are.
    Bytes {
        key: String,
        data: Arc<Vec<u8>>,
    },
}

impl Art {
    /// What it's known by: a file as it is now, so one changed in place is
    /// uploaded again.
    fn key(&self) -> Option<String> {
        match self {
            Art::File(path) => {
                let meta = std::fs::metadata(path).ok().filter(|m| m.is_file())?;
                let modified = meta
                    .modified()
                    .ok()
                    .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
                    .map_or(0, |d| d.as_secs());
                Some(format!("file:{}:{}:{modified}", path.display(), meta.len()))
            }
            Art::Web(url) => Some(url.clone()),
            Art::Bytes { key, .. } => Some(format!("bytes:{key}")),
        }
    }

    /// A file from a player's `file://` address, or a web address; nothing
    /// else.
    pub fn from_url(url: &str) -> Option<Art> {
        if let Some(rest) = url.strip_prefix("file://") {
            let path = percent_decode(rest.strip_prefix("localhost").unwrap_or(rest));
            let path = PathBuf::from(path);
            return path.is_absolute().then_some(Art::File(path));
        }
        let lower = url.get(..8).unwrap_or(url).to_ascii_lowercase();
        (lower.starts_with("https://") || lower.starts_with("http://")).then(|| Art::Web(url.to_owned()))
    }

    /// Bytes, known by their hash.
    pub fn bytes(data: Vec<u8>) -> Art {
        let hash = Sha256::digest(&data);
        let key = hash[..16].iter().map(|b| format!("{b:02x}")).collect();
        Art::Bytes {
            key,
            data: Arc::new(data),
        }
    }
}

fn percent_decode(s: &str) -> String {
    let bytes = s.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%'
            && let Some(b) = s.get(i + 1..i + 3).and_then(|h| u8::from_str_radix(h, 16).ok())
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

/// `raw` made small enough to share: no side longer than [`SIDE`], as a
/// JPEG, or a PNG when it's see-through, with nothing kept but its pixels.
/// `None` when it isn't a picture.
pub fn shrink(raw: &[u8]) -> Option<(Vec<u8>, &'static str)> {
    let picture = image::load_from_memory(raw).ok()?;
    let picture = if picture.width() > SIDE || picture.height() > SIDE {
        picture.resize(SIDE, SIDE, FilterType::Lanczos3)
    } else {
        picture
    };
    let mut out = Cursor::new(Vec::new());
    if picture.color().has_alpha() {
        picture.write_to(&mut out, ImageFormat::Png).ok()?;
        Some((out.into_inner(), "art.png"))
    } else {
        let rgb = DynamicImage::ImageRgb8(picture.to_rgb8());
        image::codecs::jpeg::JpegEncoder::new_with_quality(&mut out, 85)
            .encode_image(&rgb)
            .ok()?;
        Some((out.into_inner(), "art.jpg"))
    }
}

async fn fetch(art: &Art) -> Result<Vec<u8>, String> {
    match art {
        Art::File(path) => {
            let path = path.clone();
            tokio::task::spawn_blocking(move || {
                let meta = std::fs::metadata(&path).map_err(|e| e.to_string())?;
                if !meta.is_file() || meta.len() as usize > MOST {
                    return Err(format!("{} isn't a picture's size", path.display()));
                }
                std::fs::read(&path).map_err(|e| e.to_string())
            })
            .await
            .map_err(|e| e.to_string())?
        }
        Art::Web(url) => {
            let client = matrix_sdk::reqwest::Client::builder()
                .timeout(Duration::from_secs(15))
                .build()
                .map_err(|e| e.to_string())?;
            let mut response = client
                .get(url)
                .send()
                .await
                .and_then(|r| r.error_for_status())
                .map_err(|e| e.to_string())?;
            if response.content_length().is_some_and(|l| l as usize > MOST) {
                return Err("too big".into());
            }
            let mut data = Vec::new();
            while let Some(chunk) = response.chunk().await.map_err(|e| e.to_string())? {
                data.extend_from_slice(&chunk);
                if data.len() > MOST {
                    return Err("too big".into());
                }
            }
            Ok(data)
        }
        Art::Bytes { data, .. } => Ok(data.to_vec()),
    }
}

#[derive(Default, Serialize, Deserialize)]
struct Kept {
    /// Where each came from, and its upload: `mxc://`, and when.
    #[serde(default)]
    uploaded: BTreeMap<String, (String, u64)>,
    #[serde(skip)]
    failed: HashMap<String, u64>,
    #[serde(skip)]
    loaded: bool,
}

/// Pictures as uploaded, kept on disk.
#[derive(Default)]
pub struct ArtCache {
    path: Option<PathBuf>,
    kept: Mutex<Kept>,
}

impl ArtCache {
    pub fn new(data_dir: &Path) -> Self {
        Self {
            path: Some(data_dir.join(FILE)),
            kept: Mutex::default(),
        }
    }

    /// The `mxc://` for `art`: as kept, or uploaded now. `None` when it
    /// can't be had, and isn't tried again for a while.
    pub async fn picture(&self, client: &Client, art: &Art, now: u64) -> Option<String> {
        let key = art.key()?;
        let mut kept = self.kept.lock().await;
        if !kept.loaded {
            kept.loaded = true;
            if let Some(read) = self
                .path
                .as_ref()
                .and_then(|p| std::fs::read(p).ok())
                .and_then(|d| serde_json::from_slice::<Kept>(&d).ok())
            {
                kept.uploaded = read.uploaded;
            }
        }
        if let Some((mxc, at)) = kept.uploaded.get(&key)
            && now.saturating_sub(*at) < KEEP_MS
        {
            return Some(mxc.clone());
        }
        if kept
            .failed
            .get(&key)
            .is_some_and(|at| now.saturating_sub(*at) < RETRY_MS)
        {
            return None;
        }
        match self.upload(client, art).await {
            Ok(mxc) => {
                kept.failed.remove(&key);
                kept.uploaded.insert(key, (mxc.clone(), now));
                trim(&mut kept.uploaded, now);
                if let Some(path) = &self.path
                    && let Ok(data) = serde_json::to_vec(&*kept)
                {
                    let part = path.with_extension("json.tmp");
                    if let Err(e) = std::fs::write(&part, data).and_then(|()| std::fs::rename(&part, path)) {
                        debug!("activity art: couldn't keep it: {e}");
                    }
                }
                Some(mxc)
            }
            Err(e) => {
                debug!("activity art: {e}");
                kept.failed.insert(key, now);
                None
            }
        }
    }

    async fn upload(&self, client: &Client, art: &Art) -> Result<String, String> {
        let raw = fetch(art).await?;
        let (data, name) = tokio::task::spawn_blocking(move || shrink(&raw))
            .await
            .map_err(|e| e.to_string())?
            .ok_or("not a picture")?;
        crate::media::upload_picture(client, data, name)
            .await
            .map(|m| m.to_string())
            .map_err(|e| e.to_string())
    }
}

/// Those past keeping dropped, and the oldest past the most kept.
fn trim(uploaded: &mut BTreeMap<String, (String, u64)>, now: u64) {
    uploaded.retain(|_, (_, at)| now.saturating_sub(*at) < KEEP_MS);
    if uploaded.len() > KEPT_MAX {
        let mut ages: Vec<u64> = uploaded.values().map(|(_, at)| *at).collect();
        ages.sort_unstable();
        let cut = ages[uploaded.len() - KEPT_MAX];
        uploaded.retain(|_, (_, at)| *at >= cut);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn knows_a_players_addresses() {
        assert_eq!(
            Art::from_url("file:///home/me/Music/Cover%20Art.jpg"),
            Some(Art::File("/home/me/Music/Cover Art.jpg".into()))
        );
        assert_eq!(
            Art::from_url("file://localhost/tmp/a.png"),
            Some(Art::File("/tmp/a.png".into()))
        );
        assert_eq!(
            Art::from_url("https://i.scdn.co/image/ab67"),
            Some(Art::Web("https://i.scdn.co/image/ab67".into()))
        );
        assert_eq!(Art::from_url("data:image/png;base64,AAAA"), None);
        assert_eq!(Art::from_url("file://relative.png"), None);
        assert_eq!(Art::from_url("ftp://x/y.png"), None);
    }

    #[test]
    fn makes_a_picture_small_and_plain() {
        let big = DynamicImage::ImageRgb8(image::RgbImage::from_pixel(1200, 600, image::Rgb([200, 30, 30])));
        let mut raw = Cursor::new(Vec::new());
        big.write_to(&mut raw, ImageFormat::Png).unwrap();
        let (small, name) = shrink(raw.get_ref()).unwrap();
        assert_eq!(name, "art.jpg");
        let back = image::load_from_memory(&small).unwrap();
        assert_eq!((back.width(), back.height()), (SIDE, SIDE / 2));

        let clear = DynamicImage::ImageRgba8(image::RgbaImage::from_pixel(64, 64, image::Rgba([0, 0, 0, 0])));
        let mut raw = Cursor::new(Vec::new());
        clear.write_to(&mut raw, ImageFormat::Png).unwrap();
        let (small, name) = shrink(raw.get_ref()).unwrap();
        assert_eq!(name, "art.png");
        assert_eq!(image::load_from_memory(&small).unwrap().width(), 64);

        assert_eq!(shrink(b"not a picture"), None);
    }

    #[test]
    fn keeps_only_the_newest() {
        let mut uploaded = BTreeMap::new();
        let now = KEEP_MS * 2;
        uploaded.insert("old".to_owned(), ("mxc://s/old".to_owned(), now - KEEP_MS - 1));
        for i in 0..KEPT_MAX as u64 + 5 {
            uploaded.insert(format!("k{i}"), (format!("mxc://s/{i}"), now - 1000 + i));
        }
        trim(&mut uploaded, now);
        assert_eq!(uploaded.len(), KEPT_MAX);
        assert!(!uploaded.contains_key("old"));
        assert!(!uploaded.contains_key("k0"));
        assert!(uploaded.contains_key(&format!("k{}", KEPT_MAX + 4)));
    }
}
