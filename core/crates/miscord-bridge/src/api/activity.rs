//! What's playing, as far as the app asks the system itself.

/// The programs running now, newest first, each once, for choosing a game
/// to add by hand: their files' names, any case, without `.exe`. None where
/// games aren't looked for (phones).
pub async fn running_programs() -> Vec<String> {
    #[cfg(any(target_os = "linux", windows))]
    return tokio::task::spawn_blocking(miscord_core::activity_games::programs)
        .await
        .unwrap_or_default();
    #[cfg(not(any(target_os = "linux", windows)))]
    Vec::new()
}
