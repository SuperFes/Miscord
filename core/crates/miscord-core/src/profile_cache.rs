//! People's profiles as last fetched, kept on disk (in the state store) so
//! their names, flair and status are there at once after a restart, while
//! the app asks for them again in the background.
//!
//! What's kept is the profile as the server gave it, not the card made from
//! it, so reading it back works out the time zone's offset and the worn tag
//! afresh. Extended fields don't come by sync, so a profile goes stale with
//! time; a change of name or avatar does, in a membership event, and marks
//! the profile stale at once, telling [`ProfileCache::changes`].

use std::collections::{BTreeMap, HashMap};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use matrix_sdk::Client;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use tokio::sync::broadcast;

/// Where the profiles are kept.
const STORE_KEY: &[u8] = b"com.miscord.profiles";
/// The layout of what's kept; anything else is dropped.
const VERSION: u32 = 1;
/// The most profiles kept; those fetched longest ago go first.
const KEEP: usize = 2000;
/// Profiles fetched in a burst are written together.
const SAVE_AFTER: Duration = Duration::from_secs(5);

/// A profile's fields as the server gave them.
pub type Fields = BTreeMap<String, Value>;

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Kept {
    pub fields: Fields,
    /// When it was fetched (ms since the epoch); 0 once sync said it changed.
    pub at: u64,
}

#[derive(Serialize, Deserialize)]
struct Saved {
    v: u32,
    profiles: HashMap<String, Kept>,
}

#[derive(Default)]
struct Inner {
    profiles: HashMap<String, Kept>,
    loaded: bool,
}

pub struct ProfileCache {
    inner: Mutex<Inner>,
    saving: AtomicBool,
    changes: broadcast::Sender<String>,
}

impl Default for ProfileCache {
    fn default() -> Self {
        Self {
            inner: Mutex::default(),
            saving: AtomicBool::new(false),
            changes: broadcast::channel(256).0,
        }
    }
}

fn now_ms() -> u64 {
    matrix_sdk::ruma::MilliSecondsSinceUnixEpoch::now().get().into()
}

impl ProfileCache {
    /// Reads what's on disk, once; profiles fetched meanwhile win.
    pub async fn load(&self, client: &Client) {
        if self.inner.lock().unwrap().loaded {
            return;
        }
        let saved = match client.state_store().get_custom_value(STORE_KEY).await {
            Ok(Some(bytes)) => serde_json::from_slice::<Saved>(&bytes).ok().filter(|s| s.v == VERSION),
            Ok(None) => None,
            Err(e) => {
                tracing::debug!("couldn't read kept profiles: {e}");
                None
            }
        };
        let mut inner = self.inner.lock().unwrap();
        if inner.loaded {
            return;
        }
        inner.loaded = true;
        for (user_id, kept) in saved.map(|s| s.profiles).unwrap_or_default() {
            inner.profiles.entry(user_id).or_insert(kept);
        }
    }

    /// Every profile kept: (user id, fields, when fetched, 0 if stale).
    pub fn all(&self) -> Vec<(String, Kept)> {
        let inner = self.inner.lock().unwrap();
        inner
            .profiles
            .iter()
            .map(|(id, kept)| (id.clone(), kept.clone()))
            .collect()
    }

    /// Keeps a profile just fetched, writing it out shortly.
    pub fn put(self: &Arc<Self>, client: &Client, user_id: &str, fields: Fields) {
        {
            let mut inner = self.inner.lock().unwrap();
            inner.profiles.insert(user_id.to_owned(), Kept { fields, at: now_ms() });
            trim(&mut inner.profiles);
        }
        self.save_soon(client);
    }

    /// Marks a profile stale, when sync shows it changed; says so to
    /// [`Self::changes`] the first time.
    pub fn stale(self: &Arc<Self>, client: &Client, user_id: &str) {
        let marked = {
            let mut inner = self.inner.lock().unwrap();
            match inner.profiles.get_mut(user_id) {
                Some(kept) if kept.at != 0 => {
                    kept.at = 0;
                    true
                }
                Some(_) => false,
                // Ours, never fetched as someone's card: told all the same,
                // for what shows our own name and avatar.
                None => client.user_id().is_some_and(|me| me.as_str() == user_id),
            }
        };
        if marked {
            let _ = self.changes.send(user_id.to_owned());
            self.save_soon(client);
        }
    }

    /// The people whose profiles sync shows changed.
    pub fn changes(&self) -> broadcast::Receiver<String> {
        self.changes.subscribe()
    }

    fn save_soon(self: &Arc<Self>, client: &Client) {
        if self.saving.swap(true, Ordering::SeqCst) {
            return;
        }
        let (this, client) = (self.clone(), client.clone());
        tokio::spawn(async move {
            tokio::time::sleep(SAVE_AFTER).await;
            this.saving.store(false, Ordering::SeqCst);
            let bytes = {
                let inner = this.inner.lock().unwrap();
                let saved = Saved {
                    v: VERSION,
                    profiles: inner.profiles.clone(),
                };
                serde_json::to_vec(&saved)
            };
            match bytes {
                Ok(bytes) => {
                    if let Err(e) = client.state_store().set_custom_value_no_read(STORE_KEY, bytes).await {
                        tracing::debug!("couldn't keep profiles: {e}");
                    }
                }
                Err(e) => tracing::debug!("couldn't write profiles out: {e}"),
            }
        });
    }
}

/// Drops the profiles fetched longest ago past [`KEEP`].
fn trim(profiles: &mut HashMap<String, Kept>) {
    if profiles.len() <= KEEP {
        return;
    }
    let mut ages: Vec<(u64, String)> = profiles.iter().map(|(id, k)| (k.at, id.clone())).collect();
    ages.sort();
    for (_, id) in ages.into_iter().take(profiles.len() - KEEP) {
        profiles.remove(&id);
    }
}

/// The person whose name or avatar a membership event (`event`, as JSON)
/// changed: a join over a join with a different `displayname` or
/// `avatar_url` than before.
pub fn changed_by(event: &Value) -> Option<&str> {
    if event.get("type")?.as_str()? != "m.room.member" {
        return None;
    }
    let content = event.get("content")?;
    let before = event.get("unsigned")?.get("prev_content")?;
    let joined = |c: &Value| c.get("membership").and_then(Value::as_str) == Some("join");
    if !joined(content) || !joined(before) {
        return None;
    }
    let differs = |field: &str| content.get(field) != before.get(field);
    if !differs("displayname") && !differs("avatar_url") {
        return None;
    }
    event.get("state_key")?.as_str()
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    #[test]
    fn a_new_name_or_avatar_is_a_change() {
        let event = |content: Value, before: Value| {
            json!({
                "type": "m.room.member",
                "state_key": "@robin:example.org",
                "content": content,
                "unsigned": { "prev_content": before },
            })
        };
        let renamed = event(
            json!({ "membership": "join", "displayname": "Robin" }),
            json!({ "membership": "join", "displayname": "Rob" }),
        );
        assert_eq!(changed_by(&renamed), Some("@robin:example.org"));
        let new_face = event(
            json!({ "membership": "join", "avatar_url": "mxc://x/2" }),
            json!({ "membership": "join", "avatar_url": "mxc://x/1" }),
        );
        assert_eq!(changed_by(&new_face), Some("@robin:example.org"));
        let joined = event(
            json!({ "membership": "join", "displayname": "Robin" }),
            json!({ "membership": "invite" }),
        );
        assert_eq!(changed_by(&joined), None, "a join isn't a change of profile");
        let same = event(
            json!({ "membership": "join", "displayname": "Robin" }),
            json!({ "membership": "join", "displayname": "Robin" }),
        );
        assert_eq!(changed_by(&same), None);
        assert_eq!(changed_by(&json!({ "type": "m.room.topic", "content": {} })), None);
    }

    #[test]
    fn the_oldest_go_first() {
        let mut profiles: HashMap<String, Kept> = (0..KEEP as u64 + 3)
            .map(|i| {
                (
                    format!("@{i}:x"),
                    Kept {
                        fields: Fields::new(),
                        at: i + 1,
                    },
                )
            })
            .collect();
        trim(&mut profiles);
        assert_eq!(profiles.len(), KEEP);
        assert!(!profiles.contains_key("@0:x") && !profiles.contains_key("@2:x"));
        assert!(profiles.contains_key("@3:x"));
    }

    #[test]
    fn what_is_kept_reads_back() {
        let mut profiles = HashMap::new();
        profiles.insert(
            "@robin:x".to_owned(),
            Kept {
                fields: [("displayname".to_owned(), json!("Robin"))].into(),
                at: 5,
            },
        );
        let bytes = serde_json::to_vec(&Saved {
            v: VERSION,
            profiles: profiles.clone(),
        })
        .unwrap();
        let back: Saved = serde_json::from_slice(&bytes).unwrap();
        assert_eq!(back.profiles, profiles);
    }
}
