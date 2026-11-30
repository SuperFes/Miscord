//! Signing in: what a homeserver offers, and OAuth 2.0 login in the browser.

use std::path::Path;
use std::sync::Mutex;

use flutter_rust_bridge::frb;
use miscord_core::auth::{self, LoginCanceller, OAuthLogin, SsoLogin};

use crate::api::client::{MiscordClient, on_runtime, register as register_session};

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
