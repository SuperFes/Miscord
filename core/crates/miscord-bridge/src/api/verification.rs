//! Verifying sessions by comparing emoji or showing a QR code, for Dart.

use flutter_rust_bridge::frb;
use miscord_core::verification::{Step, Verification};

use crate::api::client::{on_runtime, MiscordClient, RUNTIME};
use crate::frb_generated::StreamSink;

/// One of the seven emoji to compare.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct VerificationEmoji {
    pub symbol: String,
    /// Its name, as the other side shows it ("Dog").
    pub name: String,
}

/// Where a verification is.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum VerificationStep {
    /// We asked; waiting for the other side to accept.
    Waiting,
    /// They asked us: accept, or cancel to decline.
    Incoming,
    /// Both ready; the emoji are on their way.
    Ready,
    /// The other side can scan this: `width` modules a side, row by row,
    /// dark where true. Comparing emoji is still there instead, and, where
    /// `can_scan`, scanning the code they show. `they_scan`: they've a
    /// camera for ours.
    ShowQr { modules: Vec<bool>, width: u32, can_scan: bool, they_scan: bool },
    /// They can show a code for us to scan, or we compare emoji.
    ScanQr,
    /// We scanned their code: waiting for their side to say it worked.
    QrReciprocated,
    /// They scanned our code: confirm once their side says it worked.
    QrScanned,
    /// Compare these with the other side's.
    Emojis(Vec<VerificationEmoji>),
    /// We said they match; waiting for the other side.
    Confirmed,
    Done,
    /// Ended without verifying, and why.
    Cancelled(String),
}

impl From<Step> for VerificationStep {
    fn from(step: Step) -> Self {
        match step {
            Step::Waiting => Self::Waiting,
            Step::Incoming => Self::Incoming,
            Step::Ready => Self::Ready,
            Step::ShowQr { modules, width, can_scan, they_scan } => {
                Self::ShowQr { modules, width, can_scan, they_scan }
            }
            Step::ScanQr => Self::ScanQr,
            Step::QrReciprocated => Self::QrReciprocated,
            Step::QrScanned => Self::QrScanned,
            Step::Emojis(emoji) => Self::Emojis(
                emoji
                    .into_iter()
                    .map(|(symbol, name)| VerificationEmoji { symbol, name })
                    .collect(),
            ),
            Step::Confirmed => Self::Confirmed,
            Step::Done => Self::Done,
            Step::Cancelled(why) => Self::Cancelled(why),
        }
    }
}

/// A session that signed in to our account since we last looked.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct NewSession {
    pub device_id: String,
    /// What it calls itself, such as "Element on Android".
    pub name: Option<String>,
}

/// A verification under way.
#[frb(opaque)]
pub struct SessionVerification {
    inner: Verification,
}

impl SessionVerification {
    /// Stream its steps: now, then every change, until it's over.
    #[frb(sync)]
    pub fn steps(&self, sink: StreamSink<VerificationStep>) {
        let mut steps = self.inner.steps();
        RUNTIME.spawn(async move {
            loop {
                let step = steps.borrow_and_update().clone();
                let over = matches!(step, Step::Done | Step::Cancelled(_));
                if sink.add(step.into()).is_err() || over || steps.changed().await.is_err() {
                    break;
                }
            }
        });
    }

    /// Between two sessions of ours.
    #[frb(sync)]
    pub fn is_self_verification(&self) -> bool {
        self.inner.is_self_verification()
    }

    /// Who's on the other side.
    #[frb(sync)]
    pub fn other_user(&self) -> String {
        self.inner.other_user()
    }

    /// Which request it is: the same for every look at it.
    #[frb(sync)]
    pub fn flow_id(&self) -> String {
        self.inner.flow_id()
    }

    pub async fn accept(&self) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        on_runtime(async move { inner.accept().await }).await?;
        Ok(())
    }

    /// Compares emoji in place of the QR code shown.
    pub async fn compare_emoji(&self) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        on_runtime(async move { inner.compare_emoji().await }).await?;
        Ok(())
    }

    /// The code the other side shows, as the camera read it: an error when
    /// it isn't theirs (scanning goes on), or, said so, when its keys aren't
    /// theirs and verifying stopped.
    pub async fn scan_qr(&self, code: Vec<u8>) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        on_runtime(async move { inner.scan_qr(code).await }).await?;
        Ok(())
    }

    /// The emoji match, or their side says it scanned our code.
    pub async fn confirm(&self) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        on_runtime(async move { inner.confirm().await }).await?;
        Ok(())
    }

    /// The emoji don't match, or their side didn't scan our code.
    pub async fn mismatch(&self) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        on_runtime(async move { inner.mismatch().await }).await?;
        Ok(())
    }

    /// Stops, or declines one that came in.
    pub async fn cancel(&self) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        on_runtime(async move { inner.cancel().await }).await?;
        Ok(())
    }
}

impl MiscordClient {
    /// Whether the server holds other keys for this session than it has, so
    /// no other session will trust it again: it should sign in anew.
    pub async fn keys_changed(&self) -> bool {
        let session = self.session();
        on_runtime(async move { session.keys_changed().await })
            .await
            .unwrap_or_else(|e| {
                tracing::debug!("couldn't compare this session's keys: {e}");
                false
            })
    }

    /// Whether this session can vouch for our others: only one holding the
    /// account's keys can, so matching emoji with it verifies them.
    pub async fn can_vouch(&self) -> bool {
        let session = self.session();
        on_runtime(async move { session.can_vouch().await }).await
    }

    /// Asks our other sessions to verify this one.
    pub async fn verify_this_session(&self) -> anyhow::Result<SessionVerification> {
        let session = self.session();
        let inner = on_runtime(async move { session.verify_this_session().await }).await?;
        Ok(SessionVerification { inner })
    }

    /// Asks `user_id` to verify with us, in our DM with them.
    pub async fn verify_user(&self, user_id: String) -> anyhow::Result<SessionVerification> {
        let session = self.session();
        let inner = on_runtime(async move { session.verify_user(&user_id).await }).await?;
        Ok(SessionVerification { inner })
    }

    /// The verification in request `flow_id` (a request message's event ID)
    /// with `user_id`, while it's still going; null once it's over.
    pub async fn resume_verification(
        &self,
        user_id: String,
        flow_id: String,
    ) -> anyhow::Result<Option<SessionVerification>> {
        let session = self.session();
        let inner = on_runtime(async move { session.resume_verification(&user_id, &flow_id).await }).await?;
        Ok(inner.map(|inner| SessionVerification { inner }))
    }

    /// Whether we've verified `user_id`; null when they have nothing to verify.
    pub async fn user_verified(&self, user_id: String) -> anyhow::Result<Option<bool>> {
        let session = self.session();
        Ok(on_runtime(async move { session.user_verified(&user_id).await }).await?)
    }

    /// Asks our session `device_id` to verify with this one.
    pub async fn verify_session(&self, device_id: String) -> anyhow::Result<SessionVerification> {
        let session = self.session();
        let inner = on_runtime(async move { session.verify_session(&device_id).await }).await?;
        Ok(SessionVerification { inner })
    }

    /// Stream the sessions that signed in to our account and aren't
    /// verified yet: now, then every change.
    #[frb(sync)]
    pub fn watch_new_sessions(&self, sink: StreamSink<Vec<NewSession>>) {
        let mut feed = self.session().new_sessions();
        RUNTIME.spawn(async move {
            loop {
                let sessions: Vec<NewSession> = feed
                    .borrow_and_update()
                    .iter()
                    .map(|s| NewSession { device_id: s.device_id.clone(), name: s.name.clone() })
                    .collect();
                if sink.add(sessions).is_err() || feed.changed().await.is_err() {
                    break;
                }
            }
        });
    }

    /// Stops telling us about `device_id`.
    #[frb(sync)]
    pub fn dismiss_new_session(&self, device_id: String) {
        self.session().dismiss_new_session(&device_id);
    }

    /// Stream the verifications our other sessions ask for, as they come.
    #[frb(sync)]
    pub fn watch_verification_requests(&self, sink: StreamSink<SessionVerification>) {
        let mut requests = self.session().verification_requests();
        // Only new ones: an old request is long gone.
        requests.mark_unchanged();
        RUNTIME.spawn(async move {
            while requests.changed().await.is_ok() {
                let Some(inner) = requests.borrow_and_update().clone() else { continue };
                if sink.add(SessionVerification { inner }).is_err() {
                    break;
                }
            }
        });
    }
}

/// Whether this device has a camera to scan QR codes with: verifications
/// from now on offer to scan the other side's.
#[frb(sync)]
pub fn set_can_scan_qr(can: bool) {
    miscord_core::verification::set_can_scan(can);
}
