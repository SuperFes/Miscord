//! Finding out how a homeserver signs people in, and OAuth 2.0 login
//! (Matrix Authentication Service, which matrix.org and others use), or
//! the older single sign-on for servers without it.
//!
//! The browser does the signing in. On desktop it comes back to a server
//! on localhost; on the phones to our `com.github.superfes.miscord:` scheme,
//! which the app hands to [`OAuthLogin::finish`].

use std::path::{Path, PathBuf};

use matrix_sdk::Client;
use matrix_sdk::authentication::oauth::registration::{ApplicationType, ClientMetadata, Localized, OAuthGrantType};
use matrix_sdk::authentication::oauth::{ClientRegistrationData, CsrfToken};
use matrix_sdk::reqwest::Url;
use matrix_sdk::ruma::api::client::session::get_login_types::v3::LoginType;
use matrix_sdk::ruma::serde::Raw;
use matrix_sdk::utils::UrlOrQuery;
#[cfg(not(any(target_os = "android", target_os = "ios")))]
use matrix_sdk::utils::local_server::{
    LocalServerBuilder, LocalServerIpAddress, LocalServerRedirectHandle, LocalServerResponse,
    LocalServerShutdownHandle,
};

use crate::session::{DEVICE_NAME, Error, Result, Session};

/// Shown on the server's consent screen, and where the redirect scheme
/// comes from: MAS wants a custom scheme to start with this host reversed.
pub const CLIENT_URI: &str = "https://github.com/SuperFes/Miscord";
/// Where the browser sends the phones back to the app.
pub const MOBILE_REDIRECT_URI: &str = "com.github.superfes.miscord:/callback";

/// The page the browser lands on once desktop sign-in is done.
#[cfg(not(any(target_os = "android", target_os = "ios")))]
const SIGNED_IN_PAGE: &str = "<!doctype html><meta charset=utf-8><title>Miscord</title>\
<body style=\"font-family:sans-serif;background:#1e1f22;color:#dbdee1;display:grid;place-items:center;height:90vh\">\
<p>You can close this tab and go back to Miscord.</p>";

/// How a homeserver lets people sign in.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LoginOptions {
    /// The homeserver's URL, after discovery from a server name.
    pub homeserver: String,
    /// Signing in in the browser, through the server's OAuth 2.0 provider.
    pub oauth: bool,
    /// Username and password.
    pub password: bool,
    /// The OAuth 2.0 provider can create accounts too, from the browser.
    pub oauth_register: bool,
    /// Single sign-on in the browser (`m.login.sso`), for servers without
    /// OAuth 2.0.
    pub sso: bool,
    /// Where single sign-on can start, such as GitHub or Google; empty for
    /// the server's own choice page.
    pub sso_providers: Vec<SsoProvider>,
    /// Signing in by showing a QR code to a device already signed in
    /// ([`QrLogin`]): the server keeps the rendezvous it needs (MSC4108).
    /// matrix.org, for one, doesn't.
    pub qr: bool,
}

/// One of the identity providers a server's single sign-on offers.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SsoProvider {
    pub id: String,
    pub name: String,
}

/// Asks the server how to sign in. Doesn't touch the local store.
pub async fn login_options(server: &str) -> Result<LoginOptions> {
    let client = crate::net::matrix_builder().server_name_or_homeserver_url(server).build().await?;
    let (oauth, oauth_register) = match client.oauth().server_metadata().await {
        Ok(metadata) => {
            use matrix_sdk::ruma::api::client::discovery::get_authorization_server_metadata::v1::Prompt;
            (true, metadata.prompt_values_supported.contains(&Prompt::Create))
        }
        Err(e) => {
            if !e.is_not_supported() {
                tracing::warn!("OAuth discovery for {server}: {e}");
            }
            (false, false)
        }
    };
    let flows = match client.matrix_auth().get_login_types().await {
        Ok(types) => types.flows,
        // Servers that moved to OAuth may not answer this at all.
        Err(e) if oauth => {
            tracing::debug!("login types for {server}: {e}");
            Vec::new()
        }
        Err(e) => return Err(e.into()),
    };
    let password = flows.iter().any(|f| matches!(f, LoginType::Password(_)));
    let qr = oauth && rendezvous_offered(&client.homeserver()).await;
    let sso = flows.iter().find_map(|f| match f {
        LoginType::Sso(sso) => Some(sso),
        _ => None,
    });
    Ok(LoginOptions {
        homeserver: client.homeserver().to_string(),
        oauth,
        oauth_register,
        password,
        sso: sso.is_some(),
        sso_providers: sso
            .into_iter()
            .flat_map(|s| &s.identity_providers)
            .map(|p| SsoProvider { id: p.id.clone(), name: p.name.clone() })
            .collect(),
        qr,
    })
}

/// Whether `homeserver` keeps QR sign-in's rendezvous: the endpoint only
/// takes a POST, so a GET is turned away as the wrong method where it's
/// there, and as unknown where it isn't.
async fn rendezvous_offered(homeserver: &Url) -> bool {
    let Ok(url) = homeserver.join("_matrix/client/unstable/org.matrix.msc4108/rendezvous") else { return false };
    match crate::net::http().get(url).timeout(std::time::Duration::from_secs(10)).send().await {
        Ok(response) => response.status() == reqwest::StatusCode::METHOD_NOT_ALLOWED,
        Err(e) => {
            tracing::debug!("QR sign-in's rendezvous at {homeserver}: {e}");
            false
        }
    }
}

/// What we tell the server about ourselves when registering.
pub(crate) fn client_metadata(redirect_uri: &Url) -> ClientMetadata {
    let mut metadata = ClientMetadata::new(
        ApplicationType::Native,
        vec![OAuthGrantType::AuthorizationCode { redirect_uris: vec![redirect_uri.clone()] }],
        Localized::new(Url::parse(CLIENT_URI).expect("valid client URI"), []),
    );
    metadata.client_name = Some(Localized::new(DEVICE_NAME.to_owned(), []));
    metadata
}

/// A sign-in waiting for the browser.
pub struct OAuthLogin {
    client: Client,
    data_dir: PathBuf,
    url: Url,
    state: CsrfToken,
    #[cfg(not(any(target_os = "android", target_os = "ios")))]
    redirect: LocalServerRedirectHandle,
}

impl OAuthLogin {
    /// Registers with the server and prepares the browser URL; with
    /// `create`, the page creates an account instead of signing in to one.
    /// Open [`OAuthLogin::url`], then call [`OAuthLogin::finish`].
    pub async fn start(data_dir: &Path, homeserver: &str, create: bool, store_passphrase: Option<&str>) -> Result<Self> {
        crate::session::forget_store(data_dir)?;
        let client = Session::build_client(homeserver, data_dir, store_passphrase, true).await?;

        #[cfg(not(any(target_os = "android", target_os = "ios")))]
        let (redirect_uri, redirect) = {
            let (url, handle) = LocalServerBuilder::new()
                .ip_address(LocalServerIpAddress::Localhostv4)
                .response(LocalServerResponse::Html(SIGNED_IN_PAGE.to_owned()))
                .spawn()
                .await?;
            (url, handle)
        };
        #[cfg(any(target_os = "android", target_os = "ios"))]
        let redirect_uri = Url::parse(MOBILE_REDIRECT_URI).expect("valid redirect URI");

        let metadata = Raw::new(&client_metadata(&redirect_uri)).map_err(Error::Session)?;
        let registration = ClientRegistrationData::new(metadata);
        let mut login = client.oauth().login(redirect_uri, None, Some(registration), None);
        if create {
            use matrix_sdk::ruma::api::client::discovery::get_authorization_server_metadata::v1::Prompt;
            login = login.prompt(vec![Prompt::Create]);
        }
        let data = login
            .build()
            .await
            .map_err(|e| Error::OAuth(e.to_string()))?;
        Ok(Self {
            client,
            data_dir: data_dir.to_owned(),
            url: data.url,
            state: data.state,
            #[cfg(not(any(target_os = "android", target_os = "ios")))]
            redirect,
        })
    }

    /// The page to open in the browser.
    pub fn url(&self) -> &str {
        self.url.as_str()
    }

    /// Something that makes a waiting [`OAuthLogin::finish`] give up.
    pub fn canceller(&self) -> LoginCanceller {
        LoginCanceller {
            #[cfg(not(any(target_os = "android", target_os = "ios")))]
            redirect: self.redirect.shutdown_handle(),
        }
    }

    /// Completes the sign-in. On desktop this waits for the browser to come
    /// back and `redirect` is ignored; on Android `redirect` is the URL the
    /// app was opened with.
    pub async fn finish(self, redirect: Option<&str>) -> Result<Session> {
        #[cfg(not(any(target_os = "android", target_os = "ios")))]
        let response = {
            let _ = redirect;
            match self.redirect.await {
                Some(query) => UrlOrQuery::Query(query.0),
                None => {
                    self.client.oauth().abort_login(&self.state).await;
                    return Err(Error::OAuth("sign-in cancelled".into()));
                }
            }
        };
        #[cfg(any(target_os = "android", target_os = "ios"))]
        let response = match redirect.map(Url::parse) {
            Some(Ok(url)) => UrlOrQuery::Url(url),
            _ => {
                self.client.oauth().abort_login(&self.state).await;
                return Err(Error::OAuth("sign-in cancelled".into()));
            }
        };

        self.client.oauth().finish_login(response).await?;
        Ok(Session::new(self.client, &self.data_dir))
    }

    /// Gives up on this sign-in.
    pub async fn abort(self) {
        self.client.oauth().abort_login(&self.state).await;
    }
}

/// A single sign-on waiting for the browser: the older way servers without
/// OAuth 2.0 sign people in elsewhere, which comes back with a login token.
pub struct SsoLogin {
    client: Client,
    data_dir: PathBuf,
    url: String,
    #[cfg(not(any(target_os = "android", target_os = "ios")))]
    redirect: LocalServerRedirectHandle,
}

impl SsoLogin {
    /// Prepares the browser URL, through `provider` if the server offers a
    /// choice. Open [`SsoLogin::url`], then call [`SsoLogin::finish`].
    pub async fn start(
        data_dir: &Path,
        homeserver: &str,
        provider: Option<&str>,
        store_passphrase: Option<&str>,
    ) -> Result<Self> {
        crate::session::forget_store(data_dir)?;
        let client = Session::build_client(homeserver, data_dir, store_passphrase, true).await?;
        #[cfg(not(any(target_os = "android", target_os = "ios")))]
        let (redirect_uri, redirect) = LocalServerBuilder::new()
            .ip_address(LocalServerIpAddress::Localhostv4)
            .response(LocalServerResponse::Html(SIGNED_IN_PAGE.to_owned()))
            .spawn()
            .await?;
        #[cfg(any(target_os = "android", target_os = "ios"))]
        let redirect_uri = Url::parse(MOBILE_REDIRECT_URI).expect("valid redirect URI");
        let url = client.matrix_auth().get_sso_login_url(redirect_uri.as_str(), provider).await?;
        Ok(Self {
            client,
            data_dir: data_dir.to_owned(),
            url,
            #[cfg(not(any(target_os = "android", target_os = "ios")))]
            redirect,
        })
    }

    pub fn url(&self) -> &str {
        &self.url
    }

    pub fn canceller(&self) -> LoginCanceller {
        LoginCanceller {
            #[cfg(not(any(target_os = "android", target_os = "ios")))]
            redirect: self.redirect.shutdown_handle(),
        }
    }

    /// Signs in with the token the browser comes back with. On desktop this
    /// waits for it; on Android `redirect` is the URL the app was opened with.
    pub async fn finish(self, redirect: Option<&str>) -> Result<Session> {
        #[cfg(not(any(target_os = "android", target_os = "ios")))]
        let callback = {
            let _ = redirect;
            match self.redirect.await {
                Some(query) => UrlOrQuery::Query(query.0),
                None => return Err(Error::OAuth("sign-in cancelled".into())),
            }
        };
        #[cfg(any(target_os = "android", target_os = "ios"))]
        let callback = match redirect.map(Url::parse) {
            Some(Ok(url)) => UrlOrQuery::Url(url),
            _ => return Err(Error::OAuth("sign-in cancelled".into())),
        };
        self.client
            .matrix_auth()
            .login_with_sso_callback(callback)
            .map_err(|e| Error::OAuth(e.to_string()))?
            .initial_device_display_name(&crate::devices::new_device_name())
            .await?;
        Ok(Session::new(self.client, &self.data_dir))
    }
}

/// What signing up takes on a server without OAuth 2.0.
#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct Registration {
    /// It takes new accounts at all.
    pub open: bool,
    /// Miscord can do every step: none, or agreeing to [`Self::terms`].
    /// Otherwise (a captcha, an email) it's done on the server's website.
    pub here: bool,
    /// Policies to agree to, as (name, address).
    pub terms: Vec<(String, String)>,
}

/// The steps of user-interactive authentication Miscord can do itself.
fn doable(stage: &matrix_sdk::ruma::api::client::uiaa::AuthType) -> bool {
    use matrix_sdk::ruma::api::client::uiaa::AuthType;
    matches!(stage, AuthType::Dummy | AuthType::Terms)
}

/// Asks the server what signing up takes. Doesn't touch the local store.
pub async fn registration(homeserver: &str) -> Result<Registration> {
    use matrix_sdk::ruma::api::client::account::register;
    let client = crate::net::matrix_builder().server_name_or_homeserver_url(homeserver).build().await?;
    let info = match client.matrix_auth().register(register::v3::Request::new()).await {
        Err(e) => match e.as_uiaa_response() {
            Some(info) => info.clone(),
            // Forbidden: registration is closed.
            None => return Ok(Registration::default()),
        },
        // Nothing asked of us (no username either): unusual, but open.
        Ok(_) => return Ok(Registration { open: true, here: true, terms: Vec::new() }),
    };
    let here = info.flows.iter().any(|f| f.stages.iter().all(doable));
    let params: serde_json::Value =
        info.params.as_deref().and_then(|p| serde_json::from_str(p.get()).ok()).unwrap_or_default();
    let terms = params["m.login.terms"]["policies"]
        .as_object()
        .into_iter()
        .flat_map(|policies| policies.values())
        .filter_map(|policy| {
            // Each language has its own name and page; English, or whatever's first.
            let fields = policy.as_object()?;
            let text = fields.get("en").or_else(|| fields.values().find(|v| v.get("url").is_some()))?;
            Some((text["name"].as_str()?.to_owned(), text["url"].as_str()?.to_owned()))
        })
        .collect();
    Ok(Registration { open: true, here, terms })
}

/// Creates an account and signs in to it, agreeing to the server's terms
/// if it has any (the caller showed them).
pub async fn register(
    data_dir: &Path,
    homeserver: &str,
    username: &str,
    password: &str,
    store_passphrase: Option<&str>,
) -> Result<Session> {
    use matrix_sdk::ruma::api::client::account::register;
    use matrix_sdk::ruma::api::client::uiaa::{AuthData, AuthType, Dummy, Terms};
    crate::session::forget_store(data_dir)?;
    let client = Session::build_client(homeserver, data_dir, store_passphrase, true).await?;
    let mut request = register::v3::Request::new();
    request.username = Some(username.trim().to_owned());
    request.password = Some(password.to_owned());
    request.initial_device_display_name = Some(crate::devices::new_device_name());
    // One step per round: the server says what's left.
    for _ in 0..8 {
        let info = match client.matrix_auth().register(request.clone()).await {
            Ok(_) => return Ok(Session::new(client, data_dir)),
            Err(e) => match e.as_uiaa_response() {
                Some(info) => info.clone(),
                None => return Err(e.into()),
            },
        };
        let flow = info
            .flows
            .iter()
            .find(|f| f.stages.iter().all(doable))
            .ok_or_else(|| Error::OAuth("this server asks for steps only its website can do".into()))?;
        let next = flow.stages.iter().find(|s| !info.completed.contains(s));
        request.auth = Some(match next {
            Some(AuthType::Terms) => {
                let mut terms = Terms::new();
                terms.session = info.session.clone();
                AuthData::Terms(terms)
            }
            _ => {
                let mut dummy = Dummy::new();
                dummy.session = info.session.clone();
                AuthData::Dummy(dummy)
            }
        });
    }
    Err(Error::OAuth("signing up didn't finish".into()))
}

/// Where signing in by QR code has got.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum QrStep {
    /// Scan this with a device already signed in: a square of `width`
    /// modules a side, row by row, dark where true.
    Show { modules: Vec<bool>, width: u32 },
    /// It was scanned: type the two digits the other device shows.
    EnterCheckCode,
    /// We scanned the other device's code: it asks for these two digits.
    ShowCheckCode { code: u8 },
    /// Waiting for the other device to approve this one, which may ask for
    /// this code.
    WaitingForApproval { user_code: String },
    /// Bringing over keys and verification from the other device.
    SyncingSecrets,
    Done,
}

/// What signing in with a QR code says on a server that doesn't offer it.
pub const NO_QR_SIGN_IN: &str = "This server doesn't offer signing in with a QR code.";

/// What a scanned code that isn't another device's offer to sign this one in
/// says.
pub const NOT_A_SIGN_IN_CODE: &str = "That isn't a code for signing in on another device.";

/// Signing in by showing a QR code that a device already signed in scans
/// ([MSC4108]): it approves this one and hands over its encryption keys,
/// so no password or verification is needed. Needs a server on OAuth 2.0.
///
/// [MSC4108]: https://github.com/matrix-org/matrix-spec-proposals/pull/4108
pub struct QrLogin {
    client: Client,
    data_dir: PathBuf,
    /// The other device's code, when this one scanned it rather than
    /// showing its own.
    scanned: Option<matrix_sdk::authentication::oauth::qrcode::QrCodeData>,
    check_code: std::sync::Arc<std::sync::Mutex<Option<matrix_sdk::authentication::oauth::qrcode::CheckCodeSender>>>,
}

impl QrLogin {
    pub async fn start(data_dir: &Path, homeserver: &str, store_passphrase: Option<&str>) -> Result<Self> {
        crate::session::forget_store(data_dir)?;
        let client = Session::build_client(homeserver, data_dir, store_passphrase, true).await?;
        Ok(Self { client, data_dir: data_dir.to_owned(), scanned: None, check_code: Default::default() })
    }

    /// Prepares signing in from a code a device already signed in shows
    /// (its "link a new device"), scanned here as `code`'s bytes. The code
    /// names the account's server, so none is asked for.
    pub async fn start_scanned(data_dir: &Path, code: &[u8], store_passphrase: Option<&str>) -> Result<Self> {
        use matrix_sdk::authentication::oauth::qrcode::{Msc4108IntentData, QrCodeData, QrCodeIntent, QrCodeIntentData};
        let data = QrCodeData::from_bytes(code)
            .ok()
            .filter(|data| data.intent() == QrCodeIntent::Reciprocate)
            .ok_or_else(|| Error::Invalid(NOT_A_SIGN_IN_CODE.into()))?;
        // An MSC4108 code names the server, to be looked up; an MSC4388 one
        // gives its address.
        let (server, discover) = match data.intent_data() {
            QrCodeIntentData::Msc4108 { data: Msc4108IntentData::Reciprocate { server_name }, .. } => {
                (server_name.clone(), true)
            }
            QrCodeIntentData::Msc4388 { base_url, .. } => (base_url.as_str().to_owned(), false),
            _ => return Err(Error::Invalid(NOT_A_SIGN_IN_CODE.into())),
        };
        crate::session::forget_store(data_dir)?;
        let client = Session::build_client(&server, data_dir, store_passphrase, discover).await?;
        Ok(Self { client, data_dir: data_dir.to_owned(), scanned: Some(data), check_code: Default::default() })
    }

    /// Runs the sign-in, telling `on_step` where it's got: show the code,
    /// then answer [`QrStep::EnterCheckCode`] with [`QrLogin::checker`];
    /// or, from a scanned code, show [`QrStep::ShowCheckCode`].
    pub async fn run(self, on_step: impl Fn(QrStep) + Send + 'static) -> Result<Session> {
        use futures_util::StreamExt;
        use matrix_sdk::authentication::oauth::qrcode::{GeneratedQrProgress, LoginProgress};
        let mut metadata = ClientMetadata::new(
            ApplicationType::Native,
            vec![OAuthGrantType::DeviceCode],
            Localized::new(Url::parse(CLIENT_URI).expect("valid client URI"), []),
        );
        metadata.client_name = Some(Localized::new(DEVICE_NAME.to_owned(), []));
        let registration = ClientRegistrationData::new(Raw::new(&metadata).map_err(Error::Session)?);
        let oauth = self.client.oauth();
        if let Some(data) = &self.scanned {
            let login = oauth.login_with_qr_code(Some(&registration)).scan(data);
            let mut progress = login.subscribe_to_progress();
            let reporter = tokio::spawn(async move {
                while let Some(state) = progress.next().await {
                    let step = match state {
                        LoginProgress::Starting => continue,
                        LoginProgress::EstablishingSecureChannel(progress) => {
                            QrStep::ShowCheckCode { code: progress.check_code }
                        }
                        LoginProgress::WaitingForToken { user_code } => QrStep::WaitingForApproval { user_code },
                        LoginProgress::SyncingSecrets => QrStep::SyncingSecrets,
                        LoginProgress::Done => QrStep::Done,
                    };
                    on_step(step);
                }
            });
            let result = login.await;
            reporter.abort();
            result.map_err(qr_login_error)?;
            return Ok(Session::new(self.client, &self.data_dir));
        }
        let login = oauth.login_with_qr_code(Some(&registration)).generate();
        let mut progress = login.subscribe_to_progress();
        let check_code = self.check_code.clone();
        let reporter = tokio::spawn(async move {
            while let Some(state) = progress.next().await {
                let step = match state {
                    LoginProgress::Starting => continue,
                    LoginProgress::EstablishingSecureChannel(GeneratedQrProgress::QrReady(data)) => {
                        match qr_modules(&data.to_bytes()) {
                            Some((modules, width)) => QrStep::Show { modules, width },
                            None => continue,
                        }
                    }
                    LoginProgress::EstablishingSecureChannel(GeneratedQrProgress::QrScanned(sender)) => {
                        *check_code.lock().unwrap() = Some(sender);
                        QrStep::EnterCheckCode
                    }
                    LoginProgress::WaitingForToken { user_code } => QrStep::WaitingForApproval { user_code },
                    LoginProgress::SyncingSecrets => QrStep::SyncingSecrets,
                    LoginProgress::Done => QrStep::Done,
                };
                on_step(step);
            }
        });
        let result = login.await;
        reporter.abort();
        result.map_err(qr_login_error)?;
        Ok(Session::new(self.client, &self.data_dir))
    }

    /// Answers [`QrStep::EnterCheckCode`] with the digits the other device
    /// shows, from wherever the user typed them.
    pub fn checker(&self) -> QrCheckCode {
        QrCheckCode(self.check_code.clone())
    }
}

fn qr_login_error(e: matrix_sdk::authentication::oauth::qrcode::QRCodeLoginError) -> Error {
    use matrix_sdk::authentication::oauth::qrcode::{QRCodeLoginError, SecureChannelError};
    match &e {
        // A server without the rendezvous (MSC4108) turns its first request
        // away as unknown.
        QRCodeLoginError::SecureChannel(SecureChannelError::RendezvousChannel(http))
            if http.as_client_api_error().is_some_and(|e| e.status_code == reqwest::StatusCode::NOT_FOUND) =>
        {
            Error::OAuth(NO_QR_SIGN_IN.to_owned())
        }
        _ => Error::OAuth(e.to_string()),
    }
}

/// Where linking a new device has got ([`LinkDevice`]).
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum LinkStep {
    /// Scan this on the new device: `width` modules a side, row by row.
    Show { modules: Vec<bool>, width: u32 },
    /// It was scanned: type the two digits the new device shows.
    EnterCheckCode,
    /// We scanned the new device's code: it asks for these two digits.
    ShowCheckCode { code: u8 },
    /// Approve the new device on this page of the account's server.
    Approve { url: String },
    /// Handing the new device our keys and verification.
    SyncingSecrets,
    Done,
}

/// Signing in a new device from this one ([MSC4108], Element's "Link new
/// device"): this one shows a code, the new one scans it, the account's
/// server approves it, and this one hands over its encryption keys, so the
/// new device starts verified. Needs a server on OAuth 2.0.
///
/// [MSC4108]: https://github.com/matrix-org/matrix-spec-proposals/pull/4108
#[derive(Clone, Default)]
pub struct LinkDevice {
    check_code: std::sync::Arc<std::sync::Mutex<Option<matrix_sdk::authentication::oauth::qrcode::CheckCodeSender>>>,
}

impl LinkDevice {
    /// Whether `client` can link devices: signed in through OAuth 2.0.
    pub fn possible(client: &Client) -> bool {
        matches!(client.auth_api(), Some(matrix_sdk::AuthApi::OAuth(_)))
    }

    /// Runs it, telling `on_step` where it's got.
    pub async fn run(&self, client: &Client, on_step: impl Fn(LinkStep) + Send + 'static) -> Result<()> {
        use futures_util::StreamExt;
        use matrix_sdk::authentication::oauth::qrcode::{GeneratedQrProgress, GrantLoginProgress};
        if !Self::possible(client) {
            return Err(Error::Invalid("Linking devices needs an account signed in through its server's page.".into()));
        }
        // Long enough to approve it in the browser.
        let grant = client
            .oauth()
            .grant_login_with_qr_code()
            .device_creation_timeout(std::time::Duration::from_secs(300))
            .generate();
        let mut progress = grant.subscribe_to_progress();
        let check_code = self.check_code.clone();
        let reporter = tokio::spawn(async move {
            while let Some(state) = progress.next().await {
                let step = match state {
                    GrantLoginProgress::Starting => continue,
                    GrantLoginProgress::EstablishingSecureChannel(GeneratedQrProgress::QrReady(data)) => {
                        match qr_modules(&data.to_bytes()) {
                            Some((modules, width)) => LinkStep::Show { modules, width },
                            None => continue,
                        }
                    }
                    GrantLoginProgress::EstablishingSecureChannel(GeneratedQrProgress::QrScanned(sender)) => {
                        *check_code.lock().unwrap() = Some(sender);
                        LinkStep::EnterCheckCode
                    }
                    GrantLoginProgress::WaitingForAuth { verification_uri, continuation_sender } => {
                        // The page opens and this side carries on, waiting for
                        // the new device to appear once it's approved.
                        let _ = continuation_sender.confirm().await;
                        LinkStep::Approve { url: verification_uri.to_string() }
                    }
                    GrantLoginProgress::SyncingSecrets => LinkStep::SyncingSecrets,
                    GrantLoginProgress::Done => LinkStep::Done,
                };
                on_step(step);
            }
        });
        let result = grant.await;
        reporter.abort();
        result.map_err(|e| Error::OAuth(e.to_string()))
    }

    /// Runs it the other way round: the new device shows a code (signing in
    /// "with a QR code", as Miscord's own login and Element X's do) and this
    /// one scanned it, as `code`'s bytes. The new device then asks for the
    /// digits in [`LinkStep::ShowCheckCode`].
    pub async fn run_scanned(&self, client: &Client, code: &[u8], on_step: impl Fn(LinkStep) + Send + 'static) -> Result<()> {
        use futures_util::StreamExt;
        use matrix_sdk::authentication::oauth::qrcode::{GrantLoginProgress, QrCodeData, QrCodeIntent};
        if !Self::possible(client) {
            return Err(Error::Invalid("Linking devices needs an account signed in through its server's page.".into()));
        }
        let data = QrCodeData::from_bytes(code)
            .ok()
            .filter(|data| data.intent() == QrCodeIntent::Login)
            .ok_or_else(|| Error::Invalid("That isn't a code for signing a new device in.".into()))?;
        let grant = client
            .oauth()
            .grant_login_with_qr_code()
            .device_creation_timeout(std::time::Duration::from_secs(300))
            .scan(&data);
        let mut progress = grant.subscribe_to_progress();
        let reporter = tokio::spawn(async move {
            while let Some(state) = progress.next().await {
                let step = match state {
                    GrantLoginProgress::Starting => continue,
                    GrantLoginProgress::EstablishingSecureChannel(progress) => {
                        LinkStep::ShowCheckCode { code: progress.check_code }
                    }
                    GrantLoginProgress::WaitingForAuth { verification_uri, continuation_sender } => {
                        let _ = continuation_sender.confirm().await;
                        LinkStep::Approve { url: verification_uri.to_string() }
                    }
                    GrantLoginProgress::SyncingSecrets => LinkStep::SyncingSecrets,
                    GrantLoginProgress::Done => LinkStep::Done,
                };
                on_step(step);
            }
        });
        let result = grant.await;
        reporter.abort();
        result.map_err(|e| Error::OAuth(e.to_string()))
    }

    /// Answers [`LinkStep::EnterCheckCode`].
    pub async fn send_check_code(&self, code: u8) -> Result<()> {
        QrCheckCode(self.check_code.clone()).send(code).await
    }
}

/// Sends the check code to a running [`QrLogin`].
#[derive(Clone)]
pub struct QrCheckCode(
    std::sync::Arc<std::sync::Mutex<Option<matrix_sdk::authentication::oauth::qrcode::CheckCodeSender>>>,
);

impl QrCheckCode {
    pub async fn send(&self, code: u8) -> Result<()> {
        let sender = self.0.lock().unwrap().clone().ok_or_else(|| Error::OAuth("nothing to check yet".into()))?;
        sender.send(code).await.map_err(|e| Error::OAuth(e.to_string()))
    }
}

/// `data` as a QR code: its modules row by row, and how many a side.
pub fn qr_modules(data: &[u8]) -> Option<(Vec<bool>, u32)> {
    let code = qrcode::QrCode::new(data).ok()?;
    let width = u32::try_from(code.width()).ok()?;
    Some((code.to_colors().into_iter().map(|c| c == qrcode::Color::Dark).collect(), width))
}

/// Cancels an [`OAuthLogin`] from elsewhere while it waits.
pub struct LoginCanceller {
    #[cfg(not(any(target_os = "android", target_os = "ios")))]
    redirect: LocalServerShutdownHandle,
}

impl LoginCanceller {
    /// Stops the desktop redirect server. On Android nothing waits: the app
    /// simply never calls [`OAuthLogin::finish`], or passes no redirect.
    pub fn cancel(self) {
        #[cfg(not(any(target_os = "android", target_os = "ios")))]
        self.redirect.shutdown();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// MAS's rule for a native app's custom scheme: it starts with the
    /// client URI's host, reversed.
    fn reverse_dns_match(host: &str, scheme: &str) -> bool {
        let host: Vec<&str> = host.split('.').rev().collect();
        let scheme: Vec<&str> = scheme.split('.').collect();
        scheme.len() >= host.len() && scheme[..host.len()] == host[..]
    }

    #[test]
    fn qr_codes_are_square() {
        let (modules, width) = qr_modules(b"MATRIX\x02\x03 some binary login data").unwrap();
        assert_eq!(modules.len(), (width * width) as usize);
        assert!(modules.iter().any(|&m| m) && modules.iter().any(|&m| !m));
    }

    #[test]
    fn mobile_redirect_satisfies_mas() {
        let client = Url::parse(CLIENT_URI).unwrap();
        let redirect = Url::parse(MOBILE_REDIRECT_URI).unwrap();
        assert_eq!(client.scheme(), "https");
        // A custom scheme with no host or port.
        assert!(redirect.host().is_none() && redirect.port().is_none());
        assert!(!redirect.as_str().contains("://"));
        assert!(reverse_dns_match(client.host_str().unwrap(), redirect.scheme()));
    }

    #[test]
    fn metadata_declares_the_redirect() {
        let redirect = Url::parse("http://127.0.0.1:24680/").unwrap();
        let json = serde_json::to_value(client_metadata(&redirect)).unwrap();
        assert_eq!(json["application_type"], "native");
        assert_eq!(json["client_uri"], CLIENT_URI);
        assert_eq!(json["client_name"], DEVICE_NAME);
        assert_eq!(json["redirect_uris"][0], "http://127.0.0.1:24680/");
        assert!(json["grant_types"].as_array().unwrap().iter().any(|g| g == "authorization_code"));
    }
}
