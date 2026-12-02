//! GIFs and stickers found through a GIF search (KLIPY), sent as links.
//!
//! KLIPY's terms don't allow keeping copies of its GIFs, so a picked one
//! isn't uploaded: the message is its link, which every client can show or
//! preview, with what Miscord needs to show it inline at its size beside it
//! in [`FIELD`]. Only links to KLIPY's own media host are shown inline, so a
//! message can't make our clients fetch anything else.

use serde::{Deserialize, Serialize};
use matrix_sdk::reqwest::Url;

/// The message content field with the GIF's details.
pub const FIELD: &str = "com.miscord.gif";

/// Where KLIPY's media are served from.
const MEDIA_HOST: &str = "static.klipy.com";

/// A GIF or sticker from the search, as sent and as shown.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ExternalGif {
    /// The file shown here, smallest that looks right (often WebP).
    pub url: String,
    /// The link that's the message's body, a GIF every client can show.
    pub link: String,
    pub width: u32,
    pub height: u32,
    /// What it shows, for a tooltip, screen readers and notifications.
    #[serde(default)]
    pub title: String,
    /// A sticker: no frame, drawn on the background.
    #[serde(default)]
    pub sticker: bool,
}

fn from_klipy(url: &str) -> bool {
    Url::parse(url).is_ok_and(|u| u.scheme() == "https" && u.host_str() == Some(MEDIA_HOST))
}

impl ExternalGif {
    /// What's sent beside the body.
    pub fn field(&self) -> serde_json::Value {
        serde_json::json!({
            "url": self.url,
            "width": self.width,
            "height": self.height,
            "title": self.title,
            "sticker": self.sticker,
        })
    }

    /// The GIF a message's content carries, if it's one we show: from
    /// KLIPY, with a sensible size.
    pub fn of(content: &serde_json::Value) -> Option<Self> {
        let field = content.get(FIELD)?;
        if content.get("msgtype")?.as_str()? != "m.text" {
            return None;
        }
        let link = content.get("body")?.as_str()?.trim().to_owned();
        let url = field.get("url")?.as_str()?.to_owned();
        let size = |key| field.get(key)?.as_u64().filter(|n| (1..=4096).contains(n)).map(|n| n as u32);
        if !from_klipy(&url) || !from_klipy(&link) {
            return None;
        }
        Some(Self {
            url,
            link,
            width: size("width")?,
            height: size("height")?,
            title: field.get("title").and_then(|t| t.as_str()).unwrap_or_default().chars().take(200).collect(),
            sticker: field.get("sticker").and_then(|s| s.as_bool()).unwrap_or(false),
        })
    }

    /// A line for notifications and reply previews.
    pub fn summary(&self) -> String {
        let kind = if self.sticker { "sticker" } else { "GIF" };
        match self.title.trim() {
            "" => format!("Sent a {kind}"),
            title => format!("{title} ({kind})"),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn gif() -> ExternalGif {
        ExternalGif {
            url: "https://static.klipy.com/ii/abc/14/af/eUb.webp".into(),
            link: "https://static.klipy.com/ii/abc/14/af/um0.gif".into(),
            width: 498,
            height: 280,
            title: "Hello".into(),
            sticker: false,
        }
    }

    fn message(gif: &ExternalGif) -> serde_json::Value {
        serde_json::json!({ "msgtype": "m.text", "body": gif.link, FIELD: gif.field() })
    }

    #[test]
    fn a_sent_gif_reads_back_the_same() {
        assert_eq!(ExternalGif::of(&message(&gif())), Some(gif()));
        assert_eq!(gif().summary(), "Hello (GIF)");
        let sticker = ExternalGif { title: String::new(), sticker: true, ..gif() };
        assert_eq!(ExternalGif::of(&message(&sticker)).unwrap().summary(), "Sent a sticker");
    }

    #[test]
    fn only_klipys_media_show_inline() {
        let elsewhere = ExternalGif { url: "https://tracker.example/pixel.gif".into(), ..gif() };
        assert_eq!(ExternalGif::of(&message(&elsewhere)), None);
        let plain = ExternalGif { url: "http://static.klipy.com/ii/x.webp".into(), ..gif() };
        assert_eq!(ExternalGif::of(&message(&plain)), None);
        let mut body = message(&gif());
        body["body"] = "look at this https://static.klipy.com/x.gif".into();
        assert_eq!(ExternalGif::of(&body), None, "the body has to be the link alone");
        let mut huge = message(&gif());
        huge[FIELD]["width"] = 100_000.into();
        assert_eq!(ExternalGif::of(&huge), None);
        assert_eq!(ExternalGif::of(&serde_json::json!({ "msgtype": "m.text", "body": "hi" })), None);
    }
}
