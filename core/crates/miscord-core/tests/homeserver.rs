//! Sync against a real homeserver.
//!
//! Skipped unless `MISCORD_TEST_HOMESERVER` points at a disposable server
//! with open registration, such as the one `scripts/test-homeserver.sh start`
//! runs on http://localhost:8008.

// matrix-sdk-ui timeline futures nest deeply enough to hit the default limit.
#![recursion_limit = "256"]
use std::path::PathBuf;
use std::sync::Arc;
use std::sync::atomic::{AtomicU32, Ordering};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use matrix_sdk::Client;
use matrix_sdk::ruma::api::client::account::register::v3::Request as RegisterRequest;
use matrix_sdk::ruma::api::client::room::create_room::v3::{CreationContent, Request as CreateRoom};
use matrix_sdk::ruma::api::client::uiaa::{AuthData, Dummy};
use matrix_sdk::ruma::events::room::message::RoomMessageEventContent;
use matrix_sdk::ruma::events::space::child::SpaceChildEventContent;
use matrix_sdk::ruma::room::RoomType;
use matrix_sdk::ruma::serde::Raw;
use matrix_sdk::ruma::{OwnedRoomId, OwnedServerName, OwnedUserId};
use miscord_core::Session;
use miscord_core::compose::Draft;
use miscord_core::snapshot::ServerList;

const PASSWORD: &str = "correct horse battery staple";
const WAIT: Duration = Duration::from_secs(60);

fn homeserver() -> Option<String> {
    // RUST_LOG=matrix_sdk=debug shows what sync is doing.
    let _ = tracing_subscriber::fmt().with_env_filter(tracing_subscriber::EnvFilter::from_default_env()).with_test_writer().try_init();
    std::env::var("MISCORD_TEST_HOMESERVER").ok().filter(|s| !s.is_empty())
}

macro_rules! homeserver_or_skip {
    () => {
        match homeserver() {
            Some(hs) => hs,
            None => {
                eprintln!("MISCORD_TEST_HOMESERVER not set; skipping");
                return;
            }
        }
    };
}

/// A name no earlier run has used, since the server keeps its accounts.
fn unique(prefix: &str) -> String {
    static N: AtomicU32 = AtomicU32::new(0);
    let now = SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_millis();
    format!("{prefix}{now}x{}", N.fetch_add(1, Ordering::SeqCst))
}

/// A folder for a test's stores, under one parent so they don't litter the
/// temp folder. Sessions outlive the test functions, so instead of each
/// test cleaning up, the first call clears out earlier runs' folders.
fn scratch_dir() -> PathBuf {
    static CLEARED: std::sync::Once = std::sync::Once::new();
    let parent = std::env::temp_dir().join("miscord-tests");
    CLEARED.call_once(|| {
        let stale = SystemTime::now() - std::time::Duration::from_secs(60 * 60);
        for entry in std::fs::read_dir(&parent).into_iter().flatten().flatten() {
            if entry.metadata().and_then(|m| m.modified()).is_ok_and(|t| t < stale) {
                let _ = std::fs::remove_dir_all(entry.path());
            }
        }
    });
    let dir = parent.join(unique(""));
    std::fs::create_dir_all(&dir).unwrap();
    dir
}

/// A folder whose session shares keys with, and reads from, sessions nobody
/// verified, as with "Only sessions their owners verified" turned off: for
/// tests about other things whose other sessions are plain clients or second
/// sign-ins left unverified.
fn trusting_dir() -> PathBuf {
    let dir = scratch_dir();
    let choices = miscord_core::identity_warnings::CryptoChoices { verified_sessions_only: false };
    miscord_core::identity_warnings::set_choices(&dir, choices).unwrap();
    dir
}

/// A new account, signed in with a plain matrix-sdk client for setting things up.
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

async fn create_room(client: &Client, name: &str, space: bool, invite: &[OwnedUserId]) -> OwnedRoomId {
    let mut request = CreateRoom::new();
    request.name = Some(name.to_owned());
    request.invite = invite.to_vec();
    if space {
        let mut content = CreationContent::new();
        content.room_type = Some(RoomType::Space);
        request.creation_content = Some(Raw::new(&content).unwrap());
    }
    client.create_room(request).await.unwrap().room_id().to_owned()
}

async fn add_child(client: &Client, space: &OwnedRoomId, child: &OwnedRoomId) {
    let server: OwnedServerName = client.user_id().unwrap().server_name().to_owned();
    let room = client.get_room(space).unwrap();
    room.send_state_event_for_key(child, SpaceChildEventContent::new(vec![server])).await.unwrap();
}

/// Sign in as `user` through [`Session`] and start syncing in the background.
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

async fn wait_for(session: &Session, what: &str, f: impl Fn(&ServerList) -> bool) {
    let mut servers = session.servers();
    if tokio::time::timeout(WAIT, servers.wait_for(|list| f(list))).await.is_err() {
        panic!("timed out waiting for {what}; have {:#?}", *servers.borrow());
    }
}

fn joined_rooms(list: &ServerList) -> usize {
    list.servers.iter().map(|s| s.all_channels().filter(|c| c.joined).count()).sum::<usize>()
        + list.orphans.len()
        + list.direct_messages.len()
}

/// The room list fills in, servers and all, past the first batch sliding
/// sync asks for; a message from someone else then notifies.
async fn rooms_and_live_messages(sliding: bool) {
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "owner").await;
    let friend = register(&hs, "friend").await;
    let me = owner.user_id().unwrap().to_owned();

    let space = create_room(&owner, "Test Server", true, &[]).await;
    for name in ["general", "random"] {
        let channel = create_room(&owner, name, false, &[]).await;
        add_child(&owner, &space, &channel).await;
    }
    // More rooms than sliding sync's first batch of 20, and its later ones of 100.
    const LOOSE: usize = 130;
    for i in 0..LOOSE {
        create_room(&owner, &format!("room {i}"), false, &[]).await;
    }
    let shared = create_room(&friend, "with friend", false, &[me]).await;
    owner.join_room_by_id(&shared).await.unwrap();

    let session = start(&hs, &localpart(&owner), &scratch_dir(), sliding).await;
    wait_for(&session, "every room", |list| {
        list.servers.iter().any(|s| {
            s.name.as_deref() == Some("Test Server")
                && s.all_channels().filter(|c| c.joined).count() == 2
        }) && joined_rooms(list) == 2 + LOOSE + 1
    })
    .await;
    assert_eq!(session.uses_sliding_sync(), Some(sliding));

    // Wait for the first sync to settle so the message counts as live.
    let mut notifications = session.notifications();
    tokio::time::sleep(Duration::from_secs(2)).await;
    friend
        .get_room(&shared)
        .unwrap()
        .send(RoomMessageEventContent::text_plain("hello from the other side"))
        .await
        .unwrap();
    let n = tokio::time::timeout(WAIT, notifications.recv()).await.expect("no notification").unwrap();
    assert_eq!(n.room_id, shared.as_str());
    assert_eq!(n.body, "hello from the other side");
    wait_for(&session, "the unread room", |list| {
        list.orphans.iter().any(|r| r.room_id == shared.as_str() && r.unread.notifications > 0)
    })
    .await;
}

#[tokio::test(flavor = "multi_thread")]
async fn sliding_sync_brings_rooms_and_live_messages() {
    rooms_and_live_messages(true).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn plain_sync_brings_rooms_and_live_messages() {
    rooms_and_live_messages(false).await;
}

/// Coming back after a restart catches up on what was missed, without it
/// notifying, and the timeline of an opened room keeps up with new messages.
#[tokio::test(flavor = "multi_thread")]
async fn restored_session_catches_up() {
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "owner").await;
    let friend = register(&hs, "friend").await;
    let me = owner.user_id().unwrap().to_owned();
    let shared = create_room(&friend, "catch up", false, &[me]).await;
    owner.join_room_by_id(&shared).await.unwrap();
    let send = |text: &'static str| {
        let room = friend.get_room(&shared).unwrap();
        async move { room.send(RoomMessageEventContent::text_plain(text)).await.unwrap() }
    };

    let dir = scratch_dir();
    let (session, secret) = Session::login(&dir, &hs, &localpart(&owner), PASSWORD, None).await.unwrap();
    let session = Arc::new(session);
    let syncing = session.clone();
    let task = tokio::spawn(async move { syncing.sync(|_| {}).await });
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    assert_eq!(session.uses_sliding_sync(), Some(true));
    task.abort();
    let _ = task.await;
    drop(session);

    send("while you were away").await;

    let session = Arc::new(Session::restore(&dir, &secret, None).await.unwrap());
    let mut notifications = session.notifications();
    let syncing = session.clone();
    tokio::spawn(async move { syncing.sync(|_| {}).await });
    wait_for(&session, "the missed message", |list| {
        list.orphans.iter().any(|r| r.room_id == shared.as_str() && r.unread.notifications > 0)
    })
    .await;
    assert!(notifications.try_recv().is_err(), "a caught-up message notified");

    // An open room gets every new message, not just the newest.
    let timeline =
        session.timeline(shared.as_str(), miscord_core::timeline::TimelineKind::Standalone, None).await.unwrap();
    send("one").await;
    send("two").await;
    send("three").await;
    let has_all = |text: &str| ["one", "two", "three"].iter().all(|m| text.contains(&format!("\"{m}\"")));
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let (entries, _) = timeline.subscribe().await;
        if has_all(&format!("{entries:?}")) {
            break;
        }
        assert!(tokio::time::Instant::now() < deadline, "timeline is missing messages: {entries:#?}");
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
}

/// Someone who has been on plain sync updates to a version with sliding
/// sync: their stored rooms carry over and new messages keep arriving.
#[tokio::test(flavor = "multi_thread")]
async fn plain_sync_store_moves_to_sliding_sync() {
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "owner").await;
    let friend = register(&hs, "friend").await;
    let me = owner.user_id().unwrap().to_owned();
    let space = create_room(&owner, "Old Server", true, &[]).await;
    let channel = create_room(&owner, "general", false, &[]).await;
    add_child(&owner, &space, &channel).await;
    let shared = create_room(&friend, "upgrade", false, &[me]).await;
    owner.join_room_by_id(&shared).await.unwrap();

    let dir = scratch_dir();
    let (session, secret) = Session::login(&dir, &hs, &localpart(&owner), PASSWORD, None).await.unwrap();
    let session = Arc::new(session);
    session.disable_sliding_sync();
    let syncing = session.clone();
    let task = tokio::spawn(async move { syncing.sync(|_| {}).await });
    wait_for(&session, "the rooms", |list| {
        list.servers.iter().any(|s| s.name.as_deref() == Some("Old Server")) && list.orphans.len() == 1
    })
    .await;
    assert_eq!(session.uses_sliding_sync(), Some(false));
    task.abort();
    let _ = task.await;
    drop(session);

    let session = Arc::new(Session::restore(&dir, &secret, None).await.unwrap());
    // Restored from the store before any sync.
    assert!(session.servers().borrow().servers.iter().any(|s| s.name.as_deref() == Some("Old Server")));
    let mut notifications = session.notifications();
    let syncing = session.clone();
    tokio::spawn(async move { syncing.sync(|_| {}).await });
    wait_for(&session, "the rooms", |list| {
        list.servers.iter().any(|s| s.name.as_deref() == Some("Old Server")) && list.orphans.len() == 1
    })
    .await;
    tokio::time::sleep(Duration::from_secs(2)).await;
    friend.get_room(&shared).unwrap().send(RoomMessageEventContent::text_plain("after the update")).await.unwrap();
    let n = tokio::time::timeout(WAIT, notifications.recv()).await.expect("no notification").unwrap();
    assert_eq!(n.body, "after the update");
    assert_eq!(session.uses_sliding_sync(), Some(true));
}

/// A push or periodic check, with no sync running, finds what arrived
/// since and leaves out rooms that were read.
#[tokio::test(flavor = "multi_thread")]
async fn background_check_finds_new_messages() {
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "owner").await;
    let friend = register(&hs, "friend").await;
    let me = owner.user_id().unwrap().to_owned();
    let shared = create_room(&friend, "background", false, &[me]).await;
    owner.join_room_by_id(&shared).await.unwrap();

    let dir = scratch_dir();
    let (session, secret) = Session::login(&dir, &hs, &localpart(&owner), PASSWORD, None).await.unwrap();
    let session = Arc::new(session);
    let syncing = session.clone();
    let task = tokio::spawn(async move { syncing.sync(|_| {}).await });
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    task.abort();
    let _ = task.await;
    drop(session);

    // As after the app was closed: a fresh process restores the session.
    let session = Session::restore(&dir, &secret, None).await.unwrap();
    assert!(session.background_check(Duration::from_secs(20)).await.unwrap().is_empty());
    friend.get_room(&shared).unwrap().send(RoomMessageEventContent::text_plain("ping")).await.unwrap();
    let found = session.background_check(Duration::from_secs(20)).await.unwrap();
    assert_eq!(found.iter().map(|n| n.body.as_str()).collect::<Vec<_>>(), ["ping"]);
    assert_eq!(session.uses_sliding_sync(), Some(true));
    // Nothing new since.
    assert!(session.background_check(Duration::from_secs(20)).await.unwrap().is_empty());
}

/// Read on the laptop while the phone's app is closed: the push the
/// homeserver sends for the new unread count wakes a background check,
/// which counts the room read, so its notification can go.
#[tokio::test(flavor = "multi_thread")]
async fn a_background_check_sees_a_room_read_elsewhere() {
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "pocket").await;
    let friend = register(&hs, "chatty").await;
    let me = owner.user_id().unwrap().to_owned();
    let shared = create_room(&friend, "read elsewhere", false, &[me]).await;
    owner.join_room_by_id(&shared).await.unwrap();

    let dir = scratch_dir();
    let (session, secret) = Session::login(&dir, &hs, &localpart(&owner), PASSWORD, None).await.unwrap();
    let session = Arc::new(session);
    let syncing = session.clone();
    let task = tokio::spawn(async move { syncing.sync(|_| {}).await });
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    task.abort();
    let _ = task.await;
    drop(session);

    let rooms = vec![shared.to_string()];
    friend.get_room(&shared).unwrap().send(RoomMessageEventContent::text_plain("are you there?")).await.unwrap();
    let pushed = Session::restore(&dir, &secret, None).await.unwrap();
    let found = pushed.background_check(Duration::from_secs(20)).await.unwrap();
    assert_eq!(found.iter().map(|n| n.body.as_str()).collect::<Vec<_>>(), ["are you there?"]);
    assert!(pushed.read_now(&rooms).is_empty(), "unread on the phone");
    assert!(pushed.read_on_server(&rooms).await.unwrap().is_empty(), "unread on the homeserver");
    drop(pushed);

    let laptop = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let deadline = tokio::time::Instant::now() + WAIT;
    while !laptop.read_now(&rooms).is_empty() || laptop.client().get_room(&shared).is_none() {
        assert!(tokio::time::Instant::now() < deadline, "timed out waiting for the laptop to see it");
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
    laptop.mark_read(shared.as_str()).await.unwrap();

    // Woken before its own sync has caught up, the phone asks the homeserver.
    let behind = Session::restore(&dir, &secret, None).await.unwrap();
    assert!(behind.read_now(&rooms).is_empty(), "the phone's sync is behind");
    let deadline = tokio::time::Instant::now() + WAIT;
    while behind.read_on_server(&rooms).await.unwrap() != rooms {
        assert!(tokio::time::Instant::now() < deadline, "timed out waiting for the homeserver to say it's read");
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
    drop(behind);

    let pushed = Session::restore(&dir, &secret, None).await.unwrap();
    assert!(pushed.background_check(Duration::from_secs(20)).await.unwrap().is_empty());
    assert_eq!(pushed.read_now(&rooms), rooms, "read on the phone once the laptop read it");
}

/// Replying from a notification, in a process of its own, changes the room,
/// and the next check gets its latest messages back: the ones read since
/// don't notify again, only what's new.
#[tokio::test(flavor = "multi_thread")]
async fn messages_read_since_dont_notify_again() {
    use miscord_core::timeline::TimelineKind;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "replier").await;
    let friend = register(&hs, "chatty").await;
    let me = owner.user_id().unwrap().to_owned();
    let shared = create_room(&friend, "replies", false, &[me]).await;
    owner.join_room_by_id(&shared).await.unwrap();

    let dir = scratch_dir();
    let (session, secret) = Session::login(&dir, &hs, &localpart(&owner), PASSWORD, None).await.unwrap();
    let session = Arc::new(session);
    let syncing = session.clone();
    let task = tokio::spawn(async move { syncing.sync(|_| {}).await });
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    task.abort();
    let _ = task.await;
    drop(session);

    let room = friend.get_room(&shared).unwrap();
    for text in ["one", "two", "three"] {
        room.send(RoomMessageEventContent::text_plain(text)).await.unwrap();
    }
    let pushed = Session::restore(&dir, &secret, None).await.unwrap();
    let found = pushed.background_check(Duration::from_secs(20)).await.unwrap();
    assert_eq!(found.last().map(|n| n.body.as_str()), Some("three"));
    drop(pushed);

    // Reply from the notification: its own process sends and reads.
    let replying = Session::restore(&dir, &secret, None).await.unwrap();
    let timeline = replying.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
    timeline.send(&"on it".into(), None).await.unwrap();
    replying.mark_read(shared.as_str()).await.unwrap();
    drop(timeline);
    drop(replying);

    tokio::time::sleep(Duration::from_secs(1)).await;
    room.send(RoomMessageEventContent::text_plain("four")).await.unwrap();
    let next = Session::restore(&dir, &secret, None).await.unwrap();
    let found = next.background_check(Duration::from_secs(20)).await.unwrap();
    assert_eq!(found.iter().map(|n| n.body.as_str()).collect::<Vec<_>>(), ["four"], "only what came after reading");
}

/// The server going away shows as reconnecting, and sync picks up again
/// when it's back. Restarts the test container, so only runs when asked:
/// `MISCORD_TEST_CONTAINER=miscord-test-synapse cargo test -- --ignored`.
#[tokio::test(flavor = "multi_thread")]
#[ignore = "restarts the test homeserver"]
async fn sliding_sync_survives_a_server_restart() {
    let hs = homeserver_or_skip!();
    let Ok(container) = std::env::var("MISCORD_TEST_CONTAINER") else {
        eprintln!("MISCORD_TEST_CONTAINER not set; skipping");
        return;
    };
    let owner = register(&hs, "owner").await;
    let friend = register(&hs, "friend").await;
    let me = owner.user_id().unwrap().to_owned();
    let shared = create_room(&friend, "restart", false, &[me]).await;
    owner.join_room_by_id(&shared).await.unwrap();

    let (session, _) = Session::login(&scratch_dir(), &hs, &localpart(&owner), PASSWORD, None).await.unwrap();
    let session = Arc::new(session);
    let (states_tx, mut states) = tokio::sync::mpsc::unbounded_channel();
    let syncing = session.clone();
    tokio::spawn(async move { syncing.sync(move |state| drop(states_tx.send(state))).await });
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    let mut notifications = session.notifications();

    let status = std::process::Command::new("docker").args(["restart", &container]).status().unwrap();
    assert!(status.success());
    let reconnecting = tokio::time::timeout(WAIT, states.recv()).await.expect("never reconnecting").unwrap();
    assert!(matches!(reconnecting, miscord_core::SyncState::Reconnecting { .. }), "{reconnecting:?}");

    // Once the server answers, a message sent through it arrives.
    let room = friend.get_room(&shared).unwrap();
    tokio::time::timeout(WAIT, async {
        while room.send(RoomMessageEventContent::text_plain("back again")).await.is_err() {
            tokio::time::sleep(Duration::from_secs(1)).await;
        }
    })
    .await
    .expect("server never came back");
    session.retry_sync_now();
    let n = tokio::time::timeout(WAIT, notifications.recv()).await.expect("no notification").unwrap();
    assert_eq!(n.body, "back again");
    let connected = tokio::time::timeout(WAIT, async {
        while let Some(state) = states.recv().await {
            if state == miscord_core::SyncState::Connected {
                return;
            }
        }
    })
    .await;
    assert!(connected.is_ok(), "never said connected");
}

/// Polls a timeline until its entries satisfy `f`.
async fn wait_for_entries(
    timeline: &miscord_core::timeline::RoomTimeline,
    what: &str,
    f: impl Fn(&[miscord_core::timeline::TimelineEntry]) -> bool,
) {
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let (entries, _) = timeline.subscribe().await;
        if f(&entries) {
            return;
        }
        assert!(tokio::time::Instant::now() < deadline, "timed out waiting for {what}: {entries:#?}");
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
}

fn texts(entries: &[miscord_core::timeline::TimelineEntry]) -> Vec<&str> {
    use miscord_core::timeline::{EntryContent, TimelineEntry};
    entries
        .iter()
        .filter_map(|e| match e {
            TimelineEntry::Event(e) => match &e.content {
                EntryContent::Text { body, .. } => Some(body.as_str()),
                _ => None,
            },
            _ => None,
        })
        .collect()
}

fn thread_replies(entries: &[miscord_core::timeline::TimelineEntry], root: &str) -> u32 {
    use miscord_core::timeline::{EntryContent, TimelineEntry};
    entries
        .iter()
        .find_map(|e| match e {
            TimelineEntry::Event(e) if matches!(&e.content, EntryContent::Text { body, .. } if body == root) => {
                Some(e.thread.as_ref().map_or(0, |t| t.replies))
            }
            _ => None,
        })
        .unwrap_or(0)
}

/// Thread replies stay out of the channel and show as a count on their
/// root; the thread's own timeline has them, and replies sent there join
/// the thread. The thread list finds it.
#[tokio::test(flavor = "multi_thread")]
async fn threads_have_their_own_timeline() {
    use matrix_sdk::ruma::events::relation::Thread;
    use matrix_sdk::ruma::events::room::message::Relation;
    use miscord_core::timeline::TimelineKind;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "owner").await;
    let friend = register(&hs, "friend").await;
    let me = owner.user_id().unwrap().to_owned();
    let shared = create_room(&friend, "threads", false, &[me]).await;
    owner.join_room_by_id(&shared).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    let room = friend.get_room(&shared).unwrap();
    let root = room.send(RoomMessageEventContent::text_plain("thread root")).await.unwrap().response.event_id;
    let mut reply = RoomMessageEventContent::text_plain("in the thread");
    reply.relates_to = Some(Relation::Thread(Thread::plain(root.clone(), root.clone())));
    room.send(reply).await.unwrap();
    room.send(RoomMessageEventContent::text_plain("in the channel")).await.unwrap();

    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;

    let channel = session.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
    wait_for_entries(&channel, "the channel messages", |e| {
        texts(e).contains(&"in the channel") && thread_replies(e, "thread root") == 1
    })
    .await;
    let (entries, _) = channel.subscribe().await;
    assert!(!texts(&entries).contains(&"in the thread"), "a thread reply showed in the channel");

    let thread = session.timeline(shared.as_str(), TimelineKind::Standalone, Some(root.as_str())).await.unwrap();
    // The root comes with the start of the thread, as the list scrolls up.
    while !thread.paginate_back(20).await.unwrap() {}
    wait_for_entries(&thread, "the thread", |e| {
        let t = texts(e);
        t.contains(&"thread root") && t.contains(&"in the thread") && !t.contains(&"in the channel")
    })
    .await;

    thread.send(&"my reply".into(), None).await.unwrap();
    wait_for_entries(&thread, "my reply in the thread", |e| texts(e).contains(&"my reply")).await;
    wait_for_entries(&channel, "the count to go up", |e| thread_replies(e, "thread root") == 2).await;
    let (entries, _) = channel.subscribe().await;
    assert!(!texts(&entries).contains(&"my reply"), "my thread reply showed in the channel");

    let threads = session.threads(shared.as_str()).unwrap();
    threads.paginate().await.unwrap();
    let mut list = Box::pin(threads.subscribe());
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let items = tokio::time::timeout_at(deadline, futures_util::StreamExt::next(&mut list))
            .await
            .expect("timed out waiting for the thread list")
            .unwrap();
        if let [item] = items.as_slice()
            && item.root.event_id == root.as_str()
            && item.replies == 2
        {
            assert_eq!(item.root.body, "thread root");
            break;
        }
    }
}

/// Reactions to our messages notify once we choose, and only those: not
/// reactions to someone else's message.
#[tokio::test(flavor = "multi_thread")]
async fn reactions_to_our_messages_notify_when_chosen() {
    use matrix_sdk::ruma::events::reaction::ReactionEventContent;
    use matrix_sdk::ruma::events::relation::Annotation;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "reacted").await;
    let friend = register(&hs, "reactor").await;
    let me = owner.user_id().unwrap().to_owned();
    let shared = create_room(&friend, "reactions", false, std::slice::from_ref(&me)).await;
    owner.join_room_by_id(&shared).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    let theirs = friend.get_room(&shared).unwrap();
    let mine = owner.get_room(&shared).unwrap();

    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    let mut notifications = session.notifications();
    tokio::time::sleep(Duration::from_secs(2)).await;
    let said = mine.send(RoomMessageEventContent::text_plain("my message")).await.unwrap().response.event_id;
    let their_own = theirs.send(RoomMessageEventContent::text_plain("their message")).await.unwrap().response.event_id;
    let react = async |to: &matrix_sdk::ruma::OwnedEventId, key: &str| {
        theirs.send(ReactionEventContent::new(Annotation::new(to.clone(), key.to_owned()))).await.unwrap();
    };
    let mut until = async |last: &str| {
        let mut bodies = Vec::new();
        loop {
            let n = tokio::time::timeout(WAIT, notifications.recv()).await.expect("a notification").unwrap();
            bodies.push(n.body.clone());
            if n.body == last {
                return bodies;
            }
        }
    };
    assert_eq!(until("their message").await, ["their message"]);

    // Off to begin with.
    react(&said, "👍").await;
    theirs.send(RoomMessageEventContent::text_plain("first")).await.unwrap();
    assert_eq!(until("first").await, ["first"]);

    session
        .set_account_settings(miscord_core::reaction_notifications::SETTING, r#"{"where":"everywhere"}"#)
        .await
        .unwrap();
    tokio::time::sleep(Duration::from_secs(2)).await;
    react(&their_own, "😂").await;
    react(&said, "🎉").await;
    theirs.send(RoomMessageEventContent::text_plain("second")).await.unwrap();
    assert_eq!(until("second").await, ["Reacted 🎉 to: my message", "second"]);

    // Direct messages only, and this isn't one.
    session
        .set_account_settings(miscord_core::reaction_notifications::SETTING, r#"{"where":"direct"}"#)
        .await
        .unwrap();
    tokio::time::sleep(Duration::from_secs(2)).await;
    react(&said, "🔥").await;
    theirs.send(RoomMessageEventContent::text_plain("third")).await.unwrap();
    assert_eq!(until("third").await, ["third"]);
}

/// What notifies, as picked: a bot's notice and a sticker as a message
/// does, and an edit only when it mentions us anew. The rules follow the
/// default level, and are set once.
#[tokio::test(flavor = "multi_thread")]
async fn notices_stickers_and_edits_that_mention_us_notify() {
    use matrix_sdk::room::edit::EditedContent;
    use matrix_sdk::ruma::api::client::push::get_pushrules_all;
    use matrix_sdk::ruma::events::Mentions;
    use matrix_sdk::ruma::events::room::ImageInfo;
    use matrix_sdk::ruma::events::room::message::RoomMessageEventContentWithoutRelation;
    use matrix_sdk::ruma::events::sticker::StickerEventContent;
    use miscord_model::spaces::NotifyLevel;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "notified").await;
    let friend = register(&hs, "poster").await;
    let me = owner.user_id().unwrap().to_owned();
    let shared = create_room(&friend, "what notifies", false, std::slice::from_ref(&me)).await;
    owner.join_room_by_id(&shared).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    let theirs = friend.get_room(&shared).unwrap();

    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    let rules = async || owner.send(get_pushrules_all::v3::Request::new()).await.unwrap().global;
    let deadline = tokio::time::Instant::now() + WAIT;
    while rules().await.underride.get(miscord_core::notify_rules::STICKER_DIRECT).is_none() {
        assert!(tokio::time::Instant::now() < deadline, "the rules were never set");
        tokio::time::sleep(Duration::from_millis(300)).await;
    }
    assert!(!rules().await.override_.get(".m.rule.suppress_notices").unwrap().enabled);

    let mut notifications = session.notifications();
    tokio::time::sleep(Duration::from_secs(2)).await;
    theirs.send(RoomMessageEventContent::notice_plain("a feed's new post")).await.unwrap();
    let sticker = StickerEventContent::new("wave".to_owned(), ImageInfo::new(), "mxc://localhost/wave".into());
    theirs.send(sticker).await.unwrap();
    let hello = theirs.send(RoomMessageEventContent::text_plain("hello")).await.unwrap().response.event_id;
    let edit = async |text: &str, mentions: Mentions| {
        let content = RoomMessageEventContentWithoutRelation::text_plain(text).add_mentions(mentions);
        let edit = theirs.make_edit_event(&hello, EditedContent::RoomMessage(content)).await.unwrap();
        theirs.send(edit).await.unwrap();
    };
    edit("hello you", Mentions::with_user_ids([me.clone()])).await;
    // No one new.
    edit("hello there", Mentions::new()).await;
    theirs.send(RoomMessageEventContent::text_plain("end")).await.unwrap();
    let mut bodies = Vec::new();
    while bodies.last().is_none_or(|b| b != "end") {
        let n = tokio::time::timeout(WAIT, notifications.recv()).await.expect("a notification").unwrap();
        bodies.push(n.body.clone());
    }
    assert_eq!(bodies, ["a feed's new post", "Sent a sticker", "hello", "hello you", "end"]);

    // Stickers follow the default level for DMs.
    session.set_default_notify_level(true, NotifyLevel::Mentions).await.unwrap();
    let direct = rules().await.underride.get(miscord_core::notify_rules::STICKER_DIRECT).unwrap().actions.clone();
    assert!(direct.is_empty());
    session.set_default_notify_level(true, NotifyLevel::All).await.unwrap();
    assert!(!rules().await.underride.get(miscord_core::notify_rules::STICKER_DIRECT).unwrap().actions.is_empty());

    // Set once: a rule turned back on (another app's setting) stays so.
    let on = matrix_sdk::ruma::api::client::push::set_pushrule_enabled::v3::Request::new(
        matrix_sdk::ruma::api::client::push::RuleKind::Override,
        ".m.rule.suppress_notices".to_owned(),
        true,
    );
    owner.send(on).await.unwrap();
    miscord_core::notify_rules::ensure(&owner).await.unwrap();
    assert!(rules().await.override_.get(".m.rule.suppress_notices").unwrap().enabled);
}

/// Answers to what we posted notify us: a group of ours joined, a
/// checklist of ours ticked, a poll we voted in ended; not a leave, an
/// untick, or a poll we didn't vote in. A poll's end doesn't notify
/// otherwise.
#[tokio::test(flavor = "multi_thread")]
async fn answers_to_our_posts_notify_us() {
    use miscord_core::{checklists, lfg, polls};
    use serde_json::json;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "poster").await;
    let friend = register(&hs, "answerer").await;
    let me = owner.user_id().unwrap().to_owned();
    let shared = create_room(&friend, "answers", false, std::slice::from_ref(&me)).await;
    owner.join_room_by_id(&shared).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    let theirs = friend.get_room(&shared).unwrap();
    let mine = owner.get_room(&shared).unwrap();

    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    let mut notifications = session.notifications();
    let mut until = async |last: &str| {
        let mut bodies = Vec::new();
        while bodies.last().is_none_or(|b: &String| b != last) {
            let n = tokio::time::timeout(WAIT, notifications.recv()).await.expect("a notification").unwrap();
            bodies.push(n.body.clone());
        }
        bodies
    };
    let group = lfg::content("Helldivers 2", 4, None, None).unwrap();
    let group = mine.send_raw("m.room.message", group).await.unwrap().response.event_id;
    let list = checklists::content("Game night", &["Snacks".into(), "Dice".into()], true).unwrap();
    let list_id = mine.send_raw("m.room.message", list).await.unwrap().response.event_id;
    let poll = |q: &str| {
        json!({
            polls::START: {"question": {"org.matrix.msc1767.text": q}, "kind": "org.matrix.msc3381.poll.disclosed",
                           "max_selections": 1, "answers": [{"id": "y", "org.matrix.msc1767.text": "Yes"}]},
            "org.matrix.msc1767.text": q,
        })
    };
    let voted = theirs.send_raw(polls::START, poll("Pizza?")).await.unwrap().response.event_id;
    let not_voted = theirs.send_raw(polls::START, poll("Tacos?")).await.unwrap().response.event_id;
    let response = json!({"m.relates_to": {"rel_type": "m.reference", "event_id": voted},
                          "org.matrix.msc3381.poll.response": {"answers": ["y"]}});
    mine.send_raw("org.matrix.msc3381.poll.response", response).await.unwrap();
    // Items' IDs, as the checklist has them.
    let items: Vec<String> = {
        let raw = mine.load_or_fetch_event(&list_id, None).await.unwrap();
        let json: serde_json::Value = serde_json::from_str(raw.raw().json().get()).unwrap();
        checklists::of(&json["content"]).unwrap().items.into_iter().map(|i| i.id).collect()
    };
    // What came before (the polls started) out of the way.
    theirs.send(RoomMessageEventContent::text_plain("ready")).await.unwrap();
    until("ready").await;
    theirs.send_raw(lfg::JOIN, lfg::join_content(group.as_str(), true)).await.unwrap();
    theirs.send_raw(lfg::JOIN, lfg::join_content(group.as_str(), false)).await.unwrap();
    theirs
        .send_raw(checklists::TICK, checklists::tick_content(list_id.as_str(), &items[..1], true))
        .await
        .unwrap();
    theirs
        .send_raw(checklists::TICK, checklists::tick_content(list_id.as_str(), &items[..1], false))
        .await
        .unwrap();
    let end = |poll: &matrix_sdk::ruma::OwnedEventId| {
        json!({"m.relates_to": {"rel_type": "m.reference", "event_id": poll},
               "org.matrix.msc3381.poll.end": {}, "org.matrix.msc1767.text": "Ended"})
    };
    theirs.send_raw(polls::END, end(&not_voted)).await.unwrap();
    theirs.send_raw(polls::END, end(&voted)).await.unwrap();
    theirs.send(RoomMessageEventContent::text_plain("end")).await.unwrap();
    assert_eq!(
        until("end").await,
        [
            "Joined your group for Helldivers 2 (2 of 4)",
            "Ticked Snacks on: Game night",
            "Ended the poll you voted in: Pizza?",
            "end"
        ]
    );
}

/// A channel's timer: what's sent there carries when it goes, and the
/// sender's devices delete it for everyone then. A view-once picture goes
/// once everyone else has opened it, and what we've opened is kept.
#[tokio::test(flavor = "multi_thread")]
async fn disappearing_messages_and_view_once_go() {
    use miscord_core::compose::Draft;
    use miscord_core::disappearing::{self, AFTER, VIEW_ONCE, VIEWED};
    use miscord_core::timeline::{TimelineKind, Upload, UploadOptions};
    use serde_json::json;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "vanisher").await;
    let friend = register(&hs, "witness").await;
    let them = friend.user_id().unwrap().to_owned();
    let shared = create_room(&owner, "fleeting", false, std::slice::from_ref(&them)).await;
    friend.join_room_by_id(&shared).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    let theirs = friend.get_room(&shared).unwrap();
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;

    assert_eq!(session.disappearing_timer(shared.as_str()).await.unwrap(), None);
    assert!(session.set_disappearing_timer(shared.as_str(), Some(1234)).await.is_err(), "not one of the timers");
    let hour = disappearing::CHOICES[1];
    session.set_disappearing_timer(shared.as_str(), Some(hour)).await.unwrap();
    let deadline = tokio::time::Instant::now() + WAIT;
    while session.disappearing_timer(shared.as_str()).await.unwrap() != Some(hour) {
        assert!(tokio::time::Instant::now() < deadline, "the timer never came back");
        tokio::time::sleep(Duration::from_millis(300)).await;
    }

    let timeline = session.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
    let now_ms = || std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap().as_millis() as u64;
    let sent_at = now_ms();
    timeline.send(&Draft::from("gone in an hour"), None).await.unwrap();
    let png = {
        let picture = image::DynamicImage::ImageRgb8(image::RgbImage::from_pixel(8, 8, image::Rgb([200, 0, 0])));
        let mut data = Vec::new();
        picture.write_to(&mut std::io::Cursor::new(&mut data), image::ImageFormat::Png).unwrap();
        data
    };
    let upload = Upload::Bytes { data: png, filename: "once.png".to_owned() };
    timeline.send_attachment(upload, None, None, UploadOptions { view_once: true, ..Default::default() }).await.unwrap();

    // The friend sees both, with when they go.
    let found = async |what: &str| loop {
        friend.sync_once(Default::default()).await.unwrap();
        let messages = theirs.messages(matrix_sdk::room::MessagesOptions::backward()).await.unwrap();
        let hit = messages.chunk.iter().find_map(|e| {
            let json: serde_json::Value = serde_json::from_str(e.raw().json().get()).ok()?;
            (json["content"]["body"] == what).then_some(json)
        });
        if let Some(json) = hit {
            return json;
        }
        tokio::time::sleep(Duration::from_millis(300)).await;
    };
    let text = found("gone in an hour").await;
    let at = text["content"][AFTER].as_u64().unwrap();
    assert!(at >= sent_at + hour && at < sent_at + hour + 60_000, "an hour from when it was sent");
    let picture = found("once.png").await;
    assert_eq!(picture["content"][VIEW_ONCE], true);
    assert!(picture["content"][AFTER].as_u64().unwrap() <= sent_at + hour + 60_000, "the sooner of the two");
    let text_id = matrix_sdk::ruma::OwnedEventId::try_from(text["event_id"].as_str().unwrap()).unwrap();
    let picture_id = matrix_sdk::ruma::OwnedEventId::try_from(picture["event_id"].as_str().unwrap()).unwrap();

    let gone = async |id: &matrix_sdk::ruma::OwnedEventId| {
        let deadline = tokio::time::Instant::now() + WAIT;
        loop {
            friend.sync_once(Default::default()).await.unwrap();
            let event = theirs.event(id, None).await.unwrap();
            let json: serde_json::Value = serde_json::from_str(event.raw().json().get()).unwrap();
            if json["unsigned"]["redacted_because"].is_object() {
                return;
            }
            assert!(tokio::time::Instant::now() < deadline, "never deleted");
            tokio::time::sleep(Duration::from_millis(500)).await;
        }
    };

    // The friend opens the picture: everyone else has, so it goes.
    theirs
        .send_raw(VIEWED, json!({"m.relates_to": {"rel_type": "m.reference", "event_id": picture_id}}))
        .await
        .unwrap();
    gone(&picture_id).await;

    // Not due yet, the text stays; an hour on, it goes.
    assert_eq!(disappearing::sweep(session.client(), now_ms()).await, 0);
    let deadline = tokio::time::Instant::now() + WAIT;
    while disappearing::sweep(session.client(), now_ms() + hour + 60_000).await == 0 {
        assert!(tokio::time::Instant::now() < deadline, "it was never noted to go");
        tokio::time::sleep(Duration::from_millis(300)).await;
    }
    gone(&text_id).await;

    // Opening theirs: kept as opened, and they're told.
    let mut once = json!({"msgtype": "m.text", "body": "a secret"});
    once[VIEW_ONCE] = true.into();
    let theirs_once = theirs.send_raw("m.room.message", once).await.unwrap().response.event_id;
    session.open_once(shared.as_str(), theirs_once.as_str()).await.unwrap();
    assert!(session.opened_once().await.contains(&theirs_once.to_string()));
    session.set_disappearing_timer(shared.as_str(), None).await.unwrap();
}

/// Replies in a thread we don't follow notify only when they mention us;
/// in one we follow, all of them do, even in a channel set to mentions
/// only. Replying or being mentioned in a thread follows it. Kept by the server's thread
/// subscriptions (MSC4306), and in account data where there are none.
#[tokio::test(flavor = "multi_thread")]
async fn followed_threads_notify() {
    use matrix_sdk::ruma::events::Mentions;
    use matrix_sdk::ruma::events::relation::Thread;
    use matrix_sdk::ruma::events::room::message::Relation;
    use miscord_core::model::spaces::NotifyLevel;
    use miscord_core::timeline::TimelineKind;

    let hs = homeserver_or_skip!();
    for on_server in [true, false] {
        let owner = register(&hs, "follower").await;
        let friend = register(&hs, "poster").await;
        let me = owner.user_id().unwrap().to_owned();
        let shared = create_room(&friend, "follows", false, std::slice::from_ref(&me)).await;
        owner.join_room_by_id(&shared).await.unwrap();
        friend.sync_once(Default::default()).await.unwrap();
        let room = friend.get_room(&shared).unwrap();

        let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
        if !on_server {
            session.keep_thread_follows_locally();
        }
        wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
        let mut notifications = session.notifications();
        tokio::time::sleep(Duration::from_secs(2)).await;
        let send = async |text: &str, thread: Option<&matrix_sdk::ruma::OwnedEventId>, mention: bool| {
            let mut content = RoomMessageEventContent::text_plain(text);
            if mention {
                content = content.add_mentions(Mentions::with_user_ids([me.clone()]));
            }
            if let Some(root) = thread {
                content.relates_to = Some(Relation::Thread(Thread::plain(root.clone(), root.clone())));
            }
            room.send(content).await.unwrap().response.event_id
        };
        // What notifies, up to and including `last`.
        let mut until = async |last: &str| {
            let mut bodies = Vec::new();
            loop {
                let n = tokio::time::timeout(WAIT, notifications.recv()).await.expect("a notification").unwrap();
                bodies.push(n.body.clone());
                if n.body == last {
                    return bodies;
                }
            }
        };

        // A channel where every message notifies, but not every reply.
        let root = send("a thread", None, false).await;
        send("not followed", Some(&root), false).await;
        send("not followed, but about you", Some(&root), true).await;
        send("in the channel", None, false).await;
        assert_eq!(
            until("in the channel").await,
            ["a thread", "not followed, but about you", "in the channel"],
            "on the server: {on_server}"
        );

        // Being mentioned followed it.
        assert!(session.thread_following(shared.as_str(), root.as_str()).await.unwrap(), "on the server: {on_server}");
        session.set_thread_following(shared.as_str(), root.as_str(), false).await.unwrap();
        assert!(!session.thread_following(shared.as_str(), root.as_str()).await.unwrap());
        session.set_thread_following(shared.as_str(), root.as_str(), true).await.unwrap();
        assert!(session.thread_following(shared.as_str(), root.as_str()).await.unwrap());
        session.set_notify_level(shared.as_str(), NotifyLevel::Mentions).await.unwrap();
        wait_for(&session, "mentions only", |list| {
            list.orphans.iter().any(|r| r.room_id == shared.as_str() && r.notify == NotifyLevel::Mentions)
        })
        .await;
        send("followed", Some(&root), false).await;
        send("quiet in the channel", None, false).await;
        send("about you", None, true).await;
        assert_eq!(until("about you").await, ["followed", "about you"], "on the server: {on_server}");

        // Replying follows a thread; unfollowing is kept.
        let other = send("another thread", None, false).await;
        let thread = session.timeline(shared.as_str(), TimelineKind::Standalone, Some(other.as_str())).await.unwrap();
        thread.send(&"my reply".into(), None).await.unwrap();
        tokio::time::timeout(WAIT, async {
            while !session.thread_following(shared.as_str(), other.as_str()).await.unwrap() {
                tokio::time::sleep(Duration::from_millis(200)).await;
            }
        })
        .await
        .expect("replying didn't follow the thread");
        session.set_thread_following(shared.as_str(), root.as_str(), false).await.unwrap();
        assert!(!session.thread_following(shared.as_str(), root.as_str()).await.unwrap());
        assert!(session.thread_following(shared.as_str(), other.as_str()).await.unwrap());
        send("unfollowed", Some(&root), false).await;
        send("followed by replying", Some(&other), false).await;
        assert_eq!(until("followed by replying").await, ["followed by replying"], "on the server: {on_server}");

        // Listed in account data either way, for the channel list.
        let (listed, _) = session.account_settings(miscord_core::thread_follows::FOLLOWS).await;
        let listed: serde_json::Value = serde_json::from_str(&listed.expect("no list")).unwrap();
        assert_eq!(listed["rooms"][shared.as_str()], serde_json::json!([other.as_str()]), "on the server: {on_server}");
    }
}

/// When we last read a channel and each of its threads comes back from
/// our own receipts, for the threads' unread dots: over sliding sync and
/// plain sync both.
#[tokio::test(flavor = "multi_thread")]
async fn reads_of_channels_and_threads_are_known() {
    use matrix_sdk::ruma::events::relation::Thread;
    use matrix_sdk::ruma::events::room::message::Relation;
    use miscord_core::timeline::TimelineKind;

    let hs = homeserver_or_skip!();
    for sliding in [false, true] {
        let owner = register(&hs, "reader").await;
        let friend = register(&hs, "friend").await;
        let me = owner.user_id().unwrap().to_owned();
        let shared = create_room(&friend, "reads", false, &[me]).await;
        owner.join_room_by_id(&shared).await.unwrap();
        friend.sync_once(Default::default()).await.unwrap();
        let room = friend.get_room(&shared).unwrap();
        let root = room.send(RoomMessageEventContent::text_plain("thread root")).await.unwrap().response.event_id;
        let mut reply = RoomMessageEventContent::text_plain("in the thread");
        reply.relates_to = Some(Relation::Thread(Thread::plain(root.clone(), root.clone())));
        room.send(reply).await.unwrap();
        // Not the reply: a sync carries one receipt of ours per event and
        // type, so the channel's on the same event would hide the thread's
        // (it covers the thread anyway).
        room.send(RoomMessageEventContent::text_plain("in the channel")).await.unwrap();

        let session = start(&hs, &localpart(&owner), &scratch_dir(), sliding).await;
        wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
        assert_eq!(session.read_at(shared.as_str(), Some(root.as_str())).await.unwrap(), None);

        let thread = session.timeline(shared.as_str(), TimelineKind::Standalone, Some(root.as_str())).await.unwrap();
        wait_for_entries(&thread, "the reply", |e| texts(e).contains(&"in the thread")).await;
        thread.mark_read().await.unwrap();
        let channel = session.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
        wait_for_entries(&channel, "the channel", |e| texts(e).contains(&"in the channel")).await;
        channel.mark_read().await.unwrap();

        let deadline = tokio::time::Instant::now() + WAIT;
        loop {
            let thread_read = session.read_at(shared.as_str(), Some(root.as_str())).await.unwrap();
            let channel_read = session.read_at(shared.as_str(), None).await.unwrap();
            if thread_read.is_some() && channel_read.is_some() {
                break;
            }
            assert!(
                tokio::time::Instant::now() < deadline,
                "reads never came back (sliding: {sliding}): thread {thread_read:?}, channel {channel_read:?}"
            );
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    }
}

/// Reading a channel clears its unread count, even when the newest message
/// is a thread reply the server counts but the channel doesn't show.
#[tokio::test(flavor = "multi_thread")]
async fn reading_a_channel_clears_thread_replies_too() {
    use matrix_sdk::ruma::events::relation::Thread;
    use matrix_sdk::ruma::events::room::message::Relation;
    use miscord_core::timeline::TimelineKind;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "owner").await;
    let friend = register(&hs, "friend").await;
    let me = owner.user_id().unwrap().to_owned();
    let shared = create_room(&friend, "unreads", false, &[me]).await;
    owner.join_room_by_id(&shared).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    let room = friend.get_room(&shared).unwrap();

    // Plain sync, where the badge comes from the server's count.
    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    let root = room.send(RoomMessageEventContent::text_plain("start here")).await.unwrap().response.event_id;
    // A mention: other replies only count in threads we follow.
    let mut reply = RoomMessageEventContent::text_plain("newest, in a thread")
        .add_mentions(matrix_sdk::ruma::events::Mentions::with_user_ids([owner.user_id().unwrap().to_owned()]));
    reply.relates_to = Some(Relation::Thread(Thread::plain(root.clone(), root.clone())));
    room.send(reply).await.unwrap();
    wait_for(&session, "the unread count", |list| {
        list.orphans.iter().any(|r| r.room_id == shared.as_str() && r.unread.notifications >= 2)
    })
    .await;

    let channel = session.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
    wait_for_entries(&channel, "the root", |e| thread_replies(e, "start here") == 1).await;
    channel.mark_read().await.unwrap();
    wait_for(&session, "the count to clear", |list| {
        list.orphans.iter().any(|r| r.room_id == shared.as_str() && r.unread.notifications == 0)
    })
    .await;
}

/// Marking a room read shows at once, before sync brings our receipt back,
/// and clears a room whose newest message is a thread reply, from the
/// room's menu too, without opening it.
#[tokio::test(flavor = "multi_thread")]
async fn a_read_shows_at_once_and_reaches_past_thread_replies() {
    use matrix_sdk::ruma::events::relation::Thread;
    use matrix_sdk::ruma::events::room::message::Relation;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "atonce").await;
    let friend = register(&hs, "threader").await;
    let me = owner.user_id().unwrap().to_owned();
    let shared = create_room(&friend, "at once", false, &[me]).await;
    owner.join_room_by_id(&shared).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    let room = friend.get_room(&shared).unwrap();
    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    let unread = |list: &ServerList| {
        list.orphans
            .iter()
            .find(|r| r.room_id == shared.as_str())
            .map(|r| (r.unread.has_unread, r.unread.notifications))
    };

    let root = room.send(RoomMessageEventContent::text_plain("start here")).await.unwrap().response.event_id;
    let mut reply = RoomMessageEventContent::text_plain("newest, in a thread")
        .add_mentions(matrix_sdk::ruma::events::Mentions::with_user_ids([owner.user_id().unwrap().to_owned()]));
    reply.relates_to = Some(Relation::Thread(Thread::plain(root.clone(), root.clone())));
    room.send(reply).await.unwrap();
    wait_for(&session, "the room unread", |list| unread(list).is_some_and(|(has, _)| has)).await;

    session.mark_read(shared.as_str()).await.unwrap();
    // No waiting for sync: the list says so as marking returns.
    assert_eq!(unread(&session.servers().borrow()), Some((false, 0)), "read at once");
    // And once sync's brought our receipts back, the room's own count
    // agrees: the thread reply newest took a receipt on the channel's
    // newest message as well.
    let ours = session.client().get_room(&shared).unwrap();
    tokio::time::timeout(WAIT, async {
        while ours.num_unread_messages() > 0 {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("matrix-sdk's own count at zero");
    wait_for(&session, "the room still read", |list| unread(list) == Some((false, 0))).await;
    assert!(session.unreads().await.iter().all(|u| u.room_id != shared.as_str()), "not in Catch up");

    // Something new after it: unread again.
    room.send(RoomMessageEventContent::text_plain("one more")).await.unwrap();
    wait_for(&session, "the room unread again", |list| unread(list).is_some_and(|(has, _)| has)).await;
}

/// Emoji we use are counted in Element's account data, the last used first,
/// on every device of ours, whatever it last saw.
#[tokio::test(flavor = "multi_thread")]
async fn used_emoji_are_counted_in_our_account() {
    let hs = homeserver_or_skip!();
    let me = register(&hs, "emoter").await;
    let (session, _) = Session::login(&scratch_dir(), &hs, &localpart(&me), PASSWORD, None).await.unwrap();
    assert!(session.recent_emoji().await.is_empty());

    session.use_emoji("👍").await.unwrap();
    session.use_emoji("🎉").await.unwrap();
    // With a variation selector it's the same emoji, counted again.
    let list = session.use_emoji("👍\u{fe0f}").await.unwrap();
    assert_eq!(list, vec![("👍\u{fe0f}".to_owned(), 2), ("🎉".to_owned(), 1)]);

    // Another device counts on from what the server has, not what it synced.
    let (other, _) = Session::login(&scratch_dir(), &hs, &localpart(&me), PASSWORD, None).await.unwrap();
    let list = other.use_emoji("mxc://example.org/party").await.unwrap();
    assert_eq!(list.len(), 3);
    assert_eq!(list[0], ("mxc://example.org/party".to_owned(), 1));
}

/// Everything on a profile card round-trips through the server, and other
/// people see it.
#[tokio::test(flavor = "multi_thread")]
async fn notes_are_ours_alone_and_time_zones_are_shared_when_chosen() {
    use miscord_core::profiles::ProfileEdit;
    let hs = homeserver_or_skip!();
    let me = register(&hs, "noter").await;
    let them = register(&hs, "noted").await;
    let their_id = them.user_id().unwrap().to_string();
    let (session, _) = Session::login(&scratch_dir(), &hs, &localpart(&me), PASSWORD, None).await.unwrap();

    assert_eq!(session.note(&their_id).await, None);
    session.set_note(&their_id, "  Met at the meetup  ").await.unwrap();
    assert_eq!(session.note(&their_id).await.as_deref(), Some("Met at the meetup"));
    // Another device of ours has it; it's in our account, not theirs.
    let (other, _) = Session::login(&scratch_dir(), &hs, &localpart(&me), PASSWORD, None).await.unwrap();
    assert_eq!(other.note(&their_id).await.as_deref(), Some("Met at the meetup"));
    let long = "x".repeat(400);
    session.set_note(&their_id, &long).await.unwrap();
    assert_eq!(session.note(&their_id).await.map(|n| n.len()), Some(miscord_core::notes::NOTE_MAX));
    session.set_note(&their_id, " ").await.unwrap();
    assert_eq!(session.note(&their_id).await, None);

    // The time zone, only once chosen, and gone again when not.
    let my_id = me.user_id().unwrap().to_string();
    assert_eq!(session.user_card(&my_id).await.unwrap().time_zone, None);
    if let Some(here) = miscord_core::profiles::device_time_zone() {
        session.edit_profile(ProfileEdit::ShareTimeZone(true)).await.unwrap();
        assert_eq!(session.user_card(&my_id).await.unwrap().time_zone, Some(here));
        session.edit_profile(ProfileEdit::ShareTimeZone(false)).await.unwrap();
        assert_eq!(session.user_card(&my_id).await.unwrap().time_zone, None);
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn settings_one_device_changes_reach_the_others() {
    let hs = homeserver_or_skip!();
    let me = register(&hs, "styler").await;
    let laptop = start(&hs, &localpart(&me), &scratch_dir(), true).await;
    let phone = start(&hs, &localpart(&me), &scratch_dir(), true).await;
    const KIND: &str = "com.miscord.appearance";

    let (now, mut changes) = phone.account_settings(KIND).await;
    assert_eq!(now, None);
    laptop.set_account_settings(KIND, r#"{"theme":"miscord-light","updated_ts":1}"#).await.unwrap();
    let (kind, json) = tokio::time::timeout(Duration::from_secs(20), async {
        loop {
            match changes.recv().await {
                Ok(change) if change.0 == KIND => break change,
                _ => continue,
            }
        }
    })
    .await
    .expect("the change to reach the other device");
    assert_eq!(kind, KIND);
    let value: serde_json::Value = serde_json::from_str(&json).unwrap();
    assert_eq!(value["theme"], "miscord-light");
    let (now, _) = phone.account_settings(KIND).await;
    assert!(now.unwrap().contains("miscord-light"));

    // Only Miscord's own, and only objects.
    assert!(laptop.set_account_settings("m.direct", "{}").await.is_err());
    assert!(laptop.set_account_settings(KIND, "[1]").await.is_err());
}

#[tokio::test(flavor = "multi_thread")]
async fn profile_card_fields_round_trip() {
    use miscord_core::profiles::{NameColor, ProfileEdit, ProfileImage, Status};

    let hs = homeserver_or_skip!();
    let me = register(&hs, "card").await;
    let other = register(&hs, "viewer").await;
    let (session, _) = Session::login(&scratch_dir(), &hs, &localpart(&me), PASSWORD, None).await.unwrap();
    assert!(session.can_edit_profile_extras().await, "the test server should allow extended profile fields");

    session.edit_profile(ProfileEdit::DisplayName(Some("Card Person".into()))).await.unwrap();
    session.edit_profile(ProfileEdit::Pronouns(Some("they/them".into()))).await.unwrap();
    session.edit_profile(ProfileEdit::Bio(Some("Builds chat apps.".into()))).await.unwrap();
    session.edit_profile(ProfileEdit::AccentColor(Some("#FF8800".into()))).await.unwrap();
    session.edit_profile(ProfileEdit::Status(Some(Status { emoji: "🎮".into(), text: "raiding".into(), expires_ts: None }))).await.unwrap();
    let gold = NameColor { on_dark: Some("#FFD866".into()), on_light: Some("#8a6100".into()) };
    session.edit_profile(ProfileEdit::NameColor(Some(gold))).await.unwrap();
    session.edit_profile(ProfileEdit::Nameplate(Some("tide".into()))).await.unwrap();
    {
        use miscord_core::linked_accounts::{Kind, Link};
        let typed = vec![
            Link { kind: Kind::Steam, url: "76561197960287930".into() },
            Link { kind: Kind::Mastodon, url: "@kai@mastodon.social".into() },
        ];
        session.edit_profile(ProfileEdit::Links(typed)).await.unwrap();
        let wrong = vec![Link { kind: Kind::Github, url: "https://gitlab.com/kai".into() }];
        assert!(session.edit_profile(ProfileEdit::Links(wrong)).await.is_err());
    }
    const PNG: &[u8] = include_bytes!("../../../../app/test/fixtures/avatar0.png");
    session.set_profile_image(ProfileImage::Banner, Some((PNG.to_vec(), "banner.png".into()))).await.unwrap();
    session.set_profile_image(ProfileImage::Avatar, Some((PNG.to_vec(), "me.png".into()))).await.unwrap();
    assert!(session.edit_profile(ProfileEdit::AccentColor(Some("orange".into()))).await.is_err());
    let junk = NameColor { on_dark: Some("gold".into()), on_light: None };
    assert!(session.edit_profile(ProfileEdit::NameColor(Some(junk))).await.is_err());
    assert!(session.edit_profile(ProfileEdit::Nameplate(Some("../tide".into()))).await.is_err());

    let viewer = Session::login(&scratch_dir(), &hs, &localpart(&other), PASSWORD, None).await.unwrap().0;
    let card = viewer.user_card(me.user_id().unwrap().as_str()).await.unwrap();
    assert_eq!(card.display_name.as_deref(), Some("Card Person"));
    assert_eq!(card.pronouns.as_deref(), Some("they/them"));
    assert_eq!(card.bio.as_deref(), Some("Builds chat apps."));
    assert_eq!(card.accent_color.as_deref(), Some("#ff8800"));
    assert_eq!(card.status, Some(Status { emoji: "🎮".into(), text: "raiding".into(), expires_ts: None }));
    assert!(card.banner_url.as_deref().is_some_and(|u| u.starts_with("mxc://")));
    assert!(card.avatar_url.is_some());
    assert_eq!(card.name_color.and_then(|n| n.on_dark).as_deref(), Some("#ffd866"));
    assert_eq!(card.nameplate.as_deref(), Some("tide"));
    // Linked accounts, tidied and in their order.
    let links: Vec<_> = card.links.iter().map(|l| l.url.as_str()).collect();
    assert_eq!(links, ["https://steamcommunity.com/profiles/76561197960287930", "https://mastodon.social/@kai"]);

    // Under the proposals' keys, where other clients look.
    let raw = me.account().fetch_user_profile().await.unwrap();
    assert_eq!(raw.get("io.fsky.nyx.pronouns"), Some(&serde_json::json!([{ "language": "en", "summary": "they/them" }])));
    assert_eq!(raw.get("gay.fomx.biography"), Some(&serde_json::json!({ "m.text": [{ "body": "Builds chat apps." }] })));
    assert!(raw.get("chat.commet.profile_banner").is_some());
    assert!(raw.get("com.miscord.bio").is_none());
    assert_eq!(raw.get("eu.she-a.color"), Some(&serde_json::json!({ "on_dark": "#ffd866", "on_light": "#8a6100" })));

    // Clearing removes them, including ones that were never set.
    session.edit_profile(ProfileEdit::Bio(None)).await.unwrap();
    session.edit_profile(ProfileEdit::Status(None)).await.unwrap();
    session.set_profile_image(ProfileImage::Banner, None).await.unwrap();
    session.edit_profile(ProfileEdit::Pronouns(None)).await.unwrap();
    session.edit_profile(ProfileEdit::Pronouns(None)).await.unwrap();
    session.edit_profile(ProfileEdit::NameColor(None)).await.unwrap();
    session.edit_profile(ProfileEdit::Nameplate(None)).await.unwrap();
    session.edit_profile(ProfileEdit::Links(Vec::new())).await.unwrap();
    session.edit_profile(ProfileEdit::Links(Vec::new())).await.unwrap();
    let card = viewer.user_card(me.user_id().unwrap().as_str()).await.unwrap();
    assert!(card.links.is_empty());
    assert_eq!((card.bio, card.status, card.banner_url, card.pronouns), (None, None, None, None));
    assert_eq!((card.name_color, card.nameplate), (None, None));

    // A status with a time limit is gone once it's up, and cleared off the
    // server for clients that don't know the limit.
    let now: u64 = matrix_sdk::ruma::MilliSecondsSinceUnixEpoch::now().get().into();
    let brb = Status { emoji: "☕".into(), text: "brb".into(), expires_ts: Some(now + 2_000) };
    session.edit_profile(ProfileEdit::Status(Some(brb.clone()))).await.unwrap();
    assert_eq!(viewer.user_card(me.user_id().unwrap().as_str()).await.unwrap().status, Some(brb));
    assert_eq!(miscord_core::profiles::clear_expired_status(&me).await.unwrap(), Some(now + 2_000));
    tokio::time::sleep(Duration::from_millis(2_500)).await;
    assert_eq!(viewer.user_card(me.user_id().unwrap().as_str()).await.unwrap().status, None);
    assert_eq!(miscord_core::profiles::clear_expired_status(&me).await.unwrap(), None);
    assert!(me.account().fetch_user_profile().await.unwrap().get("org.matrix.msc4426.status").is_none());
}

/// Profiles older Miscords saved under `com.miscord.*` names move to the
/// proposals' keys, and what's already under the new keys wins.
#[tokio::test(flavor = "multi_thread")]
async fn old_profile_fields_move_to_the_proposals_keys() {
    use matrix_sdk::ruma::api::client::profile::ProfileFieldValue;
    use serde_json::json;

    let hs = homeserver_or_skip!();
    let me = register(&hs, "oldprofile").await;
    let set = |key: &'static str, value: serde_json::Value| {
        let me = me.clone();
        async move { me.account().set_profile_field(ProfileFieldValue::new(key, value).unwrap()).await.unwrap() }
    };
    set("com.miscord.pronouns", json!("she/her")).await;
    set("com.miscord.bio", json!("Old bio")).await;
    set("com.miscord.banner", json!("mxc://example.org/old")).await;
    set("chat.commet.profile_banner", json!("mxc://example.org/newer")).await;

    miscord_core::profiles::migrate(&me).await.unwrap();

    let raw = me.account().fetch_user_profile().await.unwrap();
    assert_eq!(raw.get("io.fsky.nyx.pronouns"), Some(&json!([{ "language": "en", "summary": "she/her" }])));
    assert_eq!(raw.get("gay.fomx.biography"), Some(&json!({ "m.text": [{ "body": "Old bio" }] })));
    assert_eq!(raw.get("chat.commet.profile_banner"), Some(&json!("mxc://example.org/newer")));
    for old in ["com.miscord.pronouns", "com.miscord.bio", "com.miscord.banner"] {
        assert!(raw.get(old).is_none(), "{old} should be gone");
    }
    // Nothing left to move the second time.
    miscord_core::profiles::migrate(&me).await.unwrap();
}

/// A channel can use its server's packs, its own and the user's, in both
/// pack formats, and custom emoji go out as images.
async fn packs_reach_channels(sliding: bool) {
    use miscord_core::timeline::{EntryContent, TimelineEntry, TimelineKind};
    use serde_json::json;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "packs").await;
    let space = create_room(&owner, "Emoji Server", true, &[]).await;
    let channel = create_room(&owner, "general", false, &[]).await;
    add_child(&owner, &space, &channel).await;
    owner.sync_once(Default::default()).await.unwrap();
    let image = |code: &str| json!({ "url": format!("mxc://example.org/{code}") });
    let space_room = owner.get_room(&space).unwrap();
    space_room
        .send_state_event_raw(
            "m.room.image_pack",
            "",
            json!({ "pack": { "display_name": "Server emoji" }, "images": { "haven": image("haven") } }),
        )
        .await
        .unwrap();
    owner
        .get_room(&channel)
        .unwrap()
        .send_state_event_raw("im.ponies.room_emotes", "", json!({ "images": { "chan": image("chan") } }))
        .await
        .unwrap();
    owner
        .account()
        .set_account_data_raw(
            "im.ponies.user_emotes".into(),
            matrix_sdk::ruma::serde::Raw::new(&json!({ "images": { "mine": image("mine") } })).unwrap().cast_unchecked(),
        )
        .await
        .unwrap();

    let session = start(&hs, &localpart(&owner), &scratch_dir(), sliding).await;
    wait_for(&session, "the server", |list| list.servers.iter().any(|s| s.space_id == space.as_str())).await;
    let deadline = tokio::time::Instant::now() + WAIT;
    let packs = loop {
        let packs = session.image_packs(channel.as_str()).await.unwrap();
        if packs.len() == 3 {
            break packs;
        }
        assert!(tokio::time::Instant::now() < deadline, "packs missing: {packs:#?}");
        tokio::time::sleep(Duration::from_millis(300)).await;
    };
    let codes: Vec<_> = packs.iter().map(|p| (p.name.as_str(), p.images[0].shortcode.as_str())).collect();
    assert_eq!(codes, [("Personal", "mine"), ("general", "chan"), ("Server emoji", "haven")]);

    let timeline = session.timeline(channel.as_str(), TimelineKind::ServerChannel, None).await.unwrap();
    let emotes: miscord_core::emotes::Emotes = [("haven".to_owned(), "mxc://example.org/haven".to_owned())].into();
    timeline.send(&Draft { text: "gg :haven:".into(), emotes: emotes.clone(), ..Draft::default() }, None).await.unwrap();
    wait_for_entries(&timeline, "the custom emoji", |entries| {
        entries.iter().any(|e| match e {
            TimelineEntry::Event(e) => matches!(
                &e.content,
                EntryContent::Text { body, html: Some(html), .. }
                    if body == "gg :haven:" && html.contains("data-mx-emoticon") && html.contains("mxc://example.org/haven")
            ),
            _ => false,
        })
    })
    .await;
}

#[tokio::test(flavor = "multi_thread")]
async fn sliding_sync_packs_reach_channels() {
    packs_reach_channels(true).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn plain_sync_packs_reach_channels() {
    packs_reach_channels(false).await;
}

/// A pack copied into a server reaches its channels over sliding sync, and
/// so does one an older Miscord (or another client) saved in MSC2545's
/// format under a key of its own, which sliding sync never brings.
#[tokio::test(flavor = "multi_thread")]
async fn copied_and_older_packs_reach_a_servers_channels() {
    use serde_json::json;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "packcopy").await;
    let space = create_room(&owner, "Copy Server", true, &[]).await;
    let channel = create_room(&owner, "general", false, &[]).await;
    let source = create_room(&owner, "pack source", false, &[]).await;
    add_child(&owner, &space, &channel).await;
    owner.sync_once(Default::default()).await.unwrap();
    let image = |code: &str| json!({ "url": format!("mxc://example.org/{code}") });
    owner
        .get_room(&space)
        .unwrap()
        .send_state_event_raw(
            "im.ponies.room_emotes",
            "doom_eternal",
            json!({ "pack": { "display_name": "Doom Eternal" }, "images": { "imp": image("imp") } }),
        )
        .await
        .unwrap();
    owner
        .get_room(&source)
        .unwrap()
        .send_state_event_raw(
            "m.room.image_pack",
            "",
            json!({ "pack": { "display_name": "Blobbee" }, "images": { "bee": image("bee") } }),
        )
        .await
        .unwrap();

    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    wait_for(&session, "the server", |list| list.servers.iter().any(|s| s.space_id == space.as_str())).await;
    let deadline = tokio::time::Instant::now() + WAIT;
    let blobbee = loop {
        let packs = session.image_packs(source.as_str()).await.unwrap();
        if let Some(pack) = packs.into_iter().find(|p| p.name == "Blobbee") {
            break pack;
        }
        assert!(tokio::time::Instant::now() < deadline, "the source pack never came");
        tokio::time::sleep(Duration::from_millis(300)).await;
    };
    let copied = session.copy_pack_into(space.as_str(), &blobbee).await.unwrap();
    assert!(copied.contains("|m.room.image_pack|"), "{copied}");

    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let packs = session.image_packs(channel.as_str()).await.unwrap();
        let mut names: Vec<_> = packs.iter().map(|p| p.name.as_str()).collect();
        names.sort();
        if names == ["Blobbee", "Doom Eternal"] {
            break;
        }
        assert!(tokio::time::Instant::now() < deadline, "server packs missing: {names:?}");
        tokio::time::sleep(Duration::from_millis(300)).await;
    }
    let (own, _) = session.room_packs(space.as_str()).await.unwrap();
    assert_eq!(own.len(), 2, "{own:#?}");
}

/// Server admins can add emoji and stickers to the server's pack, members
/// can't, and anyone can fill their personal pack.
#[tokio::test(flavor = "multi_thread")]
async fn packs_can_be_managed() {
    const PNG: &[u8] = include_bytes!("../../../../app/test/fixtures/avatar1.png");
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "emojiadmin").await;
    let member = register(&hs, "emojimember").await;
    let space = create_room(&owner, "Managed", true, &[member.user_id().unwrap().to_owned()]).await;
    let channel = create_room(&owner, "general", false, &[member.user_id().unwrap().to_owned()]).await;
    add_child(&owner, &space, &channel).await;
    member.join_room_by_id(&space).await.unwrap();
    member.join_room_by_id(&channel).await.unwrap();

    let admin = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    wait_for(&admin, "the server", |list| list.servers.iter().any(|s| s.space_id == space.as_str())).await;
    let (packs, can_edit) = admin.room_packs(space.as_str()).await.unwrap();
    assert!(packs.is_empty() && can_edit);

    let new_pack = miscord_core::emotes::new_room_pack_id(&space);
    admin.add_pack_image(&new_pack, ":wave:", PNG.to_vec(), "wave.png", true, false).await.unwrap();
    admin.add_pack_image(&new_pack, "big_wave", PNG.to_vec(), "wave.png", false, true).await.unwrap();
    assert!(admin.add_pack_image(&new_pack, "no spaces", PNG.to_vec(), "x.png", true, false).await.is_err());
    assert!(admin.add_pack_image(&new_pack, "text", b"hello".to_vec(), "x.txt", true, false).await.is_err());

    let (packs, _) = admin.room_packs(space.as_str()).await.unwrap();
    let images: Vec<_> = packs[0].images.iter().map(|i| (i.shortcode.as_str(), i.emoticon, i.sticker)).collect();
    assert_eq!(images, [("big_wave", false, true), ("wave", true, false)]);
    assert!(packs[0].images[1].width.is_some(), "sizes are recorded");

    admin.remove_pack_image(&packs[0].id, "big_wave").await.unwrap();
    admin.add_pack_image("user", "mine", PNG.to_vec(), "mine.png", true, true).await.unwrap();

    // A member sees the server's emoji in its channels but can't change them.
    let viewer = start(&hs, &localpart(&member), &scratch_dir(), false).await;
    wait_for(&viewer, "the server", |list| list.servers.iter().any(|s| s.space_id == space.as_str())).await;
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let packs = viewer.image_packs(channel.as_str()).await.unwrap();
        let codes: Vec<_> = packs.iter().flat_map(|p| p.images.iter().map(|i| i.shortcode.clone())).collect();
        if codes == ["wave"] {
            break;
        }
        assert!(tokio::time::Instant::now() < deadline, "server emoji missing: {codes:?}");
        tokio::time::sleep(Duration::from_millis(300)).await;
    }
    assert!(!viewer.room_packs(space.as_str()).await.unwrap().1, "members can't edit the server's emoji");

    let deadline = tokio::time::Instant::now() + WAIT;
    while admin.personal_pack().await.images.is_empty() {
        assert!(tokio::time::Instant::now() < deadline, "personal pack never updated");
        tokio::time::sleep(Duration::from_millis(300)).await;
    }

    // Several at once, one bad; renamed; a name and icon for the pack.
    let pack_id = packs[0].id.clone();
    let failed = admin
        .add_pack_images(
            &pack_id,
            vec![
                ("cat".into(), PNG.to_vec(), "cat.png".into()),
                ("dog".into(), PNG.to_vec(), "dog.png".into()),
                ("junk".into(), b"nope".to_vec(), "junk.txt".into()),
            ],
            true,
            false,
        )
        .await
        .unwrap();
    assert_eq!(failed.iter().map(|(code, _)| code.as_str()).collect::<Vec<_>>(), ["junk"]);
    admin.rename_pack_image(&pack_id, "cat", "kitty").await.unwrap();
    assert!(admin.rename_pack_image(&pack_id, "dog", "kitty").await.is_err(), "taken");
    admin.set_pack_name(&pack_id, Some("Haven pets")).await.unwrap();
    admin.set_pack_icon(&pack_id, Some((PNG.to_vec(), "icon.png".into()))).await.unwrap();
    let (packs, _) = admin.room_packs(space.as_str()).await.unwrap();
    let pack = &packs[0];
    assert_eq!(pack.name, "Haven pets");
    assert!(pack.avatar_url.as_deref().is_some_and(|u| u.starts_with("mxc://")));
    let codes: Vec<_> = pack.images.iter().map(|i| i.shortcode.as_str()).collect();
    assert_eq!(codes, ["dog", "kitty", "wave"]);
    assert_eq!(pack.images.iter().find(|i| i.shortcode == "kitty").unwrap().body.as_deref(), Some("kitty"));

    // Enabled everywhere, the member has them in a room outside the server.
    let elsewhere = create_room(&member, "elsewhere", false, &[]).await;
    viewer.set_pack_everywhere(&pack_id, true).await.unwrap();
    assert_eq!(viewer.packs_enabled_everywhere().await, std::slice::from_ref(&pack_id));
    let deadline = tokio::time::Instant::now() + WAIT;
    while !viewer.image_packs(elsewhere.as_str()).await.is_ok_and(|p| p.iter().any(|p| p.id == pack_id)) {
        assert!(tokio::time::Instant::now() < deadline, "the pack never reached other rooms");
        tokio::time::sleep(Duration::from_millis(300)).await;
    }
    viewer.set_pack_everywhere(&pack_id, false).await.unwrap();
    assert!(viewer.packs_enabled_everywhere().await.is_empty());
}

async fn wait_for_mentions(
    session: &Session,
    what: &str,
    f: impl Fn(&[miscord_core::mentions::Mention]) -> bool,
) -> Vec<miscord_core::mentions::Mention> {
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let mentions = session.mentions().await.unwrap();
        if f(&mentions) {
            return mentions;
        }
        assert!(tokio::time::Instant::now() < deadline, "timed out waiting for {what}: {mentions:#?}");
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
}

/// Mentions reach the inbox from plain rooms (which the server lists too)
/// and encrypted ones (which only the device can read), with thread replies
/// knowing their thread. Reading the channel marks them read; dismissing
/// takes them out.
#[tokio::test(flavor = "multi_thread")]
async fn mentions_reach_the_inbox() {
    use matrix_sdk::ruma::events::Mentions;
    use matrix_sdk::ruma::events::relation::Thread;
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use matrix_sdk::ruma::events::room::message::Relation;
    use miscord_core::timeline::TimelineKind;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "inbox").await;
    let friend = register(&hs, "pinger").await;
    let me = owner.user_id().unwrap().to_owned();
    let plain = create_room(&friend, "plain", false, std::slice::from_ref(&me)).await;
    let secret = create_room(&friend, "secret", false, std::slice::from_ref(&me)).await;
    owner.join_room_by_id(&plain).await.unwrap();
    owner.join_room_by_id(&secret).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    friend.get_room(&secret).unwrap().send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();

    let session = start(&hs, &localpart(&owner), &trusting_dir(), false).await;
    wait_for(&session, "both rooms", |list| list.orphans.len() == 2).await;
    friend.sync_once(Default::default()).await.unwrap();

    let ping = |text: &str| RoomMessageEventContent::text_plain(text).add_mentions(Mentions::with_user_ids([me.clone()]));
    let room = friend.get_room(&plain).unwrap();
    let root = room.send(ping("look at this")).await.unwrap().response.event_id;
    room.send(RoomMessageEventContent::text_plain("not about you")).await.unwrap();
    let mut reply = ping("and this, in a thread");
    reply.relates_to = Some(Relation::Thread(Thread::plain(root.clone(), root.clone())));
    room.send(reply).await.unwrap();
    friend.get_room(&secret).unwrap().send(ping("psst, encrypted")).await.unwrap();

    let mentions = wait_for_mentions(&session, "three mentions", |m| m.len() == 3).await;
    let bodies: Vec<_> = mentions.iter().map(|m| m.message.body.as_str()).collect();
    assert_eq!(bodies, ["psst, encrypted", "and this, in a thread", "look at this"]);
    assert!(mentions.iter().all(|m| !m.read));
    assert_eq!(mentions[1].message.thread_root.as_deref(), Some(root.as_str()));
    assert_eq!(mentions[0].message.room_id, secret.as_str());

    let channel = session.timeline(plain.as_str(), TimelineKind::Standalone, None).await.unwrap();
    wait_for_entries(&channel, "the root", |e| thread_replies(e, "look at this") == 1).await;
    channel.mark_read().await.unwrap();
    wait_for_mentions(&session, "the plain room read", |m| {
        m.iter().all(|m| m.read == (m.message.room_id == plain.as_str()))
    })
    .await;

    session.dismiss_mention(mentions[0].message.event_id.as_deref().unwrap()).await;
    session.dismiss_mentions(&[plain.to_string()]).await;
    assert!(session.mentions().await.unwrap().is_empty());
    assert!(!session.older_mentions().await.unwrap());
}

/// A timeline opened around an old message has it with its neighbours,
/// pages forward to the newest message, and reading it marks nothing read.
#[tokio::test(flavor = "multi_thread")]
async fn timeline_opens_around_an_old_message() {
    use miscord_core::timeline::TimelineKind;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "reader").await;
    let friend = register(&hs, "chatty").await;
    let me = owner.user_id().unwrap().to_owned();
    let shared = create_room(&friend, "history", false, &[me]).await;
    owner.join_room_by_id(&shared).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    let room = friend.get_room(&shared).unwrap();
    let mut target = None;
    for i in 0..150 {
        let id = room.send(RoomMessageEventContent::text_plain(format!("message {i}"))).await.unwrap().response.event_id;
        if i == 10 {
            target = Some(id);
        }
    }
    let target = target.unwrap();

    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    wait_for(&session, "the unread room", |list| {
        list.orphans.iter().any(|r| r.room_id == shared.as_str() && r.unread.notifications > 0)
    })
    .await;

    let around = session.timeline_around(shared.as_str(), TimelineKind::Standalone, target.as_str()).await.unwrap();
    wait_for_entries(&around, "the old message", |e| texts(e).contains(&"message 10")).await;
    let (entries, _) = around.subscribe().await;
    assert!(texts(&entries).contains(&"message 9"), "with what came before it");
    assert!(texts(&entries).contains(&"message 11"), "and after it");
    assert!(!texts(&entries).contains(&"message 149"));

    let mut reached = false;
    for _ in 0..10 {
        if around.paginate_forward(50).await.unwrap() {
            reached = true;
            break;
        }
    }
    assert!(reached, "never reached the newest message");
    wait_for_entries(&around, "the newest message", |e| texts(e).contains(&"message 149")).await;

    around.mark_read().await.unwrap();
    tokio::time::sleep(Duration::from_secs(2)).await;
    let unread = session.servers().borrow().orphans.iter().find(|r| r.room_id == shared.as_str()).unwrap().unread.notifications;
    assert!(unread > 0, "reading around a message shouldn't mark the room read");
}

fn notices(entries: &[miscord_core::timeline::TimelineEntry]) -> Vec<&str> {
    use miscord_core::timeline::{EntryContent, TimelineEntry};
    entries
        .iter()
        .filter_map(|e| match e {
            TimelineEntry::Event(e) => match &e.content {
                EntryContent::Notice { text, .. } => Some(text.as_str()),
                _ => None,
            },
            _ => None,
        })
        .collect()
}

/// Pinning shows in the room's pinned IDs and its pinned timeline, and
/// the channel says who pinned what; unpinning takes it back out.
async fn pins_round_trip(sliding: bool) {
    use futures_util::StreamExt;
    use miscord_core::timeline::TimelineKind;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "pinner").await;
    let friend = register(&hs, "poster").await;
    let shared = create_room(&owner, "pins", false, &[friend.user_id().unwrap().to_owned()]).await;
    friend.join_room_by_id(&shared).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    let room = friend.get_room(&shared).unwrap();
    let mut ids = Vec::new();
    for body in ["rules", "faq", "chatter"] {
        ids.push(room.send(RoomMessageEventContent::text_plain(body)).await.unwrap().response.event_id.to_string());
    }

    let session = start(&hs, &localpart(&owner), &scratch_dir(), sliding).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    // Opening it subscribes to it, which brings its pinned events.
    let live = session.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
    assert!(session.can_pin(shared.as_str()).await.unwrap(), "the room's creator may pin");

    let (now, changes) = session.pins(shared.as_str()).unwrap();
    assert!(now.is_empty());
    let mut changes = Box::pin(changes);
    session.set_pinned(shared.as_str(), &ids[0], true).await.unwrap();
    session.set_pinned(shared.as_str(), &ids[1], true).await.unwrap();
    let pinned = tokio::time::timeout(WAIT, async {
        loop {
            let pins = changes.next().await.unwrap();
            if pins.len() == 2 {
                return pins;
            }
        }
    })
    .await
    .expect("pins never arrived");
    assert_eq!(pinned, ids[..2]);

    let pinned_timeline = session.pinned_timeline(shared.as_str(), TimelineKind::Standalone).await.unwrap();
    wait_for_entries(&pinned_timeline, "both pinned messages", |e| {
        let t = texts(e);
        t.contains(&"rules") && t.contains(&"faq") && !t.contains(&"chatter")
    })
    .await;
    wait_for_entries(&live, "the pin notices", |e| notices(e).iter().filter(|n| n.ends_with("pinned a message")).count() == 2)
        .await;

    session.set_pinned(shared.as_str(), &ids[0], false).await.unwrap();
    wait_for_entries(&pinned_timeline, "the unpinned message to go", |e| !texts(e).contains(&"rules")).await;
    wait_for_entries(&live, "the unpin notice", |e| notices(e).iter().any(|n| n.ends_with("unpinned a message"))).await;
    let (now, _) = session.pins(shared.as_str()).unwrap();
    assert_eq!(now, ids[1..2]);
}

#[tokio::test(flavor = "multi_thread")]
async fn sliding_sync_pins_round_trip() {
    pins_round_trip(true).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn plain_sync_pins_round_trip() {
    pins_round_trip(false).await;
}

/// A thread just started from a message has only its root; reading it
/// mustn't send a thread receipt on the root, which servers reject.
#[tokio::test(flavor = "multi_thread")]
async fn a_new_thread_can_be_read() {
    use miscord_core::timeline::TimelineKind;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "starter").await;
    let shared = create_room(&owner, "fresh thread", false, &[]).await;
    owner.sync_once(Default::default()).await.unwrap();
    let room = owner.get_room(&shared).unwrap();
    let root = room.send(RoomMessageEventContent::text_plain("start here")).await.unwrap().response.event_id;

    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    let thread = session.timeline(shared.as_str(), TimelineKind::Standalone, Some(root.as_str())).await.unwrap();
    while !thread.paginate_back(20).await.unwrap() {}
    wait_for_entries(&thread, "the root", |e| texts(e).contains(&"start here")).await;
    thread.mark_read().await.unwrap();
}

/// Opening the app offline keeps the session: restoring needs no network.
/// And a sign-in over a store an earlier device left behind starts clean
/// instead of failing on the old device's keys.
#[tokio::test(flavor = "multi_thread")]
async fn sessions_restore_offline_and_sign_in_over_leftovers() {
    let hs = homeserver_or_skip!();
    let user = register(&hs, "offline").await;
    let dir = scratch_dir();
    let (session, secret) = Session::login(&dir, &hs, &localpart(&user), PASSWORD, None).await.unwrap();
    session.client().encryption().wait_for_e2ee_initialization_tasks().await;
    drop(session);

    // Nothing listens on port 9.
    let mut offline: serde_json::Value = serde_json::from_str(&secret).unwrap();
    offline["homeserver"] = "http://127.0.0.1:9/".into();
    Session::restore(&dir, &offline.to_string(), None).await.expect("restoring shouldn't need the server");

    // The saved session is lost, but its store is still there.
    let (again, _) = Session::login(&dir, &hs, &localpart(&user), PASSWORD, None).await.expect("sign-in over a leftover store");
    assert_ne!(again.client().device_id(), user.device_id());
}

/// Runs a search to the end, polling until `f` is satisfied (the index
/// fills as messages arrive).
async fn wait_for_search(
    session: &Session,
    query: &str,
    rooms: &[String],
    what: &str,
    f: impl Fn(&[miscord_core::notifications::MessageNotification]) -> bool,
) -> Vec<miscord_core::notifications::MessageNotification> {
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let search = session.search(query, rooms, Default::default());
        let mut all = Vec::new();
        loop {
            let (page, more) = search.next_page().await.unwrap();
            all.extend(page);
            if !more {
                break;
            }
        }
        if f(&all) {
            return all;
        }
        assert!(tokio::time::Instant::now() < deadline, "timed out waiting for {what}: {all:#?}");
        tokio::time::sleep(Duration::from_millis(300)).await;
    }
}

/// Search finds messages in encrypted rooms (on the device) and in plain
/// ones (on the server too, from before this device), newest first, each
/// once, edits not on their own; and keeps to the rooms it's given.
#[tokio::test(flavor = "multi_thread")]
async fn search_finds_messages_encrypted_or_not() {
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use matrix_sdk::ruma::events::room::message::{ReplacementMetadata, RoomMessageEventContentWithoutRelation};

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "seeker").await;
    let friend = register(&hs, "hider").await;
    let me = owner.user_id().unwrap().to_owned();
    let plain = create_room(&friend, "plain", false, std::slice::from_ref(&me)).await;
    let secret = create_room(&friend, "secret", false, std::slice::from_ref(&me)).await;
    owner.join_room_by_id(&plain).await.unwrap();
    owner.join_room_by_id(&secret).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    friend.get_room(&secret).unwrap().send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    let open = friend.get_room(&plain).unwrap();
    open.send(RoomMessageEventContent::text_plain("an old purple elephant")).await.unwrap();

    let session = start(&hs, &localpart(&owner), &trusting_dir(), false).await;
    wait_for(&session, "both rooms", |list| list.orphans.len() == 2).await;
    friend.sync_once(Default::default()).await.unwrap();
    friend.get_room(&secret).unwrap().send(RoomMessageEventContent::text_plain("a purple elephant, encrypted")).await.unwrap();
    tokio::time::sleep(Duration::from_millis(50)).await;
    let latest = open.send(RoomMessageEventContent::text_plain("a purple elephant in the open")).await.unwrap().response.event_id;
    open.send(RoomMessageEventContent::text_plain("nothing to see here")).await.unwrap();
    let edit = RoomMessageEventContentWithoutRelation::text_plain("a purple elephant in the open!")
        .make_replacement(ReplacementMetadata::new(latest.clone(), None));
    open.send(edit).await.unwrap();

    let found = wait_for_search(&session, "purple elephant", &[], "three elephants", |r| r.len() >= 3).await;
    let bodies: Vec<_> = found.iter().map(|m| m.body.as_str()).collect();
    // Edited: shown with its new words.
    assert_eq!(bodies, ["a purple elephant in the open!", "a purple elephant, encrypted", "an old purple elephant"]);
    assert_eq!(found[0].event_id.as_deref(), Some(latest.as_str()));
    assert_eq!(found[1].room_id, secret.as_str());

    let secret_only = wait_for_search(&session, "elephant", &[secret.to_string()], "the encrypted one", |r| !r.is_empty()).await;
    assert_eq!(secret_only.len(), 1);
    assert_eq!(secret_only[0].body, "a purple elephant, encrypted");

    let (none, more) = session.search("giraffe", &[], Default::default()).next_page().await.unwrap();
    assert!(none.is_empty() && !more);
}

/// Filters narrow both sources, and an edited message is found by its new
/// words and shown with them, in encrypted rooms too.
#[tokio::test(flavor = "multi_thread")]
async fn search_filters_and_edits() {
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use matrix_sdk::ruma::events::room::message::{ReplacementMetadata, RoomMessageEventContentWithoutRelation};
    use miscord_core::search::{Has, SearchFilters};

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "filterer").await;
    let friend = register(&hs, "chatterbox").await;
    let me = owner.user_id().unwrap().to_owned();
    let plain = create_room(&friend, "plain", false, std::slice::from_ref(&me)).await;
    let secret = create_room(&friend, "secret", false, std::slice::from_ref(&me)).await;
    owner.join_room_by_id(&plain).await.unwrap();
    owner.join_room_by_id(&secret).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    friend.get_room(&secret).unwrap().send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    let open = friend.get_room(&plain).unwrap();
    open.send(RoomMessageEventContent::text_plain("old otter news")).await.unwrap();

    let session = start(&hs, &localpart(&owner), &trusting_dir(), false).await;
    wait_for(&session, "both rooms", |list| list.orphans.len() == 2).await;
    friend.sync_once(Default::default()).await.unwrap();
    tokio::time::sleep(Duration::from_millis(1100)).await;
    let since = SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_millis() as u64;
    open.send(RoomMessageEventContent::text_plain("otter pictures at https://example.org/otters")).await.unwrap();
    session.client().get_room(&plain).unwrap().send(RoomMessageEventContent::text_plain("my own otter")).await.unwrap();
    let hidden = friend.get_room(&secret).unwrap();
    let typo = hidden.send(RoomMessageEventContent::text_plain("a secret oter")).await.unwrap().response.event_id;
    hidden
        .send(
            RoomMessageEventContentWithoutRelation::text_plain("a secret otter")
                .make_replacement(ReplacementMetadata::new(typo.clone(), None)),
        )
        .await
        .unwrap();

    let bodies = |r: &[miscord_core::notifications::MessageNotification]| -> Vec<String> {
        r.iter().map(|m| m.body.clone()).collect()
    };
    let all = wait_for_search(&session, "otter", &[], "four otters", |r| r.len() >= 4).await;
    assert_eq!(bodies(&all), ["a secret otter", "my own otter", "otter pictures at https://example.org/otters", "old otter news"]);
    assert_eq!(all[0].event_id.as_deref(), Some(typo.as_str()), "the edited message, not its edit");

    let search = |filters: SearchFilters| {
        let session = session.clone();
        async move {
            let s = session.search("otter", &[], filters);
            let mut all = Vec::new();
            loop {
                let (page, more) = s.next_page().await.unwrap();
                all.extend(page);
                if !more {
                    return all;
                }
            }
        }
    };
    let theirs = search(SearchFilters { senders: vec![friend.user_id().unwrap().to_string()], ..Default::default() }).await;
    assert!(!bodies(&theirs).contains(&"my own otter".to_owned()));
    assert_eq!(theirs.len(), 3);
    let links = search(SearchFilters { has: vec![Has::Link], ..Default::default() }).await;
    assert_eq!(bodies(&links), ["otter pictures at https://example.org/otters"]);
    let recent = search(SearchFilters { after: Some(since), ..Default::default() }).await;
    assert_eq!(recent.len(), 3, "the old one is from before: {:#?}", bodies(&recent));
    let older = search(SearchFilters { before: Some(since), ..Default::default() }).await;
    assert_eq!(bodies(&older), ["old otter news"]);

    // Filters alone, no words: only the device searches.
    let s = session.search("", &[secret.to_string()], SearchFilters { senders: vec![friend.user_id().unwrap().to_string()], ..Default::default() });
    let (page, _) = s.next_page().await.unwrap();
    assert_eq!(bodies(&page), ["a secret otter"]);
}

/// A background check has no server list, but its notifications still
/// name the server a channel is in, through a category.
#[tokio::test(flavor = "multi_thread")]
async fn background_notifications_name_the_server() {
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "member").await;
    let friend = register(&hs, "admin").await;
    let me = owner.user_id().unwrap().to_owned();
    let invite = std::slice::from_ref(&me);
    let server = create_room(&friend, "Nerd Haven", true, invite).await;
    let category = create_room(&friend, "Community", true, invite).await;
    let channel = create_room(&friend, "general", false, invite).await;
    add_child(&friend, &server, &category).await;
    add_child(&friend, &category, &channel).await;
    for room in [&server, &category, &channel] {
        owner.join_room_by_id(room).await.unwrap();
    }
    // The server's icon, for the notification's picture.
    let mut icon = matrix_sdk::ruma::events::room::avatar::RoomAvatarEventContent::new();
    icon.url = Some("mxc://example.org/haven".into());
    friend.sync_once(Default::default()).await.unwrap();
    friend.get_room(&server).unwrap().send_state_event(icon).await.unwrap();

    let dir = scratch_dir();
    let (session, secret) = Session::login(&dir, &hs, &localpart(&owner), PASSWORD, None).await.unwrap();
    let session = Arc::new(session);
    let syncing = session.clone();
    let task = tokio::spawn(async move { syncing.sync(|_| {}).await });
    wait_for(&session, "the server", |list| list.servers.iter().any(|s| s.space_id == server.as_str())).await;
    task.abort();
    let _ = task.await;
    drop(session);

    let session = Session::restore(&dir, &secret, None).await.unwrap();
    session.background_check(Duration::from_secs(20)).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    friend.get_room(&channel).unwrap().send(RoomMessageEventContent::text_plain("hello server")).await.unwrap();
    let found = session.background_check(Duration::from_secs(20)).await.unwrap();
    assert_eq!(found.len(), 1);
    assert_eq!(found[0].room_name.as_deref(), Some("general"));
    assert_eq!(found[0].server_name.as_deref(), Some("Nerd Haven"));
    assert_eq!(found[0].conversation_avatar.as_deref(), Some("mxc://example.org/haven"));

    // Do not disturb, chosen on any device, keeps them quiet.
    session.set_presence_status(miscord_core::presence::Status::Busy).await.unwrap();
    session.background_check(Duration::from_secs(20)).await.unwrap();
    friend.get_room(&channel).unwrap().send(RoomMessageEventContent::text_plain("psst")).await.unwrap();
    assert!(session.background_check(Duration::from_secs(20)).await.unwrap().is_empty());
}

/// Default levels and keywords are push rules: with DMs at mentions only,
/// a keyword still notifies, as a mention.
#[tokio::test(flavor = "multi_thread")]
async fn notify_defaults_and_keywords() {
    use miscord_model::spaces::NotifyLevel;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "keywords").await;
    let friend = register(&hs, "chatter").await;
    let me = owner.user_id().unwrap().to_owned();
    let room = create_room(&friend, "two of us", false, std::slice::from_ref(&me)).await;
    owner.join_room_by_id(&room).await.unwrap();

    let dir = scratch_dir();
    let (session, secret) = Session::login(&dir, &hs, &localpart(&owner), PASSWORD, None).await.unwrap();
    let before = session.notify_defaults().await;
    assert_eq!(before.direct, NotifyLevel::All);
    session.set_default_notify_level(true, NotifyLevel::Mentions).await.unwrap();
    session.set_notify_keywords(&["pineapple".into(), " ".into()]).await.unwrap();
    let after = session.notify_defaults().await;
    assert_eq!((after.direct, after.group), (NotifyLevel::Mentions, before.group));
    assert_eq!(after.keywords, vec!["pineapple".to_owned()]);
    drop(session);

    let session = Session::restore(&dir, &secret, None).await.unwrap();
    session.background_check(Duration::from_secs(20)).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    let chat = friend.get_room(&room).unwrap();
    chat.send(RoomMessageEventContent::text_plain("just chatting")).await.unwrap();
    chat.send(RoomMessageEventContent::text_plain("pineapple on pizza?")).await.unwrap();
    let found = session.background_check(Duration::from_secs(20)).await.unwrap();
    assert_eq!(found.iter().map(|n| (n.body.as_str(), n.highlight)).collect::<Vec<_>>(), [("pineapple on pizza?", true)]);

    // And back.
    session.set_notify_keywords(&[]).await.unwrap();
    session.set_default_notify_level(true, NotifyLevel::All).await.unwrap();
    let reset = session.notify_defaults().await;
    assert_eq!((reset.direct, reset.keywords.len()), (NotifyLevel::All, 0));
}

/// Muting a server covers channels joined later, and a channel unmuted on
/// its own stays unmuted.
#[tokio::test(flavor = "multi_thread")]
async fn server_mute_covers_channels_joined_later() {
    use miscord_model::spaces::NotifyLevel;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "muter").await;
    let friend = register(&hs, "host").await;
    let me = owner.user_id().unwrap().to_owned();
    let invite = std::slice::from_ref(&me);
    let server = create_room(&friend, "Loud Place", true, invite).await;
    let general = create_room(&friend, "general", false, invite).await;
    let memes = create_room(&friend, "memes", false, invite).await;
    add_child(&friend, &server, &general).await;
    add_child(&friend, &server, &memes).await;
    for room in [&server, &general, &memes] {
        owner.join_room_by_id(room).await.unwrap();
    }
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let level = |list: &ServerList, room: &OwnedRoomId| {
        list.servers.iter().flat_map(|s| s.all_channels()).find(|c| c.room_id == room.as_str()).map(|c| c.notify)
    };
    wait_for(&session, "both channels", |list| level(list, &general).is_some() && level(list, &memes).is_some()).await;

    session.set_server_notify_level(server.as_str(), NotifyLevel::Mute).await.unwrap();
    session.set_notify_level(memes.as_str(), NotifyLevel::All).await.unwrap();

    // A new channel, joined after the mute.
    let news = create_room(&friend, "news", false, invite).await;
    add_child(&friend, &server, &news).await;
    owner.join_room_by_id(&news).await.unwrap();
    wait_for(&session, "the new channel, muted", |list| level(list, &news) == Some(NotifyLevel::Mute)).await;
    let list = session.servers().borrow().clone();
    assert_eq!(level(&list, &general), Some(NotifyLevel::Mute));
    assert_eq!(level(&list, &memes), Some(NotifyLevel::All));
}

/// A link to a room's address previews it before joining, and after.
#[tokio::test(flavor = "multi_thread")]
async fn linked_rooms_preview_by_address() {
    use matrix_sdk::ruma::api::client::room::{Visibility, create_room::v3::Request as CreateRoom};
    let hs = homeserver_or_skip!();
    let me = register(&hs, "linker").await;
    let host = register(&hs, "lounger").await;
    let mut request = CreateRoom::new();
    request.name = Some("The Lounge".into());
    request.topic = Some("Kick back".into());
    request.visibility = Visibility::Public;
    request.preset = Some(matrix_sdk::ruma::api::client::room::create_room::v3::RoomPreset::PublicChat);
    let alias_local = unique("lounge");
    request.room_alias_name = Some(alias_local.clone());
    let room = host.create_room(request).await.unwrap().room_id().to_owned();
    let alias = format!("#{alias_local}:{}", host.user_id().unwrap().server_name());

    let session = start(&hs, &localpart(&me), &scratch_dir(), true).await;
    let linked = session.linked_room(&alias, &[]).await.unwrap();
    assert_eq!(linked.room_id, room.as_str());
    assert_eq!((linked.name.as_deref(), linked.topic.as_deref()), (Some("The Lounge"), Some("Kick back")));
    assert_eq!((linked.members, linked.space, linked.joined, linked.knock), (1, false, false, false));

    session.join_room(&alias, &[]).await.unwrap();
    assert!(session.linked_room(&alias, &[]).await.unwrap().joined);
    assert!(session.linked_room("#nowhere:localhost", &[]).await.is_err());
}

/// `@room` goes out as `m.mentions.room`, and only moderators are offered it.
#[tokio::test(flavor = "multi_thread")]
async fn at_room_mentions_the_room() {
    use matrix_sdk::room::MessagesOptions;
    use miscord_core::timeline::TimelineKind;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "announcer").await;
    let friend = register(&hs, "listener").await;
    let shared = create_room(&owner, "announcements", false, &[friend.user_id().unwrap().to_owned()]).await;
    friend.join_room_by_id(&shared).await.unwrap();

    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    let guest = start(&hs, &localpart(&friend), &scratch_dir(), false).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    wait_for(&guest, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    assert!(session.can_mention_room(shared.as_str()).await.unwrap(), "the room's creator may");
    assert!(!guest.can_mention_room(shared.as_str()).await.unwrap(), "an ordinary member may not");
    assert!(session.can_delete_others(shared.as_str()).await.unwrap(), "the creator moderates");
    assert!(!guest.can_delete_others(shared.as_str()).await.unwrap(), "an ordinary member doesn't");

    let timeline = session.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
    timeline.send(&"@room standup in five".into(), None).await.unwrap();
    let mentions = tokio::time::timeout(WAIT, async {
        loop {
            friend.sync_once(Default::default()).await.unwrap();
            let room = friend.get_room(&shared).unwrap();
            let page = room.messages(MessagesOptions::backward()).await.unwrap();
            for event in page.chunk {
                let json: serde_json::Value = event.raw().deserialize_as().unwrap();
                if json["content"]["body"] == "@room standup in five" {
                    return json["content"]["m.mentions"].clone();
                }
            }
        }
    })
    .await
    .expect("the message");
    assert_eq!(mentions["room"], true);
}

/// With read receipts turned off, reading still clears the unread count,
/// but the receipt is private: others keep seeing the last public one.
#[tokio::test(flavor = "multi_thread")]
async fn private_read_receipts_clear_unreads_but_stay_private() {
    use matrix_sdk::ruma::events::receipt::{ReceiptThread, ReceiptType};
    use miscord_core::privacy::PrivacySettings;
    use miscord_core::timeline::TimelineKind;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "reader").await;
    let friend = register(&hs, "writer").await;
    let me = owner.user_id().unwrap().to_owned();
    let shared = create_room(&friend, "receipts", false, std::slice::from_ref(&me)).await;
    owner.join_room_by_id(&shared).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    let room = friend.get_room(&shared).unwrap();
    let unread = |n: u64| {
        let shared = shared.clone();
        move |list: &ServerList| list.orphans.iter().any(|r| r.room_id == shared.as_str() && r.unread.notifications == n)
    };
    let public_receipt = async || {
        friend.sync_once(Default::default()).await.unwrap();
        room.load_user_receipt(ReceiptType::Read, &ReceiptThread::Unthreaded, &me).await.unwrap().map(|(id, _)| id)
    };
    // Where our "new" line sits: our own account data in the room.
    let fully_read = async || {
        use matrix_sdk::ruma::events::fully_read::FullyReadEventContent;
        owner.sync_once(Default::default()).await.unwrap();
        let raw = owner.get_room(&shared).unwrap().account_data_static::<FullyReadEventContent>().await.unwrap();
        raw.and_then(|r| r.deserialize().ok()).map(|e| e.content.event_id)
    };

    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    let channel = session.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();

    let first = room.send(RoomMessageEventContent::text_plain("first")).await.unwrap().response.event_id;
    wait_for(&session, "the first message", unread(1)).await;
    channel.mark_read().await.unwrap();
    wait_for(&session, "the count to clear", unread(0)).await;
    assert_eq!(public_receipt().await, Some(first.clone()));
    assert_eq!(fully_read().await, Some(first.clone()), "the new line moves with reading");

    session.set_privacy(PrivacySettings { read_receipts: false, ..Default::default() }).unwrap();
    let second = room.send(RoomMessageEventContent::text_plain("second")).await.unwrap().response.event_id;
    wait_for(&session, "the second message", unread(1)).await;
    channel.mark_read().await.unwrap();
    wait_for(&session, "the count to clear again", unread(0)).await;
    assert_eq!(public_receipt().await, Some(first.clone()));
    assert_eq!(fully_read().await, Some(second), "the new line moves with private receipts too");

    // Marking the room read from its menu is private too.
    room.send(RoomMessageEventContent::text_plain("third")).await.unwrap();
    wait_for(&session, "the third message", unread(1)).await;
    session.mark_read(shared.as_str()).await.unwrap();
    wait_for(&session, "the count to clear once more", unread(0)).await;
    assert_eq!(public_receipt().await, Some(first));
}

/// Someone reading our message shows on it in our open timeline, live,
/// over sliding sync as over plain sync.
async fn receipts_reach_an_open_timeline(sliding: bool) {
    use matrix_sdk::ruma::api::client::receipt::create_receipt::v3::ReceiptType;
    use matrix_sdk::ruma::events::receipt::ReceiptThread;
    use miscord_core::timeline::TimelineKind;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "sender").await;
    let friend = register(&hs, "looker").await;
    let me = owner.user_id().unwrap().to_owned();
    let friend_id = friend.user_id().unwrap().to_string();
    let shared = create_room(&friend, "seen", false, std::slice::from_ref(&me)).await;
    owner.join_room_by_id(&shared).await.unwrap();
    let session = start(&hs, &localpart(&owner), &scratch_dir(), sliding).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    let timeline = session.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();

    let ours = owner.get_room(&shared).unwrap();
    owner.sync_once(Default::default()).await.unwrap();
    let ours = ours.send(RoomMessageEventContent::text_plain("did you see this?")).await.unwrap().response.event_id;
    friend.sync_once(Default::default()).await.unwrap();
    let room = friend.get_room(&shared).unwrap();
    room.send_single_receipt(ReceiptType::Read, ReceiptThread::Unthreaded, ours.clone()).await.unwrap();

    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let (entries, _) = timeline.subscribe().await;
        let seen = entries.iter().any(|e| format!("{e:?}").contains(&friend_id) && format!("{e:?}").contains("did you see this?"));
        if seen {
            break;
        }
        assert!(tokio::time::Instant::now() < deadline, "sliding {sliding}: no receipt on our message: {entries:#?}");
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn receipts_reach_an_open_timeline_over_sliding_sync() {
    receipts_reach_an_open_timeline(true).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn receipts_reach_an_open_timeline_over_plain_sync() {
    receipts_reach_an_open_timeline(false).await;
}

/// Pinned DMs come in the order they were pinned in, as `m.favourite` tags
/// another sign-in sees too; a pinned DM doesn't close; unpinning lets go.
#[tokio::test(flavor = "multi_thread")]
async fn dms_pin_to_the_sidebar() {
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "pinner").await;
    let first = register(&hs, "pinned").await;
    let second = register(&hs, "pinned").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    let a = session.start_dm(&[first.user_id().unwrap().to_string()]).await.unwrap();
    let b = session.start_dm(&[second.user_id().unwrap().to_string()]).await.unwrap();
    wait_for(&session, "both DMs", |list| {
        [&a, &b].iter().all(|id| list.direct_messages.iter().any(|r| &&r.room_id == id))
    })
    .await;

    session.pin_dm(&b, true).await.unwrap();
    session.pin_dm(&a, true).await.unwrap();
    let order = vec![b.clone(), a.clone()];
    wait_for(&session, "both pinned, in that order", |list| list.pinned_dms == order).await;
    assert!(session.servers().borrow().direct_messages.iter().filter(|r| r.pinned).count() == 2);

    // Another sign-in, with nothing written there, sees the same.
    let other = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    wait_for(&other, "the pins on another sign-in", |list| list.pinned_dms == order).await;

    session.close_dm(&b).await.unwrap();
    assert!(session.servers().borrow().direct_messages.iter().any(|r| r.room_id == b), "a pinned DM stays listed");

    session.pin_dm(&b, false).await.unwrap();
    let a_only = vec![a.clone()];
    wait_for(&session, "b unpinned", |list| list.pinned_dms == a_only).await;
    wait_for(&other, "b unpinned on the other sign-in", |list| list.pinned_dms == a_only).await;
}

/// A closed DM leaves the list until someone writes again or it's opened;
/// group DMs can be renamed and left; servers in common are found.
#[tokio::test(flavor = "multi_thread")]
async fn dms_close_rename_leave_and_share_servers() {
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "tidy").await;
    let friend = register(&hs, "pal").await;
    let third = register(&hs, "other").await;
    let friend_id = friend.user_id().unwrap().to_string();
    let session = start(&hs, &localpart(&owner), &trusting_dir(), false).await;

    let dm = session.start_dm(std::slice::from_ref(&friend_id)).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    friend.join_room_by_id(dm.as_str().try_into().unwrap()).await.unwrap();
    let friend_dm = friend.get_room(<&matrix_sdk::ruma::RoomId>::try_from(dm.as_str()).unwrap()).unwrap();
    friend_dm.send(RoomMessageEventContent::text_plain("hello")).await.unwrap();
    let listed = |id: &str| {
        let id = id.to_owned();
        move |list: &ServerList| list.direct_messages.iter().any(|r| r.room_id == id && r.last_message.is_some())
    };
    let closed = |id: &str| {
        let id = id.to_owned();
        move |list: &ServerList| {
            list.closed_direct_messages.iter().any(|r| r.room_id == id) && !list.direct_messages.iter().any(|r| r.room_id == id)
        }
    };
    wait_for(&session, "the DM", listed(&dm)).await;
    session.mark_read(&dm).await.unwrap();

    session.close_dm(&dm).await.unwrap();
    wait_for(&session, "the DM to close", closed(&dm)).await;
    friend_dm.send(RoomMessageEventContent::text_plain("still there?")).await.unwrap();
    wait_for(&session, "a new message to bring it back", |list| {
        list.direct_messages.iter().any(|r| r.room_id == dm && r.last_message.as_ref().is_some_and(|m| m.body == "still there?"))
    })
    .await;

    session.mark_read(&dm).await.unwrap();
    session.close_dm(&dm).await.unwrap();
    wait_for(&session, "the DM to close again", closed(&dm)).await;
    session.reopen_dm(&dm).await.unwrap();
    wait_for(&session, "opening it to bring it back", listed(&dm)).await;

    let group = session.start_dm(&[friend_id.clone(), third.user_id().unwrap().to_string()]).await.unwrap();
    session.rename_room(&group, "Trio").await.unwrap();
    wait_for(&session, "the new name", |list| {
        list.direct_messages.iter().any(|r| r.room_id == group && r.name.as_deref() == Some("Trio"))
    })
    .await;
    session.leave_room(&group).await.unwrap();
    wait_for(&session, "the group DM to go", |list| {
        ![&list.direct_messages, &list.closed_direct_messages].iter().any(|l| l.iter().any(|r| r.room_id == group))
    })
    .await;

    let space = create_room(&friend, "Shared server", true, &[owner.user_id().unwrap().to_owned()]).await;
    owner.join_room_by_id(&space).await.unwrap();
    wait_for(&session, "the server", |list| list.servers.iter().any(|s| s.space_id == space.as_str())).await;
    let mutual = session.mutual_servers(&friend_id).await.unwrap();
    assert_eq!(mutual.iter().map(|(id, name, _)| (id.as_str(), name.as_str())).collect::<Vec<_>>(), [(space.as_str(), "Shared server")]);
    assert!(session.mutual_servers(third.user_id().unwrap().as_str()).await.unwrap().is_empty());
}

#[tokio::test(flavor = "multi_thread")]
async fn sessions_are_listed_renamed_and_signed_out() {
    use miscord_core::devices::SignOut;
    let hs = homeserver_or_skip!();
    let other = register(&hs, "devices").await;
    let other_id = other.device_id().unwrap().to_string();
    let session = start(&hs, &localpart(&other), &scratch_dir(), false).await;

    let devices = session.devices().await.unwrap();
    assert_eq!(devices.len(), 2);
    assert!(devices[0].current && !devices[1].current);
    assert_eq!(devices[0].display_name.as_deref(), Some(miscord_core::devices::new_device_name().as_str()));
    assert_eq!(devices[1].device_id, other_id);

    session.rename_device(&other_id, "  Old laptop ").await.unwrap();
    let devices = session.devices().await.unwrap();
    assert_eq!(devices[1].display_name.as_deref(), Some("Old laptop"));

    let ids = [other_id.clone()];
    assert_eq!(session.sign_out_devices(&ids, None).await.unwrap(), SignOut::NeedsPassword);
    assert_eq!(session.sign_out_devices(&ids, Some("nope")).await.unwrap(), SignOut::WrongPassword);
    assert_eq!(session.sign_out_devices(&ids, Some(PASSWORD)).await.unwrap(), SignOut::Done);
    let devices = session.devices().await.unwrap();
    assert_eq!(devices.iter().map(|d| d.current).collect::<Vec<_>>(), [true]);
    // A password account has no account page.
    assert!(session.account_page(miscord_core::devices::Page::Account).await.is_none());
}

#[tokio::test(flavor = "multi_thread")]
async fn accounts_are_deleted_with_their_password() {
    use miscord_core::devices::SignOut;
    let hs = homeserver_or_skip!();
    let me = register(&hs, "leaving").await;
    let friend = register(&hs, "stays").await;
    let user = localpart(&me);
    let room = create_room(&friend, "Hangout", false, &[me.user_id().unwrap().to_owned()]).await;
    me.join_room_by_id(&room).await.unwrap();
    let session = start(&hs, &user, &scratch_dir(), false).await;

    assert_eq!(session.delete_account(None, true).await.unwrap(), SignOut::NeedsPassword);
    assert_eq!(session.delete_account(Some("nope"), true).await.unwrap(), SignOut::WrongPassword);
    // Still there after a wrong password.
    assert!(me.whoami().await.is_ok());
    assert_eq!(session.delete_account(Some(PASSWORD), true).await.unwrap(), SignOut::Done);

    // Gone: signed out everywhere, out of the room, and no signing in again.
    assert!(me.whoami().await.is_err());
    // The homeserver takes it out of rooms in the background.
    let membership = || async {
        let request = matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request::new(
            room.clone(),
            matrix_sdk::ruma::events::StateEventType::RoomMember,
            me.user_id().unwrap().to_string(),
        );
        let state: serde_json::Value =
            serde_json::from_str(friend.send(request).await.unwrap().event_or_content.get()).unwrap();
        state["membership"].as_str().unwrap_or_default().to_owned()
    };
    let deadline = tokio::time::Instant::now() + WAIT;
    while membership().await != "leave" {
        assert!(tokio::time::Instant::now() < deadline, "still in the room");
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
    let again = Client::builder().homeserver_url(&hs).build().await.unwrap();
    assert!(again.matrix_auth().login_username(&user, PASSWORD).await.is_err());
}

#[tokio::test(flavor = "multi_thread")]
async fn presence_is_followed_and_chosen() {
    use matrix_sdk::ruma::api::client::presence::get_presence;
    use matrix_sdk::ruma::presence::PresenceState;
    use miscord_core::presence::{Activity, Status};
    let hs = homeserver_or_skip!();
    let me = register(&hs, "present").await;
    let friend = register(&hs, "around").await;
    let my_id = me.user_id().unwrap().to_owned();
    let friend_id = friend.user_id().unwrap().to_string();
    let session = start(&hs, &localpart(&me), &scratch_dir(), true).await;

    // Presence is only shared with people in a room together.
    let dm = session.start_dm(std::slice::from_ref(&friend_id)).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    friend.join_room_by_id(dm.as_str().try_into().unwrap()).await.unwrap();
    wait_for(&session, "the DM's partner", |list| {
        list.direct_messages.iter().any(|r| r.room_id == dm && r.dm_partner.as_deref() == Some(friend_id.as_str()))
    })
    .await;

    // Sliding sync brings no presence; following someone asks.
    friend.set_presence(PresenceState::Online, None, true).await.unwrap();
    let (_, mut changes) = session.presence_changes();
    session.track_presence(std::slice::from_ref(&friend_id)).await;
    let heard = tokio::time::timeout(WAIT, async {
        loop {
            let batch = changes.recv().await.unwrap();
            if let Some(p) = batch.into_iter().find(|p| p.user_id == friend_id) {
                return p;
            }
        }
    })
    .await
    .expect("the friend's presence");
    assert_eq!(heard.activity, Activity::Online);

    // Our own status reaches the server, and stays chosen.
    let seen_by_friend = || async {
        let r = friend.send(get_presence::v3::Request::new(my_id.clone())).await.unwrap();
        Activity::from(&r.presence)
    };
    session.set_presence_status(Status::Invisible).await.unwrap();
    assert_eq!(session.presence_status().await, Status::Invisible);
    assert_eq!(seen_by_friend().await, Activity::Offline);
    session.set_presence_status(Status::Idle).await.unwrap();
    assert_eq!(seen_by_friend().await, Activity::Idle);
    session.set_presence_status(Status::Online).await.unwrap();
    assert_eq!(seen_by_friend().await, Activity::Online);
    session.set_away(true).await.unwrap();
    assert_eq!(seen_by_friend().await, Activity::Idle);
    session.set_away(false).await.unwrap();
    assert_eq!(seen_by_friend().await, Activity::Online);
    // And stays online: Synapse counts us offline a minute or so after it
    // last heard from us, and sliding sync doesn't count.
    tokio::time::sleep(std::time::Duration::from_secs(90)).await;
    assert_eq!(seen_by_friend().await, Activity::Online);
    // Busy where the homeserver has it (Synapse only with MSC3026 on).
    session.set_presence_status(Status::Busy).await.unwrap();
    assert_eq!(session.presence_status().await, Status::Busy);
    assert!(matches!(seen_by_friend().await, Activity::Busy | Activity::Online));
}

/// Following needs a channel the Workflows bot can read, and the bot: this
/// homeserver offers none, so a readable channel is refused for that.
#[tokio::test(flavor = "multi_thread")]
async fn following_a_channel_is_refused_where_the_bot_cant_repost() {
    use miscord_core::servers::{Access, ChannelKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "follower").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    // Open to anyone with its link: its channels aren't encrypted unless asked.
    let theirs = session.create_server("Their Place", None, Access::Link, false).await.unwrap();
    let private = session.create_channel(&theirs, None, "staff", ChannelKind::Text, true).await.unwrap();
    let sealed = session.create_channel(&theirs, None, "news", ChannelKind::Text, false).await.unwrap();
    let open = session.create_channel(&theirs, None, "updates", ChannelKind::Text, false).await.unwrap();
    let mine = session.create_server("My Place", None, Access::Invite, false).await.unwrap();
    let into = session.create_channel(&mine, None, "feed", ChannelKind::Text, false).await.unwrap();
    let room = |id: &str| session.client().get_room(<&matrix_sdk::ruma::RoomId>::try_from(id).unwrap()).unwrap();
    room(&sealed).enable_encryption().await.unwrap();

    // Only those invited may join a private channel, or a channel of a
    // server only for those invited: the bot can't get in.
    let err = session.follow_channel(&mine, &into, &private, &theirs, "Their Place #staff").await.unwrap_err().to_string();
    assert!(err.contains("Only invited people"), "{err}");
    let closed = session.create_server("Closed", None, Access::Invite, false).await.unwrap();
    let inner = session.create_channel(&closed, None, "news", ChannelKind::Text, false).await.unwrap();
    let err = session.follow_channel(&mine, &into, &inner, &closed, "Closed #news").await.unwrap_err().to_string();
    assert!(err.contains("Only invited people"), "{err}");
    // The bot can't read an encrypted one.
    let err = session.follow_channel(&mine, &into, &sealed, &theirs, "Their Place #news").await.unwrap_err().to_string();
    assert!(err.contains("encrypted"), "{err}");
    // This homeserver offers no Workflows bot to repost with.
    let err = session.follow_channel(&mine, &into, &open, &theirs, "Their Place #updates").await.unwrap_err().to_string();
    assert!(err.contains("no Workflows bot"), "{err}");
    assert!(session.server_workflows(&mine).await.unwrap().is_empty(), "nothing kept");
}

#[tokio::test(flavor = "multi_thread")]
async fn server_insights_count_joins_leaves_and_talk() {
    use miscord_core::servers::{Access, ChannelKind};
    use miscord_core::timeline::TimelineKind;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "counter").await;
    let friend = register(&hs, "passerby").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let guest = start(&hs, &localpart(&friend), &scratch_dir(), true).await;
    let server = |list: &ServerList, id: &str| list.servers.iter().find(|s| s.space_id == id).cloned();

    let hub = session.create_server("Busy Place", None, Access::Invite, false).await.unwrap();
    let general = session.create_channel(&hub, None, "general", ChannelKind::Text, false).await.unwrap();
    let quiet = session.create_channel(&hub, None, "quiet", ChannelKind::Text, false).await.unwrap();
    session.invite_to_server(&hub, &[friend.user_id().unwrap().to_string()]).await.unwrap();
    wait_for(&guest, "the invite", |list| list.invites.iter().any(|i| i.room_id == hub)).await;
    guest.accept_invite(&hub).await.unwrap();
    wait_for(&guest, "the channels", |list| {
        server(list, &hub).is_some_and(|s| s.all_channels().filter(|c| c.joined).count() >= 2)
    })
    .await;
    wait_for(&session, "the channels", |list| {
        server(list, &hub).is_some_and(|s| s.all_channels().filter(|c| c.joined).count() >= 2)
    })
    .await;

    let mine = session.timeline(&general, TimelineKind::ServerChannel, None).await.unwrap();
    let theirs = guest.timeline(&general, TimelineKind::ServerChannel, None).await.unwrap();
    for text in ["hello", "anyone here?"] {
        mine.send(&text.into(), None).await.unwrap();
    }
    theirs.send(&"hi!".into(), None).await.unwrap();
    session.timeline(&quiet, TimelineKind::ServerChannel, None).await.unwrap().send(&"echo".into(), None).await.unwrap();
    guest.leave_server(&hub).await.unwrap();

    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let i = session.server_insights(&hub, 0).await.unwrap();
        let busiest: Vec<_> = i.channels.iter().map(|c| (c.room_id.as_str(), c.messages, c.talkers)).collect();
        if i.messages.iter().sum::<u32>() == 4 && i.leaves.iter().sum::<u32>() == 1 {
            assert_eq!(busiest, [(general.as_str(), 3, 2), (quiet.as_str(), 1, 1)]);
            // The owner and the guest joined; the guest left.
            assert_eq!(i.joins.iter().sum::<u32>(), 2);
            assert_eq!((i.talkers_week, i.talkers_month, i.members), (2, 2, 1));
            assert_eq!(i.by_hour.iter().sum::<u32>(), 4);
            assert!(!i.partial);
            break;
        }
        assert!(tokio::time::Instant::now() < deadline, "timed out waiting for the counts: {i:?}");
        tokio::time::sleep(Duration::from_millis(500)).await;
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn a_docs_channels_pages_are_written_by_moderators_and_read_by_all() {
    use miscord_core::servers::{Access, ChannelKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "librarian").await;
    let friend = register(&hs, "reader").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let guest = start(&hs, &localpart(&friend), &scratch_dir(), true).await;
    let server = |list: &ServerList, id: &str| list.servers.iter().find(|s| s.space_id == id).cloned();

    let hub = session.create_server("Guild Hall", None, Access::Invite, false).await.unwrap();
    let docs = session.create_channel(&hub, None, "handbook", ChannelKind::Docs, false).await.unwrap();
    assert!(session.may_edit_docs(&docs).await.unwrap());
    let rules = session.save_doc_page(&docs, None, "Server rules", "1. Be kind").await.unwrap();
    let faq = session.save_doc_page(&docs, None, "FAQ", "**Q:** When?").await.unwrap();
    assert_eq!((rules.as_str(), faq.as_str()), ("server-rules", "faq"));

    session.invite_to_server(&hub, &[friend.user_id().unwrap().to_string()]).await.unwrap();
    wait_for(&guest, "the invite", |list| list.invites.iter().any(|i| i.room_id == hub)).await;
    guest.accept_invite(&hub).await.unwrap();
    wait_for(&guest, "the docs channel, as one", |list| {
        server(list, &hub).is_some_and(|s| s.all_channels().any(|c| c.room_id == docs && c.joined && c.docs))
    })
    .await;
    let pages = guest.doc_pages(&docs).await.unwrap();
    assert_eq!(
        pages.iter().map(|p| (p.title.as_str(), p.body.as_str())).collect::<Vec<_>>(),
        [("Server rules", "1. Be kind"), ("FAQ", "**Q:** When?")]
    );
    assert_eq!(pages[0].edited_by, owner.user_id().unwrap().as_str());

    // Readers read.
    assert!(!guest.may_edit_docs(&docs).await.unwrap());
    assert!(guest.save_doc_page(&docs, Some(&rules), "Rules", "anything goes").await.is_err());

    // Changes reach them as they happen.
    let mut changed = guest.docs_changed();
    session.save_doc_page(&docs, Some(&rules), "Server rules", "1. Be kind\n2. No spam").await.unwrap();
    session.reorder_doc_pages(&docs, &[faq.clone(), rules.clone()]).await.unwrap();
    session.delete_doc_page(&docs, &faq).await.unwrap();
    let heard = tokio::time::timeout(WAIT, async {
        while changed.recv().await.ok().as_deref() != Some(docs.as_str()) {}
    })
    .await;
    assert!(heard.is_ok(), "the change wasn't heard");
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let pages = guest.doc_pages(&docs).await.unwrap();
        if pages.len() == 1 {
            assert_eq!((pages[0].id.as_str(), pages[0].body.as_str()), (rules.as_str(), "1. Be kind\n2. No spam"));
            break;
        }
        assert!(tokio::time::Instant::now() < deadline, "timed out waiting for the FAQ to go: {pages:?}");
        tokio::time::sleep(Duration::from_millis(300)).await;
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn a_forums_posts_are_threads_with_their_titles_and_tags() {
    use miscord_core::forum::{Forum, Tag};
    use miscord_core::servers::{Access, ChannelKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "forumkeeper").await;
    let friend = register(&hs, "forumguest").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let guest = start(&hs, &localpart(&friend), &scratch_dir(), true).await;
    let server = |list: &ServerList, id: &str| list.servers.iter().find(|s| s.space_id == id).cloned();

    // Invite-only, so its channels are encrypted.
    let hub = session.create_server("Help Hub", None, Access::Invite, false).await.unwrap();
    let forum = session.create_channel(&hub, None, "help-desk", ChannelKind::Forum, false).await.unwrap();
    session
        .set_forum(
            &forum,
            &Forum {
                tags: vec![
                    Tag { id: String::new(), name: "Bug report".into(), emoji: Some("🐛".into()) },
                    Tag { id: String::new(), name: "Idea".into(), emoji: None },
                ],
                gallery: false,
            },
        )
        .await
        .unwrap();

    session.invite_to_server(&hub, &[friend.user_id().unwrap().to_string()]).await.unwrap();
    wait_for(&guest, "the invite", |list| list.invites.iter().any(|i| i.room_id == hub)).await;
    guest.accept_invite(&hub).await.unwrap();
    wait_for(&guest, "the forum, as a forum", |list| {
        server(list, &hub).is_some_and(|s| s.all_channels().any(|c| c.room_id == forum && c.joined && c.forum))
    })
    .await;
    let tags = guest.forum(&forum).await.unwrap().expect("it's a forum");
    assert_eq!(tags.tags.iter().map(|t| t.id.as_str()).collect::<Vec<_>>(), ["bug-report", "idea"]);

    let post = guest
        .forum_post(&forum, "Calls drop at midnight", "Every night at **12**.\n\nOnly on Wi-Fi.", &["bug-report".into()])
        .await
        .unwrap();

    // The owner sees it as a post, with what it says of itself.
    let posts = session.forum_posts(&forum).await.unwrap();
    let mut list = Box::pin(posts.subscribe().await);
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        posts.paginate().await.unwrap();
        let shown = tokio::time::timeout_at(deadline, futures_util::StreamExt::next(&mut list))
            .await
            .expect("timed out waiting for the post")
            .unwrap();
        if let [p] = shown.as_slice()
            && p.root.event_id == post
            && p.tags == ["bug-report"]
        {
            assert_eq!(p.title, "Calls drop at midnight");
            assert_eq!(p.excerpt, "Every night at 12. Only on Wi-Fi.");
            break;
        }
    }

    // A newer post goes above it; a reply to the older brings it back up.
    let idea = guest.forum_post(&forum, "Pink theme", "", &["idea".into()]).await.unwrap();
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let shown = tokio::time::timeout_at(deadline, futures_util::StreamExt::next(&mut list))
            .await
            .expect("timed out waiting for the newer post on top")
            .unwrap();
        if shown.iter().map(|p| p.root.event_id.as_str()).collect::<Vec<_>>() == [idea.as_str(), post.as_str()] {
            break;
        }
    }
    let thread = session.timeline(&forum, miscord_core::timeline::TimelineKind::ServerChannel, Some(&post)).await.unwrap();
    thread.send(&"Same here".into(), None).await.unwrap();
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let shown = tokio::time::timeout_at(deadline, futures_util::StreamExt::next(&mut list))
            .await
            .expect("timed out waiting for the answered post back on top")
            .unwrap();
        if shown.len() == 2 && shown[0].root.event_id == post && shown[0].replies == 1 && shown[1].root.event_id == idea {
            break;
        }
    }

    // Only those who may may change the tags.
    assert!(guest.set_forum(&forum, &Forum::default()).await.is_err());

    // A post with a picture, encrypted: its picture comes with it.
    let png = vec![
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0x0D, 0x49, 0x48, 0x44, 0x52, 0, 0, 0, 1, 0, 0, 0, 1,
        8, 6, 0, 0, 0, 0x1F, 0x15, 0xC4, 0x89, 0, 0, 0, 0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF,
        0xC0, 0xF0, 0x1F, 0, 0x05, 0, 0x01, 0xFF, 0x89, 0x99, 0x3D, 0x1D, 0, 0, 0, 0, 0x49, 0x45, 0x4E, 0x44, 0xAE,
        0x42, 0x60, 0x82,
    ];
    let pictured = guest.forum_post_picture(&forum, "My cat", "Look at him", &[], png, "cat.png".into()).await.unwrap();
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let shown = tokio::time::timeout_at(deadline, futures_util::StreamExt::next(&mut list))
            .await
            .expect("timed out waiting for the picture post")
            .unwrap();
        if let Some(p) = shown.iter().find(|p| p.root.event_id == pictured)
            && p.picture.is_some()
        {
            assert_eq!((p.title.as_str(), p.excerpt.as_str()), ("My cat", "Look at him"));
            assert!(p.picture.as_deref().unwrap().contains("\"file\""), "encrypted: {:?}", p.picture);
            break;
        }
    }

    // A gallery, its tags kept.
    let tags = session.forum(&forum).await.unwrap().unwrap().tags;
    session.set_forum(&forum, &Forum { tags: tags.clone(), gallery: true }).await.unwrap();
    let now = session.forum(&forum).await.unwrap().unwrap();
    assert!(now.gallery);
    assert_eq!(now.tags, tags);

    // A text channel made a forum: listed as one, and a forum to post in.
    let chat = session.create_channel(&hub, None, "general", ChannelKind::Text, false).await.unwrap();
    session.turn_into_forum(&hub, &chat).await.unwrap();
    wait_for(&guest, "the channel turned into a forum", |list| {
        server(list, &hub).is_some_and(|s| s.all_channels().any(|c| c.room_id == chat && c.forum))
    })
    .await;
    assert!(session.forum(&chat).await.unwrap().is_some());
    session.forum_post(&chat, "First post", "", &[]).await.unwrap();
}

#[tokio::test(flavor = "multi_thread")]
async fn servers_are_made_arranged_and_shared() {
    use miscord_core::servers::{Access, ChannelKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "maker").await;
    let friend = register(&hs, "guest").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let guest = start(&hs, &localpart(&friend), &scratch_dir(), true).await;
    let server = |list: &ServerList, id: &str| list.servers.iter().find(|s| s.space_id == id).cloned();

    // An invite-only server with Discord's starter channels.
    let private = session.create_server("Hideout", None, Access::Invite, true).await.unwrap();
    let made = server(&session.servers().borrow(), &private).expect("the new server is listed");
    assert_eq!(made.name.as_deref(), Some("Hideout"));
    assert!(made.can_manage && made.can_invite);
    let layout: Vec<_> = made
        .categories
        .iter()
        .map(|c| {
            let channels: Vec<_> = c.channels.iter().map(|ch| (ch.name.clone().unwrap(), ch.kind)).collect();
            (c.name.clone().unwrap(), channels)
        })
        .collect();
    use miscord_model::spaces::RoomKind;
    assert_eq!(
        layout,
        [
            ("Text Channels".to_owned(), vec![("general".to_owned(), RoomKind::Text)]),
            ("Voice Channels".to_owned(), vec![("General".to_owned(), RoomKind::Voice)]),
        ]
    );
    assert!(made.all_channels().all(|c| c.joined));
    assert_eq!(session.server_invite_link(&private).await.unwrap(), None);
    let general = made.categories[0].channels[0].room_id.clone();
    let general_room = owner_room(&session, &general);
    assert!(general_room.latest_encryption_state().await.unwrap().is_encrypted());

    // An invite is to the server; accepting joins its channels too.
    session.invite_to_server(&private, &[friend.user_id().unwrap().to_string()]).await.unwrap();
    wait_for(&guest, "the invite", |list| list.invites.iter().any(|i| i.room_id == private)).await;
    guest.accept_invite(&private).await.unwrap();
    wait_for(&guest, "the server's channels", |list| {
        server(list, &private).is_some_and(|s| s.all_channels().filter(|c| c.joined).count() == 2)
    })
    .await;
    let seen = server(&guest.servers().borrow(), &private).unwrap();
    assert!(!seen.can_manage && seen.categories.iter().all(|c| !c.can_manage));

    // Channels and categories come and go.
    let loose = session.create_channel(&private, None, "Off Topic", ChannelKind::Text, false).await.unwrap();
    let games = session.create_category(&private, "Games", false).await.unwrap();
    let lobby = session.create_channel(&private, Some(&games), "Lobby", ChannelKind::Voice, false).await.unwrap();
    let now = server(&session.servers().borrow(), &private).unwrap();
    assert_eq!(now.channels.iter().map(|c| c.name.clone().unwrap()).collect::<Vec<_>>(), ["Off Topic"]);
    assert!(now.categories.iter().any(|c| c.space_id == games && c.channels.iter().any(|ch| ch.room_id == lobby)));

    session.delete_category(&private, &games).await.unwrap();
    wait_for(&session, "the category's channels to move up", |list| {
        server(list, &private).is_some_and(|s| {
            s.categories.iter().all(|c| c.space_id != games) && s.channels.iter().any(|c| c.room_id == lobby)
        })
    })
    .await;
    session.delete_channel(&private, &loose).await.unwrap();
    wait_for(&session, "the channel to go", |list| {
        server(list, &private).is_some_and(|s| s.all_channels().all(|c| c.room_id != loose))
    })
    .await;
    wait_for(&guest, "the guest to see it go", |list| {
        server(list, &private).is_some_and(|s| s.all_channels().all(|c| c.room_id != loose))
    })
    .await;
    // Closed, so the guest loses it too rather than keeping it on its own.
    let mut tries = 0;
    while guest.client().joined_rooms().iter().any(|r| r.room_id().as_str() == loose) {
        tries += 1;
        assert!(tries < 100, "the guest kept the deleted channel");
        tokio::time::sleep(Duration::from_millis(100)).await;
    }

    // A server anyone can join has a link, and joining by it works.
    let open = session.create_server("Town Square", None, Access::Link, true).await.unwrap();
    let link = session.server_invite_link(&open).await.unwrap().expect("an open server has a link");
    assert!(link.starts_with("https://matrix.to/#/"), "{link}");
    let open_general = server(&session.servers().borrow(), &open).unwrap().categories[0].channels[0].room_id.clone();
    assert!(!owner_room(&session, &open_general).latest_encryption_state().await.unwrap().is_encrypted());
    assert_eq!(guest.join_server(&link, &[]).await.unwrap(), open);
    wait_for(&guest, "the open server's channels", |list| {
        server(list, &open).is_some_and(|s| s.all_channels().filter(|c| c.joined).count() == 2)
    })
    .await;

    guest.leave_server(&open).await.unwrap();
    wait_for(&guest, "the server to go", |list| server(list, &open).is_none()).await;
    assert!(guest.client().joined_rooms().iter().all(|r| r.room_id().as_str() != open_general));
}

#[tokio::test(flavor = "multi_thread")]
async fn channels_and_categories_are_dragged_into_place() {
    use miscord_core::servers::{Access, ChannelKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "mover").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let server = session.create_server("Shuffle", None, Access::Invite, false).await.unwrap();
    let mut made = Vec::new();
    for name in ["a", "b", "c"] {
        made.push(session.create_channel(&server, None, name, ChannelKind::Text, false).await.unwrap());
    }
    let [a, b, c] = made.try_into().unwrap();
    let x = session.create_category(&server, "X", false).await.unwrap();
    let y = session.create_category(&server, "Y", false).await.unwrap();
    let layout = |list: &ServerList| {
        let s = list.servers.iter().find(|s| s.space_id == server)?;
        let channels = |cs: &[miscord_model::spaces::Channel]| -> Vec<String> {
            cs.iter().map(|c| c.name.clone().unwrap()).collect()
        };
        let categories: Vec<_> = s.categories.iter().map(|c| (c.name.clone().unwrap(), channels(&c.channels))).collect();
        Some((channels(&s.channels), categories))
    };
    let names = |session: &Session| layout(&session.servers().borrow()).unwrap();
    let cats = |pairs: &[(&str, &[&str])]| -> Vec<(String, Vec<String>)> {
        pairs.iter().map(|(n, cs)| (n.to_string(), cs.iter().map(|c| c.to_string()).collect())).collect()
    };
    assert_eq!(names(&session).0, ["a", "b", "c"]);

    session.arrange(&server, &c, None, Some(&a)).await.unwrap();
    assert_eq!(names(&session).0, ["c", "a", "b"]);
    session.arrange(&server, &a, None, None).await.unwrap();
    assert_eq!(names(&session).0, ["c", "b", "a"]);

    // Into a category, and between ones already there.
    session.arrange(&server, &b, Some(&x), None).await.unwrap();
    session.arrange(&server, &a, Some(&x), Some(&b)).await.unwrap();
    assert_eq!(names(&session), (vec!["c".to_owned()], cats(&[("X", &["a", "b"]), ("Y", &[])])));
    // Over to another category.
    session.arrange(&server, &b, Some(&y), None).await.unwrap();
    assert_eq!(names(&session).1, cats(&[("X", &["a"]), ("Y", &["b"])]));

    // Categories move among themselves.
    session.arrange(&server, &y, None, Some(&x)).await.unwrap();
    assert_eq!(names(&session), (vec!["c".to_owned()], cats(&[("Y", &["b"]), ("X", &["a"])])));

    // Someone joining later sees the same layout.
    let again = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let want = names(&session);
    wait_for(&again, "the same layout", |list| layout(list).as_ref() == Some(&want)).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn private_channels_and_categories_are_for_people_added() {
    use miscord_core::servers::{Access, ChannelKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "keeper").await;
    let friend = register(&hs, "member").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let guest = start(&hs, &localpart(&friend), &scratch_dir(), true).await;
    let guest_id = friend.user_id().unwrap().to_string();
    let server_id = session.create_server("Clubhouse", None, Access::Invite, false).await.unwrap();
    session.invite_to_server(&server_id, std::slice::from_ref(&guest_id)).await.unwrap();
    wait_for(&guest, "the invite", |list| list.invites.iter().any(|i| i.room_id == server_id)).await;
    guest.accept_invite(&server_id).await.unwrap();

    let lobby = session.create_channel(&server_id, None, "lobby", ChannelKind::Text, false).await.unwrap();
    let secret = session.create_channel(&server_id, None, "secret", ChannelKind::Text, true).await.unwrap();
    let staff = session.create_category(&server_id, "Staff", true).await.unwrap();
    let plans = session.create_channel(&server_id, Some(&staff), "plans", ChannelKind::Text, false).await.unwrap();
    let server = |list: &ServerList| list.servers.iter().find(|s| s.space_id == server_id).cloned();
    let channel = |list: &ServerList, id: &str| server(list).and_then(|s| s.all_channels().find(|c| c.room_id == id).cloned());

    // The owner sees all of it, private where it is; a private category's
    // channels are for its members.
    let mine = server(&session.servers().borrow()).unwrap();
    assert!(!channel(&session.servers().borrow(), &lobby).unwrap().private);
    assert!(channel(&session.servers().borrow(), &secret).unwrap().private);
    assert!(mine.categories.iter().any(|c| c.space_id == staff && c.private && c.channels[0].room_id == plans));
    assert!(session.room_settings(&secret).await.unwrap().private);
    assert!(!session.room_settings(&lobby).await.unwrap().private);
    assert!(owner_room(&session, &secret).latest_encryption_state().await.unwrap().is_encrypted());

    // Everyone else sees only what's open to them.
    wait_for(&guest, "the open channel, without the private ones", |list| {
        server(list).is_some_and(|s| {
            s.all_channels().any(|c| c.room_id == lobby && c.name.is_some())
                && s.all_channels().all(|c| c.room_id != secret && c.room_id != plans)
                && s.categories.iter().all(|c| c.space_id != staff)
        })
    })
    .await;

    // Being added lets them straight in, a category's channels too.
    session.add_members(&secret, std::slice::from_ref(&guest_id)).await.unwrap();
    session.add_members(&staff, std::slice::from_ref(&guest_id)).await.unwrap();
    wait_for(&guest, "the channels they were added to", |list| {
        channel(list, &secret).is_some_and(|c| c.joined && c.private)
            && channel(list, &plans).is_some_and(|c| c.joined)
            && server(list).is_some_and(|s| s.categories.iter().any(|c| c.space_id == staff && c.private))
    })
    .await;
    assert!(guest.servers().borrow().invites.is_empty());

    // Privacy changes either way; a category's channels follow it.
    session.set_private(&server_id, &lobby, true, &[]).await.unwrap();
    assert!(channel(&session.servers().borrow(), &lobby).unwrap().private);
    session.set_private(&server_id, &staff, false, &[]).await.unwrap();
    let now = server(&session.servers().borrow()).unwrap();
    assert!(now.categories.iter().any(|c| c.space_id == staff && !c.private));
    wait_for(&session, "the category's channel to open up", |list| channel(list, &plans).is_some_and(|c| !c.private)).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn servers_keep_the_order_theyre_dragged_into_on_every_device() {
    use miscord_core::servers::Access;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "sorter").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let mut made = Vec::new();
    for name in ["One", "Two", "Three"] {
        made.push(session.create_server(name, None, Access::Invite, false).await.unwrap());
    }
    let order = |list: &ServerList| list.servers.iter().map(|s| s.space_id.clone()).collect::<Vec<_>>();
    wait_for(&session, "all three servers", |list| list.servers.len() == 3).await;
    let start_order = order(&session.servers().borrow());

    // The last to the front, then the new front to the end.
    let (first, last) = (start_order[0].clone(), start_order[2].clone());
    session.move_server(&last, Some(&first)).await.unwrap();
    let want = vec![last.clone(), start_order[0].clone(), start_order[1].clone()];
    assert_eq!(order(&session.servers().borrow()), want);
    session.move_server(&last, None).await.unwrap();
    assert_eq!(order(&session.servers().borrow()), start_order);
    session.move_server(&start_order[1], Some(&first)).await.unwrap();
    let want = vec![start_order[1].clone(), start_order[0].clone(), start_order[2].clone()];
    assert_eq!(order(&session.servers().borrow()), want);

    // Another device signing in sees them the same way.
    let other = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    wait_for(&other, "the same order", |list| order(list) == want).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn inviting_to_a_channel_brings_people_into_its_server_too() {
    use miscord_core::servers::{Access, ChannelKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "host").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let server_id = session.create_server("Arcade", None, Access::Link, false).await.unwrap();
    let lobby = session.create_channel(&server_id, None, "lobby", ChannelKind::Text, false).await.unwrap();
    let games = session.create_category(&server_id, "Games", false).await.unwrap();
    let chess = session.create_channel(&server_id, Some(&games), "chess", ChannelKind::Text, false).await.unwrap();
    let server = |list: &ServerList| list.servers.iter().find(|s| s.space_id == server_id).cloned();
    let joined = |list: &ServerList, id: &str| server(list).is_some_and(|s| s.all_channels().any(|c| c.room_id == id && c.joined));

    // Accepting the channel's invite first: into the server, and the channel.
    let first = register(&hs, "first").await;
    let first_id = first.user_id().unwrap().to_string();
    let a = start(&hs, &localpart(&first), &scratch_dir(), true).await;
    session.invite_to_channel(&server_id, &chess, std::slice::from_ref(&first_id)).await.unwrap();
    wait_for(&a, "both invites", |list| {
        list.invites.iter().any(|i| i.room_id == server_id) && list.invites.iter().any(|i| i.room_id == chess)
    })
    .await;
    a.accept_invite(&chess).await.unwrap();
    wait_for(&a, "the server, with the channel joined", |list| joined(list, &chess)).await;
    wait_for(&a, "no invites left", |list| list.invites.is_empty()).await;
    // Inviting someone already there is nothing to do.
    session.invite_to_channel(&server_id, &chess, std::slice::from_ref(&first_id)).await.unwrap();

    // Accepting the server's first: the channel's follows by itself.
    let second = register(&hs, "second").await;
    let b = start(&hs, &localpart(&second), &scratch_dir(), true).await;
    session.invite_to_channel(&server_id, &lobby, &[second.user_id().unwrap().to_string()]).await.unwrap();
    wait_for(&b, "both invites", |list| {
        list.invites.iter().any(|i| i.room_id == server_id) && list.invites.iter().any(|i| i.room_id == lobby)
    })
    .await;
    b.accept_invite(&server_id).await.unwrap();
    wait_for(&b, "the channel they were invited to", |list| joined(list, &lobby)).await;
    wait_for(&b, "no invites left", |list| list.invites.is_empty()).await;

    // A channel's link is its server's, naming the channel.
    let link = session.channel_invite_link(&server_id, &chess).await.unwrap().unwrap();
    assert!(link.contains(&format!("com.miscord.channel={}", chess.replace('!', "%21").replace(':', "%3A"))));
}

/// A server's events: made with an announcement other apps read as text,
/// answered by members, made by members whose role may manage events and
/// nobody else, and cancelled.
#[tokio::test(flavor = "multi_thread")]
async fn server_events_are_made_answered_and_cancelled() {
    use miscord_core::model::roles::Permissions;
    use miscord_core::server_events::{EventDraft, Going, Place};
    use miscord_core::servers::{Access, ChannelKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "host").await;
    let friend = register(&hs, "guest").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let guest = start(&hs, &localpart(&friend), &scratch_dir(), true).await;
    let guest_id = friend.user_id().unwrap().to_string();
    let server_id = session.create_server("Club", None, Access::Invite, false).await.unwrap();
    let news = session.create_channel(&server_id, None, "news", ChannelKind::Text, false).await.unwrap();
    let voice = session.create_channel(&server_id, None, "Lounge", ChannelKind::Voice, false).await.unwrap();
    session.invite_to_server(&server_id, std::slice::from_ref(&guest_id)).await.unwrap();
    wait_for(&guest, "the invite", |list| list.invites.iter().any(|i| i.room_id == server_id)).await;
    guest.accept_invite(&server_id).await.unwrap();

    let start_ms = miscord_core::model::roles::now_ms() + 86_400_000;
    let draft = EventDraft {
        title: "Game night".into(),
        description: Some("Bring snacks".into()),
        start_ms,
        end_ms: Some(start_ms + 7_200_000),
        place: Some(Place::Channel(voice.clone())),
        cover: None,
        repeat: None,
    };
    let id = session.save_server_event(&server_id, None, &draft, Some(&news)).await.unwrap();
    let (events, can) = session.server_events(&server_id, false).await.unwrap();
    assert!(can);
    assert_eq!(events.len(), 1);
    let event = &events[0];
    assert_eq!((event.id.as_str(), event.title.as_str()), (id.as_str(), "Game night"));
    assert_eq!(event.start_ms / 1000, start_ms / 1000);
    assert_eq!(event.place, Some(Place::Channel(voice.clone())));
    // The announcement, as text for every app, pointing at the event.
    let (room, event_id) = event.announcement.clone().expect("announced");
    assert_eq!(room, news);
    let _ = event_id;
    let timeline = session.timeline(&news, miscord_core::timeline::TimelineKind::ServerChannel, None).await.unwrap();
    wait_for_entries(&timeline, "the announcement", |entries| {
        entries.iter().any(|e| match e {
            miscord_core::timeline::TimelineEntry::Event(e) => matches!(
                &e.content,
                miscord_core::timeline::EntryContent::EventAnnouncement { server_id: s, event, body }
                    if *s == server_id && *event == id && body.starts_with("📅 Game night\n")
            ),
            _ => false,
        })
    })
    .await;

    // A member without the power can't make one, but says they're going.
    let (_, guest_can) = guest.server_events(&server_id, false).await.unwrap();
    assert!(!guest_can);
    assert!(guest.save_server_event(&server_id, None, &draft, None).await.is_err());
    guest.rsvp_server_event(&server_id, &id, Some(Going::Interested), None).await.unwrap();
    guest.rsvp_server_event(&server_id, &id, Some(Going::Going), None).await.unwrap();
    session.rsvp_server_event(&server_id, &id, Some(Going::Interested), None).await.unwrap();
    let rsvps = session.server_event_rsvps(&server_id, &id, None).await.unwrap();
    assert_eq!(rsvps.get(&guest_id), Some(&Going::Going), "their latest word");
    assert_eq!(rsvps.len(), 2);
    guest.rsvp_server_event(&server_id, &id, None, None).await.unwrap();
    assert_eq!(session.server_event_rsvps(&server_id, &id, None).await.unwrap().get(&guest_id), None);

    // A role that may manage events lets them.
    let hosts = session.save_role(&server_id, None, "Hosts", None, Permissions::everyone_default(), true).await.unwrap();
    session.set_role_members(&server_id, &hosts, std::slice::from_ref(&guest_id), true).await.unwrap();
    tokio::time::sleep(Duration::from_secs(2)).await;
    let (_, guest_can) = guest.server_events(&server_id, false).await.unwrap();
    assert!(guest_can, "a host now");
    let theirs = guest
        .save_server_event(&server_id, None, &EventDraft { title: "Movie".into(), start_ms: start_ms + 1000, ..Default::default() }, None)
        .await
        .unwrap();

    // Cancelled, it's gone from the list, but kept among all of them.
    session.cancel_server_event(&server_id, &id).await.unwrap();
    let (events, _) = session.server_events(&server_id, false).await.unwrap();
    assert_eq!(events.iter().map(|e| e.id.as_str()).collect::<Vec<_>>(), [theirs.as_str()]);
    let (all, _) = session.server_events(&server_id, true).await.unwrap();
    assert!(all.iter().any(|e| e.id == id && e.cancelled));

    // A weekly one: its next time moved a day on, and answered for alone.
    use miscord_core::server_events::{Every, Repeat};
    let weekly = EventDraft {
        title: "Raid".into(),
        start_ms,
        end_ms: Some(start_ms + 3_600_000),
        repeat: Some(Repeat::new(Every::Week, 1)),
        ..Default::default()
    };
    let raid = session.save_server_event(&server_id, None, &weekly, None).await.unwrap();
    let day = 86_400_000;
    session.move_server_event_time(&server_id, &raid, start_ms, start_ms + day).await.unwrap();
    let (events, _) = session.server_events(&server_id, false).await.unwrap();
    let moved = events.iter().find(|e| e.id == raid).unwrap();
    assert_eq!(moved.start_ms / 1000, (start_ms + day) / 1000, "on at its new time");
    assert_eq!(moved.repeat.as_ref().unwrap().moved.len(), 1);
    guest.rsvp_server_event(&server_id, &raid, Some(Going::Going), None).await.unwrap();
    guest.rsvp_server_event(&server_id, &raid, None, Some(moved.start_ms)).await.unwrap();
    let then = session.server_event_rsvps(&server_id, &raid, Some(moved.start_ms)).await.unwrap();
    assert_eq!(then.get(&guest_id), None, "not that time");
    let later = session.server_event_rsvps(&server_id, &raid, Some(start_ms + 7 * day)).await.unwrap();
    assert_eq!(later.get(&guest_id), Some(&Going::Going), "the rest");
    // Moved back, the override goes.
    session.move_server_event_time(&server_id, &raid, moved.start_ms, start_ms).await.unwrap();
    let (events, _) = session.server_events(&server_id, false).await.unwrap();
    let back = events.iter().find(|e| e.id == raid).unwrap();
    assert_eq!(back.start_ms / 1000, start_ms / 1000);
    assert!(back.repeat.as_ref().unwrap().moved.is_empty());
}

/// In rooms from before version 12 a creator's power is what the power
/// levels give them, like anyone's: saving roles keeps it, rather than
/// taking the creator out as version 12 rooms want, which left the owner
/// of an older server with nothing.
#[tokio::test(flavor = "multi_thread")]
async fn saving_roles_keeps_an_older_servers_owner_in_charge() {
    use miscord_core::model::roles::Permissions;
    use matrix_sdk::ruma::RoomVersionId;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "oldowner").await;
    let mut request = CreateRoom::new();
    request.name = Some("Old Guild".into());
    request.room_version = Some(RoomVersionId::V10);
    let mut content = CreationContent::new();
    content.room_type = Some(RoomType::Space);
    request.creation_content = Some(Raw::new(&content).unwrap());
    let server = owner.create_room(request).await.unwrap().room_id().to_string();

    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    wait_for(&session, "the server", |list| list.servers.iter().any(|s| s.space_id == server)).await;
    let (_, can) = session.server_roles(&server).await.unwrap();
    assert!(can, "the owner may change roles to begin with");
    session.save_role(&server, None, "Megahead", None, Permissions::everyone_default(), false).await.unwrap();
    tokio::time::sleep(Duration::from_secs(2)).await;
    let (_, can) = session.server_roles(&server).await.unwrap();
    assert!(can, "and still may, after saving a role");
    owner.sync_once(Default::default()).await.unwrap();
    let levels = owner.get_room(server.as_str().try_into().unwrap()).unwrap().power_levels().await.unwrap();
    assert_eq!(levels.users.get(owner.user_id().unwrap()).map(|l| i64::from(*l)), Some(100));
}

#[tokio::test(flavor = "multi_thread")]
async fn roles_open_private_channels_and_give_power() {
    use miscord_core::model::roles::Permissions;
    use miscord_core::servers::{Access, ChannelKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "chief").await;
    let friend = register(&hs, "helper").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let guest = start(&hs, &localpart(&friend), &scratch_dir(), true).await;
    let guest_id = friend.user_id().unwrap().to_string();
    let server_id = session.create_server("Guild", None, Access::Invite, false).await.unwrap();
    session.invite_to_server(&server_id, std::slice::from_ref(&guest_id)).await.unwrap();
    wait_for(&guest, "the invite", |list| list.invites.iter().any(|i| i.room_id == server_id)).await;
    guest.accept_invite(&server_id).await.unwrap();

    let general = session.create_channel(&server_id, None, "general", ChannelKind::Text, false).await.unwrap();
    let mods_only = session.create_channel(&server_id, None, "mod-chat", ChannelKind::Text, true).await.unwrap();
    let staff = session.create_category(&server_id, "Staff", true).await.unwrap();
    let desk = session.create_channel(&server_id, Some(&staff), "desk", ChannelKind::Text, false).await.unwrap();

    let perms = Permissions::everyone_default() | Permissions::KICK | Permissions::MANAGE_MESSAGES;
    let role = session.save_role(&server_id, None, "Moderator", Some("#E67E22"), perms, false).await.unwrap();
    let vip = session.save_role(&server_id, None, "VIP", None, Permissions::everyone_default(), false).await.unwrap();
    session.set_private(&server_id, &mods_only, true, std::slice::from_ref(&role)).await.unwrap();
    session.set_private(&server_id, &staff, true, std::slice::from_ref(&role)).await.unwrap();
    assert_eq!(session.room_settings(&mods_only).await.unwrap().roles, std::slice::from_ref(&role));
    assert!(session.save_role(&server_id, None, "Bad", Some("orange"), perms, false).await.is_err());

    // Newest role at the bottom; most senior first once reordered.
    let (config, can) = session.server_roles(&server_id).await.unwrap();
    assert!(can);
    assert_eq!(config.senior_first().iter().map(|r| r.id.as_str()).collect::<Vec<_>>(), [&role, &vip]);
    session.reorder_roles(&server_id, &[vip.clone(), role.clone()]).await.unwrap();
    let (config, _) = session.server_roles(&server_id).await.unwrap();
    assert_eq!(config.senior_first()[0].id, vip);
    assert_eq!(config.role(&role).unwrap().color.as_deref(), Some("#e67e22"));

    // The role room is nobody's to see: not a channel, not a room on Home.
    let list = session.servers().borrow().clone();
    assert!(list.orphans.iter().all(|r| r.room_id != role));

    // Giving the role lets them into what it opens, with its power.
    session.set_role_members(&server_id, &role, std::slice::from_ref(&guest_id), true).await.unwrap();
    let server = |list: &ServerList| list.servers.iter().find(|s| s.space_id == server_id).cloned();
    let joined = |list: &ServerList, id: &str| server(list).is_some_and(|s| s.all_channels().any(|c| c.room_id == id && c.joined));
    wait_for(&guest, "the role's channels", |list| {
        joined(list, &mods_only) && joined(list, &desk) && list.invites.is_empty() && list.orphans.is_empty()
    })
    .await;
    let level = |room: &str| {
        let room = owner_room(&session, room);
        let user = friend.user_id().unwrap().to_owned();
        async move { room.get_member(&user).await.unwrap().map(|m| m.power_level()) }
    };
    for room in [&server_id, &mods_only] {
        let mut tries = 0;
        while level(room).await != Some(matrix_sdk::ruma::events::room::power_levels::UserPowerLevel::Int(10u32.into())) {
            tries += 1;
            assert!(tries < 50, "no power from the role in {room}");
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
    }
    let groups = session.member_groups(&mods_only, Some(&server_id)).await.unwrap();
    let mods = groups.iter().find(|g| g.name == "Moderator").expect("a Moderator group");
    assert_eq!((mods.color.as_deref(), mods.members[0].user_id.as_str()), (Some("#e67e22"), guest_id.as_str()));

    // Taking it away takes them out of what only it opened.
    session.set_role_members(&server_id, &role, std::slice::from_ref(&guest_id), false).await.unwrap();
    wait_for(&guest, "the role's channels to go", |list| !joined(list, &mods_only) && !joined(list, &desk)).await;
    assert!(server(&guest.servers().borrow()).unwrap().all_channels().any(|c| c.room_id == general));

    // A deleted role no longer opens anything.
    session.delete_role(&server_id, &role).await.unwrap();
    let (config, _) = session.server_roles(&server_id).await.unwrap();
    assert!(config.role(&role).is_none());
    assert!(session.room_settings(&mods_only).await.unwrap().roles.is_empty());
    assert!(session.room_settings(&mods_only).await.unwrap().private);
}

/// Roles members pick for themselves: once the owner makes one pickable, a
/// member picks it, which opens its channel straight away, and the owner's
/// Miscord gives them the role; dropping it takes it back.
#[tokio::test(flavor = "multi_thread")]
async fn members_pick_roles_for_themselves() {
    use miscord_core::model::roles::Permissions;
    use miscord_core::servers::{Access, ChannelKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "picker_owner").await;
    let friend = register(&hs, "picker").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let member = start(&hs, &localpart(&friend), &scratch_dir(), true).await;
    let member_id = friend.user_id().unwrap().to_string();
    let server_id = session.create_server("Pickers", None, Access::Invite, false).await.unwrap();
    session.invite_to_server(&server_id, std::slice::from_ref(&member_id)).await.unwrap();
    wait_for(&member, "the invite", |list| list.invites.iter().any(|i| i.room_id == server_id)).await;
    member.accept_invite(&server_id).await.unwrap();

    let gamers = session.save_role(&server_id, None, "Gamers", Some("#5865F2"), Permissions::everyone_default(), false).await.unwrap();
    let lounge = session.create_channel(&server_id, None, "game-lounge", ChannelKind::Text, true).await.unwrap();
    session.set_private(&server_id, &lounge, true, std::slice::from_ref(&gamers)).await.unwrap();

    // Not pickable yet.
    assert!(member.pickable_roles(&server_id).await.unwrap().is_empty());
    assert!(member.pick_role(&server_id, &gamers, true).await.is_err());

    session.set_role_pickable(&server_id, &gamers, true).await.unwrap();
    let pickable = member.pickable_roles(&server_id).await.unwrap();
    assert_eq!(pickable.iter().map(|(r, picked)| (r.name.as_str(), *picked)).collect::<Vec<_>>(), [("Gamers", false)]);

    // Picking it opens its channel at once.
    member.pick_role(&server_id, &gamers, true).await.unwrap();
    let server = |list: &ServerList| list.servers.iter().find(|s| s.space_id == server_id).cloned();
    let joined = |list: &ServerList, id: &str| server(list).is_some_and(|s| s.all_channels().any(|c| c.room_id == id && c.joined));
    wait_for(&member, "the picked role's channel", |list| joined(list, &lounge)).await;
    assert!(member.pickable_roles(&server_id).await.unwrap()[0].1);

    // The owner's Miscord gives the role, and leaves the room as it is.
    assert_eq!(session.apply_picked_roles().await.unwrap(), 1);
    let (config, _) = session.server_roles(&server_id).await.unwrap();
    assert!(config.has_role(&member_id, &gamers));
    assert_eq!(session.apply_picked_roles().await.unwrap(), 0);
    let in_room = miscord_core::roles::role_room_members(session.client(), &matrix_sdk::ruma::OwnedRoomId::try_from(gamers.as_str()).unwrap()).await.unwrap();
    assert!(in_room.contains(&member_id), "{in_room:?}");

    // Dropping it takes the role back, and what only it opened.
    member.pick_role(&server_id, &gamers, false).await.unwrap();
    assert_eq!(session.apply_picked_roles().await.unwrap(), 1);
    let (config, _) = session.server_roles(&server_id).await.unwrap();
    assert!(!config.has_role(&member_id, &gamers));
    wait_for(&member, "the dropped role's channel to go", |list| !joined(list, &lounge)).await;

    // No longer pickable: its room closes, and nobody can pick it.
    session.set_role_pickable(&server_id, &gamers, false).await.unwrap();
    assert!(member.pick_role(&server_id, &gamers, true).await.is_err());
}

#[tokio::test(flavor = "multi_thread")]
async fn new_admins_get_role_rooms_and_former_ones_lose_them() {
    use matrix_sdk::ruma::events::room::member::MembershipState;
    use miscord_core::model::roles::Permissions;
    use miscord_core::servers::Access;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "boss").await;
    let deputy = register(&hs, "deputy").await;
    let member = register(&hs, "member").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let second = start(&hs, &localpart(&deputy), &scratch_dir(), true).await;
    let third = start(&hs, &localpart(&member), &scratch_dir(), true).await;
    let deputy_id = deputy.user_id().unwrap().to_owned();
    let member_id = member.user_id().unwrap().to_string();
    let server_id = session.create_server("Keep", None, Access::Invite, false).await.unwrap();
    session.invite_to_server(&server_id, &[deputy_id.to_string(), member_id.clone()]).await.unwrap();
    for guest in [&second, &third] {
        wait_for(guest, "the invite", |list| list.invites.iter().any(|i| i.room_id == server_id)).await;
        guest.accept_invite(&server_id).await.unwrap();
    }
    let role = session.save_role(&server_id, None, "Helper", None, Permissions::everyone_default(), false).await.unwrap();
    let role_room = owner_room(&session, &role);
    let membership = |user: OwnedUserId| {
        let room = role_room.clone();
        async move {
            room.sync_members().await.ok();
            room.get_member(&user).await.ok().flatten().map(|m| m.membership().clone())
        }
    };
    assert_eq!(membership(deputy_id.clone()).await, None);

    // Made an admin in another client: our Miscord gives them the role room,
    // theirs takes it, and they can hand the role out.
    let server = owner_room(&session, &server_id);
    use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request as GetState;
    let request = GetState::new(server.room_id().to_owned(), "m.room.power_levels".into(), String::new());
    let mut levels: serde_json::Value =
        serde_json::from_str(session.client().send(request).await.unwrap().event_or_content.get()).unwrap();
    levels["users"][deputy_id.as_str()] = 100.into();
    server.send_state_event_raw("m.room.power_levels", "", levels.clone()).await.unwrap();
    let mut tries = 0;
    while membership(deputy_id.clone()).await != Some(MembershipState::Join) {
        tries += 1;
        assert!(tries < 100, "the new admin never got the role room");
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
    second.set_role_members(&server_id, &role, std::slice::from_ref(&member_id), true).await.unwrap();
    let mut tries = 0;
    while membership(member.user_id().unwrap().to_owned()).await != Some(MembershipState::Join) {
        tries += 1;
        assert!(tries < 100, "the new admin couldn't give the role");
        tokio::time::sleep(Duration::from_millis(100)).await;
    }

    // No longer an admin, and without the role: out of its room.
    levels["users"].as_object_mut().unwrap().remove(deputy_id.as_str());
    server.send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    let mut tries = 0;
    while membership(deputy_id.clone()).await == Some(MembershipState::Join) {
        tries += 1;
        assert!(tries < 100, "the former admin kept the role room");
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
    assert_eq!(membership(member.user_id().unwrap().to_owned()).await, Some(MembershipState::Join));
}

/// A server's welcome channel and default notifications reach newcomers;
/// it's handed on, and its new owner deletes it, taking everyone out.
#[tokio::test(flavor = "multi_thread")]
async fn servers_are_welcomed_into_handed_on_and_deleted() {
    use miscord_core::servers::{Access, ChannelKind};
    use miscord_model::spaces::NotifyLevel;
    let hs = homeserver_or_skip!();
    let founder = register(&hs, "founder").await;
    let heir = register(&hs, "heir").await;
    let session = start(&hs, &localpart(&founder), &scratch_dir(), true).await;
    let second = start(&hs, &localpart(&heir), &scratch_dir(), true).await;
    let server = |list: &ServerList, id: &str| list.servers.iter().find(|s| s.space_id == id).cloned();
    let server_id = session.create_server("Heirloom", None, Access::Link, true).await.unwrap();
    let welcome = session.create_channel(&server_id, None, "welcome", ChannelKind::Text, false).await.unwrap();
    session.set_welcome_channel(&server_id, Some(&welcome)).await.unwrap();
    session.set_server_default_notify(&server_id, Some(NotifyLevel::Mentions)).await.unwrap();
    assert!(session.set_server_default_notify(&server_id, Some(NotifyLevel::Mute)).await.is_err());
    let settings = session.room_settings(&server_id).await.unwrap();
    assert_eq!(settings.welcome_channel.as_deref(), Some(welcome.as_str()));
    assert_eq!(settings.default_notify, Some(NotifyLevel::Mentions));
    assert!(settings.owner);

    // Joining lands in the welcome channel, which isn't suggested, and the
    // server's channels notify for mentions only.
    let link = session.server_invite_link(&server_id).await.unwrap().unwrap();
    second.join_server(&link, &[]).await.unwrap();
    wait_for(&second, "the welcome channel, for mentions", |list| {
        server(list, &server_id).is_some_and(|s| {
            s.welcome_channel.as_deref() == Some(welcome.as_str())
                && s.all_channels().any(|c| c.room_id == welcome && c.joined && c.notify == NotifyLevel::Mentions)
        })
    })
    .await;
    // The founder's welcome channel shows the heir joining; an ordinary
    // channel wouldn't.
    use miscord_core::timeline::{EntryContent, TimelineEntry, TimelineKind};
    let heir_user = heir.user_id().unwrap().to_string();
    let joined = |entries: &[TimelineEntry]| {
        entries.iter().any(|e| matches!(e, TimelineEntry::Event(e) if e.sender == heir_user && e.content == EntryContent::Joined))
    };
    let feed = session.timeline(&welcome, TimelineKind::WelcomeChannel, None).await.unwrap();
    wait_for_entries(&feed, "the heir's join", joined).await;
    let plain = session.timeline(&welcome, TimelineKind::ServerChannel, None).await.unwrap();
    let (entries, _) = plain.subscribe().await;
    assert!(!joined(&entries), "an ordinary channel leaves joins out");

    let heir_settings = second.room_settings(&server_id).await.unwrap();
    assert!(!heir_settings.owner);
    assert!(second.delete_server(&server_id).await.is_err());

    // Handed on: the heir owns it everywhere and the founder steps down,
    // unless Matrix keeps creators above everyone.
    let heir_id = heir.user_id().unwrap().to_string();
    let step_down = !settings.creator;
    session.hand_over_server(&server_id, &heir_id, step_down).await.unwrap();
    let mut tries = 0;
    while !second.room_settings(&server_id).await.unwrap().owner
        || !second.room_settings(&welcome).await.unwrap().owner
    {
        tries += 1;
        assert!(tries < 100, "the heir never became an owner");
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
    assert_eq!(session.room_settings(&server_id).await.unwrap().owner, !step_down);

    // The heir deletes it: the founder, outranked once stepped down, is
    // taken out of the server and its channels.
    if step_down {
        second.delete_server(&server_id).await.unwrap();
        wait_for(&session, "the server to go", |list| server(list, &server_id).is_none()).await;
        let mut tries = 0;
        while session.client().joined_rooms().iter().any(|r| r.room_id().as_str() == welcome) {
            tries += 1;
            assert!(tries < 100, "the founder kept a channel of the deleted server");
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
        wait_for(&second, "the server to go for the heir", |list| server(list, &server_id).is_none()).await;
    }
}

fn owner_room(session: &Session, id: &str) -> matrix_sdk::Room {
    session.client().get_room(<&matrix_sdk::ruma::RoomId>::try_from(id).unwrap()).unwrap()
}

#[tokio::test(flavor = "multi_thread")]
async fn server_and_channel_settings_change() {
    use miscord_core::servers::{Access, ChannelKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "admin").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let server = session.create_server("Draft", None, Access::Invite, false).await.unwrap();
    let channel = session.create_channel(&server, None, "chat", ChannelKind::Text, false).await.unwrap();

    let before = session.room_settings(&server).await.unwrap();
    assert_eq!((before.name.as_deref(), before.open), (Some("Draft"), false));
    assert!(before.can_rename && before.can_change_topic && before.can_change_avatar && before.can_change_access);
    assert!(session.room_settings(&channel).await.unwrap().encrypted);

    session.rename_room(&server, "Final").await.unwrap();
    session.set_topic(&server, " All about finals ").await.unwrap();
    // A 1×1 PNG.
    let png = vec![
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, 0x00, 0x00,
        0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
        0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, 0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D,
        0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
    ];
    session.set_room_icon(&server, Some((png.clone(), "icon.png".to_owned()))).await.unwrap();
    session.set_server_access(&server, Access::Link).await.unwrap();
    session.set_server_banner(&server, Some((png.clone(), "banner.png".to_owned()))).await.unwrap();
    session.set_server_accent(&server, Some("#FF00AA")).await.unwrap();
    assert!(session.set_server_accent(&server, Some("pink")).await.is_err());
    session.rename_room(&channel, "lounge").await.unwrap();
    session.set_topic(&channel, "Sit down").await.unwrap();
    wait_for(&session, "the new name, icon and channel name", |list| {
        list.servers.iter().any(|s| {
            s.space_id == server
                && s.name.as_deref() == Some("Final")
                && s.avatar_url.is_some()
                && s.banner_url.is_some()
                && s.accent_color.as_deref() == Some("#ff00aa")
                && s.channels.iter().any(|c| c.name.as_deref() == Some("lounge") && c.topic.as_deref() == Some("Sit down"))
        })
    })
    .await;
    let after = settled(&session, &server, |s| s.open).await;
    assert!(after.can_change_look && after.banner_url.is_some());
    // In MSC4221's event, where other clients look for a room banner.
    let space = <&matrix_sdk::ruma::RoomId>::try_from(server.as_str()).unwrap();
    let banner = state_content(&owner, space, "page.codeberg.everypizza.room.banner").await;
    assert_eq!(banner["url"].as_str(), after.banner_url.as_deref());
    assert_eq!(banner["info"]["mimetype"], "image/png");
    // Clearing the banner keeps the accent colour.
    session.set_server_banner(&server, None).await.unwrap();
    let after = settled(&session, &server, |s| s.banner_url.is_none()).await;
    assert_eq!(after.accent_color.as_deref(), Some("#ff00aa"));
    assert_eq!(after.topic.as_deref(), Some("All about finals"));
    assert!(session.server_invite_link(&server).await.unwrap().is_some());

    session.set_room_icon(&server, None).await.unwrap();
    session.set_server_access(&server, Access::Invite).await.unwrap();
    wait_for(&session, "the icon to go", |list| list.servers.iter().any(|s| s.space_id == server && s.avatar_url.is_none()))
        .await;
    settled(&session, &server, |s| !s.open).await;
}

/// A state event's content, straight from the homeserver.
async fn state_content(client: &matrix_sdk::Client, room: &matrix_sdk::ruma::RoomId, event_type: &str) -> serde_json::Value {
    use matrix_sdk::ruma::api::client::state::get_state_event_for_key;
    let request = get_state_event_for_key::v3::Request::new(room.to_owned(), event_type.into(), String::new());
    serde_json::from_str(client.send(request).await.unwrap().event_or_content.get()).unwrap()
}

/// A banner older Miscords kept in `com.miscord.server` still shows, and
/// moves to MSC4221's event when the banner changes, keeping the accent.
#[tokio::test(flavor = "multi_thread")]
async fn older_server_banners_still_show_and_move() {
    use miscord_core::servers::Access;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "oldlook").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let server = session.create_server("Old Look", None, Access::Invite, false).await.unwrap();
    owner_room(&session, &server)
        .send_state_event_raw(
            "com.miscord.server",
            "",
            serde_json::json!({ "banner": "mxc://example.org/old", "accent_color": "#abcdef" }),
        )
        .await
        .unwrap();
    let before = settled(&session, &server, |s| s.banner_url.is_some()).await;
    assert_eq!(before.banner_url.as_deref(), Some("mxc://example.org/old"));

    session.set_server_banner(&server, None).await.unwrap();
    let after = settled(&session, &server, |s| s.banner_url.is_none()).await;
    assert_eq!(after.accent_color.as_deref(), Some("#abcdef"));
    let space = <&matrix_sdk::ruma::RoomId>::try_from(server.as_str()).unwrap();
    let ours = state_content(&owner, space, "com.miscord.server").await;
    assert!(ours.get("banner").is_none(), "the old banner should be gone: {ours}");
}

/// A room's settings once sync has brought back what we changed.
async fn settled(
    session: &Session,
    room_id: &str,
    done: impl Fn(&miscord_core::servers::RoomSettings) -> bool,
) -> miscord_core::servers::RoomSettings {
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let settings = session.room_settings(room_id).await.unwrap();
        if done(&settings) {
            return settings;
        }
        assert!(tokio::time::Instant::now() < deadline, "settings never settled: {settings:?}");
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn listed_servers_can_be_discovered_and_joined() {
    use miscord_core::servers::Access;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "lister").await;
    let friend = register(&hs, "browser").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let guest = start(&hs, &localpart(&friend), &scratch_dir(), true).await;
    let name = unique("Plaza");
    let server = session.create_server(&name, None, Access::Link, true).await.unwrap();
    assert!(!session.room_settings(&server).await.unwrap().listed);

    session.set_server_listed(&server, true).await.unwrap();
    assert!(session.room_settings(&server).await.unwrap().listed);
    let page = guest.discover(None, Some(&name), None).await.unwrap();
    let found = page.servers.iter().find(|s| s.room_id == server).expect("the listed server");
    assert_eq!(found.name.as_deref(), Some(name.as_str()));
    assert!(!found.knock && found.via.is_some());
    // Rooms that aren't spaces stay out of it.
    assert!(page.servers.iter().all(|s| s.room_id == server));

    assert_eq!(guest.join_server(&found.room_id, &[found.via.clone().unwrap()]).await.unwrap(), server);
    wait_for(&guest, "the server's channels", |list| {
        list.servers.iter().any(|s| s.space_id == server && s.all_channels().filter(|c| c.joined).count() == 2)
    })
    .await;

    // A look set later reaches members on sliding sync too.
    session.set_server_accent(&server, Some("#123456")).await.unwrap();
    wait_for(&guest, "the accent colour", |list| {
        list.servers.iter().any(|s| s.space_id == server && s.accent_color.as_deref() == Some("#123456"))
    })
    .await;

    session.set_server_listed(&server, false).await.unwrap();
    let page = guest.discover(None, Some(&name), None).await.unwrap();
    assert!(page.servers.iter().all(|s| s.room_id != server));
}

#[tokio::test(flavor = "multi_thread")]
async fn moving_a_channel_leaves_nothing_in_it() {
    use miscord_core::servers::{Access, ChannelKind};
    use miscord_core::timeline::{EntryContent, TimelineEntry, TimelineKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "mover").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let server_id = session.create_server("Move", None, Access::Invite, false).await.unwrap();
    let channel = session.create_channel(&server_id, None, "main", ChannelKind::Text, false).await.unwrap();
    let category = session.create_category(&server_id, "Development", false).await.unwrap();
    let timeline = session.timeline(&channel, TimelineKind::ServerChannel, None).await.unwrap();
    wait_for_entries(&timeline, "the channel's history", |e| texts_or_notices(e).iter().any(|t| t.ends_with("main"))).await;
    session.arrange(&server_id, &channel, Some(&category), None).await.unwrap();
    wait_for(&session, "the move", |list| {
        list.servers.iter().any(|s| s.categories.iter().any(|c| c.space_id == category && c.channels.iter().any(|ch| ch.room_id == channel)))
    })
    .await;
    // The cleared old parent and the new one show nothing, unreadable or not.
    tokio::time::sleep(Duration::from_secs(2)).await;
    let entries = timeline.subscribe().await.0;
    assert!(texts_or_notices(&entries).last().unwrap().ends_with("changed the name to main"), "{entries:#?}");
    assert!(!entries.iter().any(|e| matches!(e, TimelineEntry::Event(e) if matches!(e.content, EntryContent::Unsupported { .. }))));
}

fn texts_or_notices(entries: &[miscord_core::timeline::TimelineEntry]) -> Vec<&str> {
    use miscord_core::timeline::{EntryContent, TimelineEntry};
    entries
        .iter()
        .filter_map(|e| match e {
            TimelineEntry::Event(e) => match &e.content {
                EntryContent::Notice { text, .. } => Some(text.as_str()),
                _ => None,
            },
            _ => None,
        })
        .collect()
}

/// A name colour for one server lands in our membership of it and its
/// channels, where MSC4522 puts per-room colours, shows in their member
/// lists, and outlives a change of display name.
#[tokio::test(flavor = "multi_thread")]
async fn server_name_colours_stay_in_their_server() {
    use miscord_core::profiles::{NameColor, ProfileEdit};
    use miscord_core::servers::{Access, ChannelKind};

    let hs = homeserver_or_skip!();
    let me = register(&hs, "tinted").await;
    let session = start(&hs, &localpart(&me), &scratch_dir(), true).await;
    let server = session.create_server("Tints", None, Access::Invite, false).await.unwrap();
    let channel = session.create_channel(&server, None, "chat", ChannelKind::Text, false).await.unwrap();
    wait_for(&session, "the channel", |list| {
        list.servers.iter().any(|s| s.space_id == server && s.all_channels().any(|c| c.room_id == channel && c.joined))
    })
    .await;

    let gold = NameColor { on_dark: Some("#FD6".into()), on_light: None };
    session.set_server_name_color(&server, Some(gold)).await.unwrap();
    assert!(session.set_server_name_color(&server, Some(NameColor { on_dark: Some("gold".into()), on_light: None })).await.is_err());

    let mine = |groups: Vec<miscord_model::members::MemberGroup>| {
        groups.into_iter().flat_map(|g| g.members).find(|m| m.user_id == me.user_id().unwrap().as_str()).and_then(|m| m.name_color)
    };
    let want = Some(NameColor { on_dark: Some("#ffdd66".into()), on_light: None });
    let mut shown = None;
    for _ in 0..50 {
        shown = mine(session.member_groups(&channel, Some(&server)).await.unwrap());
        if shown == want {
            break;
        }
        tokio::time::sleep(std::time::Duration::from_millis(200)).await;
    }
    assert_eq!(shown, want, "the channel's member list shows it");
    assert_eq!(session.server_name_color(&server).await.unwrap(), want);

    // The homeserver rewrites our memberships without it when our name
    // changes; Miscord puts it back.
    session.edit_profile(ProfileEdit::DisplayName(Some("Renamed".into()))).await.unwrap();
    let room = <&matrix_sdk::ruma::RoomId>::try_from(channel.as_str()).unwrap();
    let membership = || async {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key;
        let key = me.user_id().unwrap().to_string();
        let request = get_state_event_for_key::v3::Request::new(room.to_owned(), "m.room.member".into(), key);
        serde_json::from_str::<serde_json::Value>(me.send(request).await.unwrap().event_or_content.get()).unwrap()
    };
    let mut member = membership().await;
    for _ in 0..50 {
        if member.get("displayname") == Some(&serde_json::json!("Renamed")) && member.get("eu.she-a.color").is_some() {
            break;
        }
        tokio::time::sleep(std::time::Duration::from_millis(200)).await;
        member = membership().await;
    }
    assert_eq!(member.get("displayname"), Some(&serde_json::json!("Renamed")));
    assert_eq!(member.get("eu.she-a.color"), Some(&serde_json::json!({ "on_dark": "#ffdd66" })), "{member}");

    session.set_server_name_color(&server, None).await.unwrap();
    for _ in 0..50 {
        shown = mine(session.member_groups(&channel, Some(&server)).await.unwrap());
        if shown.is_none() {
            break;
        }
        tokio::time::sleep(std::time::Duration::from_millis(200)).await;
    }
    assert_eq!(shown, None, "cleared");
}

/// A server profile's nickname and avatar land in our memberships of the
/// server and its channels, its bio and banner beside them; they show in
/// the member list and on our card there, outlive a change of display
/// name, and go back to the profile's when cleared.
#[tokio::test(flavor = "multi_thread")]
async fn server_profiles_stay_in_their_server() {
    use miscord_core::profiles::{ProfileEdit, ServerProfile};
    use miscord_core::servers::{Access, ChannelKind};

    let hs = homeserver_or_skip!();
    let me = register(&hs, "nicked").await;
    let session = start(&hs, &localpart(&me), &scratch_dir(), true).await;
    let my_id = me.user_id().unwrap().to_string();
    session.edit_profile(ProfileEdit::DisplayName(Some("Plain".into()))).await.unwrap();
    let server = session.create_server("Nicks", None, Access::Invite, false).await.unwrap();
    let channel = session.create_channel(&server, None, "chat", ChannelKind::Text, false).await.unwrap();
    wait_for(&session, "the channel", |list| {
        list.servers.iter().any(|s| s.space_id == server && s.all_channels().any(|c| c.room_id == channel && c.joined))
    })
    .await;

    let not_a_picture = ServerProfile { avatar_url: Some("https://example.org/a.png".into()), ..Default::default() };
    assert!(session.set_server_profile(&server, not_a_picture).await.is_err());
    const PNG: &[u8] = include_bytes!("../../../../app/test/fixtures/landscape.png");
    let banner = session.upload_picture(PNG.to_vec(), "banner.png").await.unwrap();
    let profile = ServerProfile {
        name: Some(" Captain ".into()),
        bio: Some("Here for the raids".into()),
        banner_url: Some(banner.clone()),
        label: Some("  Raid leader ".into()),
        ..Default::default()
    };
    session.set_server_profile(&server, profile).await.unwrap();
    let saved = session.server_profile(&server).await;
    assert_eq!((saved.name.as_deref(), saved.banner_url.as_deref()), (Some("Captain"), Some(banner.as_str())));

    let my_name = |groups: Vec<miscord_model::members::MemberGroup>| {
        groups.into_iter().flat_map(|g| g.members).find(|m| m.user_id == my_id).map(|m| m.name)
    };
    let mut shown = None;
    for _ in 0..50 {
        shown = my_name(session.member_groups(&channel, Some(&server)).await.unwrap());
        if shown.as_deref() == Some("Captain") {
            break;
        }
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
    assert_eq!(shown.as_deref(), Some("Captain"), "the channel's member list shows the nickname");
    let label = session
        .member_groups(&channel, Some(&server))
        .await
        .unwrap()
        .into_iter()
        .flat_map(|g| g.members)
        .find(|m| m.user_id == my_id)
        .and_then(|m| m.label);
    assert_eq!(label.as_deref(), Some("Raid leader"), "and the label, tidied");
    assert_eq!(session.server_profile(&server).await.label.as_deref(), Some("Raid leader"));
    let mut card = session.user_card_in(&my_id, &server).await.unwrap();
    for _ in 0..50 {
        if card.bio.as_deref() == Some("Here for the raids") {
            break;
        }
        tokio::time::sleep(Duration::from_millis(200)).await;
        card = session.user_card_in(&my_id, &server).await.unwrap();
    }
    assert_eq!((card.bio.as_deref(), card.banner_url.as_deref()), (Some("Here for the raids"), Some(banner.as_str())));
    assert_eq!(card.display_name.as_deref(), Some("Plain"), "the card keeps the profile's own name");
    assert_eq!(session.user_card(&my_id).await.unwrap().bio, None, "outside the server, the profile's bio");
    assert_eq!(card.label.as_deref(), Some("Raid leader"), "the card shows the server's label");
    assert_eq!(session.user_card(&my_id).await.unwrap().label, None, "and none outside it");

    // A channel made, and so joined, afterwards gets the nickname too.
    let later = session.create_channel(&server, None, "later", ChannelKind::Text, false).await.unwrap();
    let later_room = <&matrix_sdk::ruma::RoomId>::try_from(later.as_str()).unwrap();
    let membership_in = |room: &matrix_sdk::ruma::RoomId| {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key;
        let request = get_state_event_for_key::v3::Request::new(room.to_owned(), "m.room.member".into(), my_id.clone());
        let me = me.clone();
        async move { serde_json::from_str::<serde_json::Value>(me.send(request).await.unwrap().event_or_content.get()).unwrap() }
    };
    let mut member = membership_in(later_room).await;
    for _ in 0..75 {
        if member["displayname"] == "Captain" {
            break;
        }
        tokio::time::sleep(Duration::from_millis(200)).await;
        member = membership_in(later_room).await;
    }
    assert_eq!(member["displayname"], "Captain", "a channel joined later: {member}");

    // The homeserver rewrites our memberships with our new name; Miscord
    // puts the nickname back.
    session.edit_profile(ProfileEdit::DisplayName(Some("Renamed".into()))).await.unwrap();
    let room = <&matrix_sdk::ruma::RoomId>::try_from(channel.as_str()).unwrap();
    let membership = || async {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key;
        let request = get_state_event_for_key::v3::Request::new(room.to_owned(), "m.room.member".into(), my_id.clone());
        serde_json::from_str::<serde_json::Value>(me.send(request).await.unwrap().event_or_content.get()).unwrap()
    };
    // Wait for the rename to reach the room, then for Miscord to undo it.
    tokio::time::sleep(Duration::from_secs(4)).await;
    let mut member = membership().await;
    for _ in 0..50 {
        if member["displayname"] == "Captain" {
            break;
        }
        tokio::time::sleep(Duration::from_millis(200)).await;
        member = membership().await;
    }
    assert_eq!(member["displayname"], "Captain", "{member}");
    assert_eq!(member["com.miscord.server_profile"]["bio"], "Here for the raids", "{member}");

    // Cleared, it's the profile's name again.
    session.set_server_profile(&server, ServerProfile::default()).await.unwrap();
    let member = membership().await;
    assert_eq!(member["displayname"], "Renamed", "{member}");
    assert!(member.get("com.miscord.server_profile").is_none(), "{member}");
    assert!(session.server_profile(&server).await.is_empty());
}

/// A server's tag, worn by its members: people in the server see the tag
/// as the server has it now, and everyone else the copy in the profile.
#[tokio::test(flavor = "multi_thread")]
async fn server_tags_are_worn_and_kept_honest() {
    use miscord_core::servers::{Access, ServerTag};

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "tagowner").await;
    let friend = register(&hs, "tagwearer").await;
    let stranger = register(&hs, "tagstranger").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let guest = start(&hs, &localpart(&friend), &scratch_dir(), true).await;
    let outsider = Session::login(&scratch_dir(), &hs, &localpart(&stranger), PASSWORD, None).await.unwrap().0;
    let guest_id = friend.user_id().unwrap().to_string();
    let owner_id = owner.user_id().unwrap().to_string();
    let server_id = session.create_server("Tagged", None, Access::Invite, false).await.unwrap();

    // No tag yet, so there's nothing to wear.
    assert!(session.wear_server_tag(Some(&server_id)).await.is_err());
    let too_long = ServerTag { text: "TAGGED".into(), badge: None, colors: vec![] };
    assert!(session.set_server_tag(&server_id, Some(too_long)).await.is_err());

    let tag = ServerTag { text: "TAG".into(), badge: Some("star".into()), colors: vec!["#FF8800".into(), "#8800ff".into()] };
    session.set_server_tag(&server_id, Some(tag)).await.unwrap();
    let shown = session.room_settings(&server_id).await.unwrap().tag.unwrap();
    assert_eq!((shown.text.as_str(), shown.colors[0].as_str()), ("TAG", "#ff8800"));
    wait_for(&session, "the server", |list| list.servers.iter().any(|s| s.space_id == server_id)).await;
    let wearable = session.wearable_tags().await;
    assert!(
        wearable.iter().any(|(w, name)| w.server_id == server_id && w.tag.text == "TAG" && name.as_deref() == Some("Tagged")),
        "{wearable:?}"
    );

    session.invite_to_server(&server_id, std::slice::from_ref(&guest_id)).await.unwrap();
    wait_for(&guest, "the invite", |list| list.invites.iter().any(|i| i.room_id == server_id)).await;
    guest.accept_invite(&server_id).await.unwrap();
    let state = guest.server_tag(&server_id).await.unwrap();
    assert_eq!((state.tag.map(|t| t.text), state.wearing), (Some("TAG".into()), false));
    guest.wear_server_tag(Some(&server_id)).await.unwrap();
    assert!(guest.server_tag(&server_id).await.unwrap().wearing);
    session.wear_server_tag(Some(&server_id)).await.unwrap();

    let worn = |card: miscord_core::profiles::UserCard| card.server_tag.map(|w| (w.server_id, w.tag.text));
    let tagged = Some((server_id.clone(), "TAG".to_owned()));
    assert_eq!(worn(session.user_card(&guest_id).await.unwrap()), tagged, "a fellow member sees it");
    assert_eq!(worn(outsider.user_card(&guest_id).await.unwrap()), tagged, "so does someone outside");

    // A new tag: members see it at once, and the owner's own copy follows.
    let renamed = ServerTag { text: "TG2".into(), badge: Some("star".into()), colors: vec![] };
    session.set_server_tag(&server_id, Some(renamed)).await.unwrap();
    let renamed = Some((server_id.clone(), "TG2".to_owned()));
    assert_eq!(worn(session.user_card(&guest_id).await.unwrap()), renamed);
    assert_eq!(worn(outsider.user_card(&owner_id).await.unwrap()), renamed);
    assert_eq!(worn(outsider.user_card(&guest_id).await.unwrap()), tagged, "the guest's copy waits for them");

    // A tag the server dropped isn't shown on its members.
    session.set_server_tag(&server_id, None).await.unwrap();
    assert_eq!(worn(session.user_card(&guest_id).await.unwrap()), None);
    assert_eq!(worn(outsider.user_card(&owner_id).await.unwrap()), None);

    guest.wear_server_tag(None).await.unwrap();
    assert_eq!(worn(outsider.user_card(&guest_id).await.unwrap()), None);
}

/// An animated avatar's thumbnail moves when asked for an animated one,
/// and is a still picture otherwise.
#[tokio::test(flavor = "multi_thread")]
async fn animated_thumbnails_move_only_when_asked() {
    let hs = homeserver_or_skip!();
    let me = register(&hs, "animated").await;
    let session = start(&hs, &localpart(&me), &scratch_dir(), true).await;
    const GIF: &[u8] = include_bytes!("../../../../app/test/fixtures/animated.gif");
    let url = session.upload_picture(GIF.to_vec(), "avatar.gif").await.unwrap();

    let moving = session.thumbnail(&url, 32, true).await.unwrap();
    let still = session.thumbnail(&url, 32, false).await.unwrap();
    // Synapse turns animated pictures into animated WebP (an ANIM chunk),
    // or keeps the GIF; either way, more than one frame.
    let animated = |b: &[u8]| {
        (b.starts_with(b"RIFF") && b.windows(4).any(|w| w == b"ANIM"))
            || (b.starts_with(b"GIF") && b.windows(3).filter(|w| *w == [0x21, 0xf9, 0x04]).count() > 1)
    };
    assert!(animated(&moving), "animated thumbnail starts {:?}", &moving[..16.min(moving.len())]);
    assert!(!animated(&still), "still thumbnail starts {:?}", &still[..16.min(still.len())]);
}

/// A super reaction counts as an ordinary reaction in the timeline, and
/// arrives as a super one for the burst, ours and others' alike.
#[tokio::test(flavor = "multi_thread")]
async fn super_reactions_burst_and_count() {
    use miscord_core::timeline::{ItemId, TimelineEntry, TimelineKind};

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "superme").await;
    let friend = register(&hs, "superfriend").await;
    let me = owner.user_id().unwrap().to_owned();
    let shared = create_room(&friend, "supers", false, std::slice::from_ref(&me)).await;
    owner.join_room_by_id(&shared).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    let room = friend.get_room(&shared).unwrap();
    let message = room.send(RoomMessageEventContent::text_plain("gg")).await.unwrap().response.event_id;

    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let mut supers = session.super_reactions();
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    let timeline = session.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
    wait_for_entries(&timeline, "the message", |e| texts(e).contains(&"gg")).await;

    let not_sent = timeline.send_super_reaction(&ItemId::Transaction("txn".into()), "🎉").await;
    assert!(not_sent.is_err());
    timeline.send_super_reaction(&ItemId::Event(message.to_string()), "🎉").await.unwrap();
    let burst = tokio::time::timeout(WAIT, supers.recv()).await.expect("no super reaction came").unwrap();
    assert_eq!(
        (burst.room_id.as_str(), burst.event_id.as_str(), burst.key.as_str(), burst.sender.as_str()),
        (shared.as_str(), message.as_str(), "🎉", me.as_str())
    );
    wait_for_entries(&timeline, "the reaction", |entries| {
        entries.iter().any(|e| match e {
            TimelineEntry::Event(e) => e.reactions.iter().any(|r| r.key == "🎉" && r.count == 1 && r.by_me),
            _ => false,
        })
    })
    .await;

    // A plain reaction made super: the homeserver takes one per emoji from
    // each person, so the plain one goes and the super one says it's an
    // upgrade; still one reaction. Super already, nothing more is sent.
    timeline.toggle_reaction(&ItemId::Event(message.to_string()), "🔥").await.unwrap();
    wait_for_entries(&timeline, "the plain reaction", |entries| {
        entries.iter().any(|e| match e {
            TimelineEntry::Event(e) => e.reactions.iter().any(|r| r.key == "🔥" && r.by_me),
            _ => false,
        })
    })
    .await;
    timeline.send_super_reaction(&ItemId::Event(message.to_string()), "🔥").await.unwrap();
    let upgrade = tokio::time::timeout(WAIT, supers.recv()).await.expect("no upgrade came").unwrap();
    assert_eq!((upgrade.key.as_str(), upgrade.upgraded), ("🔥", true));
    assert!(!burst.upgraded, "the first was super from the start");
    timeline.send_super_reaction(&ItemId::Event(message.to_string()), "🔥").await.unwrap();
    wait_for_entries(&timeline, "one fire, ours", |entries| {
        entries.iter().any(|e| match e {
            TimelineEntry::Event(e) => e.reactions.iter().any(|r| r.key == "🔥" && r.count == 1 && r.by_me),
            _ => false,
        })
    })
    .await;
    timeline.toggle_reaction(&ItemId::Event(message.to_string()), "🔥").await.unwrap();

    // Another session opening the room later, as after a restart, has only
    // the reactions sync brings, and the event cache still knows which are
    // super; an ordinary reaction isn't.
    let plain = serde_json::json!({ "m.relates_to": { "rel_type": "m.annotation", "event_id": message, "key": "👍" } });
    room.send_raw("m.reaction", plain).await.unwrap();
    let later = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    wait_for(&later, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    let reopened = later.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
    wait_for_entries(&reopened, "both reactions", |entries| {
        entries.iter().any(|e| match e {
            TimelineEntry::Event(e) => e.reactions.len() == 2,
            _ => false,
        })
    })
    .await;
    let found = reopened.super_reactions().await;
    assert_eq!(
        found.iter().map(|r| (r.event_id.as_str(), r.key.as_str(), r.sender.as_str())).collect::<Vec<_>>(),
        [(message.as_str(), "🎉", me.as_str())]
    );
}

/// Link previews in a room follow the user's own choice for it first, then
/// the room's admins (`org.matrix.room.preview_urls`), then their settings.
#[tokio::test(flavor = "multi_thread")]
async fn link_previews_per_room() {
    use miscord_core::timeline::TimelineKind;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "previewer").await;
    let room = create_room(&owner, "links", false, &[]).await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == room.as_str())).await;
    let timeline = session.timeline(room.as_str(), TimelineKind::Standalone, None).await.unwrap();
    assert_eq!(session.own_link_previews(room.as_str()).await.unwrap(), (None, true));
    assert!(timeline.previews_allowed().await);

    session.set_own_link_previews(room.as_str(), Some(false)).await.unwrap();
    assert_eq!(session.own_link_previews(room.as_str()).await.unwrap(), (Some(false), true));
    assert!(!timeline.previews_allowed().await, "our own choice counts at once");
    session.set_own_link_previews(room.as_str(), None).await.unwrap();
    assert_eq!(session.own_link_previews(room.as_str()).await.unwrap(), (None, true));

    let settings = session.room_settings(room.as_str()).await.unwrap();
    assert!(settings.link_previews && settings.can_change_link_previews);
    session.set_room_link_previews(room.as_str(), false).await.unwrap();
    tokio::time::timeout(WAIT, async {
        while session.room_settings(room.as_str()).await.unwrap().link_previews {
            tokio::time::sleep(std::time::Duration::from_millis(100)).await;
        }
    })
    .await
    .expect("the room's previews turned off");
    assert!(!timeline.previews_allowed().await, "the room's admins turned them off");
    session.set_own_link_previews(room.as_str(), Some(true)).await.unwrap();
    assert!(timeline.previews_allowed().await, "but we may still want them");
}

/// A server anyone can ask to join: knocks are counted for those who may
/// invite, let in or turned away.
#[tokio::test(flavor = "multi_thread")]
async fn knocks_are_let_in_or_turned_away() {
    use miscord_core::servers::Access;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "doorkeeper").await;
    let knocker = register(&hs, "knocker").await;
    let pest = register(&hs, "pest").await;
    let server = |list: &ServerList, id: &str| list.servers.iter().find(|s| s.space_id == id).cloned();
    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    let server_id = session.create_server("Speakeasy", None, Access::Knock, true).await.unwrap();
    let settings = session.room_settings(&server_id).await.unwrap();
    assert!(settings.knock && !settings.open);
    let link = session.server_invite_link(&server_id).await.unwrap().expect("a knock server has a link");

    let guest = start(&hs, &localpart(&knocker), &scratch_dir(), false).await;
    let other = start(&hs, &localpart(&pest), &scratch_dir(), false).await;
    assert!(guest.linked_room(&server_id, &[]).await.unwrap().knock);
    guest.knock(&link, &[]).await.unwrap();
    other.knock(&server_id, &[]).await.unwrap();
    wait_for(&session, "two requests", |list| server(list, &server_id).is_some_and(|s| s.join_requests == 2)).await;
    let mut asking: Vec<_> = session.join_requests(&server_id).await.unwrap().into_iter().map(|r| r.user_id).collect();
    asking.sort();
    let mut expected = vec![knocker.user_id().unwrap().to_string(), pest.user_id().unwrap().to_string()];
    expected.sort();
    assert_eq!(asking, expected);

    session.answer_join_request(&server_id, pest.user_id().unwrap().as_str(), false).await.unwrap();
    session.answer_join_request(&server_id, knocker.user_id().unwrap().as_str(), true).await.unwrap();
    wait_for(&session, "no requests", |list| server(list, &server_id).is_some_and(|s| s.join_requests == 0)).await;
    wait_for(&guest, "the invite", |list| list.invites.iter().any(|i| i.room_id == server_id)).await;
    assert!(session.join_requests(&server_id).await.unwrap().is_empty());
}

/// A voice message goes out as MSC3245's: Ogg Opus, marked as voice, with
/// its length and waveform, and comes back as one.
#[tokio::test(flavor = "multi_thread")]
async fn voice_messages_go_out_as_msc3245s() {
    use miscord_core::timeline::{EntryContent, TimelineEntry, TimelineKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "talker").await;
    let room = create_room(&owner, "voice notes", false, &[]).await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == room.as_str())).await;
    let timeline = session.timeline(room.as_str(), TimelineKind::Standalone, None).await.unwrap();
    let samples: Vec<i16> = (0..48_000 * 3).map(|i| (((i / 4800) % 2) as i16) * ((i % 50) as i16 * 400)).collect();
    let clip = miscord_core::voice_messages::VoiceClip::of(&samples).unwrap();
    timeline.send_voice(clip, None).await.unwrap();

    let voice = |e: &[TimelineEntry]| {
        e.iter().find_map(|e| match e {
            TimelineEntry::Event(ev) => match &ev.content {
                EntryContent::Media { voice: true, waveform, duration_ms, mimetype, .. } => {
                    Some((waveform.clone(), *duration_ms, mimetype.clone()))
                }
                _ => None,
            },
            _ => None,
        })
    };
    wait_for_entries(&timeline, "the voice message", |e| voice(e).is_some_and(|v| v.0.is_some())).await;
    let (waveform, duration, mimetype) = voice(&timeline.subscribe().await.0).unwrap();
    assert_eq!(duration, Some(3000));
    assert_eq!(mimetype.as_deref(), Some("audio/ogg"));
    assert_eq!(waveform.unwrap().len(), 100);

    let raw = owner.get_room(&room).unwrap();
    let event = tokio::time::timeout(WAIT, async {
        loop {
            owner.sync_once(Default::default()).await.unwrap();
            let page = raw.messages(matrix_sdk::room::MessagesOptions::backward()).await.unwrap();
            if let Some(json) = page
                .chunk
                .iter()
                .filter_map(|e| e.raw().deserialize_as::<serde_json::Value>().ok())
                .find(|j| j["type"] == "m.room.message")
            {
                return json;
            }
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("the event");
    let content = &event["content"];
    assert_eq!(content["msgtype"], "m.audio");
    assert!(content["org.matrix.msc3245.voice"].is_object(), "marked as voice: {content}");
    assert_eq!(content["org.matrix.msc1767.audio"]["duration"], 3000);
}

/// Pictures go out with a thumbnail when big and a blurhash, a smaller copy
/// when asked; videos with the size, length and poster frame the app found,
/// or with their own first frame.
#[tokio::test(flavor = "multi_thread")]
async fn uploads_carry_thumbnails_and_blurhashes() {
    use matrix_sdk::room::MessagesOptions;
    use miscord_core::timeline::{TimelineKind, Upload, UploadOptions, VideoDetails};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "uploader").await;
    let room = create_room(&owner, "pictures", false, &[]).await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == room.as_str())).await;
    let timeline = session.timeline(room.as_str(), TimelineKind::Standalone, None).await.unwrap();

    let png = |w: u32, h: u32| {
        let picture = image::DynamicImage::ImageRgb8(image::RgbImage::from_fn(w, h, |x, y| {
            // Noisy, as photos are, so a JPEG copy is smaller.
            image::Rgb([(x.wrapping_mul(7919) ^ y.wrapping_mul(104_729)) as u8, (x * y % 251) as u8, 128])
        }));
        let mut data = Vec::new();
        picture.write_to(&mut std::io::Cursor::new(&mut data), image::ImageFormat::Png).unwrap();
        data
    };
    let send = |data: Vec<u8>, filename: &str, options: UploadOptions| {
        let upload = Upload::Bytes { data, filename: filename.to_owned() };
        timeline.send_attachment(upload, None, None, options)
    };
    let described = UploadOptions { alt_text: Some(" Static in red and green stripes ".into()), ..Default::default() };
    send(png(1600, 900), "wide.png", described).await.unwrap();
    send(png(2600, 1300), "huge.png", UploadOptions { compress: true, ..Default::default() }).await.unwrap();
    let video = VideoDetails { width: Some(1280), height: Some(720), duration_ms: Some(84_000), poster: Some(png(1280, 720)) };
    // A video's isn't a picture's: no alt text goes with it.
    let options = UploadOptions { video: Some(video), alt_text: Some("ignored".into()), ..Default::default() };
    send(b"not really a video".to_vec(), "clip.mp4", options).await.unwrap();
    // A real one with nothing from the app: its size and length from its
    // headers, its thumbnail from its first frame that isn't black.
    let fades_in = include_bytes!("videos/fades-in.mp4").to_vec();
    send(fades_in, "fades-in.mp4", UploadOptions::default()).await.unwrap();

    let room = owner.get_room(&room).unwrap();
    let events = tokio::time::timeout(WAIT, async {
        loop {
            owner.sync_once(Default::default()).await.unwrap();
            let page = room.messages(MessagesOptions::backward()).await.unwrap();
            let found: std::collections::HashMap<String, serde_json::Value> = page
                .chunk
                .iter()
                .filter_map(|e| e.raw().deserialize_as::<serde_json::Value>().ok())
                .filter(|j| j["type"] == "m.room.message")
                .map(|j| (j["content"]["body"].as_str().unwrap_or_default().to_owned(), j["content"].clone()))
                .collect();
            if found.len() == 4 {
                return found;
            }
            tokio::time::sleep(std::time::Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("the four uploads");

    let wide = &events["wide.png"]["info"];
    assert_eq!((wide["w"].as_u64(), wide["h"].as_u64()), (Some(1600), Some(900)), "{wide}");
    assert_eq!(wide["thumbnail_info"]["w"].as_u64(), Some(800), "{wide}");
    assert!(wide["thumbnail_url"].as_str().is_some_and(|u| u.starts_with("mxc://")), "{wide}");
    assert!(wide["xyz.amorgan.blurhash"].as_str().is_some_and(|b| !b.is_empty()), "{wide}");

    let alt = &events["wide.png"]["org.matrix.msc1767.alt_text"];
    assert_eq!(alt["org.matrix.msc1767.text"][0]["body"], "Static in red and green stripes", "{alt}");
    assert!(events["clip.mp4"].get("org.matrix.msc1767.alt_text").is_none());
    // And it's shown as the picture's.
    let alt_of = |entries: &[miscord_core::timeline::TimelineEntry]| {
        entries.iter().find_map(|e| match e {
            miscord_core::timeline::TimelineEntry::Event(e) => match &e.content {
                miscord_core::timeline::EntryContent::Media { filename, alt, .. } if filename == "wide.png" => alt.clone(),
                _ => None,
            },
            _ => None,
        })
    };
    let (mut entries, stream) = timeline.subscribe().await;
    let mut stream = Box::pin(stream);
    follow(&mut stream, &mut entries, "alt text", "the picture's alt text", &|e| alt_of(e).is_some()).await;
    assert_eq!(alt_of(&entries).as_deref(), Some("Static in red and green stripes"));

    let huge = &events["huge.jpg"];
    assert_eq!(huge["info"]["mimetype"], "image/jpeg", "{huge}");
    assert_eq!((huge["info"]["w"].as_u64(), huge["info"]["h"].as_u64()), (Some(2048), Some(1024)), "{huge}");

    let clip = &events["clip.mp4"]["info"];
    assert_eq!((clip["w"].as_u64(), clip["h"].as_u64(), clip["duration"].as_u64()), (Some(1280), Some(720), Some(84_000)), "{clip}");
    assert_eq!(clip["thumbnail_info"]["w"].as_u64(), Some(800), "{clip}");

    let own = &events["fades-in.mp4"]["info"];
    assert_eq!((own["w"].as_u64(), own["h"].as_u64(), own["duration"].as_u64()), (Some(160), Some(90), Some(2000)), "{own}");
    assert_eq!((own["thumbnail_info"]["w"].as_u64(), own["thumbnail_info"]["h"].as_u64()), (Some(160), Some(90)), "{own}");
    assert!(own["thumbnail_url"].as_str().is_some_and(|u| u.starts_with("mxc://")), "{own}");
    assert!(own["xyz.amorgan.blurhash"].as_str().is_some_and(|b| !b.is_empty()), "{own}");
}

/// An unencrypted attachment can be streamed from the homeserver by a
/// player, with the header it needs; an encrypted one can't.
#[tokio::test(flavor = "multi_thread")]
async fn unencrypted_attachments_stream() {
    use matrix_sdk::ruma::events::room::MediaSource;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "streamer").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    let data = b"pretend this is a long video".to_vec();
    let mxc = session.client().media().upload(&mime::APPLICATION_OCTET_STREAM, data.clone(), None).await.unwrap().content_uri;
    let source = serde_json::to_string(&MediaSource::Plain(mxc.clone())).unwrap();
    let (url, authorization) = session.stream_attachment(&source).await.unwrap().expect("a stream");
    // As a player would fetch it.
    let mut curl = std::process::Command::new("curl");
    curl.args(["--silent", "--fail", &url]);
    if let Some(auth) = authorization {
        curl.args(["--header", &format!("Authorization: {auth}")]);
    }
    let fetched = curl.output().expect("curl");
    assert!(fetched.status.success(), "{url}");
    assert_eq!(fetched.stdout, data);

    let encrypted = serde_json::json!({"file": {
        "url": mxc,
        "key": {"kty": "oct", "key_ops": ["encrypt", "decrypt"], "alg": "A256CTR", "k": "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA", "ext": true},
        "iv": "AAAAAAAAAAAAAAAAAAAAAA",
        "hashes": {},
        "v": "v2",
    }});
    assert!(session.stream_attachment(&encrypted.to_string()).await.unwrap().is_none());
}

/// Previews a sender bundles (MSC4095) come with the message, and taking
/// them off our own leaves an empty bundle, so no client shows any.
#[tokio::test(flavor = "multi_thread")]
async fn bundled_previews_arrive_and_can_be_removed() {
    use miscord_core::timeline::{TimelineEntry, TimelineKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "embedder").await;
    let room_id = create_room(&owner, "embeds", false, &[]).await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    let timeline = session.timeline(room_id.as_str(), TimelineKind::Standalone, None).await.unwrap();
    let room = session.client().get_room(&room_id).unwrap();
    room.send_raw(
        "m.room.message",
        serde_json::json!({
            "msgtype": "m.text",
            "body": "look https://example.org/post",
            "com.beeper.linkpreviews": [{"matched_url": "https://example.org/post", "og:title": "A post"}],
        }),
    )
    .await
    .unwrap();
    let previews = |entries: &[TimelineEntry]| {
        entries.iter().find_map(|e| match e {
            TimelineEntry::Event(e) if matches!(&e.content, miscord_core::timeline::EntryContent::Text { body, .. } if body.contains("example.org/post")) => {
                Some((e.id.clone(), e.bundled_previews.clone()))
            }
            _ => None,
        })
    };
    wait_for_entries(&timeline, "the bundled preview", |entries| {
        previews(entries).is_some_and(|(_, p)| p.is_some_and(|p| p.len() == 1 && p[0].title.as_deref() == Some("A post")))
    })
    .await;
    let (id, _) = previews(&timeline.subscribe().await.0).unwrap();
    timeline.remove_previews(&id).await.unwrap();
    wait_for_entries(&timeline, "the previews removed", |entries| {
        previews(entries).is_some_and(|(_, p)| p.is_some_and(|p| p.is_empty()))
    })
    .await;
}

/// After a soft logout the password signs the same device back in: the
/// restored session has its ID and its encryption keys. A wrong password
/// changes nothing.
#[tokio::test(flavor = "multi_thread")]
async fn signing_back_in_keeps_the_device() {
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "returner").await;
    let dir = scratch_dir();
    let (session, old_secret) = Session::login(&dir, &hs, &localpart(&owner), PASSWORD, None).await.unwrap();
    assert!(session.signed_in_with_password());
    let device = session.client().device_id().unwrap().to_owned();
    let key = session.client().encryption().ed25519_key().await.expect("the device's key");

    assert!(session.reauthenticate("not the password").await.is_err());
    let secret = session.reauthenticate(PASSWORD).await.unwrap();
    assert_ne!(secret, old_secret);
    drop(session);

    let session = Session::restore(&dir, &secret, None).await.unwrap();
    assert_eq!(session.client().device_id(), Some(device.as_ref()));
    assert_eq!(session.client().encryption().ed25519_key().await, Some(key));
    session.client().whoami().await.expect("the new token works");
}

/// Single sign-on comes back to Miscord's local page with a login token,
/// which signs in. A token from a signed-in session stands in for the
/// identity provider's.
#[cfg(not(target_os = "android"))]
#[tokio::test(flavor = "multi_thread")]
async fn single_sign_on_signs_in_with_the_token_it_brings_back() {
    use matrix_sdk::ruma::api::client::session::get_login_token;
    use miscord_core::auth::SsoLogin;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "ssoer").await;
    let token = owner.send(get_login_token::v1::Request::new()).await.unwrap().login_token;

    let dir = scratch_dir();
    let login = SsoLogin::start(&dir, &hs, None, None).await.unwrap();
    let url = matrix_sdk::reqwest::Url::parse(login.url()).unwrap();
    assert!(url.path().ends_with("/login/sso/redirect"), "{url}");
    let back = url.query_pairs().find(|(k, _)| k == "redirectUrl").expect("where to come back to").1.into_owned();
    // The browser, coming back.
    let browser = std::thread::spawn(move || {
        std::process::Command::new("curl").args(["--silent", &format!("{back}?loginToken={token}")]).output()
    });
    let session = login.finish(None).await.unwrap();
    assert!(browser.join().unwrap().unwrap().status.success());
    assert_eq!(session.client().user_id(), owner.user_id());
    session.client().whoami().await.expect("signed in");
}

/// A server with open registration and no OAuth signs people up here.
#[tokio::test(flavor = "multi_thread")]
async fn signing_up_makes_an_account_and_signs_in() {
    let hs = homeserver_or_skip!();
    let options = miscord_core::auth::login_options(&hs).await.unwrap();
    assert!(!options.oauth && !options.oauth_register && options.password);
    let registration = miscord_core::auth::registration(&hs).await.unwrap();
    assert!(registration.open && registration.here, "{registration:?}");

    let name = unique("newbie");
    let dir = scratch_dir();
    let session = miscord_core::auth::register(&dir, &hs, &name, PASSWORD, None).await.unwrap();
    let me = session.client().whoami().await.expect("signed in").user_id;
    assert_eq!(me.localpart(), name);
    assert!(miscord_core::auth::register(&scratch_dir(), &hs, &name, PASSWORD, None).await.is_err(), "taken");
}

/// Attachments download with their progress told as they go, and encrypted
/// ones come out decrypted.
#[tokio::test(flavor = "multi_thread")]
async fn downloads_report_progress_and_decrypt() {
    use std::io::Read;
    use std::sync::Mutex;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "downloader").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    let plain: Vec<u8> = (0..300_000u32).map(|i| (i % 251) as u8).collect();
    let media = session.client().media();

    // Encrypted as clients do before uploading.
    let mut reader = std::io::Cursor::new(plain.clone());
    let mut encryptor = matrix_sdk_base::crypto::AttachmentEncryptor::new(&mut reader);
    let mut ciphertext = Vec::new();
    encryptor.read_to_end(&mut ciphertext).unwrap();
    let info = encryptor.finish();
    let encrypted_mxc = media.upload(&mime::APPLICATION_OCTET_STREAM, ciphertext, None).await.unwrap().content_uri;
    let mut file = serde_json::to_value(&info).unwrap();
    file["url"] = serde_json::json!(encrypted_mxc);
    let encrypted = serde_json::json!({ "file": file }).to_string();

    let plain_mxc = media.upload(&mime::APPLICATION_OCTET_STREAM, plain.clone(), None).await.unwrap().content_uri;
    let unencrypted = serde_json::to_string(&matrix_sdk::ruma::events::room::MediaSource::Plain(plain_mxc)).unwrap();

    for (what, source) in [("unencrypted", unencrypted), ("encrypted", encrypted)] {
        let path = scratch_dir().join("download.bin");
        let reports = Mutex::new(Vec::new());
        session
            .download_attachment(&source, &path, |received, total| reports.lock().unwrap().push((received, total)))
            .await
            .unwrap();
        assert_eq!(std::fs::read(&path).unwrap(), plain, "{what}");
        let reports = reports.into_inner().unwrap();
        let (last, total) = *reports.last().expect("some progress");
        assert_eq!(Some(last), total, "{what}: ends at the whole size");
        assert!(reports.windows(2).all(|w| w[0].0 <= w[1].0), "{what}: only goes up");
    }
}

/// Signing in by QR code needs a server on OAuth 2.0; on one without, it
/// says so instead of waiting for a scan that can't come.
#[tokio::test(flavor = "multi_thread")]
async fn qr_login_without_oauth_fails_at_once() {
    let hs = homeserver_or_skip!();
    let login = miscord_core::auth::QrLogin::start(&scratch_dir(), &hs, None).await.unwrap();
    let steps = std::sync::Arc::new(std::sync::Mutex::new(Vec::new()));
    let seen = steps.clone();
    let result = tokio::time::timeout(WAIT, login.run(move |s| seen.lock().unwrap().push(s))).await;
    assert!(result.expect("it gave up rather than waiting").is_err());
    assert!(steps.lock().unwrap().is_empty(), "no code to show");
}

/// A message with a link goes out through the send queue with its previews
/// bundled where they're allowed; the test homeserver has no previews, so
/// it goes without, but it still shows straight away and arrives.
#[tokio::test(flavor = "multi_thread")]
async fn messages_with_links_still_send() {
    use miscord_core::timeline::{EntryContent, SendState, TimelineEntry, TimelineKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "linker2").await;
    let room_id = create_room(&owner, "links out", false, &[]).await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    let timeline = session.timeline(room_id.as_str(), TimelineKind::Standalone, None).await.unwrap();
    assert!(timeline.previews_allowed().await);
    timeline.send(&"read https://example.org/post".into(), None).await.unwrap();
    wait_for_entries(&timeline, "the message sent", |entries| {
        entries.iter().any(|e| match e {
            TimelineEntry::Event(e) => {
                matches!(&e.content, EntryContent::Text { body, .. } if body == "read https://example.org/post")
                    && matches!(e.send_state, SendState::Sent)
                    && e.bundled_previews.is_none()
            }
            _ => false,
        })
    })
    .await;
}

/// Drawing in an encrypted call: a line and a board's picture from one
/// reach the other, through LiveKit's data channel with the call's keys.
#[tokio::test(flavor = "multi_thread")]
async fn a_line_drawn_in_a_call_reaches_the_others() {
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::call_ink::{Background, Ink, InkEvent};
    use miscord_core::calls::{self, Call};

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "drawer").await;
    let bob = register(&hs, "watcher").await;
    let room_id = create_room(&alice, "voice", false, &[bob.user_id().unwrap().to_owned()]).await;
    bob.join_room_by_id(&room_id).await.unwrap();
    let alices = alice.get_room(&room_id).unwrap();
    alices.send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
        use matrix_sdk::ruma::events::StateEventType;
        let request = Request::new(room_id.clone(), StateEventType::RoomPowerLevels, String::new());
        let current = alice.send(request).await.unwrap();
        let mut levels: serde_json::Value = serde_json::from_str(current.event_or_content.get()).unwrap();
        levels["events"][calls::MEMBER_EVENT] = 0.into();
        alices.send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    }
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    for s in [&a, &b] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    }
    let room = |s: &Session| s.client().get_room(&room_id).unwrap();
    tokio::time::timeout(WAIT, async {
        while !room(&a).latest_encryption_state().await.unwrap().is_encrypted()
            || !room(&b).latest_encryption_state().await.unwrap().is_encrypted()
        {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("both see the room encrypted");

    let call_a = Call::join(&room(&a)).await.unwrap();
    let call_b = Call::join(&room(&b)).await.unwrap();
    assert!(call_a.encrypted() && call_b.encrypted());
    tokio::time::timeout(WAIT, async {
        while call_b.participants().is_empty() || call_a.participants().is_empty() {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("each sees the other's participant");
    // Asked for off the runtime, as the app's bridge once did: nothing's
    // heard, but nothing panics either (a panic there took the app down).
    let off_runtime = std::thread::scope(|scope| scope.spawn(|| call_b.ink().is_closed()).join());
    assert!(matches!(off_runtime, Ok(true)), "no panic, and nothing to hear");
    let mut heard = call_b.ink();
    let alices_id = call_a.own_identity();
    assert_eq!(alices_id, calls::identity(alice.user_id().unwrap().as_str(), a.client().device_id().unwrap().as_str()));

    // Keys take a moment to swap: Alice draws until Bob hears it.
    let line = Ink::Stroke {
        on: format!("board:{alices_id}"),
        id: 1,
        color: 0xFF3FA9F5,
        width: 0.004,
        points: vec![[0.1, 0.2], [0.3, 0.4]],
        end: true,
        by: None,
    };
    let got = tokio::time::timeout(WAIT, async {
        loop {
            call_a.send_ink(&line, None).await.unwrap();
            match tokio::time::timeout(Duration::from_millis(500), heard.recv()).await {
                Ok(Some(InkEvent::Ink { from, ink })) => return (from, ink),
                Ok(Some(_)) | Err(_) => continue,
                Ok(None) => panic!("the call's over"),
            }
        }
    })
    .await
    .expect("Bob hears Alice's line");
    assert_eq!(got, (alices_id.clone(), line));

    // A board on a picture: the picture comes as its owner sends it.
    let open = Ink::Board { open: true, background: Some(Background::Picture("p1".into())) };
    call_a.send_ink(&open, None).await.unwrap();
    let picture: Vec<u8> = (0..300_000u32).map(|i| (i % 251) as u8).collect();
    call_a.send_ink_picture("p1", &picture, None).await.unwrap();
    let (mut board, mut came) = (false, None);
    tokio::time::timeout(WAIT, async {
        while !board || came.is_none() {
            match heard.recv().await {
                Some(InkEvent::Ink { ink, .. }) if ink == open => board = true,
                Some(InkEvent::Picture { from, id, bytes }) => came = Some((from, id, bytes)),
                Some(_) => {}
                None => panic!("the call's over"),
            }
        }
    })
    .await
    .expect("Bob hears the board and its picture");
    let (from, id, bytes) = came.unwrap();
    assert_eq!((from, id), (alices_id, "p1".to_owned()));
    assert_eq!(bytes.as_slice(), picture.as_slice());
    assert!(call_a.send_ink_picture("p2", &vec![0; miscord_core::call_ink::MOST_PICTURE + 1], None).await.is_err());

    call_a.leave().await.unwrap();
    call_b.leave().await.unwrap();
}

/// Watching together in an encrypted call: what one puts on, and where
/// it's got to, reaches the other, and so does asking what's on; a link
/// to someone's disk is never taken.
#[tokio::test(flavor = "multi_thread")]
async fn a_video_put_on_to_watch_together_reaches_the_others() {
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::call_watch::{Source, Watch, WatchEvent, Watching};
    use miscord_core::calls::{self, Call};

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "host").await;
    let bob = register(&hs, "guest").await;
    let room_id = create_room(&alice, "voice", false, &[bob.user_id().unwrap().to_owned()]).await;
    bob.join_room_by_id(&room_id).await.unwrap();
    let alices = alice.get_room(&room_id).unwrap();
    alices.send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
        use matrix_sdk::ruma::events::StateEventType;
        let request = Request::new(room_id.clone(), StateEventType::RoomPowerLevels, String::new());
        let current = alice.send(request).await.unwrap();
        let mut levels: serde_json::Value = serde_json::from_str(current.event_or_content.get()).unwrap();
        levels["events"][calls::MEMBER_EVENT] = 0.into();
        alices.send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    }
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    for s in [&a, &b] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    }
    let room = |s: &Session| s.client().get_room(&room_id).unwrap();
    tokio::time::timeout(WAIT, async {
        while !room(&a).latest_encryption_state().await.unwrap().is_encrypted()
            || !room(&b).latest_encryption_state().await.unwrap().is_encrypted()
        {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("both see the room encrypted");

    let call_a = Call::join(&room(&a)).await.unwrap();
    let call_b = Call::join(&room(&b)).await.unwrap();
    assert!(call_a.encrypted() && call_b.encrypted());
    tokio::time::timeout(WAIT, async {
        while call_b.participants().is_empty() || call_a.participants().is_empty() {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("each sees the other's participant");
    let off_runtime = std::thread::scope(|scope| scope.spawn(|| call_b.watch_together().is_closed()).join());
    assert!(matches!(off_runtime, Ok(true)), "no panic, and nothing to hear");
    let mut heard_b = call_b.watch_together();
    let mut heard_a = call_a.watch_together();
    let alices_id = call_a.own_identity();

    // Keys take a moment to swap: Alice says until Bob hears it.
    let on = Watch::State {
        seq: 1,
        watching: Some(Watching {
            source: Source::Link { url: "https://videos.example/film.webm".into() },
            title: "film.webm".into(),
            playing: true,
            position_ms: 12_000,
        }),
    };
    let got = tokio::time::timeout(WAIT, async {
        loop {
            call_a.send_watch(&on, None).await.unwrap();
            match tokio::time::timeout(Duration::from_millis(500), heard_b.recv()).await {
                Ok(Some(WatchEvent::Watch { from, watch })) => return (from, watch),
                Ok(Some(_)) | Err(_) => continue,
                Ok(None) => panic!("the call's over"),
            }
        }
    })
    .await
    .expect("Bob hears what Alice put on");
    assert_eq!(got, (alices_id.clone(), on));

    // Bob asks, as someone just come does; Alice hears it and tells him alone.
    call_b.send_watch(&Watch::Ask, None).await.unwrap();
    let asked = tokio::time::timeout(WAIT, async {
        loop {
            match heard_a.recv().await {
                Some(WatchEvent::Watch { from, watch: Watch::Ask }) => return from,
                Some(_) => {}
                None => panic!("the call's over"),
            }
        }
    })
    .await
    .expect("Alice hears Bob ask");
    assert_eq!(asked, call_b.own_identity());
    let stopped = Watch::State { seq: 2, watching: None };
    call_a.send_watch(&stopped, Some(&asked)).await.unwrap();
    let told = tokio::time::timeout(WAIT, async {
        loop {
            match heard_b.recv().await {
                Some(WatchEvent::Watch { watch, .. }) if watch != got.1 => return watch,
                Some(_) => {}
                None => panic!("the call's over"),
            }
        }
    })
    .await
    .expect("Bob's told");
    assert_eq!(told, stopped);

    // A file on someone's disk is never taken.
    let sneaky = br#"{"t":"state","seq":3,"watching":{"source":{"kind":"link","url":"file:///etc/passwd"},"title":"x","playing":true,"position_ms":0}}"#;
    assert_eq!(Watch::decode(sneaky), None);

    call_a.leave().await.unwrap();
    call_b.leave().await.unwrap();
}

/// Two people in an encrypted room's call, as Element Call holds it: both
/// get a LiveKit token and a membership, swap keys, and one hears the
/// other's tone decrypted. Leaving takes the membership back.
#[tokio::test(flavor = "multi_thread")]
async fn an_encrypted_call_carries_audio_between_members() {
    use futures_util::StreamExt;
    use livekit::options::TrackPublishOptions;
    use livekit::prelude::{LocalAudioTrack, LocalTrack, RemoteTrack, RoomEvent, TrackSource};
    use livekit::webrtc::audio_frame::AudioFrame;
    use livekit::webrtc::audio_source::native::NativeAudioSource;
    use livekit::webrtc::audio_source::{AudioSourceOptions, RtcAudioSource};
    use livekit::webrtc::audio_stream::native::NativeAudioStream;
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::calls::{self, Call};

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "caller").await;
    let bob = register(&hs, "callee").await;
    let room_id = create_room(&alice, "voice", false, &[bob.user_id().unwrap().to_owned()]).await;
    bob.join_room_by_id(&room_id).await.unwrap();
    let alices = alice.get_room(&room_id).unwrap();
    alices.send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    // As Miscord's voice channels have it: anyone may join the call.
    {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
        use matrix_sdk::ruma::events::StateEventType;
        let request = Request::new(room_id.clone(), StateEventType::RoomPowerLevels, String::new());
        let current = alice.send(request).await.unwrap();
        let mut levels: serde_json::Value = serde_json::from_str(current.event_or_content.get()).unwrap();
        levels["events"][calls::MEMBER_EVENT] = 0.into();
        alices.send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    }
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    for s in [&a, &b] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    }
    let room = |s: &Session| s.client().get_room(&room_id).unwrap();
    tokio::time::timeout(WAIT, async {
        while !room(&a).latest_encryption_state().await.unwrap().is_encrypted()
            || !room(&b).latest_encryption_state().await.unwrap().is_encrypted()
        {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("both see the room encrypted");

    let call_a = Call::join(&room(&a)).await.unwrap();
    let call_b = Call::join(&room(&b)).await.unwrap();
    assert!(call_a.encrypted() && call_b.encrypted());
    tokio::time::timeout(WAIT, async {
        while calls::members(&room(&a)).await.len() < 2 || calls::members(&room(&b)).await.len() < 2 {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("both see two members");
    // The sidebar's feed: both of them in the room's call, for both.
    let both = {
        let mut people = vec![alice.user_id().unwrap().to_string(), bob.user_id().unwrap().to_string()];
        people.sort();
        people
    };
    for s in [&a, &b] {
        let mut feed = s.calls();
        tokio::time::timeout(
            WAIT,
            feed.wait_for(|calls| {
                calls.get(room_id.as_str()).is_some_and(|people| {
                    let mut people = people.clone();
                    people.sort();
                    people == both
                })
            }),
        )
        .await
        .expect("the calls feed shows both")
        .unwrap();
    }
    // And each sees the other connected to the media.
    tokio::time::timeout(WAIT, async {
        while call_b.participants().is_empty() || call_a.participants().is_empty() {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("each sees the other's participant");
    assert_eq!(
        call_b.participants()[0].identity,
        calls::identity(alice.user_id().unwrap().as_str(), a.client().device_id().unwrap().as_str())
    );
    assert_eq!(call_a.connection(), calls::Connection::Connected);
    assert_eq!(call_a.room_id(), room_id.as_str());

    // Alice publishes a 440 Hz tone.
    let source = NativeAudioSource::new(AudioSourceOptions::default(), 48_000, 1, 100);
    let track = LocalAudioTrack::create_audio_track("mic", RtcAudioSource::Native(source.clone()));
    let options = TrackPublishOptions { source: TrackSource::Microphone, ..Default::default() };
    call_a.livekit().local_participant().publish_track(LocalTrack::Audio(track), options).await.unwrap();
    let tone = tokio::spawn(async move {
        let mut phase = 0f32;
        loop {
            let samples: Vec<i16> = (0..480)
                .map(|_| {
                    phase += 440.0 * std::f32::consts::TAU / 48_000.0;
                    (phase.sin() * 8_000.0) as i16
                })
                .collect();
            let frame = AudioFrame { data: samples.into(), sample_rate: 48_000, num_channels: 1, samples_per_channel: 480 };
            if source.capture_frame(&frame).await.is_err() {
                break;
            }
        }
    });

    // Bob hears it: loud frames only come through decrypted.
    let mut events = call_b.events();
    let heard = tokio::time::timeout(Duration::from_secs(30), async {
        while let Ok(event) = events.recv().await {
            if let RoomEvent::TrackSubscribed { track: RemoteTrack::Audio(track), .. } = event {
                let mut stream = NativeAudioStream::new(track.rtc_track(), 48_000, 1);
                while let Some(frame) = stream.next().await {
                    let loudest = frame.data.iter().map(|s| s.unsigned_abs()).max().unwrap_or(0);
                    if loudest > 2_000 {
                        return loudest;
                    }
                }
            }
        }
        0
    })
    .await
    .expect("bob heard alice in time");
    assert!(heard > 2_000);
    tone.abort();

    call_a.leave().await.unwrap();
    call_b.leave().await.unwrap();
    tokio::time::timeout(WAIT, async {
        while !calls::members(&room(&a)).await.is_empty() {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("memberships taken back");
    let mut feed = b.calls();
    tokio::time::timeout(WAIT, feed.wait_for(|calls| !calls.contains_key(room_id.as_str())))
        .await
        .expect("the calls feed empties")
        .unwrap();
}

/// Someone who leaves and rejoins a call (or whose app quit without
/// leaving, on a homeserver without delayed leaves) gets the others' keys
/// again: they were deaf to everyone already in the call otherwise.
#[tokio::test(flavor = "multi_thread")]
async fn rejoining_a_call_gets_the_keys_again() {
    use futures_util::StreamExt;
    use livekit::options::TrackPublishOptions;
    use livekit::prelude::{LocalAudioTrack, LocalTrack, RemoteTrack, RoomEvent, TrackSource};
    use livekit::webrtc::audio_frame::AudioFrame;
    use livekit::webrtc::audio_source::native::NativeAudioSource;
    use livekit::webrtc::audio_source::{AudioSourceOptions, RtcAudioSource};
    use livekit::webrtc::audio_stream::native::NativeAudioStream;
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::calls::{self, Call};

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "stayer").await;
    let bob = register(&hs, "rejoiner").await;
    let room_id = create_room(&alice, "voice", false, &[bob.user_id().unwrap().to_owned()]).await;
    bob.join_room_by_id(&room_id).await.unwrap();
    let alices = alice.get_room(&room_id).unwrap();
    alices.send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    // As Miscord's voice channels have it: anyone may join the call.
    {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
        use matrix_sdk::ruma::events::StateEventType;
        let request = Request::new(room_id.clone(), StateEventType::RoomPowerLevels, String::new());
        let current = alice.send(request).await.unwrap();
        let mut levels: serde_json::Value = serde_json::from_str(current.event_or_content.get()).unwrap();
        levels["events"][calls::MEMBER_EVENT] = 0.into();
        alices.send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    }
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    for s in [&a, &b] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    }
    let room = |s: &Session| s.client().get_room(&room_id).unwrap();
    tokio::time::timeout(WAIT, async {
        while !room(&a).latest_encryption_state().await.unwrap().is_encrypted()
            || !room(&b).latest_encryption_state().await.unwrap().is_encrypted()
        {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("both see the room encrypted");

    let call_a = Call::join(&room(&a)).await.unwrap();
    let call_b = Call::join(&room(&b)).await.unwrap();
    assert!(call_a.encrypted() && call_b.encrypted());
    tokio::time::timeout(WAIT, async {
        while calls::members(&room(&a)).await.len() < 2 || calls::members(&room(&b)).await.len() < 2 {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("both see two members");
    // The sidebar's feed: both of them in the room's call, for both.
    let both = {
        let mut people = vec![alice.user_id().unwrap().to_string(), bob.user_id().unwrap().to_string()];
        people.sort();
        people
    };
    for s in [&a, &b] {
        let mut feed = s.calls();
        tokio::time::timeout(
            WAIT,
            feed.wait_for(|calls| {
                calls.get(room_id.as_str()).is_some_and(|people| {
                    let mut people = people.clone();
                    people.sort();
                    people == both
                })
            }),
        )
        .await
        .expect("the calls feed shows both")
        .unwrap();
    }
    // And each sees the other connected to the media.
    tokio::time::timeout(WAIT, async {
        while call_b.participants().is_empty() || call_a.participants().is_empty() {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("each sees the other's participant");
    assert_eq!(
        call_b.participants()[0].identity,
        calls::identity(alice.user_id().unwrap().as_str(), a.client().device_id().unwrap().as_str())
    );
    assert_eq!(call_a.connection(), calls::Connection::Connected);
    assert_eq!(call_a.room_id(), room_id.as_str());

    // Alice publishes a 440 Hz tone.
    let source = NativeAudioSource::new(AudioSourceOptions::default(), 48_000, 1, 100);
    let track = LocalAudioTrack::create_audio_track("mic", RtcAudioSource::Native(source.clone()));
    let options = TrackPublishOptions { source: TrackSource::Microphone, ..Default::default() };
    call_a.livekit().local_participant().publish_track(LocalTrack::Audio(track), options).await.unwrap();
    let tone = tokio::spawn(async move {
        let mut phase = 0f32;
        loop {
            let samples: Vec<i16> = (0..480)
                .map(|_| {
                    phase += 440.0 * std::f32::consts::TAU / 48_000.0;
                    (phase.sin() * 8_000.0) as i16
                })
                .collect();
            let frame = AudioFrame { data: samples.into(), sample_rate: 48_000, num_channels: 1, samples_per_channel: 480 };
            if source.capture_frame(&frame).await.is_err() {
                break;
            }
        }
    });

    // Bob hears it: loud frames only come through decrypted.
    let mut events = call_b.events();
    let heard = tokio::time::timeout(Duration::from_secs(30), async {
        while let Ok(event) = events.recv().await {
            if let RoomEvent::TrackSubscribed { track: RemoteTrack::Audio(track), .. } = event {
                let mut stream = NativeAudioStream::new(track.rtc_track(), 48_000, 1);
                while let Some(frame) = stream.next().await {
                    let loudest = frame.data.iter().map(|s| s.unsigned_abs()).max().unwrap_or(0);
                    if loudest > 2_000 {
                        return loudest;
                    }
                }
            }
        }
        0
    })
    .await
    .expect("bob heard alice in time");
    assert!(heard > 2_000);

    // Bob leaves and comes straight back, quicker than Alice looks: she
    // may never see him gone, but his new membership is a new join, and
    // he must have her key again or he hears nothing.
    call_b.leave().await.unwrap();
    let call_b = Call::join(&room(&b)).await.unwrap();
    // Alice's track is there already this time, or comes as an event.
    let mut events = call_b.events();
    let heard = tokio::time::timeout(Duration::from_secs(30), async {
        let track = loop {
            let existing = call_b.livekit().remote_participants().values().find_map(|p| {
                p.track_publications().values().find_map(|publication| match publication.track() {
                    Some(RemoteTrack::Audio(track)) => Some(track),
                    _ => None,
                })
            });
            if let Some(track) = existing {
                break track;
            }
            if let Ok(Ok(RoomEvent::TrackSubscribed { track: RemoteTrack::Audio(track), .. })) =
                tokio::time::timeout(Duration::from_millis(200), events.recv()).await
            {
                break track;
            }
        };
        let mut stream = NativeAudioStream::new(track.rtc_track(), 48_000, 1);
        while let Some(frame) = stream.next().await {
            let loudest = frame.data.iter().map(|s| s.unsigned_abs()).max().unwrap_or(0);
            if loudest > 2_000 {
                return loudest;
            }
        }
        0
    })
    .await
    .expect("bob heard alice again after rejoining");
    assert!(heard > 2_000);
    tone.abort();
    call_a.leave().await.unwrap();
    call_b.leave().await.unwrap();
}

/// Three in an encrypted call and one leaves: the others' keys move on, as
/// Element Call's do, so the one who left can't follow it, and those still
/// in it hear each other on the new key.
#[tokio::test(flavor = "multi_thread")]
async fn leaving_an_encrypted_call_changes_the_key() {
    use futures_util::StreamExt;
    use livekit::options::TrackPublishOptions;
    use livekit::prelude::{LocalAudioTrack, LocalTrack, RemoteTrack, RoomEvent, TrackSource};
    use livekit::webrtc::audio_frame::AudioFrame;
    use livekit::webrtc::audio_source::native::NativeAudioSource;
    use livekit::webrtc::audio_source::{AudioSourceOptions, RtcAudioSource};
    use livekit::webrtc::audio_stream::native::NativeAudioStream;
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::calls::{self, Call};

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "rotator").await;
    let bob = register(&hs, "stayer").await;
    let carol = register(&hs, "leaver").await;
    let others = [bob.user_id().unwrap().to_owned(), carol.user_id().unwrap().to_owned()];
    let room_id = create_room(&alice, "voice", false, &others).await;
    bob.join_room_by_id(&room_id).await.unwrap();
    carol.join_room_by_id(&room_id).await.unwrap();
    let alices = alice.get_room(&room_id).unwrap();
    alices.send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
        use matrix_sdk::ruma::events::StateEventType;
        let request = Request::new(room_id.clone(), StateEventType::RoomPowerLevels, String::new());
        let current = alice.send(request).await.unwrap();
        let mut levels: serde_json::Value = serde_json::from_str(current.event_or_content.get()).unwrap();
        levels["events"][calls::MEMBER_EVENT] = 0.into();
        alices.send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    }
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    let c = start(&hs, &localpart(&carol), &scratch_dir(), false).await;
    for s in [&a, &b, &c] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    }
    let room = |s: &Session| s.client().get_room(&room_id).unwrap();
    tokio::time::timeout(WAIT, async {
        for s in [&a, &b, &c] {
            while !room(s).latest_encryption_state().await.unwrap().is_encrypted() {
                tokio::time::sleep(Duration::from_millis(200)).await;
            }
        }
    })
    .await
    .expect("all see the room encrypted");

    let call_a = Call::join(&room(&a)).await.unwrap();
    let call_b = Call::join(&room(&b)).await.unwrap();
    let call_c = Call::join(&room(&c)).await.unwrap();
    tokio::time::timeout(WAIT, async {
        while call_a.participants().len() < 2 || call_b.participants().len() < 2 {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("everyone connected");
    // Long enough for every key to have gone round.
    tokio::time::sleep(Duration::from_secs(3)).await;
    assert_eq!(call_a.key_index(), 0, "nobody left yet");

    call_c.leave().await.unwrap();
    tokio::time::timeout(Duration::from_secs(30), async {
        while call_a.key_index() != 1 || call_b.key_index() != 1 {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("both moved to a new key");

    // Alice speaks now, on the new key.
    let source = NativeAudioSource::new(AudioSourceOptions::default(), 48_000, 1, 100);
    let track = LocalAudioTrack::create_audio_track("mic", RtcAudioSource::Native(source.clone()));
    let options = TrackPublishOptions { source: TrackSource::Microphone, ..Default::default() };
    let mut events = call_b.events();
    call_a.livekit().local_participant().publish_track(LocalTrack::Audio(track), options).await.unwrap();
    let tone = tokio::spawn(async move {
        let mut phase = 0f32;
        loop {
            let samples: Vec<i16> = (0..480)
                .map(|_| {
                    phase += 440.0 * std::f32::consts::TAU / 48_000.0;
                    (phase.sin() * 8_000.0) as i16
                })
                .collect();
            let frame = AudioFrame { data: samples.into(), sample_rate: 48_000, num_channels: 1, samples_per_channel: 480 };
            if source.capture_frame(&frame).await.is_err() {
                break;
            }
        }
    });
    let on_new_key = || {
        let cryptors = call_a.livekit().e2ee_manager().frame_cryptors();
        !cryptors.is_empty() && cryptors.values().all(|c| c.key_index() == 1)
    };
    tokio::time::timeout(WAIT, async {
        while !on_new_key() {
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
    })
    .await
    .expect("alice's microphone encrypts with the new key");

    // Bob hears her, well after the switch: loud frames only come through
    // decrypted.
    let heard = tokio::time::timeout(Duration::from_secs(30), async {
        while let Ok(event) = events.recv().await {
            if let RoomEvent::TrackSubscribed { track: RemoteTrack::Audio(track), .. } = event {
                let mut stream = NativeAudioStream::new(track.rtc_track(), 48_000, 1);
                let since = tokio::time::Instant::now();
                while let Some(frame) = stream.next().await {
                    let loudest = frame.data.iter().map(|s| s.unsigned_abs()).max().unwrap_or(0);
                    if loudest > 2_000 && since.elapsed() > Duration::from_secs(2) {
                        return loudest;
                    }
                }
            }
        }
        0
    })
    .await
    .expect("bob heard alice in time");
    assert!(heard > 2_000);
    assert!(on_new_key());
    tone.abort();

    call_a.leave().await.unwrap();
    call_b.leave().await.unwrap();
}

/// A camera shared in an encrypted call reaches the others as RGBA frames,
/// and only while they watch it.
#[tokio::test(flavor = "multi_thread")]
async fn video_in_a_call_is_seen_while_watched() {
    use livekit::options::TrackPublishOptions;
    use livekit::prelude::{LocalTrack, LocalVideoTrack, TrackSource};
    use livekit::webrtc::prelude::{I420Buffer, VideoFrame, VideoRotation};
    use livekit::webrtc::video_source::native::NativeVideoSource;
    use livekit::webrtc::video_source::{RtcVideoSource, VideoResolution};
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::calls::{self, Call};

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "camera").await;
    let bob = register(&hs, "viewer").await;
    let room_id = create_room(&alice, "video", false, &[bob.user_id().unwrap().to_owned()]).await;
    bob.join_room_by_id(&room_id).await.unwrap();
    let alices = alice.get_room(&room_id).unwrap();
    alices.send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
        use matrix_sdk::ruma::events::StateEventType;
        let request = Request::new(room_id.clone(), StateEventType::RoomPowerLevels, String::new());
        let current = alice.send(request).await.unwrap();
        let mut levels: serde_json::Value = serde_json::from_str(current.event_or_content.get()).unwrap();
        levels["events"][calls::MEMBER_EVENT] = 0.into();
        alices.send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    }
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    for s in [&a, &b] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    }
    let room = |s: &Session| s.client().get_room(&room_id).unwrap();
    tokio::time::timeout(WAIT, async {
        while !room(&a).latest_encryption_state().await.unwrap().is_encrypted()
            || !room(&b).latest_encryption_state().await.unwrap().is_encrypted()
        {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("both see the room encrypted");
    let call_a = Call::join(&room(&a)).await.unwrap();
    let call_b = Call::join(&room(&b)).await.unwrap();
    assert!(call_a.encrypted() && call_b.encrypted());

    // Alice's camera: solid red, 320×240.
    let source = NativeVideoSource::new(VideoResolution { width: 320, height: 240 }, false);
    let track = LocalVideoTrack::create_video_track("camera", RtcVideoSource::Native(source.clone()));
    let options = TrackPublishOptions { source: TrackSource::Camera, ..Default::default() };
    call_a.livekit().local_participant().publish_track(LocalTrack::Video(track), options).await.unwrap();
    let filming = tokio::spawn(async move {
        loop {
            let mut buffer = I420Buffer::new(320, 240);
            let (y, u, v) = buffer.data_mut();
            // BT.601 red.
            y.fill(81);
            u.fill(90);
            v.fill(240);
            source.capture_frame(&VideoFrame::new(VideoRotation::VideoRotation0, buffer));
            tokio::time::sleep(Duration::from_millis(66)).await;
        }
    });

    let video = tokio::time::timeout(WAIT, async {
        loop {
            if let Some(video) = call_b.videos().into_iter().next() {
                return video;
            }
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("bob sees alice's camera");
    assert!(!video.screen);
    assert_eq!(video.identity, calls::identity(alice.user_id().unwrap().as_str(), a.client().device_id().unwrap().as_str()));

    let publication = || {
        call_b
            .livekit()
            .remote_participants()
            .values()
            .flat_map(|p| p.track_publications().into_values())
            .find(|t| t.sid().to_string() == video.track_sid)
            .unwrap()
    };
    tokio::time::timeout(WAIT, async {
        while !publication().is_subscribed() {
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
    })
    .await
    .expect("subscribed");
    tokio::time::sleep(Duration::from_millis(300)).await;
    assert!(!publication().is_enabled(), "off until watched");

    let (frames, mut seen) = tokio::sync::mpsc::unbounded_channel();
    let watching = call_b.watch_video(&video.track_sid, move |frame| {
        let _ = frames.send(frame);
    });
    // Encrypted frames that weren't decrypted decode to garbage, if at all:
    // red means they were.
    let frame = tokio::time::timeout(Duration::from_secs(30), async {
        loop {
            let frame = seen.recv().await.expect("frames");
            let [r, g, b, a] = frame.pixel(frame.width / 2, frame.height / 2);
            if r > 200 && g < 60 && b < 60 && a == 255 {
                return frame;
            }
        }
    })
    .await
    .expect("bob sees red");
    assert!(frame.width > 0 && frame.rgba.len() == (frame.width * frame.height * 4) as usize);
    assert_eq!(frame.rotation, 0);

    // Not watched: turned off at the server.
    assert!(publication().is_enabled());
    drop(watching);
    assert!(!publication().is_enabled());

    filming.abort();
    call_a.leave().await.unwrap();
    call_b.leave().await.unwrap();
}

/// A screen shared beside a camera, as Discord's Go Live with the camera
/// on: both seen, the screen as one, and stopping it leaves the camera.
#[tokio::test(flavor = "multi_thread")]
async fn a_screen_is_shared_beside_the_camera() {
    use livekit::webrtc::prelude::{VideoFrame, VideoRotation};
    use miscord_core::calls::{self, Call};
    use miscord_core::camera::{self, Feed};

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "streamer").await;
    let bob = register(&hs, "viewer").await;
    let room_id = create_room(&alice, "stream", false, &[bob.user_id().unwrap().to_owned()]).await;
    bob.join_room_by_id(&room_id).await.unwrap();
    {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
        use matrix_sdk::ruma::events::StateEventType;
        let request = Request::new(room_id.clone(), StateEventType::RoomPowerLevels, String::new());
        let current = alice.send(request).await.unwrap();
        let mut levels: serde_json::Value = serde_json::from_str(current.event_or_content.get()).unwrap();
        levels["events"][calls::MEMBER_EVENT] = 0.into();
        let alices = alice.get_room(&room_id).unwrap();
        alices.send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    }
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    for s in [&a, &b] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    }
    let room = |s: &Session| s.client().get_room(&room_id).unwrap();
    let call_a = Call::join(&room(&a)).await.unwrap();
    let call_b = Call::join(&room(&b)).await.unwrap();

    // A red camera and a green screen, as the platform would push them.
    let pushing = |feed: &Feed, rgba: [u8; 4], width: u32, height: u32| {
        let feed = feed.clone();
        tokio::spawn(async move {
            let picture = rgba.repeat((width * height) as usize);
            loop {
                let buffer = camera::rgba_to_i420(&picture, width, height);
                feed.push(VideoFrame::new(VideoRotation::VideoRotation0, buffer));
                tokio::time::sleep(Duration::from_millis(66)).await;
            }
        })
    };
    let (camera_feed, screen_feed) = (Feed::default(), Feed::default());
    let filming = pushing(&camera_feed, [255, 0, 0, 255], 320, 240);
    let sharing = pushing(&screen_feed, [0, 255, 0, 255], 640, 360);
    tokio::time::sleep(Duration::from_millis(200)).await;
    call_a.send_camera(&camera_feed).await.unwrap();
    assert!(!call_a.sharing_screen());
    // The camera on for a while first, as is usual: the screen's track
    // joins one already negotiated.
    tokio::time::timeout(WAIT, async {
        while call_b.videos().is_empty() {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("bob sees alice's camera");
    tokio::time::sleep(Duration::from_secs(1)).await;
    call_a.share_screen(&screen_feed).await.unwrap();
    assert!(call_a.sharing_screen() && call_a.sending_camera());

    let videos = tokio::time::timeout(WAIT, async {
        loop {
            let videos = call_b.videos();
            if videos.len() == 2 {
                return videos;
            }
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("bob sees alice's camera and screen");
    let screen = videos.iter().find(|v| v.screen).expect("one is a screen").clone();
    assert_eq!(videos.iter().filter(|v| v.screen).count(), 1);
    let (frames, mut seen) = tokio::sync::mpsc::unbounded_channel();
    let watching = call_b.watch_video(&screen.track_sid, move |frame| {
        let _ = frames.send(frame);
    });
    tokio::time::timeout(Duration::from_secs(30), async {
        loop {
            let frame = seen.recv().await.expect("frames");
            let [r, g, b, _] = frame.pixel(frame.width / 2, frame.height / 2);
            if g > 200 && r < 60 && b < 60 {
                return;
            }
        }
    })
    .await
    .expect("bob sees the green screen");
    assert!(call_b.hearing_screen(&screen.identity), "its sound is heard while it's watched");
    drop(watching);
    assert!(!call_b.hearing_screen(&screen.identity), "and not once nobody watches");

    call_a.stop_screen().await;
    assert!(!call_a.sharing_screen() && call_a.sending_camera());
    tokio::time::timeout(WAIT, async {
        while call_b.videos().len() != 1 || call_b.videos()[0].screen {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("and sees the screen go, the camera staying");

    filming.abort();
    sharing.abort();
    call_a.leave().await.unwrap();
    call_b.leave().await.unwrap();
}

/// An app's sound with a shared screen: the others get it as the screen's
/// sound, apart from any voice, and it goes when it's stopped. Recorded
/// from a PulseAudio of its own (`MISCORD_TEST_PULSE`), never the desktop's.
#[tokio::test(flavor = "multi_thread")]
async fn an_apps_sound_goes_with_the_screen() {
    use futures_util::StreamExt;
    use libpulse_binding::sample::{Format, Spec};
    use libpulse_binding::stream::Direction;
    use libpulse_simple_binding::Simple;
    use livekit::prelude::{RemoteTrack, RoomEvent, TrackSource};
    use livekit::webrtc::audio_stream::native::NativeAudioStream;
    use miscord_core::audio::{FRAME, RATE};
    use miscord_core::audio_devices::AppSound;
    use miscord_core::calls::{self, Call};

    let hs = homeserver_or_skip!();
    let Ok(pulse) = std::env::var("MISCORD_TEST_PULSE") else {
        return println!("MISCORD_TEST_PULSE isn't set");
    };
    // Where the app's sound is recorded from.
    unsafe { std::env::set_var("PULSE_SERVER", &pulse) };
    let alice = register(&hs, "dj").await;
    let bob = register(&hs, "listener").await;
    let room_id = create_room(&alice, "music", false, &[bob.user_id().unwrap().to_owned()]).await;
    bob.join_room_by_id(&room_id).await.unwrap();
    {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
        use matrix_sdk::ruma::events::StateEventType;
        let request = Request::new(room_id.clone(), StateEventType::RoomPowerLevels, String::new());
        let current = alice.send(request).await.unwrap();
        let mut levels: serde_json::Value = serde_json::from_str(current.event_or_content.get()).unwrap();
        levels["events"][calls::MEMBER_EVENT] = 0.into();
        let alices = alice.get_room(&room_id).unwrap();
        alices.send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    }
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    for s in [&a, &b] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    }
    let room = |s: &Session| s.client().get_room(&room_id).unwrap();
    let call_a = Call::join(&room(&a)).await.unwrap();
    let call_b = Call::join(&room(&b)).await.unwrap();
    let mut events = call_b.events();

    // A music player playing 440 Hz.
    let playing = Arc::new(std::sync::atomic::AtomicBool::new(true));
    let player = {
        let (pulse, playing) = (pulse.clone(), playing.clone());
        std::thread::spawn(move || {
            let spec = Spec { format: Format::S16NE, channels: 1, rate: RATE };
            let simple = Simple::new(Some(&pulse), "Music player", Direction::Playback, None, "Music", &spec, None, None)
                .unwrap();
            let mut at = 0usize;
            while playing.load(std::sync::atomic::Ordering::SeqCst) {
                let bytes: Vec<u8> = (0..FRAME)
                    .flat_map(|i| {
                        let t = (at + i) as f32 / RATE as f32;
                        (((std::f32::consts::TAU * 440.0 * t).sin() * 8000.0) as i16).to_ne_bytes()
                    })
                    .collect();
                at += FRAME;
                simple.write(&bytes).unwrap();
            }
        })
    };
    tokio::time::sleep(Duration::from_millis(300)).await;
    call_a.share_screen_sound(Some(AppSound::App("Music player".into()))).await.unwrap();

    let track = tokio::time::timeout(WAIT, async {
        loop {
            if let Ok(RoomEvent::TrackSubscribed { track: RemoteTrack::Audio(track), publication, .. }) =
                events.recv().await
                && publication.source() == TrackSource::ScreenshareAudio
            {
                return track;
            }
        }
    })
    .await
    .expect("bob gets alice's screen's sound");
    // Strong at 440 Hz once it's flowing, as a Goertzel filter hears it.
    let strength = |samples: &[i16]| {
        let (mut re, mut im) = (0f32, 0f32);
        for (i, s) in samples.iter().enumerate() {
            let phase = std::f32::consts::TAU * 440.0 * i as f32 / RATE as f32;
            re += f32::from(*s) * phase.cos();
            im += f32::from(*s) * phase.sin();
        }
        2.0 * (re * re + im * im).sqrt() / samples.len() as f32 / f32::from(i16::MAX)
    };
    let mut stream = NativeAudioStream::new(track.rtc_track(), RATE as i32, 1);
    tokio::time::timeout(Duration::from_secs(30), async {
        let mut heard = Vec::new();
        while let Some(frame) = stream.next().await {
            heard.extend_from_slice(&frame.data);
            if heard.len() >= RATE as usize / 5 {
                if strength(&heard) > 0.1 {
                    return;
                }
                heard.clear();
            }
        }
        panic!("the sound stopped");
    })
    .await
    .expect("bob hears the music");

    call_a.stop_screen_sound().await;
    tokio::time::timeout(WAIT, async {
        loop {
            if let Ok(RoomEvent::TrackUnpublished { publication, .. }) = events.recv().await
                && publication.source() == TrackSource::ScreenshareAudio
            {
                return;
            }
        }
    })
    .await
    .expect("and it goes when stopped");

    playing.store(false, std::sync::atomic::Ordering::SeqCst);
    player.join().unwrap();
    call_a.leave().await.unwrap();
    call_b.leave().await.unwrap();
}

/// Our camera, sent from its feed: the others see it, and see it go when
/// it's turned off.
#[tokio::test(flavor = "multi_thread")]
async fn our_camera_is_sent_and_taken_back() {
    use livekit::webrtc::prelude::{VideoFrame, VideoRotation};
    use miscord_core::calls::{self, Call};
    use miscord_core::camera::{self, Feed};

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "filmer").await;
    let bob = register(&hs, "watcher").await;
    let room_id = create_room(&alice, "camera", false, &[bob.user_id().unwrap().to_owned()]).await;
    bob.join_room_by_id(&room_id).await.unwrap();
    {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
        use matrix_sdk::ruma::events::StateEventType;
        let request = Request::new(room_id.clone(), StateEventType::RoomPowerLevels, String::new());
        let current = alice.send(request).await.unwrap();
        let mut levels: serde_json::Value = serde_json::from_str(current.event_or_content.get()).unwrap();
        levels["events"][calls::MEMBER_EVENT] = 0.into();
        let alices = alice.get_room(&room_id).unwrap();
        alices.send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    }
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    for s in [&a, &b] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    }
    let room = |s: &Session| s.client().get_room(&room_id).unwrap();
    let call_a = Call::join(&room(&a)).await.unwrap();
    let call_b = Call::join(&room(&b)).await.unwrap();

    // A red camera, as the platform's capture would push it.
    let feed = Feed::default();
    let pushing = feed.clone();
    let filming = tokio::spawn(async move {
        let red = [255u8, 0, 0, 255].repeat(320 * 240);
        loop {
            pushing.push(VideoFrame::new(VideoRotation::VideoRotation0, camera::rgba_to_i420(&red, 320, 240)));
            tokio::time::sleep(Duration::from_millis(66)).await;
        }
    });
    tokio::time::sleep(Duration::from_millis(200)).await;
    assert!(!call_a.sending_camera());
    call_a.send_camera(&feed).await.unwrap();
    assert!(call_a.sending_camera());

    let video = tokio::time::timeout(WAIT, async {
        loop {
            if let Some(video) = call_b.videos().into_iter().next() {
                return video;
            }
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("bob sees alice's camera");
    assert!(!video.screen);
    let (frames, mut seen) = tokio::sync::mpsc::unbounded_channel();
    let watching = call_b.watch_video(&video.track_sid, move |frame| {
        let _ = frames.send(frame);
    });
    tokio::time::timeout(Duration::from_secs(30), async {
        loop {
            let frame = seen.recv().await.expect("frames");
            let [r, g, b, _] = frame.pixel(frame.width / 2, frame.height / 2);
            if r > 200 && g < 60 && b < 60 {
                return;
            }
        }
    })
    .await
    .expect("bob sees red");
    drop(watching);

    call_a.stop_camera().await;
    assert!(!call_a.sending_camera());
    tokio::time::timeout(WAIT, async {
        while !call_b.videos().is_empty() {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("and sees it go");

    filming.abort();
    call_a.leave().await.unwrap();
    call_b.leave().await.unwrap();
}

/// Someone not in an encrypted call still sees who's speaking in it, as
/// Discord's sidebar shows, without showing up in it or hearing it.
#[tokio::test(flavor = "multi_thread")]
async fn speaking_shows_to_those_not_in_the_call() {
    use livekit::options::TrackPublishOptions;
    use livekit::prelude::{LocalAudioTrack, LocalTrack, TrackSource};
    use livekit::webrtc::audio_frame::AudioFrame;
    use livekit::webrtc::audio_source::native::NativeAudioSource;
    use livekit::webrtc::audio_source::{AudioSourceOptions, RtcAudioSource};
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::calls::{self, Call};

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "speaker").await;
    let bob = register(&hs, "onlooker").await;
    let room_id = create_room(&alice, "voice", false, &[bob.user_id().unwrap().to_owned()]).await;
    bob.join_room_by_id(&room_id).await.unwrap();
    let alices = alice.get_room(&room_id).unwrap();
    alices.send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
        use matrix_sdk::ruma::events::StateEventType;
        let request = Request::new(room_id.clone(), StateEventType::RoomPowerLevels, String::new());
        let current = alice.send(request).await.unwrap();
        let mut levels: serde_json::Value = serde_json::from_str(current.event_or_content.get()).unwrap();
        levels["events"][calls::MEMBER_EVENT] = 0.into();
        alices.send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    }
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    for s in [&a, &b] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    }
    let room = |s: &Session| s.client().get_room(&room_id).unwrap();
    tokio::time::timeout(WAIT, async {
        while !room(&a).latest_encryption_state().await.unwrap().is_encrypted() {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("alice sees the room encrypted");
    let call = Call::join(&room(&a)).await.unwrap();
    assert!(call.encrypted());

    b.listen_to_calls(&[room_id.to_string()]).await;
    let mut speakers = b.call_speakers();
    assert!(speakers.borrow().is_empty(), "nobody's speaking yet");

    let source = NativeAudioSource::new(AudioSourceOptions::default(), 48_000, 1, 100);
    let track = LocalAudioTrack::create_audio_track("mic", RtcAudioSource::Native(source.clone()));
    let options = TrackPublishOptions { source: TrackSource::Microphone, ..Default::default() };
    call.livekit().local_participant().publish_track(LocalTrack::Audio(track), options).await.unwrap();
    let speak = |loud: bool| {
        let source = source.clone();
        tokio::spawn(async move {
            let mut phase = 0f32;
            loop {
                let samples: Vec<i16> = (0..480)
                    .map(|_| {
                        phase += 440.0 * std::f32::consts::TAU / 48_000.0;
                        if loud { (phase.sin() * 12_000.0) as i16 } else { 0 }
                    })
                    .collect();
                let frame =
                    AudioFrame { data: samples.into(), sample_rate: 48_000, num_channels: 1, samples_per_channel: 480 };
                if source.capture_frame(&frame).await.is_err() {
                    break;
                }
            }
        })
    };
    let talking = speak(true);
    let alice_id = alice.user_id().unwrap().to_string();
    tokio::time::timeout(
        Duration::from_secs(30),
        speakers.wait_for(|s| s.get(room_id.as_str()).is_some_and(|users| users == std::slice::from_ref(&alice_id))),
    )
    .await
    .expect("bob sees alice speaking")
    .unwrap();
    assert!(call.participants().is_empty(), "bob isn't in alice's call: {:?}", call.participants());
    assert!(calls::members(&room(&a)).await.len() == 1, "nor in its memberships");

    talking.abort();
    let quiet = speak(false);
    tokio::time::timeout(Duration::from_secs(30), speakers.wait_for(|s| !s.contains_key(room_id.as_str())))
        .await
        .expect("and stop")
        .unwrap();
    quiet.abort();

    b.listen_to_calls(&[]).await;
    call.leave().await.unwrap();
}

/// Answered on the phone while the desktop's in the call: the call moves
/// there, and the desktop is told to go; the phone, in later, isn't.
#[tokio::test(flavor = "multi_thread")]
async fn a_call_moves_to_our_device_that_joins_it() {
    let hs = homeserver_or_skip!();
    let me = register(&hs, "mover").await;
    let friend = register(&hs, "stayer").await;
    let friend_id = friend.user_id().unwrap().to_string();
    let desktop = start(&hs, &localpart(&me), &scratch_dir(), false).await;
    let f = start(&hs, &localpart(&friend), &scratch_dir(), false).await;
    let dm = desktop.start_dm(std::slice::from_ref(&friend_id)).await.unwrap();
    wait_for(&f, "the invite", |list| list.invites.iter().any(|r| r.room_id == dm)).await;
    f.accept_invite(&dm).await.unwrap();
    wait_for(&desktop, "the friend in the DM", |list| list.direct_messages.iter().any(|r| r.room_id == dm)).await;
    let phone = start(&hs, &localpart(&me), &scratch_dir(), false).await;
    wait_for(&phone, "the DM on the phone", |list| list.direct_messages.iter().any(|r| r.room_id == dm)).await;

    let on_desktop = desktop.join_call(&dm).await.unwrap();
    let with_friend = f.join_call(&dm).await.unwrap();
    tokio::time::sleep(Duration::from_secs(2)).await;
    assert!(!on_desktop.moved(), "the friend joining moves nothing");

    let on_phone = phone.join_call(&dm).await.unwrap();
    tokio::time::timeout(WAIT, async {
        while !on_desktop.moved() {
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
    })
    .await
    .expect("the desktop hears the call moved to the phone");
    on_desktop.leave().await.unwrap();
    tokio::time::sleep(Duration::from_secs(2)).await;
    assert!(!on_phone.moved(), "the phone, which joined later, stays");
    assert!(!with_friend.moved());
    on_phone.leave().await.unwrap();
    with_friend.leave().await.unwrap();
}

/// Our delayed leave going out while we're still connected (away longer
/// than its delay: a network drop, a suspend) puts our membership back, so
/// the others see us in the call and share their keys with us again.
#[tokio::test(flavor = "multi_thread")]
async fn a_call_membership_taken_back_while_connected_comes_back() {
    use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
    use matrix_sdk::ruma::events::StateEventType;
    use miscord_core::calls;

    let hs = homeserver_or_skip!();
    let me = register(&hs, "dropped").await;
    let friend = register(&hs, "stays").await;
    let friend_id = friend.user_id().unwrap().to_string();
    let a = start(&hs, &localpart(&me), &scratch_dir(), false).await;
    let f = start(&hs, &localpart(&friend), &scratch_dir(), false).await;
    let dm = a.start_dm(std::slice::from_ref(&friend_id)).await.unwrap();
    wait_for(&f, "the invite", |list| list.invites.iter().any(|r| r.room_id == dm)).await;
    f.accept_invite(&dm).await.unwrap();
    let call = a.join_call(&dm).await.unwrap();
    let state_key = calls::state_key(me.user_id().unwrap(), a.client().device_id().unwrap().as_str());
    let room_id: OwnedRoomId = dm.as_str().try_into().unwrap();
    let ours = || async {
        let request = Request::new(room_id.clone(), StateEventType::from(calls::MEMBER_EVENT), state_key.clone());
        let got = friend.send(request).await.unwrap();
        let content: serde_json::Value = serde_json::from_str(got.event_or_content.get()).unwrap();
        content.get("application").is_some()
    };
    assert!(ours().await, "in the call");

    // The homeserver sends our leave now, as it would had we been away.
    let token = a.client().access_token().unwrap();
    let http = matrix_sdk::reqwest::Client::new();
    let base = format!("{}/_matrix/client/unstable/org.matrix.msc4140/delayed_events", hs.trim_end_matches('/'));
    let listed = http.get(&base).bearer_auth(&token).send().await.unwrap().bytes().await.unwrap();
    let listed: serde_json::Value = serde_json::from_slice(&listed).unwrap();
    let id = listed["delayed_events"][0]["delay_id"].as_str().expect("our delayed leave").to_owned();
    let sent = http
        .post(format!("{base}/{id}"))
        .bearer_auth(&token)
        .header("Content-Type", "application/json")
        .body(r#"{"action":"send"}"#)
        .send()
        .await
        .unwrap();
    assert!(sent.status().is_success(), "{}", sent.status());
    assert!(!ours().await, "the leave went out");

    tokio::time::timeout(WAIT, async {
        while !ours().await {
            tokio::time::sleep(Duration::from_millis(500)).await;
        }
    })
    .await
    .expect("our membership comes back while we're connected");
    call.leave().await.unwrap();
    assert!(!ours().await, "and is taken back on leaving");
}

/// Starting a call in a DM rings the other person until they answer,
/// decline, or the caller gives up; a declined call doesn't ring again.
#[tokio::test(flavor = "multi_thread")]
async fn a_dm_call_rings_the_other_person() {
    use miscord_core::calls::Ring;
    use std::collections::BTreeMap;

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "ringer").await;
    let bob = register(&hs, "ringee").await;
    let bob_id = bob.user_id().unwrap().to_string();
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    let dm = a.start_dm(std::slice::from_ref(&bob_id)).await.unwrap();
    wait_for(&b, "the invite", |list| list.invites.iter().any(|r| r.room_id == dm)).await;
    b.accept_invite(&dm).await.unwrap();
    wait_for(&a, "bob in the DM", |list| list.direct_messages.iter().any(|r| r.room_id == dm)).await;
    wait_for(&b, "the DM", |list| list.direct_messages.iter().any(|r| r.room_id == dm)).await;
    let room_id = <&matrix_sdk::ruma::RoomId>::try_from(dm.as_str()).unwrap();
    tokio::time::timeout(WAIT, async {
        while !a.client().get_room(room_id).unwrap().is_direct().await.unwrap_or(false) {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("alice sees a DM");

    let mut rings = b.rings();
    let ringing = |rings: &BTreeMap<String, Ring>| rings.get(&dm).is_some_and(|r| r.caller == alice.user_id().unwrap().as_str());

    // Declined: it stops, and its other form doesn't bring it back.
    let call = a.join_call(&dm).await.unwrap();
    tokio::time::timeout(WAIT, rings.wait_for(ringing)).await.expect("bob's phone rings").unwrap();
    assert!(rings.borrow()[&dm].event_id.is_some(), "the newer form, which can be declined");
    assert!(!rings.borrow()[&dm].video, "a voice call");
    b.decline_call(&dm).await.unwrap();
    assert!(!rings.borrow().contains_key(&dm));
    tokio::time::sleep(Duration::from_secs(2)).await;
    assert!(!rings.borrow().contains_key(&dm), "still quiet");
    call.leave().await.unwrap();

    // Called again later and answered: answering stops it.
    tokio::time::timeout(WAIT, async {
        while !miscord_core::calls::members(&a.client().get_room(room_id).unwrap()).await.is_empty() {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("the first call's over");
    // The declined ring's quiet runs out with its lifetime.
    tokio::time::sleep(Duration::from_secs(30)).await;
    let call = a.join_call_for(&dm, true, false).await.unwrap();
    tokio::time::timeout(WAIT, rings.wait_for(ringing)).await.expect("rings again").unwrap();
    assert!(rings.borrow()[&dm].video, "a video call says so");
    let answered = b.join_call(&dm).await.unwrap();
    assert!(!rings.borrow().contains_key(&dm));
    answered.leave().await.unwrap();
    call.leave().await.unwrap();
}

/// A call ringing us while Miscord is closed: the push's background check
/// finds it, rather than a "Started a call" message, and its notification's
/// Decline reaches the caller from a process that never saw the ring.
#[tokio::test(flavor = "multi_thread")]
async fn a_background_check_finds_a_call_ringing_us() {
    let hs = homeserver_or_skip!();
    let alice = register(&hs, "bgringer").await;
    let bob = register(&hs, "bgringee").await;
    let bob_id = bob.user_id().unwrap().to_string();
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let dir = scratch_dir();
    let (b, secret) = Session::login(&dir, &hs, &localpart(&bob), PASSWORD, None).await.unwrap();
    let b = Arc::new(b);
    let syncing = b.clone();
    let task = tokio::spawn(async move { syncing.sync(|_| {}).await });
    let dm = a.start_dm(std::slice::from_ref(&bob_id)).await.unwrap();
    wait_for(&b, "the invite", |list| list.invites.iter().any(|r| r.room_id == dm)).await;
    b.accept_invite(&dm).await.unwrap();
    wait_for(&a, "bob in the DM", |list| list.direct_messages.iter().any(|r| r.room_id == dm)).await;
    wait_for(&b, "the DM", |list| list.direct_messages.iter().any(|r| r.room_id == dm)).await;
    let room_id = <&matrix_sdk::ruma::RoomId>::try_from(dm.as_str()).unwrap();
    tokio::time::timeout(WAIT, async {
        while !a.client().get_room(room_id).unwrap().is_direct().await.unwrap_or(false) {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("alice sees a DM");
    task.abort();
    let _ = task.await;
    drop(b);

    // Closed: a fresh process, woken by the push.
    let b = Session::restore(&dir, &secret, None).await.unwrap();
    assert!(b.background_check(Duration::from_secs(20)).await.unwrap().iter().all(|n| n.room_id != dm));
    assert!(b.ringing().is_empty());
    let call = a.join_call(&dm).await.unwrap();
    let found = rung(&b).await;
    let rings = b.ringing();
    assert_eq!(rings.len(), 1, "{rings:?}");
    assert_eq!((rings[0].room_id.as_str(), rings[0].caller.as_str()), (dm.as_str(), alice.user_id().unwrap().as_str()));
    let event_id = rings[0].event_id.clone().expect("the newer form, which can be declined");
    assert!(
        found.iter().all(|n| !(n.room_id == dm && n.body == "Started a call")),
        "it rings rather than saying it started: {found:?}"
    );

    // Declined from the notification.
    b.decline_ring(&dm, &event_id).await.unwrap();
    assert!(b.ringing().is_empty());
    // Alice's side hears of it, as a decline of that ring.
    let room = a.client().get_room(room_id).unwrap();
    tokio::time::timeout(WAIT, async {
        loop {
            let page = room.messages(matrix_sdk::room::MessagesOptions::backward()).await.unwrap();
            let declines = page.chunk.iter().any(|e| {
                let json: serde_json::Value = e.raw().deserialize_as().unwrap();
                json["type"] == "org.matrix.msc4310.rtc.decline"
                    && json["content"]["m.relates_to"]["event_id"] == event_id.as_str()
            });
            if declines {
                break;
            }
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    })
    .await
    .expect("alice hears it was declined");
    call.leave().await.unwrap();
}

/// Out of office: someone who messages us in a DM while we're away gets
/// one reply saying so, sent by our running Miscord, and no more after.
#[tokio::test(flavor = "multi_thread")]
async fn a_dm_while_we_are_away_gets_one_reply() {
    use matrix_sdk::room::MessagesOptions;
    use matrix_sdk::ruma::events::room::message::RoomMessageEventContent;
    use miscord_core::out_of_office::{self, Away, MARK};

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "awayone").await;
    let bob = register(&hs, "asker").await;
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let mut request = CreateRoom::new();
    request.is_direct = true;
    request.invite = vec![bob.user_id().unwrap().to_owned()];
    let room = a.client().create_room(request).await.unwrap();
    room.set_is_direct(true).await.unwrap();
    let room_id = room.room_id().to_owned();
    bob.join_room_by_id(&room_id).await.unwrap();
    let dm = room_id.to_string();
    wait_for(&a, "bob in the DM", |list| list.direct_messages.iter().any(|r| r.room_id == dm)).await;
    tokio::time::timeout(WAIT, async {
        while !a.client().get_room(&room_id).unwrap().is_direct().await.unwrap_or(false) {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("alice sees a DM");

    let since = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap().as_millis() as u64;
    out_of_office::set(a.client(), Some(Away { message: "Away until Monday".into(), since_ms: since, until_ms: None }))
        .await
        .unwrap();
    // Every device hears it with the next sync.
    tokio::time::timeout(WAIT, async {
        while out_of_office::get(a.client()).await.is_none() {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("the account says alice is away");
    assert_eq!(out_of_office::get(a.client()).await.map(|w| w.message).as_deref(), Some("Away until Monday"));
    let bobs = bob.get_room(&room_id).unwrap();
    let replies = || async {
        let page = bobs.messages(MessagesOptions::backward()).await.unwrap();
        page.chunk
            .iter()
            .filter_map(|e| serde_json::from_str::<serde_json::Value>(e.raw().json().get()).ok())
            .filter(|j| j["sender"] == alice.user_id().unwrap().as_str() && j["content"].get(MARK).is_some())
            .map(|j| j["content"]["body"].as_str().unwrap_or_default().to_owned())
            .collect::<Vec<_>>()
    };
    bobs.send(RoomMessageEventContent::text_plain("are you there?")).await.unwrap();
    tokio::time::timeout(WAIT, async {
        while replies().await.is_empty() {
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    })
    .await
    .expect("bob is told alice is away");
    bobs.send(RoomMessageEventContent::text_plain("hello?")).await.unwrap();
    tokio::time::sleep(Duration::from_secs(3)).await;
    assert_eq!(replies().await, vec!["Away until Monday".to_owned()], "once, not for every message");

    // Back: nothing more is said.
    out_of_office::set(a.client(), None).await.unwrap();
    tokio::time::timeout(WAIT, async {
        while out_of_office::get(a.client()).await.is_some() {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("the account says alice is back");
    bobs.send(RoomMessageEventContent::text_plain("ok")).await.unwrap();
    tokio::time::sleep(Duration::from_secs(2)).await;
    assert_eq!(replies().await.len(), 1);
}

/// A ring in an unencrypted DM notifies through the homeserver's default
/// push rules (it mentions the room, which both people in a DM may), so a
/// closed phone gets a push for it as in an encrypted DM.
#[tokio::test(flavor = "multi_thread")]
async fn a_ring_in_an_unencrypted_dm_pushes() {
    use matrix_sdk::ruma::api::client::push::get_notifications;
    use matrix_sdk::ruma::api::client::room::create_room::v3::RoomPreset;

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "plainringer").await;
    let bob = register(&hs, "plainringee").await;
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    // As another app might make it.
    let mut request = CreateRoom::new();
    request.is_direct = true;
    request.preset = Some(RoomPreset::TrustedPrivateChat);
    request.invite = vec![bob.user_id().unwrap().to_owned()];
    let room = a.client().create_room(request).await.unwrap();
    room.set_is_direct(true).await.unwrap();
    let room_id = room.room_id().to_owned();
    bob.join_room_by_id(&room_id).await.unwrap();
    let dm = room_id.to_string();
    wait_for(&a, "bob in the DM", |list| list.direct_messages.iter().any(|r| r.room_id == dm)).await;
    tokio::time::timeout(WAIT, async {
        while !a.client().get_room(&room_id).unwrap().is_direct().await.unwrap_or(false) {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("alice sees a DM");
    assert!(!a.client().get_room(&room_id).unwrap().encryption_state().is_encrypted());

    let call = a.join_call(room_id.as_str()).await.unwrap();
    tokio::time::timeout(WAIT, async {
        loop {
            let notifications = bob.send(get_notifications::v3::Request::new()).await.unwrap().notifications;
            let rung = notifications.iter().any(|n| {
                n.room_id == room_id
                    && n.event.get_field::<String>("type").ok().flatten().as_deref() == Some(miscord_core::calls::RING_EVENT)
            });
            if rung {
                break;
            }
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    })
    .await
    .expect("bob's homeserver notifies him of the ring");
    call.leave().await.unwrap();
}

/// Checks as a push would until the ring, which the call sends just after
/// joining, has come; what the checks would have notified.
async fn rung(session: &Session) -> Vec<miscord_core::notifications::MessageNotification> {
    tokio::time::timeout(WAIT, async {
        let mut found = Vec::new();
        while session.ringing().is_empty() {
            found.extend(session.background_check(Duration::from_secs(5)).await.unwrap());
        }
        found
    })
    .await
    .expect("it rings")
}

/// While a closed Miscord rings for a call, it syncs on, and stops the
/// ring at once when the caller hangs up, or when we decline on another
/// device, rather than ringing out.
#[tokio::test(flavor = "multi_thread")]
async fn a_ring_while_closed_stops_when_the_call_does() {
    let hs = homeserver_or_skip!();
    let alice = register(&hs, "hangupper").await;
    let bob = register(&hs, "hungupon").await;
    let bob_id = bob.user_id().unwrap().to_string();
    let a = start(&hs, &localpart(&alice), &trusting_dir(), false).await;
    let dir = trusting_dir();
    let (b, secret) = Session::login(&dir, &hs, &localpart(&bob), PASSWORD, None).await.unwrap();
    let b = Arc::new(b);
    let syncing = b.clone();
    let task = tokio::spawn(async move { syncing.sync(|_| {}).await });
    let dm = a.start_dm(std::slice::from_ref(&bob_id)).await.unwrap();
    wait_for(&b, "the invite", |list| list.invites.iter().any(|r| r.room_id == dm)).await;
    b.accept_invite(&dm).await.unwrap();
    wait_for(&a, "bob in the DM", |list| list.direct_messages.iter().any(|r| r.room_id == dm)).await;
    let room_id = <&matrix_sdk::ruma::RoomId>::try_from(dm.as_str()).unwrap();
    tokio::time::timeout(WAIT, async {
        while !a.client().get_room(room_id).unwrap().is_direct().await.unwrap_or(false) {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("alice sees a DM");
    task.abort();
    let _ = task.await;
    drop(b);
    // Bob's phone, closed, and his laptop, open.
    let phone = Arc::new(Session::restore(&dir, &secret, None).await.unwrap());
    phone.background_check(Duration::from_secs(20)).await.unwrap();
    let laptop = start(&hs, &localpart(&bob), &trusting_dir(), false).await;
    wait_for(&laptop, "the DM", |list| list.direct_messages.iter().any(|r| r.room_id == dm)).await;

    // Alice hangs up while it rings.
    let call = a.join_call(&dm).await.unwrap();
    rung(&phone).await;
    let ended = Arc::new(std::sync::Mutex::new(Vec::new()));
    let started = tokio::time::Instant::now();
    let following = {
        let ended = ended.clone();
        async { phone.follow_rings(move |room| ended.lock().unwrap().push(room)).await.unwrap() }
    };
    let hang_up = async {
        tokio::time::sleep(Duration::from_secs(4)).await;
        call.leave().await.unwrap();
    };
    // A message meanwhile, and its push: that sync brings it.
    let message = async {
        tokio::time::sleep(Duration::from_secs(1)).await;
        let text = matrix_sdk::ruma::events::room::message::RoomMessageEventContent::text_plain("pick up!");
        a.client().get_room(room_id).unwrap().send(text).await.unwrap();
        phone.background_check(Duration::from_secs(20)).await.unwrap()
    };
    let ((), (), found) = tokio::join!(following, hang_up, message);
    assert!(found.iter().any(|n| n.body == "pick up!"), "{found:?}");
    assert_eq!(*ended.lock().unwrap(), vec![dm.clone()]);
    assert!(started.elapsed() < Duration::from_secs(20), "stopped with the call, not rung out: {:?}", started.elapsed());

    // Declined on the laptop while it rings.
    let call = a.join_call(&dm).await.unwrap();
    rung(&phone).await;
    let rings = phone.ringing();
    assert_eq!(rings.len(), 1, "{rings:?}");
    let event_id = rings[0].event_id.clone().unwrap();
    ended.lock().unwrap().clear();
    let started = tokio::time::Instant::now();
    let following = {
        let ended = ended.clone();
        async { phone.follow_rings(move |room| ended.lock().unwrap().push(room)).await.unwrap() }
    };
    let decline = async {
        tokio::time::sleep(Duration::from_secs(2)).await;
        laptop.decline_ring(&dm, &event_id).await.unwrap();
    };
    tokio::join!(following, decline);
    assert_eq!(*ended.lock().unwrap(), vec![dm.clone()]);
    assert!(started.elapsed() < Duration::from_secs(20), "stopped with the decline: {:?}", started.elapsed());
    call.leave().await.unwrap();

    // Called straight back, which rings though the last was declined;
    // and Miscord opened while it rings: the app's sync takes over, on the
    // same session, and goes on.
    let call = a.join_call(&dm).await.unwrap();
    rung(&phone).await;
    let started = tokio::time::Instant::now();
    let following = async { phone.follow_rings(|_| {}).await.unwrap() };
    // Yields the app's sync task itself, to see it carry on afterwards.
    #[allow(clippy::async_yields_async)]
    let opened = async {
        tokio::time::sleep(Duration::from_secs(1)).await;
        let app = phone.clone();
        tokio::spawn(async move { app.sync(|_| {}).await })
    };
    let ((), app) = tokio::join!(following, opened);
    assert!(started.elapsed() < Duration::from_secs(10), "made way for the app: {:?}", started.elapsed());
    tokio::time::sleep(Duration::from_secs(3)).await;
    assert!(!app.is_finished(), "the app's sync goes on");
    app.abort();
    call.leave().await.unwrap();
}

/// A new session asks an old one to verify it: both show the same seven
/// emoji, both say they match, and the new one is verified.
#[tokio::test(flavor = "multi_thread")]
async fn a_new_session_is_verified_by_comparing_emoji() {
    use futures_util::StreamExt;
    use miscord_core::verification::Step;

    let hs = homeserver_or_skip!();
    let user = register(&hs, "twodevices").await;
    let name = localpart(&user);
    let old = start(&hs, &name, &scratch_dir(), false).await;
    // The first session sets up cross-signing; give it a moment.
    tokio::time::timeout(WAIT, async {
        let mut security = Box::pin(old.security());
        while let Some(s) = security.next().await {
            if s.verified {
                break;
            }
        }
    })
    .await
    .expect("the first session is verified by setting up cross-signing");
    let new = start(&hs, &name, &scratch_dir(), false).await;
    let mut asked = old.verification_requests();
    // Each knows the other's keys, as by the time someone taps Verify.
    for (session, other) in [(&new, &old), (&old, &new)] {
        let device = other.client().device_id().unwrap().to_owned();
        tokio::time::timeout(WAIT, async {
            while session.client().encryption().get_device(user.user_id().unwrap(), &device).await.unwrap().is_none() {
                tokio::time::sleep(Duration::from_millis(300)).await;
            }
        })
        .await
        .expect("both sessions know each other");
    }

    // Retried: the new session may not know the old one's keys at first.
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
    tokio::time::timeout(WAIT, asked.wait_for(Option::is_some)).await.expect("the old session is asked").unwrap();
    let theirs = asked.borrow().clone().unwrap();
    assert!(theirs.is_self_verification());
    assert_eq!(*theirs.steps().borrow(), Step::Incoming);
    theirs.accept().await.unwrap();

    let emoji = |v: &miscord_core::verification::Verification| {
        let mut steps = v.steps();
        async move {
            let step = tokio::time::timeout(WAIT, steps.wait_for(|s| matches!(s, Step::Emojis(_))))
                .await
                .expect("emoji to compare")
                .unwrap()
                .clone();
            match step {
                Step::Emojis(e) => e,
                _ => unreachable!(),
            }
        }
    };
    let (mine, others) = tokio::join!(emoji(&ours), emoji(&theirs));
    assert_eq!(mine.len(), 7);
    assert_eq!(mine, others, "both sides show the same");

    ours.confirm().await.unwrap();
    theirs.confirm().await.unwrap();
    for v in [&ours, &theirs] {
        tokio::time::timeout(WAIT, v.steps().wait_for(|s| *s == Step::Done)).await.expect("done").unwrap();
    }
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

/// Verifying someone else: the request goes into the DM, they accept, both
/// compare the same emoji, and each then shows the other verified.
#[tokio::test(flavor = "multi_thread")]
async fn verifying_someone_through_a_dm() {
    use futures_util::StreamExt;
    use miscord_core::verification::Step;

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "verifier").await;
    let bob = register(&hs, "verifiee").await;
    let bob_id = bob.user_id().unwrap().to_string();
    let alice_id = alice.user_id().unwrap().to_string();
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    for s in [&a, &b] {
        tokio::time::timeout(WAIT, async {
            let mut security = Box::pin(s.security());
            while let Some(state) = security.next().await {
                if state.verified {
                    break;
                }
            }
        })
        .await
        .expect("cross-signing set up");
    }
    let dm = a.start_dm(std::slice::from_ref(&bob_id)).await.unwrap();
    wait_for(&b, "the invite", |list| list.invites.iter().any(|r| r.room_id == dm)).await;
    b.accept_invite(&dm).await.unwrap();
    wait_for(&a, "bob in the DM", |list| list.direct_messages.iter().any(|r| r.room_id == dm)).await;
    // Each has the other's identity, as by the time someone verifies.
    for (s, other) in [(&a, &bob_id), (&b, &alice_id)] {
        tokio::time::timeout(WAIT, async {
            while s.user_verified(other).await.unwrap().is_none() {
                tokio::time::sleep(Duration::from_millis(300)).await;
            }
        })
        .await
        .expect("identities known");
    }
    assert_eq!(a.user_verified(&bob_id).await.unwrap(), Some(false));

    let mut asked = b.verification_requests();
    let ours = a.verify_user(&bob_id).await.unwrap();
    tokio::time::timeout(WAIT, asked.wait_for(Option::is_some)).await.expect("bob is asked").unwrap();
    let theirs = asked.borrow().clone().unwrap();
    assert!(!theirs.is_self_verification());
    assert_eq!(theirs.other_user(), alice_id);
    // Its card in the DM picks up the same one, not a second walking it.
    let flow = theirs.flow_id();
    let picked_up = b.resume_verification(&alice_id, &flow).await.unwrap().expect("still going");
    assert_eq!(picked_up.flow_id(), flow);
    picked_up.accept().await.unwrap();

    let emoji = |v: &miscord_core::verification::Verification| {
        let mut steps = v.steps();
        async move {
            match tokio::time::timeout(WAIT, steps.wait_for(|s| matches!(s, Step::Emojis(_))))
                .await
                .expect("emoji to compare")
                .unwrap()
                .clone()
            {
                Step::Emojis(e) => e,
                _ => unreachable!(),
            }
        }
    };
    let (mine, others) = tokio::join!(emoji(&ours), emoji(&theirs));
    assert_eq!(mine, others);
    ours.confirm().await.unwrap();
    theirs.confirm().await.unwrap();
    for v in [&ours, &theirs] {
        tokio::time::timeout(WAIT, v.steps().wait_for(|s| *s == Step::Done)).await.expect("done").unwrap();
    }
    // The signatures go up just after.
    for (s, other) in [(&a, &bob_id), (&b, &alice_id)] {
        tokio::time::timeout(WAIT, async {
            while s.user_verified(other).await.unwrap() != Some(true) {
                tokio::time::sleep(Duration::from_millis(200)).await;
            }
        })
        .await
        .expect("each shows the other verified");
    }
    assert!(b.resume_verification(&alice_id, &flow).await.unwrap().is_none(), "over: nothing to pick up");
}

/// Two people with cross-signing and a DM, each knowing the other's
/// identity: ready to verify.
async fn two_in_a_dm(hs: &str, first: &str, second: &str) -> (Arc<Session>, Arc<Session>, String, String) {
    use futures_util::StreamExt;
    let alice = register(hs, first).await;
    let bob = register(hs, second).await;
    let bob_id = bob.user_id().unwrap().to_string();
    let alice_id = alice.user_id().unwrap().to_string();
    let a = start(hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(hs, &localpart(&bob), &scratch_dir(), false).await;
    for s in [&a, &b] {
        tokio::time::timeout(WAIT, async {
            let mut security = Box::pin(s.security());
            while let Some(state) = security.next().await {
                if state.verified {
                    break;
                }
            }
        })
        .await
        .expect("cross-signing set up");
    }
    let dm = a.start_dm(std::slice::from_ref(&bob_id)).await.unwrap();
    wait_for(&b, "the invite", |list| list.invites.iter().any(|r| r.room_id == dm)).await;
    b.accept_invite(&dm).await.unwrap();
    wait_for(&a, "bob in the DM", |list| list.direct_messages.iter().any(|r| r.room_id == dm)).await;
    wait_for(&b, "the DM, for bob", |list| list.direct_messages.iter().any(|r| r.room_id == dm)).await;
    for (s, other) in [(&a, &bob_id), (&b, &alice_id)] {
        tokio::time::timeout(WAIT, async {
            while s.user_verified(other).await.unwrap().is_none() {
                tokio::time::sleep(Duration::from_millis(300)).await;
            }
        })
        .await
        .expect("identities known");
    }
    (a, b, alice_id, bob_id)
}

/// Both compare the same emoji, confirm, and are done.
async fn compare_and_finish(
    ours: &miscord_core::verification::Verification,
    theirs: &miscord_core::verification::Verification,
) {
    use miscord_core::verification::Step;
    let emoji = |v: &miscord_core::verification::Verification| {
        let mut steps = v.steps();
        async move {
            match tokio::time::timeout(WAIT, steps.wait_for(|s| matches!(s, Step::Emojis(_))))
                .await
                .expect("emoji to compare")
                .unwrap()
                .clone()
            {
                Step::Emojis(e) => e,
                _ => unreachable!(),
            }
        }
    };
    let (mine, others) = tokio::join!(emoji(ours), emoji(theirs));
    assert_eq!(mine, others);
    ours.confirm().await.unwrap();
    theirs.confirm().await.unwrap();
    for v in [ours, theirs] {
        tokio::time::timeout(WAIT, v.steps().wait_for(|s| *s == Step::Done)).await.expect("done").unwrap();
    }
}

/// Asking someone who already asked us takes theirs up, accepted, rather
/// than a second request that would cancel both.
#[tokio::test(flavor = "multi_thread")]
async fn asking_someone_who_asked_takes_theirs_up() {
    let hs = homeserver_or_skip!();
    let (a, b, alice_id, bob_id) = two_in_a_dm(&hs, "askedfirst", "askedback").await;
    let mut asked = a.verification_requests();
    let theirs = b.verify_user(&alice_id).await.unwrap();
    tokio::time::timeout(WAIT, asked.wait_for(Option::is_some)).await.expect("alice is asked").unwrap();
    let ours = a.verify_user(&bob_id).await.unwrap();
    assert_eq!(ours.flow_id(), theirs.flow_id(), "the same request");
    compare_and_finish(&ours, &theirs).await;
}

/// Both asking at once, before either sees the other's: the two requests
/// cancel each other, then one side asks again and the other takes it up
/// by itself, each in the verification it started.
#[tokio::test(flavor = "multi_thread")]
async fn both_asking_at_once_still_verifies() {
    use miscord_core::verification::Step;
    let hs = homeserver_or_skip!();
    let (a, b, alice_id, bob_id) = two_in_a_dm(&hs, "crossone", "crosstwo").await;
    let (ours, theirs) = tokio::join!(a.verify_user(&bob_id), b.verify_user(&alice_id));
    let (ours, theirs) = (ours.unwrap(), theirs.unwrap());
    assert_ne!(ours.flow_id(), theirs.flow_id(), "two requests crossed");
    compare_and_finish(&ours, &theirs).await;
    assert_eq!(ours.flow_id(), theirs.flow_id(), "going on in one request");
    for v in [&ours, &theirs] {
        assert_eq!(*v.steps().borrow(), Step::Done);
    }
}

/// An account without backup sets it up, and the recovery key it's given
/// lets a new session in, verified, with backup working there too.
#[tokio::test(flavor = "multi_thread")]
async fn setting_up_recovery_lets_a_new_session_in() {
    use futures_util::StreamExt;
    use miscord_core::session::{Recovery, Security};

    let hs = homeserver_or_skip!();
    let user = register(&hs, "backsup").await;
    let name = localpart(&user);
    let until = |session: Arc<Session>, f: fn(&Security) -> bool, what: &'static str| async move {
        tokio::time::timeout(WAIT, async {
            let mut security = Box::pin(session.security());
            while let Some(s) = security.next().await {
                if f(&s) {
                    return;
                }
            }
        })
        .await
        .unwrap_or_else(|_| panic!("{what}"));
    };
    let first = start(&hs, &name, &scratch_dir(), false).await;
    until(first.clone(), |s| s.verified && s.recovery == Recovery::Disabled, "no backup yet").await;

    let key = first.enable_recovery(None).await.unwrap();
    assert!(key.split_whitespace().count() >= 12, "a recovery key to write down: {key}");
    until(first.clone(), |s| s.recovery == Recovery::Enabled, "backup on").await;

    let second = start(&hs, &name, &scratch_dir(), false).await;
    until(second.clone(), |s| !s.verified && s.recovery == Recovery::Incomplete, "a new session, locked out").await;
    second.recover(&key).await.unwrap();
    until(second.clone(), |s| s.verified && s.recovery == Recovery::Enabled, "the key lets it in").await;

    // A new key: the old one no longer works.
    let new_key = second.reset_recovery_key(Some("correct horse battery staple")).await.unwrap();
    assert_ne!(new_key, key);
    let third = start(&hs, &name, &scratch_dir(), false).await;
    until(third.clone(), |s| s.recovery == Recovery::Incomplete, "locked out").await;
    assert!(third.recover(&key).await.is_err(), "the old key is gone");
    third.recover("correct horse battery staple").await.unwrap();
    until(third, |s| s.verified, "the passphrase lets it in").await;
}

/// With every session and the recovery key lost, a new session starts a
/// new identity: the password proves it's us, it's verified at once, and a
/// new recovery key lets the next session in where the old one can't.
#[tokio::test(flavor = "multi_thread")]
async fn a_lost_identity_can_be_reset() {
    use futures_util::StreamExt;
    use miscord_core::session::{IdentityResetAuth, Recovery, Security};

    let hs = homeserver_or_skip!();
    let user = register(&hs, "amnesiac").await;
    let name = localpart(&user);
    let until = |session: Arc<Session>, f: fn(&Security) -> bool, what: &'static str| async move {
        tokio::time::timeout(WAIT, async {
            let mut security = Box::pin(session.security());
            while let Some(s) = security.next().await {
                if f(&s) {
                    return;
                }
            }
        })
        .await
        .unwrap_or_else(|_| panic!("{what}"));
    };
    let first = start(&hs, &name, &scratch_dir(), false).await;
    until(first.clone(), |s| s.verified, "the first session sets up the identity").await;
    let old_key = first.enable_recovery(None).await.unwrap();
    until(first.clone(), |s| s.recovery == Recovery::Enabled, "backup on").await;
    drop(first);

    // The first session and its key are lost.
    let second = start(&hs, &name, &scratch_dir(), false).await;
    until(second.clone(), |s| !s.verified && s.recovery == Recovery::Incomplete, "locked out").await;
    assert!(second.finish_identity_reset(Some(PASSWORD)).await.is_err(), "nothing to finish yet");
    assert_eq!(second.start_identity_reset().await.unwrap(), IdentityResetAuth::Password);
    assert!(second.finish_identity_reset(Some("wrong")).await.is_err(), "the wrong password");
    second.finish_identity_reset(Some(PASSWORD)).await.unwrap();
    until(second.clone(), |s| s.verified, "the new identity vouches for this session").await;
    let new_key = second.enable_recovery(None).await.unwrap();
    until(second.clone(), |s| s.recovery == Recovery::Enabled, "a new backup").await;

    let third = start(&hs, &name, &scratch_dir(), false).await;
    until(third.clone(), |s| s.recovery == Recovery::Incomplete, "a new session, locked out").await;
    assert!(third.recover(&old_key).await.is_err(), "the old key belongs to the old identity");
    third.recover(&new_key).await.unwrap();
    until(third, |s| s.verified, "the new key lets it in").await;
}

/// "Member since" is the join, however many times the member has changed
/// their server nickname since.
#[tokio::test(flavor = "multi_thread")]
async fn member_since_is_the_join_not_the_latest_change() {
    use miscord_core::profiles::ServerProfile;
    use miscord_core::servers::Access;
    let now = || SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_millis() as u64;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "host").await;
    let joiner = register(&hs, "newbie").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let guest = start(&hs, &localpart(&joiner), &scratch_dir(), true).await;
    let guest_id = joiner.user_id().unwrap().to_string();
    let open = session.create_server("Clubhouse", None, Access::Link, true).await.unwrap();
    let link = session.server_invite_link(&open).await.unwrap().unwrap();

    let before = now();
    guest.join_server(&link, &[]).await.unwrap();
    let joined = now();
    tokio::time::sleep(Duration::from_millis(1500)).await;
    let renamed = now();
    for name in ["Newbie", "Old hand"] {
        let profile = ServerProfile { name: Some(name.into()), ..Default::default() };
        guest.set_server_profile(&open, profile).await.unwrap();
    }

    // The owner sees the latest name, and still the join.
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let members = session.client().get_room(&matrix_sdk::ruma::RoomId::parse(&open).unwrap()).unwrap();
        let member = members.get_member_no_sync(joiner.user_id().unwrap()).await.unwrap();
        if member.and_then(|m| m.display_name().map(str::to_owned)).as_deref() == Some("Old hand") {
            break;
        }
        assert!(tokio::time::Instant::now() < deadline, "the owner never saw the new name");
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
    for (who, view) in [("owner", &session), ("member", &guest)] {
        let since = view.member_since(&open, &guest_id).await.unwrap().expect("a join time");
        assert!(since + 5000 >= before && since <= joined + 5000, "{who}: {since} not near the join {before}..{joined}");
        assert!(since < renamed, "{who}: {since} is a rename, not the join");
    }
    let host_since = guest.member_since(&open, owner.user_id().unwrap().as_str()).await.unwrap();
    assert!(host_since.is_some_and(|t| t <= before), "the owner was there first: {host_since:?}");
    assert_eq!(session.member_since(&open, "@nobody:example.org").await.unwrap(), None);
}

/// A sign-in to our account is announced, until dismissed; sessions from
/// before Miscord first looked aren't.
#[tokio::test(flavor = "multi_thread")]
async fn a_new_sign_in_is_announced() {
    let hs = homeserver_or_skip!();
    // Registering signed in a session already: older than us, not new.
    let user = register(&hs, "watched").await;
    let name = localpart(&user);
    let ours = start(&hs, &name, &scratch_dir(), false).await;
    let mut feed = ours.new_sessions();
    tokio::time::sleep(Duration::from_secs(3)).await;
    assert!(feed.borrow().is_empty(), "nothing new yet: {:?}", *feed.borrow());

    let intruder = start(&hs, &name, &scratch_dir(), false).await;
    let id = intruder.client().device_id().unwrap().to_string();
    tokio::time::timeout(WAIT, feed.wait_for(|s| s.iter().any(|s| s.device_id == id)))
        .await
        .expect("the sign-in is announced")
        .unwrap();
    assert_eq!(feed.borrow().len(), 1, "only the new one");
    ours.dismiss_new_session(&id);
    assert!(feed.borrow().is_empty());
}

#[tokio::test(flavor = "multi_thread")]
async fn kicks_and_bans_reach_every_channel() {
    use matrix_sdk::ruma::events::room::member::MembershipState;
    use miscord_core::servers::{Access, ChannelKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "warden").await;
    let rowdy = register(&hs, "rowdy").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let guest = start(&hs, &localpart(&rowdy), &scratch_dir(), true).await;
    let guest_id = rowdy.user_id().unwrap().to_owned();
    let server_id = session.create_server("Saloon", None, Access::Invite, false).await.unwrap();
    let general = session.create_channel(&server_id, None, "general", ChannelKind::Text, false).await.unwrap();
    let invite = |session: &Arc<Session>| {
        let (session, guest_id, server_id) = (session.clone(), guest_id.to_string(), server_id.clone());
        async move { session.invite_to_server(&server_id, std::slice::from_ref(&guest_id)).await.unwrap() }
    };
    let join = || async {
        wait_for(&guest, "the invite", |list| list.invites.iter().any(|i| i.room_id == server_id)).await;
        guest.accept_invite(&server_id).await.unwrap();
        guest.join_room(&general, &[]).await.unwrap();
    };
    // Our view of their membership follows sync.
    let expect = |room: &str, want: MembershipState| {
        let room = owner_room(&session, room);
        let user = guest_id.clone();
        async move {
            for _ in 0..100 {
                if room.get_member_no_sync(&user).await.unwrap().is_some_and(|m| *m.membership() == want) {
                    return;
                }
                tokio::time::sleep(Duration::from_millis(100)).await;
            }
            panic!("not {want} in {}", room.room_id());
        }
    };
    invite(&session).await;
    join().await;

    // We outrank them, so their menu has Kick and Ban.
    let groups = session.member_groups(&general, Some(&server_id)).await.unwrap();
    let them = groups.iter().flat_map(|g| &g.members).find(|m| m.user_id == guest_id.as_str()).unwrap();
    assert!(them.can_kick && them.can_ban);
    let me = groups.iter().flat_map(|g| &g.members).find(|m| m.user_id != guest_id.as_str()).unwrap();
    assert!(!me.can_kick && !me.can_ban);

    // A kick takes them out of the server and its channels; an invite brings them back.
    session.kick_member(&server_id, guest_id.as_str(), Some("cool off")).await.unwrap();
    for room in [&server_id, &general] {
        expect(room, MembershipState::Leave).await;
    }
    invite(&session).await;
    join().await;

    // A ban keeps them out of everything until it's lifted.
    session.ban_member(&server_id, guest_id.as_str(), Some("again")).await.unwrap();
    for room in [&server_id, &general] {
        expect(room, MembershipState::Ban).await;
    }
    let bans = session.bans(&server_id).await.unwrap();
    assert_eq!((bans.len(), bans[0].user_id.as_str(), bans[0].reason.as_deref()), (1, guest_id.as_str(), Some("again")));
    assert!(session.room_settings(&server_id).await.unwrap().can_ban);
    assert!(guest.join_room(&server_id, &[]).await.is_err());

    session.unban_member(&server_id, guest_id.as_str()).await.unwrap();
    for room in [&server_id, &general] {
        expect(room, MembershipState::Leave).await;
    }
    assert!(session.bans(&server_id).await.unwrap().is_empty());
}

/// Another client's session, as Element's behaves: it offers QR codes as
/// well as emoji, and starts comparing emoji itself as soon as it's ready,
/// even though the asker starts too. Whichever comparison wins, it says the
/// emoji match.
async fn element_like(request: matrix_sdk::encryption::verification::VerificationRequest) {
    use matrix_sdk::encryption::verification::{SasState, SasVerification, VerificationRequestState};
    use matrix_sdk::ruma::events::key::verification::VerificationMethod;
    async fn confirm(sas: SasVerification) {
        if !sas.we_started() {
            let _ = sas.accept().await;
        }
        let mut changes = futures_util::StreamExt::boxed(sas.changes());
        let mut state = Some(sas.state());
        loop {
            let now = match state.take() {
                Some(s) => s,
                None => match futures_util::StreamExt::next(&mut changes).await {
                    Some(s) => s,
                    None => break,
                },
            };
            match now {
                SasState::KeysExchanged { .. } => sas.confirm().await.unwrap(),
                SasState::Done { .. } | SasState::Cancelled(_) => break,
                _ => {}
            }
        }
    }
    let mut changes = futures_util::StreamExt::boxed(request.changes());
    request
        .accept_with_methods(vec![
            VerificationMethod::SasV1,
            VerificationMethod::QrCodeScanV1,
            VerificationMethod::QrCodeShowV1,
            VerificationMethod::ReciprocateV1,
        ])
        .await
        .unwrap();
    if let Ok(Some(sas)) = request.start_sas().await {
        tokio::spawn(confirm(sas));
    }
    while let Some(state) = futures_util::StreamExt::next(&mut changes).await {
        if let VerificationRequestState::Transitioned { verification } = state
            && let Some(sas) = verification.sas()
        {
            tokio::spawn(confirm(sas));
        }
    }
}

/// Verifying this session with another client's, which offers QR codes too
/// and starts comparing emoji as soon as it's ready, as Miscord does: one of
/// the two comparisons wins, and both sides follow it.
#[tokio::test(flavor = "multi_thread")]
async fn a_new_session_is_verified_by_another_client() {
    use futures_util::StreamExt;
    use matrix_sdk::config::SyncSettings;
    use matrix_sdk::ruma::events::key::verification::request::ToDeviceKeyVerificationRequestEvent;
    use miscord_core::verification::Step;

    let hs = homeserver_or_skip!();
    let other = register(&hs, "otherclient").await;
    let name = localpart(&other);
    other
        .encryption()
        .bootstrap_cross_signing(Some(AuthData::Password(matrix_sdk::ruma::api::client::uiaa::Password::new(
            matrix_sdk::ruma::api::client::uiaa::UserIdentifier::Matrix(matrix_sdk::ruma::api::client::uiaa::MatrixUserIdentifier::new(name.clone())),
            PASSWORD.to_owned(),
        ))))
        .await
        .unwrap();
    let (tx, mut rx) = tokio::sync::mpsc::unbounded_channel();
    other.add_event_handler(move |event: ToDeviceKeyVerificationRequestEvent, client: Client| {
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
    let syncing = other.clone();
    tokio::spawn(async move { syncing.sync(SyncSettings::new()).await });

    let new = start(&hs, &name, &scratch_dir(), true).await;
    let device = other.device_id().unwrap().to_owned();
    tokio::time::timeout(WAIT, async {
        while new.client().encryption().get_device(other.user_id().unwrap(), &device).await.unwrap().is_none() {
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    })
    .await
    .expect("the new session knows the other client's");
    let mine = new.client().device_id().unwrap().to_owned();
    tokio::time::timeout(WAIT, async {
        while other.encryption().get_device(other.user_id().unwrap(), &mine).await.unwrap().is_none() {
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    })
    .await
    .expect("the other client knows the new session");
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
    let request = tokio::time::timeout(WAIT, rx.recv()).await.expect("the other client is asked").unwrap();
    tokio::spawn(element_like(request));

    let step = tokio::time::timeout(WAIT, ours.steps().wait_for(|s| matches!(s, Step::Emojis(_) | Step::Cancelled(_))))
        .await
        .expect("emoji")
        .unwrap()
        .clone();
    assert!(matches!(step, Step::Emojis(_)), "{step:?}");
    ours.confirm().await.unwrap();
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

/// Verifying this session with a phone's client, as Element on a phone: it
/// scans QR codes, so Miscord shows one in place of starting emoji; the
/// phone scans it (here its data read off Miscord's side, as a camera
/// would), Miscord asks whether the phone says it worked, and both end
/// verified.
#[tokio::test(flavor = "multi_thread")]
async fn a_new_session_is_verified_by_a_phone_scanning_its_code() {
    use futures_util::StreamExt;
    use matrix_sdk::config::SyncSettings;
    use matrix_sdk::encryption::verification::{QrVerificationData, QrVerificationState, Verification as Flow};
    use matrix_sdk::ruma::events::key::verification::VerificationMethod;
    use matrix_sdk::ruma::events::key::verification::request::ToDeviceKeyVerificationRequestEvent;
    use miscord_core::verification::Step;

    let hs = homeserver_or_skip!();
    let phone = register(&hs, "phonescanner").await;
    let name = localpart(&phone);
    phone
        .encryption()
        .bootstrap_cross_signing(Some(AuthData::Password(matrix_sdk::ruma::api::client::uiaa::Password::new(
            matrix_sdk::ruma::api::client::uiaa::UserIdentifier::Matrix(matrix_sdk::ruma::api::client::uiaa::MatrixUserIdentifier::new(name.clone())),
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
            VerificationMethod::QrCodeScanV1,
            VerificationMethod::ReciprocateV1,
        ])
        .await
        .unwrap();

    let step = tokio::time::timeout(WAIT, ours.steps().wait_for(|s| matches!(s, Step::ShowQr { .. } | Step::Cancelled(_))))
        .await
        .expect("a QR code")
        .unwrap()
        .clone();
    let Step::ShowQr { modules, width, .. } = step else { panic!("{step:?}") };
    assert_eq!(modules.len(), (width * width) as usize);

    // The camera: the code Miscord drew, read from its side.
    let shown = tokio::time::timeout(WAIT, async {
        loop {
            if let Some(Flow::QrV1(qr)) =
                new.client().encryption().get_verification(phone.user_id().unwrap(), &ours.flow_id()).await
            {
                return qr;
            }
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("Miscord's QR code");
    let data = QrVerificationData::from_bytes(shown.to_bytes().unwrap()).unwrap();
    let scanned = request.scan_qr_code(data).await.unwrap().expect("the phone scans it");
    assert!(matches!(scanned.state(), QrVerificationState::Reciprocated));

    tokio::time::timeout(WAIT, ours.steps().wait_for(|s| matches!(s, Step::QrScanned | Step::Cancelled(_))))
        .await
        .expect("asked whether it worked")
        .unwrap();
    assert_eq!(*ours.steps().borrow(), Step::QrScanned);
    ours.confirm().await.unwrap();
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
    tokio::time::timeout(WAIT, async {
        while !scanned.is_done() {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("the phone's side is done too");
}

/// Reacting where the timeline doesn't hold the message, as just after the
/// connection came back: the room puts our reaction on, then takes it off,
/// in an encrypted room too.
#[tokio::test(flavor = "multi_thread")]
async fn reactions_toggle_without_the_timeline() {
    use matrix_sdk::room::{IncludeRelations, RelationsOptions};
    use matrix_sdk::ruma::events::relation::RelationType;
    use matrix_sdk::ruma::events::room::message::RoomMessageEventContent;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "reactor").await;
    let room_id = create_room(&owner, "reactions", false, &[]).await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let room = tokio::time::timeout(WAIT, async {
        loop {
            if let Some(room) = session.client().get_room(&room_id) {
                return room;
            }
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("the room syncs");
    room.enable_encryption().await.unwrap();
    let sent = room.send(RoomMessageEventContent::text_plain("react to me")).await.unwrap().response.event_id;
    let ours = || async {
        let options = RelationsOptions {
            include_relations: IncludeRelations::RelationsOfType(RelationType::Annotation),
            ..Default::default()
        };
        let page = room.relations(sent.clone(), options).await.unwrap();
        page.chunk
            .iter()
            .filter(|e| {
                let json: serde_json::Value = serde_json::from_str(e.raw().json().get()).unwrap();
                json["type"] == "m.reaction" && json["content"]["m.relates_to"]["key"] == "😂"
            })
            .count()
    };
    miscord_core::timeline::toggle_reaction_in(&room, &sent, "😂").await.unwrap();
    assert_eq!(ours().await, 1, "put on");
    miscord_core::timeline::toggle_reaction_in(&room, &sent, "😂").await.unwrap();
    assert_eq!(ours().await, 0, "and taken off");
}

/// Reporting someone's message reaches the homeserver: a real event is
/// taken, one that isn't sent yet is refused before asking.
#[tokio::test(flavor = "multi_thread")]
async fn messages_can_be_reported() {
    use miscord_core::timeline::{ItemId, TimelineKind};

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "reporter").await;
    let friend = register(&hs, "reported").await;
    let shared = create_room(&owner, "reports", false, &[friend.user_id().unwrap().to_owned()]).await;
    friend.join_room_by_id(&shared).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    let sent = friend
        .get_room(&shared)
        .unwrap()
        .send(matrix_sdk::ruma::events::room::message::RoomMessageEventContent::text_plain("buy my coins"))
        .await
        .unwrap();

    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    let timeline = session.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
    timeline.report(&ItemId::Event(sent.response.event_id.to_string()), Some("spam")).await.unwrap();
    assert!(timeline.report(&ItemId::Transaction("txn".into()), None).await.is_err());
}

/// A server's address: given, shown in its settings, used for its link,
/// renamed (freeing the old name), refused when another room has it, and
/// taken away.
#[tokio::test(flavor = "multi_thread")]
async fn rooms_get_addresses() {
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "addresser").await;
    let mine = create_room(&owner, "lobby", true, &[]).await;
    let other = create_room(&owner, "elsewhere", true, &[]).await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    wait_for(&session, "the servers", |list| {
        list.servers.iter().filter(|s| s.space_id == mine.as_str() || s.space_id == other.as_str()).count() == 2
    })
    .await;
    let server = owner.user_id().unwrap().server_name().to_owned();
    let name = format!("lobby-{}", localpart(&owner));

    let address = session.set_address(mine.as_str(), Some(&format!("#{}", name.to_uppercase()))).await.unwrap();
    assert_eq!(address.as_deref(), Some(format!("#{name}:{server}").as_str()), "tidied to lower case");
    let found = owner.resolve_room_alias(<&matrix_sdk::ruma::RoomAliasId>::try_from(address.as_deref().unwrap()).unwrap()).await.unwrap();
    assert_eq!(found.room_id, mine);
    tokio::time::timeout(std::time::Duration::from_secs(10), async {
        loop {
            if session.room_settings(mine.as_str()).await.unwrap().address == address {
                break;
            }
            tokio::time::sleep(std::time::Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("the settings show the address");
    assert!(session.room_settings(mine.as_str()).await.unwrap().can_change_address);

    let taken = session.set_address(other.as_str(), Some(&name)).await;
    assert!(taken.unwrap_err().to_string().contains("taken"));
    assert!(session.set_address(other.as_str(), Some("no spaces")).await.is_err());

    let renamed = format!("hall-{}", localpart(&owner));
    tokio::time::timeout(std::time::Duration::from_secs(10), async {
        while session.room_settings(mine.as_str()).await.unwrap().address != address {
            tokio::time::sleep(std::time::Duration::from_millis(200)).await;
        }
    })
    .await
    .unwrap();
    session.set_address(mine.as_str(), Some(&renamed)).await.unwrap();
    let old = format!("#{name}:{server}");
    assert!(
        owner.resolve_room_alias(<&matrix_sdk::ruma::RoomAliasId>::try_from(old.as_str()).unwrap()).await.is_err(),
        "the old name is free again"
    );
    session.set_address(other.as_str(), Some(&name)).await.expect("so another room can have it");
}

/// Someone's recent messages are deleted across a server, and the audit
/// log lists who banned them and why, the deletions and the pins.
#[tokio::test(flavor = "multi_thread")]
async fn messages_are_purged_and_the_audit_log_lists_it() {
    use matrix_sdk::ruma::events::room::message::RoomMessageEventContent;
    use miscord_core::audit::AuditAction;
    use miscord_core::servers::Access;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "warden").await;
    let troll = register(&hs, "troll").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let server_id = session.create_server("Strict", None, Access::Link, true).await.unwrap();
    let general = session.servers().borrow().servers.iter().find(|s| s.space_id == server_id).unwrap().categories[0]
        .channels[0]
        .room_id
        .clone();
    let general_id = <&matrix_sdk::ruma::RoomId>::try_from(general.as_str()).unwrap().to_owned();
    troll.join_room_by_id(<&matrix_sdk::ruma::RoomId>::try_from(server_id.as_str()).unwrap()).await.unwrap();
    troll.join_room_by_id(&general_id).await.unwrap();
    troll.sync_once(Default::default()).await.unwrap();
    let room = troll.get_room(&general_id).unwrap();
    let mut sent = Vec::new();
    for text in ["first", "second", "third"] {
        sent.push(room.send(RoomMessageEventContent::text_plain(text)).await.unwrap().response.event_id);
    }

    // One deleted by hand, one pinned, then the rest purged with a ban.
    let channel = owner_room(&session, &general);
    channel.redact(&sent[0], Some("rude"), None).await.unwrap();
    channel
        .send_state_event(matrix_sdk::ruma::events::room::pinned_events::RoomPinnedEventsEventContent::new(vec![
            sent[1].clone(),
        ]))
        .await
        .unwrap();
    let troll_id = troll.user_id().unwrap().to_string();
    session.ban_member(&server_id, &troll_id, Some("trolling")).await.unwrap();
    let purged = session.purge_member_messages(&server_id, &troll_id, 1, Some("trolling")).await.unwrap();
    assert_eq!(purged, 2, "the first was deleted already");

    let log = session.audit_log(&server_id).await.unwrap();
    let find = |action: AuditAction| log.iter().find(|e| e.action == action);
    let ban = find(AuditAction::Ban).expect("the ban is listed");
    assert_eq!(ban.actor, owner.user_id().unwrap().as_str());
    assert!(ban.text.starts_with("banned "), "{}", ban.text);
    assert_eq!(ban.reason.as_deref(), Some("trolling"));
    assert_eq!(log.iter().filter(|e| e.action == AuditAction::Ban).count(), 1, "one entry for the whole server");
    let deletions: Vec<_> = log.iter().filter(|e| e.action == AuditAction::DeleteMessage).collect();
    assert_eq!(deletions.len(), 3, "{log:#?}");
    assert!(deletions.iter().all(|e| e.room_id == general));
    assert!(deletions.iter().any(|e| e.reason.as_deref() == Some("rude")));
    assert_eq!(find(AuditAction::Pin).unwrap().text, "pinned a message");
    assert!(log.windows(2).all(|w| w[0].timestamp_ms >= w[1].timestamp_ms), "newest first");

    // The activity feed says who banned them, and why.
    let feed = session.timeline(&server_id, miscord_core::timeline::TimelineKind::ServerActivity, None).await.unwrap();
    wait_for_entries(&feed, "the ban, with who and why", |entries| {
        notices(entries).iter().any(|n| n.contains(" banned ") && n.ends_with(": trolling"))
    })
    .await;
}

/// A role made mentionable says so in the server's roles, and stops once
/// it's turned off; `@everyone` can't be.
#[tokio::test(flavor = "multi_thread")]
async fn roles_can_be_made_mentionable() {
    use miscord_core::model::roles::Permissions;
    use miscord_core::servers::Access;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "pinger").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let server_id = session.create_server("Pings", None, Access::Invite, false).await.unwrap();
    let role = session.save_role(&server_id, None, "Raiders", None, Permissions::everyone_default(), false).await.unwrap();
    let mentionable = |config: &miscord_core::model::roles::RolesConfig| config.role(&role).unwrap().mentionable;
    assert!(!mentionable(&session.server_roles(&server_id).await.unwrap().0));
    session.set_role_mentionable(&server_id, &role, true).await.unwrap();
    assert!(mentionable(&session.server_roles(&server_id).await.unwrap().0));
    session.set_role_mentionable(&server_id, &role, false).await.unwrap();
    assert!(!mentionable(&session.server_roles(&server_id).await.unwrap().0));
    assert!(session.set_role_mentionable(&server_id, "everyone", true).await.is_err());
}

/// How channels are listed: one set not to be joined by newcomers, with a
/// symbol of its own, is left for them to join and shows its symbol all
/// the same; an announcement channel shows a megaphone by itself.
#[tokio::test(flavor = "multi_thread")]
async fn channels_are_listed_with_symbols_and_joined_as_set() {
    use miscord_core::model::roles::{ChannelOverrides, EVERYONE, Override, Permissions};
    use miscord_core::servers::{Access, ChannelKind};
    use miscord_model::spaces::ANNOUNCEMENT;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "lister").await;
    let guest = register(&hs, "newcomer").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let second = start(&hs, &localpart(&guest), &scratch_dir(), true).await;
    let server_id = session.create_server("Listings", None, Access::Link, true).await.unwrap();
    let category = session.servers().borrow().servers.iter().find(|s| s.space_id == server_id).unwrap().categories[0]
        .space_id
        .clone();
    let rules = session.create_channel(&server_id, Some(&category), "rules", ChannelKind::Text, false).await.unwrap();
    let news = session.create_channel(&server_id, Some(&category), "news", ChannelKind::Text, false).await.unwrap();

    session.set_channel_listing(&category, &rules, false, Some("rules"), false).await.unwrap();
    assert!(session.set_channel_listing(&category, &rules, false, Some("Not A Symbol"), false).await.is_err());
    // Marked for adults, which the newcomer knows before joining.
    session.set_channel_listing(&category, &news, true, None, true).await.unwrap();
    let announcing = ChannelOverrides {
        overrides: vec![Override { role_id: EVERYONE.into(), allow: Permissions::empty(), deny: Permissions::SEND_MESSAGES }],
    };
    session.set_channel_overrides(&server_id, &news, &announcing).await.unwrap();
    let channel = |list: &ServerList, id: &str| {
        list.servers.iter().find(|s| s.space_id == server_id).and_then(|s| s.all_channels().find(|c| c.room_id == id).cloned())
    };
    wait_for(&session, "the owner sees both symbols", |list| {
        channel(list, &rules).is_some_and(|c| c.symbol.as_deref() == Some("rules") && !c.suggested && !c.nsfw)
            && channel(list, &news).is_some_and(|c| c.symbol.as_deref() == Some(ANNOUNCEMENT) && c.nsfw)
    })
    .await;

    let link = session.server_invite_link(&server_id).await.unwrap().unwrap();
    second.join_server(&link, &[]).await.unwrap();
    wait_for(&second, "news joined with its megaphone, rules left with its symbol", |list| {
        channel(list, &news).is_some_and(|c| c.joined && c.symbol.as_deref() == Some(ANNOUNCEMENT))
            && channel(list, &rules).is_some_and(|c| !c.joined && c.symbol.as_deref() == Some("rules"))
            && channel(list, &news).is_some_and(|c| c.nsfw)
    })
    .await;

    // Back to joined by newcomers, with its kind's own symbol.
    // The newcomer isn't in the category itself: opening the server asks again.
    session.set_channel_listing(&category, &rules, true, None, false).await.unwrap();
    tokio::time::sleep(Duration::from_secs(10)).await;
    second.server_opened(&server_id);
    wait_for(&second, "rules plain again", |list| {
        channel(list, &rules).is_some_and(|c| c.symbol.is_none() && c.suggested)
    })
    .await;
}

/// Leaving one channel of a server keeps the server, and the channel stays
/// listed, not joined, to join again.
#[tokio::test(flavor = "multi_thread")]
async fn a_channel_left_stays_listed_to_join_again() {
    use miscord_core::servers::{Access, ChannelKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "packkeeper").await;
    let guest = register(&hs, "packleaver").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let second = start(&hs, &localpart(&guest), &scratch_dir(), true).await;
    let server_id = session.create_server("Stickers", None, Access::Link, true).await.unwrap();
    let category = session.servers().borrow().servers.iter().find(|s| s.space_id == server_id).unwrap().categories[0]
        .space_id
        .clone();
    let stickers =
        session.create_channel(&server_id, Some(&category), "stickers", ChannelKind::Text, false).await.unwrap();
    let channel = |list: &ServerList, id: &str| {
        list.servers.iter().find(|s| s.space_id == server_id).and_then(|s| s.all_channels().find(|c| c.room_id == id).cloned())
    };
    let link = session.server_invite_link(&server_id).await.unwrap().unwrap();
    second.join_server(&link, &[]).await.unwrap();
    wait_for(&second, "the stickers channel joined", |list| channel(list, &stickers).is_some_and(|c| c.joined)).await;

    second.leave_room(&stickers).await.unwrap();
    wait_for(&second, "the stickers channel listed, not joined, in the server still", |list| {
        channel(list, &stickers).is_some_and(|c| !c.joined)
    })
    .await;
}

/// A channel only one role may post in: @everyone is denied sending there
/// and the role allowed, which its power levels follow; taking the
/// overrides away opens it again.
#[tokio::test(flavor = "multi_thread")]
async fn channel_overrides_reach_power_levels() {
    use miscord_core::model::roles::{ChannelOverrides, EVERYONE, Override, Permissions};
    use miscord_core::servers::Access;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "announcer").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let server_id = session.create_server("News", None, Access::Invite, true).await.unwrap();
    let general = session.servers().borrow().servers.iter().find(|s| s.space_id == server_id).unwrap().categories[0]
        .channels[0]
        .room_id
        .clone();
    let speakers = session.save_role(&server_id, None, "Speakers", None, Permissions::everyone_default(), false).await.unwrap();
    let (none, can) = session.channel_overrides(&general).await.unwrap();
    assert!(none.overrides.is_empty() && can);

    let overrides = ChannelOverrides {
        overrides: vec![
            Override { role_id: EVERYONE.into(), allow: Permissions::empty(), deny: Permissions::SEND_MESSAGES },
            Override { role_id: speakers.clone(), allow: Permissions::SEND_MESSAGES, deny: Permissions::empty() },
            Override { role_id: "unused".into(), allow: Permissions::empty(), deny: Permissions::empty() },
        ],
    };
    session.set_channel_overrides(&server_id, &general, &overrides).await.unwrap();
    let (saved, _) = session.channel_overrides(&general).await.unwrap();
    assert_eq!(saved.overrides.len(), 2, "empty ones are dropped");
    let channel = owner_room(&session, &general).room_id().to_owned();
    let levels = state_content(session.client(), &channel, "m.room.power_levels").await;
    assert_eq!(levels["events_default"], 10, "only Speakers and up post: {levels}");

    session.set_channel_overrides(&server_id, &general, &ChannelOverrides::default()).await.unwrap();
    let levels = state_content(session.client(), &channel, "m.room.power_levels").await;
    assert_eq!(levels["events_default"], 0, "{levels}");
}

/// Slow mode is kept in the channel and holds back members, not
/// moderators; an announcement channel lets only roles allowed to post.
#[tokio::test(flavor = "multi_thread")]
async fn slow_mode_and_announcements_decide_who_posts() {
    use miscord_core::model::roles::{ChannelOverrides, EVERYONE, Override, Permissions};
    use miscord_core::servers::Access;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "slowpoke").await;
    let member = register(&hs, "chatty").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let guest = start(&hs, &localpart(&member), &scratch_dir(), true).await;
    let server_id = session.create_server("Calm", None, Access::Link, true).await.unwrap();
    let general = session.servers().borrow().servers.iter().find(|s| s.space_id == server_id).unwrap().categories[0]
        .channels[0]
        .room_id
        .clone();
    session.set_slow_mode(&general, 30).await.unwrap();
    assert!(session.set_slow_mode(&general, 7 * 3600).await.is_err());
    assert_eq!(session.room_settings(&general).await.unwrap().slow_mode, 30);
    let mine = session.posting(&general).await.unwrap();
    assert!(mine.can_post && mine.exempt);

    let link = session.server_invite_link(&server_id).await.unwrap().unwrap();
    guest.join_server(&link, &[]).await.unwrap();
    wait_for(&guest, "the channel", |list| {
        list.servers.iter().flat_map(|s| s.all_channels()).any(|c| c.room_id == general && c.joined)
    })
    .await;
    let theirs = guest.posting(&general).await.unwrap();
    assert!(theirs.can_post && !theirs.exempt);
    assert_eq!(theirs.slow_mode, 30);

    let announcement = ChannelOverrides {
        overrides: vec![Override { role_id: EVERYONE.into(), allow: Permissions::empty(), deny: Permissions::SEND_MESSAGES }],
    };
    session.set_channel_overrides(&server_id, &general, &announcement).await.unwrap();
    let mut tries = 0;
    while guest.posting(&general).await.unwrap().can_post {
        tries += 1;
        assert!(tries < 100, "the member could still post");
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
    assert!(session.posting(&general).await.unwrap().can_post);
}

/// A server from a template has its channels, its welcome channel set and
/// its announcements for admins to post in.
#[tokio::test(flavor = "multi_thread")]
async fn servers_start_from_templates() {
    use miscord_core::servers::{Access, Template};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "templater").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let id = session.create_server_from("Town", None, Access::Link, Template::Community).await.unwrap();
    let server = session.servers().borrow().servers.iter().find(|s| s.space_id == id).cloned().unwrap();
    let names: Vec<_> = server.all_channels().filter_map(|c| c.name.clone()).collect();
    assert_eq!(names.len(), Template::Community.channels(), "{names:?}");
    assert_eq!(server.categories[0].name.as_deref(), Some("Information"));
    let named = |name: &str| server.all_channels().find(|c| c.name.as_deref() == Some(name)).unwrap().room_id.clone();
    let settings = session.room_settings(&id).await.unwrap();
    assert_eq!(settings.welcome_channel, Some(named("welcome")));
    let announcements = owner_room(&session, &named("announcements")).room_id().to_owned();
    let levels = state_content(session.client(), &announcements, "m.room.power_levels").await;
    assert!(levels["events_default"].as_i64().unwrap() > 0, "members only read: {levels}");
    let general = owner_room(&session, &named("general")).room_id().to_owned();
    assert_eq!(state_content(session.client(), &general, "m.room.power_levels").await["events_default"], 0);

    let empty = session.create_server_from("Blank", None, Access::Invite, Template::Empty).await.unwrap();
    let blank = session.servers().borrow().servers.iter().find(|s| s.space_id == empty).cloned().unwrap();
    assert_eq!(blank.all_channels().count(), 0);
}

/// A timeout keeps someone to reading in every channel, says so in the
/// member list and audit log, and is lifted again.
#[tokio::test(flavor = "multi_thread")]
async fn members_can_be_timed_out() {
    use miscord_core::audit::AuditAction;
    use miscord_core::servers::Access;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "timekeeper").await;
    let loud = register(&hs, "loudmouth").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let guest = start(&hs, &localpart(&loud), &scratch_dir(), true).await;
    let server_id = session.create_server("Quiet", None, Access::Link, true).await.unwrap();
    let general = session.servers().borrow().servers.iter().find(|s| s.space_id == server_id).unwrap().categories[0]
        .channels[0]
        .room_id
        .clone();
    let link = session.server_invite_link(&server_id).await.unwrap().unwrap();
    guest.join_server(&link, &[]).await.unwrap();
    let loud_id = loud.user_id().unwrap().to_string();
    let channel = owner_room(&session, &general);
    let mut tries = 0;
    while !channel.members(matrix_sdk::RoomMemberships::JOIN).await.unwrap().iter().any(|m| m.user_id() == loud_id.as_str()) {
        tries += 1;
        assert!(tries < 100, "the guest never joined the channel");
        channel.sync_members().await.ok();
        tokio::time::sleep(Duration::from_millis(100)).await;
    }

    session.timeout_member(&server_id, &loud_id, 10, Some("shouting")).await.unwrap();
    let levels = state_content(session.client(), channel.room_id(), "m.room.power_levels").await;
    assert_eq!(levels["users"][loud_id.as_str()], -1, "{levels}");
    let groups = session.member_groups(&general, Some(&server_id)).await.unwrap();
    let them = groups.iter().flat_map(|g| &g.members).find(|m| m.user_id == loud_id).unwrap();
    assert!(them.timed_out_until.is_some());
    let mut tries = 0;
    while guest.posting(&general).await.unwrap().can_post {
        tries += 1;
        assert!(tries < 100, "the guest could still post");
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
    let log = session.audit_log(&server_id).await.unwrap();
    let entry = log.iter().find(|e| e.action == AuditAction::Timeout).expect("the timeout is in the audit log");
    assert!(entry.text.starts_with("timed out "), "{}", entry.text);
    assert_eq!(entry.reason.as_deref(), Some("shouting"));

    session.timeout_member(&server_id, &loud_id, 0, None).await.unwrap();
    let levels = state_content(session.client(), channel.room_id(), "m.room.power_levels").await;
    assert!(levels["users"].get(loud_id.as_str()).is_none(), "back to the default: {levels}");
}

/// A channel someone else creates shows up for the rest of the server by
/// itself, soon after, with its name, under either kind of sync.
#[tokio::test(flavor = "multi_thread")]
async fn a_new_channel_shows_for_everyone_soon() {
    for sliding in [true, false] {
        new_channel_shows(sliding).await;
    }
}

async fn new_channel_shows(sliding: bool) {
    use miscord_core::servers::{Access, ChannelKind};

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "builder").await;
    let member = register(&hs, "visitor").await;
    let a = start(&hs, &localpart(&owner), &scratch_dir(), sliding).await;
    let b = start(&hs, &localpart(&member), &scratch_dir(), sliding).await;
    let server = a.create_server("Workshop", None, Access::Link, true).await.unwrap();
    b.join_server(&server, &[]).await.unwrap();
    wait_for(&b, "the server", |list| list.servers.iter().any(|s| s.space_id == server)).await;

    let started = std::time::Instant::now();
    let channel = a.create_channel(&server, None, "brand-new", ChannelKind::Text, false).await.unwrap();
    let made = started.elapsed();
    wait_for(&b, "the new channel", |list| {
        list.servers
            .iter()
            .filter(|s| s.space_id == server)
            .flat_map(|s| s.all_channels())
            .any(|c| c.room_id == channel && c.name.as_deref() == Some("brand-new"))
    })
    .await;
    eprintln!("sliding {sliding}: made in {made:?}, seen by the other after {:?}", started.elapsed());
}

/// A private channel opened to the server shows for its members soon,
/// though nothing about it reaches them: the server's rooms are asked
/// about again while some are left out.
#[tokio::test(flavor = "multi_thread")]
async fn a_channel_opened_up_shows_for_everyone_soon() {
    use miscord_core::servers::{Access, ChannelKind};

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "opener").await;
    let member = register(&hs, "waiter").await;
    let a = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let b = start(&hs, &localpart(&member), &scratch_dir(), true).await;
    let server = a.create_server("Lodge", None, Access::Link, true).await.unwrap();
    b.join_server(&server, &[]).await.unwrap();
    wait_for(&b, "the server", |list| list.servers.iter().any(|s| s.space_id == server)).await;

    let channel = a.create_channel(&server, None, "back-room", ChannelKind::Text, true).await.unwrap();
    // Linked to, but hidden from the member.
    tokio::time::sleep(Duration::from_secs(1)).await;
    let shown = |list: &ServerList| {
        list.servers.iter().filter(|s| s.space_id == server).flat_map(|s| s.all_channels()).any(|c| c.room_id == channel)
    };
    assert!(!shown(&b.servers().borrow()), "a private channel shows");

    let started = std::time::Instant::now();
    a.set_private(&server, &channel, false, &[]).await.unwrap();
    wait_for(&b, "the opened channel", |list| shown(list)).await;
    eprintln!("seen after {:?}", started.elapsed());
}

/// The ID of the message now saying `text`.
fn original_id(entries: &[miscord_core::timeline::TimelineEntry], text: &str) -> String {
    use miscord_core::timeline::{EntryContent, ItemId, TimelineEntry};
    entries
        .iter()
        .find_map(|e| match e {
            TimelineEntry::Event(e) => match (&e.content, &e.id) {
                (EntryContent::Text { body, .. }, ItemId::Event(id)) if body == text => Some(id.clone()),
                _ => None,
            },
            _ => None,
        })
        .unwrap_or_else(|| panic!("no message saying {text}"))
}

/// Applies a timeline's changes to `entries`, as the app does, until `f`
/// holds.
async fn follow(
    stream: &mut (impl futures_util::Stream<Item = Vec<miscord_core::timeline::EntryDiff>> + Unpin),
    entries: &mut Vec<miscord_core::timeline::TimelineEntry>,
    case: &str,
    what: &str,
    f: &dyn Fn(&[miscord_core::timeline::TimelineEntry]) -> bool,
) {
    use futures_util::StreamExt;
    use miscord_core::timeline::EntryDiff;

    let followed = tokio::time::timeout(WAIT, async {
        while !f(entries) {
            for d in stream.next().await.expect("the timeline ended") {
                match d {
                    EntryDiff::Append { values } => entries.extend(values),
                    EntryDiff::Clear => entries.clear(),
                    EntryDiff::PushFront { value } => entries.insert(0, value),
                    EntryDiff::PushBack { value } => entries.push(value),
                    EntryDiff::PopFront => {
                        entries.remove(0);
                    }
                    EntryDiff::PopBack => {
                        entries.pop();
                    }
                    EntryDiff::Insert { index, value } => entries.insert(index as usize, value),
                    EntryDiff::Set { index, value } => entries[index as usize] = value,
                    EntryDiff::Remove { index } => {
                        entries.remove(index as usize);
                    }
                    EntryDiff::Truncate { length } => entries.truncate(length as usize),
                    EntryDiff::Reset { values } => *entries = values,
                }
            }
        }
    })
    .await;
    assert!(followed.is_ok(), "{case}: never showed {what}: {:?}", texts(entries));
}

/// Edits show in an open channel by themselves, ours and others', in
/// rooms encrypted or not, under either kind of sync: followed as the app
/// does, by the timeline's changes rather than reopening it.
#[tokio::test(flavor = "multi_thread")]
async fn edits_show_in_an_open_channel() {
    for sliding in [true, false] {
        for encrypted in [false, true] {
            edits_show(sliding, encrypted).await;
        }
    }
}

/// The id of the message saying `text`, as the app holds it.
fn sent_as(entries: &[miscord_core::timeline::TimelineEntry], text: &str) -> miscord_core::timeline::ItemId {
    use miscord_core::timeline::{EntryContent, TimelineEntry};
    entries
        .iter()
        .rev()
        .find_map(|e| match e {
            TimelineEntry::Event(e) if matches!(&e.content, EntryContent::Text { body, .. } if body == text) => Some(e.id.clone()),
            _ => None,
        })
        .unwrap()
}

async fn edits_show(sliding: bool, encrypted: bool) {
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use matrix_sdk::ruma::events::room::message::{ReplacementMetadata, RoomMessageEventContentWithoutRelation};
    use miscord_core::timeline::{EntryContent, TimelineEntry, TimelineKind};

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "editor").await;
    let friend = register(&hs, "reviser").await;
    let me = owner.user_id().unwrap().to_owned();
    let shared = create_room(&friend, "drafts", false, std::slice::from_ref(&me)).await;
    owner.join_room_by_id(&shared).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    let room = friend.get_room(&shared).unwrap();
    if encrypted {
        room.send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    }

    let session = start(&hs, &localpart(&owner), &trusting_dir(), sliding).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    tokio::time::sleep(Duration::from_secs(1)).await;
    friend.sync_once(Default::default()).await.unwrap();
    let timeline = session.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
    let (mut entries, stream) = timeline.subscribe().await;
    let mut stream = Box::pin(stream);
    let case = format!("sliding {sliding}, encrypted {encrypted}");
    // Theirs.
    let original = room.send(RoomMessageEventContent::text_plain("their frist draft")).await.unwrap().response.event_id;
    follow(&mut stream, &mut entries, &case, "their message", &|e| texts(e).contains(&"their frist draft")).await;
    let fixed = RoomMessageEventContentWithoutRelation::text_plain("their first draft")
        .make_replacement(ReplacementMetadata::new(original, None));
    room.send(fixed).await.unwrap();
    follow(&mut stream, &mut entries, &case, "their edit", &|e| texts(e).contains(&"their first draft")).await;

    // Ours.
    timeline.send(&Draft::from("my frist draft"), None).await.unwrap();
    let sent = |e: &[TimelineEntry]| {
        e.iter().find_map(|e| match e {
            TimelineEntry::Event(e) if matches!(&e.content, EntryContent::Text { body, .. } if body == "my frist draft") => {
                matches!(e.id, miscord_core::timeline::ItemId::Event(_)).then(|| e.id.clone())
            }
            _ => None,
        })
    };
    follow(&mut stream, &mut entries, &case, "my message, sent", &|e| sent(e).is_some()).await;
    timeline.edit(&sent(&entries).unwrap(), &Draft::from("my first draft")).await.unwrap();
    follow(&mut stream, &mut entries, &case, "my edit", &|e| texts(e).contains(&"my first draft") && !texts(e).contains(&"my frist draft"))
        .await;
    // Again, as the up arrow does it, the newest message's entry as shown.
    timeline.edit(&sent_as(&entries, "my first draft"), &Draft::from("my second draft")).await.unwrap();
    follow(&mut stream, &mut entries, &case, "my second edit", &|e| texts(e).contains(&"my second draft") && !texts(e).contains(&"my first draft"))
        .await;
    timeline.edit(&sent_as(&entries, "my second draft"), &Draft::from("my first draft")).await.unwrap();
    follow(&mut stream, &mut entries, &case, "my third edit", &|e| texts(e).contains(&"my first draft") && !texts(e).contains(&"my second draft"))
        .await;
    // What they said before, oldest first; someone else's "edit" isn't one.
    let theirs = original_id(&entries, "their first draft");
    owner.sync_once(Default::default()).await.unwrap();
    let imposter = RoomMessageEventContentWithoutRelation::text_plain("not what they said")
        .make_replacement(ReplacementMetadata::new(theirs.as_str().try_into().unwrap(), None));
    owner.get_room(&shared).unwrap().send(imposter).await.unwrap();
    let said = |versions: Vec<miscord_core::timeline::EditVersion>| -> Vec<String> {
        versions
            .into_iter()
            .map(|v| match v.content {
                EntryContent::Text { body, .. } => body,
                other => panic!("{other:?}"),
            })
            .collect()
    };
    assert_eq!(said(timeline.edit_history(&theirs).await.unwrap()), ["their frist draft", "their first draft"], "{case}");
    let mine = original_id(&entries, "my first draft");
    let history = timeline.edit_history(&mine).await.unwrap();
    assert!(history.windows(2).all(|w| w[0].timestamp_ms <= w[1].timestamp_ms), "{case}");
    assert_eq!(said(history), ["my frist draft", "my first draft", "my second draft", "my first draft"], "{case}");
    // Sent and edited at once, before the server's had it back.
    timeline.send(&Draft::from("quick frist"), None).await.unwrap();
    follow(&mut stream, &mut entries, &case, "quick message", &|e| texts(e).contains(&"quick frist")).await;
    timeline.edit(&sent_as(&entries, "quick frist"), &Draft::from("quick first")).await.unwrap();
    follow(&mut stream, &mut entries, &case, "quick edit", &|e| texts(e).contains(&"quick first") && !texts(e).contains(&"quick frist"))
        .await;

    // Opened at an older message, as by Jump: edits still show.
    let (theirs, mine) = (original_id(&entries, "their first draft"), original_id(&entries, "my first draft"));
    let focused = session.timeline_around(shared.as_str(), TimelineKind::Standalone, &theirs).await.unwrap();
    let (mut entries, stream) = focused.subscribe().await;
    let mut stream = Box::pin(stream);
    let case = format!("{case}, focused");
    follow(&mut stream, &mut entries, &case, "the messages", &|e| texts(e).contains(&"my first draft")).await;
    let fixed = RoomMessageEventContentWithoutRelation::text_plain("their final draft")
        .make_replacement(ReplacementMetadata::new(theirs.as_str().try_into().unwrap(), None));
    room.send(fixed).await.unwrap();
    follow(&mut stream, &mut entries, &case, "their edit", &|e| texts(e).contains(&"their final draft")).await;
    focused.edit(&miscord_core::timeline::ItemId::Event(mine), &Draft::from("my final draft")).await.unwrap();
    follow(&mut stream, &mut entries, &case, "my edit", &|e| texts(e).contains(&"my final draft")).await;
    drop(stream);
}

/// Notifications for encrypted messages say what they say, the key waited
/// for when it comes after the message, under either kind of sync.
#[tokio::test(flavor = "multi_thread")]
async fn encrypted_messages_notify_with_their_text() {
    for sliding in [true, false] {
        encrypted_notifications(sliding).await;
    }
}

async fn encrypted_notifications(sliding: bool) {
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "reader").await;
    let friend = register(&hs, "whisperer").await;
    let me = owner.user_id().unwrap().to_owned();
    let secret = create_room(&friend, "secret", false, std::slice::from_ref(&me)).await;
    owner.join_room_by_id(&secret).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    friend.get_room(&secret).unwrap().send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();

    let session = start(&hs, &localpart(&owner), &trusting_dir(), sliding).await;
    let mut notifications = session.notifications();
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == secret.as_str())).await;
    tokio::time::sleep(Duration::from_secs(1)).await;
    friend.sync_once(Default::default()).await.unwrap();

    let room = friend.get_room(&secret).unwrap();
    let texts = ["first, with a new key", "second", "third"];
    for text in texts {
        room.send(RoomMessageEventContent::text_plain(text)).await.unwrap();
    }
    let mut bodies = Vec::new();
    while bodies.len() < texts.len() {
        let n = tokio::time::timeout(WAIT, notifications.recv()).await.expect("a notification").unwrap();
        bodies.push(n.body);
    }
    bodies.sort();
    let mut expected: Vec<String> = texts.iter().map(|t| t.to_string()).collect();
    expected.sort();
    assert_eq!(bodies, expected, "sliding {sliding}");
}

/// Reading on one device clears the unread count on the others: the read
/// receipt is the account's, whichever device sent it. Encrypted or not,
/// with several messages waiting, as after a while away.
async fn reading_anywhere_clears_unreads_everywhere(encrypted: bool) {
    use miscord_core::timeline::TimelineKind;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "twodevices").await;
    let friend = register(&hs, "chatty").await;
    let me = owner.user_id().unwrap().to_owned();
    let shared = create_room(&friend, "everywhere", false, std::slice::from_ref(&me)).await;
    owner.join_room_by_id(&shared).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    let room = friend.get_room(&shared).unwrap();
    if encrypted {
        room.enable_encryption().await.unwrap();
    }
    let unread = |n: u64| {
        let shared = shared.clone();
        move |list: &ServerList| list.orphans.iter().any(|r| r.room_id == shared.as_str() && r.unread.notifications == n)
    };
    let desktop = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let phone = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    for s in [&desktop, &phone] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    }
    friend.sync_once(Default::default()).await.unwrap();
    for n in 1..=5 {
        room.send(RoomMessageEventContent::text_plain(format!("message {n}"))).await.unwrap();
    }
    wait_for(&desktop, "the desktop's count", unread(5)).await;
    wait_for(&phone, "the phone's count", unread(5)).await;

    let channel = desktop.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
    channel.mark_read().await.unwrap();
    wait_for(&desktop, "the desktop to clear", unread(0)).await;
    wait_for(&phone, "the phone to clear by itself", unread(0)).await;

    // And from a room's menu, the other way round.
    room.send(RoomMessageEventContent::text_plain("one more")).await.unwrap();
    wait_for(&desktop, "the desktop's new count", unread(1)).await;
    phone.mark_read(shared.as_str()).await.unwrap();
    wait_for(&desktop, "the desktop to clear by itself", unread(0)).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn reading_anywhere_clears_unreads_everywhere_unencrypted() {
    reading_anywhere_clears_unreads_everywhere(false).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn reading_anywhere_clears_unreads_everywhere_encrypted() {
    reading_anywhere_clears_unreads_everywhere(true).await;
}

/// A voice channel whose permissions don't mention calls (made by another
/// client, or an older Miscord) needs a moderator to join, as the server
/// sees it: we say so rather than fail, and one of us who may change its
/// permissions opens it to everyone by joining, as Miscord makes them.
#[tokio::test(flavor = "multi_thread")]
async fn joining_a_voice_channel_needs_connect_and_old_ones_are_opened() {
    use miscord_core::calls::{Call, NO_CONNECT};

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "voiceowner").await;
    let guest = register(&hs, "voiceguest").await;
    let mut request = CreateRoom::new();
    request.name = Some("Vox".to_owned());
    request.invite = vec![guest.user_id().unwrap().to_owned()];
    let mut content = CreationContent::new();
    content.room_type = Some(RoomType::from("org.matrix.msc3417.call"));
    request.creation_content = Some(Raw::new(&content).unwrap());
    let vox = owner.create_room(request).await.unwrap().room_id().to_owned();
    guest.join_room_by_id(&vox).await.unwrap();

    let a = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&guest), &scratch_dir(), false).await;
    for s in [&a, &b] {
        wait_for(s, "the channel", |list| list.orphans.iter().any(|r| r.room_id == vox.as_str())).await;
    }
    assert!(!b.posting(vox.as_str()).await.unwrap().can_connect, "the server would refuse them");
    assert!(a.posting(vox.as_str()).await.unwrap().can_connect);
    let refused = Call::join(&b.client().get_room(&vox).unwrap()).await.err().expect("refused");
    assert_eq!(refused.to_string(), NO_CONNECT);

    let call = Call::join(&a.client().get_room(&vox).unwrap()).await.unwrap();
    call.leave().await.unwrap();
    tokio::time::timeout(WAIT, async {
        while !b.posting(vox.as_str()).await.unwrap().can_connect {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("the owner joining opened it to everyone");
    let call = Call::join(&b.client().get_room(&vox).unwrap()).await.unwrap();
    call.leave().await.unwrap();
}

/// As on a phone verified by the recovery key: it has the account's keys
/// from the backup, so a newer session it matches emoji with is verified.
#[tokio::test(flavor = "multi_thread")]
async fn a_session_verified_by_recovery_key_vouches_for_the_next() {
    use futures_util::StreamExt;
    use miscord_core::verification::Step;

    let hs = homeserver_or_skip!();
    let user = register(&hs, "recovered").await;
    let name = localpart(&user);
    let verified = |session: Arc<Session>, what: &'static str| async move {
        tokio::time::timeout(WAIT, async {
            let mut security = Box::pin(session.security());
            while let Some(s) = security.next().await {
                if s.verified {
                    return;
                }
            }
        })
        .await
        .unwrap_or_else(|_| panic!("{what}"));
    };
    let first = start(&hs, &name, &scratch_dir(), true).await;
    verified(first.clone(), "the first session sets up cross-signing").await;
    let key = first.enable_recovery(None).await.unwrap();
    let phone = start(&hs, &name, &scratch_dir(), true).await;
    phone.recover(&key).await.unwrap();
    verified(phone.clone(), "the recovery key verifies the phone").await;
    first.client().logout().await.ok();

    let desktop = start(&hs, &name, &scratch_dir(), true).await;
    let mut asked = phone.verification_requests();
    for (session, other) in [(&desktop, &phone), (&phone, &desktop)] {
        let device = other.client().device_id().unwrap().to_owned();
        tokio::time::timeout(WAIT, async {
            while session.client().encryption().get_device(user.user_id().unwrap(), &device).await.unwrap().is_none() {
                tokio::time::sleep(Duration::from_millis(300)).await;
            }
        })
        .await
        .expect("both sessions know each other");
    }
    let ours = tokio::time::timeout(WAIT, async {
        loop {
            if let Ok(v) = desktop.verify_this_session().await {
                return v;
            }
            tokio::time::sleep(Duration::from_millis(500)).await;
        }
    })
    .await
    .expect("the request goes out");
    tokio::time::timeout(WAIT, asked.wait_for(Option::is_some)).await.expect("the phone is asked").unwrap();
    let theirs = asked.borrow().clone().unwrap();
    theirs.accept().await.unwrap();
    for v in [&ours, &theirs] {
        tokio::time::timeout(WAIT, v.steps().wait_for(|s| matches!(s, Step::Emojis(_)))).await.expect("emoji").unwrap();
    }
    ours.confirm().await.unwrap();
    theirs.confirm().await.unwrap();
    for v in [&ours, &theirs] {
        tokio::time::timeout(WAIT, v.steps().wait_for(|s| *s == Step::Done)).await.expect("done").unwrap();
    }
    verified(desktop, "the phone vouches for the desktop").await;
}

/// Editing or deleting a message the timeline no longer holds, as just
/// after the connection came back, goes through the room instead of
/// failing with "Event not found in timeline".
#[tokio::test(flavor = "multi_thread")]
async fn edits_and_deletes_work_without_the_timeline() {
    use matrix_sdk::room::{IncludeRelations, RelationsOptions};
    use matrix_sdk::ruma::events::relation::RelationType;
    use matrix_sdk::ruma::events::room::message::RoomMessageEventContent;
    use miscord_core::timeline::{ItemId, TimelineKind};

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "longago").await;
    let room_id = create_room(&owner, "history", false, &[]).await;
    let room = owner.get_room(&room_id).unwrap();
    let send = |text: &str| room.send(RoomMessageEventContent::text_plain(text));
    let edited = send("an old typo").await.unwrap().response.event_id;
    let deleted = send("an old mistake").await.unwrap().response.event_id;
    for n in 0..60 {
        send(&format!("filler {n}")).await.unwrap();
    }
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    let channel = session.timeline(room_id.as_str(), TimelineKind::Standalone, None).await.unwrap();

    channel.edit(&ItemId::Event(edited.to_string()), &Draft::from("an old fix")).await.unwrap();
    channel.redact(&ItemId::Event(deleted.to_string()), Some("oops")).await.unwrap();

    let options = RelationsOptions {
        include_relations: IncludeRelations::RelationsOfType(RelationType::Replacement),
        ..Default::default()
    };
    let replacements = room.relations(edited.clone(), options).await.unwrap().chunk;
    let edit: serde_json::Value = serde_json::from_str(replacements[0].raw().json().get()).unwrap();
    assert_eq!(edit["content"]["m.new_content"]["body"], "an old fix");
    let gone = room.event(&deleted, None).await.unwrap();
    let gone: serde_json::Value = serde_json::from_str(gone.raw().json().get()).unwrap();
    assert!(gone["unsigned"]["redacted_because"].is_object(), "deleted: {gone}");
}

/// A big server's channels all show for someone who's joined none of
/// them, across the hierarchy's pages, as on matrix.org's own community.
#[tokio::test(flavor = "multi_thread")]
async fn a_big_servers_channels_all_show_before_joining() {
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "bigspace").await;
    let visitor = register(&hs, "visitor").await;
    let space = create_room(&owner, "Huge", true, &[]).await;
    let public = |room: &matrix_sdk::Room| {
        let room = room.clone();
        async move {
            use matrix_sdk::ruma::events::room::join_rules::{JoinRule as Rule, RoomJoinRulesEventContent};
            room.send_state_event(RoomJoinRulesEventContent::new(Rule::Public)).await.unwrap();
        }
    };
    public(&owner.get_room(&space).unwrap()).await;
    for n in 0..45 {
        let channel = create_room(&owner, &format!("channel-{n}"), false, &[]).await;
        public(&owner.get_room(&channel).unwrap()).await;
        add_child(&owner, &space, &channel).await;
    }
    visitor.join_room_by_id(&space).await.unwrap();
    let all = |list: &ServerList| list.servers.iter().any(|s| s.space_id == space.as_str() && s.all_channels().count() == 45);
    let dir = scratch_dir();
    let (session, secret) = Session::login(&dir, &hs, &localpart(&visitor), PASSWORD, None).await.unwrap();
    let session = Arc::new(session);
    let syncing = session.clone();
    let sync = tokio::spawn(async move { syncing.sync(|_| {}).await });
    wait_for(&session, "all 45 channels", all).await;

    // Started again: they're there at once, before any sync or asking.
    sync.abort();
    let _ = sync.await;
    drop(session);
    tokio::time::sleep(Duration::from_millis(500)).await;
    let again = Session::restore(&dir, &secret, None).await.unwrap();
    assert!(all(&again.servers().borrow()), "the kept hierarchy shows the channels on starting");
}

/// A saved sign-in whose encrypted store is gone isn't restored: that
/// would make new keys under the old device ID, which no other session
/// would trust again. The device is left signed in, in case its store
/// lives on elsewhere.
#[tokio::test(flavor = "multi_thread")]
async fn a_sign_in_without_its_store_asks_to_sign_in_again() {
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "lostkeys").await;
    let dir = scratch_dir();
    let (session, secret) = Session::login(&dir, &hs, &localpart(&owner), PASSWORD, None).await.unwrap();
    let device = session.client().device_id().unwrap().to_owned();
    drop(session);
    tokio::time::sleep(Duration::from_millis(300)).await;

    let moved = scratch_dir();
    let error = Session::restore(&moved, &secret, None).await.err().expect("not restored without its store");
    assert!(matches!(error, miscord_core::Error::StoreMissing), "{error}");
    assert_eq!(error.to_string(), miscord_core::session::STORE_MISSING);
    let devices = owner.devices().await.unwrap().devices;
    assert!(devices.iter().any(|d| d.device_id == device), "the device isn't signed out");

    // With its store, it opens as before.
    Session::restore(&dir, &secret, None).await.unwrap();
}

/// A session whose keys were made anew under the same device ID, as by a
/// copy of the app with an empty store, finds out, so it can sign in anew.
#[tokio::test(flavor = "multi_thread")]
async fn a_session_finds_out_its_keys_changed_under_it() {
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "twokeys").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    let device = session.client().device_id().unwrap().to_owned();
    tokio::time::timeout(WAIT, async {
        while session.client().encryption().get_own_device().await.ok().flatten().is_none() {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .unwrap();
    tokio::time::sleep(Duration::from_secs(1)).await;
    assert!(!session.keys_changed().await.unwrap(), "its own keys, as uploaded");

    // Another client, with an empty store, signs in as the same device.
    let impostor = Client::builder().homeserver_url(&hs).build().await.unwrap();
    impostor
        .matrix_auth()
        .login_username(owner.user_id().unwrap(), PASSWORD)
        .device_id(device.as_str())
        .await
        .unwrap();
    impostor.sync_once(Default::default()).await.unwrap();
    tokio::time::timeout(WAIT, async {
        while !session.keys_changed().await.unwrap() {
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    })
    .await
    .expect("the session sees the server holds other keys for it");
}

/// A GIF from the search goes as its link, which any client shows, with
/// what Miscord needs to show it inline beside it, and no preview: the
/// homeserver shouldn't keep a copy. Another device shows it as a GIF.
#[tokio::test(flavor = "multi_thread")]
async fn gifs_go_as_links_and_show_as_gifs() {
    use miscord_core::gifs::ExternalGif;
    use miscord_core::timeline::{EntryContent, TimelineEntry, TimelineKind};
    let hs = homeserver_or_skip!();
    let me = register(&hs, "gifter").await;
    let room_id = create_room(&me, "reactions", false, &[]).await;
    let laptop = start(&hs, &localpart(&me), &scratch_dir(), false).await;
    let phone = start(&hs, &localpart(&me), &scratch_dir(), false).await;
    for session in [&laptop, &phone] {
        wait_for(session, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    }
    let gif = ExternalGif {
        url: "https://static.klipy.com/ii/abc/14/af/eUb.webp".into(),
        link: "https://static.klipy.com/ii/abc/14/af/um0.gif".into(),
        width: 249,
        height: 140,
        title: "Hello".into(),
        sticker: false,
    };
    let sending = laptop.timeline(room_id.as_str(), TimelineKind::Standalone, None).await.unwrap();
    sending.send_gif(&gif).await.unwrap();

    let shown = phone.timeline(room_id.as_str(), TimelineKind::Standalone, None).await.unwrap();
    wait_for_entries(&shown, "the GIF", |entries| {
        entries.iter().any(|e| matches!(e, TimelineEntry::Event(e) if e.content == EntryContent::Gif(gif.clone())))
    })
    .await;

    // What other clients get: the link alone, previewed by nobody.
    let id = shown.subscribe().await.0.iter().find_map(|e| match e {
        TimelineEntry::Event(e) if matches!(e.content, EntryContent::Gif(_)) => match &e.id {
            miscord_core::timeline::ItemId::Event(id) => Some(id.clone()),
            _ => None,
        },
        _ => None,
    });
    let room = phone.client().get_room(&room_id).unwrap();
    let event_id = matrix_sdk::ruma::OwnedEventId::try_from(id.expect("the GIF's event").as_str()).unwrap();
    let raw = room.event(&event_id, None).await.unwrap().into_raw();
    let content: serde_json::Value = raw.get_field("content").unwrap().unwrap();
    assert_eq!(content["body"], gif.link);
    assert_eq!(content["com.beeper.linkpreviews"], serde_json::json!([]));
    assert_eq!(content["com.miscord.gif"]["url"], gif.url);
    // Notifications and search say what it is, not the link.
    let described = miscord_core::notifications::describe_message(&room, &raw).await.unwrap();
    assert_eq!(described.body, "Hello (GIF)");
}

#[tokio::test(flavor = "multi_thread")]
async fn servers_greet_newcomers_with_a_guide() {
    use miscord_core::servers::{Access, ChannelKind, GuideChannel, ServerGuide};
    const PNG: &[u8] = include_bytes!("../../../../app/test/fixtures/avatar0.png");
    let hs = homeserver_or_skip!();
    let host = register(&hs, "host").await;
    let newcomer = register(&hs, "newcomer").await;
    let session = start(&hs, &localpart(&host), &scratch_dir(), true).await;
    let second = start(&hs, &localpart(&newcomer), &scratch_dir(), true).await;
    let server = |list: &ServerList, id: &str| list.servers.iter().find(|s| s.space_id == id).cloned();
    let server_id = session.create_server("Greenhouse", None, Access::Link, true).await.unwrap();
    let intro = session.create_channel(&server_id, None, "introductions", ChannelKind::Text, true).await.unwrap();

    session.set_server_tagline(&server_id, Some("  Plants and the people who love them ")).await.unwrap();
    assert!(session.set_server_tagline(&server_id, Some(&"x".repeat(121))).await.is_err());
    session.set_server_splash(&server_id, Some((PNG.to_vec(), "splash.png".into()))).await.unwrap();
    let guide = ServerGuide {
        welcome: Some("Welcome in!".into()),
        rules: vec!["Be kind".into(), " ".into()],
        channels: vec![GuideChannel { room_id: intro.clone(), note: Some("Say hello".into()) }],
    };
    session.set_server_guide(&server_id, Some(guide)).await.unwrap();

    let settings = session.room_settings(&server_id).await.unwrap();
    assert_eq!(settings.tagline.as_deref(), Some("Plants and the people who love them"));
    assert!(settings.splash_url.as_deref().is_some_and(|u| u.starts_with("mxc://")));
    let saved = settings.guide.unwrap();
    assert_eq!(saved.rules, ["Be kind"]);
    assert_eq!(saved.channels, [GuideChannel { room_id: intro.clone(), note: Some("Say hello".into()) }]);
    wait_for(&session, "the guide in the list", |list| {
        server(list, &server_id).is_some_and(|s| s.has_guide && s.tagline.is_some())
    })
    .await;

    // A newcomer sees it all once in.
    let link = session.server_invite_link(&server_id).await.unwrap().unwrap();
    second.join_server(&link, &[]).await.unwrap();
    wait_for(&second, "the server's guide, with both of us in", |list| {
        server(list, &server_id).is_some_and(|s| s.has_guide && s.member_count == 2)
    })
    .await;
    let look = second.server_look(&server_id).await;
    assert_eq!(look.guide.and_then(|g| g.welcome).as_deref(), Some("Welcome in!"));
    assert_eq!(look.tagline.as_deref(), Some("Plants and the people who love them"));

    // An empty guide is none.
    session.set_server_guide(&server_id, Some(ServerGuide::default())).await.unwrap();
    assert_eq!(session.room_settings(&server_id).await.unwrap().guide, None);
    wait_for(&session, "the guide gone", |list| server(list, &server_id).is_some_and(|s| !s.has_guide)).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn sessions_say_what_they_are_and_can_be_silenced() {
    let hs = homeserver_or_skip!();
    let user = register(&hs, "twodevices").await;
    let laptop = start(&hs, &localpart(&user), &scratch_dir(), true).await;
    let phone = start(&hs, &localpart(&user), &scratch_dir(), true).await;
    let phone_id = phone.device_id().unwrap();
    phone.announce_client("0.11.0", "Android").await.unwrap();
    phone.set_pusher("phone-key", "http://localhost:9/_matrix/push/v1/notify", "Phone").await.unwrap();

    // The laptop learns which app the phone is from account data sync brings.
    let phone_seen = || async {
        laptop.devices().await.unwrap().into_iter().find(|d| d.device_id == phone_id).unwrap()
    };
    let deadline = tokio::time::Instant::now() + WAIT;
    let mut seen = phone_seen().await;
    while seen.app_name.is_none() && tokio::time::Instant::now() < deadline {
        tokio::time::sleep(Duration::from_millis(200)).await;
        seen = phone_seen().await;
    }
    assert_eq!(
        (seen.app_name.as_deref(), seen.app_version.as_deref(), seen.os.as_deref()),
        (Some("Miscord"), Some("0.11.0"), Some("Android"))
    );
    assert!(seen.pushed && seen.notifications);

    // Silenced from the laptop: its pusher goes off, and the phone hears.
    laptop.set_device_notifications(&phone_id, false).await.unwrap();
    let deadline = tokio::time::Instant::now() + WAIT;
    while !phone.notifications_silenced().await && tokio::time::Instant::now() < deadline {
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
    assert!(phone.notifications_silenced().await);
    assert!(!phone_seen().await.notifications);
    laptop.set_device_notifications(&phone_id, true).await.unwrap();
    assert!(phone_seen().await.notifications);
}

/// Adding a bot to a channel raises it to the level it needs and invites
/// it, never lowering it; removing takes it out and back down.
#[tokio::test(flavor = "multi_thread")]
async fn bots_are_added_raised_and_removed() {
    use matrix_sdk::config::SyncSettings;
    use matrix_sdk::ruma::events::room::power_levels::UserPowerLevel;
    use matrix_sdk::ruma::Int;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "botowner").await;
    let bot = register(&hs, "helperbot").await;
    let bot_id = bot.user_id().unwrap().to_owned();
    let channel = create_room(&owner, "bots", false, &[]).await;
    owner.sync_once(SyncSettings::default()).await.unwrap();
    let room = owner.get_room(&channel).unwrap();
    let level = |room: matrix_sdk::Room, user: OwnedUserId| async move {
        room.sync_up().await;
        match room.power_levels().await.unwrap().for_user(&user) {
            UserPowerLevel::Int(l) => i64::from(l),
            _ => i64::MAX,
        }
    };

    miscord_core::bots::add(&room, &bot_id, 50).await.unwrap();
    owner.sync_once(SyncSettings::default()).await.unwrap();
    assert_eq!(level(room.clone(), bot_id.clone()).await, 50);
    assert!(miscord_core::bots::in_or_invited(&room, &bot_id).await, "invited");
    bot.join_room_by_id(&channel).await.unwrap();

    // Already higher: left as it is, and not invited again.
    room.update_power_levels(vec![(&bot_id, Int::from(75))]).await.unwrap();
    owner.sync_once(SyncSettings::default()).await.unwrap();
    miscord_core::bots::add(&room, &bot_id, 50).await.unwrap();
    owner.sync_once(SyncSettings::default()).await.unwrap();
    assert_eq!(level(room.clone(), bot_id.clone()).await, 75, "never lowered");

    miscord_core::bots::remove(&room, &bot_id).await.unwrap();
    owner.sync_once(SyncSettings::default()).await.unwrap();
    assert_eq!(level(room.clone(), bot_id.clone()).await, 0);
    assert!(!miscord_core::bots::in_or_invited(&room, &bot_id).await, "out");
}

/// A game server's status card, as the Workflows bot posts it: drawn as a
/// card from its content, and as its latest edit says when it changes.
#[tokio::test(flavor = "multi_thread")]
async fn game_server_cards_show_and_follow_their_edits() {
    use miscord_core::servers::{Access, ChannelKind};
    use miscord_core::timeline::{EntryContent, TimelineEntry, TimelineKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "gamer").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let server_id = session.create_server("Craft", None, Access::Invite, false).await.unwrap();
    let status = session.create_channel(&server_id, None, "status", ChannelKind::Text, false).await.unwrap();
    let room = session.client().get_room(&OwnedRoomId::try_from(status.as_str()).unwrap()).unwrap();
    let card = |up: bool, players: u32| {
        serde_json::json!({
            "msgtype": "m.notice", "body": "🟢 Survival", "m.mentions": {},
            "com.miscord.game_server": {"game": "minecraft", "address": "mc.example.org", "name": "Survival",
                "up": up, "players": players, "max": 20, "since": 1000},
        })
    };
    let sent = room.send_raw("m.room.message", card(true, 3)).await.unwrap();
    let timeline = session.timeline(&status, TimelineKind::ServerChannel, None).await.unwrap();
    let shows = |up: bool, players: u32| {
        move |entries: &[TimelineEntry]| {
            entries.iter().any(|e| match e {
                TimelineEntry::Event(e) => matches!(&e.content,
                    EntryContent::GameServer(s) if s.name == "Survival" && s.up == up && s.players == players),
                _ => false,
            })
        }
    };
    wait_for_entries(&timeline, "the card", shows(true, 3)).await;
    let mut edit = card(false, 0);
    edit["body"] = "* 🔴 Survival".into();
    edit["m.new_content"] = card(false, 0);
    edit["m.relates_to"] = serde_json::json!({"rel_type": "m.replace", "event_id": sent.response.event_id});
    room.send_raw("m.room.message", edit).await.unwrap();
    wait_for_entries(&timeline, "the card, down", shows(false, 0)).await;
}

/// A channel's webhooks through hookshot's widget API (the test
/// homeserver runs it on localhost:9002): made with a URL that posts in
/// the channel, renamed, listed without its URL for someone who can't
/// change it, and removed, its URL then refused.
#[tokio::test(flavor = "multi_thread")]
async fn webhooks_are_made_used_renamed_and_removed() {
    use matrix_sdk::config::SyncSettings;
    use miscord_core::hookshot::{self, HookKind, Hookshot};

    let hs = homeserver_or_skip!();
    let hookshot = Hookshot { bot: "@hookshot:localhost".into(), api: "http://localhost:9002/widgetapi".into() };
    let owner = register(&hs, "hookowner").await;
    let guest = register(&hs, "hookguest").await;
    let channel = create_room(&owner, "builds", false, &[guest.user_id().unwrap().to_owned()]).await;
    guest.join_room_by_id(&channel).await.unwrap();
    owner.sync_once(SyncSettings::default()).await.unwrap();
    let room = owner.get_room(&channel).unwrap();
    let bot = OwnedUserId::try_from(hookshot.bot.as_str()).unwrap();
    miscord_core::bots::add(&room, &bot, 50).await.unwrap();

    let id = channel.as_str();
    assert!(hookshot::create_webhook(&owner, &hookshot, id, "ci").await.is_err(), "too short a name");
    let hook = hookshot::create_webhook(&owner, &hookshot, id, "CI builds").await.unwrap();
    assert_eq!(hook.kind, HookKind::Webhook);
    let url = hook.url.clone().expect("its URL, for whoever made it");

    let posted = matrix_sdk::reqwest::Client::new()
        .post(&url)
        .header("Content-Type", "application/json")
        .body(r#"{"text":"Build 42 passed"}"#)
        .send()
        .await
        .unwrap();
    assert!(posted.status().is_success());
    let mut seen = false;
    for _ in 0..20 {
        owner.sync_once(SyncSettings::default()).await.unwrap();
        let messages = room.messages(matrix_sdk::room::MessagesOptions::backward()).await.unwrap();
        seen = messages.chunk.iter().any(|e| e.raw().json().get().contains("Build 42 passed"));
        if seen {
            break;
        }
        tokio::time::sleep(std::time::Duration::from_millis(250)).await;
    }
    assert!(seen, "the webhook posted in the channel");

    let renamed = hookshot::rename(&owner, &hookshot, id, &hook, "Nightly builds").await.unwrap();
    assert_eq!(renamed.name, "Nightly builds");
    let theirs = hookshot::list(&guest, &hookshot, id).await.unwrap();
    assert_eq!(theirs.len(), 1);
    assert_eq!(theirs[0].name, "Nightly builds");
    assert_eq!(theirs[0].url, None, "no URL for someone who can't change it");
    assert!(!theirs[0].can_edit);
    assert!(hookshot::remove(&guest, &hookshot, id, &hook.id).await.is_err(), "nor may they remove it");
    assert!(hookshot::create_feed(&owner, &hookshot, id, "ftp://x.test/feed", "").await.is_err());

    hookshot::remove(&owner, &hookshot, id, &hook.id).await.unwrap();
    assert!(hookshot::list(&owner, &hookshot, id).await.unwrap().is_empty());
    let after = matrix_sdk::reqwest::Client::new().post(&url).body("{}").send().await.unwrap();
    assert!(!after.status().is_success(), "its URL no longer works");
}

/// A message from someone else marks its channel and server unread, even
/// in a channel that only notifies on mentions, where the server counts
/// nothing and only our own count of unread messages shows it.
/// Whether, and how, the app was away when a message came.
#[derive(Clone, Copy, PartialEq, Eq)]
enum Away {
    No,
    /// Closed, then opened again.
    Reopened,
    /// Closed; a background check found it, then the app opened in the
    /// same process.
    Checked,
    /// Closed; a background check found it, then the app opened afresh.
    CheckedThenReopened,
}

async fn new_messages_mark_channels_unread(sliding: bool, mentions_only: bool, away: Away) {
    use matrix_sdk::notification_settings::RoomNotificationMode;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "owner").await;
    let friend = register(&hs, "friend").await;
    let space = create_room(&owner, "Unread Server", true, &[]).await;
    let general = create_room(&owner, "general", false, &[friend.user_id().unwrap().to_owned()]).await;
    add_child(&owner, &space, &general).await;
    friend.join_room_by_id(&general).await.unwrap();
    if mentions_only {
        owner
            .notification_settings()
            .await
            .set_room_notification_mode(&general, RoomNotificationMode::MentionsAndKeywordsOnly)
            .await
            .unwrap();
    }
    // Something of our own read first, as when you've been in the channel.
    owner.get_room(&general).unwrap().send(RoomMessageEventContent::text_plain("mine")).await.unwrap();

    let dir = scratch_dir();
    let (session, secret) = Session::login(&dir, &hs, &localpart(&owner), PASSWORD, None).await.unwrap();
    let mut session = Arc::new(session);
    if !sliding {
        session.disable_sliding_sync();
    }
    let syncing = session.clone();
    let mut task = tokio::spawn(async move { syncing.sync(|_| {}).await });
    let channel_read = |list: &ServerList| {
        list.servers.iter().find(|s| s.space_id == space.as_str()).and_then(|s| {
            s.all_channels().find(|c| c.room_id == general.as_str()).map(|c| (c.unread, s.unread))
        })
    };
    wait_for(&session, "the channel", |list| channel_read(list).is_some()).await;
    let (before, _) = channel_read(&session.servers().borrow()).unwrap();
    assert!(!before.has_unread, "our own message isn't unread: {before:?}");

    tokio::time::sleep(Duration::from_secs(2)).await;
    if away != Away::No {
        // Closed while it comes, then opened again.
        task.abort();
        let _ = task.await;
        drop(session);
        friend.get_room(&general).unwrap().send(RoomMessageEventContent::text_plain("new here")).await.unwrap();
        session = Arc::new(Session::restore(&dir, &secret, None).await.unwrap());
        if !sliding {
            session.disable_sliding_sync();
        }
        if away != Away::Reopened {
            // A background check finds it first.
            session.background_check(Duration::from_secs(15)).await.unwrap();
        }
        if away == Away::CheckedThenReopened {
            drop(session);
            session = Arc::new(Session::restore(&dir, &secret, None).await.unwrap());
            if !sliding {
                session.disable_sliding_sync();
            }
        }
        let syncing = session.clone();
        task = tokio::spawn(async move { syncing.sync(|_| {}).await });
    } else {
        friend.get_room(&general).unwrap().send(RoomMessageEventContent::text_plain("new here")).await.unwrap();
    }
    wait_for(&session, "the channel and server unread", |list| {
        channel_read(list).is_some_and(|(channel, server)| channel.has_unread && server.has_unread)
    })
    .await;
    task.abort();
}

#[tokio::test(flavor = "multi_thread")]
async fn sliding_sync_marks_channels_unread() {
    new_messages_mark_channels_unread(true, false, Away::No).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn sliding_sync_marks_mentions_only_channels_unread() {
    new_messages_mark_channels_unread(true, true, Away::No).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn plain_sync_marks_channels_unread() {
    new_messages_mark_channels_unread(false, false, Away::No).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn plain_sync_marks_mentions_only_channels_unread() {
    new_messages_mark_channels_unread(false, true, Away::No).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn sliding_sync_marks_channels_unread_while_away() {
    new_messages_mark_channels_unread(true, false, Away::Reopened).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn sliding_sync_marks_mentions_only_channels_unread_while_away() {
    new_messages_mark_channels_unread(true, true, Away::Reopened).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn plain_sync_marks_mentions_only_channels_unread_while_away() {
    new_messages_mark_channels_unread(false, true, Away::Reopened).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn sliding_sync_marks_channels_unread_after_a_background_check() {
    new_messages_mark_channels_unread(true, false, Away::Checked).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn sliding_sync_marks_mentions_only_channels_unread_after_a_background_check() {
    new_messages_mark_channels_unread(true, true, Away::Checked).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn sliding_sync_marks_channels_unread_after_a_background_check_and_reopening() {
    new_messages_mark_channels_unread(true, false, Away::CheckedThenReopened).await;
}

#[tokio::test(flavor = "multi_thread")]
async fn plain_sync_marks_channels_unread_after_a_background_check_and_reopening() {
    new_messages_mark_channels_unread(false, false, Away::CheckedThenReopened).await;
}

/// Two accounts signed in at once in one process, as the app keeps them:
/// each has its own store and cache folder, sees only its own rooms, and
/// is told only of its own messages.
#[tokio::test(flavor = "multi_thread")]
async fn two_accounts_keep_apart() {
    let hs = homeserver_or_skip!();
    let me = register(&hs, "me").await;
    let work = register(&hs, "work").await;
    let friend = register(&hs, "friend").await;
    let mine = create_room(&friend, "mine only", false, &[me.user_id().unwrap().to_owned()]).await;
    me.join_room_by_id(&mine).await.unwrap();
    let theirs = create_room(&friend, "work only", false, &[work.user_id().unwrap().to_owned()]).await;
    work.join_room_by_id(&theirs).await.unwrap();

    // Caches under one base, as the app has them.
    let base = scratch_dir();
    let caches = base.join("cache");
    miscord_core::session::set_cache_dir(caches.clone());
    let (me_dir, work_dir) = (base.join("matrix"), base.join("matrix-b2"));
    let me_session = start(&hs, &localpart(&me), &me_dir, true).await;
    let work_session = start(&hs, &localpart(&work), &work_dir, true).await;

    let has = |list: &ServerList, room: &OwnedRoomId| list.orphans.iter().any(|r| r.room_id == room.as_str());
    wait_for(&me_session, "my room", |list| has(list, &mine)).await;
    wait_for(&work_session, "the work room", |list| has(list, &theirs)).await;
    assert!(!has(&me_session.servers().borrow(), &theirs), "the work room reached my account");
    assert!(!has(&work_session.servers().borrow(), &mine), "my room reached the work account");

    let mut me_told = me_session.notifications();
    let mut work_told = work_session.notifications();
    tokio::time::sleep(Duration::from_secs(2)).await;
    friend.get_room(&theirs).unwrap().send(RoomMessageEventContent::text_plain("for work")).await.unwrap();
    let n = tokio::time::timeout(WAIT, work_told.recv()).await.expect("no notification").unwrap();
    assert_eq!(n.room_id, theirs.as_str());
    tokio::time::sleep(Duration::from_secs(2)).await;
    assert!(me_told.try_recv().is_err(), "the work message notified my account");

    // Each store's caches in a folder of its own.
    for dir in [caches.join("matrix"), caches.join("matrix-b2")] {
        let names: Vec<_> = std::fs::read_dir(&dir)
            .unwrap_or_else(|e| panic!("{}: {e}", dir.display()))
            .map(|e| e.unwrap().file_name().into_string().unwrap())
            .collect();
        assert!(names.iter().any(|n| n.starts_with("matrix-sdk-event-cache")), "{}: {names:?}", dir.display());
    }
    assert!(!me_dir.join("store").read_dir().unwrap().any(|e| {
        e.unwrap().file_name().to_string_lossy().starts_with("matrix-sdk-event-cache")
    }));
}

/// Messages sent later wait on the homeserver, encrypted where the room
/// is, listed (and read) from there; they can be changed, sent at once or
/// cancelled, and go out by themselves when due. Too far off for the
/// homeserver, they're held on the device instead.
#[tokio::test(flavor = "multi_thread")]
async fn messages_go_out_later() {
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::timeline::TimelineKind;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "later").await;
    let friend = register(&hs, "reader").await;
    let me = owner.user_id().unwrap().to_owned();
    let secret = create_room(&friend, "secret", false, std::slice::from_ref(&me)).await;
    let plain = create_room(&friend, "plain", false, std::slice::from_ref(&me)).await;
    owner.join_room_by_id(&secret).await.unwrap();
    owner.join_room_by_id(&plain).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    friend.get_room(&secret).unwrap().send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    let first = friend.get_room(&plain).unwrap().send(RoomMessageEventContent::text_plain("first")).await.unwrap();
    let first = first.response.event_id.to_string();

    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    wait_for(&session, "both rooms", |list| list.orphans.len() == 2).await;
    session.client().encryption().wait_for_e2ee_initialization_tasks().await;
    let now = SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_millis() as u64;
    let hour = 3_600_000;

    let a = session.schedule_message(secret.as_str(), &Draft::from("**hidden** plans"), None, None, now + hour).await.unwrap();
    assert!(a.on_server);
    let b = session.schedule_message(plain.as_str(), &Draft::from("a reply"), Some(&first), None, now + 2 * hour).await.unwrap();
    let all = session.scheduled_messages(None).await.unwrap();
    let bodies: Vec<_> = all.iter().map(|s| s.body.as_deref()).collect();
    assert_eq!(bodies, [Some("**hidden** plans"), Some("a reply")], "decrypted, soonest first");
    assert_eq!(all[1].reply_to.as_deref(), Some(first.as_str()));
    assert!(all[0].send_at_ms.abs_diff(now + hour) < 5000);
    assert_eq!(session.scheduled_messages(Some(plain.as_str())).await.unwrap().len(), 1);

    // Changing the text keeps it a reply; the old one is gone.
    let b2 = session.reschedule(&b.id, Some(&Draft::from("a better reply")), now + 3 * hour).await.unwrap();
    let all = session.scheduled_messages(None).await.unwrap();
    assert_eq!(all.len(), 2);
    assert_eq!(all[1].body.as_deref(), Some("a better reply"));
    assert_eq!(all[1].reply_to.as_deref(), Some(first.as_str()));
    session.cancel_scheduled(&b2.id).await.unwrap();

    // Sent now: it arrives, readable by the friend's room as any message.
    let live = session.timeline(secret.as_str(), TimelineKind::Standalone, None).await.unwrap();
    session.send_scheduled_now(&a.id).await.unwrap();
    wait_for_entries(&live, "the message sent early", |e| texts(e).contains(&"**hidden** plans")).await;
    assert!(session.scheduled_messages(None).await.unwrap().is_empty());

    // Due in a few seconds, it goes out by itself.
    session.schedule_message(plain.as_str(), &Draft::from("on time"), None, None, now + 2000).await.unwrap();
    let plain_live = session.timeline(plain.as_str(), TimelineKind::Standalone, None).await.unwrap();
    wait_for_entries(&plain_live, "the message when due", |e| texts(e).contains(&"on time")).await;

    // Past the homeserver's longest delay (a day here): held on the device.
    let held = session.schedule_message(plain.as_str(), &Draft::from("next week"), None, None, now + 7 * 24 * hour).await.unwrap();
    assert!(!held.on_server);
    let listed = session.scheduled_messages(None).await.unwrap();
    assert_eq!(listed.iter().map(|s| (s.body.as_deref(), s.on_server)).collect::<Vec<_>>(), [(Some("next week"), false)]);
    session.send_scheduled_now(&held.id).await.unwrap();
    wait_for_entries(&plain_live, "the held message", |e| texts(e).contains(&"next week")).await;
    assert!(session.scheduled_messages(None).await.unwrap().is_empty());
}

/// A message sent silently (`@silent`, or asked for) notifies nobody using
/// Miscord, though a mention in it still reaches their inbox, as Discord's;
/// it carries the mark, in an encrypted room too, for other Miscords to see.
#[tokio::test(flavor = "multi_thread")]
async fn silent_messages_notify_nobody() {
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::timeline::TimelineKind;

    let hs = homeserver_or_skip!();
    for encrypted in [false, true] {
        let reader = register(&hs, "hush").await;
        let writer = register(&hs, "whisper").await;
        let me = reader.user_id().unwrap().to_owned();
        let shared = create_room(&writer, "quiet", false, std::slice::from_ref(&me)).await;
        reader.join_room_by_id(&shared).await.unwrap();
        writer.sync_once(Default::default()).await.unwrap();
        if encrypted {
            writer.get_room(&shared).unwrap().send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
        }

        let reading = start(&hs, &localpart(&reader), &scratch_dir(), true).await;
        let writing = start(&hs, &localpart(&writer), &scratch_dir(), true).await;
        for s in [&reading, &writing] {
            wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
            s.client().encryption().wait_for_e2ee_initialization_tasks().await;
        }
        let mut notifications = reading.notifications();
        tokio::time::sleep(Duration::from_secs(2)).await;
        let timeline = writing.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
        let mention = |text: &str| Draft {
            text: format!("{text} @Reader"),
            mentions: [("@Reader".to_owned(), format!("https://matrix.to/#/{me}"))].into(),
            ..Draft::default()
        };
        timeline.send(&mention("@silent hush"), None).await.unwrap();
        timeline.send(&Draft { silent: true, ..mention("shh") }, None).await.unwrap();
        timeline.send(&"out loud".into(), None).await.unwrap();

        let first = tokio::time::timeout(WAIT, notifications.recv()).await.expect("a notification").unwrap();
        assert_eq!(first.body, "out loud", "encrypted: {encrypted}; the silent ones didn't notify");
        let inbox = tokio::time::timeout(WAIT, async {
            loop {
                let found = reading.mentions().await.unwrap();
                if found.len() == 2 {
                    return found;
                }
                tokio::time::sleep(Duration::from_millis(250)).await;
            }
        })
        .await
        .expect("both mentions in the inbox");
        let mut bodies: Vec<_> = inbox.iter().map(|m| m.message.body.as_str()).collect();
        bodies.sort();
        assert_eq!(bodies, ["hush Reader", "shh Reader"], "encrypted: {encrypted}; @silent taken off");
        assert!(inbox.iter().all(|m| m.message.silent));
    }
}

/// A forward goes out as the message says now (its edit), without its
/// mentions, after a comment, marked with where it came from (MSC2723);
/// forwarding a forward keeps the first mark.
#[tokio::test(flavor = "multi_thread")]
async fn messages_forward_with_their_origin() {
    use matrix_sdk::ruma::events::Mentions;
    use matrix_sdk::ruma::events::room::message::{ReplacementMetadata, RoomMessageEventContentWithoutRelation};
    use miscord_core::timeline::{EntryContent, TimelineEntry, TimelineKind};

    let hs = homeserver_or_skip!();
    let me_client = register(&hs, "fwd").await;
    let friend = register(&hs, "orig").await;
    let me = me_client.user_id().unwrap().to_owned();
    let source = create_room(&friend, "source", false, std::slice::from_ref(&me)).await;
    let first = create_room(&me_client, "first", false, &[]).await;
    let second = create_room(&me_client, "second", false, &[]).await;
    me_client.join_room_by_id(&source).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    let room = friend.get_room(&source).unwrap();
    let original = RoomMessageEventContent::text_plain("draft words").add_mentions(Mentions::with_user_ids([me.clone()]));
    let id = room.send(original).await.unwrap().response.event_id;
    let edit = RoomMessageEventContentWithoutRelation::text_plain("final words")
        .make_replacement(ReplacementMetadata::new(id.clone(), None));
    room.send(edit).await.unwrap();

    let session = start(&hs, &localpart(&me_client), &scratch_dir(), false).await;
    wait_for(&session, "three rooms", |list| list.orphans.len() == 3).await;
    let failed = session
        .forward_message(source.as_str(), id.as_str(), &[first.to_string(), "!nowhere:localhost".into()], Some(&Draft::from("look")))
        .await
        .unwrap();
    assert_eq!(failed.len(), 1, "not in that room: {failed:?}");

    let timeline = session.timeline(first.as_str(), TimelineKind::Standalone, None).await.unwrap();
    let forwarded = |e: &[TimelineEntry]| {
        e.iter().find_map(|e| match e {
            TimelineEntry::Event(ev) if ev.forwarded.is_some() => Some((**ev).clone()),
            _ => None,
        })
    };
    wait_for_entries(&timeline, "the forward, marked", |e| forwarded(e).is_some() && texts(e).contains(&"look")).await;
    let (entries, _) = timeline.subscribe().await;
    let fwd = forwarded(&entries).unwrap();
    let EntryContent::Text { body, .. } = &fwd.content else { panic!("text: {:?}", fwd.content) };
    assert_eq!(body, "final words", "as edited");
    let mark = fwd.forwarded.clone().unwrap();
    assert_eq!((mark.sender.as_str(), mark.room_id.as_str()), (friend.user_id().unwrap().as_str(), source.as_str()));
    assert_eq!(mark.event_id.as_deref(), Some(id.as_str()));
    let texts_now = texts(&entries);
    let look = texts_now.iter().position(|t| *t == "look").unwrap();
    let words = texts_now.iter().position(|t| *t == "final words").unwrap();
    assert!(look < words, "the comment first: {texts_now:?}");

    // Forwarded on: still from the friend, in the source.
    let fwd_id = match &fwd.id {
        miscord_core::timeline::ItemId::Event(id) => id.clone(),
        other => panic!("sent: {other:?}"),
    };
    session.forward_message(first.as_str(), &fwd_id, &[second.to_string()], None).await.unwrap();
    let timeline = session.timeline(second.as_str(), TimelineKind::Standalone, None).await.unwrap();
    wait_for_entries(&timeline, "the forward of a forward", |e| forwarded(e).is_some()).await;
    let again = forwarded(&timeline.subscribe().await.0).unwrap().forwarded.unwrap();
    assert_eq!(again, mark);
}

/// Checklists are messages; ticks reference them, encrypted like the rest,
/// and only the sender's count unless anyone may tick.
#[tokio::test(flavor = "multi_thread")]
async fn checklists_are_ticked_by_who_may() {
    use miscord_core::checklists::Checklist;
    use miscord_core::timeline::{EntryContent, ItemId, TimelineEntry, TimelineKind};

    let hs = homeserver_or_skip!();
    let maker = register(&hs, "lister").await;
    let ticker = register(&hs, "ticker").await;
    let them = ticker.user_id().unwrap().to_owned();
    let shared = create_room(&maker, "lists", false, std::slice::from_ref(&them)).await;
    maker.get_room(&shared).unwrap().enable_encryption().await.unwrap();
    ticker.join_room_by_id(&shared).await.unwrap();

    let making = start(&hs, &localpart(&maker), &scratch_dir(), false).await;
    let ticking = start(&hs, &localpart(&ticker), &scratch_dir(), false).await;
    for s in [&making, &ticking] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    }
    // Each knows the other's new device first, or the keys miss it.
    for (from, to) in [(&making, &ticking), (&ticking, &making)] {
        let (user, device) = (to.client().user_id().unwrap().to_owned(), to.client().device_id().unwrap().to_owned());
        let deadline = tokio::time::Instant::now() + WAIT;
        while from.client().encryption().get_device(&user, &device).await.ok().flatten().is_none() {
            assert!(tokio::time::Instant::now() < deadline, "timed out waiting for the other's device");
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    }
    let items = ["Snacks".to_owned(), "Dice".to_owned()];
    let mine = making.send_checklist(shared.as_str(), None, "Game night", &items, false).await.unwrap();
    let ours = making.send_checklist(shared.as_str(), None, "Chores", &items, true).await.unwrap();

    let list_of = |entries: &[TimelineEntry], id: &str| -> Option<Checklist> {
        entries.iter().find_map(|e| match e {
            TimelineEntry::Event(ev) if ev.id == ItemId::Event(id.to_owned()) => match &ev.content {
                EntryContent::Checklist(c) => Some(c.clone()),
                _ => None,
            },
            _ => None,
        })
    };
    let theirs = ticking.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
    wait_for_entries(&theirs, "both checklists", |e| list_of(e, &mine).is_some() && list_of(e, &ours).is_some()).await;
    let list = list_of(&theirs.subscribe().await.0, &mine).unwrap();
    assert_eq!((list.title.as_str(), list.items.len(), list.anyone), ("Game night", 2, false));

    // Only the maker ticks theirs.
    assert!(ticking.tick_checklist(shared.as_str(), &mine, &["1".into()], true).await.is_err());
    let mut ticked = ticking.checklists_ticked();
    making.tick_checklist(shared.as_str(), &mine, &["1".into()], true).await.unwrap();
    let heard = tokio::time::timeout(WAIT, async {
        loop {
            if let Ok((room, id)) = ticked.recv().await
                && room == shared.as_str()
                && id == mine
            {
                break;
            }
        }
    })
    .await;
    assert!(heard.is_ok(), "the tick wasn't heard");
    let ticks = ticking.checklist_ticks(shared.as_str(), &mine).await.unwrap();
    assert_eq!(
        ticks.iter().map(|t| (t.item.as_str(), t.done, t.by.as_str())).collect::<Vec<_>>(),
        [("1", true, maker.user_id().unwrap().as_str())]
    );

    // Anyone ticks the other, and unticks.
    ticking.tick_checklist(shared.as_str(), &ours, &["1".into(), "2".into()], true).await.unwrap();
    ticking.tick_checklist(shared.as_str(), &ours, &["2".into()], false).await.unwrap();
    // Read once the maker can decrypt them.
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let ticks = making.checklist_ticks(shared.as_str(), &ours).await.unwrap();
        if ticks.iter().map(|t| (t.item.as_str(), t.done)).collect::<Vec<_>>() == [("1", true), ("2", false)] {
            assert!(ticks.iter().all(|t| t.by == them.as_str()));
            break;
        }
        assert!(tokio::time::Instant::now() < deadline, "timed out waiting for their ticks: {ticks:?}");
        tokio::time::sleep(Duration::from_millis(300)).await;
    }

    // The maker adds to the end of theirs, an edit; nobody else can, and
    // ticks already given stay with their items.
    assert!(ticking.add_to_checklist(shared.as_str(), &ours, &["Chairs".into()]).await.is_err());
    making.add_to_checklist(shared.as_str(), &ours, &["Chairs".into()]).await.unwrap();
    wait_for_entries(&theirs, "the added item", |e| list_of(e, &ours).is_some_and(|l| l.items.len() == 3)).await;
    let list = list_of(&theirs.subscribe().await.0, &ours).unwrap();
    assert_eq!(list.items[2].text, "Chairs");
    assert!(list.anyone);
    ticking.tick_checklist(shared.as_str(), &ours, &[list.items[2].id.clone()], true).await.unwrap();
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let ticks = making.checklist_ticks(shared.as_str(), &ours).await.unwrap();
        let standing: Vec<(&str, bool)> = ticks.iter().map(|t| (t.item.as_str(), t.done)).collect();
        if standing == [("1", true), ("2", false), ("3", true)] {
            break;
        }
        assert!(tokio::time::Instant::now() < deadline, "timed out waiting for the new item's tick: {ticks:?}");
        tokio::time::sleep(Duration::from_millis(300)).await;
    }
}

/// Looking for group: posted with a game and slots, joined in order, the
/// one who joins a full group waiting and moving up as someone leaves;
/// encrypted, and heard as people join.
#[tokio::test(flavor = "multi_thread")]
async fn groups_fill_in_the_order_people_join() {
    use miscord_core::lfg::Group;
    use miscord_core::timeline::{EntryContent, ItemId, TimelineEntry, TimelineKind};

    let hs = homeserver_or_skip!();
    let poster = register(&hs, "lfgposter").await;
    let first = register(&hs, "lfgfirst").await;
    let second = register(&hs, "lfgsecond").await;
    let (a, b) = (first.user_id().unwrap().to_owned(), second.user_id().unwrap().to_owned());
    let shared = create_room(&poster, "lfg", false, &[a.clone(), b.clone()]).await;
    poster.get_room(&shared).unwrap().enable_encryption().await.unwrap();
    first.join_room_by_id(&shared).await.unwrap();
    second.join_room_by_id(&shared).await.unwrap();

    let posting = start(&hs, &localpart(&poster), &scratch_dir(), false).await;
    let firsts = start(&hs, &localpart(&first), &scratch_dir(), false).await;
    let seconds = start(&hs, &localpart(&second), &scratch_dir(), false).await;
    let all = [&posting, &firsts, &seconds];
    for s in all {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    }
    // Everyone knows everyone's new device first, or the keys miss it.
    for from in all {
        for to in all {
            let (user, device) = (to.client().user_id().unwrap().to_owned(), to.client().device_id().unwrap().to_owned());
            let deadline = tokio::time::Instant::now() + WAIT;
            while from.client().encryption().get_device(&user, &device).await.ok().flatten().is_none() {
                assert!(tokio::time::Instant::now() < deadline, "timed out waiting for a device");
                tokio::time::sleep(Duration::from_millis(300)).await;
            }
        }
    }
    let at = SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_millis() as u64 + 3_600_000;
    let post = posting
        .send_lfg(shared.as_str(), None, " Helldivers 2 ", 2, Some(at), Some("Bring mics"))
        .await
        .unwrap();

    let group_of = |entries: &[TimelineEntry]| -> Option<Group> {
        entries.iter().find_map(|e| match e {
            TimelineEntry::Event(ev) if ev.id == ItemId::Event(post.clone()) => match &ev.content {
                EntryContent::Lfg(g) => Some(g.clone()),
                _ => None,
            },
            _ => None,
        })
    };
    let theirs = firsts.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
    wait_for_entries(&theirs, "the post", |e| group_of(e).is_some()).await;
    let group = group_of(&theirs.subscribe().await.0).unwrap();
    assert_eq!(
        group,
        Group {
            game: "Helldivers 2".into(),
            slots: 2,
            at_ms: Some(at),
            note: Some("Bring mics".into()),
        }
    );

    // Whoever posted is in already.
    assert!(posting.join_lfg(shared.as_str(), &post, true).await.is_err());

    let roster_is = |players: Vec<String>, waiting: Vec<String>| {
        let shared = shared.clone();
        let post = post.clone();
        let posting = &posting;
        async move {
            let deadline = tokio::time::Instant::now() + WAIT;
            loop {
                let roster = posting.lfg_roster(shared.as_str(), &post).await.unwrap();
                if roster.players == players && roster.waiting == waiting {
                    break;
                }
                assert!(tokio::time::Instant::now() < deadline, "timed out waiting for {players:?} {waiting:?}: {roster:?}");
                tokio::time::sleep(Duration::from_millis(300)).await;
            }
        }
    };
    let p = poster.user_id().unwrap().to_string();
    let mut heard = posting.checklists_ticked();
    firsts.join_lfg(shared.as_str(), &post, true).await.unwrap();
    let joined = tokio::time::timeout(WAIT, async {
        loop {
            if let Ok((room, id)) = heard.recv().await
                && room == shared.as_str()
                && id == post
            {
                break;
            }
        }
    })
    .await;
    assert!(joined.is_ok(), "the join wasn't heard");
    roster_is(vec![p.clone(), a.to_string()], vec![]).await;

    // Full: the second waits, and moves up when the first leaves.
    seconds.join_lfg(shared.as_str(), &post, true).await.unwrap();
    roster_is(vec![p.clone(), a.to_string()], vec![b.to_string()]).await;
    firsts.join_lfg(shared.as_str(), &post, false).await.unwrap();
    roster_is(vec![p.clone(), b.to_string()], vec![]).await;
}

/// Polls are Matrix's own: votes counted, ours known, changed and taken
/// back; ended by its maker, or by itself on time through a delayed end.
#[tokio::test(flavor = "multi_thread")]
async fn polls_take_votes_and_end() {
    use miscord_core::polls::Poll;
    use miscord_core::timeline::{EntryContent, ItemId, TimelineEntry, TimelineKind};

    let hs = homeserver_or_skip!();
    let maker = register(&hs, "pollster").await;
    let voter = register(&hs, "voter").await;
    let them = voter.user_id().unwrap().to_owned();
    let shared = create_room(&maker, "polls", false, std::slice::from_ref(&them)).await;
    voter.join_room_by_id(&shared).await.unwrap();

    let making = start(&hs, &localpart(&maker), &scratch_dir(), false).await;
    let voting = start(&hs, &localpart(&voter), &scratch_dir(), false).await;
    for s in [&making, &voting] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    }
    let now = SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_millis() as u64;
    let answers = ["Pizza".to_owned(), "Tacos".to_owned(), "Sushi".to_owned()];
    let lunch = making.send_poll(shared.as_str(), None, "Lunch?", &answers, 2, true, None, false).await.unwrap();
    let soon = making.send_poll(shared.as_str(), None, "Quick?", &answers[..2], 1, false, Some(now + 3000), false).await.unwrap();

    let poll_of = |entries: &[TimelineEntry], id: &str| -> Option<Poll> {
        entries.iter().find_map(|e| match e {
            TimelineEntry::Event(ev) if ev.id == ItemId::Event(id.to_owned()) => match &ev.content {
                EntryContent::Poll(p) => Some(p.clone()),
                _ => None,
            },
            _ => None,
        })
    };
    let theirs = voting.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
    wait_for_entries(&theirs, "both polls", |e| poll_of(e, &lunch).is_some() && poll_of(e, &soon).is_some()).await;
    let item = ItemId::Event(lunch.clone());
    theirs.vote(&item, vec!["a1".into(), "a3".into()]).await.unwrap();
    wait_for_entries(&theirs, "our two votes", |e| {
        poll_of(e, &lunch).is_some_and(|p| p.voters == 1 && p.answers.iter().filter(|a| a.mine).count() == 2)
    })
    .await;
    // Changed: the newest vote counts.
    theirs.vote(&item, vec!["a2".into()]).await.unwrap();
    let ours = making.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
    wait_for_entries(&ours, "their changed vote, seen by the maker", |e| {
        poll_of(e, &lunch).is_some_and(|p| {
            p.answers.iter().map(|a| a.votes).collect::<Vec<_>>() == [0, 1, 0] && !p.answers.iter().any(|a| a.mine)
        })
    })
    .await;
    let p = poll_of(&ours.subscribe().await.0, &lunch).unwrap();
    assert_eq!((p.question.as_str(), p.max_selections, p.disclosed, p.ended, p.ends_at), ("Lunch?", 2, true, false, None));

    // Ended by its maker.
    ours.end_poll(&item).await.unwrap();
    wait_for_entries(&theirs, "the poll ended", |e| poll_of(e, &lunch).is_some_and(|p| p.ended)).await;

    // The timed one ends by itself.
    let p = poll_of(&theirs.subscribe().await.0, &soon).unwrap();
    assert_eq!((p.disclosed, p.ends_at), (false, Some(now + 3000)));
    wait_for_entries(&theirs, "the timed poll to end on time", |e| poll_of(e, &soon).is_some_and(|p| p.ended)).await;
}

/// An anonymous poll's votes go to the server's counter, not the room:
/// the room's poll shows no votes, the counter only totals (hidden until it
/// ends, when asked) and each voter their own; outsiders can't vote, and
/// only its maker ends it.
#[tokio::test(flavor = "multi_thread")]
async fn anonymous_polls_count_out_of_the_room() {
    use miscord_core::timeline::{EntryContent, ItemId, TimelineEntry, TimelineKind};

    let hs = homeserver_or_skip!();
    let maker = register(&hs, "anonmaker").await;
    let voter = register(&hs, "anonvoter").await;
    let outsider = register(&hs, "outsider").await;
    let them = voter.user_id().unwrap().to_owned();
    let shared = create_room(&maker, "secret ballot", false, std::slice::from_ref(&them)).await;
    voter.join_room_by_id(&shared).await.unwrap();

    let making = start(&hs, &localpart(&maker), &scratch_dir(), false).await;
    let voting = start(&hs, &localpart(&voter), &scratch_dir(), false).await;
    let outside = start(&hs, &localpart(&outsider), &scratch_dir(), false).await;
    for s in [&making, &voting] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    }
    if !making.anonymous_polls().await {
        eprintln!("no polls counter on this test server (scripts/test-homeserver.sh starts one); skipping");
        return;
    }
    let answers = ["Yes".to_owned(), "No".to_owned()];
    let id = making.send_poll(shared.as_str(), None, "Rename the server?", &answers, 1, false, None, true).await.unwrap();

    let theirs = voting.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
    let poll = |e: &[TimelineEntry]| {
        e.iter().find_map(|e| match e {
            TimelineEntry::Event(ev) if ev.id == ItemId::Event(id.clone()) => match &ev.content {
                EntryContent::Poll(p) => Some(p.clone()),
                _ => None,
            },
            _ => None,
        })
    };
    wait_for_entries(&theirs, "the poll", |e| poll(e).is_some()).await;
    let counter = poll(&theirs.subscribe().await.0).unwrap().anonymous.expect("it says where votes go");
    // To other apps it's a message they can't vote in.
    let room = voting.client().get_room(&shared).unwrap();
    let event = room.event(&matrix_sdk::ruma::EventId::parse(&id).unwrap(), None).await.unwrap();
    let raw: serde_json::Value = event.raw().deserialize_as().unwrap();
    assert_eq!((raw["type"].as_str(), raw["content"]["msgtype"].as_str()), (Some("m.room.message"), Some("m.text")));

    let tally = voting.anonymous_vote(shared.as_str(), &id, &counter, &["a1".into()]).await.unwrap();
    assert_eq!((tally.answers, tally.voters, tally.mine.as_slice()), (None, 1, &["a1".to_owned()][..]), "hidden till it ends");
    let seen = making.poll_tally(shared.as_str(), &id, &counter).await.unwrap();
    assert_eq!((seen.voters, seen.mine.len()), (1, 0), "the maker sees a vote, not whose");
    assert!(outside.anonymous_vote(shared.as_str(), &id, &counter, &["a2".into()]).await.is_err(), "not in the room");
    assert!(voting.end_anonymous_poll(shared.as_str(), &id, &counter).await.is_err(), "not theirs to end");
    tokio::time::sleep(Duration::from_secs(1)).await;
    assert_eq!(poll(&theirs.subscribe().await.0).unwrap().voters, 0, "no vote in the room");

    let ended = making.end_anonymous_poll(shared.as_str(), &id, &counter).await.unwrap();
    assert!(ended.ended);
    assert_eq!(ended.answers.unwrap().get("a1"), Some(&1));
}

/// An invite from someone we share no room with is a message request,
/// and doesn't notify; one from someone we know is an ordinary invite.
#[tokio::test(flavor = "multi_thread")]
async fn strangers_invites_are_requests() {
    let hs = homeserver_or_skip!();
    let me_client = register(&hs, "requested").await;
    let friend = register(&hs, "known").await;
    let stranger = register(&hs, "stranger").await;
    let me = me_client.user_id().unwrap().to_owned();
    let shared = create_room(&friend, "together", false, std::slice::from_ref(&me)).await;
    me_client.join_room_by_id(&shared).await.unwrap();

    let session = start(&hs, &localpart(&me_client), &scratch_dir(), false).await;
    wait_for(&session, "the shared room", |list| list.orphans.len() == 1).await;
    let mut notifications = session.notifications();
    let from_friend = create_room(&friend, "friend's", false, std::slice::from_ref(&me)).await;
    let from_stranger = create_room(&stranger, "buy now", false, std::slice::from_ref(&me)).await;
    wait_for(&session, "both invites", |list| list.invites.len() == 2).await;
    let invites = session.servers().borrow().invites.clone();
    let request = |room: &OwnedRoomId| invites.iter().find(|i| i.room_id == room.as_str()).unwrap().request;
    assert!(!request(&from_friend), "we share a room with them");
    assert!(request(&from_stranger), "a stranger");

    let n = tokio::time::timeout(WAIT, notifications.recv()).await.expect("the friend's invite notifies").unwrap();
    assert_eq!(n.room_id, from_friend.as_str());
    assert!(
        tokio::time::timeout(Duration::from_secs(3), notifications.recv()).await.is_err(),
        "the stranger's doesn't"
    );

    session.report_invite(from_stranger.as_str(), "spam").await.unwrap();
    wait_for(&session, "the request gone", |list| list.invites.len() == 1).await;
    // The ignore list comes back with the next sync.
    let blocked = tokio::time::timeout(WAIT, async {
        while !session.client().is_user_ignored(stranger.user_id().unwrap()).await {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await;
    assert!(blocked.is_ok(), "blocked");
}

/// The note to self: made once, a DM with only us in it, listed among DMs
/// as ours and named for other clients; asking again finds the same one.
#[tokio::test(flavor = "multi_thread")]
async fn notes_to_self_are_a_dm_with_ourselves() {
    let hs = homeserver_or_skip!();
    let me_client = register(&hs, "jotter").await;
    let me = me_client.user_id().unwrap().to_string();
    let session = start(&hs, &localpart(&me_client), &scratch_dir(), false).await;
    let notes = session.note_to_self().await.unwrap();
    wait_for(&session, "the note to self among DMs", |list| {
        list.direct_messages.iter().any(|d| d.room_id == notes && d.dm_partner.as_deref() == Some(me.as_str()))
    })
    .await;
    let dm = session.servers().borrow().direct_messages.iter().find(|d| d.room_id == notes).cloned().unwrap();
    assert_eq!(dm.name.as_deref(), Some("Note to self"));
    assert_eq!(session.note_to_self().await.unwrap(), notes, "the same one again");
}

/// AutoMod and the join gate, enforced by the box's bot: before agreeing
/// to a server's rules a newcomer's messages go; after, ones that break a
/// rule go and the rest stay. Skipped without the bot (the test homeserver
/// script runs one).
#[tokio::test(flavor = "multi_thread")]
async fn automod_enforces_a_servers_rules() {
    use matrix_sdk::ruma::events::space::parent::SpaceParentEventContent;
    use miscord_core::automod::{AutoMod, Rule, RuleAction, RuleKind};
    use miscord_core::timeline::{EntryContent, TimelineEntry, TimelineKind};

    let hs = homeserver_or_skip!();
    let http = matrix_sdk::reqwest::Client::new();
    let bot_up = http.get(format!("{hs}/_matrix/client/v3/profile/@automod:localhost")).send().await;
    if bot_up.map(|r| !r.status().is_success()).unwrap_or(true) {
        eprintln!("no AutoMod bot on this test server (scripts/test-homeserver.sh starts one); skipping");
        return;
    }
    let owner = register(&hs, "modowner").await;
    let newcomer = register(&hs, "newbie").await;
    let them = newcomer.user_id().unwrap().to_owned();
    let space = create_room(&owner, "Moderated", true, std::slice::from_ref(&them)).await;
    let channel = create_room(&owner, "general", false, std::slice::from_ref(&them)).await;
    add_child(&owner, &space, &channel).await;
    let server: OwnedServerName = owner.user_id().unwrap().server_name().to_owned();
    let room = owner.get_room(&channel).unwrap();
    room.send_state_event_for_key(&space, SpaceParentEventContent::new(vec![server])).await.unwrap();
    let bot = matrix_sdk::ruma::owned_user_id!("@automod:localhost");
    for id in [&space, &channel] {
        owner.get_room(id).unwrap().invite_user_by_id(&bot).await.unwrap();
    }
    owner.sync_once(Default::default()).await.unwrap();
    let mut levels = room.power_levels().await.unwrap();
    levels.users.insert(bot.clone(), 50.into());
    room.send_state_event(matrix_sdk::ruma::events::room::power_levels::RoomPowerLevelsEventContent::try_from(levels).unwrap()).await.unwrap();

    let owning = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    wait_for(&owning, "the server", |list| list.servers.iter().any(|s| s.space_id == space.as_str())).await;
    let rules = AutoMod {
        rules: vec![Rule { kind: RuleKind::Words, words: vec!["heck".into()], action: RuleAction::Block, enabled: true, ..Rule::default() }],
        ..AutoMod::default()
    };
    owning.set_server_automod(space.as_str(), rules).await.unwrap();
    owning.set_join_gate(space.as_str(), Some(("Be nice.".into(), 0))).await.unwrap();

    newcomer.join_room_by_id(&space).await.unwrap();
    newcomer.join_room_by_id(&channel).await.unwrap();
    let joining = start(&hs, &localpart(&newcomer), &scratch_dir(), false).await;
    wait_for(&joining, "the server", |list| list.servers.iter().any(|s| s.space_id == space.as_str())).await;
    let posting = joining.posting(channel.as_str()).await.unwrap();
    let gate = posting.join_gate.expect("a join gate");
    assert_eq!((gate.rules.as_str(), gate.agreed), ("Be nice.", false));

    let timeline = joining.timeline(channel.as_str(), TimelineKind::Standalone, None).await.unwrap();
    let send = async |text: &str| {
        newcomer.get_room(&channel).unwrap().send(RoomMessageEventContent::text_plain(text)).await.unwrap().response.event_id
    };
    let state = |entries: &[TimelineEntry], id: &matrix_sdk::ruma::OwnedEventId| {
        entries.iter().find_map(|e| match e {
            TimelineEntry::Event(ev) if ev.id == miscord_core::timeline::ItemId::Event(id.to_string()) => {
                Some(matches!(ev.content, EntryContent::Redacted))
            }
            _ => None,
        })
    };
    let early = send("hi before agreeing").await;
    wait_for_entries(&timeline, "the early message gone", |e| state(e, &early) == Some(true)).await;

    joining.agree_to_rules(space.as_str()).await.unwrap();
    assert!(joining.posting(channel.as_str()).await.unwrap().join_gate.unwrap().agreed);
    // The bot reads the agreement from the homeserver; give it its event.
    tokio::time::sleep(Duration::from_secs(1)).await;
    let rude = send("what the heck").await;
    let fine = send("lovely day").await;
    wait_for_entries(&timeline, "the rude one gone", |e| state(e, &rude) == Some(true)).await;
    tokio::time::sleep(Duration::from_secs(2)).await;
    assert_eq!(state(&timeline.subscribe().await.0, &fine), Some(false), "the fine one stays");
    assert!(owning.posting(channel.as_str()).await.unwrap().join_gate.is_none(), "the owner moderates: no gate");
}

/// A call link lets a guest into a channel's call from outside: the link
/// gives them a LiveKit token for that call, and the members see them by
/// the name they chose. Encrypted channels get none, and an ended link
/// lets nobody in.
#[tokio::test(flavor = "multi_thread")]
async fn call_links_let_guests_in() {
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::calls::Call;

    let hs = homeserver_or_skip!();
    let host = register(&hs, "linker").await;
    let session = start(&hs, &localpart(&host), &scratch_dir(), false).await;
    if !session.can_make_call_links().await {
        eprintln!("no call-link service on this test server (scripts/test-homeserver.sh starts one); skipping");
        return;
    }
    let open = create_room(&host, "hangout", false, &[]).await;
    let secret = create_room(&host, "secret", false, &[]).await;
    host.sync_once(Default::default()).await.unwrap();
    host.get_room(&secret).unwrap().send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    wait_for(&session, "both rooms", |list| list.orphans.len() == 2).await;
    tokio::time::sleep(Duration::from_secs(1)).await;
    assert!(session.create_call_link(secret.as_str(), 24).await.is_err(), "not for encrypted channels");

    let link = session.create_call_link(open.as_str(), 24).await.unwrap();
    let code = link.url.split('#').nth(1).unwrap().to_owned();
    assert_eq!(code, link.code);
    let call = Call::join(&session.client().get_room(&open).unwrap()).await.unwrap();

    let http = matrix_sdk::reqwest::Client::new();
    let join = |code: String| {
        let http = http.clone();
        async move {
            http.post("http://localhost:8092/calllinks/join")
                .header("Content-Type", "application/json")
                .body(serde_json::json!({"code": code, "name": "Sam"}).to_string())
                .send()
                .await
                .unwrap()
        }
    };
    let answer: serde_json::Value = serde_json::from_slice(&join(code.clone()).await.bytes().await.unwrap()).unwrap();
    let (url, token) = (answer["url"].as_str().unwrap(), answer["token"].as_str().unwrap());
    let (_guest, _events) =
        livekit::prelude::Room::connect(url, token, livekit::prelude::RoomOptions::default()).await.unwrap();
    let named = tokio::time::timeout(WAIT, async {
        loop {
            if let Some(p) = call.participants().into_iter().find(|p| p.identity.starts_with("guest:")) {
                return p;
            }
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("the guest in the call");
    assert_eq!(named.name.as_deref(), Some("Sam (guest)"));

    // Kept, so asking again finds it rather than making another.
    tokio::time::timeout(WAIT, async {
        while session.call_links(open.as_str()).await.unwrap().iter().all(|l| l.code != code) {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("the link kept in the room's account data");

    session.end_call_link(open.as_str(), &code).await.unwrap();
    assert_eq!(join(code.clone()).await.status(), 404, "an ended link lets nobody in");
    tokio::time::timeout(WAIT, async {
        while session.call_links(open.as_str()).await.unwrap().iter().any(|l| l.code == code) {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("an ended link no longer kept");
}

/// An account's data goes to another account through an export: its
/// profile (the avatar uploaded again), settings, hand-made push rules, the
/// rooms it can join again by itself and those that take an invite, a
/// room's tags, and the keys to its encrypted messages.
#[tokio::test(flavor = "multi_thread")]
async fn account_export_moves_to_another_account() {
    use matrix_sdk::ruma::api::client::push::{get_pushrules_all, set_pushrule};
    use matrix_sdk::ruma::api::client::room::Visibility;
    use matrix_sdk::ruma::events::GlobalAccountDataEventType;
    use matrix_sdk::ruma::push::{NewPushRule, NewSimplePushRule};
    use miscord_core::account_export::{JoinOutcome, RoomKind, open_file};

    let hs = homeserver_or_skip!();
    let old = register(&hs, "mover").await;
    let friend = register(&hs, "friend").await;
    let fresh = register(&hs, "arrived").await;
    let dir = scratch_dir();
    let session = start(&hs, &localpart(&old), &dir, true).await;

    // A profile with a picture.
    old.account()
        .set_display_name(Some("Sam the Mover"))
        .await
        .unwrap();
    let mut png = Vec::new();
    image::RgbaImage::from_pixel(4, 4, image::Rgba([200, 60, 220, 255]))
        .write_to(&mut std::io::Cursor::new(&mut png), image::ImageFormat::Png)
        .unwrap();
    let avatar = old
        .media()
        .upload(&mime::IMAGE_PNG, png, None)
        .await
        .unwrap()
        .content_uri;
    old.account().set_avatar_url(Some(&avatar)).await.unwrap();

    // Settings, one Miscord's own with our ID in it, and a push rule.
    let me = old.user_id().unwrap().to_string();
    let raw = Raw::new(&serde_json::json!({"folders": [], "owner": me}))
        .unwrap()
        .cast_unchecked();
    old.account()
        .set_account_data_raw(
            GlobalAccountDataEventType::from("com.miscord.server_folders"),
            raw,
        )
        .await
        .unwrap();
    old.account()
        .ignore_user(friend.user_id().unwrap())
        .await
        .unwrap();
    let rule = NewPushRule::Sender(NewSimplePushRule::new(
        friend.user_id().unwrap().to_owned(),
        vec![matrix_sdk::ruma::push::Action::Notify],
    ));
    old.send(set_pushrule::v3::Request::new(rule))
        .await
        .unwrap();

    // A public room with a tag, a private one, and a space.
    let mut public = CreateRoom::new();
    public.name = Some("Open Lounge".into());
    public.visibility = Visibility::Public;
    public.preset =
        Some(matrix_sdk::ruma::api::client::room::create_room::v3::RoomPreset::PublicChat);
    let lounge = old.create_room(public).await.unwrap().room_id().to_owned();
    let private = create_room(&old, "Back Room", false, &[]).await;
    let space = create_room(&old, "Nerd Haven", true, &[]).await;
    old.sync_once(Default::default()).await.unwrap();
    old.get_room(&lounge)
        .unwrap()
        .set_tag(
            matrix_sdk::ruma::events::tag::TagName::Favorite,
            matrix_sdk::ruma::events::tag::TagInfo::new(),
        )
        .await
        .unwrap();
    wait_for(&session, "the rooms", |list| {
        list.servers.iter().any(|s| s.space_id == space.as_str())
    })
    .await;

    // Something said in the lounge: a message, one edited, a reply.
    let room = old.get_room(&lounge).unwrap();
    let first = room
        .send_raw("m.room.message", serde_json::json!({"msgtype": "m.text", "body": "hello all"}))
        .await
        .unwrap()
        .response
        .event_id;
    let typo = room
        .send_raw("m.room.message", serde_json::json!({"msgtype": "m.text", "body": "teh plan"}))
        .await
        .unwrap()
        .response
        .event_id;
    room.send_raw(
        "m.room.message",
        serde_json::json!({"msgtype": "m.text", "body": "* the plan",
            "m.new_content": {"msgtype": "m.text", "body": "the plan"},
            "m.relates_to": {"rel_type": "m.replace", "event_id": typo}}),
    )
    .await
    .unwrap();
    room.send_raw(
        "m.room.message",
        serde_json::json!({"msgtype": "m.text", "body": "> <@x:y> hello all\n\nand you",
            "m.relates_to": {"m.in_reply_to": {"event_id": first}}}),
    )
    .await
    .unwrap();

    let file = dir.join("me.miscord");
    let progress = miscord_core::account_history::Progress::default();
    let exported = session
        .export_account(
            &file,
            "a long passphrase",
            true,
            &[lounge.to_string()],
            &progress,
            Some(miscord_core::identity::new_key()),
        )
        .await
        .unwrap();
    assert_eq!(exported.history.len(), 1);
    let said = &exported.history[0].messages;
    let bodies: Vec<&str> = said.iter().map(|m| m.body.as_str()).collect();
    assert_eq!(bodies, ["hello all", "the plan", "and you"], "oldest first, edits in place, quotes gone");
    assert!(said[1].edited);
    assert_eq!(said[2].reply_to.as_deref(), Some(first.as_str()));
    assert_eq!(progress.messages.load(std::sync::atomic::Ordering::Relaxed), 3);
    assert!(miscord_core::account_history::web_page(&exported).contains("the plan"));
    assert!(
        exported
            .rooms
            .iter()
            .any(|r| r.id == space.as_str() && r.kind == RoomKind::Server)
    );
    assert!(exported.room_keys.is_some());
    assert!(open_file(&file, "not it").await.is_err());
    let archive = open_file(&file, "a long passphrase").await.unwrap();
    assert_eq!(archive.user_id, me);
    assert_eq!(archive.identity_key, exported.identity_key, "the linking key comes along");
    assert!(archive.identity_key.is_some());

    // Into the new account.
    let arrived = start(&hs, &localpart(&fresh), &scratch_dir(), true).await;
    assert!(arrived.import_account_profile(&archive).await.unwrap() >= 2);
    assert!(arrived.import_account_settings(&archive).await.unwrap() >= 2);
    assert_eq!(
        arrived.import_account_room(&archive, lounge.as_str()).await,
        JoinOutcome::Joined
    );
    assert_eq!(
        arrived
            .import_account_room(&archive, private.as_str())
            .await,
        JoinOutcome::NeedsInvite
    );
    assert_eq!(
        arrived.import_account_room(&archive, lounge.as_str()).await,
        JoinOutcome::AlreadyIn
    );
    arrived
        .import_account_keys(&archive, "a long passphrase")
        .await
        .unwrap();

    let profile = fresh.account().fetch_user_profile().await.unwrap();
    assert_eq!(
        profile
            .get_static::<matrix_sdk::ruma::api::client::profile::DisplayName>()
            .unwrap()
            .as_deref(),
        Some("Sam the Mover")
    );
    let new_avatar = profile
        .get_static::<matrix_sdk::ruma::api::client::profile::AvatarUrl>()
        .unwrap()
        .unwrap();
    assert_ne!(
        new_avatar, avatar,
        "uploaded again, to outlive the old server"
    );

    let folders = fresh
        .account()
        .fetch_account_data(GlobalAccountDataEventType::from(
            "com.miscord.server_folders",
        ))
        .await
        .unwrap()
        .unwrap();
    let folders: serde_json::Value = serde_json::from_str(folders.json().get()).unwrap();
    assert_eq!(
        folders["owner"],
        fresh.user_id().unwrap().as_str(),
        "our ID swapped in"
    );
    let ignored = fresh
        .account()
        .fetch_account_data(GlobalAccountDataEventType::IgnoredUserList)
        .await
        .unwrap()
        .unwrap();
    assert!(
        ignored
            .json()
            .get()
            .contains(friend.user_id().unwrap().as_str())
    );
    let rules = fresh
        .send(get_pushrules_all::v3::Request::new())
        .await
        .unwrap()
        .global;
    assert!(
        rules
            .sender
            .iter()
            .any(|r| r.rule_id == *friend.user_id().unwrap())
    );

    use matrix_sdk::ruma::api::client::config::get_room_account_data;
    let tags = fresh
        .send(get_room_account_data::v3::Request::new(
            fresh.user_id().unwrap().to_owned(),
            lounge.clone(),
            "m.tag".into(),
        ))
        .await
        .unwrap();
    assert!(tags.account_data.json().get().contains("m.favourite"));
}

/// With the old account still signed in, it asks the new one into its
/// server (with its roles and level), the server's channel and a direct
/// message; the new account accepts them all at once, and the direct
/// message is filed with the friend, not the old account.
#[tokio::test(flavor = "multi_thread")]
async fn old_account_hands_on_to_the_new() {
    use matrix_sdk::ruma::events::direct::DirectEventContent;
    use miscord_core::account_export::RoomKind;
    use miscord_core::account_handover::Reach;
    use miscord_core::model::roles::Permissions;
    use miscord_core::servers::{Access, ChannelKind};

    let hs = homeserver_or_skip!();
    let old = register(&hs, "leaving").await;
    let friend = register(&hs, "pal").await;
    let new = register(&hs, "newme").await;
    let old_id = old.user_id().unwrap().to_string();
    let new_id = new.user_id().unwrap().to_string();
    let friend_id = friend.user_id().unwrap().to_string();
    let session = start(&hs, &localpart(&old), &scratch_dir(), false).await;

    let server_id = session.create_server("Moving Co", None, Access::Invite, false).await.unwrap();
    let news = session.create_channel(&server_id, None, "news", ChannelKind::Text, false).await.unwrap();
    let crew = session.save_role(&server_id, None, "Crew", None, Permissions::everyone_default(), false).await.unwrap();
    session.set_role_members(&server_id, &crew, std::slice::from_ref(&old_id), true).await.unwrap();
    let dm = session.start_dm(std::slice::from_ref(&friend_id)).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    friend.join_room_by_id(dm.as_str().try_into().unwrap()).await.unwrap();
    wait_for(&session, "the server and the DM", |list| {
        list.servers.iter().any(|s| s.space_id == server_id && s.all_channels().any(|c| c.room_id == news && c.joined))
            && list.direct_messages.iter().any(|r| r.room_id == dm)
    })
    .await;

    let steps = session.handover_steps();
    let order: Vec<(&str, RoomKind)> = steps.iter().map(|s| (s.room_id.as_str(), s.kind)).collect();
    assert_eq!(
        order,
        [(server_id.as_str(), RoomKind::Server), (news.as_str(), RoomKind::Room), (dm.as_str(), RoomKind::Direct)],
        "the server, its channel, then the DM; no role rooms"
    );
    assert!(session.hand_on_room(&server_id, &old_id, true).await.is_err(), "not to itself");
    let (server, roles) = session.hand_on_room(&server_id, &new_id, true).await.unwrap();
    assert_eq!(server.reach, Reach::Invited);
    assert_eq!(server.level, Some(100), "the owner's level");
    assert_eq!(roles, 1);
    let (channel, _) = session.hand_on_room(&news, &new_id, true).await.unwrap();
    assert_eq!(channel.reach, Reach::Invited);
    let (direct, _) = session.hand_on_room(&dm, &new_id, true).await.unwrap();
    assert_eq!(direct.reach, Reach::Invited);
    let (again, _) = session.hand_on_room(&dm, &new_id, true).await.unwrap();
    // Asking twice is harmless (before the invite syncs, the server takes
    // it again).
    assert!(matches!(again.reach, Reach::AlreadyIn | Reach::Invited));
    let (config, _) = session.server_roles(&server_id).await.unwrap();
    assert!(config.members.get(&new_id).is_some_and(|r| r.contains(&crew)));

    let arrived = start(&hs, &localpart(&new), &scratch_dir(), false).await;
    // The server, its channel, the DM, and the Crew role's own room.
    wait_for(&arrived, "the invites", |list| list.invites.len() >= 4).await;
    let from = [old_id.clone()];
    assert_eq!(arrived.handover_invites(&from).await, 4);
    assert_eq!(arrived.handover_invites(std::slice::from_ref(&friend_id)).await, 0);
    assert_eq!(arrived.accept_handover(&from).await, (4, 0));
    new.sync_once(Default::default()).await.unwrap();
    let direct: DirectEventContent =
        new.account().account_data::<DirectEventContent>().await.unwrap().unwrap().deserialize().unwrap();
    let with = |user: &str| direct.iter().any(|(u, rooms)| u.as_str() == user && rooms.iter().any(|r| r.as_str() == dm));
    assert!(with(&friend_id), "filed with the friend");
    assert!(!with(&old_id), "not with the old account");
}

/// Two accounts linked by one identity key show as the same person to
/// others, a third doesn't; and the new account, asking back into a DM the
/// old one was in, is let in by the friend's Miscord once it checks out.
#[tokio::test(flavor = "multi_thread")]
async fn linked_accounts_and_the_dm_handoff() {
    use miscord_core::identity::new_key;

    let hs = homeserver_or_skip!();
    let old = register(&hs, "oldsam").await;
    let new = register(&hs, "newsam").await;
    let work = register(&hs, "worksam").await;
    let friend = register(&hs, "mira").await;
    let (old_id, new_id, work_id) =
        (old.user_id().unwrap().to_string(), new.user_id().unwrap().to_string(), work.user_id().unwrap().to_string());
    let friend_id = friend.user_id().unwrap().to_string();
    let old_session = start(&hs, &localpart(&old), &trusting_dir(), false).await;
    let new_session = start(&hs, &localpart(&new), &trusting_dir(), false).await;
    let work_session = start(&hs, &localpart(&work), &trusting_dir(), false).await;
    let friend_session = start(&hs, &localpart(&friend), &trusting_dir(), false).await;

    let key = new_key();
    old_session.link_identity(&key, std::slice::from_ref(&new_id)).await.unwrap();
    new_session.link_identity(&key, std::slice::from_ref(&old_id)).await.unwrap();
    // The work account claims the old one too, but with another key.
    work_session.link_identity(&new_key(), std::slice::from_ref(&old_id)).await.unwrap();

    assert_eq!(friend_session.linked_accounts(&old_id).await, std::slice::from_ref(&new_id));
    assert_eq!(friend_session.linked_accounts(&work_id).await, Vec::<String>::new());
    assert!(friend_session.same_person(&old_id, &new_id).await);
    assert!(!friend_session.same_person(&old_id, &work_id).await);
    assert_eq!(old_session.own_identity().await, Some(miscord_core::identity::public_of(&key).unwrap()));

    // A DM between the old account and the friend.
    let dm = old_session.start_dm(std::slice::from_ref(&friend_id)).await.unwrap();
    wait_for(&friend_session, "the DM invite", |list| list.invites.iter().any(|i| i.room_id == dm)).await;
    friend_session.accept_invite(&dm).await.unwrap();
    wait_for(&friend_session, "the DM", |list| list.direct_messages.iter().any(|r| r.room_id == dm)).await;

    // The work account can't ask in as the old one: not linked.
    work_session.ask_handoff(&dm, &old_id, std::slice::from_ref(&friend_id)).await.unwrap();
    assert!(new_session.ask_handoff(&dm, &old_id, std::slice::from_ref(&friend_id)).await.unwrap() > 0);
    let mut handoffs = friend_session.handoffs();
    let asked = tokio::time::timeout(WAIT, handoffs.wait_for(|list| !list.is_empty()))
        .await
        .expect("the handoff to arrive")
        .unwrap()
        .clone();
    assert_eq!(asked.len(), 1, "only the linked account's");
    assert_eq!((asked[0].room_id.as_str(), asked[0].old.as_str(), asked[0].new.as_str()), (dm.as_str(), old_id.as_str(), new_id.as_str()));
    tokio::time::sleep(Duration::from_secs(1)).await;
    assert_eq!(friend_session.handoffs().borrow().len(), 1, "the work account's never shows");

    friend_session.answer_handoff(&dm, &new_id, true).await.unwrap();
    assert!(friend_session.handoffs().borrow().is_empty());
    wait_for(&new_session, "the friend's invite", |list| list.invites.iter().any(|i| i.room_id == dm && i.is_direct)).await;
    new_session.accept_invite(&dm).await.unwrap();
    wait_for(&new_session, "the same DM, now ours", |list| list.direct_messages.iter().any(|r| r.room_id == dm)).await;
}

/// Waits until `session` has verified itself (cross-signing, or the
/// recovery key).
async fn until_verified(session: &Arc<Session>, what: &str) {
    use futures_util::StreamExt;
    let found = tokio::time::timeout(WAIT, async {
        let mut security = Box::pin(session.security());
        while let Some(s) = security.next().await {
            if s.verified {
                return;
            }
        }
    })
    .await;
    assert!(found.is_ok(), "{what}");
}

/// Waits until `session` can read our tags, and returns them.
async fn until_unlocked(session: &Session, what: &str) -> miscord_core::user_tags::Tags {
    tokio::time::timeout(WAIT * 2, async {
        loop {
            let view = session.user_tags().await;
            if !view.locked && !view.tags.is_empty() {
                return view.tags;
            }
            tokio::time::sleep(Duration::from_millis(500)).await;
        }
    })
    .await
    .unwrap_or_else(|_| panic!("{what}"))
}

fn argumentative() -> Vec<miscord_core::user_tags::UserTag> {
    vec![miscord_core::user_tags::UserTag { label: "Argumentative".into(), color: Some("#ed4245".into()), server: None }]
}

/// Tags are sealed in the account data, and a new device of ours that's
/// verified gets their key from another one over to-device messages.
#[tokio::test(flavor = "multi_thread")]
async fn private_tags_pass_between_our_devices() {
    let hs = homeserver_or_skip!();
    let user = register(&hs, "tagger").await;
    let name = localpart(&user);
    let first = start(&hs, &name, &scratch_dir(), false).await;
    until_verified(&first, "the first session sets up cross-signing").await;
    // Recovery before there are tags: secret storage never has their key,
    // so the second device can only get it from the first.
    let key = first.enable_recovery(None).await.unwrap();

    first.set_user_tags("@someone:localhost", argumentative()).await.unwrap();
    let tags = first.user_tags().await;
    assert!(!tags.locked);
    assert_eq!(tags.tags["@someone:localhost"][0].label, "Argumentative");
    let sealed = miscord_core::notes::account_json(first.client(), miscord_core::user_tags::EVENT_TYPE).await;
    assert!(sealed["ciphertext"].is_string(), "sealed: {sealed}");
    assert!(!sealed.to_string().contains("Argumentative"), "nothing readable: {sealed}");

    let second = start(&hs, &name, &scratch_dir(), false).await;
    tokio::time::timeout(WAIT, async {
        while second.user_tags().await != Default::default() && !second.user_tags().await.locked {
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    })
    .await
    .ok();
    assert!(second.user_tags().await.locked, "a new device can't read them yet");
    assert!(second.set_user_tags("@other:localhost", argumentative()).await.is_err(), "nor overwrite them");
    second.recover(&key).await.unwrap();
    until_verified(&second, "the recovery key verifies the second session").await;
    let tags = until_unlocked(&second, "the first device sends the key").await;
    assert_eq!(tags["@someone:localhost"][0].color.as_deref(), Some("#ed4245"));

    // And it can change them now, for both.
    second.set_user_tags("@someone:localhost", vec![]).await.unwrap();
    second.set_user_tags("@other:localhost", argumentative()).await.unwrap();
    let tags = tokio::time::timeout(WAIT, async {
        loop {
            let view = first.user_tags().await;
            if view.tags.contains_key("@other:localhost") {
                return view.tags;
            }
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    })
    .await
    .expect("the first device sees the second's change");
    assert!(!tags.contains_key("@someone:localhost"));
}

/// With no other device left, the recovery key brings the tags' key from
/// secret storage, where setting up recovery put it.
#[tokio::test(flavor = "multi_thread")]
async fn private_tags_come_back_with_the_recovery_key() {
    let hs = homeserver_or_skip!();
    let user = register(&hs, "tagkeeper").await;
    let name = localpart(&user);
    let first = start(&hs, &name, &scratch_dir(), false).await;
    until_verified(&first, "the first session sets up cross-signing").await;
    first.set_user_tags("@someone:localhost", argumentative()).await.unwrap();
    let key = first.enable_recovery(None).await.unwrap();
    first.client().logout().await.unwrap();

    let second = start(&hs, &name, &scratch_dir(), false).await;
    second.recover(&key).await.unwrap();
    let tags = until_unlocked(&second, "secret storage has the key").await;
    assert_eq!(tags["@someone:localhost"][0].label, "Argumentative");
}

/// A game's art is uploaded once, made small, and kept on disk: asked again
/// (or after a restart) it's the same `mxc://`.
#[tokio::test(flavor = "multi_thread")]
async fn activity_art_is_uploaded_once_and_kept() {
    use miscord_core::activity_art::{Art, ArtCache};
    let hs = homeserver_or_skip!();
    let client = register(&hs, "artist").await;
    let dir = scratch_dir();
    let cover = dir.join("library_600x900.png");
    let big = image::RgbImage::from_fn(600, 900, |x, y| image::Rgb([(x % 256) as u8, (y % 256) as u8, 90]));
    big.save(&cover).unwrap();
    let art = Art::File(cover.clone());
    let now = SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_millis() as u64;

    let cache = ArtCache::new(&dir);
    let mxc = cache.picture(&client, &art, now).await.expect("uploaded");
    assert!(mxc.starts_with("mxc://"), "{mxc}");
    assert_eq!(cache.picture(&client, &art, now + 1).await.as_deref(), Some(mxc.as_str()));
    assert_eq!(
        ArtCache::new(&dir).picture(&client, &art, now + 2).await.as_deref(),
        Some(mxc.as_str()),
        "kept across a restart"
    );

    let uploaded = miscord_core::media::thumbnail(&client, &mxc, 800, false).await.unwrap();
    let back = image::load_from_memory(&uploaded).unwrap();
    assert!(back.width() <= 320 && back.height() <= 320, "{}x{}", back.width(), back.height());

    // Something that isn't a picture isn't uploaded.
    let junk = dir.join("junk.jpg");
    std::fs::write(&junk, b"nope").unwrap();
    assert_eq!(cache.picture(&client, &Art::File(junk), now).await, None);
}

/// A stand-in for ListenBrainz on this machine: one good token, and what
/// was sent kept.
async fn fake_listenbrainz() -> (String, Arc<std::sync::Mutex<Vec<String>>>) {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let url = format!("http://{}", listener.local_addr().unwrap());
    let sent = Arc::new(std::sync::Mutex::new(Vec::new()));
    let kept = sent.clone();
    tokio::spawn(async move {
        loop {
            let Ok((mut stream, _)) = listener.accept().await else { return };
            let kept = kept.clone();
            tokio::spawn(async move {
                let mut buf = Vec::new();
                let mut chunk = [0u8; 4096];
                // Head, then as much body as it says.
                loop {
                    let n = stream.read(&mut chunk).await.unwrap_or(0);
                    if n == 0 {
                        return;
                    }
                    buf.extend_from_slice(&chunk[..n]);
                    let text = String::from_utf8_lossy(&buf).to_string();
                    if let Some(end) = text.find("\r\n\r\n") {
                        let length = text
                            .lines()
                            .find_map(|l| l.to_ascii_lowercase().strip_prefix("content-length:").map(|v| v.trim().parse::<usize>().unwrap_or(0)))
                            .unwrap_or(0);
                        if buf.len() >= end + 4 + length {
                            break;
                        }
                    }
                }
                let text = String::from_utf8_lossy(&buf).to_string();
                let good = text.lines().any(|l| l.eq_ignore_ascii_case("authorization: Token tok-good-1234567890"));
                let body = if text.starts_with("GET /1/validate-token") {
                    if good { r#"{"valid":true,"user_name":"lb-user"}"# } else { r#"{"valid":false}"# }
                } else {
                    kept.lock().unwrap().push(text.split("\r\n\r\n").nth(1).unwrap_or_default().to_owned());
                    r#"{"status":"ok"}"#
                };
                let status = if good { "200 OK" } else { "401 Unauthorized" };
                let reply = format!("HTTP/1.1 {status}\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{body}", body.len());
                let _ = stream.write_all(reply.as_bytes()).await;
            });
        }
    });
    (url, sent)
}

/// Scrobbling's token is checked with the service, then sealed with the key
/// our tags use, never readable in the account data.
#[tokio::test(flavor = "multi_thread")]
async fn scrobbling_is_checked_and_sealed() {
    let hs = homeserver_or_skip!();
    let user = register(&hs, "scrobbler").await;
    let first = start(&hs, &localpart(&user), &scratch_dir(), false).await;
    let (url, _sent) = fake_listenbrainz().await;

    assert_eq!(first.scrobbling().await, Default::default());
    assert!(first.connect_listenbrainz("tok-bad", Some(&url)).await.is_err(), "a token the server doesn't know");
    assert!(!first.scrobbling().await.listenbrainz_connected);

    let who = first.connect_listenbrainz(" tok-good-1234567890 ", Some(&format!("{url}/"))).await.unwrap();
    assert_eq!(who, "lb-user");
    let view = first.scrobbling().await;
    assert!(view.listenbrainz_connected && !view.locked);
    assert_eq!(view.listenbrainz_user.as_deref(), Some("lb-user"));
    assert_eq!(view.listenbrainz_url.as_deref(), Some(url.as_str()));
    let sealed = miscord_core::notes::account_json(first.client(), miscord_core::scrobble::EVENT_TYPE).await;
    assert!(sealed["ciphertext"].is_string(), "sealed: {sealed}");
    assert!(!sealed.to_string().contains("tok-good"), "nothing readable: {sealed}");
    // Not settable as plain settings.
    assert!(first.set_account_settings(miscord_core::scrobble::EVENT_TYPE, "{}").await.is_err());

    // One key for both: tags made after are sealed with it too.
    first.set_user_tags("@someone:localhost", argumentative()).await.unwrap();
    let tags = miscord_core::notes::account_json(first.client(), miscord_core::user_tags::EVENT_TYPE).await;
    assert_eq!(tags["key_id"], sealed["key_id"]);
    assert!(!first.user_tags().await.locked);

    first.set_scrobble_skip_players(vec![" Amarok ".into(), "amarok".into(), "".into()]).await.unwrap();
    let view = first.scrobbling().await;
    assert_eq!(view.skip_players, ["Amarok"]);
    assert_eq!(view.listenbrainz_user.as_deref(), Some("lb-user"), "the rest kept");

    first.disconnect_listenbrainz().await.unwrap();
    assert!(!first.scrobbling().await.listenbrainz_connected);
}

/// A stand-in for Last.fm's API on localhost: its key is `good-key`, its
/// secret `good-secret`; a session is approved on the second ask, and what's
/// posted is kept.
async fn fake_lastfm() -> (String, Arc<std::sync::Mutex<Vec<Vec<(String, String)>>>>) {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let url = format!("http://{}/2.0", listener.local_addr().unwrap());
    let posted = Arc::new(std::sync::Mutex::new(Vec::new()));
    let kept = posted.clone();
    let asked = Arc::new(std::sync::atomic::AtomicU32::new(0));
    tokio::spawn(async move {
        loop {
            let Ok((mut stream, _)) = listener.accept().await else { return };
            let (kept, asked) = (kept.clone(), asked.clone());
            tokio::spawn(async move {
                let mut buf = Vec::new();
                let mut chunk = [0u8; 4096];
                loop {
                    let n = stream.read(&mut chunk).await.unwrap_or(0);
                    if n == 0 {
                        return;
                    }
                    buf.extend_from_slice(&chunk[..n]);
                    let text = String::from_utf8_lossy(&buf).to_string();
                    if let Some(end) = text.find("\r\n\r\n") {
                        let length = text
                            .lines()
                            .find_map(|l| l.to_ascii_lowercase().strip_prefix("content-length:").map(|v| v.trim().parse::<usize>().unwrap_or(0)))
                            .unwrap_or(0);
                        if buf.len() >= end + 4 + length {
                            break;
                        }
                    }
                }
                let text = String::from_utf8_lossy(&buf).to_string();
                let post = text.starts_with("POST ");
                let query = if post {
                    text.split("\r\n\r\n").nth(1).unwrap_or_default().to_owned()
                } else {
                    let line = text.lines().next().unwrap_or_default();
                    line.split(' ').nth(1).unwrap_or_default().split_once('?').map(|q| q.1).unwrap_or_default().to_owned()
                };
                let params: Vec<(String, String)> = matrix_sdk::reqwest::Url::parse(&format!("http://x/?{query}"))
                    .unwrap()
                    .query_pairs()
                    .map(|(k, v)| (k.into_owned(), v.into_owned()))
                    .collect();
                let get = |k: &str| params.iter().find(|p| p.0 == k).map(|p| p.1.clone()).unwrap_or_default();
                let unsigned: Vec<(String, String)> = params.iter().filter(|p| p.0 != "api_sig").cloned().collect();
                let signed = get("api_sig") == miscord_core::lastfm::sign(&unsigned, "good-secret");
                let body = if get("api_key") != "good-key" {
                    r#"{"error":10,"message":"Invalid API key"}"#.to_owned()
                } else if get("method") == "user.getRecentTracks" {
                    r##"{"recenttracks":{"track":[{"artist":{"#text":"Phone Artist"},"name":"Phone Song","@attr":{"nowplaying":"true"}}]}}"##.to_owned()
                } else if !signed {
                    r#"{"error":13,"message":"Invalid method signature supplied"}"#.to_owned()
                } else {
                    match get("method").as_str() {
                        "auth.getToken" => r#"{"token":"tok-1"}"#.to_owned(),
                        "auth.getSession" if asked.fetch_add(1, std::sync::atomic::Ordering::SeqCst) == 0 => {
                            r#"{"error":14,"message":"Unauthorized Token"}"#.to_owned()
                        }
                        "auth.getSession" => r#"{"session":{"name":"lf-user","key":"sk-1","subscriber":0}}"#.to_owned(),
                        _ if get("sk") != "sk-1" => r#"{"error":9,"message":"Invalid session key"}"#.to_owned(),
                        _ => {
                            kept.lock().unwrap().push(params.clone());
                            r#"{"scrobbles":{"@attr":{"accepted":1,"ignored":0}}}"#.to_owned()
                        }
                    }
                };
                let reply = format!("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{body}", body.len());
                let _ = stream.write_all(reply.as_bytes()).await;
            });
        }
    });
    (url, posted)
}

/// Last.fm is let in with the user's own key, approved in the browser, and
/// the session sealed as ListenBrainz's token is.
#[tokio::test(flavor = "multi_thread")]
async fn lastfm_is_approved_and_sealed() {
    let hs = homeserver_or_skip!();
    let user = register(&hs, "lastfmer").await;
    let first = start(&hs, &localpart(&user), &scratch_dir(), false).await;
    let (url, posted) = fake_lastfm().await;

    assert!(first.finish_lastfm().await.is_err(), "nothing begun");
    let wrong = first.begin_lastfm("bad-key", "good-secret", Some(&url)).await.unwrap_err();
    assert!(wrong.to_string().contains("API key"), "{wrong}");
    let wrong = first.begin_lastfm("good-key", "bad-secret", Some(&url)).await.unwrap_err();
    assert!(wrong.to_string().contains("secret"), "{wrong}");

    let page = first.begin_lastfm(" good-key ", "good-secret", Some(&url)).await.unwrap();
    let host = url.trim_end_matches("/2.0");
    assert_eq!(page, format!("{host}/api/auth/?api_key=good-key&token=tok-1"));
    assert_eq!(first.finish_lastfm().await.unwrap(), None, "not approved yet");
    assert_eq!(first.finish_lastfm().await.unwrap().as_deref(), Some("lf-user"));
    let view = first.scrobbling().await;
    assert!(view.lastfm_connected && !view.lastfm_rejected);
    assert_eq!(view.lastfm_user.as_deref(), Some("lf-user"));
    assert_eq!(view.lastfm_url.as_deref(), Some(url.as_str()));
    let sealed = miscord_core::notes::account_json(first.client(), miscord_core::scrobble::EVENT_TYPE).await;
    assert!(!sealed.to_string().contains("sk-1") && !sealed.to_string().contains("good-secret"), "{sealed}");

    // What's sent is signed and numbered.
    let lf = miscord_core::lastfm::LastFm {
        key: "good-key".into(),
        secret: "good-secret".into(),
        session: "sk-1".into(),
        user: Some("lf-user".into()),
        url: Some(url.clone()),
    };
    let http = matrix_sdk::reqwest::Client::new();
    let play = miscord_core::scrobble::Play {
        track: "Ça va".into(),
        artist: "A & B".into(),
        album: Some("Album".into()),
        player: None,
        duration_ms: Some(180_000),
        listened_at: 1_700_000_000,
    };
    miscord_core::lastfm::scrobble(&http, &lf, std::slice::from_ref(&play)).await.unwrap();
    let sent = posted.lock().unwrap().last().cloned().unwrap();
    assert!(sent.contains(&("track[0]".into(), "Ça va".into())), "{sent:?}");
    assert!(sent.contains(&("artist[0]".into(), "A & B".into())));
    assert!(sent.contains(&("timestamp[0]".into(), "1700000000".into())));
    let stale = miscord_core::lastfm::LastFm { session: "sk-old".into(), ..lf.clone() };
    assert!(miscord_core::lastfm::now_playing(&http, &stale, &play).await.unwrap_err().rejected());
    let heard = miscord_core::lastfm::playing_now(&http, &lf).await.unwrap().unwrap();
    assert_eq!(heard.track, "Phone Song");

    first.set_scrobble_show_heard(true).await.unwrap();
    assert!(first.scrobbling().await.show_heard);
    first.disconnect_lastfm().await.unwrap();
    let view = first.scrobbling().await;
    assert!(!view.lastfm_connected && view.show_heard);
}

/// Someone joining an encrypted room without an invite gets what was said
/// before from a member who was there: their Miscord asks, the member's
/// answers on its own, and the message opens.
#[tokio::test(flavor = "multi_thread")]
async fn history_reaches_who_joins_later() {
    history_reaches_newcomer(false).await;
}

/// With sending set to ask first, the member is asked, and says yes.
#[tokio::test(flavor = "multi_thread")]
async fn history_is_sent_when_the_member_says_so() {
    history_reaches_newcomer(true).await;
}

async fn history_reaches_newcomer(ask_first: bool) {
    use matrix_sdk::ruma::api::client::room::create_room::v3::RoomPreset;
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::timeline::{EntryContent, TimelineEntry, TimelineKind, Undecryptable};

    let hs = homeserver_or_skip!();
    let (here, later) = (register(&hs, "washere").await, register(&hs, "joinslater").await);
    let owner = start(&hs, &localpart(&here), &scratch_dir(), false).await;
    let newcomer = start(&hs, &localpart(&later), &scratch_dir(), false).await;
    if ask_first {
        let settings = owner.privacy();
        owner
            .set_privacy(miscord_core::privacy::PrivacySettings {
                send_history: miscord_core::privacy::SendHistory::AskFirst,
                ..settings
            })
            .unwrap();
    }

    // Public, so joining needs no invite; history shared with later members.
    let mut request = CreateRoom::new();
    request.name = Some("history".into());
    request.preset = Some(RoomPreset::PublicChat);
    let room_id = owner.client().create_room(request).await.unwrap().room_id().to_owned();
    let room = owner.client().get_room(&room_id).unwrap();
    room.send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    let deadline = tokio::time::Instant::now() + WAIT;
    while !room.latest_encryption_state().await.unwrap().is_encrypted() {
        assert!(tokio::time::Instant::now() < deadline, "the room never became encrypted");
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
    room.send(RoomMessageEventContent::text_plain("said before you came")).await.unwrap();

    newcomer.client().join_room_by_id(&room_id).await.unwrap();
    let deadline = tokio::time::Instant::now() + WAIT;
    while newcomer.client().get_room(&room_id).is_none() {
        assert!(tokio::time::Instant::now() < deadline, "the newcomer never saw the room");
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
    let timeline = newcomer.timeline(room_id.as_str(), TimelineKind::Standalone, None).await.unwrap();
    // Kept open, so its locked messages are noticed as they load.
    let (_, _stream) = timeline.subscribe().await;
    let _ = timeline.paginate_back(20).await;
    let locked = |entries: &[TimelineEntry]| {
        entries.iter().any(|e| {
            matches!(e, TimelineEntry::Event(e)
                if matches!(e.content, EntryContent::UnableToDecrypt { reason: Undecryptable::BeforeJoined }))
        })
    };
    let (entries, _) = timeline.subscribe().await;
    assert!(locked(&entries) || texts(&entries).contains(&"said before you came"), "{entries:#?}");

    if ask_first {
        let mut asks = owner.history_asks();
        let ask = tokio::time::timeout(WAIT, asks.wait_for(|a| !a.is_empty())).await.expect("never asked")
            .unwrap()[0]
            .clone();
        assert_eq!((ask.room_id.as_str(), ask.user_id.as_str()), (room_id.as_str(), later.user_id().unwrap().as_str()));
        owner.answer_history_ask(&ask.request_id, true).await.unwrap();
        assert!(owner.history_asks().borrow().is_empty());
    }
    // Asking waits a moment to gather, answering up to fifteen seconds.
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let (entries, _) = timeline.subscribe().await;
        if texts(&entries).contains(&"said before you came") {
            break;
        }
        assert!(tokio::time::Instant::now() < deadline, "the history never opened: {entries:#?}");
        tokio::time::sleep(Duration::from_millis(500)).await;
    }
}

/// Nobody needs to be online at once: the member with the keys is away
/// when the newcomer asks, the newcomer has quit by the time the member's
/// Miscord starts and answers, and the history opens when the newcomer's
/// starts again, the request kept on disk.
#[tokio::test(flavor = "multi_thread")]
async fn history_reaches_newcomer_across_absences() {
    use matrix_sdk::ruma::api::client::room::create_room::v3::RoomPreset;
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::timeline::TimelineKind;

    let hs = homeserver_or_skip!();
    let (here, later) = (register(&hs, "wasaway").await, register(&hs, "cameafter").await);
    let (owner_dir, newcomer_dir) = (scratch_dir(), scratch_dir());
    let signed_in = |dir: std::path::PathBuf, user: String| {
        let hs = hs.clone();
        async move {
            let (session, secret) = Session::login(&dir, &hs, &user, PASSWORD, None).await.unwrap();
            let session = Arc::new(session);
            session.disable_sliding_sync();
            (session, secret)
        }
    };
    let syncing = |session: &Arc<Session>| {
        let session = session.clone();
        tokio::spawn(async move { session.sync(|_| {}).await })
    };
    // Answers go only to, and are only taken from, devices their owner has
    // signed: nobody leaves before theirs is.
    let signed = |session: Arc<Session>| async move {
        let deadline = tokio::time::Instant::now() + WAIT;
        while !session.client().encryption().cross_signing_status().await.is_some_and(|s| s.is_complete()) {
            assert!(tokio::time::Instant::now() < deadline, "cross-signing never came");
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    };

    let (owner, owner_secret) = signed_in(owner_dir.clone(), localpart(&here)).await;
    let owner_sync = syncing(&owner);
    let mut request = CreateRoom::new();
    request.name = Some("while away".into());
    request.preset = Some(RoomPreset::PublicChat);
    let room_id = owner.client().create_room(request).await.unwrap().room_id().to_owned();
    let room = owner.client().get_room(&room_id).unwrap();
    room.send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    let deadline = tokio::time::Instant::now() + WAIT;
    while !room.latest_encryption_state().await.unwrap().is_encrypted() {
        assert!(tokio::time::Instant::now() < deadline, "the room never became encrypted");
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
    room.send(RoomMessageEventContent::text_plain("said long before")).await.unwrap();
    signed(owner.clone()).await;
    // The member goes away.
    owner_sync.abort();
    let _ = owner_sync.await;
    drop((room, owner));

    let (newcomer, newcomer_secret) = signed_in(newcomer_dir.clone(), localpart(&later)).await;
    let newcomer_sync = syncing(&newcomer);
    newcomer.client().join_room_by_id(&room_id).await.unwrap();
    let deadline = tokio::time::Instant::now() + WAIT;
    while newcomer.client().get_room(&room_id).is_none() {
        assert!(tokio::time::Instant::now() < deadline, "the newcomer never saw the room");
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
    let timeline = newcomer.timeline(room_id.as_str(), TimelineKind::Standalone, None).await.unwrap();
    let (_, stream) = timeline.subscribe().await;
    let _ = timeline.paginate_back(20).await;
    // Asked, a few seconds after the locked message was seen; kept on disk.
    let saved = newcomer_dir.join("history-share.json");
    let deadline = tokio::time::Instant::now() + WAIT;
    while !std::fs::read_to_string(&saved).is_ok_and(|s| s.contains("\"all\":true")) {
        // Looked at, as the app's screen does, so its locked message is noticed.
        let (entries, _) = timeline.subscribe().await;
        assert!(tokio::time::Instant::now() < deadline, "the newcomer never asked: {entries:#?}");
        tokio::time::sleep(Duration::from_millis(300)).await;
    }
    signed(newcomer.clone()).await;
    // And quits.
    newcomer_sync.abort();
    let _ = newcomer_sync.await;
    drop((stream, timeline, newcomer));

    // The member's Miscord starts, finds the request waiting, and answers.
    let owner = Arc::new(Session::restore(&owner_dir, &owner_secret, None).await.unwrap());
    owner.disable_sliding_sync();
    let _owner_sync = syncing(&owner);
    // Answering waits up to fifteen seconds, so whoever's first can stop the rest.
    tokio::time::sleep(Duration::from_secs(20)).await;

    // The newcomer's starts again, and takes the answer to the kept request.
    let newcomer = Arc::new(Session::restore(&newcomer_dir, &newcomer_secret, None).await.unwrap());
    newcomer.disable_sliding_sync();
    let _newcomer_sync = syncing(&newcomer);
    let deadline = tokio::time::Instant::now() + WAIT;
    while newcomer.client().get_room(&room_id).is_none() {
        assert!(tokio::time::Instant::now() < deadline, "the newcomer's room never came back");
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
    let timeline = newcomer.timeline(room_id.as_str(), TimelineKind::Standalone, None).await.unwrap();
    let (_, _stream) = timeline.subscribe().await;
    let _ = timeline.paginate_back(20).await;
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let (entries, _) = timeline.subscribe().await;
        if texts(&entries).contains(&"said long before") {
            break;
        }
        assert!(tokio::time::Instant::now() < deadline, "the history never opened: {entries:#?}");
        tokio::time::sleep(Duration::from_millis(500)).await;
    }
}

/// When those asked don't have a message's keys, its notice says so: the
/// sender has left, and the admin asked joined after it was sent.
#[tokio::test(flavor = "multi_thread")]
async fn history_nobody_has_says_so() {
    use matrix_sdk::ruma::api::client::room::create_room::v3::RoomPreset;
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::timeline::{EntryContent, TimelineEntry, TimelineKind, Undecryptable};

    let hs = homeserver_or_skip!();
    let (a, b, c) = (register(&hs, "sentit").await, register(&hs, "adminlate").await, register(&hs, "newest").await);
    let sender = start(&hs, &localpart(&a), &scratch_dir(), false).await;
    let admin = start(&hs, &localpart(&b), &scratch_dir(), false).await;
    let newcomer = start(&hs, &localpart(&c), &scratch_dir(), false).await;

    let mut request = CreateRoom::new();
    request.name = Some("gone".into());
    request.preset = Some(RoomPreset::PublicChat);
    let admin_id = b.user_id().unwrap().to_owned();
    let levels = serde_json::json!({ "users": { admin_id.as_str(): 100 } });
    request.power_level_content_override = Some(Raw::new(&levels).unwrap().cast_unchecked());
    let room_id = sender.client().create_room(request).await.unwrap().room_id().to_owned();
    let room = sender.client().get_room(&room_id).unwrap();
    room.send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    let deadline = tokio::time::Instant::now() + WAIT;
    while !room.latest_encryption_state().await.unwrap().is_encrypted() {
        assert!(tokio::time::Instant::now() < deadline, "the room never became encrypted");
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
    room.send(RoomMessageEventContent::text_plain("nobody kept this")).await.unwrap();

    // The admin joins after it, never opens it, and the sender leaves.
    admin.client().join_room_by_id(&room_id).await.unwrap();
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let synced = admin.client().get_room(&room_id);
        let is_admin = match &synced {
            Some(r) => r.power_levels().await.is_ok_and(|l| l.for_user(&admin_id) == matrix_sdk::ruma::events::room::power_levels::UserPowerLevel::Int(matrix_sdk::ruma::Int::new(100).unwrap())),
            None => false,
        };
        if is_admin {
            break;
        }
        assert!(tokio::time::Instant::now() < deadline, "the admin never saw their power");
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
    room.leave().await.unwrap();

    newcomer.client().join_room_by_id(&room_id).await.unwrap();
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let synced = newcomer.client().get_room(&room_id);
        let ready = match &synced {
            Some(r) => r.power_levels().await.is_ok_and(|l| l.for_user(&admin_id) == matrix_sdk::ruma::events::room::power_levels::UserPowerLevel::Int(matrix_sdk::ruma::Int::new(100).unwrap())),
            None => false,
        };
        if ready {
            break;
        }
        assert!(tokio::time::Instant::now() < deadline, "the newcomer never saw the room");
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
    let timeline = newcomer.timeline(room_id.as_str(), TimelineKind::Standalone, None).await.unwrap();
    let (_, _stream) = timeline.subscribe().await;
    let _ = timeline.paginate_back(20).await;
    // Asking waits a moment to gather, the admin's answer up to fifteen
    // seconds.
    let deadline = tokio::time::Instant::now() + WAIT;
    loop {
        let (entries, _) = timeline.subscribe().await;
        let reasons: Vec<_> = entries
            .iter()
            .filter_map(|e| match e {
                TimelineEntry::Event(e) => match e.content {
                    EntryContent::UnableToDecrypt { reason } => Some(reason),
                    _ => None,
                },
                _ => None,
            })
            .collect();
        if reasons.contains(&Undecryptable::NobodyHasKeys) {
            break;
        }
        assert!(tokio::time::Instant::now() < deadline, "never told nobody has it: {reasons:?}");
        tokio::time::sleep(Duration::from_millis(500)).await;
    }
}

/// A channel and then its server upgraded: Miscord's own state goes along,
/// the server lists the new channel in the old one's place, the server's
/// new version keeps its channels, and a member sees each as moved until
/// they join the new version.
#[tokio::test(flavor = "multi_thread")]
async fn upgraded_channels_and_servers_are_followed() {
    use matrix_sdk::ruma::api::client::room::create_room::v3::RoomPreset;
    use matrix_sdk::ruma::events::space::parent::SpaceParentEventContent;

    let hs = homeserver_or_skip!();
    let (a, b) = (register(&hs, "upgrader").await, register(&hs, "member").await);
    let owner = start(&hs, &localpart(&a), &scratch_dir(), false).await;
    let member = start(&hs, &localpart(&b), &scratch_dir(), false).await;
    let server = |list: &ServerList, id: &str| list.servers.iter().find(|s| s.space_id == id).cloned();

    // A server and two channels on an old room version, as on matrix.org.
    let make = |name: &str, space: bool| {
        let mut request = CreateRoom::new();
        request.name = Some(name.to_owned());
        request.preset = Some(RoomPreset::PublicChat);
        request.room_version = Some(matrix_sdk::ruma::RoomVersionId::V10);
        if space {
            let mut content = CreationContent::new();
            content.room_type = Some(RoomType::Space);
            request.creation_content = Some(Raw::new(&content).unwrap());
        }
        let client = owner.client().clone();
        async move { client.create_room(request).await.unwrap().room_id().to_owned() }
    };
    let space_id = make("Upgrades", true).await;
    let space = space_id.to_string();
    let mut channels = Vec::new();
    for name in ["general", "chat"] {
        let id = make(name, false).await;
        add_child(owner.client(), &space_id, &id).await;
        let server_name: OwnedServerName = a.user_id().unwrap().server_name().to_owned();
        let mut parent = SpaceParentEventContent::new(vec![server_name]);
        parent.canonical = true;
        owner.client().get_room(&id).unwrap().send_state_event_for_key(&space_id, parent).await.unwrap();
        channels.push(id);
    }
    member.join_room(&space, &[]).await.unwrap();
    for id in &channels {
        member.join_room(id.as_str(), &[]).await.unwrap();
    }
    wait_for(&member, "the server's channels", |list| {
        server(list, &space).is_some_and(|s| s.all_channels().filter(|c| c.joined).count() == 2)
    })
    .await;
    let old = channels[0].to_string();
    let old_room = owner.client().get_room(&channels[0]).unwrap();
    old_room.send_state_event_raw("com.miscord.overrides", "", serde_json::json!({ "test": true })).await.unwrap();

    let info = owner.room_upgrade(&old).await.unwrap();
    assert!(info.can_upgrade && info.successor.is_none(), "{info:?}");
    let version = info.recommended.expect("the homeserver's default is newer than 10");
    assert!(!member.room_upgrade(&old).await.unwrap().can_upgrade);

    // The channel.
    let new = owner.upgrade_room(&old, &version).await.unwrap();
    wait_for(&owner, "the new channel in the old one's place", |list| {
        server(list, &space).is_some_and(|s| {
            let ids: Vec<_> = s.all_channels().map(|c| c.room_id.as_str()).collect();
            ids.contains(&new.as_str()) && !ids.contains(&old.as_str())
        })
    })
    .await;
    let new_room = owner.client().get_room(&OwnedRoomId::try_from(new.as_str()).unwrap()).unwrap();
    let deadline = tokio::time::Instant::now() + WAIT;
    while new_room.get_state_event(matrix_sdk::ruma::events::StateEventType::from("com.miscord.overrides"), "").await.unwrap().is_none() {
        assert!(tokio::time::Instant::now() < deadline, "Miscord's state never went along");
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
    let upgraded = owner.room_upgrade(&new).await.unwrap();
    assert_eq!((upgraded.version.as_str(), upgraded.predecessor.as_deref()), (version.as_str(), Some(old.as_str())));

    wait_for(&member, "the old channel shown as moved", |list| {
        server(list, &space).is_some_and(|s| s.all_channels().any(|c| c.room_id == old && c.moved_to.as_deref() == Some(new.as_str())))
    })
    .await;
    assert_eq!(member.join_new_version(&old).await.unwrap(), new);
    wait_for(&member, "the new channel, joined", |list| {
        server(list, &space).is_some_and(|s| {
            s.all_channels().any(|c| c.room_id == new && c.joined) && !s.all_channels().any(|c| c.room_id == old)
        })
    })
    .await;

    // The server.
    let new_space = owner.upgrade_room(&space, &version).await.unwrap();
    wait_for(&owner, "the new server with its channels", |list| {
        list.servers.len() == 1 && server(list, &new_space).is_some_and(|s| s.all_channels().count() == 2)
    })
    .await;
    wait_for(&member, "the old server shown as moved", |list| {
        server(list, &space).is_some_and(|s| s.moved_to.as_deref() == Some(new_space.as_str()))
    })
    .await;
    assert_eq!(member.join_new_version(&space).await.unwrap(), new_space);
    wait_for(&member, "the new server, with the channels still joined", |list| {
        list.servers.len() == 1
            && server(list, &new_space).is_some_and(|s| s.all_channels().filter(|c| c.joined).count() == 2)
    })
    .await;
}

/// Someone blocked is on the list, and what they say after doesn't reach
/// us; unblocking takes them off it.
#[tokio::test(flavor = "multi_thread")]
async fn blocked_people_dont_reach_us() {
    use miscord_core::timeline::TimelineKind;

    let hs = homeserver_or_skip!();
    let (a, b) = (register(&hs, "blocker").await, register(&hs, "blocked").await);
    let me = start(&hs, &localpart(&a), &scratch_dir(), false).await;
    let room_id = create_room(&b, "shared", false, &[a.user_id().unwrap().to_owned()]).await;
    let deadline = tokio::time::Instant::now() + WAIT;
    while me.client().get_room(&room_id).is_none() {
        assert!(tokio::time::Instant::now() < deadline, "never invited");
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
    me.join_room(room_id.as_str(), &[]).await.unwrap();
    let them = b.user_id().unwrap().to_string();
    let shared = b.get_room(&room_id).unwrap();
    shared.send(RoomMessageEventContent::text_plain("before")).await.unwrap();
    let timeline = me.timeline(room_id.as_str(), TimelineKind::Standalone, None).await.unwrap();
    wait_for_entries(&timeline, "their message", |e| texts(e).contains(&"before")).await;

    assert!(me.block_user(a.user_id().unwrap().as_str()).await.is_err(), "not ourselves");
    me.block_user(&them).await.unwrap();
    let mut blocked = me.blocked();
    tokio::time::timeout(WAIT, blocked.wait_for(|list| list.contains(&them))).await.expect("never listed").unwrap();

    shared.send(RoomMessageEventContent::text_plain("after")).await.unwrap();
    shared.send(RoomMessageEventContent::text_plain("still after")).await.unwrap();
    // Our own message after theirs: once it's here, theirs would be too.
    me.client().get_room(&room_id).unwrap().send(RoomMessageEventContent::text_plain("mine")).await.unwrap();
    let timeline = me.timeline(room_id.as_str(), TimelineKind::Standalone, None).await.unwrap();
    wait_for_entries(&timeline, "our own message", |e| texts(e).contains(&"mine")).await;
    let (entries, _) = timeline.subscribe().await;
    assert!(!texts(&entries).iter().any(|t| t.contains("after")), "{:?}", texts(&entries));

    me.unblock_user(&them).await.unwrap();
    tokio::time::timeout(WAIT, blocked.wait_for(|list| !list.contains(&them))).await.expect("never unlisted").unwrap();
}

/// A muted channel stays quiet, except for a VIP, and for the channel
/// made a VIP itself: the push rules let them through, and they come marked.
#[tokio::test(flavor = "multi_thread")]
async fn vips_get_through_a_muted_channel() {
    use miscord_model::spaces::NotifyLevel;

    let hs = homeserver_or_skip!();
    let (a, b) = (register(&hs, "vipfan").await, register(&hs, "vipsender").await);
    let shared = create_room(&b, "loud", false, &[a.user_id().unwrap().to_owned()]).await;
    a.join_room_by_id(&shared).await.unwrap();
    let me = start(&hs, &localpart(&a), &scratch_dir(), false).await;
    wait_for(&me, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    me.set_notify_level(shared.as_str(), NotifyLevel::Mute).await.unwrap();
    let mut notes = me.notifications();
    tokio::time::sleep(Duration::from_secs(2)).await;
    let room = b.get_room(&shared).unwrap();
    let send = |text: &'static str| {
        let room = room.clone();
        async move { room.send(RoomMessageEventContent::text_plain(text)).await.unwrap() }
    };
    let body_of = async |notes: &mut tokio::sync::broadcast::Receiver<miscord_core::notifications::MessageNotification>,
                         wait: Duration| {
        tokio::time::timeout(wait, notes.recv()).await.ok().map(|n| n.unwrap())
    };

    send("muted, so quiet").await;
    assert_eq!(body_of(&mut notes, Duration::from_secs(4)).await, None);

    let sender = b.user_id().unwrap().to_string();
    me.set_vip(&sender, true).await.unwrap();
    assert!(me.vip_settings().await.people.contains(&sender));
    tokio::time::sleep(Duration::from_secs(1)).await;
    send("from a VIP").await;
    let n = body_of(&mut notes, WAIT).await.expect("the VIP didn't get through");
    assert_eq!(n.body, "from a VIP");
    assert!(n.vip, "{n:?}");

    me.set_vip(&sender, false).await.unwrap();
    me.set_vip(shared.as_str(), true).await.unwrap();
    tokio::time::sleep(Duration::from_secs(1)).await;
    send("in a VIP channel").await;
    let n = body_of(&mut notes, WAIT).await.expect("the VIP channel didn't get through");
    assert_eq!(n.body, "in a VIP channel");
    assert!(n.vip);
    assert!(me.set_vip(a.user_id().unwrap().as_str(), true).await.is_err());

    // Through Do Not Disturb, and sent silently, still.
    me.set_presence_status(miscord_core::presence::Status::Busy).await.unwrap();
    tokio::time::sleep(Duration::from_secs(1)).await;
    send("while busy").await;
    let n = body_of(&mut notes, WAIT).await.expect("the VIP didn't get through Do Not Disturb");
    assert_eq!(n.body, "while busy");
    let silent = serde_json::json!({ "msgtype": "m.text", "body": "shh, but it's a VIP", "com.miscord.silent": true });
    room.send_raw("m.room.message", silent).await.unwrap();
    let n = body_of(&mut notes, WAIT).await.expect("the VIP's silent message didn't get through");
    assert_eq!(n.body, "shh, but it's a VIP");
    // Not a VIP: Do Not Disturb holds.
    me.set_vip(shared.as_str(), false).await.unwrap();
    tokio::time::sleep(Duration::from_secs(1)).await;
    me.set_notify_level(shared.as_str(), NotifyLevel::All).await.unwrap();
    send("busy, so quiet").await;
    assert_eq!(body_of(&mut notes, Duration::from_secs(4)).await, None);
}

/// A reply soon after we post in a conversation comes marked as us being
/// in it, so it needn't pop up; the first message there isn't.
#[tokio::test(flavor = "multi_thread")]
async fn replies_just_after_we_post_come_marked() {
    use miscord_core::timeline::TimelineKind;

    let hs = homeserver_or_skip!();
    let (a, b) = (register(&hs, "talker").await, register(&hs, "replier").await);
    let shared = create_room(&b, "chat", false, &[a.user_id().unwrap().to_owned()]).await;
    a.join_room_by_id(&shared).await.unwrap();
    let me = start(&hs, &localpart(&a), &scratch_dir(), false).await;
    wait_for(&me, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    let mut notes = me.notifications();
    let next = |notes: &mut tokio::sync::broadcast::Receiver<miscord_core::notifications::MessageNotification>| {
        let notes = notes.resubscribe();
        async move {
            let mut notes = notes;
            tokio::time::timeout(WAIT, notes.recv()).await.expect("no notification").unwrap()
        }
    };
    // Let the first sync settle, so only live messages notify.
    tokio::time::sleep(Duration::from_secs(2)).await;
    let first = next(&mut notes);
    b.get_room(&shared).unwrap().send(RoomMessageEventContent::text_plain("anyone here?")).await.unwrap();
    let first = first.await;
    assert_eq!(first.body, "anyone here?");
    assert!(!first.talking);

    let timeline = me.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
    timeline.send(&Draft { text: "yes, me".into(), ..Default::default() }, None).await.unwrap();
    wait_for_entries(&timeline, "our message", |e| texts(e).contains(&"yes, me")).await;
    let reply = next(&mut notes);
    b.get_room(&shared).unwrap().send(RoomMessageEventContent::text_plain("great")).await.unwrap();
    let reply = reply.await;
    assert_eq!(reply.body, "great");
    assert!(reply.talking, "{reply:?}");
}

#[tokio::test(flavor = "multi_thread")]
async fn activity_is_shown_server_by_server() {
    use miscord_core::activity::{Activity, Kind, Seen};
    use miscord_core::servers::Access;
    let hs = homeserver_or_skip!();
    let player = register(&hs, "player").await;
    let watcher = register(&hs, "watcher").await;
    let player = start(&hs, &localpart(&player), &scratch_dir(), true).await;
    let watcher = start(&hs, &localpart(&watcher), &scratch_dir(), true).await;
    let me = player.client().user_id().unwrap().to_string();

    // Two servers made in Miscord, where members may say what they play.
    let shown = player.create_server("Arcade", None, Access::Link, false).await.unwrap();
    let hidden = player.create_server("Office", None, Access::Link, false).await.unwrap();
    for server in [&shown, &hidden] {
        let mut link = None;
        for _ in 0..100 {
            link = player.server_invite_link(server).await.unwrap();
            if link.is_some() {
                break;
            }
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
        let link = link.expect("an open server's link");
        watcher.join_server(&link, &[]).await.unwrap();
        assert!(player.activity_allowed(server).await.unwrap());
    }
    let settings = serde_json::json!({
        "enabled": true,
        "by_server": true,
        "profile": false,
        "servers": { &shown: true, &hidden: false },
    });
    player.set_account_settings(miscord_core::activity::SETTINGS, &settings.to_string()).await.unwrap();
    player.set_activity_here(
        Kind::Game,
        Some(Seen {
            activity: Activity {
                kind: Kind::Game,
                name: "Factorio".into(),
                artist: None,
                album: None,
                app: Some("Steam".into()),
                details: None,
                since: Some(1),
                ends: None,
                picture: None,
                link: None,
                join: None,
            },
            playing: true,
            heard: false,
            art: None,
        }),
    );

    let playing_in = |server: String| {
        let (watcher, me) = (watcher.clone(), me.clone());
        async move { watcher.user_card_in(&me, &server).await.unwrap().activity }
    };
    let mut tries = 0;
    while playing_in(shown.clone()).await.is_empty() {
        tries += 1;
        assert!(tries < 120, "the chosen server never saw it");
        tokio::time::sleep(Duration::from_millis(500)).await;
    }
    assert_eq!(playing_in(shown.clone()).await[0].name, "Factorio");
    assert!(playing_in(hidden.clone()).await.is_empty(), "a server left out sees nothing");
    let card = watcher.user_card(&me).await.unwrap();
    assert!(card.activity_by_server);
    assert!(card.activity.is_empty(), "nor does the profile, turned off");

    // Turned off there too: it's emptied.
    let settings = serde_json::json!({
        "enabled": true,
        "by_server": true,
        "profile": false,
        "servers": { &shown: false, &hidden: false },
    });
    player.set_account_settings(miscord_core::activity::SETTINGS, &settings.to_string()).await.unwrap();
    let mut tries = 0;
    while !playing_in(shown.clone()).await.is_empty() {
        tries += 1;
        assert!(tries < 120, "it stayed after the server was turned off");
        tokio::time::sleep(Duration::from_millis(500)).await;
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn friends_ask_accept_and_remove() {
    use miscord_core::friends::Standing;
    let hs = homeserver_or_skip!();
    let a = register(&hs, "asker").await;
    let b = register(&hs, "asked").await;
    let a = start(&hs, &localpart(&a), &scratch_dir(), true).await;
    let b = start(&hs, &localpart(&b), &scratch_dir(), true).await;
    let a_id = a.client().user_id().unwrap().to_string();
    let b_id = b.client().user_id().unwrap().to_string();
    let standing = |l: &ServerList, who: &str| l.friends.iter().find(|f| f.user_id == who).map(|f| f.standing);

    // No DM yet: one's started, its invite marked as a friend request.
    let room = a.add_friend(&b_id).await.unwrap();
    wait_for(&a, "our request", |l| standing(l, &b_id) == Some(Standing::Sent)).await;
    wait_for(&b, "the marked invite", |l| l.invites.iter().any(|i| i.room_id == room && i.friend_request)).await;

    b.accept_friend_invite(&room).await.unwrap();
    wait_for(&b, "friends on their side", |l| standing(l, &a_id) == Some(Standing::Friends)).await;
    wait_for(&a, "friends on ours", |l| standing(l, &b_id) == Some(Standing::Friends)).await;

    // Removed by one: gone for both.
    b.remove_friend(&a_id).await.unwrap();
    wait_for(&b, "removed on their side", |l| standing(l, &a_id).is_none()).await;
    wait_for(&a, "removed on ours", |l| standing(l, &b_id).is_none()).await;

    // Asked again in the same DM, from a fresh start of theirs, which has
    // to ask the homeserver for it: a request again.
    assert_eq!(a.add_friend(&b_id).await.unwrap(), room);
    wait_for(&b, "asked again", |l| standing(l, &a_id) == Some(Standing::Received)).await;
    let again = start(&hs, &localpart(b.client()), &scratch_dir(), true).await;
    wait_for(&again, "the request, fetched", |l| standing(l, &a_id) == Some(Standing::Received)).await;
    b.add_friend(&a_id).await.unwrap();
    wait_for(&a, "friends again", |l| standing(l, &b_id) == Some(Standing::Friends)).await;
}

/// A game talking to Discord's protocol, as far as joining goes.
mod fake_game {
    use serde_json::Value;
    use tokio::io::{AsyncReadExt, AsyncWriteExt, DuplexStream};

    pub async fn send(s: &mut DuplexStream, op: u32, v: Value) {
        let body = serde_json::to_vec(&v).unwrap();
        s.write_all(&op.to_le_bytes()).await.unwrap();
        s.write_all(&(body.len() as u32).to_le_bytes()).await.unwrap();
        s.write_all(&body).await.unwrap();
    }

    pub async fn read(s: &mut DuplexStream) -> Value {
        let mut head = [0u8; 8];
        s.read_exact(&mut head).await.unwrap();
        let len = u32::from_le_bytes(head[4..].try_into().unwrap()) as usize;
        let mut body = vec![0u8; len];
        s.read_exact(&mut body).await.unwrap();
        serde_json::from_slice(&body).unwrap()
    }

    /// Connects to `reports` as Discord application `app`, and says `activity`.
    pub async fn connect(reports: std::sync::Arc<miscord_core::activity_rpc::Reports>, conn: u64, app: &str, activity: Value) -> DuplexStream {
        let (mut game, ours) = tokio::io::duplex(8192);
        tokio::spawn(miscord_core::activity_rpc::serve(ours, conn, None, reports));
        send(&mut game, 0, serde_json::json!({ "v": 1, "client_id": app })).await;
        read(&mut game).await;
        send(&mut game, 1, serde_json::json!({ "cmd": "SUBSCRIBE", "evt": "ACTIVITY_JOIN", "nonce": "1" })).await;
        read(&mut game).await;
        send(&mut game, 1, serde_json::json!({ "cmd": "SET_ACTIVITY", "nonce": "2", "args": { "activity": activity } })).await;
        read(&mut game).await;
        game
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn friends_join_each_others_games() {
    use miscord_core::friends::Standing;
    let hs = homeserver_or_skip!();
    let a = register(&hs, "joiner").await;
    let b = register(&hs, "host").await;
    let a = start(&hs, &localpart(&a), &scratch_dir(), true).await;
    let b = start(&hs, &localpart(&b), &scratch_dir(), true).await;
    let a_id = a.client().user_id().unwrap().to_string();
    let b_id = b.client().user_id().unwrap().to_string();

    // Ours is open too, listening for a join.
    a.game_reports().set_listening(true);
    let mut ours = fake_game::connect(a.game_reports(), 1, "4242", serde_json::json!({ "details": "Menu" })).await;

    // Not friends yet: nothing's asked.
    assert!(a.ask_to_join(&b_id, "4242").await.is_err());

    let room = a.add_friend(&b_id).await.unwrap();
    wait_for(&b, "the request", |l| l.invites.iter().any(|i| i.room_id == room)).await;
    b.accept_friend_invite(&room).await.unwrap();
    let friends = |who: String| move |l: &ServerList| l.friends.iter().any(|f| f.user_id == who && f.standing == Standing::Friends);
    wait_for(&a, "friends", friends(b_id.clone())).await;
    wait_for(&b, "friends", friends(a_id.clone())).await;

    // The host's game offers joining. Connected only now: with sharing
    // games off, as it is here, the host's listener drops what games said
    // every little while.
    let _hosting = fake_game::connect(
        b.game_reports(),
        1,
        "4242",
        serde_json::json!({ "details": "In a party", "secrets": { "join": "party-7" } }),
    )
    .await;
    assert!(a.ask_to_join(&b_id, "4242").await.unwrap(), "our game's open");
    let join = tokio::time::timeout(Duration::from_secs(5), fake_game::read(&mut ours)).await.unwrap();
    assert_eq!(join["evt"], "ACTIVITY_JOIN");
    assert_eq!(join["data"]["secret"], "party-7");

    // A game they're not in: no.
    assert!(a.ask_to_join(&b_id, "999").await.is_err());
}

/// A SOCKS5 server of the test's own, no auth: each name it's asked for is
/// noted, and `proxied.test` is taken to [to] (the homeserver's host).
async fn socks_server(to: String) -> (u16, Arc<std::sync::Mutex<Vec<String>>>) {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    let listener = tokio::net::TcpListener::bind(("127.0.0.1", 0)).await.unwrap();
    let port = listener.local_addr().unwrap().port();
    let asked = Arc::new(std::sync::Mutex::new(Vec::new()));
    let noted = asked.clone();
    tokio::spawn(async move {
        loop {
            let (mut s, _) = listener.accept().await.unwrap();
            let (noted, to) = (noted.clone(), to.clone());
            tokio::spawn(async move {
                let mut b = [0u8; 2];
                s.read_exact(&mut b).await.ok()?;
                let mut methods = vec![0u8; b[1] as usize];
                s.read_exact(&mut methods).await.ok()?;
                s.write_all(&[5, 0]).await.ok()?;
                let mut head = [0u8; 4];
                s.read_exact(&mut head).await.ok()?;
                // Names only: nothing resolved on the device.
                assert_eq!(head[3], 3, "the name goes to the proxy");
                let mut len = [0u8; 1];
                s.read_exact(&mut len).await.ok()?;
                let mut name = vec![0u8; len[0] as usize];
                s.read_exact(&mut name).await.ok()?;
                let name = String::from_utf8(name).ok()?;
                let mut port = [0u8; 2];
                s.read_exact(&mut port).await.ok()?;
                let port = u16::from_be_bytes(port);
                noted.lock().unwrap().push(format!("{name}:{port}"));
                let host = if name == "proxied.test" { to.as_str() } else { name.as_str() };
                let mut far = tokio::net::TcpStream::connect((host, port)).await.ok()?;
                s.write_all(&[5, 0, 0, 1, 127, 0, 0, 1, 0, 0]).await.ok()?;
                tokio::io::copy_bidirectional(&mut s, &mut far).await.ok()
            });
        }
    });
    (port, asked)
}

/// Through a SOCKS proxy, as Tor is used: the SDK's client signs in and
/// syncs by a name only the proxy knows, and the check before saving one
/// gets an answer the same way.
#[tokio::test(flavor = "multi_thread")]
async fn everything_goes_through_a_socks_proxy() {
    use miscord_core::net::{self, Proxy};
    let hs = homeserver_or_skip!();
    let me = register(&hs, "proxied").await;
    let url = matrix_sdk::reqwest::Url::parse(&hs).unwrap();
    let (port, asked) = socks_server(url.host_str().unwrap().to_owned()).await;
    let proxy = Proxy::parse(&format!("127.0.0.1:{port}")).unwrap();
    let hidden = format!("http://proxied.test:{}", url.port_or_known_default().unwrap());

    net::check(&proxy, &hidden).await.unwrap();
    assert!(net::check(&proxy, "http://proxied.test:1").await.is_err());

    let client = Client::builder().homeserver_url(&hidden).proxy(proxy.url()).build().await.unwrap();
    client.matrix_auth().login_username(localpart(&me), PASSWORD).send().await.unwrap();
    client.sync_once(Default::default()).await.unwrap();
    assert_eq!(client.whoami().await.unwrap().user_id, me.user_id().unwrap());
    let port = url.port_or_known_default().unwrap();
    assert!(asked.lock().unwrap().iter().filter(|a| **a == format!("proxied.test:{port}")).count() >= 2);
}

#[tokio::test(flavor = "multi_thread")]
async fn a_lockdown_stops_joins_and_holds_newcomers_back() {
    use miscord_core::servers::{Access, ChannelKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "keeper").await;
    let newcomer = register(&hs, "raider").await;
    let latecomer = register(&hs, "latecomer").await;
    let owner = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let newcomer = start(&hs, &localpart(&newcomer), &scratch_dir(), true).await;
    let latecomer = start(&hs, &localpart(&latecomer), &scratch_dir(), true).await;

    let server = owner.create_server("Keep", None, Access::Link, false).await.unwrap();
    let lobby = owner.create_channel(&server, None, "lobby", ChannelKind::Text, false).await.unwrap();
    let link = async |owner: &miscord_core::session::Session| {
        for _ in 0..100 {
            if let Some(link) = owner.server_invite_link(&server).await.unwrap() {
                return Some(link);
            }
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
        None
    };
    let open = link(&owner).await.expect("an open server's link");
    newcomer.join_server(&open, &[]).await.unwrap();
    newcomer.join_room(&lobby, &[]).await.unwrap();
    assert_eq!(newcomer.posting(&lobby).await.unwrap().held_until, None);

    // Locked down: no link, nobody new, and those who just came can't post.
    let state = owner.lock_down(&server, None, 60).await.unwrap();
    assert_eq!(state.newcomers_minutes, 60);
    let (shown, can) = owner.server_lockdown(&server).await.unwrap();
    assert!(shown.is_some() && can);
    let mut gone = false;
    for _ in 0..100 {
        if owner.server_invite_link(&server).await.unwrap().is_none() {
            gone = true;
            break;
        }
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
    assert!(gone, "no link while it's locked down");
    assert!(latecomer.join_server(&open, &[]).await.is_err(), "nobody new gets in");
    let mut held = None;
    for _ in 0..100 {
        held = newcomer.posting(&lobby).await.unwrap().held_until;
        if held.is_some() {
            break;
        }
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
    assert_eq!(held, Some(u64::MAX), "held back until it's lifted");
    assert_eq!(owner.posting(&lobby).await.unwrap().held_until, None, "moderators aren't");

    // Lifted: the link and joining come back, and the newcomer may post.
    owner.lift_lockdown(&server).await.unwrap();
    assert!(owner.server_lockdown(&server).await.unwrap().0.is_none());
    let again = link(&owner).await.expect("the link, back");
    latecomer.join_server(&again, &[]).await.unwrap();
    let mut free = false;
    for _ in 0..100 {
        if newcomer.posting(&lobby).await.unwrap().held_until.is_none() {
            free = true;
            break;
        }
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
    assert!(free, "the newcomer may post again");

    // One that runs out is lifted by the first who can and sees it.
    let soon = miscord_core::model::roles::now_ms() + 1500;
    owner.lock_down(&server, Some(soon), 0).await.unwrap();
    tokio::time::sleep(Duration::from_millis(2000)).await;
    assert!(owner.server_lockdown(&server).await.unwrap().0.is_none(), "it ran out");
    assert!(link(&owner).await.is_some(), "and the link came back by itself");
}

/// A join gate and AutoMod set before someone joins reach them: sliding
/// sync brings no state of ours, so a newcomer's Miscord asks for it. A
/// gate changed while they're here reaches them too.
#[tokio::test(flavor = "multi_thread")]
async fn a_join_gate_reaches_those_who_join_after_it() {
    use miscord_core::automod::{AutoMod, Rule, RuleAction, RuleKind};
    use miscord_core::servers::{Access, ChannelKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "gatekeeper").await;
    let newcomer = register(&hs, "gatecomer").await;
    let owner = start(&hs, &localpart(&owner), &scratch_dir(), true).await;

    let server = owner.create_server("Gated", None, Access::Link, false).await.unwrap();
    let lobby = owner.create_channel(&server, None, "lobby", ChannelKind::Text, false).await.unwrap();
    let rules = AutoMod {
        rules: vec![Rule {
            kind: RuleKind::Words,
            words: vec!["heck".into()],
            action: RuleAction::Block,
            enabled: true,
            ..Rule::default()
        }],
        ..AutoMod::default()
    };
    owner.set_server_automod(&server, rules).await.unwrap();
    owner.set_join_gate(&server, Some(("Be nice.".into(), 0))).await.unwrap();
    let (_, gate) = owner.server_automod(&server).await.unwrap();
    assert_eq!(gate.map(|g| g.version), Some(1), "the owner sees their own gate at once");

    let mut link = None;
    for _ in 0..100 {
        link = owner.server_invite_link(&server).await.unwrap();
        if link.is_some() {
            break;
        }
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
    let newcomer = start(&hs, &localpart(&newcomer), &scratch_dir(), true).await;
    newcomer.join_server(&link.expect("a link"), &[]).await.unwrap();
    newcomer.join_room(&lobby, &[]).await.unwrap();

    let gate = newcomer.posting(&lobby).await.unwrap().join_gate.expect("the gate, set before they joined");
    assert_eq!((gate.rules.as_str(), gate.agreed), ("Be nice.", false));
    let (automod, _) = newcomer.server_automod(&server).await.unwrap();
    assert_eq!(automod.rules.len(), 1, "AutoMod's rules, set before they joined");

    newcomer.agree_to_rules(&server).await.unwrap();
    assert!(newcomer.posting(&lobby).await.unwrap().join_gate.unwrap().agreed);

    // New rules while they're here: asked to agree again.
    owner.set_join_gate(&server, Some(("Be kind.".into(), 0))).await.unwrap();
    let mut seen = None;
    for _ in 0..100 {
        seen = newcomer.posting(&lobby).await.unwrap().join_gate;
        if seen.as_ref().is_some_and(|g| g.rules == "Be kind.") {
            break;
        }
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
    let seen = seen.expect("still gated");
    assert_eq!((seen.rules.as_str(), seen.agreed), ("Be kind.", false), "the new rules, not agreed yet");

    // Taken away: no gate.
    owner.set_join_gate(&server, None).await.unwrap();
    let mut gone = false;
    for _ in 0..100 {
        if newcomer.posting(&lobby).await.unwrap().join_gate.is_none() {
            gone = true;
            break;
        }
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
    assert!(gone, "no gate once it's taken away");
}

/// A place shared from Element arrives as a location, not as its text:
/// the name it was given, whose it is and where.
#[tokio::test(flavor = "multi_thread")]
async fn a_shared_place_arrives_as_a_location() {
    use miscord_core::timeline::{EntryContent, TimelineEntry, TimelineKind};
    let hs = homeserver_or_skip!();
    let alice = register(&hs, "placer").await;
    let bob = register(&hs, "finder").await;
    let room = create_room(&alice, "places", false, &[bob.user_id().unwrap().to_owned()]).await;
    bob.join_room_by_id(&room).await.unwrap();
    alice.sync_once(Default::default()).await.unwrap();
    let content = serde_json::json!({
        "msgtype": "m.location",
        "body": "Location geo:51.5,-0.12;u=20 at 2026-12-14T10:00:00.000Z",
        "geo_uri": "geo:51.5,-0.12;u=20",
        "org.matrix.msc3488.location": {"uri": "geo:51.5,-0.12;u=20", "description": "Big Ben"},
        "org.matrix.msc3488.asset": {"type": "m.pin"},
    });
    alice.get_room(&room).unwrap().send_raw("m.room.message", content).await.unwrap();

    let finding = start(&hs, &localpart(&bob), &scratch_dir(), true).await;
    let mut timeline = None;
    for _ in 0..100 {
        if let Ok(t) = finding.timeline(room.as_str(), TimelineKind::Standalone, None).await {
            timeline = Some(t);
            break;
        }
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
    let timeline = timeline.expect("the room, synced");
    let place = |entries: &[TimelineEntry]| {
        entries.iter().find_map(|e| match e {
            TimelineEntry::Event(ev) => match &ev.content {
                EntryContent::Location(place) => Some(place.clone()),
                _ => None,
            },
            _ => None,
        })
    };
    wait_for_entries(&timeline, "the place", |e| place(e).is_some()).await;
    let place = place(&timeline.subscribe().await.0).unwrap();
    assert_eq!((place.latitude, place.longitude, place.uncertainty_m), (Some(51.5), Some(-0.12), Some(20.0)));
    assert_eq!(place.description.as_deref(), Some("Big Ben"));
    assert!(!place.own && place.live_until.is_none());
}

/// Who may invite us: with nobody, the homeserver turns invites away
/// (MSC4380); with people chosen, those it lets through anyway (its
/// MSC4155 lists aren't on here) are kept with the message requests.
#[tokio::test(flavor = "multi_thread")]
async fn invites_go_only_where_allowed() {
    use miscord_core::invite_rules::InviteMode;
    let hs = homeserver_or_skip!();
    let me = register(&hs, "picky").await;
    let friend = register(&hs, "chosenone").await;
    let stranger = register(&hs, "pushy").await;
    let me_id = me.user_id().unwrap().to_owned();
    let picky = start(&hs, &localpart(&me), &scratch_dir(), true).await;

    picky.set_invite_rules(InviteMode::Nobody, vec![], vec![]).await.unwrap();
    let (mode, _, _) = picky.invite_rules().await;
    assert_eq!(mode, InviteMode::Nobody);
    let room = create_room(&stranger, "spam", false, &[]).await;
    let refused = stranger.get_room(&room).unwrap().invite_user_by_id(&me_id).await;
    let refused = refused.expect_err("the homeserver turns it away");
    assert!(format!("{refused:?}").contains("InviteBlocked"), "{refused:?}");

    let friend_id = friend.user_id().unwrap().to_string();
    picky.set_invite_rules(InviteMode::Chosen, vec![friend_id.clone()], vec![]).await.unwrap();
    assert_eq!(picky.invite_rules().await, (InviteMode::Chosen, vec![friend_id], vec![]));
    stranger.get_room(&room).unwrap().invite_user_by_id(&me_id).await.unwrap();
    let welcome = create_room(&friend, "welcome", false, &[]).await;
    friend.get_room(&welcome).unwrap().invite_user_by_id(&me_id).await.unwrap();
    wait_for(&picky, "both invites", |list| list.invites.len() == 2).await;
    let list = picky.servers().borrow().clone();
    let of = |id: &matrix_sdk::ruma::OwnedRoomId| list.invites.iter().find(|i| i.room_id == id.as_str()).unwrap();
    assert!(of(&room).filtered && of(&room).request, "the stranger's is held back");
    assert!(!of(&welcome).filtered, "the friend's comes through");

    picky.set_invite_rules(InviteMode::Anyone, vec![], vec![]).await.unwrap();
    assert_eq!(picky.invite_rules().await.0, InviteMode::Anyone);
}

/// Someone's identity changing is said in rooms with them until it's
/// acknowledged, which trusts the new one.
#[tokio::test(flavor = "multi_thread")]
async fn a_changed_identity_is_said_until_acknowledged() {
    use matrix_sdk::ruma::api::client::uiaa::{MatrixUserIdentifier, Password, UserIdentifier};
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::identity_warnings::IdentityChange;
    let hs = homeserver_or_skip!();
    let them = register(&hs, "changeling").await;
    let me = register(&hs, "watcher").await;
    let name = localpart(&them);
    let auth = || {
        Some(AuthData::Password(Password::new(
            UserIdentifier::Matrix(MatrixUserIdentifier::new(name.clone())),
            PASSWORD.to_owned(),
        )))
    };
    them.encryption().bootstrap_cross_signing(auth()).await.unwrap();
    let room = create_room(&them, "secrets", false, &[me.user_id().unwrap().to_owned()]).await;
    them.get_room(&room).unwrap().send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    me.join_room_by_id(&room).await.unwrap();

    let watching = start(&hs, &localpart(&me), &scratch_dir(), true).await;
    let mut warnings = None;
    for _ in 0..100 {
        if let Ok(w) = watching.identity_warnings(room.as_str()).await {
            warnings = Some(w);
            break;
        }
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
    let mut warnings = warnings.expect("the room, synced");
    // Their first identity is taken as it is: nothing to say.
    tokio::time::sleep(Duration::from_secs(2)).await;
    assert!(warnings.borrow().is_empty());

    // A new session of theirs makes a new identity.
    let again = Client::builder().homeserver_url(&hs).build().await.unwrap();
    again.matrix_auth().login_username(&name, PASSWORD).send().await.unwrap();
    again.encryption().bootstrap_cross_signing(auth()).await.unwrap();

    let them_id = them.user_id().unwrap().to_string();
    tokio::time::timeout(WAIT, warnings.wait_for(|w| w.iter().any(|w| w.user_id == them_id)))
        .await
        .expect("told of the change")
        .unwrap();
    assert_eq!(warnings.borrow()[0].change, IdentityChange::Changed);

    watching.acknowledge_identity(&them_id).await.unwrap();
    tokio::time::timeout(WAIT, warnings.wait_for(|w| w.is_empty())).await.expect("gone once acknowledged").unwrap();
}

/// A dehydrated device keeps keys arriving while every session of ours is
/// off: a message sent then opens on a new sign-in once the recovery key
/// is entered, though no session of ours was there to back its key up.
#[tokio::test(flavor = "multi_thread")]
async fn messages_sent_while_away_open_on_a_new_sign_in() {
    use futures_util::StreamExt;
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::session::{Recovery, Security};
    use miscord_core::timeline::{EntryContent, TimelineEntry, TimelineKind};

    let hs = homeserver_or_skip!();
    let me = register(&hs, "dryer").await;
    let friend = register(&hs, "sender").await;
    let name = localpart(&me);
    let until = |session: Arc<Session>, f: fn(&Security) -> bool, what: &'static str| async move {
        tokio::time::timeout(WAIT, async {
            let mut security = Box::pin(session.security());
            while let Some(s) = security.next().await {
                if f(&s) {
                    return;
                }
            }
        })
        .await
        .unwrap_or_else(|_| panic!("{what}"));
    };

    let first = start(&hs, &name, &trusting_dir(), false).await;
    until(first.clone(), |s| s.verified && s.recovery == Recovery::Disabled, "no backup yet").await;
    let key = first.enable_recovery(None).await.unwrap();

    // The dehydrated device goes up in the background.
    let http = matrix_sdk::reqwest::Client::new();
    let token = me.access_token().unwrap();
    let mut up = false;
    for _ in 0..100 {
        let answer = http
            .get(format!("{hs}/_matrix/client/unstable/org.matrix.msc3814.v1/dehydrated_device"))
            .bearer_auth(&token)
            .send()
            .await
            .unwrap();
        if answer.status().is_success() {
            up = true;
            break;
        }
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
    assert!(up, "a dehydrated device on the homeserver");

    // Every session of ours off, then a message.
    let first_device = first.device_id().unwrap();
    first.logout().await.unwrap();
    drop(first);
    let room = create_room(&friend, "while away", false, &[me.user_id().unwrap().to_owned()]).await;
    let room_handle = friend.get_room(&room).unwrap();
    room_handle.send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    me.join_room_by_id(&room).await.unwrap();
    friend.sync_once(Default::default()).await.unwrap();
    friend.get_room(&room).unwrap().send(RoomMessageEventContent::text_plain("sent while you slept")).await.unwrap();

    let second = start(&hs, &name, &trusting_dir(), false).await;
    assert_ne!(second.device_id().unwrap(), first_device);
    until(second.clone(), |s| s.recovery == Recovery::Incomplete, "a new session, locked out").await;
    second.recover(&key).await.unwrap();
    let mut timeline = None;
    for _ in 0..100 {
        if let Ok(t) = second.timeline(room.as_str(), TimelineKind::Standalone, None).await {
            timeline = Some(t);
            break;
        }
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
    let timeline = timeline.expect("the room");
    wait_for_entries(&timeline, "the message, opened", |entries| {
        entries.iter().any(|e| {
            matches!(e, TimelineEntry::Event(ev) if matches!(&ev.content, EntryContent::Text { body, .. } if body == "sent while you slept"))
        })
    })
    .await;
}

/// Read on the laptop, read on the phone: once sync brings the laptop's
/// receipt, the phone counts the room read, so its notification can go.
#[tokio::test(flavor = "multi_thread")]
async fn a_room_read_elsewhere_counts_as_read() {
    let hs = homeserver_or_skip!();
    let me = register(&hs, "twodevices").await;
    let friend = register(&hs, "chatty").await;
    let room = create_room(&friend, "chat", false, &[me.user_id().unwrap().to_owned()]).await;
    me.join_room_by_id(&room).await.unwrap();
    let phone = start(&hs, &localpart(&me), &scratch_dir(), true).await;
    let laptop = start(&hs, &localpart(&me), &scratch_dir(), true).await;
    friend.sync_once(Default::default()).await.unwrap();
    friend.get_room(&room).unwrap().send(RoomMessageEventContent::text_plain("are you there?")).await.unwrap();

    let rooms = vec![room.to_string()];
    let until = async |session: &Session, read: bool, what: &str| {
        let deadline = tokio::time::Instant::now() + WAIT;
        while session.read_now(&rooms).is_empty() == read {
            assert!(tokio::time::Instant::now() < deadline, "timed out waiting for {what}");
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    };
    until(&phone, false, "the phone to see it unread").await;
    until(&laptop, false, "the laptop to see it unread").await;
    laptop.mark_read(room.as_str()).await.unwrap();
    until(&phone, true, "the phone to count it read").await;
}

/// A bot's buttons (MSC4139) come with its message; pressing one answers
/// in the message's thread, naming the prompt, which the bot reads.
#[tokio::test(flavor = "multi_thread")]
async fn a_bots_button_is_pressed_and_the_bot_hears_which() {
    use matrix_sdk::room::MessagesOptions;
    use miscord_core::prompts::Answer;
    use miscord_core::timeline::{EntryContent, TimelineEntry, TimelineKind};

    let hs = homeserver_or_skip!();
    let bot = register(&hs, "dicebot").await;
    let me = register(&hs, "roller").await;
    let room_id = create_room(&bot, "dice", false, &[me.user_id().unwrap().to_owned()]).await;
    me.join_room_by_id(&room_id).await.unwrap();
    let session = start(&hs, &localpart(&me), &scratch_dir(), false).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;

    let content = serde_json::json!({
        "msgtype": "m.notice",
        "body": "Say !roll 1d6",
        "org.matrix.msc4139.prompts": {
            "intro": { "type": "m.message", "content": { "m.text": [{ "body": "What shall we roll?" }] } },
            "prompts": [
                { "type": "preset", "id": "1d6", "label": { "m.text": [{ "body": "One die" }] } },
                { "type": "preset", "id": "2d6", "label": { "m.text": [{ "body": "Two dice" }] } }
            ]
        }
    });
    bot.sync_once(Default::default()).await.unwrap();
    let asked = bot.get_room(&room_id).unwrap().send_raw("m.room.message", content).await.unwrap().response.event_id;

    let timeline = session.timeline(room_id.as_str(), TimelineKind::Standalone, None).await.unwrap();
    let item = tokio::time::timeout(WAIT, async {
        loop {
            let (entries, _) = timeline.subscribe().await;
            for entry in entries {
                if let TimelineEntry::Event(e) = entry
                    && let Some(prompts) = &e.prompts
                {
                    assert_eq!(prompts.intro.as_deref(), Some("What shall we roll?"));
                    assert!(prompts.can_answer);
                    assert!(matches!(&e.content, EntryContent::Text { body, .. } if body == "Say !roll 1d6"));
                    return e.id.clone();
                }
            }
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("the bot's message, with its buttons");

    assert!(timeline.answer_prompt(&item, "3d6", Answer::Pressed).await.is_err(), "not one of its prompts");
    timeline.answer_prompt(&item, "2d6", Answer::Pressed).await.unwrap();

    let answer = tokio::time::timeout(WAIT, async {
        loop {
            bot.sync_once(Default::default()).await.unwrap();
            let page = bot.get_room(&room_id).unwrap().messages(MessagesOptions::backward()).await.unwrap();
            for event in page.chunk {
                let json: serde_json::Value = event.raw().deserialize_as().unwrap();
                if miscord_core::prompts::answered(&json["content"]).is_some() {
                    return json;
                }
            }
        }
    })
    .await
    .expect("the bot hears the answer");
    assert_eq!(answer["sender"], me.user_id().unwrap().as_str());
    assert_eq!(answer["content"]["body"], "Two dice");
    assert_eq!(answer["content"]["org.matrix.msc4139.used_prompt"]["id"], "2d6");
    assert_eq!(answer["content"]["m.relates_to"]["rel_type"], "m.thread");
    assert_eq!(answer["content"]["m.relates_to"]["event_id"], asked.as_str());
}

/// MSC4604's buttons: as last edited, pressing one sends the bot its
/// command, with the arguments asked for, as the hidden event it asks for.
#[tokio::test(flavor = "multi_thread")]
async fn a_bots_command_button_sends_the_command_as_last_edited() {
    use matrix_sdk::room::MessagesOptions;
    use miscord_core::prompts::Answer;
    use miscord_core::timeline::{TimelineEntry, TimelineKind};

    let hs = homeserver_or_skip!();
    let bot = register(&hs, "buttonbot").await;
    let me = register(&hs, "presser").await;
    let room_id = create_room(&bot, "buttons", false, &[me.user_id().unwrap().to_owned()]).await;
    me.join_room_by_id(&room_id).await.unwrap();
    let session = start(&hs, &localpart(&me), &scratch_dir(), false).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;

    bot.sync_once(Default::default()).await.unwrap();
    let room = bot.get_room(&room_id).unwrap();
    let first = serde_json::json!({
        "msgtype": "m.text",
        "body": "Your dice: 4",
        "com.beeper.msc4604.buttons": [
            { "id": "again", "label": "Roll again", "action": { "type": "command", "command": "roll" } }
        ]
    });
    let asked = room.send_raw("m.room.message", first).await.unwrap().response.event_id;
    let new_content = serde_json::json!({
        "msgtype": "m.text",
        "body": "Your dice: 4",
        "com.beeper.msc4604.buttons": [
            { "id": "more", "label": "More dice", "action": { "type": "command", "command": "roll",
              "hide_invocation": true, "parameters": [
                { "key": "count", "schema": { "schema_type": "primitive", "type": "integer" } }
            ]}}
        ]
    });
    let mut edit = new_content.clone();
    edit["body"] = serde_json::json!("* Your dice: 4");
    edit["m.new_content"] = new_content;
    edit["m.relates_to"] = serde_json::json!({ "rel_type": "m.replace", "event_id": asked });
    room.send_raw("m.room.message", edit).await.unwrap();

    let timeline = session.timeline(room_id.as_str(), TimelineKind::Standalone, None).await.unwrap();
    let item = tokio::time::timeout(WAIT, async {
        loop {
            let (entries, _) = timeline.subscribe().await;
            for entry in entries {
                if let TimelineEntry::Event(e) = entry
                    && let Some(prompts) = &e.prompts
                    && prompts.prompts.iter().any(|p| p.id == "more")
                {
                    assert!(prompts.buttons);
                    return e.id.clone();
                }
            }
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("the bot's message, with its buttons as edited");

    assert!(timeline.answer_prompt(&item, "again", Answer::Pressed).await.is_err(), "gone with the edit");
    let count = |n: &str| Answer::Filled(vec![("count".into(), n.into())]);
    assert!(timeline.answer_prompt(&item, "more", count("lots")).await.is_err(), "not a number");
    timeline.answer_prompt(&item, "more", count("3")).await.unwrap();

    let pressed = tokio::time::timeout(WAIT, async {
        loop {
            bot.sync_once(Default::default()).await.unwrap();
            let page = bot.get_room(&room_id).unwrap().messages(MessagesOptions::backward()).await.unwrap();
            for event in page.chunk {
                let json: serde_json::Value = event.raw().deserialize_as().unwrap();
                if json["type"] == "org.matrix.msc4391.command_invocation" {
                    return json;
                }
            }
        }
    })
    .await
    .expect("the bot hears the command");
    let content = &pressed["content"];
    assert_eq!(pressed["sender"], me.user_id().unwrap().as_str());
    assert_eq!(content["org.matrix.msc4391.command"]["command"], "roll");
    assert_eq!(content["org.matrix.msc4391.command"]["arguments"]["count"], 3);
    assert_eq!(content["com.beeper.msc4604.button_press"]["button_id"], "more");
    assert_eq!(content["com.beeper.msc4604.button_press"]["event_id"], asked.as_str());
    assert_eq!(content["m.mentions"]["user_ids"][0], bot.user_id().unwrap().as_str());
}

/// The box's Workflows bot runs a server's workflows as they're kept: a
/// welcome when someone joins, and a form whose answers go to another
/// channel, answered as a bot's prompt is.
#[tokio::test(flavor = "multi_thread")]
async fn workflows_welcome_newcomers_and_pass_on_a_forms_answers() {
    use matrix_sdk::room::MessagesOptions;
    use miscord_core::prompts::Answer;
    use miscord_core::timeline::{TimelineEntry, TimelineKind};
    use miscord_core::workflows::{Every, FormField, Then, When, Workflow};

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "wfowner").await;
    let newcomer = register(&hs, "wfnew").await;
    let newcomer_id = newcomer.user_id().unwrap().to_owned();
    let bot: OwnedUserId = "@workflows:localhost".try_into().unwrap();
    let space = create_room(&owner, "Workflow Server", true, &[newcomer_id.clone(), bot.clone()]).await;
    let lobby = create_room(&owner, "lobby", false, &[newcomer_id.clone(), bot.clone()]).await;
    let mods = create_room(&owner, "mods", false, std::slice::from_ref(&bot)).await;

    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    wait_for(&session, "the server's rooms", |list| {
        [&space, &lobby, &mods].iter().all(|r| list.orphans.iter().any(|o| o.room_id == r.as_str()))
            || list.servers.iter().any(|s| s.space_id == space.as_str())
    })
    .await;
    let welcome = Workflow {
        id: "w1".into(),
        name: "Welcome".into(),
        enabled: true,
        when: When::Join,
        then: Then::Post { room: lobby.to_string(), text: "Welcome, {user}!".into() },
    };
    let form = Workflow {
        id: "w2".into(),
        name: "Applications".into(),
        enabled: true,
        when: When::Form {
            room: lobby.to_string(),
            text: "Want to help?".into(),
            button: "Apply".into(),
            title: "Your application".into(),
            fields: vec![FormField { id: "why".into(), label: "Why".into(), style: "short".into(), required: true }],
        },
        then: Then::Post { room: mods.to_string(), text: "{user} applied:\n{answers}".into() },
    };
    let later = Workflow {
        id: "w3".into(),
        name: "Weekly".into(),
        enabled: true,
        when: When::Schedule { every: Every::Week, weekday: 0, time: "09:00".into(), tz: "Europe/Berlin".into() },
        then: Then::Post { room: lobby.to_string(), text: "Weekly".into() },
    };
    session.set_server_workflows(space.as_str(), vec![welcome, form, later]).await.unwrap();
    assert_eq!(session.server_workflows(space.as_str()).await.unwrap().len(), 3);

    // Messages in a room from the bot, as the owner reads them.
    let from_bot = |room: OwnedRoomId| {
        let owner = owner.clone();
        async move {
            owner.sync_once(Default::default()).await.unwrap();
            let page = owner.get_room(&room).unwrap().messages(MessagesOptions::backward()).await.unwrap();
            page.chunk
                .into_iter()
                .filter_map(|e| e.raw().deserialize_as::<serde_json::Value>().ok())
                .filter(|j| j["sender"] == "@workflows:localhost" && j["type"] == "m.room.message")
                .map(|j| j["content"].clone())
                .collect::<Vec<_>>()
        }
    };

    // The form's posted in the lobby.
    tokio::time::timeout(WAIT, async {
        while !from_bot(lobby.clone()).await.iter().any(|c| c["org.matrix.msc4139.prompts"].is_object()) {
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    })
    .await
    .expect("the form, posted");

    // Someone joins: welcomed.
    newcomer.join_room_by_id(&space).await.unwrap();
    newcomer.join_room_by_id(&lobby).await.unwrap();
    let welcomed = tokio::time::timeout(WAIT, async {
        loop {
            if let Some(c) = from_bot(lobby.clone()).await.into_iter().find(|c| c["body"].as_str().is_some_and(|b| b.starts_with("Welcome"))) {
                return c;
            }
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    })
    .await
    .expect("a welcome");
    assert_eq!(welcomed["body"], format!("Welcome, {newcomer_id}!"));
    assert_eq!(welcomed["m.mentions"]["user_ids"][0], newcomer_id.as_str());

    // They answer the form; the moderators see it.
    let theirs = start(&hs, &localpart(&newcomer), &scratch_dir(), false).await;
    wait_for(&theirs, "the lobby", |list| {
        list.orphans.iter().any(|o| o.room_id == lobby.as_str())
            || list.servers.iter().any(|s| s.all_channels().any(|c| c.room_id == lobby.as_str() && c.joined))
    })
    .await;
    let timeline = theirs.timeline(lobby.as_str(), TimelineKind::Standalone, None).await.unwrap();
    let item = tokio::time::timeout(WAIT, async {
        loop {
            let (entries, _) = timeline.subscribe().await;
            if let Some(id) = entries.into_iter().find_map(|e| match e {
                TimelineEntry::Event(e) if e.prompts.is_some() => Some(e.id.clone()),
                _ => None,
            }) {
                return id;
            }
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    })
    .await
    .expect("the form, seen by the newcomer");
    timeline
        .answer_prompt(&item, "workflow:w2", Answer::Filled(vec![("why".into(), "I like it here".into())]))
        .await
        .unwrap();
    let passed_on = tokio::time::timeout(WAIT, async {
        loop {
            if let Some(c) = from_bot(mods.clone()).await.into_iter().next() {
                return c;
            }
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    })
    .await
    .expect("the answer, in the moderators' channel");
    assert_eq!(passed_on["body"], format!("{newcomer_id} applied:\nWhy: I like it here"));
    // The weekly one waits for Monday.
    assert!(!from_bot(lobby.clone()).await.iter().any(|c| c["body"] == "Weekly"));
}

/// A draft left on one device is sealed in account data: the server has
/// only ciphertext, and our device reads it back; an older one doesn't
/// write over it, and a sent one is gone.
#[tokio::test(flavor = "multi_thread")]
async fn a_draft_follows_us_sealed() {
    use miscord_core::carry_on::{Draft, EVENT_TYPE};

    let hs = homeserver_or_skip!();
    let me = register(&hs, "drafter").await;
    let a = start(&hs, &localpart(&me), &scratch_dir(), false).await;
    let now = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap().as_millis() as u64;
    let draft = |text: &str, ts| Draft { text: text.into(), mentions: vec![], ts };
    a.sync_draft("!room:x", draft("a secret plan", now)).await.unwrap();

    let raw = tokio::time::timeout(WAIT, async {
        loop {
            if let Ok(Some(raw)) = a
                .client()
                .account()
                .fetch_account_data(matrix_sdk::ruma::events::GlobalAccountDataEventType::from(EVENT_TYPE))
                .await
            {
                return raw.json().get().to_owned();
            }
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("the drafts reach the server");
    assert!(!raw.contains("secret plan"), "sealed: {raw}");

    // Read back once it's synced.
    tokio::time::timeout(WAIT, async {
        while a.synced_draft("!room:x").await.map(|d| d.text) != Some("a secret plan".into()) {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("our device reads it");

    a.sync_draft("!room:x", draft("older", now - 1)).await.unwrap();
    a.sync_draft("!room:x", draft("", now + 1)).await.unwrap();
    tokio::time::timeout(WAIT, async {
        while a.synced_draft("!room:x").await.map(|d| d.text) != Some(String::new()) {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("sent, it's gone, and the older one never came back");
}

/// Signing in to WhatsApp through the test homeserver's bridge: offered in
/// the well-known, it knows us by our own access token, and starting with
/// the QR code gives a code to scan, which is then given up.
#[tokio::test(flavor = "multi_thread")]
async fn whatsapp_sign_in_starts_with_a_code_to_scan() {
    use miscord_core::chat_bridges::Ask;

    let hs = homeserver_or_skip!();
    let me = register(&hs, "bridged").await;
    let a = start(&hs, &localpart(&me), &scratch_dir(), false).await;
    let offered = a.chat_bridges().await;
    assert!(offered.iter().any(|b| b.id == "whatsapp"), "offered: {offered:?}");

    let bridge = a.chat_bridge("whatsapp").await.unwrap();
    assert_eq!(bridge.name, "WhatsApp");
    assert!(bridge.logins.is_empty());
    let qr = bridge.flows.iter().find(|f| f.id == "qr").expect("a QR code sign-in");

    let step = a.start_bridge_login("whatsapp", &qr.id, None).await.unwrap();
    match &step.ask {
        Ask::Show { kind, data, .. } => {
            assert_eq!(kind, "qr");
            assert!(!data.is_empty(), "a code to scan");
        }
        other => panic!("not a code to scan: {other:?}"),
    }
    a.cancel_bridge_login("whatsapp", &step.process).await.unwrap();

    // An app the server doesn't bridge.
    assert!(a.chat_bridge("signal").await.is_err(), "not offered");
}

/// A channel's background for everyone is a state event, which can't hold
/// a fraction: the homeserver takes it toned, and it reads back as it was.
#[tokio::test(flavor = "multi_thread")]
async fn a_background_for_everyone_is_taken_toned() {
    use miscord_core::backgrounds::{self, Background};
    let hs = homeserver_or_skip!();
    let me = register(&hs, "painter").await;
    let id = create_room(&me, "Main", false, &[]).await;
    me.sync_once(Default::default()).await.unwrap();
    let room = me.get_room(&id).unwrap();
    let background = Background {
        url: "mxc://example.org/picture".into(),
        tone: serde_json::json!({ "brightness": -0.3, "blur": 0.125, "vignette": 0 }),
    };
    backgrounds::set(&room, true, Some(background.clone())).await.unwrap();
    backgrounds::set(&room, false, Some(background.clone())).await.unwrap();
    me.sync_once(Default::default()).await.unwrap();
    let (own, server) = backgrounds::of(&room).await;
    let server = server.expect("the server's background");
    assert_eq!(server.url, background.url);
    assert_eq!(server.tone["brightness"], -0.3);
    assert_eq!(server.tone["blur"], 0.125);
    assert_eq!(server.tone["vignette"], 0.0);
    assert_eq!(own.expect("our own").tone, background.tone);
}

/// What's sealed in our account data can be read from what sync brought,
/// so a loop that reads it again and again doesn't ask the homeserver each
/// time: nothing before it's there, and what was sealed once sync has it.
#[tokio::test(flavor = "multi_thread")]
async fn sealed_settings_are_read_from_sync() {
    use miscord_core::user_tags::{Private, TagKeys};
    let hs = homeserver_or_skip!();
    let me = register(&hs, "scrobbler").await;
    let (session, _) = Session::login(&scratch_dir(), &hs, &localpart(&me), PASSWORD, None).await.unwrap();
    let client = session.client();
    let keys = TagKeys::default();
    client.sync_once(Default::default()).await.unwrap();
    assert!(matches!(keys.open_json_synced(client, "com.miscord.test.sealed").await, Private::Nothing));

    let value = serde_json::json!({ "show_heard": true });
    keys.seal_json(client, "com.miscord.test.sealed", &value).await.unwrap();
    client.sync_once(Default::default()).await.unwrap();
    match keys.open_json_synced(client, "com.miscord.test.sealed").await {
        Private::Open(found) => assert_eq!(found, value),
        other => panic!("not opened: {other:?}"),
    }
}

/// A voice channel's call quality is in its state, as whole numbers, kept
/// beside its other settings, and a call there sends at it under its
/// server's ceiling.
#[tokio::test(flavor = "multi_thread")]
async fn a_voice_channels_quality_is_under_its_servers_ceiling() {
    use miscord_core::call_quality::{self, Quality};
    let hs = homeserver_or_skip!();
    let me = register(&hs, "streamer").await;
    let server = create_room(&me, "Games", true, &[]).await;
    let channel = create_room(&me, "Lounge", false, &[]).await;
    add_child(&me, &server, &channel).await;
    me.sync_once(Default::default()).await.unwrap();
    let (server, channel) = (me.get_room(&server).unwrap(), me.get_room(&channel).unwrap());
    miscord_core::servers::set_slow_mode(&channel, 30).await.unwrap();

    assert_eq!(call_quality::for_call(&channel).await, Quality::default(), "nothing set");
    call_quality::set_channel(&channel, Quality { voice_kbps: 128, stream_kbps: 15_000 }).await.unwrap();
    call_quality::set_ceiling(&server, Quality { voice_kbps: 96, stream_kbps: 0 }).await.unwrap();
    me.sync_once(Default::default()).await.unwrap();
    assert_eq!(call_quality::channel(&channel).await, Quality { voice_kbps: 128, stream_kbps: 15_000 });
    assert_eq!(miscord_core::servers::slow_mode(&channel).await, 30, "the rest of its settings kept");
    assert_eq!(call_quality::for_call(&channel).await, Quality { voice_kbps: 96, stream_kbps: 15_000 });
    assert!(call_quality::set_channel(&channel, Quality { voice_kbps: 9_000, stream_kbps: 0 }).await.is_err());
}

/// A screen's sound arrives in stereo: a tone on the left only stays on
/// the left, rather than being folded into mono for both ears.
#[tokio::test(flavor = "multi_thread")]
async fn a_screens_sound_arrives_in_stereo() {
    use futures_util::StreamExt;
    use livekit::prelude::{RemoteTrack, RoomEvent};
    use livekit::webrtc::audio_stream::native::NativeAudioStream;
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::calls::{self, Call};

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "streamer").await;
    let bob = register(&hs, "watcher").await;
    let room_id = create_room(&alice, "voice", false, &[bob.user_id().unwrap().to_owned()]).await;
    bob.join_room_by_id(&room_id).await.unwrap();
    let alices = alice.get_room(&room_id).unwrap();
    alices.send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
        use matrix_sdk::ruma::events::StateEventType;
        let request = Request::new(room_id.clone(), StateEventType::RoomPowerLevels, String::new());
        let current = alice.send(request).await.unwrap();
        let mut levels: serde_json::Value = serde_json::from_str(current.event_or_content.get()).unwrap();
        levels["events"][calls::MEMBER_EVENT] = 0.into();
        alices.send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    }
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    for s in [&a, &b] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    }
    let room = |s: &Session| s.client().get_room(&room_id).unwrap();
    tokio::time::timeout(WAIT, async {
        while !room(&a).latest_encryption_state().await.unwrap().is_encrypted()
            || !room(&b).latest_encryption_state().await.unwrap().is_encrypted()
        {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("both see the room encrypted");
    let call_a = Call::join(&room(&a)).await.unwrap();
    let call_b = Call::join(&room(&b)).await.unwrap();
    tokio::time::timeout(WAIT, async {
        while call_b.participants().is_empty() || call_a.participants().is_empty() {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("each sees the other's participant");

    // Alice shares a sound: 440 Hz on the left, nothing on the right.
    let (frames, received) = tokio::sync::mpsc::unbounded_channel();
    let feeding = tokio::spawn(async move {
        let mut phase = 0f32;
        let mut tick = tokio::time::interval(Duration::from_millis(10));
        loop {
            tick.tick().await;
            let mut frame = [0i16; miscord_core::audio::FRAME * 2];
            for pair in frame.chunks_mut(2) {
                phase += 440.0 * std::f32::consts::TAU / 48_000.0;
                pair[0] = (phase.sin() * 12_000.0) as i16;
            }
            if frames.send(frame).is_err() {
                break;
            }
        }
    });
    call_a.share_sound(received, Box::new(())).await.unwrap();

    // Bob hears it on the left, and the right stays quiet.
    let mut events = call_b.events();
    let (left, right) = tokio::time::timeout(Duration::from_secs(30), async {
        let track = loop {
            if let Ok(RoomEvent::TrackSubscribed { track: RemoteTrack::Audio(track), .. }) = events.recv().await {
                break track;
            }
        };
        let mut stream = NativeAudioStream::new(track.rtc_track(), 48_000, 2);
        let mut loud = 0;
        while let Some(frame) = stream.next().await {
            assert_eq!(frame.num_channels, 2);
            let peak = |channel: usize| frame.data.iter().skip(channel).step_by(2).map(|s| s.unsigned_abs()).max().unwrap_or(0);
            let (left, right) = (peak(0), peak(1));
            if left > 4_000 {
                loud += 1;
                // Past the first few, as the decoder settles.
                if loud > 50 {
                    return (left, right);
                }
            }
        }
        (0, 0)
    })
    .await
    .expect("bob heard alice's sound in time");
    assert!(left > 4_000, "the left is loud: {left}");
    assert!(right < left / 10, "the right is quiet: left {left}, right {right}");
    feeding.abort();
    call_a.leave().await.unwrap();
    call_b.leave().await.unwrap();
}

/// A voice channel's status: set by whoever may be in its call, once an
/// old channel's opened (as joining opens it to calls), seen by the others
/// as sync brings it, and cleared as the next call starts after everyone
/// left.
#[tokio::test(flavor = "multi_thread")]
async fn a_voice_channels_status_is_set_by_those_in_it_and_cleared_for_the_next_call() {
    use miscord_core::calls::Call;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "statusowner").await;
    let guest = register(&hs, "statusguest").await;
    let mut request = CreateRoom::new();
    request.name = Some("Vox".to_owned());
    request.invite = vec![guest.user_id().unwrap().to_owned()];
    let mut content = CreationContent::new();
    content.room_type = Some(RoomType::from("org.matrix.msc3417.call"));
    request.creation_content = Some(Raw::new(&content).unwrap());
    let vox = owner.create_room(request).await.unwrap().room_id().to_owned();
    guest.join_room_by_id(&vox).await.unwrap();

    let a = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&guest), &scratch_dir(), false).await;
    for s in [&a, &b] {
        wait_for(s, "the channel", |list| list.orphans.iter().any(|r| r.room_id == vox.as_str())).await;
    }
    let refused = b.set_voice_status(vox.as_str(), Some("ranked grind")).await.expect_err("not theirs to set yet");
    assert!(refused.to_string().contains("permission"), "{refused}");

    let call = Call::join(&a.client().get_room(&vox).unwrap()).await.unwrap();
    tokio::time::timeout(WAIT, async {
        while b.set_voice_status(vox.as_str(), Some("  ranked\ngrind ")).await.is_err() {
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    })
    .await
    .expect("the owner joining let everyone set it");
    let mut statuses = a.voice_statuses();
    tokio::time::timeout(WAIT, statuses.wait_for(|s| s.get(vox.as_str()).map(String::as_str) == Some("ranked grind")))
        .await
        .expect("the owner sees it, in one line")
        .unwrap();

    // Everyone gone, the next call starts without it.
    call.leave().await.unwrap();
    let mut calls = b.calls();
    tokio::time::timeout(WAIT, calls.wait_for(|c| !c.contains_key(vox.as_str())))
        .await
        .expect("the call's over")
        .unwrap();
    let next = Call::join(&b.client().get_room(&vox).unwrap()).await.unwrap();
    tokio::time::timeout(WAIT, statuses.wait_for(|s| !s.contains_key(vox.as_str())))
        .await
        .expect("cleared as the next call started")
        .unwrap();
    next.leave().await.unwrap();
}

/// Hands and reactions in an encrypted call, as Element Call sends them: a
/// hand raised before someone joins is seen once they do, a reaction
/// shows, and a lowered hand goes.
#[tokio::test(flavor = "multi_thread")]
async fn hands_and_reactions_reach_the_others_in_a_call() {
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::calls::{self, Call};

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "handraiser").await;
    let bob = register(&hs, "handwatcher").await;
    let room_id = create_room(&alice, "voice", false, &[bob.user_id().unwrap().to_owned()]).await;
    bob.join_room_by_id(&room_id).await.unwrap();
    let alices = alice.get_room(&room_id).unwrap();
    alices.send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
        use matrix_sdk::ruma::events::StateEventType;
        let request = Request::new(room_id.clone(), StateEventType::RoomPowerLevels, String::new());
        let current = alice.send(request).await.unwrap();
        let mut levels: serde_json::Value = serde_json::from_str(current.event_or_content.get()).unwrap();
        levels["events"][calls::MEMBER_EVENT] = 0.into();
        alices.send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    }
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    for s in [&a, &b] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    }
    let room = |s: &Session| s.client().get_room(&room_id).unwrap();
    tokio::time::timeout(WAIT, async {
        while !room(&a).latest_encryption_state().await.unwrap().is_encrypted()
            || !room(&b).latest_encryption_state().await.unwrap().is_encrypted()
        {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("both see the room encrypted");

    let call_a = Call::join(&room(&a)).await.unwrap();
    call_a.set_hand(true).await.unwrap();
    assert!(call_a.hand_raised(), "ours shows at once");
    let alices_id = call_a.own_identity();

    let call_b = Call::join(&room(&b)).await.unwrap();
    tokio::time::timeout(WAIT, async {
        while call_b.hands().iter().all(|h| h.identity != alices_id) {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("Bob sees the hand Alice raised before he came");

    assert!(call_a.react("👏", "clapping").await.unwrap());
    assert!(!call_a.react("🎉", "party").await.unwrap(), "one at a time");
    let seen = tokio::time::timeout(WAIT, async {
        loop {
            if let Some(r) = call_b.reactions().into_iter().find(|r| r.identity == alices_id) {
                return r;
            }
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
    })
    .await
    .expect("Bob sees Alice's reaction");
    assert_eq!((seen.emoji.as_str(), seen.name.as_str()), ("👏", "clapping"));

    call_a.set_hand(false).await.unwrap();
    assert!(!call_a.hand_raised());
    tokio::time::timeout(WAIT, async {
        while !call_b.hands().is_empty() {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("Bob sees it lowered");
    call_b.leave().await.unwrap();
    call_a.leave().await.unwrap();
}

/// Soundboard clips go on a track of their own only when everyone else in
/// the call says they play it (Miscord does); with someone who doesn't, as
/// on Element Call, they go with the microphone, for them to hear.
#[tokio::test(flavor = "multi_thread")]
async fn soundboards_go_on_their_own_track_only_when_everyone_plays_it() {
    use miscord_core::calls::{self, Call};

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "boardplayer").await;
    let bob = register(&hs, "boardlistener").await;
    let element = register(&hs, "boardelement").await;
    let invited = [bob.user_id().unwrap().to_owned(), element.user_id().unwrap().to_owned()];
    let room_id = create_room(&alice, "voice", false, &invited).await;
    bob.join_room_by_id(&room_id).await.unwrap();
    element.join_room_by_id(&room_id).await.unwrap();
    {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
        use matrix_sdk::ruma::events::StateEventType;
        let request = Request::new(room_id.clone(), StateEventType::RoomPowerLevels, String::new());
        let current = alice.send(request).await.unwrap();
        let mut levels: serde_json::Value = serde_json::from_str(current.event_or_content.get()).unwrap();
        levels["events"][calls::MEMBER_EVENT] = 0.into();
        alice.get_room(&room_id).unwrap().send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    }
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    for s in [&a, &b] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    }
    let room = |s: &Session| s.client().get_room(&room_id).unwrap();
    let call_a = Call::join(&room(&a)).await.unwrap();
    let call_b = Call::join(&room(&b)).await.unwrap();
    let until = |what: &'static str, want: bool| {
        let call_a = &call_a;
        async move {
            tokio::time::timeout(WAIT, async {
                while call_a.boards_heard() != want {
                    tokio::time::sleep(Duration::from_millis(200)).await;
                }
            })
            .await
            .expect(what);
        }
    };
    until("Bob plays it", true).await;
    tokio::time::timeout(WAIT, async {
        while !call_b.boards_heard() {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("and Alice does, for Bob");

    // Someone on Element Call joins: a membership without the field.
    let membership = serde_json::json!({
        "application": "m.call", "call_id": "", "scope": "m.room", "device_id": "ELEMENT",
        "created_ts": miscord_model::roles::now_ms(), "expires": 600_000,
        "focus_active": { "type": "livekit", "focus_selection": "oldest_membership" },
        "foci_preferred": [],
    });
    let key = format!("_{}_ELEMENT_m.call", element.user_id().unwrap());
    element.get_room(&room_id).unwrap().send_state_event_raw(calls::MEMBER_EVENT, &key, membership).await.unwrap();
    until("with Element there, clips go with the microphone", false).await;

    element.get_room(&room_id).unwrap().send_state_event_raw(calls::MEMBER_EVENT, &key, serde_json::json!({})).await.unwrap();
    until("once they've left, on their own track again", true).await;
    call_b.leave().await.unwrap();
    call_a.leave().await.unwrap();
}

/// A sound of our own: made from a sound file, kept for our other devices,
/// played back as it was cut, the entrance sound, and gone with it.
#[tokio::test(flavor = "multi_thread")]
async fn our_own_sounds_reach_our_other_devices() {
    use miscord_core::own_sounds;

    let hs = homeserver_or_skip!();
    let user = register(&hs, "soundmaker").await;
    let name = localpart(&user);
    let desktop = start(&hs, &name, &scratch_dir(), false).await;
    let phone = start(&hs, &name, &scratch_dir(), false).await;

    // Eight seconds of a tone, at a rate the call doesn't use.
    let tone: Vec<i16> = (0..8 * 44_100).map(|i| ((i as f32 * 0.06).sin() * 9000.0) as i16).collect();
    let mut file = own_sounds::wav(&tone);
    file[24..28].copy_from_slice(&44_100u32.to_le_bytes());
    desktop.add_own_sound("  Bonk  ", "🔨", file, "bonk.wav").await.unwrap();
    let mine = desktop.own_sounds().borrow().clone();
    let clip = mine.clips.first().cloned().expect("there");
    assert_eq!((clip.name.as_str(), clip.emoji.as_str()), ("Bonk", "🔨"));
    assert_eq!(clip.duration_ms, own_sounds::MAX_MS, "cut to the longest a clip plays");

    let mut on_phone = phone.own_sounds();
    tokio::time::timeout(WAIT, on_phone.wait_for(|s| s.clips.len() == 1)).await.expect("the phone has it").unwrap();
    let wav = phone.own_sound_wav(&clip.url).await.unwrap();
    let back = own_sounds::decode(wav, Some("wav")).unwrap();
    assert_eq!(back.len() as u64, 48 * own_sounds::MAX_MS, "at the call's rate");

    phone.set_entrance_sound(Some(&clip.id)).await.unwrap();
    let mut on_desktop = desktop.own_sounds();
    tokio::time::timeout(WAIT, on_desktop.wait_for(|s| s.entrance.as_deref() == Some(clip.id.as_str())))
        .await
        .expect("the desktop plays it as we join")
        .unwrap();
    desktop.remove_own_sound(&clip.id).await.unwrap();
    tokio::time::timeout(WAIT, on_phone.wait_for(|s| s.clips.is_empty() && s.entrance.is_none()))
        .await
        .expect("gone, entrance and all")
        .unwrap();
    assert!(desktop.add_own_sound("Noise", "", b"not a sound".to_vec(), "noise.mp3").await.is_err());
}

/// What Matrix counts unread is in Catch up, rather than counted beside it
/// and nowhere to be found: a poll's end (as the polls bot sends), and a
/// message whose content doesn't read as one (as some bridges' don't), at
/// least as who sent something; and marking the room read clears it.
#[tokio::test(flavor = "multi_thread")]
async fn whatever_counts_as_unread_is_in_catch_up() {
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "catcher").await;
    let friend = register(&hs, "oddsender").await;
    let me = owner.user_id().unwrap().to_owned();
    let shared = create_room(&friend, "odd", false, std::slice::from_ref(&me)).await;
    owner.join_room_by_id(&shared).await.unwrap();
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    friend.sync_once(Default::default()).await.unwrap();
    let room = friend.get_room(&shared).unwrap();
    let poll = room
        .send_raw(
            "org.matrix.msc3381.poll.start",
            serde_json::json!({
                "org.matrix.msc3381.poll.start": {
                    "question": { "org.matrix.msc1767.text": "Dinner?" },
                    "kind": "org.matrix.msc3381.poll.disclosed",
                    "max_selections": 1,
                    "answers": [
                        { "id": "a", "org.matrix.msc1767.text": "pizza" },
                        { "id": "b", "org.matrix.msc1767.text": "tacos" },
                    ],
                },
                "org.matrix.msc1767.text": "Dinner?\n1. pizza\n2. tacos",
            }),
        )
        .await
        .unwrap()
        .response
        .event_id;
    room.send_raw(
        "org.matrix.msc3381.poll.end",
        serde_json::json!({
            "m.relates_to": { "rel_type": "m.reference", "event_id": poll },
            "org.matrix.msc3381.poll.end": {},
            "org.matrix.msc1767.text": "The poll has ended. Top answer: pizza",
        }),
    )
    .await
    .unwrap();
    room.send_raw("m.room.message", serde_json::json!({ "msgtype": "m.image", "body": "pic.png" })).await.unwrap();
    wait_for(&session, "it counts as unread", |list| {
        list.orphans.iter().any(|r| r.room_id == shared.as_str() && r.unread.has_unread)
    })
    .await;

    let caught = tokio::time::timeout(WAIT, async {
        loop {
            if let Some(u) = session.unreads().await.into_iter().find(|u| u.room_id == shared.as_str())
                && u.messages.len() == 3
            {
                return u;
            }
            tokio::time::sleep(Duration::from_millis(300)).await;
        }
    })
    .await
    .expect("all three in Catch up");
    let said: Vec<&str> = caught.messages.iter().map(|m| m.body.as_str()).collect();
    assert_eq!(said, ["Started a poll", "Ended a poll", "Sent a message"]);
    assert_eq!(caught.unseen, 0);

    session.mark_read(shared.as_str()).await.unwrap();
    wait_for(&session, "read", |list| {
        list.orphans.iter().any(|r| r.room_id == shared.as_str() && !r.unread.has_unread)
    })
    .await;
    assert!(session.unreads().await.iter().all(|u| u.room_id != shared.as_str()));
}

/// A screen sent as Miscord encodes one, VP9 in layers, and H.264 on the
/// graphics card where it makes it, in an encrypted call: the viewer gets it
/// in that codec and sees it, so the layers and the codec both come through
/// the server and the call's encryption.
#[tokio::test(flavor = "multi_thread")]
async fn a_screen_is_seen_in_vp9_layers() {
    use livekit::options::{TrackPublishOptions, VideoCodec, VideoEncoding};
    use livekit::prelude::{LocalTrack, LocalVideoTrack, TrackSource};
    use livekit::webrtc::prelude::{VideoFrame, VideoRotation};
    use livekit::webrtc::video_source::native::NativeVideoSource;
    use livekit::webrtc::video_source::{RtcVideoSource, VideoResolution};
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::calls::{self, Call};
    use miscord_core::screen;

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "codecs").await;
    let bob = register(&hs, "watcher").await;
    let room_id = create_room(&alice, "codecs", false, &[bob.user_id().unwrap().to_owned()]).await;
    bob.join_room_by_id(&room_id).await.unwrap();
    let alices = alice.get_room(&room_id).unwrap();
    alices.send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
        use matrix_sdk::ruma::events::StateEventType;
        let request = Request::new(room_id.clone(), StateEventType::RoomPowerLevels, String::new());
        let current = alice.send(request).await.unwrap();
        let mut levels: serde_json::Value = serde_json::from_str(current.event_or_content.get()).unwrap();
        levels["events"][calls::MEMBER_EVENT] = 0.into();
        alices.send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    }
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    for s in [&a, &b] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    }
    let room = |s: &Session| s.client().get_room(&room_id).unwrap();
    tokio::time::timeout(WAIT, async {
        while !room(&a).latest_encryption_state().await.unwrap().is_encrypted()
            || !room(&b).latest_encryption_state().await.unwrap().is_encrypted()
        {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("both see the room encrypted");
    let call_a = Call::join(&room(&a)).await.unwrap();
    let call_b = Call::join(&room(&b)).await.unwrap();
    assert!(call_a.encrypted() && call_b.encrypted());

    // VP9 in layers, and H.264 where the graphics card makes it (as
    // Miscord sends a screen there): the card's encoder brought the app
    // down on AMD before vendor/webrtc-sys's fix.
    let vp9 = screen::Encoder { codec: VideoCodec::VP9, scalability: Some("L1T3") };
    let h264 = screen::Encoder { codec: VideoCodec::H264, scalability: None };
    let chosen = screen::encoder();
    assert!(chosen == vp9 || chosen == h264, "{chosen:?}");
    let tries: Vec<_> = if miscord_core::hw_video::h264_encoder() {
        vec![(h264, "video/h264"), (vp9, "video/vp9")]
    } else {
        vec![(vp9, "video/vp9")]
    };
    for (encoder, mime) in tries {
        let (width, height) = (1280, 720);
        let source = NativeVideoSource::new(VideoResolution { width, height }, true);
        let track = LocalVideoTrack::create_video_track("screen", RtcVideoSource::Native(source.clone()));
        let options = TrackPublishOptions {
            source: TrackSource::Screenshare,
            video_encoding: Some(VideoEncoding { max_bitrate: 3_000_000, max_framerate: 30.0 }),
            video_codec: encoder.codec,
            scalability_mode: encoder.scalability.map(str::to_owned),
            ..Default::default()
        };
        let sent = call_a.livekit().local_participant();
        sent.publish_track(LocalTrack::Video(track.clone()), options).await.unwrap();
        let sharing = tokio::spawn(async move {
            let picture = [0u8, 255, 0, 255].repeat((width * height) as usize);
            loop {
                let buffer = miscord_core::camera::rgba_to_i420(&picture, width, height);
                source.capture_frame(&VideoFrame::new(VideoRotation::VideoRotation0, buffer));
                tokio::time::sleep(Duration::from_millis(33)).await;
            }
        });

        let video = tokio::time::timeout(WAIT, async {
            loop {
                if let Some(video) = call_b.videos().into_iter().find(|v| v.screen) {
                    return video;
                }
                tokio::time::sleep(Duration::from_millis(200)).await;
            }
        })
        .await
        .unwrap_or_else(|_| panic!("bob sees the screen in {mime}"));
        let publication = call_b
            .livekit()
            .remote_participants()
            .values()
            .flat_map(|p| p.track_publications().into_values())
            .find(|t| t.sid().to_string() == video.track_sid)
            .unwrap();
        assert_eq!(publication.mime_type().to_lowercase(), mime);

        let (frames, mut seen) = tokio::sync::mpsc::unbounded_channel();
        let watching = call_b.watch_video(&video.track_sid, move |frame| {
            let _ = frames.send(frame);
        });
        let frame = tokio::time::timeout(Duration::from_secs(30), async {
            loop {
                let frame = seen.recv().await.expect("frames");
                let [r, g, b, _] = frame.pixel(frame.width / 2, frame.height / 2);
                if g > 200 && r < 60 && b < 60 {
                    return frame;
                }
            }
        })
        .await
        .unwrap_or_else(|_| panic!("bob sees the green screen in {mime}"));
        eprintln!("{mime}: seen at {}×{}", frame.width, frame.height);

        drop(watching);
        sharing.abort();
        sent.unpublish_track(&track.sid()).await.unwrap();
        tokio::time::timeout(WAIT, async {
            while call_b.videos().iter().any(|v| v.screen) {
                tokio::time::sleep(Duration::from_millis(200)).await;
            }
        })
        .await
        .expect("and sees it go");
    }

    call_a.leave().await.unwrap();
    call_b.leave().await.unwrap();
}

/// A camera sent at several sizes comes at the one that suits how tall it's
/// shown: small in a small tile, full size when it fills the screen.
#[tokio::test(flavor = "multi_thread")]
async fn a_camera_comes_at_the_size_its_shown() {
    use livekit::webrtc::prelude::{VideoFrame, VideoRotation};
    use miscord_core::calls::{self, Call};
    use miscord_core::camera::{self, Feed};

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "sizes").await;
    let bob = register(&hs, "tiles").await;
    let room_id = create_room(&alice, "sizes", false, &[bob.user_id().unwrap().to_owned()]).await;
    bob.join_room_by_id(&room_id).await.unwrap();
    {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
        use matrix_sdk::ruma::events::StateEventType;
        let request = Request::new(room_id.clone(), StateEventType::RoomPowerLevels, String::new());
        let current = alice.send(request).await.unwrap();
        let mut levels: serde_json::Value = serde_json::from_str(current.event_or_content.get()).unwrap();
        levels["events"][calls::MEMBER_EVENT] = 0.into();
        let alices = alice.get_room(&room_id).unwrap();
        alices.send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    }
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    for s in [&a, &b] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    }
    let room = |s: &Session| s.client().get_room(&room_id).unwrap();
    let call_a = Call::join(&room(&a)).await.unwrap();
    let call_b = Call::join(&room(&b)).await.unwrap();

    let feed = Feed::default();
    let pushing = {
        let feed = feed.clone();
        tokio::spawn(async move {
            let (width, height) = (1280, 720);
            let picture = [255u8, 0, 0, 255].repeat((width * height) as usize);
            loop {
                let buffer = camera::rgba_to_i420(&picture, width, height);
                feed.push(VideoFrame::new(VideoRotation::VideoRotation0, buffer));
                tokio::time::sleep(Duration::from_millis(33)).await;
            }
        })
    };
    tokio::time::sleep(Duration::from_millis(200)).await;
    call_a.send_camera(&feed).await.unwrap();
    let video = tokio::time::timeout(WAIT, async {
        loop {
            if let Some(video) = call_b.videos().into_iter().next() {
                return video;
            }
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("bob sees alice's camera");

    let (frames, mut seen) = tokio::sync::mpsc::unbounded_channel();
    let watching = call_b.watch_video(&video.track_sid, move |frame| {
        let _ = frames.send((frame.width, frame.height));
    });
    let mut until = async |what: &str, ok: &dyn Fn(u32) -> bool| {
        tokio::time::timeout(Duration::from_secs(40), async {
            loop {
                let (_, height) = seen.recv().await.expect("frames");
                if ok(height) {
                    return height;
                }
            }
        })
        .await
        .unwrap_or_else(|_| panic!("{what}"))
    };
    watching.show_at(150);
    let small = until("a small tile gets the small size", &|h| h <= 200).await;
    watching.show_at(1000);
    let big = until("filling the screen gets the full size", &|h| h >= 540).await;
    eprintln!("small {small} lines, big {big}");

    drop(watching);
    pushing.abort();
    call_a.leave().await.unwrap();
    call_b.leave().await.unwrap();
}

/// Someone joining a call where a screen's already shared, as 0.36 sent one
/// (VP8 at three sizes, 1080p), sees it, rather than the app going down.
#[tokio::test(flavor = "multi_thread")]
async fn joining_where_a_screen_is_shared_already() {
    use livekit::options::{TrackPublishOptions, VideoEncoding};
    use livekit::prelude::{LocalTrack, LocalVideoTrack, TrackSource};
    use livekit::webrtc::prelude::{VideoFrame, VideoRotation};
    use livekit::webrtc::video_source::native::NativeVideoSource;
    use livekit::webrtc::video_source::{RtcVideoSource, VideoResolution};
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    use miscord_core::calls::{self, Call};

    let hs = homeserver_or_skip!();
    let alice = register(&hs, "early").await;
    let bob = register(&hs, "late").await;
    let room_id = create_room(&alice, "late", false, &[bob.user_id().unwrap().to_owned()]).await;
    bob.join_room_by_id(&room_id).await.unwrap();
    let alices = alice.get_room(&room_id).unwrap();
    alices.send_state_event(RoomEncryptionEventContent::with_recommended_defaults()).await.unwrap();
    {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
        use matrix_sdk::ruma::events::StateEventType;
        let request = Request::new(room_id.clone(), StateEventType::RoomPowerLevels, String::new());
        let current = alice.send(request).await.unwrap();
        let mut levels: serde_json::Value = serde_json::from_str(current.event_or_content.get()).unwrap();
        levels["events"][calls::MEMBER_EVENT] = 0.into();
        alices.send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    }
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    for s in [&a, &b] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    }
    let room = |s: &Session| s.client().get_room(&room_id).unwrap();
    tokio::time::timeout(WAIT, async {
        while !room(&a).latest_encryption_state().await.unwrap().is_encrypted()
            || !room(&b).latest_encryption_state().await.unwrap().is_encrypted()
        {
            tokio::time::sleep(Duration::from_millis(200)).await;
        }
    })
    .await
    .expect("both see the room encrypted");
    let call_a = Call::join(&room(&a)).await.unwrap();

    let (width, height) = (1920, 1080);
    let source = NativeVideoSource::new(VideoResolution { width, height }, true);
    let track = LocalVideoTrack::create_video_track("screen", RtcVideoSource::Native(source.clone()));
    let options = TrackPublishOptions {
        source: TrackSource::Screenshare,
        video_encoding: Some(VideoEncoding { max_bitrate: 3_000_000, max_framerate: 30.0 }),
        ..Default::default()
    };
    call_a.livekit().local_participant().publish_track(LocalTrack::Video(track), options).await.unwrap();
    let sharing = tokio::spawn(async move {
        let picture = [0u8, 255, 0, 255].repeat((width * height) as usize);
        loop {
            let buffer = miscord_core::camera::rgba_to_i420(&picture, width, height);
            source.capture_frame(&VideoFrame::new(VideoRotation::VideoRotation0, buffer));
            tokio::time::sleep(Duration::from_millis(33)).await;
        }
    });
    tokio::time::sleep(Duration::from_secs(3)).await;

    // Bob listens first, as the channel list does, then joins.
    let listening = calls::Listener::start(&room(&b)).await.unwrap();
    tokio::time::sleep(Duration::from_secs(2)).await;
    drop(listening);
    let call_b = Call::join(&room(&b)).await.unwrap();
    let video = tokio::time::timeout(WAIT, async {
        loop {
            if let Some(video) = call_b.videos().into_iter().find(|v| v.screen) {
                return video;
            }
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
    })
    .await
    .expect("bob sees the screen");
    let (frames, mut seen) = tokio::sync::mpsc::unbounded_channel();
    let watching = call_b.watch_video(&video.track_sid, move |frame| {
        let _ = frames.send(frame);
    });
    tokio::time::timeout(Duration::from_secs(30), async {
        loop {
            let frame = seen.recv().await.expect("frames");
            let [r, g, b, _] = frame.pixel(frame.width / 2, frame.height / 2);
            if g > 200 && r < 60 && b < 60 {
                return;
            }
        }
    })
    .await
    .expect("bob sees it green");
    tokio::time::sleep(Duration::from_secs(5)).await;

    drop(watching);
    sharing.abort();
    call_a.leave().await.unwrap();
    call_b.leave().await.unwrap();
}

/// How long a screen's frame takes from being captured to being seen, with
/// the playout delay WebRTC adds or without it (`MISCORD_TEST_ZERO_PLAYOUT`
/// set, which has to be before anything else in the process uses WebRTC,
/// so run this alone). Each frame's brightness says which it is.
#[tokio::test(flavor = "multi_thread")]
async fn how_live_a_screen_is() {
    use livekit::options::{TrackPublishOptions, VideoEncoding};
    use livekit::prelude::{LocalTrack, LocalVideoTrack, TrackSource};
    use livekit::webrtc::prelude::{I420Buffer, VideoFrame, VideoRotation};
    use livekit::webrtc::video_source::native::NativeVideoSource;
    use livekit::webrtc::video_source::{RtcVideoSource, VideoResolution};
    use miscord_core::calls::{self, Call};
    use std::sync::{Arc, Mutex};
    use std::time::Instant;

    let hs = homeserver_or_skip!();
    let zero = std::env::var("MISCORD_TEST_ZERO_PLAYOUT").is_ok_and(|v| !v.is_empty());
    if zero {
        miscord_core::calls::watch_streams_live();
    }
    let alice = register(&hs, "streamer").await;
    let bob = register(&hs, "watcher").await;
    let room_id = create_room(&alice, "live", false, &[bob.user_id().unwrap().to_owned()]).await;
    bob.join_room_by_id(&room_id).await.unwrap();
    {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
        use matrix_sdk::ruma::events::StateEventType;
        let request = Request::new(room_id.clone(), StateEventType::RoomPowerLevels, String::new());
        let current = alice.send(request).await.unwrap();
        let mut levels: serde_json::Value = serde_json::from_str(current.event_or_content.get()).unwrap();
        levels["events"][calls::MEMBER_EVENT] = 0.into();
        let alices = alice.get_room(&room_id).unwrap();
        alices.send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    }
    let a = start(&hs, &localpart(&alice), &scratch_dir(), false).await;
    let b = start(&hs, &localpart(&bob), &scratch_dir(), false).await;
    for s in [&a, &b] {
        wait_for(s, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;
    }
    let room = |s: &Session| s.client().get_room(&room_id).unwrap();
    let call_a = Call::join(&room(&a)).await.unwrap();
    let call_b = Call::join(&room(&b)).await.unwrap();

    let (width, height) = (1280u32, 720u32);
    let source = NativeVideoSource::new(VideoResolution { width, height }, true);
    let track = LocalVideoTrack::create_video_track("screen", RtcVideoSource::Native(source.clone()));
    let encoder = miscord_core::screen::encoder();
    let options = TrackPublishOptions {
        source: TrackSource::Screenshare,
        video_encoding: Some(VideoEncoding { max_bitrate: 4_000_000, max_framerate: 60.0 }),
        video_codec: encoder.codec,
        scalability_mode: encoder.scalability.map(str::to_owned),
        ..Default::default()
    };
    call_a.livekit().local_participant().publish_track(LocalTrack::Video(track), options).await.unwrap();
    // Brightness 40 to 200 in steps of 40: five frames, told apart after
    // encoding, each sent at a known time.
    let sent: Arc<Mutex<[Option<Instant>; 5]>> = Arc::default();
    let sending = {
        let sent = sent.clone();
        tokio::spawn(async move {
            let mut n = 0usize;
            loop {
                let mut buffer = I420Buffer::new(width, height);
                let (y, u, v) = buffer.data_mut();
                y.fill(40 + 40 * (n % 5) as u8);
                u.fill(128);
                v.fill(128);
                sent.lock().unwrap()[n % 5] = Some(Instant::now());
                source.capture_frame(&VideoFrame::new(VideoRotation::VideoRotation0, buffer));
                n += 1;
                tokio::time::sleep(Duration::from_millis(100)).await;
            }
        })
    };
    let video = tokio::time::timeout(WAIT, async {
        loop {
            if let Some(video) = call_b.videos().into_iter().find(|v| v.screen) {
                return video;
            }
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
    })
    .await
    .expect("bob sees the screen");
    let delays: Arc<Mutex<Vec<f64>>> = Arc::default();
    let last = Arc::new(Mutex::new(None::<usize>));
    let watching = {
        let (delays, sent, last) = (delays.clone(), sent.clone(), last.clone());
        call_b.watch_video(&video.track_sid, move |frame| {
            // Grey's luma as RGB, from BT.601's studio range.
            let [r, ..] = frame.pixel(frame.width / 2, frame.height / 2);
            let luma = r as f64 * 219.0 / 255.0 + 16.0;
            let n = (luma - 40.0) / 40.0;
            if (n - n.round()).abs() > 0.2 || !(0.0..5.0).contains(&n.round()) {
                return;
            }
            let n = n.round();
            let n = n as usize;
            // Only the first time each frame's seen.
            if *last.lock().unwrap() == Some(n) {
                return;
            }
            *last.lock().unwrap() = Some(n);
            if let Some(at) = sent.lock().unwrap()[n] {
                delays.lock().unwrap().push(at.elapsed().as_secs_f64() * 1000.0);
            }
        })
    };
    // Settled first, then measured.
    tokio::time::sleep(Duration::from_secs(8)).await;
    delays.lock().unwrap().clear();
    tokio::time::sleep(Duration::from_secs(15)).await;
    let mut measured = delays.lock().unwrap().clone();
    measured.sort_by(f64::total_cmp);
    assert!(measured.len() > 50, "frames seen: {}", measured.len());
    let at = |q: f64| measured[((measured.len() - 1) as f64 * q) as usize];
    eprintln!(
        "zero playout delay {}: median {:.0} ms, 90th {:.0} ms, of {} frames",
        zero,
        at(0.5),
        at(0.9),
        measured.len()
    );

    drop(watching);
    sending.abort();
    call_a.leave().await.unwrap();
    call_b.leave().await.unwrap();
}

/// A linked role is set by those who may change roles, only to a kind a
/// site can be asked about, and the sweep takes it from someone with no
/// such Connection (no site is asked for them).
#[tokio::test(flavor = "multi_thread")]
async fn linked_roles_are_taken_without_a_connection() {
    use miscord_core::model::roles::Permissions;
    use miscord_core::servers::Access;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "linkhost").await;
    let friend = register(&hs, "linkguest").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let guest = start(&hs, &localpart(&friend), &scratch_dir(), true).await;
    let guest_id = friend.user_id().unwrap().to_string();
    let server_id = session.create_server("Devs", None, Access::Invite, false).await.unwrap();
    session.invite_to_server(&server_id, std::slice::from_ref(&guest_id)).await.unwrap();
    wait_for(&guest, "the invite", |list| list.invites.iter().any(|i| i.room_id == server_id)).await;
    guest.accept_invite(&server_id).await.unwrap();

    let dev = session.save_role(&server_id, None, "Developer", None, Permissions::everyone_default(), false).await.unwrap();
    assert!(session.set_role_linked(&server_id, &dev, Some("twitch")).await.is_err(), "Twitch can't be asked");
    assert!(guest.set_role_linked(&server_id, &dev, Some("github")).await.is_err(), "not theirs to change");
    session.set_role_linked(&server_id, &dev, Some("github")).await.unwrap();
    let (config, _) = session.server_roles(&server_id).await.unwrap();
    assert_eq!(config.role(&dev).unwrap().linked.as_deref(), Some("github"));

    session.set_role_members(&server_id, &dev, std::slice::from_ref(&guest_id), true).await.unwrap();
    tokio::time::sleep(Duration::from_secs(2)).await;
    // The guest can't sweep a server whose roles they can't change.
    assert_eq!(guest.apply_linked_roles().await.unwrap(), 0);
    assert_eq!(session.apply_linked_roles().await.unwrap(), 1, "taken from the guest, who has no GitHub");
    let (config, _) = session.server_roles(&server_id).await.unwrap();
    assert!(!config.has_role(&guest_id, &dev));
    assert_eq!(session.apply_linked_roles().await.unwrap(), 0, "nothing left to do");
}

/// A bot's commands (MSC4332) are offered where it's in the room, and
/// `/dice 6 2` goes to it as its text with the bot mentioned and the
/// arguments typed out; what's wrong with them is said before anything's
/// sent.
#[tokio::test(flavor = "multi_thread")]
async fn bot_commands_are_offered_and_sent_as_the_bot_asks() {
    use matrix_sdk::room::MessagesOptions;
    use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request as GetState;
    use serde_json::json;
    use miscord_core::session::Error;
    use miscord_core::timeline::TimelineKind;

    let hs = homeserver_or_skip!();
    let me_client = register(&hs, "roller").await;
    let bot = register(&hs, "dicebot").await;
    let bot_id = bot.user_id().unwrap().to_owned();
    let shared = create_room(&me_client, "dice night", false, std::slice::from_ref(&bot_id)).await;
    bot.join_room_by_id(&shared).await.unwrap();
    me_client.sync_once(Default::default()).await.unwrap();
    // The bot may keep its state event: as a moderator, as rooms give bots.
    let room = me_client.get_room(&shared).unwrap();
    let request = GetState::new(shared.clone(), "m.room.power_levels".into(), String::new());
    let mut levels: serde_json::Value =
        serde_json::from_str(me_client.send(request).await.unwrap().event_or_content.get()).unwrap();
    levels["users"][bot_id.as_str()] = 50.into();
    room.send_state_event_raw("m.room.power_levels", "", levels).await.unwrap();
    bot.sync_once(Default::default()).await.unwrap();
    bot.get_room(&shared)
        .unwrap()
        .send_state_event_raw(
            miscord_core::bot_commands::EVENT,
            bot_id.as_str(),
            json!({"commands": [{
                "syntax": "dice {sides} {count}",
                "arguments": [{"type": "integer"}, {"type": "integer"}],
                "description": {"m.text": [{"body": "Rolls dice"}]}
            }]}),
        )
        .await
        .unwrap();

    let session = start(&hs, &localpart(&me_client), &scratch_dir(), true).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == shared.as_str())).await;
    let offered = tokio::time::timeout(WAIT, async {
        loop {
            let found = session.bot_commands(shared.as_str()).await.unwrap();
            if !found.is_empty() {
                return found;
            }
            tokio::time::sleep(Duration::from_millis(250)).await;
        }
    })
    .await
    .expect("the bot's commands");
    assert_eq!(offered.len(), 1);
    assert_eq!(offered[0].name(), "dice");
    assert_eq!(offered[0].description, "Rolls dice");

    let timeline = session.timeline(shared.as_str(), TimelineKind::Standalone, None).await.unwrap();
    let wrong = timeline.send(&"/dice six 2".into(), None).await;
    assert!(matches!(wrong, Err(Error::Invalid(ref why)) if why == "That isn't a whole number."), "{wrong:?}");
    timeline.send(&"/dice 6 2".into(), None).await.unwrap();

    let sent = tokio::time::timeout(WAIT, async {
        loop {
            bot.sync_once(Default::default()).await.unwrap();
            let page = bot.get_room(&shared).unwrap().messages(MessagesOptions::backward()).await.unwrap();
            for event in page.chunk {
                let json: serde_json::Value = event.raw().deserialize_as().unwrap();
                if json["type"] == "m.room.message" {
                    return json["content"].clone();
                }
            }
            tokio::time::sleep(Duration::from_millis(250)).await;
        }
    })
    .await
    .expect("the command");
    assert_eq!(sent["body"], "!dice 6 2", "only the command went: {sent}");
    assert_eq!(sent["m.mentions"]["user_ids"], json!([bot_id.as_str()]));
    assert_eq!(
        sent[miscord_core::bot_commands::BLOCK],
        json!({"syntax": "dice {sides} {count}", "arguments": {"sides": 6, "count": 2}})
    );

    // Gone from the room, its commands go too.
    bot.get_room(&shared).unwrap().leave().await.unwrap();
    tokio::time::timeout(WAIT, async {
        while !session.bot_commands(shared.as_str()).await.unwrap().is_empty() {
            tokio::time::sleep(Duration::from_millis(250)).await;
        }
    })
    .await
    .expect("not offered once it's left");
}

#[tokio::test(flavor = "multi_thread")]
async fn a_stage_channel_is_listed_as_one_and_its_moderators_choose_the_speakers() {
    use miscord_core::servers::{Access, ChannelKind};
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "stagehost").await;
    let friend = register(&hs, "stageguest").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let guest = start(&hs, &localpart(&friend), &scratch_dir(), true).await;
    let server = |list: &ServerList, id: &str| list.servers.iter().find(|s| s.space_id == id).cloned();

    let hub = session.create_server("Town Hall", None, Access::Invite, false).await.unwrap();
    let stage = session.create_channel(&hub, None, "Talks", ChannelKind::Voice, false).await.unwrap();
    session.set_channel_stage(&hub, &stage, true).await.unwrap();

    session.invite_to_server(&hub, &[friend.user_id().unwrap().to_string()]).await.unwrap();
    wait_for(&guest, "the invite", |list| list.invites.iter().any(|i| i.room_id == hub)).await;
    guest.accept_invite(&hub).await.unwrap();
    wait_for(&guest, "the channel, as a stage", |list| {
        server(list, &hub).is_some_and(|s| {
            s.all_channels().any(|c| c.room_id == stage && c.stage && c.symbol.as_deref() == Some("stage"))
        })
    })
    .await;
    let stage_id = matrix_sdk::ruma::OwnedRoomId::try_from(stage.as_str()).unwrap();
    guest.client().join_room_by_id(&stage_id).await.unwrap();

    // Nobody's on stage yet; only the owner may change that.
    let theirs = guest.client().get_room(&stage_id).unwrap();
    assert!(miscord_core::stage::is_stage(&theirs).await);
    let heard = miscord_core::stage::load(&theirs).await;
    assert!(heard.speakers.is_empty());
    assert!(!heard.moderator);

    let ours = session.client().get_room(&stage_id).unwrap();
    let guest_id = friend.user_id().unwrap().to_string();
    let owner_id = owner.user_id().unwrap().to_string();
    let speakers =
        miscord_core::stage::set_speaker(&ours, &guest_id, true, &[guest_id.clone(), owner_id.clone()]).await.unwrap();
    assert_eq!(speakers, [guest_id.as_str()]);
    let speakers = miscord_core::stage::set_speaker(&ours, &owner_id, true, &[guest_id.clone(), owner_id.clone()])
        .await
        .unwrap();
    assert_eq!(speakers, [guest_id.clone(), owner_id.clone()]);
    assert!(miscord_core::stage::load(&ours).await.moderator);

    // The guest hears it, fetched; someone gone from the call drops off
    // the stage at the next change.
    let heard = miscord_core::stage::load(&theirs).await;
    assert_eq!(heard.speakers, [guest_id.clone(), owner_id.clone()]);
    assert!(heard.may_speak(&guest_id));
    let speakers = miscord_core::stage::set_speaker(&ours, &owner_id, true, std::slice::from_ref(&owner_id)).await.unwrap();
    assert_eq!(speakers, [owner_id.as_str()]);
    assert!(miscord_core::stage::set_speaker(&theirs, &guest_id, true, std::slice::from_ref(&guest_id)).await.is_err());

    // A plain voice channel again.
    session.set_channel_stage(&hub, &stage, false).await.unwrap();
    wait_for(&guest, "the channel, plain again", |list| {
        server(list, &hub).is_some_and(|s| s.all_channels().any(|c| c.room_id == stage && !c.stage))
    })
    .await;
    assert!(!miscord_core::stage::is_stage(&theirs).await);
}

/// Signing in to Jellyfin, looking through its library and streaming from
/// it. Needs a Jellyfin server too: `MISCORD_TEST_JELLYFIN` its address,
/// with a user `MISCORD_TEST_JELLYFIN_USER` (password
/// `MISCORD_TEST_JELLYFIN_PASSWORD`) and a library with a film called
/// "Test Film" in it; skipped without.
#[tokio::test(flavor = "multi_thread")]
async fn jellyfin_sign_in_is_sealed_and_its_library_streams() {
    let hs = homeserver_or_skip!();
    let Ok(jellyfin) = std::env::var("MISCORD_TEST_JELLYFIN") else {
        eprintln!("skipped: MISCORD_TEST_JELLYFIN isn't set");
        return;
    };
    let name = std::env::var("MISCORD_TEST_JELLYFIN_USER").unwrap_or_else(|_| "probe".into());
    let password = std::env::var("MISCORD_TEST_JELLYFIN_PASSWORD").unwrap_or_else(|_| "probe-pass".into());
    let user = register(&hs, "jellyfan").await;
    let session = start(&hs, &localpart(&user), &scratch_dir(), false).await;

    assert!(session.jellyfin_servers().await.is_empty());
    assert!(session.jellyfin_sign_in(&jellyfin, &name, "not the password").await.is_err());
    let server = session.jellyfin_sign_in(&format!("{jellyfin}/"), &name, &password).await.unwrap();
    assert_eq!(server.user_name, name);
    assert_eq!(server.url, jellyfin.trim_end_matches('/'));
    assert_eq!(session.jellyfin_servers().await, std::slice::from_ref(&server));
    let sealed = miscord_core::notes::account_json(session.client(), miscord_core::jellyfin::EVENT_TYPE).await;
    assert!(sealed["ciphertext"].is_string(), "sealed: {sealed}");

    // Its libraries, then what's in one; or found by searching.
    let libraries = session.jellyfin_items(&server.server_id, None, None).await.unwrap();
    assert!(libraries.iter().all(|l| l.folder), "{libraries:?}");
    let mut film = None;
    for library in &libraries {
        let items = session.jellyfin_items(&server.server_id, Some(&library.id), None).await.unwrap();
        film = film.or(items.into_iter().find(|i| i.name == "Test Film"));
    }
    let film = film.expect("the film, in a library");
    assert!(!film.folder);
    assert_eq!(film.kind, "Movie");
    let found = session.jellyfin_items(&server.server_id, None, Some("test fil")).await.unwrap();
    assert!(found.iter().any(|i| i.id == film.id), "{found:?}");

    // Streamed as stored, with our own sign-in.
    let url = session.jellyfin_stream(&server.server_id, &film.id).await.unwrap();
    assert!(url.contains("static=true"), "{url}");
    let response = miscord_core::net::http().get(&url).header("Range", "bytes=0-3").send().await.unwrap();
    assert!(response.status().is_success(), "{}", response.status());
    let start = response.bytes().await.unwrap();
    assert_eq!(&start[..4], b"\x1a\x45\xdf\xa3", "a Matroska file, as stored");
    assert!(session.jellyfin_stream(&server.server_id, "../Users").await.is_err());

    session.jellyfin_sign_out(&server.server_id).await.unwrap();
    assert!(session.jellyfin_servers().await.is_empty());
    assert!(session.jellyfin_stream(&server.server_id, &film.id).await.is_err());
}

/// Someone brought over from Discord who has claimed their ghost is known
/// by who they are now, from the guide's link in the server's state, which
/// sliding sync never brings; a link kept under someone else's Discord ID
/// counts for no one.
#[tokio::test(flavor = "multi_thread")]
async fn a_discord_person_who_moved_is_known_by_who_they_are_now() {
    use miscord_core::servers::Access;
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "movedhost").await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), true).await;
    let server = session.create_server("From Discord", None, Access::Link, true).await.unwrap();
    let domain = owner.user_id().unwrap().server_name().to_string();
    let ghost = format!("@discord_4242:{domain}");
    let ann = format!("@ann:{domain}");
    owner.sync_once(Default::default()).await.unwrap();
    let space = owner.get_room(&matrix_sdk::ruma::RoomId::parse(&server).unwrap()).unwrap();
    space
        .send_state_event_raw(
            miscord_core::discord_bridge::GHOST_LINK,
            "4242",
            serde_json::json!({ "ghost": ghost, "user_id": ann }),
        )
        .await
        .unwrap();
    // Someone else's past, claimed under another ID.
    space
        .send_state_event_raw(
            miscord_core::discord_bridge::GHOST_LINK,
            "5555",
            serde_json::json!({ "ghost": format!("@discord_7:{domain}"), "user_id": ann }),
        )
        .await
        .unwrap();

    assert_eq!(session.discord_now_known_as(&server, &ghost).await.unwrap(), Some(ann.clone()));
    let other = format!("@discord_7:{domain}");
    assert_eq!(session.discord_now_known_as(&server, &other).await.unwrap(), None);
    assert_eq!(session.discord_now_known_as(&server, &ann).await.unwrap(), None, "not a Discord person");
}

/// An invite link lets people into a private server: the link service's bot
/// is let in the first time, the link reads before signing in, using it
/// joins the server, a one-use link lets one person in, and an ended link
/// nobody.
#[tokio::test(flavor = "multi_thread")]
async fn invite_links_let_people_into_a_private_server() {
    use miscord_core::servers::Access;

    let hs = homeserver_or_skip!();
    let owner = register(&hs, "inviter").await;
    let owning = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    if !owning.can_make_invite_links().await {
        eprintln!("no invite-link service on this test server (scripts/test-homeserver.sh starts one); skipping");
        return;
    }
    let space = owning.create_server("Hideout", None, Access::Invite, false).await.unwrap();
    let link = owning.create_invite_link(&space, 1, 86_400).await.unwrap();
    assert!(link.url.ends_with(&format!("/invite/{}", link.code)));
    assert_eq!((link.max_uses, link.uses, link.signs_up), (1, 0, false), "no MAS here: nobody signs up by it");
    assert!(link.expires_at_ms.is_some());

    let info = miscord_core::invites::info(&link.url).await.unwrap().unwrap();
    assert_eq!((info.name.as_str(), info.space.as_str(), info.members), ("Hideout", space.as_str(), 1));
    assert_eq!(info.registration_token, None);

    let guest = register(&hs, "invitee").await;
    let joining = start(&hs, &localpart(&guest), &scratch_dir(), false).await;
    let (joined, name) = joining.use_invite_link(&link.url).await.unwrap();
    assert_eq!((joined.as_str(), name.as_str()), (space.as_str(), "Hideout"));
    wait_for(&joining, "the server joined", |list| list.servers.iter().any(|s| s.space_id == space)).await;

    let late = register(&hs, "toolate").await;
    let late = start(&hs, &localpart(&late), &scratch_dir(), false).await;
    assert!(late.use_invite_link(&link.url).await.is_err(), "a one-use link is used up");
    assert!(miscord_core::invites::info(&link.url).await.is_err(), "and says so");

    let again = owning.create_invite_link(&space, 0, 0).await.unwrap();
    let (links, may_manage) = owning.invite_links(&space).await.unwrap();
    assert!(may_manage);
    assert_eq!(links.iter().map(|l| l.code.as_str()).collect::<Vec<_>>(), [again.code.as_str()], "the used-up one gone");
    assert_eq!(again.expires_at_ms, None);
    owning.revoke_invite_link(&again.code).await.unwrap();
    assert!(late.use_invite_link(&again.url).await.is_err(), "an ended link lets nobody in");
}

/// Our own `/tts` messages are read aloud to us too, as to everyone there;
/// our other messages aren't read back to us.
#[tokio::test(flavor = "multi_thread")]
async fn our_own_tts_is_read_aloud_to_us() {
    let hs = homeserver_or_skip!();
    let owner = register(&hs, "tts").await;
    let room_id = create_room(&owner, "said aloud", false, &[]).await;
    let session = start(&hs, &localpart(&owner), &scratch_dir(), false).await;
    wait_for(&session, "the room", |list| list.orphans.iter().any(|r| r.room_id == room_id.as_str())).await;

    let mut spoken = session.spoken();
    tokio::time::sleep(Duration::from_secs(2)).await;
    let room = owner.get_room(&room_id).unwrap();
    room.send_raw("m.room.message", serde_json::json!({"msgtype": "m.text", "body": "not read"})).await.unwrap();
    room.send_raw("m.room.message", serde_json::json!({"msgtype": "m.text", "body": "read me", "com.miscord.tts": true}))
        .await
        .unwrap();
    let s = tokio::time::timeout(WAIT, spoken.recv()).await.expect("nothing read aloud").unwrap();
    assert!(s.tts);
    assert_eq!(s.room_id, room_id.as_str());
    assert!(s.body.contains("read me"), "{}", s.body);
}
