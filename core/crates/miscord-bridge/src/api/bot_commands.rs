//! Bots' commands for the message box's `/`; see miscord_core::bot_commands.

use miscord_core::bot_commands as core;

use crate::api::client::{MiscordClient, on_runtime};

/// A command a bot in the room answers to.
#[derive(Debug, Clone)]
pub struct BotCommandInfo {
    /// The bot's user ID.
    pub bot: String,
    /// What's typed after `/`: `dice`.
    pub name: String,
    /// `/dice {sides} {count}`.
    pub usage: String,
    pub description: String,
    pub arguments: Vec<BotArgument>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BotArgument {
    pub name: String,
    /// MSC4332's: `string`, `integer`, `boolean`, `enum`, `user_id`...
    pub kind: String,
    pub description: String,
    pub choices: Vec<String>,
    /// Several, separated by spaces.
    pub variadic: bool,
    /// May be left empty.
    pub optional: bool,
    /// Filled in to start with.
    pub default: Option<String>,
}

impl From<core::Argument> for BotArgument {
    fn from(a: core::Argument) -> Self {
        Self {
            name: a.name,
            kind: kind_name(a.kind).to_owned(),
            description: a.description,
            choices: a.choices,
            variadic: a.variadic,
            optional: a.optional,
            default: a.default,
        }
    }
}

fn kind_name(kind: core::Kind) -> &'static str {
    match kind {
        core::Kind::String => "string",
        core::Kind::Integer => "integer",
        core::Kind::Boolean => "boolean",
        core::Kind::Enum => "enum",
        core::Kind::UserId => "user_id",
        core::Kind::RoomId => "room_id",
        core::Kind::RoomAlias => "room_alias",
        core::Kind::EventId => "event_id",
        core::Kind::ServerName => "server_name",
        core::Kind::Permalink => "permalink",
    }
}

impl From<core::BotCommand> for BotCommandInfo {
    fn from(c: core::BotCommand) -> Self {
        Self {
            name: c.name().to_owned(),
            usage: c.usage(),
            bot: c.bot,
            description: c.description,
            arguments: c.arguments.into_iter().map(Into::into).collect(),
        }
    }
}

impl MiscordClient {
    /// The commands of the bots in a room, asked for the first time it's
    /// opened. A bot's command with the name of one of Miscord's own is
    /// left out, as ours win.
    pub async fn bot_commands(&self, room_id: String) -> anyhow::Result<Vec<BotCommandInfo>> {
        let session = self.session();
        let found = on_runtime(async move { session.bot_commands(&room_id).await }).await?;
        Ok(found
            .into_iter()
            .filter(|c| !miscord_core::compose::is_ours(c.name()))
            .map(Into::into)
            .collect())
    }
}
