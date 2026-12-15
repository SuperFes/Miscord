//! A dehydrated device (MSC3814): a session the homeserver keeps for us
//! while none of ours is online, so keys sent meanwhile still have
//! somewhere to go, and a new sign-in that enters the recovery key picks
//! them up ("rehydrates") and can read what was sent while every session
//! was off. It's left out of the sessions list (see `devices`).
//!
//! Its key lives in secret storage, so it starts whenever the recovery key
//! opens that: setting up recovery, entering the key on a new sign-in, or
//! making a new one. Each start takes in what the old device was sent and
//! puts a fresh one in its place. A copy of the key is kept with this
//! session's store, so it can put up a new device each week without
//! asking for the recovery key again.

use std::time::Duration;

use matrix_sdk::Client;
use matrix_sdk_base::crypto::store::types::DehydratedDeviceKey;
use tracing::{info, warn};

/// The secret its key is kept under, as the SDK names it.
const SECRET: &str = "org.matrix.msc3814";
/// This session's copy of the key.
const LOCAL_KEY: &[u8] = b"miscord.dehydration_key";
/// When this session last put up a device (ms, as text).
const LAST_MADE: &[u8] = b"miscord.dehydration_made";
/// A new one each week, as Element does.
const EVERY: Duration = Duration::from_secs(7 * 24 * 60 * 60);

/// The recovery key opened secret storage: takes in what the old device
/// was sent, puts up a new one, and keeps the key for later weeks.
pub async fn recovered(client: &Client, recovery_key: &str) {
    let devices = client.encryption().dehydrated_devices();
    match devices.is_supported().await {
        Ok(true) => {}
        Ok(false) => return info!("the homeserver keeps no dehydrated devices"),
        Err(e) => return warn!("couldn't ask about dehydrated devices: {e}"),
    }
    let store = match client
        .encryption()
        .secret_storage()
        .open_secret_store(recovery_key)
        .await
    {
        Ok(store) => store,
        Err(e) => return warn!("couldn't open secret storage for the dehydrated device: {e}"),
    };
    if let Err(e) = devices.start(&store).await {
        return warn!("couldn't start the dehydrated device: {e}");
    }
    // Rotation inside the SDK lasts only as long as this run; ours goes on.
    devices.stop();
    match store.get_secret(SECRET).await {
        Ok(Some(base64)) => {
            use base64::Engine;
            let Ok(bytes) = base64::engine::general_purpose::STANDARD_NO_PAD.decode(base64.trim_end_matches('='))
            else {
                return warn!("the dehydrated device's key isn't base64");
            };
            let store = client.state_store();
            if let Err(e) = store.set_custom_value_no_read(LOCAL_KEY, bytes).await {
                warn!("couldn't keep the dehydrated device's key: {e}");
            }
            made_now(client).await;
            info!("dehydrated device up");
        }
        Ok(None) => warn!("no dehydrated device key in secret storage after starting"),
        Err(e) => warn!("couldn't read the dehydrated device's key: {e}"),
    }
}

async fn made_now(client: &Client) {
    let now = crate::model::roles::now_ms().to_string().into_bytes();
    let _ = client.state_store().set_custom_value_no_read(LAST_MADE, now).await;
}

async fn local_key(client: &Client) -> Option<DehydratedDeviceKey> {
    let bytes = client.state_store().get_custom_value(LOCAL_KEY).await.ok().flatten()?;
    DehydratedDeviceKey::from_slice(&bytes).ok()
}

async fn last_made(client: &Client) -> Option<u64> {
    let bytes = client.state_store().get_custom_value(LAST_MADE).await.ok().flatten()?;
    String::from_utf8(bytes).ok()?.parse().ok()
}

/// Whether a new device is due: none made yet, or the last a week ago.
pub fn due(last: Option<u64>, now: u64) -> bool {
    last.is_none_or(|last| now.saturating_sub(last) >= EVERY.as_millis() as u64)
}

/// For as long as the session runs: a fresh device each week, with the
/// key kept from the last time the recovery key was entered.
pub async fn keep_fresh(client: Client) {
    loop {
        if let Some(key) = local_key(&client).await
            && due(last_made(&client).await, crate::model::roles::now_ms())
        {
            match client.encryption().dehydrated_devices().create(None, &key).await {
                Ok(id) => {
                    made_now(&client).await;
                    info!(%id, "put up a fresh dehydrated device");
                }
                Err(e) => warn!("couldn't put up a fresh dehydrated device: {e}"),
            }
        }
        tokio::time::sleep(Duration::from_secs(6 * 60 * 60)).await;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_new_one_each_week() {
        let week = EVERY.as_millis() as u64;
        assert!(due(None, 5));
        assert!(!due(Some(1_000), 1_000 + week - 1));
        assert!(due(Some(1_000), 1_000 + week));
    }
}
