//! Downloads for avatars, server icons and message attachments.
//!
//! matrix-sdk keeps what it downloads in the local store, so asking for the
//! same thumbnail twice only hits the network once.

use std::path::Path;

use matrix_sdk::Client;
use matrix_sdk::media::{MediaFormat, MediaRequestParameters, MediaThumbnailSettings};
use matrix_sdk::ruma::events::room::MediaSource;
use matrix_sdk::ruma::{OwnedMxcUri, UInt};

use crate::session::{Error, Result};

fn settings(width: u32, height: u32) -> MediaThumbnailSettings {
    MediaThumbnailSettings::new(UInt::from(width), UInt::from(height))
}

/// A thumbnail of an `mxc://` URI, such as an avatar, at roughly `size`
/// pixels square. The server may return a larger image.
pub async fn thumbnail(client: &Client, mxc: &str, size: u32) -> Result<Vec<u8>> {
    let uri = OwnedMxcUri::from(mxc);
    uri.validate().map_err(|e| Error::Media(e.to_string()))?;
    let request = MediaRequestParameters {
        source: MediaSource::Plain(uri),
        format: MediaFormat::Thumbnail(settings(size, size)),
    };
    Ok(client.media().get_media_content(&request, true).await?)
}

/// A message attachment, from the `source_json` the timeline hands out.
/// Encrypted attachments are decrypted. With `max_size`, fetch a thumbnail
/// of at most that many pixels on each side instead of the full file;
/// encrypted media has no server-side thumbnails, so it always comes whole.
///
/// Falls back to the whole file when there is no thumbnail, as with a file
/// we are still uploading: the send queue only has the original, locally.
pub async fn attachment(client: &Client, source_json: &str, max_size: Option<u32>) -> Result<Vec<u8>> {
    let source: MediaSource = serde_json::from_str(source_json)?;
    let media = client.media();
    if let (MediaSource::Plain(_), Some(size)) = (&source, max_size) {
        let request =
            MediaRequestParameters { source: source.clone(), format: MediaFormat::Thumbnail(settings(size, size)) };
        if let Ok(data) = media.get_media_content(&request, true).await {
            return Ok(data);
        }
    }
    let request = MediaRequestParameters { source, format: MediaFormat::File };
    Ok(media.get_media_content(&request, true).await?)
}

/// Downloads (and decrypts) a whole attachment to `path`, for playing,
/// opening or keeping. Writes to a temporary name first, so a half-written
/// file is never mistaken for a finished one.
pub async fn save(client: &Client, source_json: &str, path: &Path) -> Result<()> {
    let data = attachment(client, source_json, None).await?;
    if let Some(dir) = path.parent() {
        tokio::fs::create_dir_all(dir).await.map_err(|e| Error::Media(e.to_string()))?;
    }
    let partial = path.with_extension("part");
    tokio::fs::write(&partial, data).await.map_err(|e| Error::Media(e.to_string()))?;
    tokio::fs::rename(&partial, path).await.map_err(|e| Error::Media(e.to_string()))?;
    Ok(())
}
