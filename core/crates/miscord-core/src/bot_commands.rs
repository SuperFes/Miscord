//! Bots' commands, as MSC4332 has them: each bot keeps a state event in
//! the room (`org.matrix.msc4332.commands`, its state key the bot's user
//! ID) listing what it answers to and each command's arguments:
//!
//! ```json
//! {"sigil": "!", "commands": [{
//!   "syntax": "dice {sides} {count}",
//!   "arguments": [{"type": "integer", "description": {"m.text": [{"body": "Sides"}]}}, {"type": "integer"}],
//!   "description": {"m.text": [{"body": "Rolls dice"}]}
//! }]}
//! ```
//!
//! The message box's `/` suggests them; `/dice 6 2` is sent as the text
//! `!dice 6 2` with the bot mentioned and the arguments typed out in
//! `org.matrix.msc4332.command`, so the bot needn't read the text. A bot
//! not in the room offers nothing, and Miscord's own commands (`/me`...)
//! win over a bot's of the same name.
//!
//! Sliding sync doesn't bring this state (it isn't the spec's yet), so a
//! room's is asked for in full the first time it's wanted, then kept up to
//! date by sync's events.

use std::collections::{HashMap, HashSet};
use std::sync::Mutex;

use matrix_sdk::Room;
use matrix_sdk::ruma::api::client::state::get_state_events::v3::Request;
use matrix_sdk::ruma::{OwnedUserId, RoomAliasId, ServerName, UserId};
use serde_json::{Value, json};

use crate::session::{Error, Result};

pub const EVENT: &str = "org.matrix.msc4332.commands";
/// The type once MSC4332 is in the spec.
pub const STABLE: &str = "m.bot.commands";
/// The typed-out arguments in a command's message.
pub const BLOCK: &str = "org.matrix.msc4332.command";

/// One command a bot answers to.
#[derive(Debug, Clone, PartialEq)]
pub struct BotCommand {
    /// The bot's user ID.
    pub bot: String,
    /// What the bot's commands start with when sent: `!` unless it says.
    pub sigil: String,
    /// As the bot wrote it: `dice {sides} {count}`.
    pub syntax: String,
    pub description: String,
    pub arguments: Vec<Argument>,
}

#[derive(Debug, Clone, PartialEq, Eq, serde::Serialize)]
pub struct Argument {
    /// As in the syntax, between its braces: `count`, `userId...`.
    pub name: String,
    pub kind: Kind,
    pub description: String,
    /// The choices, for an enum.
    pub choices: Vec<String>,
    /// Takes the rest of what's typed, as a list.
    pub variadic: bool,
    /// May be left out (MSC4391's `optional`).
    pub optional: bool,
    /// Filled in to start with (MSC4391's `static_default_value`).
    pub default: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, serde::Serialize)]
pub enum Kind {
    String,
    Integer,
    Boolean,
    Enum,
    UserId,
    RoomId,
    RoomAlias,
    EventId,
    ServerName,
    Permalink,
}

impl Kind {
    fn from_name(name: &str) -> Self {
        match name {
            "integer" => Self::Integer,
            "boolean" => Self::Boolean,
            "enum" => Self::Enum,
            "user_id" => Self::UserId,
            "room_id" => Self::RoomId,
            "room_alias" => Self::RoomAlias,
            "event_id" => Self::EventId,
            "server_name" => Self::ServerName,
            "permalink" => Self::Permalink,
            _ => Self::String,
        }
    }
}

impl BotCommand {
    /// What it's called: the syntax's first word, `dice`.
    pub fn name(&self) -> &str {
        let end = self
            .syntax
            .find(|c: char| c.is_whitespace() || c == '{')
            .unwrap_or(self.syntax.len());
        &self.syntax[..end]
    }

    /// How it's written in the message box: `/dice {sides} {count}`.
    pub fn usage(&self) -> String {
        format!("/{}", self.syntax)
    }
}

/// The text of an MSC1767 `m.text` block, or a plain string.
fn text_of(value: &Value) -> String {
    if let Some(s) = value.as_str() {
        return s.to_owned();
    }
    value["m.text"]
        .as_array()
        .and_then(|texts| {
            // Plain text first, as it's for a suggestion's line.
            texts
                .iter()
                .find(|t| t["mimetype"].as_str().is_none_or(|m| m == "text/plain"))
                .or(texts.first())
        })
        .and_then(|t| t["body"].as_str())
        .unwrap_or_default()
        .to_owned()
}

/// The arguments' names in `syntax`, in order: what's between each `{` and
/// the next `}`.
fn names_in(syntax: &str) -> Vec<String> {
    let mut names = Vec::new();
    let mut rest = syntax;
    while let Some(open) = rest.find('{') {
        let Some(close) = rest[open..].find('}') else { break };
        names.push(rest[open + 1..open + close].to_owned());
        rest = &rest[open + close + 1..];
    }
    names
}

/// `bot`'s commands from its state event's `content`.
pub fn parse(bot: &str, content: &Value) -> Vec<BotCommand> {
    let sigil = content["sigil"]
        .as_str()
        .filter(|s| !s.is_empty())
        .unwrap_or("!")
        .to_owned();
    let Some(commands) = content["commands"].as_array() else {
        return Vec::new();
    };
    commands
        .iter()
        .filter_map(|c| {
            let syntax = c["syntax"].as_str()?.trim().to_owned();
            if syntax.is_empty() || syntax.starts_with('{') {
                return None;
            }
            let given = c["arguments"].as_array().cloned().unwrap_or_default();
            let names = names_in(&syntax);
            let count = names.len();
            let arguments = names
                .into_iter()
                .enumerate()
                .map(|(i, name)| {
                    let a = given.get(i).cloned().unwrap_or(Value::Null);
                    Argument {
                        kind: Kind::from_name(a["type"].as_str().unwrap_or("string")),
                        description: text_of(&a["description"]),
                        choices: a["enum"]
                            .as_array()
                            .map(|e| e.iter().filter_map(|v| v.as_str().map(str::to_owned)).collect())
                            .unwrap_or_default(),
                        // Only the last may be.
                        variadic: i + 1 == count && a["variadic"].as_bool().unwrap_or(false),
                        optional: false,
                        default: None,
                        name,
                    }
                })
                .collect();
            Some(BotCommand {
                bot: bot.to_owned(),
                sigil: sigil.clone(),
                description: text_of(&c["description"]),
                arguments,
                syntax,
            })
        })
        .collect()
}

/// One of an MSC4391 command's `parameters`: its type from `schema`, a
/// list for an `array`, choices for `literal`s or a `union` of them.
pub fn msc4391_argument(p: &Value) -> Option<Argument> {
    let name = p["key"].as_str().filter(|k| !k.is_empty())?.to_owned();
    let mut schema = &p["schema"];
    let variadic = schema["schema_type"].as_str() == Some("array");
    if variadic {
        schema = &schema["items"];
    }
    let literal = |v: &Value| match &v["value"] {
        Value::String(s) => Some(s.clone()),
        Value::Number(n) => Some(n.to_string()),
        Value::Bool(b) => Some(b.to_string()),
        _ => None,
    };
    let (kind, choices) = match schema["schema_type"].as_str() {
        Some("primitive") => (Kind::from_name(schema["type"].as_str().unwrap_or("string")), Vec::new()),
        Some("literal") => (Kind::Enum, literal(schema).into_iter().collect()),
        Some("union") => {
            let variants = schema["variants"].as_array()?;
            let literals: Vec<String> = variants.iter().filter_map(literal).collect();
            if !literals.is_empty() && literals.len() == variants.len() {
                (Kind::Enum, literals)
            } else {
                // Some of each: the first type it can be, checked loosely.
                let first = variants.iter().find(|v| v["schema_type"].as_str() == Some("primitive"));
                (Kind::from_name(first.and_then(|v| v["type"].as_str()).unwrap_or("string")), Vec::new())
            }
        }
        // A plain name, as a shorthand.
        None if schema.is_string() => (Kind::from_name(schema.as_str().unwrap_or("string")), Vec::new()),
        _ => return None,
    };
    let default = match &p["static_default_value"] {
        Value::String(s) => Some(s.clone()),
        Value::Number(n) => Some(n.to_string()),
        Value::Bool(b) => Some(if *b { "yes" } else { "no" }.to_owned()),
        Value::Array(items) => Some(items.iter().filter_map(plain).collect::<Vec<_>>().join(" ")),
        _ => None,
    };
    Some(Argument {
        name,
        kind,
        description: text_of(&p["description"]),
        choices,
        variadic,
        optional: p["optional"].as_bool().unwrap_or(false),
        default: default.filter(|d| !d.is_empty()),
    })
}

/// An MSC4391 command's `parameters`, or `None` if two share a key, as it
/// says such a command is to be hidden.
pub fn msc4391_arguments(parameters: &Value) -> Option<Vec<Argument>> {
    let Some(list) = parameters.as_array() else { return Some(Vec::new()) };
    let arguments: Vec<Argument> = list.iter().filter_map(msc4391_argument).collect();
    let keys: HashSet<&str> = arguments.iter().map(|a| a.name.as_str()).collect();
    (keys.len() == arguments.len()).then_some(arguments)
}

/// `arguments` typed out from what was written in each one's box, by
/// name: a list's words split at spaces, an optional one left empty left
/// out. Room IDs carry MSC4391's `room_id` beside MSC4332's `id`.
pub fn typed(arguments: &[Argument], written: &[(String, String)]) -> Result<serde_json::Map<String, Value>> {
    let mut values = serde_json::Map::new();
    for argument in arguments {
        let text = written.iter().find(|(name, _)| name == &argument.name).map_or("", |(_, v)| v.trim());
        if text.is_empty() {
            if argument.optional {
                continue;
            }
            return Err(Error::Invalid("That command needs more.".into()));
        }
        let one = |word: &str| -> Result<Value> {
            let mut value = value_of(argument, word)?;
            if let Value::Object(o) = &mut value
                && let Some(id) = o.get("id").cloned()
            {
                o.insert("room_id".into(), id);
            }
            Ok(value)
        };
        let value = if argument.variadic {
            Value::Array(text.split_whitespace().map(one).collect::<Result<_>>()?)
        } else {
            one(text)?
        };
        values.insert(argument.name.clone(), value);
    }
    Ok(values)
}

/// A command as it's sent.
#[derive(Debug, Clone, PartialEq)]
pub struct Invocation {
    /// The text: the syntax filled in, after the sigil.
    pub body: String,
    pub bot: OwnedUserId,
    /// The `org.matrix.msc4332.command` block.
    pub block: Value,
}

/// The command `text` starts with (`/dice 6 2`, or `/dice@bot 6 2` where
/// two bots both have a `dice`), if one of `commands` is it and Miscord has
/// no command of that name (`ours`), as it'll be sent; or what's wrong with
/// its arguments.
pub fn invocation(commands: &[BotCommand], ours: impl Fn(&str) -> bool, text: &str) -> Option<Result<Invocation>> {
    let rest = text.strip_prefix('/')?;
    let (word, input) = rest.split_once(char::is_whitespace).unwrap_or((rest, ""));
    let (name, which_bot) = match word.split_once('@') {
        Some((name, bot)) => (name, Some(bot)),
        None => (word, None),
    };
    if name.is_empty() || ours(name) {
        return None;
    }
    let mut matching = commands
        .iter()
        .filter(|c| c.name() == name)
        .filter(|c| match which_bot {
            // Its localpart, or its whole ID.
            Some(bot) => c.bot == bot || c.bot.trim_start_matches('@').split(':').next() == Some(bot),
            None => true,
        });
    let command = matching.next()?;
    if which_bot.is_none() && matching.any(|c| c.bot != command.bot) {
        return Some(Err(Error::Invalid(
            "Two bots have that command: add @ and which, as /name@bot.".into(),
        )));
    }
    Some(fill(command, input.trim()))
}

/// `command` with what was typed after its name.
fn fill(command: &BotCommand, input: &str) -> Result<Invocation> {
    let bot =
        UserId::parse(command.bot.as_str()).map_err(|_| Error::Invalid("That bot's commands aren't right.".into()))?;
    let mut words = input.split_whitespace().peekable();
    let mut values = serde_json::Map::new();
    let mut filled: HashMap<&str, String> = HashMap::new();
    let count = command.arguments.len();
    for (i, argument) in command.arguments.iter().enumerate() {
        let last = i + 1 == count;
        if argument.variadic {
            let all: Vec<&str> = words.by_ref().collect();
            if all.is_empty() {
                return Err(Error::Invalid("That command needs more.".into()));
            }
            let typed = all.iter().map(|w| value_of(argument, w)).collect::<Result<Vec<_>>>()?;
            let text: Vec<String> = typed
                .iter()
                .zip(&all)
                .map(|(v, w)| plain(v).unwrap_or_else(|| (*w).to_owned()))
                .collect();
            filled.insert(&argument.name, text.join(" "));
            values.insert(argument.name.clone(), Value::Array(typed));
            continue;
        }
        // The last string takes the rest, spaces and all.
        let word = if last && argument.kind == Kind::String {
            let rest: Vec<&str> = words.by_ref().collect();
            (!rest.is_empty()).then(|| rest.join(" "))
        } else {
            words.next().map(str::to_owned)
        };
        let Some(word) = word else {
            return Err(Error::Invalid("That command needs more.".into()));
        };
        let value = value_of(argument, &word)?;
        filled.insert(&argument.name, plain(&value).unwrap_or(word));
        values.insert(argument.name.clone(), value);
    }
    if words.peek().is_some() {
        return Err(Error::Invalid("That's more than the command takes.".into()));
    }
    Ok(Invocation {
        body: body_of(command, &filled),
        bot,
        block: json!({"syntax": command.syntax, "arguments": values}),
    })
}

/// The command's text: its syntax with each argument as `filled` has it.
fn body_of(command: &BotCommand, filled: &HashMap<&str, String>) -> String {
    let mut body = command.sigil.clone();
    let mut rest = command.syntax.as_str();
    while let Some(open) = rest.find('{') {
        let Some(close) = rest[open..].find('}') else { break };
        body.push_str(&rest[..open]);
        body.push_str(
            filled
                .get(&rest[open + 1..open + close])
                .map(String::as_str)
                .unwrap_or_default(),
        );
        rest = &rest[open + close + 1..];
    }
    body.push_str(rest);
    body
}

/// `bot`'s command `name`, from what was written in each argument's box
/// (by name), as it'll be sent.
pub fn written(commands: &[BotCommand], bot: &str, name: &str, written: &[(String, String)]) -> Result<Invocation> {
    let command = commands
        .iter()
        .find(|c| c.bot == bot && c.name() == name)
        .ok_or_else(|| Error::Invalid("That bot's commands aren't right.".into()))?;
    let bot_id =
        UserId::parse(command.bot.as_str()).map_err(|_| Error::Invalid("That bot's commands aren't right.".into()))?;
    let values = typed(&command.arguments, written)?;
    let filled: HashMap<&str, String> = command
        .arguments
        .iter()
        .filter_map(|a| {
            let text = match values.get(&a.name)? {
                Value::Array(items) => items.iter().filter_map(plain).collect::<Vec<_>>().join(" "),
                value => plain(value)?,
            };
            Some((a.name.as_str(), text))
        })
        .collect();
    Ok(Invocation {
        body: body_of(command, &filled),
        bot: bot_id,
        block: json!({"syntax": command.syntax, "arguments": values}),
    })
}

/// A typed value as it goes in the text.
fn plain(value: &Value) -> Option<String> {
    match value {
        Value::String(s) => Some(s.clone()),
        Value::Number(n) => Some(n.to_string()),
        Value::Bool(b) => Some(b.to_string()),
        Value::Object(o) => o.get("id").and_then(Value::as_str).map(str::to_owned),
        _ => None,
    }
}

/// What a `matrix.to` or `matrix:` link points at, for an ID typed as one.
fn linked(word: &str) -> Option<(String, Vec<String>)> {
    let rest = word.strip_prefix("https://matrix.to/#/")?;
    let (id, query) = rest.split_once('?').unwrap_or((rest, ""));
    let id = crate::compose::percent_decode(id);
    let via = query
        .split('&')
        .filter_map(|p| p.strip_prefix("via="))
        .map(crate::compose::percent_decode)
        .collect();
    Some((id, via))
}

fn value_of(argument: &Argument, word: &str) -> Result<Value> {
    Ok(match argument.kind {
        Kind::String => Value::String(word.to_owned()),
        Kind::Integer => {
            let n: i64 = word
                .parse()
                .map_err(|_| Error::Invalid("That isn't a whole number.".into()))?;
            Value::from(n)
        }
        Kind::Boolean => match word.to_lowercase().as_str() {
            "true" | "yes" | "y" | "on" | "1" => Value::Bool(true),
            "false" | "no" | "n" | "off" | "0" => Value::Bool(false),
            _ => return Err(Error::Invalid("Say yes or no.".into())),
        },
        Kind::Enum => {
            let choice = argument
                .choices
                .iter()
                .find(|c| c.eq_ignore_ascii_case(word))
                .ok_or_else(|| Error::Invalid("That isn't one of the choices.".into()))?;
            Value::String(choice.clone())
        }
        Kind::UserId => {
            let id = linked(word).map(|(id, _)| id).unwrap_or_else(|| word.to_owned());
            UserId::parse(id.as_str())
                .map_err(|_| Error::Invalid("That isn't a user ID, like @name:server.".into()))?;
            Value::String(id)
        }
        Kind::RoomId => {
            let (id, via) = linked(word).unwrap_or_else(|| (word.to_owned(), Vec::new()));
            if !id.starts_with('!') || id.len() < 2 {
                return Err(Error::Invalid("That isn't a room ID or a link to one.".into()));
            }
            if via.is_empty() {
                json!({"id": id})
            } else {
                json!({"id": id, "via": via})
            }
        }
        Kind::RoomAlias => {
            let alias = linked(word).map(|(id, _)| id).unwrap_or_else(|| word.to_owned());
            RoomAliasId::parse(alias.as_str())
                .map_err(|_| Error::Invalid("That isn't a room address, like #name:server.".into()))?;
            Value::String(alias)
        }
        Kind::EventId => {
            let id = linked(word)
                .and_then(|(id, _)| id.rsplit_once('/').map(|(_, e)| e.to_owned()))
                .unwrap_or_else(|| word.to_owned());
            if !id.starts_with('$') || id.len() < 2 {
                return Err(Error::Invalid("That isn't a message ID or a link to one.".into()));
            }
            Value::String(id)
        }
        Kind::ServerName => {
            ServerName::parse(word).map_err(|_| Error::Invalid("That isn't a server name.".into()))?;
            Value::String(word.to_owned())
        }
        Kind::Permalink => {
            let is_event_link = linked(word).is_some_and(|(id, _)| id.contains("/$"))
                || (word.starts_with("matrix:") && word.contains("/e/"));
            if !is_event_link {
                return Err(Error::Invalid("That isn't a link to a message.".into()));
            }
            Value::String(word.to_owned())
        }
    })
}

/// Each room's bots' commands, as known: by bot, so one bot's new event
/// replaces only its own.
static KNOWN: Mutex<Option<HashMap<String, ByBot>>> = Mutex::new(None);

/// A room's commands, by the bot offering them.
type ByBot = HashMap<String, Vec<BotCommand>>;
/// Rooms whose state has been asked for.
static LOADED: Mutex<Option<HashSet<String>>> = Mutex::new(None);

fn remember(room: &str, bot: &str, commands: Vec<BotCommand>) {
    let mut known = KNOWN.lock().unwrap();
    let bots = known.get_or_insert_default().entry(room.to_owned()).or_default();
    if commands.is_empty() {
        bots.remove(bot);
    } else {
        bots.insert(bot.to_owned(), commands);
    }
}

/// Notes a bot's commands changing, from a synced event in `room`.
pub fn handle_event(room: &str, json: &str) {
    if !json.contains(EVENT) && !json.contains(STABLE) {
        return;
    }
    let Ok(event) = serde_json::from_str::<Value>(json) else {
        return;
    };
    let event_type = event["type"].as_str().unwrap_or_default();
    if event_type != EVENT && event_type != STABLE {
        return;
    }
    let Some(bot) = event["state_key"].as_str() else {
        return;
    };
    remember(room, bot, parse(bot, &event["content"]));
}

/// The commands of the bots in `room`, asking the homeserver for its state
/// the first time.
pub async fn of_room(room: &Room) -> Vec<BotCommand> {
    let id = room.room_id().to_string();
    let first = LOADED.lock().unwrap().get_or_insert_default().insert(id.clone());
    if first {
        match room.client().send(Request::new(room.room_id().to_owned())).await {
            Ok(response) => {
                for raw in response.room_state {
                    let Ok(event) = raw.deserialize_as_unchecked::<Value>() else {
                        continue;
                    };
                    let event_type = event["type"].as_str().unwrap_or_default();
                    if event_type != EVENT && event_type != STABLE {
                        continue;
                    }
                    if let Some(bot) = event["state_key"].as_str() {
                        remember(&id, bot, parse(bot, &event["content"]));
                    }
                }
            }
            Err(e) => {
                tracing::debug!("bot commands of {id}: {e}");
                LOADED.lock().unwrap().get_or_insert_default().remove(&id);
            }
        }
    }
    let bots: Vec<(String, Vec<BotCommand>)> = KNOWN
        .lock()
        .unwrap()
        .as_ref()
        .and_then(|k| k.get(&id))
        .map(|b| b.iter().map(|(bot, c)| (bot.clone(), c.clone())).collect())
        .unwrap_or_default();
    let mut commands = Vec::new();
    for (bot, offered) in bots {
        // Only a bot that's in the room; an invalid state key never is.
        let Ok(user) = UserId::parse(bot.as_str()) else {
            continue;
        };
        let joined = matches!(
            room.get_member_no_sync(&user).await,
            Ok(Some(m)) if *m.membership() == matrix_sdk::ruma::events::room::member::MembershipState::Join
        );
        if joined {
            commands.extend(offered);
        }
    }
    commands.sort_by(|a, b| a.name().cmp(b.name()).then(a.bot.cmp(&b.bot)));
    commands
}

/// What's known of `room`'s bots' commands, without asking: for sending,
/// after the message box has asked [`of_room`] for its suggestions.
pub fn known(room: &str) -> Vec<BotCommand> {
    KNOWN
        .lock()
        .unwrap()
        .as_ref()
        .and_then(|k| k.get(room))
        .map(|b| b.values().flatten().cloned().collect())
        .unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn dice() -> Value {
        json!({
            "commands": [
                {
                    "syntax": "dice {sides} {count}",
                    "arguments": [
                        {"type": "integer", "description": {"m.text": [{"body": "Sides"}]}},
                        {"type": "integer", "description": "How many"}
                    ],
                    "description": {"m.text": [{"body": "<b>Rolls</b>", "mimetype": "text/html"}, {"body": "Rolls dice"}]}
                },
                {
                    "syntax": "mod {action} {room} {public} {users...}",
                    "arguments": [
                        {"type": "enum", "enum": ["ban", "kick"]},
                        {"type": "room_id"},
                        {"type": "boolean"},
                        {"type": "user_id", "variadic": true}
                    ]
                },
                {"syntax": "gif \"{search}\"", "arguments": [{"type": "string"}]},
                {"syntax": "me {what}"},
                {"syntax": "{nameless}"}
            ]
        })
    }

    fn commands() -> Vec<BotCommand> {
        parse("@bot:example.org", &dice())
    }

    #[test]
    fn reads_a_bots_commands() {
        let c = commands();
        assert_eq!(c.len(), 4, "a syntax starting with an argument has no name");
        assert_eq!(c[0].name(), "dice");
        assert_eq!(c[0].usage(), "/dice {sides} {count}");
        assert_eq!(c[0].sigil, "!");
        assert_eq!(c[0].description, "Rolls dice", "plain text first");
        assert_eq!(c[0].arguments[0].description, "Sides");
        assert_eq!(c[0].arguments[1].description, "How many");
        assert_eq!(c[1].arguments[3].name, "users...");
        assert!(c[1].arguments[3].variadic);
        assert_eq!(c[1].arguments[0].choices, ["ban", "kick"]);
        assert_eq!(c[2].arguments[0].kind, Kind::String, "no type is a string");
    }

    #[test]
    fn sends_the_syntax_filled_in_with_typed_arguments() {
        let sent = invocation(&commands(), |_| false, "/dice 6 2").unwrap().unwrap();
        assert_eq!(sent.body, "!dice 6 2");
        assert_eq!(sent.bot.as_str(), "@bot:example.org");
        assert_eq!(
            sent.block,
            json!({"syntax": "dice {sides} {count}", "arguments": {"sides": 6, "count": 2}})
        );

        let sent = invocation(
            &commands(),
            |_| false,
            "/mod BAN https://matrix.to/#/!r:x.org?via=y.org yes @a:x.org https://matrix.to/#/@b:x.org",
        )
        .unwrap()
        .unwrap();
        assert_eq!(sent.body, "!mod ban !r:x.org true @a:x.org @b:x.org");
        assert_eq!(
            sent.block["arguments"],
            json!({"action": "ban", "room": {"id": "!r:x.org", "via": ["y.org"]}, "public": true,
                   "users...": ["@a:x.org", "@b:x.org"]})
        );

        let sent = invocation(&commands(), |_| false, "/gif happy cat").unwrap().unwrap();
        assert_eq!(sent.body, "!gif \"happy cat\"", "the last string takes the rest");
    }

    #[test]
    fn says_whats_wrong() {
        let wrong = |text| match invocation(&commands(), |_| false, text) {
            Some(Err(Error::Invalid(why))) => why,
            other => panic!("{text}: {other:?}"),
        };
        assert_eq!(wrong("/dice six 2"), "That isn't a whole number.");
        assert_eq!(wrong("/dice 6"), "That command needs more.");
        assert_eq!(wrong("/dice 6 2 3"), "That's more than the command takes.");
        assert_eq!(wrong("/mod mute !r:x true @a:x"), "That isn't one of the choices.");
        assert_eq!(
            wrong("/mod ban r:x true @a:x"),
            "That isn't a room ID or a link to one."
        );
        assert_eq!(wrong("/mod ban !r:x maybe @a:x"), "Say yes or no.");
        assert_eq!(
            wrong("/mod ban !r:x yes alice"),
            "That isn't a user ID, like @name:server."
        );
    }

    #[test]
    fn ours_win_and_other_text_isnt_a_command() {
        assert!(
            invocation(&commands(), |n| n == "me", "/me waves").is_none(),
            "Miscord's /me"
        );
        assert!(invocation(&commands(), |_| false, "dice 6 2").is_none());
        assert!(invocation(&commands(), |_| false, "/roll 6").is_none());
        assert!(invocation(&commands(), |_| false, "//dice").is_none());
    }

    #[test]
    fn two_bots_with_one_name_are_told_apart() {
        let mut both = commands();
        both.extend(parse(
            "@other:example.org",
            &json!({"sigil": "?", "commands": [{"syntax": "dice {n}"}]}),
        ));
        assert!(matches!(invocation(&both, |_| false, "/dice 6 2"), Some(Err(_))));
        let sent = invocation(&both, |_| false, "/dice@other 20").unwrap().unwrap();
        assert_eq!(sent.body, "?dice 20");
        assert_eq!(sent.bot.as_str(), "@other:example.org");
        let sent = invocation(&both, |_| false, "/dice@@bot:example.org 6 1")
            .unwrap()
            .unwrap();
        assert_eq!(sent.body, "!dice 6 1");
    }

    #[test]
    fn a_bots_new_event_replaces_only_its_own() {
        let room = "!bots-test:example.org";
        let event = |bot: &str, content: Value| {
            json!({"type": EVENT, "state_key": bot, "sender": bot, "content": content}).to_string()
        };
        handle_event(room, &event("@bot:example.org", dice()));
        handle_event(
            room,
            &event("@other:example.org", json!({"commands": [{"syntax": "roll"}]})),
        );
        assert_eq!(known(room).len(), 5);
        handle_event(room, &event("@bot:example.org", json!({})));
        assert_eq!(known(room).iter().map(|c| c.name()).collect::<Vec<_>>(), ["roll"]);
        handle_event(room, r#"{"type": "m.room.topic", "state_key": "", "content": {}}"#);
        assert_eq!(known(room).len(), 1);
    }

    #[test]
    fn a_command_written_a_box_each_keeps_spaces_where_they_are() {
        let content = json!({"commands": [{
            "syntax": "remind {text} {minutes} {who...}",
            "arguments": [{"type": "string"}, {"type": "integer"}, {"type": "user_id", "variadic": true}]
        }]});
        let commands = parse("@bot:x", &content);
        let w = |pairs: &[(&str, &str)]| -> Vec<(String, String)> {
            pairs.iter().map(|(a, b)| ((*a).to_owned(), (*b).to_owned())).collect()
        };
        let call = written(
            &commands,
            "@bot:x",
            "remind",
            &w(&[("text", "feed the cat"), ("minutes", "10"), ("who...", "@a:x @b:x")]),
        )
        .unwrap();
        assert_eq!(call.body, "!remind feed the cat 10 @a:x @b:x");
        assert_eq!(call.block["arguments"]["text"], "feed the cat");
        assert_eq!(call.block["arguments"]["minutes"], 10);
        assert_eq!(call.block["arguments"]["who..."], json!(["@a:x", "@b:x"]));
        assert!(written(&commands, "@bot:x", "remind", &w(&[("text", "x"), ("minutes", "soon")])).is_err());
        assert!(written(&commands, "@other:x", "remind", &[]).is_err(), "another bot's");
    }
}
