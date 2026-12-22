//! Scanning the QR code another client shows, against a real homeserver
//! (`MISCORD_TEST_HOMESERVER`, as `homeserver.rs`). A test binary of its own:
//! whether this device can scan is the whole process's
//! ([miscord_core::verification::set_can_scan]), and turned on among the
//! other tests it would change how their sessions verify each other.

#![recursion_limit = "256"]

use std::path::PathBuf;
use std::sync::Arc;
use std::sync::atomic::{AtomicU32, Ordering};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use matrix_sdk::Client;
use matrix_sdk::ruma::api::client::account::register::v3::Request as RegisterRequest;
use matrix_sdk::ruma::api::client::uiaa::{AuthData, Dummy};
use miscord_core::Session;

const PASSWORD: &str = "correct horse battery staple";
const WAIT: Duration = Duration::from_secs(60);

macro_rules! homeserver_or_skip {
    () => {
        match std::env::var("MISCORD_TEST_HOMESERVER").ok().filter(|s| !s.is_empty()) {
            Some(hs) => hs,
            None => {
                eprintln!("MISCORD_TEST_HOMESERVER not set; skipping");
                return;
            }
        }
    };
}

fn unique(prefix: &str) -> String {
    static N: AtomicU32 = AtomicU32::new(0);
    let now = SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_millis();
    format!("{prefix}{now}x{}", N.fetch_add(1, Ordering::SeqCst))
}

/// Beside `homeserver.rs`'s, which clears out old ones.
fn scratch_dir() -> PathBuf {
    let dir = std::env::temp_dir().join("miscord-tests").join(unique("qr"));
    std::fs::create_dir_all(&dir).unwrap();
    dir
}

async fn register(hs: &str, prefix: &str) -> Client {
    let client = Client::builder().homeserver_url(hs).build().await.unwrap();
    let mut request = RegisterRequest::new();
    request.username = Some(unique(prefix));
    request.password = Some(PASSWORD.to_owned());
    request.auth = Some(AuthData::Dummy(Dummy::new()));
    client.matrix_auth().register(request).await.unwrap();
    client
}

fn localpart(client: &Client) -> String {
    client.user_id().unwrap().localpart().to_owned()
}

async fn start(hs: &str, user: &str, data_dir: &std::path::Path, sliding: bool) -> Arc<Session> {
    let (session, _secret) = Session::login(data_dir, hs, user, PASSWORD, None).await.unwrap();
    let session = Arc::new(session);
    if !sliding {
        session.disable_sliding_sync();
    }
    let syncing = session.clone();
    tokio::spawn(async move { syncing.sync(|_| {}).await });
    session
}

/// Verifying this session with a client that shows QR codes but can't scan
/// them, as Element on a computer: Miscord, with a camera, offers to scan
/// it rather than starting emoji, reads it (here its data, as the camera
/// would), and both end verified once the other side says it worked.
#[tokio::test(flavor = "multi_thread")]
async fn a_new_session_scans_the_code_another_shows() {
    use futures_util::StreamExt;
    use matrix_sdk::config::SyncSettings;
    use matrix_sdk::encryption::verification::QrVerificationState;
    use matrix_sdk::ruma::events::key::verification::VerificationMethod;
    use matrix_sdk::ruma::events::key::verification::request::ToDeviceKeyVerificationRequestEvent;
    use miscord_core::verification::Step;

    let hs = homeserver_or_skip!();
    let phone = register(&hs, "codeshower").await;
    let name = localpart(&phone);
    phone
        .encryption()
        .bootstrap_cross_signing(Some(AuthData::Password(matrix_sdk::ruma::api::client::uiaa::Password::new(
            matrix_sdk::ruma::api::client::uiaa::UserIdentifier::Matrix(
                matrix_sdk::ruma::api::client::uiaa::MatrixUserIdentifier::new(name.clone()),
            ),
            PASSWORD.to_owned(),
        ))))
        .await
        .unwrap();
    let (tx, mut rx) = tokio::sync::mpsc::unbounded_channel();
    phone.add_event_handler(move |event: ToDeviceKeyVerificationRequestEvent, client: Client| {
        let tx = tx.clone();
        async move {
            for _ in 0..50 {
                if let Some(request) =
                    client.encryption().get_verification_request(&event.sender, &event.content.transaction_id).await
                {
                    let _ = tx.send(request);
                    return;
                }
                tokio::time::sleep(Duration::from_millis(200)).await;
            }
        }
    });
    let syncing = phone.clone();
    tokio::spawn(async move { syncing.sync(SyncSettings::new()).await });

    miscord_core::verification::set_can_scan(true);
    let new = start(&hs, &name, &scratch_dir(), true).await;
    let device = phone.device_id().unwrap().to_owned();
    tokio::time::timeout(WAIT, async {
        while new.client().encryption().get_device(phone.user_id().unwrap(), &device).await.unwrap().is_none() {
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    })
    .await
    .expect("the new session knows the phone's");
    let mine = new.client().device_id().unwrap().to_owned();
    tokio::time::timeout(WAIT, async {
        while phone.encryption().get_device(phone.user_id().unwrap(), &mine).await.unwrap().is_none() {
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    })
    .await
    .expect("the phone knows the new session");
    let ours = tokio::time::timeout(WAIT, async {
        loop {
            if let Ok(v) = new.verify_this_session().await {
                return v;
            }
            tokio::time::sleep(Duration::from_millis(500)).await;
        }
    })
    .await
    .expect("the request goes out");
    let request = tokio::time::timeout(WAIT, rx.recv()).await.expect("the phone is asked").unwrap();
    request
        .accept_with_methods(vec![
            VerificationMethod::SasV1,
            VerificationMethod::QrCodeShowV1,
            VerificationMethod::ReciprocateV1,
        ])
        .await
        .unwrap();

    tokio::time::timeout(WAIT, ours.steps().wait_for(|s| matches!(s, Step::ScanQr | Step::Cancelled(_))))
        .await
        .expect("offered to scan")
        .unwrap();
    assert_eq!(*ours.steps().borrow(), Step::ScanQr);

    // Their code, as the camera reads it: not one at all first, then theirs.
    let shown = request.generate_qr_code().await.unwrap().expect("the other side shows a code");
    assert!(ours.scan_qr(b"https://example.org".to_vec()).await.is_err());
    ours.scan_qr(shown.to_bytes().unwrap()).await.unwrap();
    tokio::time::timeout(WAIT, ours.steps().wait_for(|s| matches!(s, Step::QrReciprocated | Step::Cancelled(_))))
        .await
        .expect("waiting on them")
        .unwrap();
    assert_eq!(*ours.steps().borrow(), Step::QrReciprocated);
    tokio::time::timeout(WAIT, async {
        while !matches!(shown.state(), QrVerificationState::Scanned) {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("they see it scanned");
    shown.confirm().await.unwrap();
    let step = tokio::time::timeout(WAIT, ours.steps().wait_for(|s| matches!(s, Step::Done | Step::Cancelled(_))))
        .await
        .expect("done")
        .unwrap()
        .clone();
    assert_eq!(step, Step::Done);
    tokio::time::timeout(WAIT, async {
        let mut security = Box::pin(new.security());
        while let Some(s) = security.next().await {
            if s.verified {
                break;
            }
        }
    })
    .await
    .expect("the new session is verified");
}
