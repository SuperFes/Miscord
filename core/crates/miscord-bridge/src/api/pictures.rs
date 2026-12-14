//! Pictures in any format, for the ones picked or pasted that haven't been
//! sent yet; see [`miscord_core::formats`].

/// `data` as the app can draw it: as it is, or a PNG of it no bigger than
/// `max_side` on its longest side. What isn't a picture, or can't be
/// decoded, comes back as it was.
pub async fn drawable_picture(data: Vec<u8>, max_side: Option<u32>) -> Vec<u8> {
    tokio::task::spawn_blocking(move || miscord_core::formats::drawable(&data, max_side).into_owned())
        .await
        .unwrap_or_default()
}

/// A lossless WebP copy of the picture in `data`, for an emoji or sticker
/// in a format other Matrix apps may not show; none when it can't be made.
pub async fn picture_web_copy(data: Vec<u8>) -> Option<Vec<u8>> {
    tokio::task::spawn_blocking(move || miscord_core::formats::web_copy(&data)).await.ok().flatten()
}

/// A picture edited on the device, in RGBA rows `width` wide, encoded to
/// upload: a JPEG, or a PNG where any of it is see-through.
pub struct EncodedPicture {
    pub data: Vec<u8>,
    /// "jpg" or "png".
    pub file_extension: String,
}

pub async fn encode_edited_picture(rgba: Vec<u8>, width: u32, height: u32) -> Option<EncodedPicture> {
    tokio::task::spawn_blocking(move || miscord_core::formats::encode_edited(rgba, width, height))
        .await
        .ok()
        .flatten()
        .map(|(data, extension)| EncodedPicture { data, file_extension: extension.into() })
}
