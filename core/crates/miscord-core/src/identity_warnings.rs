//! Invisible crypto (MSC4153), as Element does it.
//!
//! - Someone's identity (their cross-signing keys) changing is said plainly
//!   in each room with them, until it's acknowledged: the new one is then
//!   trusted as the old was ("pinned"), or, for someone we'd verified, our
//!   verification of them is withdrawn, since it was of the old one.
//! - Room keys go only to sessions their owners have verified (signed with
//!   their identity), so a stranger's session added to someone's account
//!   can't read along; and this session sends only once it's verified
//!   itself. On unless turned off: a choice kept with this device's copy of
//!   the account, and taken as Miscord starts. Accounts that never set up
//!   verification (some bots and bridges) can't read what's sent then.

use std::collections::BTreeMap;
use std::path::Path;

use futures_util::StreamExt;
use matrix_sdk::ruma::{OwnedUserId, UserId};
use matrix_sdk::{Client, Room};
use matrix_sdk_base::crypto::{CollectStrategy, DecryptionSettings, IdentityState, TrustRequirement};
use serde::{Deserialize, Serialize};
use tokio::sync::watch;

use crate::session::{Error, Result};

/// What changed about someone's identity.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum IdentityChange {
    /// Their identity isn't the one we knew.
    Changed,
    /// We'd verified them, and their identity isn't the one we verified.
    VerifiedChanged,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct IdentityWarning {
    pub user_id: String,
    pub name: Option<String>,
    pub change: IdentityChange,
}

/// Follows identity changes of `room`'s members into `sender`, until
/// nobody's looking.
pub async fn follow(room: Room, sender: watch::Sender<Vec<IdentityWarning>>) {
    let stream = match room.subscribe_to_identity_status_changes().await {
        Ok(stream) => stream,
        Err(e) => {
            tracing::debug!("identity changes: {e}");
            return;
        }
    };
    let mut stream = std::pin::pin!(stream);
    let mut now = BTreeMap::<OwnedUserId, IdentityChange>::new();
    loop {
        let changes = tokio::select! {
            _ = sender.closed() => return,
            changes = stream.next() => match changes {
                Some(changes) => changes,
                None => return,
            },
        };
        for change in changes {
            match change.changed_to {
                IdentityState::PinViolation => now.insert(change.user_id, IdentityChange::Changed),
                IdentityState::VerificationViolation => now.insert(change.user_id, IdentityChange::VerifiedChanged),
                _ => now.remove(&change.user_id),
            };
        }
        let mut warnings = Vec::with_capacity(now.len());
        for (user, change) in &now {
            let name = room
                .get_member_no_sync(user)
                .await
                .ok()
                .flatten()
                .map(|m| m.name().to_owned());
            warnings.push(IdentityWarning {
                user_id: user.to_string(),
                name,
                change: *change,
            });
        }
        if sender.send(warnings).is_err() {
            return;
        }
    }
}

/// Acknowledges `user`'s new identity: trusted from now on, or our old
/// verification of them withdrawn.
pub async fn acknowledge(client: &Client, user: &UserId) -> Result<()> {
    let identity = client
        .encryption()
        .get_user_identity(user)
        .await
        .map_err(|e| Error::Invalid(e.to_string()))?
        .ok_or_else(|| Error::Invalid("They have no identity to acknowledge.".into()))?;
    let done = if identity.has_verification_violation() {
        identity.withdraw_verification().await
    } else {
        identity.pin().await
    };
    done.map_err(|e| Error::Invalid(e.to_string()))
}

const SETTINGS: &str = "crypto.json";

/// This device's choices about whom room keys go to.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct CryptoChoices {
    /// Room keys only to sessions their owners verified (MSC4153); on
    /// until turned off.
    #[serde(default = "on")]
    pub verified_sessions_only: bool,
}

impl Default for CryptoChoices {
    fn default() -> Self {
        Self { verified_sessions_only: true }
    }
}

fn on() -> bool {
    true
}

/// Said when a message couldn't go because verified sessions only is on
/// and this session isn't verified.
pub const SEND_UNVERIFIED: &str =
    "Verify this session to send: messages go only between verified sessions, and this one isn't yet.";
/// Said when it couldn't go because the account has never set up
/// verification.
pub const SEND_NO_CROSS_SIGNING: &str =
    "Set up verification for your account to send: messages go only between verified sessions.";
/// Said when someone verified has a new identity not yet acknowledged.
pub const SEND_VERIFIED_CHANGED: &str =
    "Someone you verified has a new identity: acknowledge it above the message box, then send again.";

/// What to say for a message that couldn't go because of whom its keys
/// could go to; none for other failures.
pub fn send_failure(error: &matrix_sdk::Error) -> Option<&'static str> {
    use matrix_sdk_base::crypto::{OlmError, SessionRecipientCollectionError as Why};
    let matrix_sdk::Error::OlmError(e) = error else { return None };
    let OlmError::SessionRecipientCollectionError(why) = &**e else { return None };
    Some(match why {
        Why::SendingFromUnverifiedDevice => SEND_UNVERIFIED,
        Why::CrossSigningNotSetup => SEND_NO_CROSS_SIGNING,
        Why::VerifiedUserChangedIdentity(_) => SEND_VERIFIED_CHANGED,
        _ => return None,
    })
}

pub fn choices(data_dir: &Path) -> CryptoChoices {
    std::fs::read(data_dir.join(SETTINGS))
        .ok()
        .and_then(|bytes| serde_json::from_slice(&bytes).ok())
        .unwrap_or_default()
}

pub fn set_choices(data_dir: &Path, choices: CryptoChoices) -> Result<()> {
    std::fs::write(data_dir.join(SETTINGS), serde_json::to_vec(&choices)?)?;
    Ok(())
}

/// Whose messages are decrypted, as chosen: with verified sessions only,
/// none from a session its owner didn't verify (older accounts with no
/// identity at all still count, as Element has it).
pub fn decryption(choices: CryptoChoices) -> DecryptionSettings {
    DecryptionSettings {
        sender_device_trust_requirement: if choices.verified_sessions_only {
            TrustRequirement::CrossSignedOrLegacy
        } else {
            TrustRequirement::Untrusted
        },
    }
}

/// Whom room keys go to, as chosen.
pub fn strategy(choices: CryptoChoices) -> CollectStrategy {
    if choices.verified_sessions_only {
        CollectStrategy::IdentityBasedStrategy
    } else {
        CollectStrategy::AllDevices
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn choices_are_kept_and_on_until_turned_off() {
        let dir = std::env::temp_dir().join(format!("miscord-crypto-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        assert!(choices(&dir).verified_sessions_only);
        assert_eq!(strategy(choices(&dir)), CollectStrategy::IdentityBasedStrategy);
        set_choices(
            &dir,
            CryptoChoices {
                verified_sessions_only: false,
            },
        )
        .unwrap();
        assert!(!choices(&dir).verified_sessions_only);
        assert_eq!(strategy(choices(&dir)), CollectStrategy::AllDevices);
        // A file from before there was anything in it: on.
        std::fs::write(dir.join(SETTINGS), b"{}").unwrap();
        assert!(choices(&dir).verified_sessions_only);
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn refused_sends_are_worded() {
        use matrix_sdk_base::crypto::{OlmError, SessionRecipientCollectionError as Why};
        let refused = |why| matrix_sdk::Error::OlmError(Box::new(OlmError::SessionRecipientCollectionError(why)));
        assert_eq!(send_failure(&refused(Why::SendingFromUnverifiedDevice)), Some(SEND_UNVERIFIED));
        assert_eq!(send_failure(&refused(Why::CrossSigningNotSetup)), Some(SEND_NO_CROSS_SIGNING));
        assert_eq!(send_failure(&matrix_sdk::Error::InsufficientData), None);
    }
}
