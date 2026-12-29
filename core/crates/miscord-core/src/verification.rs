//! Verifying interactively: both sides compare seven emoji (SAS), as
//! Element does, and each marks the other trusted when they match; or,
//! when the other side can scan one (Element on a phone), we show a QR
//! code for it to scan, with comparing emoji still there to pick. Between
//! our own sessions requests go to-device; with someone else, into our DM
//! with them. [`Verification`] walks either through to the end. Where
//! there's a camera (the app says so with [set_can_scan]) we scan the code
//! the other side shows, too: the app reads it and hands it to
//! [`Verification::scan_qr`].
//!
//! Two requests with the same person at once cancel each other (the crypto
//! library's rule), which happens when both ask before either sees the
//! other's, or when an old request of ours is still open: so asking first
//! takes up a request they already sent and closes old ones of ours, and
//! when two cross anyway, one side asks again (the one with the smaller
//! user ID soon, the other later if nothing came) and the other takes that
//! up by itself, in the same verification.

use std::collections::HashMap;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, LazyLock, Mutex};
use std::time::{Duration, Instant};

use futures_util::StreamExt;
use matrix_sdk::Client;
use matrix_sdk::encryption::verification::{
    QrVerification, QrVerificationData, QrVerificationState, SasState, SasVerification, Verification as Flow, VerificationRequest,
    VerificationRequestState,
};
use matrix_sdk::ruma::events::key::verification::VerificationMethod;
use matrix_sdk::ruma::events::key::verification::cancel::CancelCode;
use matrix_sdk::ruma::{OwnedUserId, UserId};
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
    /// The other side can scan this: a square of `width` modules a side,
    /// row by row, dark where true. Comparing emoji is still there instead,
    /// and, where `can_scan`, scanning the code they show. `they_scan`:
    /// they've a camera for ours, so one of us need only show a code.
    ShowQr { modules: Vec<bool>, width: u32, can_scan: bool, they_scan: bool },
    /// They can show a code for us to scan ([`Verification::scan_qr`]), or
    /// we compare emoji.
    ScanQr,
    /// We scanned their code: waiting for their side to say it worked.
    QrReciprocated,
    /// They scanned our code: confirm once their side says it worked.
    QrScanned,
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
    /// Replaced when two requests crossed and a new one took over.
    request: Arc<Mutex<VerificationRequest>>,
    /// Counts the requests followed, so a replaced one's walk stops.
    request_generation: watch::Sender<u64>,
    /// We're stopping it ourselves, so a cancel is ours, not the library's.
    cancelling: Arc<std::sync::atomic::AtomicBool>,
    sas: Arc<Mutex<Option<SasVerification>>>,
    /// The QR code we show, until they scan it or emoji are picked.
    qr: Arc<Mutex<Option<QrVerification>>>,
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
            request: Arc::new(Mutex::new(request)),
            request_generation: watch::Sender::new(0),
            cancelling: Arc::default(),
            sas: Arc::default(),
            qr: Arc::default(),
            generation: Arc::default(),
            step: watch::Sender::new(first),
        };
        followed.insert(key, verification.clone());
        tokio::spawn(verification.clone().drive(0));
        verification
    }

    fn request(&self) -> VerificationRequest {
        self.request.lock().unwrap().clone()
    }

    /// Goes on with `request` in place of the one that crossed with
    /// theirs, accepting it when they asked.
    async fn take_over(&self, request: VerificationRequest) {
        FOLLOWED.lock().unwrap().insert(followed_key(&self.client, &request), self.clone());
        *self.request.lock().unwrap() = request.clone();
        *self.sas.lock().unwrap() = None;
        *self.qr.lock().unwrap() = None;
        self.cancelling.store(false, Ordering::SeqCst);
        self.generation.fetch_add(1, Ordering::SeqCst);
        self.request_generation.send_modify(|g| *g += 1);
        let generation = *self.request_generation.borrow();
        info!(flow = request.flow_id(), we_started = request.we_started(), "verification asked again");
        self.set(Step::Waiting);
        tokio::spawn(self.clone().drive(generation));
        if !request.we_started()
            && let Err(e) = request.accept_with_methods(our_methods()).await
        {
            warn!(flow = request.flow_id(), "couldn't accept their request: {e}");
        }
    }

    /// Whether it ended, either way.
    pub fn is_over(&self) -> bool {
        matches!(*self.step.borrow(), Step::Done | Step::Cancelled(_))
    }

    /// Who's on the other side.
    pub fn other_user(&self) -> String {
        self.request().other_user_id().to_string()
    }

    /// Between two sessions of ours.
    pub fn is_self_verification(&self) -> bool {
        self.request().is_self_verification()
    }

    pub fn flow_id(&self) -> String {
        self.request().flow_id().to_owned()
    }

    /// The steps: now, then every change.
    pub fn steps(&self) -> watch::Receiver<Step> {
        self.step.subscribe()
    }

    /// Accepts a request that came in.
    pub async fn accept(&self) -> Result<()> {
        self.request().accept_with_methods(our_methods()).await.map_err(failed)
    }

    /// The emoji match, or their side says it scanned our code.
    pub async fn confirm(&self) -> Result<()> {
        let sas = self.sas.lock().unwrap().clone();
        let qr = self.qr.lock().unwrap().clone();
        match (sas, qr) {
            (Some(sas), _) => sas.confirm().await.map_err(failed),
            (None, Some(qr)) if qr.has_been_scanned() => qr.confirm().await.map_err(failed),
            _ => Err(Error::Timeline("nothing to confirm yet".into())),
        }
    }

    /// The emoji don't match, or their side didn't scan our code: someone
    /// may be listening in.
    pub async fn mismatch(&self) -> Result<()> {
        let sas = self.sas.lock().unwrap().clone();
        match sas {
            Some(sas) => {
                self.cancelling.store(true, Ordering::SeqCst);
                sas.mismatch().await.map_err(failed)
            }
            None => self.cancel().await,
        }
    }

    /// Whether the other side shows a code we can scan.
    fn they_show(&self) -> bool {
        CAN_SCAN.load(Ordering::Relaxed)
            && self
                .request()
                .their_supported_methods()
                .is_some_and(|methods| methods.contains(&VerificationMethod::QrCodeShowV1))
    }

    /// Whether the other side can scan a code we show.
    fn they_scan(&self) -> bool {
        self.request()
            .their_supported_methods()
            .is_some_and(|methods| methods.contains(&VerificationMethod::QrCodeScanV1))
    }

    /// The code the other side shows, as the camera read it. An error when
    /// it isn't a verification's code, or another one's: scanning goes on.
    /// When its keys aren't theirs, the verification's stopped, as someone
    /// may be listening in.
    pub async fn scan_qr(&self, code: Vec<u8>) -> Result<()> {
        let data =
            QrVerificationData::from_bytes(code).map_err(|_| Error::Timeline("that isn't a verification code".into()))?;
        match self.request().scan_qr_code(data).await {
            Ok(Some(qr)) => {
                info!(flow = self.request().flow_id(), "scanned their QR code");
                self.follow_qr(qr).await;
                Ok(())
            }
            Ok(None) => Err(Error::Timeline("this verification can't take a code now".into())),
            Err(matrix_sdk::Error::QrCodeScanError(e)) => match *e {
                matrix_sdk::encryption::verification::ScanError::KeyMismatch { .. } => {
                    warn!(flow = self.request().flow_id(), "their QR code's keys aren't theirs");
                    let _ = self.cancel().await;
                    Err(Error::Timeline(
                        "the keys in that code aren't theirs, so verifying stopped: someone may be listening in"
                            .into(),
                    ))
                }
                matrix_sdk::encryption::verification::ScanError::FlowIdMismatch { .. } => {
                    Err(Error::Timeline("that code is for another verification".into()))
                }
                e => Err(failed(e)),
            },
            Err(e) => Err(failed(e)),
        }
    }

    /// Compares emoji in place of the QR code we're showing.
    pub async fn compare_emoji(&self) -> Result<()> {
        match self.request().start_sas().await.map_err(failed)? {
            Some(_) => Ok(()),
            None => Err(Error::Timeline("the other side can't compare emoji".into())),
        }
    }

    /// Stops, or declines one that came in.
    pub async fn cancel(&self) -> Result<()> {
        self.cancelling.store(true, Ordering::SeqCst);
        let sas = self.sas.lock().unwrap().clone();
        let qr = self.qr.lock().unwrap().clone();
        match (sas, qr) {
            (Some(sas), _) => sas.cancel().await.map_err(failed),
            (None, Some(qr)) => qr.cancel().await.map_err(failed),
            (None, None) => self.request().cancel().await.map_err(failed),
        }
    }

    fn set(&self, step: Step) {
        if matches!(step, Step::Done | Step::Cancelled(_)) {
            FOLLOWED.lock().unwrap().remove(&followed_key(&self.client, &self.request()));
        }
        self.step.send_if_modified(|now| {
            let changed = *now != step;
            *now = step;
            changed
        });
    }

    /// Walks the request through its states, into emoji, until another
    /// takes its place (`generation` counts those).
    async fn drive(self, generation: u64) {
        let request = self.request();
        let mut replaced = self.request_generation.subscribe();
        let mut changes = request.changes();
        let mut state = Some(request.state());
        loop {
            if *replaced.borrow() != generation {
                break;
            }
            let Some(now) = state.take() else {
                tokio::select! {
                    next = changes.next() => match next {
                        Some(next) => state = Some(next),
                        None => break,
                    },
                    _ = replaced.changed() => {}
                }
                continue;
            };
            let flow = request.flow_id().to_owned();
            match &now {
                VerificationRequestState::Ready { other_device_data, .. } => info!(
                    flow,
                    other = %request.other_user_id(),
                    other_device = %other_device_data.device_id(),
                    we_started = request.we_started(),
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
                    self.set(if request.we_started() { Step::Waiting } else { Step::Incoming })
                }
                VerificationRequestState::Ready { .. } => {
                    self.set(Step::Ready);
                    // A QR code when they can scan one: the request moves on
                    // to it, and emoji wait for one side to pick them.
                    if self.show_qr().await {
                        continue;
                    }
                    // Theirs to scan: nothing starts until we pick that or emoji.
                    if self.they_show() {
                        self.set(Step::ScanQr);
                        continue;
                    }
                    // The asker starts comparing, as Element's does; if it
                    // doesn't, we do.
                    if !request.we_started() {
                        let request = request.clone();
                        let this = self.clone();
                        let grace = if request.is_self_verification() { START_GRACE } else { START_GRACE_IN_ROOM };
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
                    match verification {
                        Flow::SasV1(sas) => self.follow_sas(sas).await,
                        Flow::QrV1(qr) => self.follow_qr(qr).await,
                        // Nothing else is offered.
                        _ => {
                            let _ = request.cancel().await;
                        }
                    }
                }
                VerificationRequestState::Done => self.set(Step::Done),
                VerificationRequestState::Cancelled(info) => {
                    let ours = self.cancelling.load(Ordering::SeqCst);
                    let by_user = *info.cancel_code() == CancelCode::User;
                    if request.is_self_verification() || ours || !by_user {
                        self.set(Step::Cancelled(info.reason().to_owned()));
                    } else if info.cancelled_by_us() {
                        // Not us: the library, as another request with them
                        // came in. Asked again in this one.
                        self.set(Step::Waiting);
                        crossed(&self.client, request.other_user_id(), Some(self.clone()), None, true);
                    } else {
                        // They stopped it, maybe as ours crossed one of
                        // theirs: if they ask now, that's taken up here.
                        self.set(Step::Cancelled(info.reason().to_owned()));
                        crossed(&self.client, request.other_user_id(), Some(self.clone()), None, false);
                    }
                }
            }
        }
    }

    /// Shows a QR code when the other side can scan one: whether it did.
    async fn show_qr(&self) -> bool {
        match self.request().generate_qr_code().await {
            Ok(Some(_)) => true,
            Ok(None) => false,
            Err(e) => {
                warn!(flow = self.request().flow_id(), "couldn't make a QR code: {e}");
                false
            }
        }
    }

    /// Follows the QR code we show, until they scan it and we confirm, or
    /// emoji take its place.
    async fn follow_qr(&self, qr: QrVerification) {
        let generation = {
            *self.qr.lock().unwrap() = Some(qr.clone());
            self.generation.fetch_add(1, Ordering::SeqCst) + 1
        };
        let this = self.clone();
        tokio::spawn(async move {
            let mut changes = qr.changes();
            let mut state = Some(qr.state());
            loop {
                let Some(now) = state.take() else {
                    match changes.next().await {
                        Some(next) => state = Some(next),
                        None => break,
                    }
                    continue;
                };
                // Emoji were picked: they're followed now.
                if this.generation.load(Ordering::SeqCst) != generation {
                    break;
                }
                match now {
                    QrVerificationState::Started => {
                        match qr.to_bytes().ok().and_then(|data| crate::auth::qr_modules(&data)) {
                            Some((modules, width)) => {
                                this.set(Step::ShowQr {
                                    modules,
                                    width,
                                    can_scan: this.they_show(),
                                    they_scan: this.they_scan(),
                                })
                            }
                            None => {
                                warn!(flow = this.request().flow_id(), "couldn't draw the QR code: comparing emoji");
                                this.start_sas().await;
                            }
                        }
                    }
                    QrVerificationState::Scanned => this.set(Step::QrScanned),
                    QrVerificationState::Confirmed => this.set(Step::Confirmed),
                    // Only the side that scans gets here.
                    QrVerificationState::Reciprocated => this.set(Step::QrReciprocated),
                    QrVerificationState::Done { .. } => {
                        info!(flow = this.request().flow_id(), "QR code scanned and confirmed");
                        this.set(Step::Done);
                        break;
                    }
                    QrVerificationState::Cancelled(info) => {
                        this.set(Step::Cancelled(info.reason().to_owned()));
                        break;
                    }
                }
            }
        });
    }

    async fn start_sas(&self) {
        // The request moves on to it, and `drive` follows it from there.
        match self.request().start_sas().await {
            Ok(Some(_)) => {}
            Ok(None) => info!(flow = self.request().flow_id(), "the other side can't compare emoji"),
            Err(e) => warn!(flow = self.request().flow_id(), "couldn't start comparing emoji: {e}"),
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
            *self.qr.lock().unwrap() = None;
            self.generation.fetch_add(1, Ordering::SeqCst) + 1
        };
        // They started it: it waits for us to agree.
        if matches!(sas.state(), SasState::Started { .. })
            && let Err(e) = sas.accept().await
        {
            warn!(flow = self.request().flow_id(), "couldn't accept comparing emoji: {e}");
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

/// Whether this device has a camera to scan codes with, as the app says.
static CAN_SCAN: AtomicBool = AtomicBool::new(false);

/// Whether this device can scan QR codes: requests from now on offer it.
pub fn set_can_scan(can: bool) {
    CAN_SCAN.store(can, Ordering::Relaxed);
}

/// What we offer: comparing emoji, showing a QR code for the other side to
/// scan, and scanning theirs where there's a camera.
fn our_methods() -> Vec<VerificationMethod> {
    let mut methods = vec![VerificationMethod::SasV1, VerificationMethod::QrCodeShowV1, VerificationMethod::ReciprocateV1];
    if CAN_SCAN.load(Ordering::Relaxed) {
        methods.push(VerificationMethod::QrCodeScanV1);
    }
    methods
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
        .find(|v| !v.is_over() && !v.request().is_done() && !v.request().is_cancelled() && matches(v))
        .cloned()
}

/// Asks our other sessions to verify this one, or gives the request already
/// going between them.
pub async fn verify_this_session(client: &Client) -> Result<Verification> {
    if let Some(going) = ongoing(client, |v| v.request().is_self_verification()) {
        return Ok(going);
    }
    let user = client.user_id().ok_or(Error::NotLoggedIn)?;
    let identity = client
        .encryption()
        .get_user_identity(user)
        .await
        .map_err(|e| Error::Timeline(e.to_string()))?
        .ok_or_else(|| Error::Timeline("this account has no cross-signing yet".into()))?;
    let request = identity.request_verification_with_methods(our_methods()).await.map_err(failed)?;
    Ok(Verification::follow(client, request))
}

/// Asks `user_id` to verify with us, in our DM with them (made if there's
/// none), or gives the request already going with them, whichever side
/// asked: one they sent is accepted, as asking means wanting to. Old
/// requests of ours still open are closed first, or theirs would cancel
/// both on seeing the new one.
pub async fn verify_user(client: &Client, user_id: &str) -> Result<Verification> {
    let user = UserId::parse(user_id)?;
    if let Some(going) = ongoing(client, |v| !v.request().is_self_verification() && v.request().other_user_id() == user)
    {
        if *going.step.borrow() == Step::Incoming {
            going.accept().await?;
        }
        return Ok(going);
    }
    for request in open_requests(client, &user).await {
        if !request.we_started() && !request.is_passive() && !request.is_ready() {
            let theirs = Verification::follow(client, request);
            theirs.accept().await?;
            return Ok(theirs);
        }
        info!(flow = request.flow_id(), "closing an old verification request first");
        let _ = request.cancel().await;
    }
    let request = ask(client, &user).await?;
    Ok(Verification::follow(client, request))
}

/// Sends a request to `user`, in our DM with them.
async fn ask(client: &Client, user: &UserId) -> Result<VerificationRequest> {
    let identity = client
        .encryption()
        .get_user_identity(user)
        .await
        .map_err(|e| Error::Timeline(e.to_string()))?
        .ok_or_else(|| Error::Timeline("they haven't set up verification yet".into()))?;
    let request = identity.request_verification_with_methods(our_methods()).await.map_err(failed)?;
    info!(flow = request.flow_id(), "asked to verify");
    seen(client, user, request.flow_id());
    Ok(request)
}

/// Our user and device, and the person: whose requests are whose.
type Pair = (String, String, OwnedUserId);

fn pair(client: &Client, other: &UserId) -> Pair {
    (
        client.user_id().map(ToString::to_string).unwrap_or_default(),
        client.device_id().map(ToString::to_string).unwrap_or_default(),
        other.to_owned(),
    )
}

/// The requests seen with each person, newest last: to find the ones still
/// open, which the library doesn't list.
static SEEN: LazyLock<Mutex<HashMap<Pair, Vec<String>>>> = LazyLock::new(Mutex::default);

fn seen(client: &Client, other: &UserId, flow: &str) {
    let mut seen = SEEN.lock().unwrap();
    let flows = seen.entry(pair(client, other)).or_default();
    if !flows.iter().any(|f| f == flow) {
        flows.push(flow.to_owned());
        if flows.len() > 20 {
            flows.remove(0);
        }
    }
}

/// The requests with `other` not over yet, as far as we've seen.
async fn open_requests(client: &Client, other: &UserId) -> Vec<VerificationRequest> {
    let flows = SEEN.lock().unwrap().get(&pair(client, other)).cloned().unwrap_or_default();
    let mut open = Vec::new();
    for flow in flows {
        if let Some(request) = client.encryption().get_verification_request(other, &flow).await
            && !request.is_done()
            && !request.is_cancelled()
        {
            open.push(request);
        }
    }
    open
}

/// The verification with `other` this session follows, not done: ours
/// first.
fn followed_with(client: &Client, other: &UserId) -> Option<Verification> {
    let user = client.user_id().map(ToString::to_string).unwrap_or_default();
    let device = client.device_id().map(ToString::to_string).unwrap_or_default();
    let followed = FOLLOWED.lock().unwrap();
    let mut with = followed
        .iter()
        .filter(|((u, d, _), v)| {
            *u == user && *d == device && !v.is_self_verification() && v.request().other_user_id() == other
        })
        .map(|(_, v)| v.clone())
        .filter(|v| *v.step.borrow() != Step::Done)
        .collect::<Vec<_>>();
    with.sort_by_key(|v| !v.request().we_started());
    with.into_iter().next()
}

/// Two requests with someone that cancelled each other, waiting for one
/// side to ask again.
struct Crossed {
    since: Instant,
    /// The verification on screen that goes on with the new request.
    into: Option<Verification>,
    /// Where a new one goes when nothing's on screen.
    incoming: Option<watch::Sender<Option<Verification>>>,
    /// We ask again ourselves if theirs doesn't come.
    asking: bool,
    /// Taken up, by our asking or theirs coming.
    settled: bool,
    /// How many times it crossed lately: three and we stop.
    tries: u32,
}

static CROSSED: LazyLock<Mutex<HashMap<Pair, Crossed>>> = LazyLock::new(Mutex::default);

/// How long after crossing a request from them is taken up by itself.
const CROSSED_FOR: Duration = Duration::from_secs(60);
/// When we ask again: the side with the smaller user ID soon, the other
/// only if nothing came (an app that doesn't ask again, say), each long
/// enough for the cancels to reach the other side first.
const ASK_AGAIN_SOON: Duration = Duration::from_secs(3);
const ASK_AGAIN_LATER: Duration = Duration::from_secs(20);
const MOST_TRIES: u32 = 3;

/// Requests with `other` crossed (or they stopped ours, `ask_again` false):
/// a request from them within [`CROSSED_FOR`] goes on in `into`, accepted,
/// and with `ask_again` we ask again ourselves if theirs doesn't come.
fn crossed(
    client: &Client,
    other: &UserId,
    into: Option<Verification>,
    incoming: Option<watch::Sender<Option<Verification>>>,
    ask_again: bool,
) {
    let key = pair(client, other);
    let mut all = CROSSED.lock().unwrap();
    let since = match all.get_mut(&key) {
        Some(c) if c.since.elapsed() < CROSSED_FOR && !c.settled => {
            if c.into.is_none() {
                c.into = into;
            }
            if c.incoming.is_none() {
                c.incoming = incoming;
            }
            if !ask_again || c.asking {
                return;
            }
            c.asking = true;
            c.since
        }
        previous => {
            let tries = previous.filter(|c| c.since.elapsed() < CROSSED_FOR * 3).map_or(0, |c| c.tries) + 1;
            if tries > MOST_TRIES {
                warn!(other = %other, "verification requests keep crossing; stopping");
                all.remove(&key);
                if let Some(v) = into {
                    v.set(Step::Cancelled("You both asked at the same time. Try again, one of you.".into()));
                }
                return;
            }
            let since = Instant::now();
            info!(other = %other, ask_again, tries, "verification requests crossed");
            all.insert(key.clone(), Crossed { since, into, incoming, asking: ask_again, settled: false, tries });
            if !ask_again {
                return;
            }
            since
        }
    };
    drop(all);
    let first = client.user_id().is_none_or(|me| me.as_str() < other.as_str());
    let wait = if first { ASK_AGAIN_SOON } else { ASK_AGAIN_LATER };
    let client = client.clone();
    let other = other.to_owned();
    tokio::spawn(async move {
        tokio::time::sleep(wait).await;
        let (into, incoming) = {
            let mut all = CROSSED.lock().unwrap();
            match all.get_mut(&key) {
                Some(c) if c.since == since && !c.settled => {
                    c.settled = true;
                    (c.into.clone(), c.incoming.clone())
                }
                _ => return,
            }
        };
        for old in open_requests(&client, &other).await {
            let _ = old.cancel().await;
        }
        match ask(&client, &other).await {
            Ok(request) => match into {
                Some(v) => v.take_over(request).await,
                None => {
                    let v = Verification::follow(&client, request);
                    if let Some(incoming) = incoming {
                        incoming.send_replace(Some(v));
                    }
                }
            },
            Err(e) => {
                warn!("couldn't ask to verify again: {e}");
                if let Some(v) = into {
                    v.set(Step::Cancelled(e.to_string()));
                }
            }
        }
    });
}

/// A request from `other` while their last crossed ours: taken up in the
/// verification on screen, or given back when there's none waiting.
async fn take_up(client: &Client, other: &UserId, request: VerificationRequest) -> Option<VerificationRequest> {
    let into = {
        let mut all = CROSSED.lock().unwrap();
        match all.get_mut(&pair(client, other)) {
            Some(c) if c.since.elapsed() < CROSSED_FOR && !c.settled => {
                c.settled = true;
                (c.into.clone(), c.incoming.clone())
            }
            _ => return Some(request),
        }
    };
    match into {
        (Some(v), _) => v.take_over(request).await,
        (None, incoming) => {
            let v = Verification::follow(client, request);
            if let Err(e) = v.accept().await {
                warn!("couldn't accept their request: {e}");
            }
            if let Some(incoming) = incoming {
                incoming.send_replace(Some(v));
            }
        }
    }
    None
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
    if let Some(going) = ongoing(client, |v| v.request().is_self_verification()) {
        return Ok(going);
    }
    let user = client.user_id().ok_or(Error::NotLoggedIn)?;
    let device = client
        .encryption()
        .get_device(user, device_id.into())
        .await
        .map_err(|e| Error::Timeline(e.to_string()))?
        .ok_or_else(|| Error::Timeline("no such session".into()))?;
    let request = device.request_verification_with_methods(our_methods()).await.map_err(failed)?;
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
            let MessageType::VerificationRequest(content) = &event.content.msgtype else {
                return;
            };
            let Some(me) = client.user_id().map(ToOwned::to_owned) else {
                return;
            };
            // Ours (from here or another session of ours) to them, or theirs
            // to us; not meant for someone else in the room.
            let other = if event.sender == me {
                content.to.clone()
            } else if content.to == me {
                event.sender.clone()
            } else {
                return;
            };
            seen(&client, &other, event.event_id.as_str());
            if event.sender == me {
                return;
            }
            let Some(request) = client.encryption().get_verification_request(&event.sender, &event.event_id).await
            else {
                return;
            };
            if let VerificationRequestState::Cancelled(info) = request.state() {
                // Cancelled as it came, by the library, as another request
                // with them was open: one side asks again.
                let age = matrix_sdk::ruma::MilliSecondsSinceUnixEpoch::now().get() - event.origin_server_ts.get();
                if info.cancelled_by_us() && *info.cancel_code() == CancelCode::User && age < 120_000u32.into() {
                    crossed(&client, &other, followed_with(&client, &other), Some(incoming), true);
                }
                return;
            }
            // Requests in the history from before are long over.
            if request.is_done() || request.is_passive() {
                return;
            }
            if let Some(request) = take_up(&client, &other, request).await {
                incoming.send_replace(Some(Verification::follow(&client, request)));
            }
        }
    });
}
