//! Stage channels, as Discord's: a voice channel where a few speak and the
//! rest listen. Who's on stage is the channel's `com.miscord.stage` state
//! (`speakers`, user ids), which only moderators (whoever may send that
//! state, as the server's roles give it) change; everyone else joins as
//! the audience, their microphone held off, and raises a hand to ask to
//! speak (the call's own raised hands). A moderator brings them up or
//! sends them back, and may step up themselves.
//!
//! A channel is a stage by a mark on its server's link to it
//! (`com.miscord.stage`), so it's listed as one before it's opened. Our
//! own state never comes with sliding sync, so the speakers are fetched
//! on joining, again whenever a moderator says they changed (a LiveKit
//! data message on [`TOPIC`], carrying nothing but the nudge), and every
//! [`REFRESH`] in case a nudge went astray.
//!
//! Matrix can't stop someone sending sound: LiveKit lets anyone in the
//! call publish. Miscord holds its own audience's microphones off, as
//! Discord's app does.

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use livekit::DataPacket;
use livekit::prelude::RoomEvent;
use matrix_sdk::Room;
use matrix_sdk::ruma::events::StateEventType;
use serde_json::Value;
use tokio::sync::broadcast;

use crate::servers::{Content, fetched_content};
use crate::session::{Error, Result};

/// The channel's state saying who's on stage.
pub const EVENT: &str = "com.miscord.stage";

/// The data messages saying the speakers changed.
pub const TOPIC: &str = "com.miscord.stage";

/// How often the speakers are fetched again anyway.
const REFRESH: Duration = Duration::from_secs(30);

/// The most speakers kept: a stage, not a call.
const MOST_SPEAKERS: usize = 50;

/// A stage's speakers, and whether we may change them.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Stage {
    /// User ids on stage.
    pub speakers: Vec<String>,
    /// We may bring people up and send them back.
    pub moderator: bool,
}

impl Stage {
    /// Whether `user` is on stage.
    pub fn may_speak(&self, user: &str) -> bool {
        self.speakers.iter().any(|s| s == user)
    }
}

/// Whether `room` is a stage channel: a server it's in marks its link so.
pub async fn is_stage(room: &Room) -> bool {
    let id = room.room_id().as_str();
    for space in room.client().joined_rooms().into_iter().filter(|r| r.is_space()) {
        if crate::snapshot::children(&space).await.iter().any(|l| l.room_id == id && l.stage) {
            return true;
        }
    }
    false
}

/// The speakers in `content`, as the state has them: user ids, each once.
fn speakers_in(content: &Content) -> Vec<String> {
    let mut speakers: Vec<String> = Vec::new();
    for s in content.get("speakers").and_then(Value::as_array).into_iter().flatten() {
        if let Some(s) = s.as_str()
            && matrix_sdk::ruma::UserId::parse(s).is_ok()
            && !speakers.iter().any(|k| k == s)
        {
            speakers.push(s.to_owned());
        }
        if speakers.len() == MOST_SPEAKERS {
            break;
        }
    }
    speakers
}

/// Whether we may change `room`'s speakers.
async fn moderator(room: &Room) -> bool {
    let Some(me) = room.client().user_id().map(ToOwned::to_owned) else { return false };
    room.power_levels().await.is_ok_and(|levels| levels.user_can_send_state(&me, StateEventType::from(EVENT)))
}

/// `room`'s stage as it stands: its speakers, fetched.
pub async fn load(room: &Room) -> Stage {
    let content = fetched_content(&room.client(), room.room_id(), EVENT).await.unwrap_or_default();
    Stage { speakers: speakers_in(&content), moderator: moderator(room).await }
}

/// Puts `user` on `room`'s stage or takes them off it, keeping only the
/// others still `present` (user ids in the call), so the list doesn't
/// fill with people long gone.
pub async fn set_speaker(room: &Room, user: &str, on: bool, present: &[String]) -> Result<Vec<String>> {
    if matrix_sdk::ruma::UserId::parse(user).is_err() {
        return Err(Error::Invalid(format!("{user} isn't someone")));
    }
    let content = fetched_content(&room.client(), room.room_id(), EVENT).await.unwrap_or_default();
    let mut speakers: Vec<String> =
        speakers_in(&content).into_iter().filter(|s| s != user && present.iter().any(|p| p == s)).collect();
    if on {
        speakers.push(user.to_owned());
    }
    speakers.truncate(MOST_SPEAKERS);
    let mut content = content;
    content.insert("speakers".into(), speakers.clone().into());
    room.send_state_event_raw(EVENT, "", Value::Object(content)).await?;
    Ok(speakers)
}

/// Keeps `stage` current for the call in `room` while it lasts: whether
/// it's a stage at all, and its speakers, fetched on start, on a
/// moderator's nudge, and every [`REFRESH`].
pub(crate) async fn follow(
    room: Room,
    mut events: broadcast::Receiver<RoomEvent>,
    stage: Arc<Mutex<Option<Stage>>>,
    stage_channel: Arc<AtomicBool>,
) {
    loop {
        let is = is_stage(&room).await;
        let now = if is { Some(load(&room).await) } else { None };
        *stage.lock().unwrap() = now;
        stage_channel.store(is, Ordering::SeqCst);
        let wait = tokio::time::sleep(REFRESH);
        tokio::pin!(wait);
        loop {
            tokio::select! {
                () = &mut wait => break,
                event = events.recv() => match event {
                    Ok(RoomEvent::DataReceived { topic: Some(topic), .. }) if topic == TOPIC => break,
                    Ok(_) | Err(broadcast::error::RecvError::Lagged(_)) => {}
                    Err(broadcast::error::RecvError::Closed) => return,
                },
            }
        }
    }
}

impl crate::calls::Call {
    /// The stage, when the call's channel is one.
    pub fn stage(&self) -> Option<Stage> {
        self.stage_now().lock().unwrap().clone()
    }

    /// Brings `user` up on stage, or sends them back to the audience, and
    /// tells everyone in the call to look again. Moderators only.
    pub async fn set_speaker(&self, user: &str, on: bool) -> Result<()> {
        let mut present: Vec<String> =
            self.participants().into_iter().map(|p| crate::audio::user_of(&p.identity).to_owned()).collect();
        if let Some(me) = self.room().client().user_id() {
            present.push(me.to_string());
        }
        let speakers = set_speaker(self.room(), user, on, &present).await?;
        if let Some(stage) = self.stage_now().lock().unwrap().as_mut() {
            stage.speakers = speakers;
        }
        self.livekit()
            .local_participant()
            .publish_data(DataPacket {
                payload: b"{}".to_vec(),
                topic: Some(TOPIC.to_owned()),
                reliable: true,
                destination_identities: Vec::new(),
            })
            .await
            .map_err(|e| Error::Media(format!("telling the stage: {e}")))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn speakers_are_people_each_once() {
        let content: Content = serde_json::from_value(serde_json::json!({
            "speakers": ["@a:x", "not someone", "@b:x", "@a:x", 7]
        }))
        .unwrap();
        assert_eq!(speakers_in(&content), vec!["@a:x".to_owned(), "@b:x".to_owned()]);
        assert!(speakers_in(&Content::new()).is_empty());
        let stage = Stage { speakers: speakers_in(&content), moderator: false };
        assert!(stage.may_speak("@b:x"));
        assert!(!stage.may_speak("@c:x"));
    }
}
