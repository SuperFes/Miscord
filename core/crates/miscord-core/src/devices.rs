//! The account's sessions (devices): which are signed in, when they were
//! last seen, whether they're verified, renaming them and signing them out.
//! Accounts on a Matrix Authentication Service sign sessions out on the
//! account's page instead, which the homeserver points to.

use matrix_sdk::Client;
use matrix_sdk::authentication::AuthApi;
use matrix_sdk::ruma::OwnedDeviceId;
use matrix_sdk::ruma::api::error::ErrorKind;
use matrix_sdk::ruma::api::client::discovery::get_authorization_server_metadata::v1::{
    AccountManagementActionData, DeviceDeleteData,
};
use matrix_sdk::ruma::api::client::uiaa::{self, AuthType, MatrixUserIdentifier, UserIdentifier};
use serde::Serialize;

use crate::session::{Error, Result};

/// One signed-in session of the account.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct DeviceInfo {
    pub device_id: String,
    pub display_name: Option<String>,
    /// When it last talked to the homeserver (ms), if the server says.
    pub last_seen_ts: Option<u64>,
    pub last_seen_ip: Option<String>,
    /// This session, the one asking.
    pub current: bool,
    /// Signed by the account's cross-signing identity (or trusted here).
    /// `None` when it has never uploaded encryption keys, so it can't read
    /// or send encrypted messages at all.
    pub verified: Option<bool>,
}

/// The account's sessions: this one first, then the most recently seen.
/// Dehydrated devices (offline key holders, not real sessions) are left out.
pub async fn list(client: &Client) -> Result<Vec<DeviceInfo>> {
    let response = client.devices().await?;
    let user_id = client.user_id().ok_or(Error::NotLoggedIn)?;
    let current = client.device_id().map(|id| id.to_owned());
    let keys = client.encryption().get_user_devices(user_id).await.ok();
    let mut devices: Vec<DeviceInfo> = response
        .devices
        .into_iter()
        .filter_map(|d| {
            let crypto = keys.as_ref().and_then(|k| k.get(&d.device_id));
            if crypto.as_ref().is_some_and(|c| c.is_dehydrated()) {
                return None;
            }
            let current = current.as_ref() == Some(&d.device_id);
            Some(DeviceInfo {
                current,
                // Our own session counts as verified once the account says so;
                // the crypto store knows this the same way for the rest.
                verified: crypto.map(|c| c.is_verified()),
                device_id: d.device_id.to_string(),
                display_name: d.display_name.filter(|n| !n.trim().is_empty()),
                last_seen_ts: d.last_seen_ts.map(|t| t.get().into()),
                last_seen_ip: d.last_seen_ip,
            })
        })
        .collect();
    devices.sort_by(|a, b| b.current.cmp(&a.current).then(b.last_seen_ts.cmp(&a.last_seen_ts)));
    Ok(devices)
}

/// Gives a session a new name, seen by the whole account (and by people
/// checking its keys).
pub async fn rename(client: &Client, device_id: &str, name: &str) -> Result<()> {
    client.rename_device(device_id.into(), name.trim()).await?;
    Ok(())
}

/// How signing sessions out went.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum SignOut {
    Done,
    /// The homeserver wants the account's password first.
    NeedsPassword,
    /// The password given was wrong.
    WrongPassword,
    /// Sessions are signed out on the account's page, at this address.
    AccountPage(String),
}

/// Signs `device_ids` out. On a password account, the first try usually
/// comes back [`SignOut::NeedsPassword`]; try again with it.
pub async fn sign_out(client: &Client, device_ids: &[String], password: Option<&str>) -> Result<SignOut> {
    if matches!(client.auth_api(), Some(AuthApi::OAuth(_))) {
        // The homeserver has handed accounts to the authentication service,
        // which doesn't take device deletion over the client API.
        if let Some(url) = account_page(client, Page::SignOut(device_ids)).await {
            return Ok(SignOut::AccountPage(url));
        }
    }
    let ids: Vec<OwnedDeviceId> = device_ids.iter().map(|id| id.as_str().into()).collect();
    let info = match client.delete_devices(&ids, None).await {
        Ok(_) => return Ok(SignOut::Done),
        Err(e) => match e.as_uiaa_response() {
            Some(info) => info.clone(),
            // A homeserver behind an authentication service, signed in to
            // with a password through its compatibility layer: it doesn't
            // take device deletion either, so it's the account page.
            None if matches!(e.client_api_error_kind(), Some(ErrorKind::Unrecognized)) => {
                return match account_page(client, Page::SignOut(device_ids)).await {
                    Some(url) => Ok(SignOut::AccountPage(url)),
                    None => Err(Error::Devices("the homeserver doesn't let apps sign sessions out".into())),
                };
            }
            None => return Err(e.into()),
        },
    };
    let takes_password = info.flows.iter().any(|f| f.stages == [AuthType::Password]);
    if !takes_password {
        return match account_page(client, Page::SignOut(device_ids)).await {
            Some(url) => Ok(SignOut::AccountPage(url)),
            None => Err(Error::Devices(
                "the homeserver asks for a kind of sign-in Miscord can't do yet".into(),
            )),
        };
    }
    let Some(password) = password else {
        return Ok(SignOut::NeedsPassword);
    };
    let user_id = client.user_id().ok_or(Error::NotLoggedIn)?;
    let mut auth = uiaa::Password::new(
        UserIdentifier::Matrix(MatrixUserIdentifier::new(user_id.to_string())),
        password.to_owned(),
    );
    auth.session = info.session;
    match client.delete_devices(&ids, Some(uiaa::AuthData::Password(auth))).await {
        Ok(_) => Ok(SignOut::Done),
        Err(e) if e.as_uiaa_response().is_some() => Ok(SignOut::WrongPassword),
        Err(e) => Err(e.into()),
    }
}

/// A page of the account's website.
pub enum Page<'a> {
    /// The account as a whole: name, email, password.
    Account,
    /// The list of sessions.
    Sessions,
    /// Signing these sessions out (one goes straight to it, several to the
    /// list).
    SignOut(&'a [String]),
}

/// Where the authentication service shows `page`, for accounts that have
/// one (OAuth sign-in through a Matrix Authentication Service).
pub async fn account_page(client: &Client, page: Page<'_>) -> Option<String> {
    let metadata = client.oauth().cached_server_metadata().await.ok()?;
    let one;
    let action = match page {
        Page::Account => AccountManagementActionData::Profile,
        Page::Sessions => AccountManagementActionData::DevicesList,
        Page::SignOut([id]) => {
            one = OwnedDeviceId::from(id.as_str());
            AccountManagementActionData::DeviceDelete(DeviceDeleteData::new(&one))
        }
        Page::SignOut(_) => AccountManagementActionData::DevicesList,
    };
    metadata
        .account_management_url_with_action(action)
        .map(|url| url.to_string())
}

/// The name a new session gets: which app, on what.
pub fn new_device_name() -> String {
    let os = match std::env::consts::OS {
        "linux" => "Linux",
        "android" => "Android",
        "macos" => "macOS",
        "ios" => "iOS",
        "windows" => "Windows",
        other => other,
    };
    format!("Miscord on {os}")
}
