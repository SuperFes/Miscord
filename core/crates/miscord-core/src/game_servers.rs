//! Game server status cards, which the Workflows bot posts and keeps up to
//! date (see box/workflows/gameservers.py): a notice for every app, and the
//! status itself as `com.miscord.game_server`, for Miscord's card with its
//! copy-the-address button.

use serde_json::Value;

pub const FIELD: &str = "com.miscord.game_server";

#[derive(Debug, Clone, PartialEq, Eq, serde::Serialize)]
pub struct GameServerStatus {
    /// `minecraft` or `source`.
    pub game: String,
    pub address: String,
    /// What the server's admins call it; its address when they didn't.
    pub name: String,
    pub up: bool,
    pub players: u32,
    pub max: u32,
    /// The map, for games that say.
    pub map: String,
    /// The server's own description or name.
    pub motd: String,
    /// The game's version, or its name for Steam servers.
    pub version: String,
    /// When it last changed, in ms.
    pub since_ms: u64,
}

/// The status in a card's content; `None` for any other message.
pub fn of(content: &Value) -> Option<GameServerStatus> {
    let s = content.get(FIELD)?;
    let text =
        |key: &str, most: usize| -> String { s[key].as_str().unwrap_or_default().trim().chars().take(most).collect() };
    let address = text("address", 260);
    if address.is_empty() {
        return None;
    }
    let count = |key: &str| s[key].as_u64().unwrap_or(0).min(100_000) as u32;
    let name = Some(text("name", 100))
        .filter(|n| !n.is_empty())
        .unwrap_or_else(|| address.clone());
    Some(GameServerStatus {
        game: text("game", 20),
        name,
        address,
        up: s["up"].as_bool().unwrap_or(false),
        players: count("players"),
        max: count("max"),
        map: text("map", 80),
        motd: text("motd", 200),
        version: text("version", 60),
        since_ms: s["since"].as_u64().unwrap_or(0),
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn a_card_is_read_and_other_messages_left() {
        let card = of(&json!({"body": "🟢", FIELD: {
            "game": "minecraft", "address": "mc.example.org", "name": "", "up": true,
            "players": 3, "max": 20, "since": 1000,
        }}))
        .unwrap();
        assert_eq!(card.name, "mc.example.org", "no name, its address");
        assert_eq!((card.up, card.players, card.max, card.since_ms), (true, 3, 20, 1000));
        assert_eq!(of(&json!({"body": "hi"})), None);
        assert_eq!(of(&json!({FIELD: {"up": true}})), None, "no address, no card");
    }
}
