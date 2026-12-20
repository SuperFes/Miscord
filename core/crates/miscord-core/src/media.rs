//! Downloads for avatars, server icons and message attachments.
//!
//! matrix-sdk keeps what it downloads in the local store, so asking for the
//! same thumbnail twice only hits the network once.

use std::path::Path;

use matrix_sdk::Client;
use matrix_sdk::media::{MediaFormat, MediaRequestParameters, MediaThumbnailSettings};
use matrix_sdk::ruma::events::room::MediaSource;
use matrix_sdk::ruma::{OwnedMxcUri, UInt};

use tracing::{debug, warn};

use crate::session::{Error, Result};

/// Uploads a picture, such as an avatar or a server icon, with its type
/// worked out from its bytes or, failing that, `filename`.
pub async fn upload_picture(client: &Client, data: Vec<u8>, filename: &str) -> Result<OwnedMxcUri> {
    let mime = crate::formats::mime_of(&data)
        .or_else(|| mime_guess::from_path(filename).first().filter(|m| m.type_() == mime::IMAGE))
        .ok_or_else(|| Error::Media(format!("{filename} isn't a picture")))?;
    Ok(client.media().upload(&mime, data, None).await?.content_uri)
}

fn settings(width: u32, height: u32) -> MediaThumbnailSettings {
    MediaThumbnailSettings::new(UInt::from(width), UInt::from(height))
}

/// A thumbnail of an `mxc://` URI, such as an avatar, at roughly `size`
/// pixels square. The server may return a larger image. With `animated`,
/// an animated GIF or WebP gets a thumbnail that moves too, where the
/// server can make one (Matrix 1.11).
pub async fn thumbnail(client: &Client, mxc: &str, size: u32, animated: bool) -> Result<Vec<u8>> {
    let uri = OwnedMxcUri::from(mxc);
    uri.validate().map_err(|e| Error::Media(e.to_string()))?;
    let mut settings = settings(size, size);
    settings.animated = animated;
    let request = MediaRequestParameters {
        source: MediaSource::Plain(uri),
        format: MediaFormat::Thumbnail(settings),
    };
    let data = client.media().get_media_content(&request, true).await?;
    Ok(crate::formats::drawable_cached(format!("{mxc} {size}"), data, Some(size.saturating_mul(2))).await)
}

/// A message attachment, from the `source_json` the timeline hands out.
/// Encrypted attachments are decrypted. With `max_size`, fetch a thumbnail
/// of at most that many pixels on each side instead of the full file;
/// encrypted media has no server-side thumbnails, so it always comes whole.
///
/// Falls back to the whole file when there is no thumbnail, as with a file
/// we are still uploading: the send queue only has the original, locally.
pub async fn attachment(client: &Client, source_json: &str, max_size: Option<u32>) -> Result<Vec<u8>> {
    let data = original(client, source_json, max_size).await?;
    let key = format!("{source_json} {max_size:?}");
    Ok(crate::formats::drawable_cached(key, data, max_size).await)
}

/// [`attachment`] as it is, whatever its format.
async fn original(client: &Client, source_json: &str, max_size: Option<u32>) -> Result<Vec<u8>> {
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
    write_whole(path, original(client, source_json, None).await?).await
}

/// The address to download `uri` from, with the `Authorization` header it
/// needs: the authenticated endpoint where the server has it, as the SDK
/// chooses.
async fn download_url(client: &Client, uri: &OwnedMxcUri) -> Result<(String, Option<String>)> {
    use matrix_sdk::ruma::api::Metadata;
    use matrix_sdk::ruma::api::client::authenticated_media::get_content;
    let (server, id) = uri.parts().map_err(|e| Error::Media(e.to_string()))?;
    let versions = client.supported_versions().await?;
    let base = client.homeserver();
    let base = base.as_str().trim_end_matches('/');
    Ok(if get_content::v1::Request::PATH_BUILDER.is_supported(&versions) {
        let token = client.access_token().map(|t| format!("Bearer {t}"));
        (format!("{base}/_matrix/client/v1/media/download/{server}/{id}"), token)
    } else {
        (format!("{base}/_matrix/media/v3/download/{server}/{id}"), None)
    })
}

/// Where a player can stream an unencrypted attachment from, with the
/// `Authorization` header it needs, so a big video starts before it's all
/// downloaded. `None` for encrypted ones: they have to be downloaded whole
/// to be decrypted.
pub async fn stream(client: &Client, source_json: &str) -> Result<Option<(String, Option<String>)>> {
    let source: MediaSource = serde_json::from_str(source_json)?;
    let MediaSource::Plain(uri) = source else {
        return Ok(None);
    };
    // The player sends the token itself: one of matrix-sdk's own requests
    // first renews it if it's run out, which it does every few minutes.
    if let Err(e) = client.whoami().await {
        debug!("whoami before streaming: {e}");
    }
    Ok(Some(download_url(client, &uri).await?))
}

/// Downloads (and decrypts) a whole attachment to `path` as [`save`] does,
/// telling `progress` the bytes so far and the total, when the server says.
pub async fn save_with_progress(
    client: &Client,
    source_json: &str,
    path: &Path,
    progress: impl Fn(u64, Option<u64>) + Send,
) -> Result<()> {
    let source: MediaSource = serde_json::from_str(source_json)?;
    let (uri, file) = match source {
        MediaSource::Plain(uri) => (uri, None),
        MediaSource::Encrypted(file) => (file.url.clone(), Some(file)),
    };
    let mut renewed = false;
    let mut data = loop {
        let (url, authorization) = download_url(client, &uri).await?;
        let mut headers = matrix_sdk::reqwest::header::HeaderMap::new();
        if let Some(authorization) = authorization {
            let value = authorization.parse().map_err(|_| Error::Media("an unusable authorization".into()))?;
            headers.insert(matrix_sdk::reqwest::header::AUTHORIZATION, value);
        }
        // A stall picks up where it stopped rather than hanging or starting over.
        match crate::net::fetch_resuming(&crate::net::http(), &url, headers, &progress).await {
            // The sign-in ran out (matrix-sdk renews it only for its own
            // requests): renewed and tried once more.
            Err(e) if e.contains("401") && !renewed => {
                renewed = true;
                if let Err(e) = client.refresh_access_token().await {
                    warn!("couldn't renew the sign-in for a download: {e}");
                }
            }
            result => break result.map_err(Error::Media)?,
        }
    };
    if let Some(file) = file {
        data = tokio::task::spawn_blocking(move || {
            use std::io::Read;
            let mut cursor = std::io::Cursor::new(data);
            let mut decryptor = matrix_sdk_base::crypto::AttachmentDecryptor::new(&mut cursor, (*file).into())
                .map_err(|e| Error::Media(e.to_string()))?;
            let mut plain = Vec::new();
            decryptor.read_to_end(&mut plain).map_err(|e| Error::Media(e.to_string()))?;
            Ok::<_, Error>(plain)
        })
        .await
        .map_err(|e| Error::Media(e.to_string()))??;
    }
    write_whole(path, data).await
}

/// Writes to a temporary name first, so a half-written file is never
/// mistaken for a finished one.
async fn write_whole(path: &Path, data: Vec<u8>) -> Result<()> {
    if let Some(dir) = path.parent() {
        tokio::fs::create_dir_all(dir).await.map_err(|e| Error::Media(e.to_string()))?;
    }
    let partial = path.with_extension("part");
    tokio::fs::write(&partial, data).await.map_err(|e| Error::Media(e.to_string()))?;
    tokio::fs::rename(&partial, path).await.map_err(|e| Error::Media(e.to_string()))?;
    Ok(())
}
