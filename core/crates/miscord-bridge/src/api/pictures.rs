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
