//! Showing accounts are the same person, and the DM handoff; see
//! [`miscord_core::identity`].

use flutter_rust_bridge::frb;

use crate::api::client::{on_runtime, MiscordClient, RUNTIME};
use crate::frb_generated::StreamSink;

/// A new identity key: its secret half, to keep on this device.
#[frb(sync)]
pub fn new_identity_key() -> String {
    miscord_core::identity::new_key()
}

/// An identity key's public half; none if it isn't one.
#[frb(sync)]
pub fn identity_public_of(key: String) -> Option<String> {
    miscord_core::identity::public_of(&key).ok()
}

/// A new account asking back into one of our direct messages, checked.
#[derive(Debug, Clone)]
pub struct Handoff {
    pub room_id: String,
    pub room_name: Option<String>,
    pub old: String,
    pub old_name: Option<String>,
    pub new: String,
}

impl MiscordClient {
    /// Publishes this account's claim, signed with `key`, naming `others`.
    pub async fn link_identity(&self, key: String, others: Vec<String>) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.link_identity(&key, &others).await }).await?)
    }

    /// Takes this account's claim down.
    pub async fn unlink_identity(&self) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.unlink_identity().await }).await?)
    }

    /// The public key this account's claim is signed by, if any.
    pub async fn own_identity(&self) -> Option<String> {
        let session = self.session();
        on_runtime(async move { session.own_identity().await }).await
    }

    /// The accounts `user_id` is shown linked to.
    pub async fn linked_accounts(&self, user_id: String) -> Vec<String> {
        let session = self.session();
        on_runtime(async move { session.linked_accounts(&user_id).await }).await
    }

    /// Whether `a` and `b` are linked.
    pub async fn same_person(&self, a: String, b: String) -> bool {
        let session = self.session();
        on_runtime(async move { session.same_person(&a, &b).await }).await
    }

    /// Asks `people` to let this account into `room_id`, which `old` was in.
    pub async fn ask_handoff(&self, room_id: String, old: String, people: Vec<String>) -> anyhow::Result<u32> {
        let session = self.session();
        Ok(on_runtime(async move { session.ask_handoff(&room_id, &old, &people).await }).await?)
    }

    /// Stream the new accounts asking back into our direct messages: now,
    /// then every change.
    #[frb(sync)]
    pub fn watch_handoffs(&self, sink: StreamSink<Vec<Handoff>>) {
        let mut feed = self.session().handoffs();
        RUNTIME.spawn(async move {
            loop {
                let list: Vec<Handoff> = feed
                    .borrow_and_update()
                    .iter()
                    .map(|h| Handoff {
                        room_id: h.room_id.clone(),
                        room_name: h.room_name.clone(),
                        old: h.old.clone(),
                        old_name: h.old_name.clone(),
                        new: h.new.clone(),
                    })
                    .collect();
                if sink.add(list).is_err() || feed.changed().await.is_err() {
                    break;
                }
            }
        });
    }

    /// Lets `new` into `room_id`, or not.
    pub async fn answer_handoff(&self, room_id: String, new: String, accept: bool) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.answer_handoff(&room_id, &new, accept).await }).await?)
    }
}

impl MiscordClient {
    /// Blocks someone: the homeserver stops sending us their messages and
    /// invites, and other clients block them too.
    pub async fn block_user(&self, user_id: String) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.block_user(&user_id).await }).await?)
    }

    pub async fn unblock_user(&self, user_id: String) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.unblock_user(&user_id).await }).await?)
    }

    /// Stream the people we've blocked: now, then every change.
    #[frb(sync)]
    pub fn watch_blocked(&self, sink: StreamSink<Vec<String>>) {
        let session = self.session();
        RUNTIME.spawn(async move {
            let mut feed = session.blocked();
            loop {
                let list = feed.borrow_and_update().clone();
                if sink.add(list).is_err() || feed.changed().await.is_err() {
                    break;
                }
            }
        });
    }
}
