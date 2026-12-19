//! Checklists, as Telegram's: a message of items that anyone in the room,
//! or only its sender, can tick.
//!
//! The checklist is an `m.room.message` whose body lists its items as
//! Markdown task-list lines (`- [ ] milk`), so other apps show a list, and
//! whose [`FIELD`] has its title, items and who may tick. No MSC has
//! checklists. A tick is a [`TICK`] event referencing it (`m.reference`, as
//! a poll's answers do) with `{"items": {"<id>": true}}`; an item's latest
//! word from someone who may tick it stands.

use std::collections::HashMap;

use matrix_sdk::Room;
use matrix_sdk::ruma::OwnedEventId;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use crate::session::{Error, Result};

/// In a checklist's content: `{"title", "items": [{"id", "text"}], "anyone"}`.
pub const FIELD: &str = "com.miscord.checklist";

/// A tick or untick, referencing the checklist.
pub const TICK: &str = "com.miscord.checklist.tick";

/// Telegram's limits.
pub const MAX_ITEMS: usize = 30;
pub const MAX_TITLE_CHARS: usize = 255;
pub const MAX_ITEM_CHARS: usize = 100;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Item {
    pub id: String,
    pub text: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Checklist {
    pub title: String,
    pub items: Vec<Item>,
    /// Anyone in the room may tick, not only the sender.
    #[serde(default)]
    pub anyone: bool,
}

/// Where an item stands: ticked or not, and by whom when.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Tick {
    pub item: String,
    pub done: bool,
    pub by: String,
    pub at_ms: u64,
}

/// The checklist a message's content is, tidied; `None` if it's none.
pub fn of(content: &Value) -> Option<Checklist> {
    let mut list: Checklist = serde_json::from_value(content.get(FIELD)?.clone()).ok()?;
    list.title = list.title.trim().chars().take(MAX_TITLE_CHARS).collect();
    let mut seen = std::collections::HashSet::new();
    list.items
        .retain(|i| !i.id.is_empty() && !i.text.trim().is_empty() && seen.insert(i.id.clone()));
    list.items.truncate(MAX_ITEMS);
    for item in &mut list.items {
        item.text = item.text.trim().chars().take(MAX_ITEM_CHARS).collect();
    }
    (!list.items.is_empty()).then_some(list)
}

/// A new checklist's message content.
pub fn content(title: &str, items: &[String], anyone: bool) -> Result<Value> {
    let title = title.trim();
    if title.is_empty() {
        return Err(Error::Invalid("A checklist needs a title.".into()));
    }
    let items: Vec<Item> = items
        .iter()
        .map(|t| t.trim())
        .filter(|t| !t.is_empty())
        .enumerate()
        .map(|(n, t)| Item {
            id: (n + 1).to_string(),
            text: t.chars().take(MAX_ITEM_CHARS).collect(),
        })
        .collect();
    if items.is_empty() {
        return Err(Error::Invalid("A checklist needs an item.".into()));
    }
    if items.len() > MAX_ITEMS {
        return Err(Error::Invalid(format!("A checklist has at most {MAX_ITEMS} items.")));
    }
    let title: String = title.chars().take(MAX_TITLE_CHARS).collect();
    content_of(&Checklist { title, items, anyone })
}

/// `list` as message content: a task list for other apps, and [`FIELD`].
fn content_of(list: &Checklist) -> Result<Value> {
    let mut markdown = format!("**{}**\n", crate::forum::escape(&list.title));
    for item in &list.items {
        markdown.push_str(&format!("\n- [ ] {}", crate::forum::escape(&item.text)));
    }
    use matrix_sdk::ruma::events::room::message::{MessageType, RoomMessageEventContent};
    let (text, mentions) = crate::compose::Draft::from(markdown.as_str()).content();
    let message = RoomMessageEventContent::new(MessageType::Text(text)).add_mentions(mentions);
    let mut content = serde_json::to_value(&message)?;
    content[FIELD] = serde_json::to_value(list)?;
    Ok(content)
}

/// The edit that adds `items` to the checklist `event_id`, `list` as it
/// stands: the new ones after the rest, with IDs of their own, so ticks
/// already given keep to their items.
pub fn added_content(event_id: &str, list: &Checklist, items: &[String]) -> Result<Value> {
    let mut list = list.clone();
    let next = list.items.iter().filter_map(|i| i.id.parse::<u64>().ok()).max().unwrap_or(0) + 1;
    let before = list.items.len();
    let texts = items.iter().map(|t| t.trim()).filter(|t| !t.is_empty());
    for (id, text) in (next..).zip(texts) {
        list.items.push(Item { id: id.to_string(), text: text.chars().take(MAX_ITEM_CHARS).collect() });
    }
    if list.items.len() == before {
        return Err(Error::Invalid("A checklist needs an item.".into()));
    }
    if list.items.len() > MAX_ITEMS {
        return Err(Error::Invalid(format!("A checklist has at most {MAX_ITEMS} items.")));
    }
    let new = content_of(&list)?;
    let mut content = new.clone();
    content["body"] = json!(format!("* {}", new["body"].as_str().unwrap_or_default()));
    if let Some(html) = new["formatted_body"].as_str() {
        content["formatted_body"] = json!(format!("* {html}"));
    }
    content["m.new_content"] = new;
    content["m.relates_to"] = json!({ "rel_type": "m.replace", "event_id": event_id });
    Ok(content)
}

/// Adds `items` to the end of the checklist `event_id`, which only its
/// sender can: it's an edit.
pub async fn add(room: &Room, event_id: &str, items: &[String]) -> Result<()> {
    let id = OwnedEventId::try_from(event_id)?;
    let (list, sender) = load(room, &id).await?;
    if sender != room.own_user_id().as_str() {
        return Err(Error::Invalid("Only who sent this checklist can add to it.".into()));
    }
    room.send_raw("m.room.message", added_content(event_id, &list, items)?)
        .await
        .map_err(|e| Error::Timeline(e.to_string()))?;
    Ok(())
}

/// A tick's content: `done` for `items` of the checklist `event_id`.
pub fn tick_content(event_id: &str, items: &[String], done: bool) -> Value {
    let items: serde_json::Map<String, Value> = items.iter().map(|i| (i.clone(), done.into())).collect();
    json!({
        "m.relates_to": { "rel_type": "m.reference", "event_id": event_id },
        "items": items,
    })
}

/// Where each item stands after `events` (raw ticks, any order): each
/// item's latest word from someone who may tick it. `sender` sent the
/// checklist; unless anyone may, only theirs count.
pub fn standing(list: &Checklist, sender: &str, events: &[Value]) -> Vec<Tick> {
    let mut latest: HashMap<&str, Tick> = HashMap::new();
    for event in events {
        if event["type"] != TICK {
            continue;
        }
        let (Some(by), Some(at_ms)) = (event["sender"].as_str(), event["origin_server_ts"].as_u64()) else {
            continue;
        };
        if !list.anyone && by != sender {
            continue;
        }
        let Some(items) = event["content"]["items"].as_object() else {
            continue;
        };
        for item in &list.items {
            let Some(done) = items.get(&item.id).and_then(Value::as_bool) else {
                continue;
            };
            if latest.get(item.id.as_str()).is_none_or(|t| t.at_ms <= at_ms) {
                latest.insert(
                    &item.id,
                    Tick {
                        item: item.id.clone(),
                        done,
                        by: by.to_owned(),
                        at_ms,
                    },
                );
            }
        }
    }
    list.items.iter().filter_map(|i| latest.remove(i.id.as_str())).collect()
}

/// The checklist `event_id` is, with its sender: its latest edit's, if it's
/// been edited.
pub(crate) async fn load(room: &Room, event_id: &OwnedEventId) -> Result<(Checklist, String)> {
    use matrix_sdk::ruma::events::relation::RelationType;
    let (event, edits) = room
        .load_or_fetch_event_with_relations(event_id, Some(vec![RelationType::Replacement]), None)
        .await?;
    let json: Value = serde_json::from_str(event.raw().json().get())?;
    let sender = json["sender"].as_str().unwrap_or_default().to_owned();
    let newest = edits
        .iter()
        .filter_map(|e| serde_json::from_str::<Value>(e.raw().json().get()).ok())
        .filter(|e| e["sender"] == sender.as_str())
        .max_by_key(|e| e["origin_server_ts"].as_u64())
        .map(|mut e| e["content"]["m.new_content"].take());
    let list = newest
        .as_ref()
        .and_then(of)
        .or_else(|| of(&json["content"]))
        .ok_or_else(|| Error::Invalid("That message isn't a checklist.".into()))?;
    Ok((list, sender))
}

/// What references `event_id` (a checklist's ticks, a group's joins),
/// asked of the homeserver: the timeline doesn't gather them.
pub(crate) async fn references(room: &Room, event_id: &OwnedEventId) -> Result<Vec<Value>> {
    use matrix_sdk::room::{IncludeRelations, RelationsOptions};
    use matrix_sdk::ruma::UInt;
    use matrix_sdk::ruma::events::relation::RelationType;
    let mut events = Vec::new();
    let mut from = None;
    // A thousand at most.
    for _ in 0..10 {
        let options = RelationsOptions {
            from: from.take(),
            limit: Some(UInt::from(100u32)),
            include_relations: IncludeRelations::RelationsOfType(RelationType::Reference),
            ..Default::default()
        };
        let page = room.relations(event_id.clone(), options).await?;
        events.extend(
            page.chunk
                .iter()
                .filter_map(|e| serde_json::from_str::<Value>(e.raw().json().get()).ok()),
        );
        match page.next_batch_token {
            Some(token) => from = Some(token),
            None => break,
        }
    }
    Ok(events)
}

/// Where the checklist `event_id`'s items stand.
pub async fn ticks(room: &Room, event_id: &str) -> Result<Vec<Tick>> {
    let event_id = OwnedEventId::try_from(event_id)?;
    let (list, sender) = load(room, &event_id).await?;
    Ok(standing(&list, &sender, &references(room, &event_id).await?))
}

/// Ticks (`done`) or unticks `items` of the checklist `event_id`, if we may.
pub async fn tick(room: &Room, event_id: &str, items: &[String], done: bool) -> Result<()> {
    let id = OwnedEventId::try_from(event_id)?;
    let (list, sender) = load(room, &id).await?;
    if !list.anyone && sender != room.own_user_id().as_str() {
        return Err(Error::Invalid("Only who sent this checklist can tick it.".into()));
    }
    room.send_raw(TICK, tick_content(event_id, items, done))
        .await
        .map_err(|e| Error::Timeline(e.to_string()))?;
    Ok(())
}

/// The room and message a raw sync event changes, if it's a checklist's
/// tick or a group's join, or may be: a reference still encrypted shows
/// what it refers to, not its type.
pub fn ticked(room_id: &str, json: &str) -> Option<(String, String)> {
    let ours = json.contains(TICK) || json.contains(crate::lfg::JOIN);
    if !ours && !(json.contains("m.room.encrypted") && json.contains("m.reference")) {
        return None;
    }
    let event: Value = serde_json::from_str(json).ok()?;
    let maybe = event["type"] == "m.room.encrypted" && event["content"]["m.relates_to"]["rel_type"] == "m.reference";
    if event["type"] != TICK && event["type"] != crate::lfg::JOIN && !maybe {
        return None;
    }
    let target = event["content"]["m.relates_to"]["event_id"].as_str()?;
    Some((room_id.to_owned(), target.to_owned()))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tick_event(by: &str, at: u64, items: Value) -> Value {
        json!({"type": TICK, "sender": by, "origin_server_ts": at,
               "content": {"m.relates_to": {"rel_type": "m.reference", "event_id": "$list"}, "items": items}})
    }

    #[test]
    fn a_checklist_goes_out_as_a_task_list_and_comes_back() {
        let content = content(
            " Game night ",
            &["Snacks".into(), "  ".into(), "Dice *d20*".into()],
            true,
        )
        .unwrap();
        assert_eq!(content["body"], "**Game night**\n\n- [ ] Snacks\n- [ ] Dice \\*d20\\*");
        let list = of(&content).unwrap();
        assert_eq!(list.title, "Game night");
        assert_eq!(
            list.items,
            [
                Item {
                    id: "1".into(),
                    text: "Snacks".into()
                },
                Item {
                    id: "2".into(),
                    text: "Dice *d20*".into()
                }
            ]
        );
        assert!(list.anyone);
        assert!(super::content("", &["a".into()], false).is_err());
        assert!(super::content("t", &[" ".into()], false).is_err());
        assert!(of(&json!({"body": "hi"})).is_none());
    }

    #[test]
    fn the_latest_word_from_who_may_stands() {
        let list = Checklist {
            title: "t".into(),
            items: vec![
                Item {
                    id: "1".into(),
                    text: "a".into(),
                },
                Item {
                    id: "2".into(),
                    text: "b".into(),
                },
            ],
            anyone: false,
        };
        let events = [
            tick_event("@me:x", 20, json!({"1": false})),
            tick_event("@me:x", 10, json!({"1": true, "2": true})),
            tick_event("@other:x", 30, json!({"2": false})),
            json!({"type": "m.reaction", "sender": "@me:x", "origin_server_ts": 40}),
        ];
        let only_mine = standing(&list, "@me:x", &events);
        assert_eq!(
            only_mine.iter().map(|t| (t.item.as_str(), t.done)).collect::<Vec<_>>(),
            [("1", false), ("2", true)]
        );
        let anyone = Checklist { anyone: true, ..list };
        let all = standing(&anyone, "@me:x", &events);
        assert_eq!(
            all[1],
            Tick {
                item: "2".into(),
                done: false,
                by: "@other:x".into(),
                at_ms: 30
            }
        );
    }

    #[test]
    fn ticks_are_picked_out_of_sync() {
        let event = tick_event("@a:x", 1, json!({"1": true})).to_string();
        assert_eq!(ticked("!r:x", &event), Some(("!r:x".into(), "$list".into())));
        assert_eq!(ticked("!r:x", r#"{"type":"m.room.message"}"#), None);
        let sealed = json!({"type": "m.room.encrypted",
                            "content": {"m.relates_to": {"rel_type": "m.reference", "event_id": "$list"}}});
        assert_eq!(
            ticked("!r:x", &sealed.to_string()),
            Some(("!r:x".into(), "$list".into()))
        );
    }

    #[test]
    fn items_are_added_after_the_rest_with_ids_of_their_own() {
        let sent = content("Trip", &["tent".into(), "stove".into()], true).unwrap();
        let list = of(&sent).unwrap();
        let edit = added_content("$list", &list, &["  ".into(), "matches".into()]).unwrap();
        assert_eq!(edit["m.relates_to"]["rel_type"], "m.replace");
        assert_eq!(edit["m.relates_to"]["event_id"], "$list");
        assert!(edit["body"].as_str().unwrap().starts_with("* "));
        let after = of(&edit["m.new_content"]).unwrap();
        let items: Vec<(&str, &str)> = after.items.iter().map(|i| (i.id.as_str(), i.text.as_str())).collect();
        assert_eq!(items, [("1", "tent"), ("2", "stove"), ("3", "matches")]);
        assert!(after.anyone, "who may tick stays");
        assert!(edit["m.new_content"]["body"].as_str().unwrap().contains("- [ ] matches"));
        assert!(added_content("$list", &list, &[" ".into()]).is_err(), "nothing to add");
        let full: Vec<String> = (0..MAX_ITEMS).map(|n| n.to_string()).collect();
        assert!(added_content("$list", &list, &full).is_err(), "too many");
    }
}
