//! The account's sessions (devices): which are signed in, when they were
//! last seen, whether they're verified, renaming them and signing them out.
//! Accounts on a Matrix Authentication Service sign sessions out on the
//! account's page instead, which the homeserver points to.
//!
//! Which app each session is comes from account data Element keeps per
//! session (`io.element.matrix_client_information.<device>`), which we
//! write too, with the system it runs on beside it. Notifications can be
//! turned off per session: MSC3890's local notification settings, which
//! the session itself heeds, and its pusher switched off (MSC3881) where
//! the homeserver can, so a phone isn't woken at all.

use std::collections::BTreeSet;

use matrix_sdk::Client;
use matrix_sdk::authentication::AuthApi;
use matrix_sdk::ruma::OwnedDeviceId;
use matrix_sdk::ruma::api::error::ErrorKind;
use matrix_sdk::ruma::api::client::discovery::get_authorization_server_metadata::v1::{
    AccountManagementAction, AccountManagementActionData, DeviceDeleteData,
};
use matrix_sdk::ruma::api::client::uiaa::{self, AuthType, MatrixUserIdentifier, UserIdentifier};
use matrix_sdk::ruma::events::GlobalAccountDataEventType;
use serde::Serialize;
use serde_json::{Value, json};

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
    /// The app, as it says: "Miscord", "Element".
    pub app_name: Option<String>,
    pub app_version: Option<String>,
    /// The system it runs on, where Miscord says: "Linux", "Android".
    pub os: Option<String>,
    /// It notifies: neither silenced nor its pusher switched off.
    pub notifications: bool,
    /// It's woken by push (a phone), not only notifying while it syncs.
    pub pushed: bool,
}

/// Element's account data with the app behind a session, and MSC3890's
/// with whether it notifies, each followed by the session's ID.
const CLIENT_INFO: &str = "io.element.matrix_client_information.";
const LOCAL_NOTIFICATIONS: &str = "org.matrix.msc3890.local_notification_settings.";

/// A pusher's fields for MSC3881, where the homeserver has them.
const PUSHER_ENABLED: &str = "org.matrix.msc3881.enabled";
const PUSHER_DEVICE: &str = "org.matrix.msc3881.device_id";

/// Our app's name in the sessions list, as other clients show it.
pub const APP_NAME: &str = "Miscord";

async fn account_json(client: &Client, event_type: &str) -> Option<Value> {
    let raw = client.account().account_data_raw(GlobalAccountDataEventType::from(event_type)).await.ok()??;
    serde_json::from_str(raw.json().get()).ok()
}

/// The app behind a session, as its account data says: name, version, system.
async fn client_info(client: &Client, device_id: &str) -> (Option<String>, Option<String>, Option<String>) {
    let Some(info) = account_json(client, &format!("{CLIENT_INFO}{device_id}")).await else {
        return (None, None, None);
    };
    let text = |key: &str| info.get(key).and_then(Value::as_str).map(str::trim).filter(|s| !s.is_empty()).map(str::to_owned);
    (text("name"), text("version"), text("com.miscord.os"))
}

/// A session has been silenced from the sessions list (MSC3890).
async fn device_silenced(client: &Client, device_id: &str) -> bool {
    account_json(client, &format!("{LOCAL_NOTIFICATIONS}{device_id}"))
        .await
        .and_then(|v| v.get("is_silenced").and_then(Value::as_bool))
        .unwrap_or(false)
}

/// This session has been silenced, here or from another: it shows no
/// notifications.
pub async fn silenced(client: &Client) -> bool {
    match client.device_id() {
        Some(id) => device_silenced(client, id.as_str()).await,
        None => false,
    }
}

/// Says which app and system this session is, for the account's sessions
/// lists, when it doesn't say so already.
pub async fn announce(client: &Client, version: &str, os: &str) -> Result<()> {
    let device_id = client.device_id().ok_or(Error::NotLoggedIn)?;
    let event_type = format!("{CLIENT_INFO}{device_id}");
    let info = json!({ "name": APP_NAME, "version": version, "com.miscord.os": os });
    if account_json(client, &event_type).await.as_ref() == Some(&info) {
        return Ok(());
    }
    let raw = matrix_sdk::ruma::serde::Raw::new(&info)?.cast_unchecked();
    client.account().set_account_data_raw(GlobalAccountDataEventType::from(event_type), raw).await?;
    Ok(())
}

/// The account's pushers as the homeserver has them, with any fields it
/// adds (MSC3881's), which ruma's types leave out.
async fn pushers(client: &Client) -> Result<Vec<Value>> {
    let response = authed(client, matrix_sdk::reqwest::Method::GET, "pushers", None).await?;
    Ok(response.get("pushers").and_then(Value::as_array).cloned().unwrap_or_default())
}

/// A client-server API request as raw JSON, for fields ruma doesn't know.
async fn authed(
    client: &Client,
    method: matrix_sdk::reqwest::Method,
    path: &str,
    body: Option<&Value>,
) -> Result<Value> {
    let token = client.access_token().ok_or(Error::NotLoggedIn)?;
    let url = client
        .homeserver()
        .join(&format!("_matrix/client/v3/{path}"))
        .map_err(|e| Error::Devices(e.to_string()))?;
    let mut request = matrix_sdk::reqwest::Client::new().request(method, url).bearer_auth(token);
    if let Some(body) = body {
        request = request.header("Content-Type", "application/json").body(serde_json::to_vec(body)?);
    }
    let response = request.send().await.map_err(|e| Error::Devices(e.to_string()))?;
    let status = response.status();
    let bytes = response.bytes().await.map_err(|e| Error::Devices(e.to_string()))?;
    let json: Value = serde_json::from_slice(&bytes).unwrap_or(Value::Null);
    if !status.is_success() {
        let why = json.get("error").and_then(Value::as_str).unwrap_or(status.as_str()).to_owned();
        return Err(Error::Devices(why));
    }
    Ok(json)
}

/// Turns a session's notifications on or off: it's silenced (MSC3890, which
/// Miscord and Element heed), and its pusher switched off too where the
/// homeserver can (MSC3881), so a phone isn't even woken.
pub async fn set_notifications(client: &Client, device_id: &str, on: bool) -> Result<()> {
    let raw = matrix_sdk::ruma::serde::Raw::new(&json!({ "is_silenced": !on }))?.cast_unchecked();
    client
        .account()
        .set_account_data_raw(GlobalAccountDataEventType::from(format!("{LOCAL_NOTIFICATIONS}{device_id}")), raw)
        .await?;
    for mut pusher in pushers(client).await? {
        if pusher.get(PUSHER_DEVICE).and_then(Value::as_str) != Some(device_id) || pusher.get(PUSHER_ENABLED).is_none() {
            continue;
        }
        pusher[PUSHER_ENABLED] = on.into();
        authed(client, matrix_sdk::reqwest::Method::POST, "pushers/set", Some(&pusher)).await?;
    }
    Ok(())
}

/// The account's sessions: this one first, then the most recently seen.
/// Dehydrated devices (offline key holders, not real sessions) are left out.
pub async fn list(client: &Client) -> Result<Vec<DeviceInfo>> {
    let response = client.devices().await?;
    let user_id = client.user_id().ok_or(Error::NotLoggedIn)?;
    let current = client.device_id().map(|id| id.to_owned());
    let keys = client.encryption().get_user_devices(user_id).await.ok();
    // Each session's pushers, and whether any of them is on.
    let mut pushed = std::collections::HashMap::<String, bool>::new();
    for p in pushers(client).await.unwrap_or_default() {
        if let Some(device) = p.get(PUSHER_DEVICE).and_then(Value::as_str) {
            let on = p.get(PUSHER_ENABLED).and_then(Value::as_bool).unwrap_or(true);
            *pushed.entry(device.to_owned()).or_default() |= on;
        }
    }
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
                app_name: None,
                app_version: None,
                os: None,
                notifications: true,
                pushed: pushed.contains_key(d.device_id.as_str()),
            })
        })
        .collect();
    for d in &mut devices {
        (d.app_name, d.app_version, d.os) = client_info(client, &d.device_id).await;
        d.notifications = !device_silenced(client, &d.device_id).await && pushed.get(&d.device_id) != Some(&false);
    }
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

/// Deletes the account for good (deactivates it): signed out everywhere,
/// out of every room, and its name can't be taken again. `erase` also asks
/// the homeserver to keep its messages from anyone who hadn't seen them.
/// Like [`sign_out`]: a password account is asked for it first, and an
/// account on an authentication service is deleted on its page.
pub async fn delete_account(client: &Client, password: Option<&str>, erase: bool) -> Result<SignOut> {
    if matches!(client.auth_api(), Some(AuthApi::OAuth(_)))
        && let Some(url) = account_page(client, Page::Delete).await
    {
        return Ok(SignOut::AccountPage(url));
    }
    let account = client.account();
    let info = match account.deactivate(None, None, erase).await {
        Ok(_) => return Ok(SignOut::Done),
        Err(e) => match e.as_uiaa_response() {
            Some(info) => info.clone(),
            None if matches!(e.client_api_error_kind(), Some(ErrorKind::Unrecognized)) => {
                return match account_page(client, Page::Delete).await {
                    Some(url) => Ok(SignOut::AccountPage(url)),
                    None => Err(Error::Devices("the homeserver doesn't let apps delete accounts".into())),
                };
            }
            None => return Err(e.into()),
        },
    };
    if !info.flows.iter().any(|f| f.stages == [AuthType::Password]) {
        return match account_page(client, Page::Delete).await {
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
    match account.deactivate(None, Some(uiaa::AuthData::Password(auth)), erase).await {
        Ok(_) => Ok(SignOut::Done),
        Err(e) if e.as_uiaa_response().is_some() => Ok(SignOut::WrongPassword),
        Err(e) => Err(e.into()),
    }
}

/// A page of the account's website.
pub enum Page<'a> {
    /// The account as a whole: name, email, password.
    Account,
    /// Deleting the account, where the service has a page for it; the
    /// account's page otherwise.
    Delete,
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
        Page::Delete => delete_action(&metadata.account_management_actions_supported),
    };
    metadata
        .account_management_url_with_action(action)
        .map(|url| url.to_string())
}

/// Where an authentication service deletes accounts: its own page for it,
/// unless it lists what it can and leaves that out, when it's the
/// account's page, if anywhere.
fn delete_action(supported: &BTreeSet<AccountManagementAction>) -> AccountManagementActionData<'static> {
    if supported.is_empty() || supported.contains(&AccountManagementAction::AccountDeactivate) {
        AccountManagementActionData::AccountDeactivate
    } else {
        AccountManagementActionData::Profile
    }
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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn accounts_are_deleted_where_the_service_says() {
        use AccountManagementAction as A;
        let deactivate = |s: &[A]| {
            matches!(delete_action(&s.iter().cloned().collect()), AccountManagementActionData::AccountDeactivate)
        };
        // Says nothing, or lists it: its own page.
        assert!(deactivate(&[]));
        assert!(deactivate(&[A::Profile, A::AccountDeactivate]));
        // Lists others only: the account's page.
        assert!(!deactivate(&[A::Profile, A::DevicesList]));
    }
}
