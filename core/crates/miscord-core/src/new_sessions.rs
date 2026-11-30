//! Telling us when someone signs in to our account: a session the account
//! didn't have before, not yet verified. "Was this you?", as Element asks.
//!
//! The sessions we know of are kept in the data folder. The first time,
//! they're all of the account's sessions then, from the homeserver, so a
//! fresh sign-in doesn't announce every old one. After that, each start
//! compares with the homeserver (for sign-ins while Miscord was closed) and
//! the device list follows the rest as sync brings them.

use std::collections::BTreeSet;
use std::path::{Path, PathBuf};

use futures_util::StreamExt;
use matrix_sdk::Client;
use tokio::sync::watch;
use tracing::debug;

const FILE: &str = "known_sessions.json";

/// A session that signed in to our account since we last looked.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct NewSession {
    pub device_id: String,
    /// What it calls itself, such as "Element on Android".
    pub name: Option<String>,
}

fn load(data_dir: &Path) -> Option<BTreeSet<String>> {
    serde_json::from_slice(&std::fs::read(data_dir.join(FILE)).ok()?).ok()
}

fn save(data_dir: &Path, known: &BTreeSet<String>) {
    if let Err(e) = serde_json::to_vec(known).map(|json| std::fs::write(data_dir.join(FILE), json)) {
        debug!("couldn't keep the known sessions: {e}");
    }
}

/// Follows our account's sessions, putting new ones in `feed`.
pub async fn watch(client: Client, data_dir: PathBuf, feed: watch::Sender<Vec<NewSession>>) {
    let (Some(me), Some(own)) = (client.user_id().map(ToOwned::to_owned), client.device_id().map(ToOwned::to_owned))
    else {
        return;
    };
    let Ok(stream) = client.encryption().devices_stream().await else { return };
    let mut known = load(&data_dir);
    // The homeserver's list: the baseline, or sign-ins while we were closed.
    match client.devices().await {
        Ok(list) => {
            let ids: Vec<(String, Option<String>)> =
                list.devices.into_iter().map(|d| (d.device_id.to_string(), d.display_name)).collect();
            match &mut known {
                None => known = Some(ids.into_iter().map(|(id, _)| id).collect()),
                Some(known) => {
                    for (id, name) in ids {
                        if known.insert(id.clone()) && id != own.as_str() {
                            announce(&client, &feed, &me, id, name).await;
                        }
                    }
                }
            }
        }
        Err(e) => debug!("couldn't list our sessions: {e}"),
    }
    let mut known = known.unwrap_or_default();
    known.insert(own.to_string());
    save(&data_dir, &known);

    let mut stream = std::pin::pin!(stream);
    while let Some(updates) = stream.next().await {
        if let Some(ours) = updates.new.get(&me) {
            for (id, device) in ours {
                if known.insert(id.to_string()) && *id != own {
                    save(&data_dir, &known);
                    if !device.is_verified() {
                        add(&feed, id.to_string(), device.display_name().map(str::to_owned));
                    }
                }
            }
        }
        // Verified since, here or elsewhere: no longer a worry.
        if let Some(changed) = updates.changed.get(&me) {
            feed.send_if_modified(|sessions| {
                let before = sessions.len();
                sessions.retain(|s| !changed.iter().any(|(id, d)| id.as_str() == s.device_id && d.is_verified()));
                sessions.len() != before
            });
        }
    }
}

/// Puts `id` in the feed unless it's verified already.
async fn announce(
    client: &Client,
    feed: &watch::Sender<Vec<NewSession>>,
    me: &matrix_sdk::ruma::UserId,
    id: String,
    name: Option<String>,
) {
    let verified = client
        .encryption()
        .get_device(me, id.as_str().into())
        .await
        .ok()
        .flatten()
        .is_some_and(|d| d.is_verified());
    if !verified {
        add(feed, id, name);
    }
}

fn add(feed: &watch::Sender<Vec<NewSession>>, device_id: String, name: Option<String>) {
    feed.send_if_modified(|sessions| {
        if sessions.iter().any(|s| s.device_id == device_id) {
            return false;
        }
        sessions.push(NewSession { device_id, name });
        true
    });
}
