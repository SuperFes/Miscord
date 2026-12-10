//! Showing that accounts are the same person, as PGP does: one identity key
//! (held on the person's devices, never on a server) signs a claim for each
//! account they choose, and each of those accounts puts its claim in its
//! own profile. Two accounts are linked when both profiles carry a claim
//! signed by the same key: only the key's holder could sign them, and only
//! each account's owner could publish them. An account left out publishes
//! nothing, so nothing ties it to the others.
//!
//! Other Miscords read the claims to show who's the same person, and to let
//! a new account back into a direct message the old one was in (the DM
//! handoff): the person on the other side is asked, and sees the accounts
//! are linked before letting it in. Other apps ignore the field.

use std::collections::BTreeSet;

use matrix_sdk::Client;
use matrix_sdk::ruma::UserId;
use matrix_sdk_base::crypto::vodozemac::{Ed25519PublicKey, Ed25519SecretKey, Ed25519Signature};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use tracing::debug;

use crate::session::{Error, Result};

/// The profile field each linked account's claim is published in.
pub const FIELD: &str = "com.miscord.identity";

/// The most accounts one claim names as its others.
const MOST_OTHERS: usize = 20;

/// A claim, as published.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Claim {
    /// The identity key's public half, base64.
    pub key: String,
    /// The account it's for; the profile it's in must be this account's.
    pub account: String,
    pub ts: u64,
    /// The key's signature of [`signed_text`].
    pub sig: String,
    /// The other accounts linked, to find them by; each is checked by its
    /// own claim, so this isn't signed.
    #[serde(default)]
    pub others: Vec<String>,
}

fn signed_text(account: &str, key: &str, ts: u64) -> String {
    format!("miscord-identity:v1:{account}:{key}:{ts}")
}

/// A new identity key: its secret half, base64, to keep on the device.
pub fn new_key() -> String {
    Ed25519SecretKey::new().to_base64()
}

fn secret(key: &str) -> Result<Ed25519SecretKey> {
    Ed25519SecretKey::from_base64(key).map_err(|e| Error::Invalid(format!("not an identity key: {e}")))
}

/// The public half of an identity key.
pub fn public_of(key: &str) -> Result<String> {
    Ok(secret(key)?.public_key().to_base64())
}

/// A claim for `account`, signed with the identity key `key`.
pub fn claim(key: &str, account: &str, others: &[String], ts: u64) -> Result<Claim> {
    let secret = secret(key)?;
    let public = secret.public_key().to_base64();
    let sig = secret.sign(signed_text(account, &public, ts).as_bytes()).to_base64();
    let mut others: Vec<String> = others.iter().filter(|o| *o != account).cloned().collect();
    others.sort();
    others.dedup();
    others.truncate(MOST_OTHERS);
    Ok(Claim { key: public, account: account.to_owned(), ts, sig, others })
}

/// The claim in a profile field's value, if it's sound and for `account`.
pub fn verified(value: &Value, account: &str) -> Option<Claim> {
    let claim: Claim = serde_json::from_value(value.clone()).ok()?;
    if claim.account != account {
        return None;
    }
    let key = Ed25519PublicKey::from_base64(&claim.key).ok()?;
    let sig = Ed25519Signature::from_base64(&claim.sig).ok()?;
    key.verify(signed_text(&claim.account, &claim.key, claim.ts).as_bytes(), &sig).ok()?;
    Some(claim)
}

/// `user`'s claim, from their profile, if it's sound.
pub async fn claim_of(client: &Client, user: &UserId) -> Option<Claim> {
    let profile = match client.account().fetch_user_profile_of(user).await {
        Ok(profile) => profile,
        Err(e) => {
            debug!(%user, "no profile to read an identity claim from: {e}");
            return None;
        }
    };
    verified(profile.get(FIELD)?, user.as_str())
}

/// Publishes our claim, signed with `key`, naming `others`.
pub async fn publish(client: &Client, key: &str, others: &[String]) -> Result<()> {
    let me = client.user_id().ok_or(Error::NotLoggedIn)?;
    let claim = claim(key, me.as_str(), others, crate::model::roles::now_ms())?;
    let value = matrix_sdk::ruma::api::client::profile::ProfileFieldValue::new(FIELD, serde_json::to_value(&claim)?)
        .map_err(|e| Error::Profile(e.to_string()))?;
    client.account().set_profile_field(value).await?;
    Ok(())
}

/// Takes our claim down: this account is linked to none.
pub async fn unpublish(client: &Client) -> Result<()> {
    use matrix_sdk::ruma::api::client::profile::ProfileFieldName;
    match client.account().delete_profile_field(ProfileFieldName::from(FIELD)).await {
        Err(e) if e.client_api_error_kind() == Some(&matrix_sdk::ruma::api::error::ErrorKind::NotFound) => Ok(()),
        other => Ok(other?),
    }
}

/// The accounts `user` is linked to: those their claim names whose own
/// claims are signed by the same key. None if `user` has no sound claim.
pub async fn linked(client: &Client, user: &UserId) -> Vec<String> {
    let Some(claim) = claim_of(client, user).await else { return Vec::new() };
    let mut found = BTreeSet::new();
    for other in &claim.others {
        let Ok(other) = UserId::parse(other) else { continue };
        if other == user {
            continue;
        }
        if claim_of(client, &other).await.is_some_and(|c| c.key == claim.key) {
            found.insert(other.to_string());
        }
    }
    found.into_iter().collect()
}

/// Whether `a` and `b` are linked: both claims sound and by the same key.
pub async fn same_person(client: &Client, a: &UserId, b: &UserId) -> bool {
    match (claim_of(client, a).await, claim_of(client, b).await) {
        (Some(a), Some(b)) => a.key == b.key,
        _ => false,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_claim_checks_out_for_its_account_only() {
        let key = new_key();
        let claim = claim(&key, "@sam:a", &["@sam:b".into(), "@sam:a".into()], 7).unwrap();
        assert_eq!(claim.others, ["@sam:b"], "not itself");
        assert_eq!(claim.key, public_of(&key).unwrap());
        let value = serde_json::to_value(&claim).unwrap();
        assert!(verified(&value, "@sam:a").is_some());
        assert!(verified(&value, "@mallory:a").is_none(), "copied into another profile, it's no claim");
    }

    #[test]
    fn a_claim_cant_be_changed_or_made_without_the_key() {
        let key = new_key();
        let mut tampered = serde_json::to_value(claim(&key, "@sam:a", &[], 7).unwrap()).unwrap();
        tampered["account"] = "@mallory:a".into();
        assert!(verified(&tampered, "@mallory:a").is_none());
        // Someone else's key can't sign for ours.
        let mut forged = claim(&new_key(), "@mallory:a", &[], 7).unwrap();
        forged.key = public_of(&key).unwrap();
        assert!(verified(&serde_json::to_value(forged).unwrap(), "@mallory:a").is_none());
        // Others aren't signed, so they can change; they're each checked.
        let mut others = serde_json::to_value(claim(&key, "@sam:a", &[], 7).unwrap()).unwrap();
        others["others"] = serde_json::json!(["@sam:c"]);
        assert!(verified(&others, "@sam:a").is_some());
    }
}

/// What the new account sends the person on the other side of a direct
/// message, to their devices, encrypted.
pub const HANDOFF_EVENT: &str = "com.miscord.handoff";

/// A new account asking back into a direct message, checked: its old
/// account was in the room, and the two are linked.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Handoff {
    pub room_id: String,
    pub room_name: Option<String>,
    pub old: String,
    /// The old account's name in the room.
    pub old_name: Option<String>,
    pub new: String,
}

/// Asks `people` (on the other side of `room_id`, which `old` was in) to
/// let this account in. Returns how many of their devices were asked.
pub async fn ask_handoff(client: &Client, room_id: &str, old: &str, people: &[String]) -> Result<u32> {
    use matrix_sdk::ruma::serde::Raw;
    use matrix_sdk_base::crypto::CollectStrategy;
    let content = Raw::new(&serde_json::json!({ "room_id": room_id, "old": old }))?.cast_unchecked();
    let mut reached = 0;
    for person in people {
        let Ok(person) = UserId::parse(person) else { continue };
        // We may share no room with them yet: ask the server for their
        // devices first.
        if let Err(e) = client.encryption().request_user_identity(&person).await {
            debug!(%person, "couldn't ask for their devices: {e}");
        }
        let devices = client.encryption().get_user_devices(&person).await?;
        let devices: Vec<_> = devices.devices().collect();
        if devices.is_empty() {
            continue;
        }
        let targets: Vec<_> = devices.iter().collect();
        let failed = client
            .encryption()
            .encrypt_and_send_raw_to_device(targets, HANDOFF_EVENT, content.clone(), CollectStrategy::AllDevices)
            .await?;
        reached += devices.len().saturating_sub(failed.len()) as u32;
    }
    if reached == 0 {
        return Err(Error::Invalid("none of their devices could be reached".into()));
    }
    Ok(reached)
}

/// Whether a handoff asked of us checks out, and what it is.
async fn check(client: &Client, event: &Value) -> Option<Handoff> {
    if event["type"] != HANDOFF_EVENT {
        return None;
    }
    let new = UserId::parse(event["sender"].as_str()?).ok()?;
    let old = UserId::parse(event["content"]["old"].as_str()?).ok()?;
    let room_id = matrix_sdk::ruma::RoomId::parse(event["content"]["room_id"].as_str()?).ok()?;
    if new == old {
        return None;
    }
    let room = client.get_room(&room_id).filter(|r| r.state() == matrix_sdk::RoomState::Joined)?;
    use matrix_sdk::ruma::events::room::member::MembershipState;
    let was_in = room.get_member_no_sync(&old).await.ok().flatten()?;
    let already = room.get_member_no_sync(&new).await.ok().flatten();
    if already.is_some_and(|m| matches!(m.membership(), MembershipState::Join | MembershipState::Invite | MembershipState::Ban))
    {
        return None;
    }
    if !same_person(client, &old, &new).await {
        debug!(%old, %new, "a handoff from accounts that aren't linked; ignored");
        return None;
    }
    Some(Handoff {
        room_id: room_id.to_string(),
        room_name: room.cached_display_name().map(|n| n.to_string()),
        old: old.to_string(),
        old_name: was_in.display_name().map(str::to_owned),
        new: new.to_string(),
    })
}

/// Keeps `out` up to date with the handoffs asked of us that check out.
/// Runs until dropped.
pub async fn follow_handoffs(client: Client, out: tokio::sync::watch::Sender<Vec<Handoff>>) {
    use matrix_sdk::ruma::events::AnyToDeviceEvent;
    use matrix_sdk::ruma::serde::Raw;
    let (tx, mut rx) = tokio::sync::mpsc::unbounded_channel::<Value>();
    let handle = client.add_event_handler(move |event: Raw<AnyToDeviceEvent>| {
        let tx = tx.clone();
        async move {
            if let Ok(json) = event.deserialize_as::<Value>()
                && json["type"] == HANDOFF_EVENT
            {
                let _ = tx.send(json);
            }
        }
    });
    let _guard = client.event_handler_drop_guard(handle);
    while let Some(event) = rx.recv().await {
        let Some(handoff) = check(&client, &event).await else { continue };
        out.send_if_modified(|list| {
            if list.iter().any(|h| h.room_id == handoff.room_id && h.new == handoff.new) {
                return false;
            }
            list.push(handoff);
            true
        });
    }
}

/// Lets `new` into `room_id`, as the handoff it asked for.
pub async fn let_back_in(client: &Client, room_id: &str, old: &str, new: &str) -> Result<()> {
    let room_id = matrix_sdk::ruma::RoomId::parse(room_id)?;
    let room = client.get_room(&room_id).ok_or_else(|| Error::UnknownRoom(room_id.to_string()))?;
    let new_id = UserId::parse(new)?;
    match crate::account_handover::invite(&room, &new_id, &format!("{new} is {old}'s new account")).await {
        crate::account_handover::Reach::Invited | crate::account_handover::Reach::AlreadyIn => Ok(()),
        crate::account_handover::Reach::NoPower => Err(Error::Invalid("you may not invite anyone into it".into())),
        crate::account_handover::Reach::Failed(e) => Err(Error::Invalid(e)),
    }
}
