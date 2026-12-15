//! Verifying interactively: both sides compare seven emoji (SAS), as
//! Element does, and each marks the other trusted when they match. Between
//! our own sessions requests go to-device; with someone else, into our DM
//! with them. [`Verification`] walks either through to the end. Only emoji
//! are offered: we don't show or scan QR codes yet.

use std::collections::HashMap;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, LazyLock, Mutex};
use std::time::Duration;

use futures_util::StreamExt;
use matrix_sdk::Client;
use matrix_sdk::ruma::events::key::verification::VerificationMethod;
use matrix_sdk::encryption::verification::{
    SasState, SasVerification, Verification as Flow, VerificationRequest, VerificationRequestState,
};
use tokio::sync::watch;
use tracing::{info, warn};

use crate::session::{Error, Result};

/// Where a verification is.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Step {
    /// We asked; waiting for the other side to accept.
    Waiting,
    /// They asked us: accept, or cancel to decline.
    Incoming,
    /// Both ready; the emoji are on their way.
    Ready,
    /// Compare these with the other side's: (symbol, name).
    Emojis(Vec<(String, String)>),
    /// We said they match; waiting for the other side to say so too.
    Confirmed,
    Done,
    /// Ended without verifying, and why.
    Cancelled(String),
}

/// How long the side that was asked waits for the asker to start
/// comparing before starting itself: between our sessions it comes
/// to-device, quickly; in a chat by sync, which can take a while, and both
/// starting at once only slows it down.
const START_GRACE: Duration = Duration::from_secs(3);
const START_GRACE_IN_ROOM: Duration = Duration::from_secs(10);

/// One verification, from the request to done.
#[derive(Clone)]
pub struct Verification {
    client: Client,
    request: VerificationRequest,
    sas: Arc<Mutex<Option<SasVerification>>>,
    /// Counts the comparisons followed, so a replaced one stops.
    generation: Arc<AtomicU64>,
    step: watch::Sender<Step>,
}

/// The verifications followed, by our user and device and their flow (both
/// sides of verifying our own sessions can be in one process), so one asked
/// for again (from its card in a chat, say) is the same one, not a second
/// walking the same request.
static FOLLOWED: LazyLock<Mutex<HashMap<FollowedKey, Verification>>> = LazyLock::new(Mutex::default);

/// Our user ID, our device ID, and the request's flow.
type FollowedKey = (String, String, String);

fn followed_key(client: &Client, request: &VerificationRequest) -> FollowedKey {
    (
        client.user_id().map(ToString::to_string).unwrap_or_default(),
        client.device_id().map(ToString::to_string).unwrap_or_default(),
        request.flow_id().to_owned(),
    )
}

impl Verification {
    /// Follows `request` from where it is now, or gives the one already
    /// following it.
    pub(crate) fn follow(client: &Client, request: VerificationRequest) -> Self {
        let key = followed_key(client, &request);
        let mut followed = FOLLOWED.lock().unwrap();
        if let Some(already) = followed.get(&key) {
            return already.clone();
        }
        let first = if request.we_started() { Step::Waiting } else { Step::Incoming };
        let verification = Self {
            client: client.clone(),
            request,
            sas: Arc::default(),
            generation: Arc::default(),
            step: watch::Sender::new(first),
        };
        followed.insert(key, verification.clone());
        tokio::spawn(verification.clone().drive());
        verification
    }

    /// Whether it ended, either way.
    pub fn is_over(&self) -> bool {
        matches!(*self.step.borrow(), Step::Done | Step::Cancelled(_))
    }

    /// Who's on the other side.
    pub fn other_user(&self) -> String {
        self.request.other_user_id().to_string()
    }

    /// Between two sessions of ours.
    pub fn is_self_verification(&self) -> bool {
        self.request.is_self_verification()
    }

    pub fn flow_id(&self) -> String {
        self.request.flow_id().to_owned()
    }

    /// The steps: now, then every change.
    pub fn steps(&self) -> watch::Receiver<Step> {
        self.step.subscribe()
    }

    /// Accepts a request that came in.
    pub async fn accept(&self) -> Result<()> {
        self.request.accept_with_methods(emoji_only()).await.map_err(failed)
    }

    /// The emoji match.
    pub async fn confirm(&self) -> Result<()> {
        let sas = self.sas.lock().unwrap().clone();
        match sas {
            Some(sas) => sas.confirm().await.map_err(failed),
            None => Err(Error::Timeline("nothing to confirm yet".into())),
        }
    }

    /// The emoji don't match: someone may be listening in.
    pub async fn mismatch(&self) -> Result<()> {
        let sas = self.sas.lock().unwrap().clone();
        match sas {
            Some(sas) => sas.mismatch().await.map_err(failed),
            None => self.cancel().await,
        }
    }

    /// Stops, or declines one that came in.
    pub async fn cancel(&self) -> Result<()> {
        let sas = self.sas.lock().unwrap().clone();
        match sas {
            Some(sas) => sas.cancel().await.map_err(failed),
            None => self.request.cancel().await.map_err(failed),
        }
    }

    fn set(&self, step: Step) {
        if matches!(step, Step::Done | Step::Cancelled(_)) {
            FOLLOWED.lock().unwrap().remove(&followed_key(&self.client, &self.request));
        }
        self.step.send_if_modified(|now| {
            let changed = *now != step;
            *now = step;
            changed
        });
    }

    /// Walks the request through its states, into emoji.
    async fn drive(self) {
        let mut changes = self.request.changes();
        let mut state = Some(self.request.state());
        loop {
            let Some(now) = state.take() else {
                match changes.next().await {
                    Some(next) => state = Some(next),
                    None => break,
                }
                continue;
            };
            let flow = self.request.flow_id().to_owned();
            match &now {
                VerificationRequestState::Ready { other_device_data, .. } => info!(
                    flow,
                    other = %self.request.other_user_id(),
                    other_device = %other_device_data.device_id(),
                    we_started = self.request.we_started(),
                    "verification ready"
                ),
                VerificationRequestState::Done => info!(flow, "verification done"),
                VerificationRequestState::Cancelled(info) => {
                    info!(flow, reason = info.reason(), by_us = info.cancelled_by_us(), "verification cancelled")
                }
                _ => {}
            }
            match now {
                VerificationRequestState::Created { .. } => self.set(Step::Waiting),
                VerificationRequestState::Requested { .. } => {
                    self.set(if self.request.we_started() { Step::Waiting } else { Step::Incoming })
                }
                VerificationRequestState::Ready { .. } => {
                    self.set(Step::Ready);
                    // The asker starts comparing, as Element's does; if it
                    // doesn't, we do.
                    if !self.request.we_started() {
                        let request = self.request.clone();
                        let this = self.clone();
                        let grace =
                            if request.is_self_verification() { START_GRACE } else { START_GRACE_IN_ROOM };
                        tokio::spawn(async move {
                            tokio::time::sleep(grace).await;
                            if request.is_ready() && this.sas.lock().unwrap().is_none() {
                                this.start_sas().await;
                            }
                        });
                    } else {
                        self.start_sas().await;
                    }
                }
                VerificationRequestState::Transitioned { verification } => {
                    if let Flow::SasV1(sas) = verification {
                        self.follow_sas(sas).await;
                    } else {
                        // A QR code: we don't show or scan those yet.
                        let _ = self.request.cancel().await;
                    }
                }
                VerificationRequestState::Done => self.set(Step::Done),
                VerificationRequestState::Cancelled(info) => {
                    self.set(Step::Cancelled(info.reason().to_owned()));
                }
            }
        }
    }

    async fn start_sas(&self) {
        // The request moves on to it, and `drive` follows it from there.
        match self.request.start_sas().await {
            Ok(Some(_)) => {}
            Ok(None) => info!(flow = self.request.flow_id(), "the other side can't compare emoji"),
            Err(e) => warn!(flow = self.request.flow_id(), "couldn't start comparing emoji: {e}"),
        }
    }

    /// Follows the emoji comparison the request has moved on to. When both
    /// sides start one at once, the one from the side with the smaller user
    /// and device ID wins, and the request moves on again: to theirs, if
    /// ours lost, which then replaces it here.
    async fn follow_sas(&self, sas: SasVerification) {
        let generation = {
            let mut ours = self.sas.lock().unwrap();
            *ours = Some(sas.clone());
            self.generation.fetch_add(1, Ordering::SeqCst) + 1
        };
        // They started it: it waits for us to agree.
        if matches!(sas.state(), SasState::Started { .. })
            && let Err(e) = sas.accept().await
        {
            warn!(flow = self.request.flow_id(), "couldn't accept comparing emoji: {e}");
        }
        let this = self.clone();
        tokio::spawn(async move {
            let mut changes = sas.changes();
            let mut state = Some(sas.state());
            loop {
                let Some(now) = state.take() else {
                    match changes.next().await {
                        Some(next) => state = Some(next),
                        None => break,
                    }
                    continue;
                };
                // Replaced: that one's followed now.
                if this.generation.load(Ordering::SeqCst) != generation {
                    break;
                }
                match now {
                    SasState::KeysExchanged { .. } => {
                        if let Some(emoji) = sas.emoji() {
                            this.set(Step::Emojis(
                                emoji.iter().map(|e| (e.symbol.to_owned(), e.description.to_owned())).collect(),
                            ));
                        }
                    }
                    SasState::Confirmed => this.set(Step::Confirmed),
                    SasState::Done { .. } => {
                        // Whether this side could vouch, which only a session
                        // holding the account's keys can.
                        let encryption = this.client.encryption();
                        let keys = encryption.cross_signing_status().await;
                        let other = sas.other_device();
                        let other_trusted = matches!(
                            encryption.get_device(other.user_id(), other.device_id()).await,
                            Ok(Some(device)) if device.is_verified()
                        );
                        let ours_trusted = matches!(
                            encryption.get_own_device().await,
                            Ok(Some(device)) if device.is_cross_signed_by_owner()
                        );
                        info!(
                            other_device = %other.device_id(),
                            other_trusted,
                            ours_trusted,
                            self_signing_key = keys.as_ref().is_some_and(|k| k.has_self_signing),
                            master_key = keys.as_ref().is_some_and(|k| k.has_master),
                            "emoji matched"
                        );
                        this.set(Step::Done);
                        break;
                    }
                    SasState::Cancelled(info) => {
                        this.set(Step::Cancelled(info.reason().to_owned()));
                        break;
                    }
                    _ => {}
                }
            }
        });
    }
}

/// What we offer: comparing emoji.
fn emoji_only() -> Vec<VerificationMethod> {
    vec![VerificationMethod::SasV1]
}

fn failed(e: impl std::fmt::Display) -> Error {
    Error::Timeline(format!("verification: {e}"))
}

/// The verification still going that `matches`, of those this session
/// follows: asking again gives that one rather than a second request,
/// which the other side would take as a reason to cancel both.
fn ongoing(client: &Client, matches: impl Fn(&Verification) -> bool) -> Option<Verification> {
    let user = client.user_id().map(ToString::to_string).unwrap_or_default();
    let device = client.device_id().map(ToString::to_string).unwrap_or_default();
    FOLLOWED
        .lock()
        .unwrap()
        .iter()
        .filter(|((u, d, _), _)| *u == user && *d == device)
        .map(|(_, v)| v)
        .find(|v| !v.is_over() && !v.request.is_done() && !v.request.is_cancelled() && matches(v))
        .cloned()
}

/// Asks our other sessions to verify this one, or gives the request already
/// going between them.
pub async fn verify_this_session(client: &Client) -> Result<Verification> {
    if let Some(going) = ongoing(client, |v| v.request.is_self_verification()) {
        return Ok(going);
    }
    let user = client.user_id().ok_or(Error::NotLoggedIn)?;
    let identity = client
        .encryption()
        .get_user_identity(user)
        .await
        .map_err(|e| Error::Timeline(e.to_string()))?
        .ok_or_else(|| Error::Timeline("this account has no cross-signing yet".into()))?;
    let request = identity.request_verification_with_methods(emoji_only()).await.map_err(failed)?;
    Ok(Verification::follow(client, request))
}

/// Asks `user_id` to verify with us, in our DM with them (made if there's
/// none), or gives the request already going with them, whichever side
/// asked.
pub async fn verify_user(client: &Client, user_id: &str) -> Result<Verification> {
    let user = matrix_sdk::ruma::UserId::parse(user_id)?;
    if let Some(going) = ongoing(client, |v| !v.request.is_self_verification() && v.request.other_user_id() == user) {
        return Ok(going);
    }
    let identity = client
        .encryption()
        .get_user_identity(&user)
        .await
        .map_err(|e| Error::Timeline(e.to_string()))?
        .ok_or_else(|| Error::Timeline("they haven't set up verification yet".into()))?;
    let request = identity.request_verification_with_methods(emoji_only()).await.map_err(failed)?;
    Ok(Verification::follow(client, request))
}

/// The verification `user_id` asked for, or we asked them for, in the
/// request `flow_id` (a request message's event ID in a chat), while it's
/// still going: to pick up from where it is. None once it's over, or when
/// this session never saw it.
pub async fn resume(client: &Client, user_id: &str, flow_id: &str) -> Result<Option<Verification>> {
    let user = matrix_sdk::ruma::UserId::parse(user_id)?;
    let Some(request) = client.encryption().get_verification_request(&user, flow_id).await else {
        return Ok(None);
    };
    if request.is_done() || request.is_cancelled() || request.is_passive() {
        return Ok(None);
    }
    let verification = Verification::follow(client, request);
    Ok((!verification.is_over()).then_some(verification))
}

/// Whether we've verified `user_id`; none when they have no cross-signing
/// to verify.
pub async fn user_verified(client: &Client, user_id: &str) -> Result<Option<bool>> {
    let user = matrix_sdk::ruma::UserId::parse(user_id)?;
    let identity = client.encryption().get_user_identity(&user).await.map_err(|e| Error::Timeline(e.to_string()))?;
    Ok(identity.map(|i| i.is_verified()))
}

/// Asks our session `device_id` to verify with this one, or gives the
/// request already going between our sessions (one at a time: a second
/// would cancel both).
pub async fn verify_device(client: &Client, device_id: &str) -> Result<Verification> {
    if let Some(going) = ongoing(client, |v| v.request.is_self_verification()) {
        return Ok(going);
    }
    let user = client.user_id().ok_or(Error::NotLoggedIn)?;
    let device = client
        .encryption()
        .get_device(user, device_id.into())
        .await
        .map_err(|e| Error::Timeline(e.to_string()))?
        .ok_or_else(|| Error::Timeline("no such session".into()))?;
    let request = device.request_verification_with_methods(emoji_only()).await.map_err(failed)?;
    Ok(Verification::follow(client, request))
}

/// Hands every verification request sent to us to `incoming`: our other
/// sessions' to-device, and other people's in a room.
pub fn receive(client: &Client, incoming: watch::Sender<Option<Verification>>) {
    use matrix_sdk::ruma::events::key::verification::request::ToDeviceKeyVerificationRequestEvent;
    use matrix_sdk::ruma::events::room::message::{MessageType, OriginalSyncRoomMessageEvent};
    let to_device = incoming.clone();
    client.add_event_handler(move |event: ToDeviceKeyVerificationRequestEvent, client: Client| {
        let incoming = to_device.clone();
        async move {
            if let Some(request) =
                client.encryption().get_verification_request(&event.sender, &event.content.transaction_id).await
            {
                incoming.send_replace(Some(Verification::follow(&client, request)));
            }
        }
    });
    client.add_event_handler(move |event: OriginalSyncRoomMessageEvent, client: Client| {
        let incoming = incoming.clone();
        async move {
            let MessageType::VerificationRequest(content) = &event.content.msgtype else { return };
            // Ours, sent from here, or meant for someone else in the room.
            if Some(event.sender.as_ref()) == client.user_id() || Some(content.to.as_ref()) != client.user_id() {
                return;
            }
            let Some(request) = client.encryption().get_verification_request(&event.sender, &event.event_id).await
            else {
                return;
            };
            // Requests in the history from before are long over.
            if request.is_done() || request.is_cancelled() || request.is_passive() {
                return;
            }
            incoming.send_replace(Some(Verification::follow(&client, request)));
        }
    });
}
