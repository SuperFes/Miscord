//! Each chat app's own settings (Google Messages, WhatsApp, Slack… through
//! the homeserver's bridges): where its chats show, and what reading and
//! typing in them tell people there. Kept in the account
//! (`com.miscord.chat_apps`), so every device agrees.
//!
//! An app's chats are the ones its bridge keeps in its spaces, one per
//! account signed in to it; the spaces are learned from the bridge and kept
//! with the settings, so devices that haven't asked it know them too.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::Mutex;
use std::time::{Duration, Instant};

use matrix_sdk::Client;
use matrix_sdk::ruma::events::GlobalAccountDataEventType;
use miscord_model::spaces::{RoomKind, RoomSnapshot};
use serde::{Deserialize, Serialize};

use crate::session::Result;
use crate::snapshot::ServerList;

const EVENT_TYPE: &str = "com.miscord.chat_apps";

/// How long our own change wins over what the store says, while waiting for
/// sync to bring it back.
const WRITE_WINS_FOR: Duration = Duration::from_secs(30);

/// Which of an app's chats show in Direct Messages too. They're always in
/// its own place on the rail, while that shows.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum InDms {
    None,
    Picked,
    All,
}

/// One app's settings. Missing fields are the defaults.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct AppSettings {
    /// The spaces its bridge keeps our accounts' chats in.
    pub spaces: Vec<String>,
    /// `None` until chosen: then the app's default, see [`AppSettings::in_dms`].
    #[serde(rename = "dms", skip_serializing_if = "Option::is_none")]
    pub chosen_dms: Option<InDms>,
    /// With [`InDms::Picked`], the chats that show in Direct Messages.
    pub picked: Vec<String>,
    /// Its spaces show on the rail. Off, its chats go to Direct Messages
    /// and Home instead.
    pub rail: bool,
    /// Others there see how far we've read; off, receipts stay private.
    pub read_receipts: bool,
    /// Others there see when we're typing.
    pub typing: bool,
}

impl Default for AppSettings {
    fn default() -> Self {
        Self { spaces: Vec::new(), chosen_dms: None, picked: Vec::new(), rail: true, read_receipts: true, typing: true }
    }
}

impl AppSettings {
    /// Which of its chats show in Direct Messages. Google Messages brings
    /// every text thread, so none do unless chosen; other apps' all do.
    /// Hidden from the rail, all do, or they'd be nowhere.
    pub fn in_dms(&self, app: &str) -> InDms {
        if !self.rail {
            return InDms::All;
        }
        self.chosen_dms.unwrap_or(if app == "gmessages" { InDms::None } else { InDms::All })
    }
}

/// Every app's settings, by the bridge's name for it (`gmessages`).
pub type Apps = BTreeMap<String, AppSettings>;

#[derive(Default, Serialize, Deserialize)]
struct Content {
    #[serde(default)]
    apps: Apps,
}

/// The account's chat app settings, plus our latest change until sync
/// confirms it, and which app each chat on the list belongs to.
#[derive(Default)]
pub struct ChatApps {
    written: Mutex<Option<(Apps, Instant)>>,
    /// Each chat's app, as the list last found them.
    rooms: Mutex<BTreeMap<String, String>>,
}

impl ChatApps {
    /// The settings as they stand, counting a change of ours sync hasn't
    /// brought back yet.
    pub async fn get(&self, client: &Client) -> Apps {
        let stored = stored(client).await;
        let mut written = self.written.lock().unwrap();
        match written.as_ref() {
            Some((ours, at)) if *ours != stored && at.elapsed() < WRITE_WINS_FOR => ours.clone(),
            _ => {
                *written = None;
                stored
            }
        }
    }

    /// Changes `app`'s settings with `change`; saved only if it changed
    /// anything.
    pub async fn update(&self, client: &Client, app: &str, change: impl FnOnce(&mut AppSettings)) -> Result<bool> {
        let mut apps = self.get(client).await;
        let before = apps.get(app).cloned();
        let settings = apps.entry(app.to_owned()).or_default();
        change(settings);
        if before.as_ref() == Some(settings) || (before.is_none() && *settings == AppSettings::default()) {
            return Ok(false);
        }
        let raw = matrix_sdk::ruma::serde::Raw::new(&Content { apps: apps.clone() })?.cast_unchecked();
        client.account().set_account_data_raw(GlobalAccountDataEventType::from(EVENT_TYPE), raw).await?;
        *self.written.lock().unwrap() = Some((apps, Instant::now()));
        Ok(true)
    }

    /// The app `room_id` belongs to, as the list last found.
    pub fn app_of(&self, room_id: &str) -> Option<String> {
        self.rooms.lock().unwrap().get(room_id).cloned()
    }

    /// The chats whose app keeps reading private, and those whose app
    /// keeps typing private; for [`crate::privacy::Privacy`].
    pub fn kept_private(&self, apps: &Apps) -> (BTreeSet<String>, BTreeSet<String>) {
        let rooms = self.rooms.lock().unwrap();
        let off = |on: fn(&AppSettings) -> bool| {
            rooms.iter().filter(|(_, app)| apps.get(*app).is_some_and(|s| !on(s))).map(|(r, _)| r.clone()).collect()
        };
        (off(|s| s.read_receipts), off(|s| s.typing))
    }

    /// Before the list is built from `rooms`: an app hidden from the rail
    /// has its spaces left out, so its chats go to Home and Direct
    /// Messages. Notes which app each chat belongs to.
    pub fn before_list(&self, apps: &Apps, rooms: &mut [RoomSnapshot]) {
        let found = chats_of(apps, rooms);
        let hidden: BTreeSet<&str> =
            apps.values().filter(|s| !s.rail).flat_map(|s| s.spaces.iter().map(String::as_str)).collect();
        for room in rooms.iter_mut().filter(|r| hidden.contains(r.room_id.as_str())) {
            room.joined = false;
        }
        *self.rooms.lock().unwrap() = found;
    }

    /// After: the DMs an app keeps out of Direct Messages leave it (they're
    /// in the app's place on the rail), and the list says which chats are
    /// whose.
    pub fn after_list(&self, apps: &Apps, list: &mut ServerList) {
        let rooms = self.rooms.lock().unwrap();
        list.direct_messages.retain(|dm| {
            let Some(app) = rooms.get(&dm.room_id) else { return true };
            let settings = apps.get(app).cloned().unwrap_or_default();
            match settings.in_dms(app) {
                InDms::All => true,
                InDms::None => dm.pinned,
                InDms::Picked => dm.pinned || settings.picked.contains(&dm.room_id),
            }
        });
        list.app_chats = rooms.iter().map(|(room, app)| (room.clone(), app.clone())).collect();
    }
}

/// Each chat in an app's spaces (and spaces in them), by app.
fn chats_of(apps: &Apps, rooms: &[RoomSnapshot]) -> BTreeMap<String, String> {
    let by_id: BTreeMap<&str, &RoomSnapshot> = rooms.iter().map(|r| (r.room_id.as_str(), r)).collect();
    let mut found = BTreeMap::new();
    for (app, settings) in apps {
        let mut queue: Vec<&str> = settings.spaces.iter().map(String::as_str).collect();
        let mut seen = BTreeSet::new();
        while let Some(space) = queue.pop() {
            if !seen.insert(space) {
                continue;
            }
            let Some(room) = by_id.get(space) else { continue };
            for child in &room.children {
                queue.push(child.room_id.as_str());
                if by_id.get(child.room_id.as_str()).is_some_and(|c| c.kind != RoomKind::Space) {
                    found.insert(child.room_id.clone(), app.clone());
                }
            }
        }
    }
    found
}

async fn stored(client: &Client) -> Apps {
    let Ok(Some(raw)) = client.account().account_data_raw(GlobalAccountDataEventType::from(EVENT_TYPE)).await else {
        return Apps::new();
    };
    serde_json::from_str::<Content>(raw.json().get()).map(|c| c.apps).unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::snapshot::RoomSummary;
    use miscord_model::spaces::ChildLink;

    fn room(id: &str, children: &[&str]) -> RoomSnapshot {
        RoomSnapshot {
            room_id: id.into(),
            kind: if children.is_empty() { RoomKind::Text } else { RoomKind::Space },
            joined: true,
            children: children.iter().map(|c| ChildLink { room_id: (*c).into(), ..Default::default() }).collect(),
            ..Default::default()
        }
    }

    fn dm(id: &str, pinned: bool) -> RoomSummary {
        RoomSummary {
            room_id: id.into(),
            name: None,
            avatar_url: None,
            unread: Default::default(),
            notify: Default::default(),
            last_message: None,
            member_count: 2,
            dm_partner: None,
            pinned,
            moved_to: None,
        }
    }

    fn apps(gmessages: AppSettings) -> Apps {
        Apps::from([
            ("gmessages".into(), AppSettings { spaces: vec!["!gm".into()], ..gmessages }),
            ("whatsapp".into(), AppSettings { spaces: vec!["!wa".into()], ..Default::default() }),
        ])
    }

    fn rooms() -> Vec<RoomSnapshot> {
        vec![
            room("!gm", &["!text1", "!text2", "!text3"]),
            room("!wa", &["!chat"]),
            room("!text1", &[]),
            room("!text2", &[]),
            room("!text3", &[]),
            room("!chat", &[]),
            room("!friend", &[]),
        ]
    }

    fn dms_after(settings: AppSettings) -> Vec<String> {
        let apps = apps(settings);
        let chat_apps = ChatApps::default();
        chat_apps.before_list(&apps, &mut rooms());
        let mut list = ServerList {
            direct_messages: vec![
                dm("!text1", false),
                dm("!text2", true),
                dm("!text3", false),
                dm("!chat", false),
                dm("!friend", false),
            ],
            ..Default::default()
        };
        chat_apps.after_list(&apps, &mut list);
        list.direct_messages.into_iter().map(|d| d.room_id).collect()
    }

    #[test]
    fn google_messages_texts_stay_out_of_dms_unless_pinned_picked_or_chosen() {
        assert_eq!(dms_after(AppSettings::default()), ["!text2", "!chat", "!friend"]);
        let picked =
            AppSettings { chosen_dms: Some(InDms::Picked), picked: vec!["!text3".into()], ..Default::default() };
        assert_eq!(dms_after(picked), ["!text2", "!text3", "!chat", "!friend"]);
        let all = AppSettings { chosen_dms: Some(InDms::All), ..Default::default() };
        assert_eq!(dms_after(all), ["!text1", "!text2", "!text3", "!chat", "!friend"]);
    }

    #[test]
    fn an_app_off_the_rail_has_its_space_left_out_and_every_chat_in_dms() {
        let hidden = AppSettings { rail: false, chosen_dms: Some(InDms::None), ..Default::default() };
        assert_eq!(dms_after(hidden.clone()), ["!text1", "!text2", "!text3", "!chat", "!friend"]);
        let mut rooms = rooms();
        ChatApps::default().before_list(&apps(hidden), &mut rooms);
        assert!(!rooms[0].joined, "Google Messages' space");
        assert!(rooms[1].joined, "WhatsApp's");
    }

    #[test]
    fn reading_and_typing_follow_the_chats_app() {
        let apps = apps(AppSettings { read_receipts: false, typing: false, ..Default::default() });
        let chat_apps = ChatApps::default();
        chat_apps.before_list(&apps, &mut rooms());
        assert_eq!(chat_apps.app_of("!text1").as_deref(), Some("gmessages"));
        assert!(chat_apps.app_of("!friend").is_none());
        let (receipts, typing) = chat_apps.kept_private(&apps);
        let texts = BTreeSet::from(["!text1".to_owned(), "!text2".into(), "!text3".into()]);
        assert_eq!((receipts, typing), (texts.clone(), texts));
    }

    #[test]
    fn settings_missing_fields_are_the_defaults() {
        let content: Content = serde_json::from_str(r#"{"apps":{"gmessages":{"spaces":["!gm"]}}}"#).unwrap();
        let settings = &content.apps["gmessages"];
        assert_eq!(settings.in_dms("gmessages"), InDms::None);
        assert!(settings.rail && settings.read_receipts && settings.typing);
        assert_eq!(AppSettings::default().in_dms("whatsapp"), InDms::All);
    }
}
