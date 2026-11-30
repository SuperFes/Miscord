//! Signing in: what a homeserver offers, and OAuth 2.0 login in the browser.

use std::path::Path;
use std::sync::Mutex;

use flutter_rust_bridge::frb;
use miscord_core::auth::{self, LoginCanceller, OAuthLogin, SsoLogin};

use crate::api::client::{MiscordClient, on_runtime, register};

/// How a homeserver lets people sign in.
#[derive(Debug, Clone)]
pub struct LoginOptions {
    /// The homeserver's URL, after discovery from a server name.
    pub homeserver: String,
    /// In the browser, through the server's OAuth 2.0 provider.
    pub oauth: bool,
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
        password: options.password,
        sso: options.sso,
        sso_providers: options.sso_providers.into_iter().map(|p| SsoProvider { id: p.id, name: p.name }).collect(),
    })
}

/// Starts signing in through the browser: open [`PendingLogin::url`], then
/// call [`PendingLogin::finish`]. Save [`MiscordClient::session_json`] after.
pub async fn start_oauth_login(
    data_dir: String,
    homeserver: String,
    store_passphrase: Option<String>,
) -> anyhow::Result<PendingLogin> {
    let dir = data_dir.clone();
    let login = on_runtime(async move {
        OAuthLogin::start(Path::new(&dir), &homeserver, store_passphrase.as_deref()).await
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
        Ok(MiscordClient::new(register(&self.data_dir, session)))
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
