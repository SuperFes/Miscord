//! Signing in: what a homeserver offers, and OAuth 2.0 login in the browser.

use std::path::Path;
use std::sync::Mutex;

use flutter_rust_bridge::frb;
use miscord_core::auth::{self, LoginCanceller, OAuthLogin, QrCheckCode, QrLogin, SsoLogin};

use crate::api::client::{MiscordClient, RUNTIME, on_runtime, register as register_session};
use crate::frb_generated::StreamSink;

/// How a homeserver lets people sign in.
#[derive(Debug, Clone)]
pub struct LoginOptions {
    /// The homeserver's URL, after discovery from a server name.
    pub homeserver: String,
    /// In the browser, through the server's OAuth 2.0 provider.
    pub oauth: bool,
    /// That provider creates accounts too.
    pub oauth_register: bool,
    /// Username and password.
    pub password: bool,
    /// Single sign-on in the browser, for servers without OAuth 2.0.
    pub sso: bool,
    /// Identity providers single sign-on can start at; empty for the
    /// server's own page.
    pub sso_providers: Vec<SsoProvider>,
    /// Signing in with a QR code shown to a device already signed in.
    pub qr: bool,
}

/// One of the identity providers a server's single sign-on offers.
#[derive(Debug, Clone)]
pub struct SsoProvider {
    pub id: String,
    pub name: String,
}

/// Asks `server` (a name like `matrix.org`, or a URL) how to sign in.
pub async fn login_options(server: String) -> anyhow::Result<LoginOptions> {
    let options = on_runtime(async move { auth::login_options(&server).await }).await?;
    Ok(LoginOptions {
        homeserver: options.homeserver,
        oauth: options.oauth,
        oauth_register: options.oauth_register,
        password: options.password,
        sso: options.sso,
        sso_providers: options.sso_providers.into_iter().map(|p| SsoProvider { id: p.id, name: p.name }).collect(),
        qr: options.qr,
    })
}

/// Starts signing in through the browser, or with `create` making an
/// account there: open [`PendingLogin::url`], then call
/// [`PendingLogin::finish`]. Save [`MiscordClient::session_json`] after.
pub async fn start_oauth_login(
    data_dir: String,
    homeserver: String,
    create: bool,
    store_passphrase: Option<String>,
) -> anyhow::Result<PendingLogin> {
    let dir = data_dir.clone();
    let login = on_runtime(async move {
        OAuthLogin::start(Path::new(&dir), &homeserver, create, store_passphrase.as_deref()).await
    })
    .await?;
    Ok(PendingLogin {
        data_dir,
        url: login.url().to_owned(),
        canceller: Mutex::new(Some(login.canceller())),
        login: Mutex::new(Some(Browser::OAuth(login))),
    })
}

/// Starts single sign-on in the browser, at `provider` if given: open
/// [`PendingLogin::url`], then call [`PendingLogin::finish`].
pub async fn start_sso_login(
    data_dir: String,
    homeserver: String,
    provider: Option<String>,
    store_passphrase: Option<String>,
) -> anyhow::Result<PendingLogin> {
    let dir = data_dir.clone();
    let login = on_runtime(async move {
        SsoLogin::start(Path::new(&dir), &homeserver, provider.as_deref(), store_passphrase.as_deref()).await
    })
    .await?;
    Ok(PendingLogin {
        data_dir,
        url: login.url().to_owned(),
        canceller: Mutex::new(Some(login.canceller())),
        login: Mutex::new(Some(Browser::Sso(login))),
    })
}

/// What signing up takes on a server without OAuth 2.0.
#[derive(Debug, Clone)]
pub struct Registration {
    /// It takes new accounts at all.
    pub open: bool,
    /// Miscord can do every step; otherwise it's the server's website.
    pub here: bool,
    /// Policies to agree to.
    pub terms: Vec<Policy>,
}

#[derive(Debug, Clone)]
pub struct Policy {
    pub name: String,
    pub url: String,
}

/// Asks `server` what signing up takes.
pub async fn registration(server: String) -> anyhow::Result<Registration> {
    let r = on_runtime(async move { auth::registration(&server).await }).await?;
    Ok(Registration {
        open: r.open,
        here: r.here,
        terms: r.terms.into_iter().map(|(name, url)| Policy { name, url }).collect(),
    })
}

/// Creates an account on a server without OAuth 2.0, agreeing to its
/// terms, and signs in. Save [`MiscordClient::session_json`] after.
pub async fn register(
    data_dir: String,
    homeserver: String,
    username: String,
    password: String,
    store_passphrase: Option<String>,
) -> anyhow::Result<MiscordClient> {
    let dir = data_dir.clone();
    let session = on_runtime(async move {
        auth::register(Path::new(&dir), &homeserver, &username, &password, store_passphrase.as_deref()).await
    })
    .await?;
    Ok(MiscordClient::new(register_session(&data_dir, session)))
}

/// Which way a browser sign-in goes.
enum Browser {
    OAuth(OAuthLogin),
    Sso(SsoLogin),
}

/// A browser sign-in in progress.
#[frb(opaque)]
pub struct PendingLogin {
    data_dir: String,
    url: String,
    login: Mutex<Option<Browser>>,
    canceller: Mutex<Option<LoginCanceller>>,
}

impl PendingLogin {
    /// The page to open in the browser.
    #[frb(sync)]
    pub fn url(&self) -> String {
        self.url.clone()
    }

    /// Finishes signing in. On desktop this waits until the browser comes
    /// back; on Android pass the URL the app was opened with.
    pub async fn finish(&self, redirect: Option<String>) -> anyhow::Result<MiscordClient> {
        let login = self.login.lock().unwrap().take().ok_or_else(|| anyhow::anyhow!("sign-in already ended"))?;
        let session = on_runtime(async move {
            match login {
                Browser::OAuth(login) => login.finish(redirect.as_deref()).await,
                Browser::Sso(login) => login.finish(redirect.as_deref()).await,
            }
        })
        .await?;
        Ok(MiscordClient::new(register_session(&self.data_dir, session)))
    }

    /// Gives up, including while [`PendingLogin::finish`] waits.
    pub async fn cancel(&self) {
        if let Some(canceller) = self.canceller.lock().unwrap().take() {
            canceller.cancel();
        }
        let login = self.login.lock().unwrap().take();
        if let Some(Browser::OAuth(login)) = login {
            on_runtime(login.abort()).await;
        }
    }
}

/// Where signing in by QR code has got.
#[derive(Debug, Clone)]
pub enum QrStep {
    /// Scan this with a device already signed in: `width` modules a side,
    /// row by row, dark where true.
    Show { modules: Vec<bool>, width: u32 },
    /// It was scanned: type the two digits the other device shows.
    EnterCheckCode,
    /// We scanned the other device's code: it asks for these two digits.
    ShowCheckCode { code: u8 },
    /// Waiting for the other device to approve this one.
    WaitingForApproval { user_code: String },
    /// Bringing over keys and verification.
    SyncingSecrets,
    /// Signed in: take the client with [`PendingQrLogin::client`].
    Done,
}

impl From<auth::QrStep> for QrStep {
    fn from(step: auth::QrStep) -> Self {
        match step {
            auth::QrStep::Show { modules, width } => Self::Show { modules, width },
            auth::QrStep::EnterCheckCode => Self::EnterCheckCode,
            auth::QrStep::ShowCheckCode { code } => Self::ShowCheckCode { code },
            auth::QrStep::WaitingForApproval { user_code } => Self::WaitingForApproval { user_code },
            auth::QrStep::SyncingSecrets => Self::SyncingSecrets,
            auth::QrStep::Done => Self::Done,
        }
    }
}

/// Signing in by showing a QR code to a device already signed in.
#[frb(opaque)]
pub struct PendingQrLogin {
    data_dir: String,
    login: Mutex<Option<QrLogin>>,
    checker: QrCheckCode,
    task: Mutex<Option<tokio::task::JoinHandle<()>>>,
    client: std::sync::Arc<Mutex<Option<MiscordClient>>>,
}

/// Prepares signing in by QR code on `homeserver` (it needs OAuth 2.0);
/// then [`PendingQrLogin::run`].
pub async fn start_qr_login(
    data_dir: String,
    homeserver: String,
    store_passphrase: Option<String>,
) -> anyhow::Result<PendingQrLogin> {
    let dir = data_dir.clone();
    let login =
        on_runtime(async move { QrLogin::start(Path::new(&dir), &homeserver, store_passphrase.as_deref()).await })
            .await?;
    Ok(PendingQrLogin {
        data_dir,
        checker: login.checker(),
        login: Mutex::new(Some(login)),
        task: Mutex::new(None),
        client: Default::default(),
    })
}

/// Prepares signing in from the code a device already signed in shows,
/// scanned here as `code`'s bytes; the code names the server. Then
/// [`PendingQrLogin::run`].
pub async fn start_scanned_qr_login(
    data_dir: String,
    code: Vec<u8>,
    store_passphrase: Option<String>,
) -> anyhow::Result<PendingQrLogin> {
    let dir = data_dir.clone();
    let login = on_runtime(async move {
        QrLogin::start_scanned(Path::new(&dir), &code, store_passphrase.as_deref()).await
    })
    .await?;
    Ok(PendingQrLogin {
        data_dir,
        checker: login.checker(),
        login: Mutex::new(Some(login)),
        task: Mutex::new(None),
        client: Default::default(),
    })
}

impl PendingQrLogin {
    /// Runs the sign-in, streaming its steps; the stream ends after
    /// [`QrStep::Done`], or with the error.
    #[frb(sync)]
    pub fn run(&self, steps: StreamSink<QrStep>) {
        let Some(login) = self.login.lock().unwrap().take() else {
            let _ = steps.add_error(anyhow::anyhow!("sign-in already started"));
            return;
        };
        let data_dir = self.data_dir.clone();
        let client = self.client.clone();
        let reporter = steps.clone();
        *self.task.lock().unwrap() = Some(RUNTIME.spawn(async move {
            match login.run(move |step| drop(reporter.add(step.into()))).await {
                Ok(session) => {
                    *client.lock().unwrap() = Some(MiscordClient::new(register_session(&data_dir, session)));
                    let _ = steps.add(QrStep::Done);
                }
                Err(e) => {
                    let _ = steps.add_error(anyhow::anyhow!(e));
                }
            }
        }));
    }

    /// Sends the two digits the other device shows.
    pub async fn send_check_code(&self, code: u8) -> anyhow::Result<()> {
        let checker = self.checker.clone();
        Ok(on_runtime(async move { checker.send(code).await }).await?)
    }

    /// The signed-in client, once [`QrStep::Done`] has come.
    #[frb(sync)]
    pub fn client(&self) -> Option<MiscordClient> {
        self.client.lock().unwrap().take()
    }

    /// Gives up.
    #[frb(sync)]
    pub fn cancel(&self) {
        if let Some(task) = self.task.lock().unwrap().take() {
            task.abort();
        }
    }
}

/// Where linking a new device has got.
#[derive(Debug, Clone)]
pub enum LinkStep {
    /// Scan this on the new device: `width` modules a side, row by row,
    /// dark where true.
    Show { modules: Vec<bool>, width: u32 },
    /// It was scanned: type the two digits the new device shows.
    EnterCheckCode,
    /// Its code was scanned here: the new device asks for these two digits.
    ShowCheckCode { code: u8 },
    /// Approve the new device on this page, opened in the browser.
    Approve { url: String },
    /// Handing over keys and verification.
    SyncingSecrets,
    Done,
}

impl From<auth::LinkStep> for LinkStep {
    fn from(step: auth::LinkStep) -> Self {
        match step {
            auth::LinkStep::Show { modules, width } => Self::Show { modules, width },
            auth::LinkStep::EnterCheckCode => Self::EnterCheckCode,
            auth::LinkStep::ShowCheckCode { code } => Self::ShowCheckCode { code },
            auth::LinkStep::Approve { url } => Self::Approve { url },
            auth::LinkStep::SyncingSecrets => Self::SyncingSecrets,
            auth::LinkStep::Done => Self::Done,
        }
    }
}

/// Signing in a new device from this one, by a code it scans.
#[frb(opaque)]
pub struct PendingLink {
    link: auth::LinkDevice,
    session: std::sync::Arc<miscord_core::session::Session>,
    task: Mutex<Option<tokio::task::JoinHandle<()>>>,
}

impl MiscordClient {
    /// Whether this account can link new devices by QR code: it signed in
    /// through its server's page (OAuth 2.0).
    #[frb(sync)]
    pub fn can_link_devices(&self) -> bool {
        auth::LinkDevice::possible(self.session().client())
    }

    /// Prepares linking a new device; then [`PendingLink::run`].
    #[frb(sync)]
    pub fn link_device(&self) -> PendingLink {
        PendingLink {
            link: auth::LinkDevice::default(),
            session: self.session(),
            task: Mutex::new(None),
        }
    }
}

impl PendingLink {
    /// Runs it, streaming its steps; the stream ends after
    /// [`LinkStep::Done`], or with the error.
    #[frb(sync)]
    pub fn run(&self, steps: StreamSink<LinkStep>) {
        let link = self.link.clone();
        let session = self.session.clone();
        let reporter = steps.clone();
        *self.task.lock().unwrap() = Some(RUNTIME.spawn(async move {
            match link.run(session.client(), move |step| drop(reporter.add(step.into()))).await {
                Ok(()) => {
                    let _ = steps.add(LinkStep::Done);
                }
                Err(e) => {
                    let _ = steps.add_error(anyhow::anyhow!(e));
                }
            }
        }));
    }

    /// Runs it from the new device's code, scanned here (its bytes),
    /// streaming its steps as [`PendingLink::run`] does.
    #[frb(sync)]
    pub fn run_scanned(&self, code: Vec<u8>, steps: StreamSink<LinkStep>) {
        let link = self.link.clone();
        let session = self.session.clone();
        let reporter = steps.clone();
        *self.task.lock().unwrap() = Some(RUNTIME.spawn(async move {
            match link.run_scanned(session.client(), &code, move |step| drop(reporter.add(step.into()))).await {
                Ok(()) => {
                    let _ = steps.add(LinkStep::Done);
                }
                Err(e) => {
                    let _ = steps.add_error(anyhow::anyhow!(e));
                }
            }
        }));
    }

    /// Sends the two digits the new device shows.
    pub async fn send_check_code(&self, code: u8) -> anyhow::Result<()> {
        let link = self.link.clone();
        Ok(on_runtime(async move { link.send_check_code(code).await }).await?)
    }

    /// Gives up.
    #[frb(sync)]
    pub fn cancel(&self) {
        if let Some(task) = self.task.lock().unwrap().take() {
            task.abort();
        }
    }
}
