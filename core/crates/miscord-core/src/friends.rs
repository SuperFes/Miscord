//! Friends, as Discord has them. Matrix has none of its own, so it's ours:
//! each of two people in a one-to-one DM says whether they want to be
//! friends with an event in it (`com.miscord.friend`, the state key their
//! user ID, `{"want", "at"}`), and both saying so makes them friends. One
//! saying so is a request the other sees; saying no later, from either
//! side, ends it for both, as Discord's removing a friend does.
//!
//! A request to someone without a DM starts one, its invite marked as a
//! friend request (`com.miscord.friend_request` on the invite), so it shows
//! as one before it's accepted. Our own side is also kept in the account
//! (`com.miscord.friends`), so every device of ours knows it at once, and
//! knows which DM it's in.

use std::collections::BTreeMap;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use matrix_sdk::Client;
use matrix_sdk::Room;
use matrix_sdk::ruma::events::GlobalAccountDataEventType;
use matrix_sdk::ruma::{OwnedUserId, UserId};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use crate::room_state::RoomState;
use crate::session::Result;
use crate::snapshot::ServerList;

/// Each one's say in a DM.
pub const EVENT: &str = "com.miscord.friend";
/// Ours, in the account.
pub const LIST: &str = "com.miscord.friends";
/// On an invite: it's a friend request.
pub const REQUEST_FIELD: &str = "com.miscord.friend_request";

/// How long our own change wins over what the store says, while waiting
/// for sync to bring it back.
const WRITE_WINS_FOR: Duration = Duration::from_secs(30);

/// One side's say: whether they want to be friends, and since when (ms).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct Mark {
    pub want: bool,
    #[serde(default)]
    pub at: u64,
}

/// Ours about someone, and the DM it's said in.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Ours {
    pub want: bool,
    #[serde(default)]
    pub at: u64,
    pub room: String,
}

impl Ours {
    fn mark(&self) -> Mark {
        Mark {
            want: self.want,
            at: self.at,
        }
    }
}

#[derive(Debug, Default, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct List {
    #[serde(default)]
    pub people: BTreeMap<String, Ours>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
pub enum Standing {
    Friends,
    /// We asked; they haven't answered.
    Sent,
    /// They asked; we haven't answered.
    Received,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Friend {
    pub user_id: String,
    pub room_id: String,
    pub standing: Standing,
    /// Since when (ms): the later of the two for friends.
    pub since: u64,
}

/// Where two people stand from `mine` and `theirs`. A no newer than the
/// other's yes ends it: declined, cancelled or removed.
pub fn standing(mine: Option<Mark>, theirs: Option<Mark>) -> Option<(Standing, u64)> {
    let yes = |m: Option<Mark>| m.filter(|m| m.want);
    let no_since = |m: Option<Mark>, since: u64| m.is_some_and(|m| !m.want && m.at >= since);
    match (yes(mine), yes(theirs)) {
        (Some(a), Some(b)) => Some((Standing::Friends, a.at.max(b.at))),
        (Some(a), None) if !no_since(theirs, a.at) => Some((Standing::Sent, a.at)),
        (None, Some(b)) if !no_since(mine, b.at) => Some((Standing::Received, b.at)),
        _ => None,
    }
}

/// What someone's event in a DM says, if it's theirs.
pub fn mark_of(event: &Value, user_id: &str) -> Option<Mark> {
    if event["state_key"].as_str() != Some(user_id) {
        return None;
    }
    // Fetched from a homeserver that sends content alone, the sender isn't
    // known; in a DM only the two of us can set it anyway.
    if let Some(sender) = event["sender"].as_str()
        && sender != user_id
    {
        return None;
    }
    serde_json::from_value(event["content"].clone()).ok()
}

/// Whether an invite's own member event marks it a friend request.
pub fn invite_is_request(member_event: &Value) -> bool {
    member_event["content"][REQUEST_FIELD].as_bool() == Some(true)
}

/// Everyone we're friends with or have a request with, from the DMs in
/// `list`, ours from `ours` and theirs from `state`. One per person: the
/// DM ours names, or else the furthest along.
pub fn friends(client: &Client, state: &Arc<RoomState>, me: &str, ours: &List, list: &ServerList) -> Vec<Friend> {
    let dms: Vec<(&str, &str)> = list
        .direct_messages
        .iter()
        .chain(&list.closed_direct_messages)
        .filter_map(|dm| Some((dm.room_id.as_str(), dm.dm_partner.as_deref()?)))
        .filter(|(_, partner)| *partner != me)
        .collect();
    let theirs = state.wanted(client, dms.iter().copied(), EVENT);
    let mut by_person: BTreeMap<&str, (bool, Friend)> = BTreeMap::new();
    for ((room, partner), event) in dms.into_iter().zip(theirs) {
        let named = ours.people.get(partner).filter(|o| o.room == room);
        let mine = named.map(Ours::mark);
        let theirs = event.as_ref().and_then(|e| mark_of(e, partner));
        let Some((standing, since)) = standing(mine, theirs) else {
            continue;
        };
        let friend = Friend {
            user_id: partner.to_owned(),
            room_id: room.to_owned(),
            standing,
            since,
        };
        let rank = |f: &Friend, named: bool| (named, f.standing == Standing::Friends, f.standing == Standing::Received);
        match by_person.get(partner) {
            Some((was_named, was)) if rank(was, *was_named) >= rank(&friend, named.is_some()) => {}
            _ => {
                by_person.insert(partner, (named.is_some(), friend));
            }
        }
    }
    let mut all: Vec<Friend> = by_person.into_values().map(|(_, f)| f).collect();
    all.sort_by_key(|f| std::cmp::Reverse(f.since));
    all
}

/// Ours in the account, plus our latest change until sync confirms it.
#[derive(Default)]
pub struct Friends {
    written: Mutex<Option<(List, Instant)>>,
}

impl Friends {
    pub async fn get(&self, client: &Client) -> List {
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

    /// Says whether we want to be friends with `user` in `room`, there and
    /// in the account.
    pub async fn say(&self, client: &Client, state: &RoomState, room: &Room, user: &str, want: bool) -> Result<()> {
        let me = client.user_id().ok_or(crate::session::Error::NotLoggedIn)?.to_owned();
        let mark = Mark {
            want,
            at: crate::activity::now_ms(),
        };
        let content = serde_json::to_value(mark)?;
        room.send_state_event_raw(EVENT, me.as_str(), content.clone()).await?;
        state.wrote(room.room_id().as_str(), EVENT, me.as_str(), me.as_str(), content);
        let mut list: List = serde_json::from_value(crate::notes::account_json(client, LIST).await).unwrap_or_default();
        list.people.insert(
            user.to_owned(),
            Ours {
                want,
                at: mark.at,
                room: room.room_id().to_string(),
            },
        );
        let raw = matrix_sdk::ruma::serde::Raw::new(&list)?.cast_unchecked();
        client
            .account()
            .set_account_data_raw(GlobalAccountDataEventType::from(LIST), raw)
            .await?;
        *self.written.lock().unwrap() = Some((list, Instant::now()));
        Ok(())
    }
}

async fn stored(client: &Client) -> List {
    let Ok(Some(raw)) = client
        .account()
        .account_data_raw(GlobalAccountDataEventType::from(LIST))
        .await
    else {
        return List::default();
    };
    serde_json::from_str(raw.json().get()).unwrap_or_default()
}

/// A new DM with `user` for a friend request: ours said in it from the
/// start, and them invited with the invite marked as one.
pub async fn start_dm_for(client: &Client, user: &UserId) -> Result<Room> {
    use matrix_sdk::ruma::api::client::room::create_room::v3::{Request, RoomPreset};
    use matrix_sdk::ruma::events::InitialStateEvent;
    use matrix_sdk::ruma::events::room::encryption::RoomEncryptionEventContent;
    let mut request = Request::new();
    request.is_direct = true;
    request.preset = Some(RoomPreset::TrustedPrivateChat);
    request.initial_state = vec![
        InitialStateEvent::with_empty_state_key(RoomEncryptionEventContent::with_recommended_defaults()).to_raw_any(),
    ];
    let room = client.create_room(request).await?;
    client.account().mark_as_dm(room.room_id(), &[user.to_owned()]).await?;
    // As high as us, which the preset gives only whoever's invited with
    // the room: they're invited after, to mark the invite.
    let mut levels: Value = {
        use matrix_sdk::ruma::api::client::state::get_state_event_for_key::v3::Request;
        let request = Request::new(room.room_id().to_owned(), "m.room.power_levels".into(), String::new());
        serde_json::from_str(client.send(request).await?.event_or_content.get())?
    };
    levels["users"][user.as_str()] = json!(100);
    room.send_state_event_raw("m.room.power_levels", "", levels).await?;
    invite(&room, user).await?;
    Ok(room)
}

/// Invites `user` to `room` with the invite marked as a friend request.
/// A homeserver that won't take an invite so falls back to a plain one,
/// which shows as a request once it's accepted.
pub async fn invite(room: &Room, user: &UserId) -> Result<()> {
    let content = json!({ "membership": "invite", "is_direct": true, REQUEST_FIELD: true });
    if let Err(e) = room.send_state_event_raw("m.room.member", user.as_str(), content).await {
        tracing::debug!("couldn't invite marked as a friend request: {e}");
        room.invite_user_by_id(user).await?;
    }
    Ok(())
}

/// Whether `user` is in `room` or invited to it.
pub async fn present(room: &Room, user: &OwnedUserId) -> bool {
    use matrix_sdk::ruma::events::room::member::MembershipState;
    room.get_member_no_sync(user)
        .await
        .ok()
        .flatten()
        .is_some_and(|m| matches!(m.membership(), MembershipState::Join | MembershipState::Invite))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn yes(at: u64) -> Option<Mark> {
        Some(Mark { want: true, at })
    }
    fn no(at: u64) -> Option<Mark> {
        Some(Mark { want: false, at })
    }

    #[test]
    fn both_saying_yes_are_friends() {
        assert_eq!(standing(yes(1), yes(5)), Some((Standing::Friends, 5)));
        assert_eq!(standing(yes(1), None), Some((Standing::Sent, 1)));
        assert_eq!(standing(None, yes(2)), Some((Standing::Received, 2)));
        assert_eq!(standing(None, None), None);
    }

    #[test]
    fn a_later_no_ends_it_for_both() {
        // They declined, or removed us: gone on our side too.
        assert_eq!(standing(yes(1), no(2)), None);
        // We said no once, and they ask again since.
        assert_eq!(standing(no(1), yes(2)), Some((Standing::Received, 2)));
        // We declined their ask.
        assert_eq!(standing(no(3), yes(2)), None);
        // An old no of theirs doesn't stop asking again.
        assert_eq!(standing(yes(4), no(2)), Some((Standing::Sent, 4)));
    }

    #[test]
    fn only_their_own_event_counts() {
        let event = |sender: &str, key: &str| json!({ "type": EVENT, "sender": sender, "state_key": key, "content": { "want": true, "at": 7 } });
        assert_eq!(mark_of(&event("@b:x", "@b:x"), "@b:x"), yes(7));
        assert_eq!(mark_of(&event("@a:x", "@b:x"), "@b:x"), None);
        assert_eq!(mark_of(&event("@b:x", "@a:x"), "@b:x"), None);
        let content_only = json!({ "type": EVENT, "state_key": "@b:x", "content": { "want": true, "at": 7 } });
        assert_eq!(mark_of(&content_only, "@b:x"), yes(7));
    }

    #[test]
    fn invites_marked_as_requests() {
        assert!(invite_is_request(
            &json!({ "content": { "membership": "invite", REQUEST_FIELD: true } })
        ));
        assert!(!invite_is_request(&json!({ "content": { "membership": "invite" } })));
    }
}
