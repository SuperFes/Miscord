//! A server's workflows, for its settings: what sets each off and what it
//! posts, run by the Workflows bot of Miscord's server in a box.

use miscord_core::workflows as core;

use crate::api::client::MiscordClient;
use crate::api::client::on_runtime;

/// A server's automation.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Workflow {
    /// Empty for a new one; the core gives it one.
    pub id: String,
    pub name: String,
    pub enabled: bool,
    pub when: WorkflowWhen,
    /// Where it posts, and what: `{user}` is who joined or answered,
    /// `{answers}` a form's answers.
    pub post_room: String,
    pub post_text: String,
}

/// What sets a workflow off.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum WorkflowWhen {
    /// Someone joins the server.
    Join,
    /// Every day, or every week on `weekday` (0 Monday to 6 Sunday), at
    /// `time` (`HH:MM`) in the IANA zone `tz`.
    Schedule {
        weekly: bool,
        weekday: u8,
        time: String,
        tz: String,
    },
    /// A form in `room`, `text` above a `button` that opens it, titled `title`.
    Form {
        room: String,
        text: String,
        button: String,
        title: String,
        fields: Vec<WorkflowField>,
    },
    /// Another server's channel `room`, each message reposted; `source`
    /// names it.
    Follow {
        room: String,
        server: String,
        via: Vec<String>,
        source: String,
    },
    /// A game server's status, kept in a card in the workflow's channel:
    /// `game` is `minecraft` or `source` (Steam's A2S), `address` its host
    /// and port, `name` what the card calls it.
    GameServer {
        game: String,
        address: String,
        name: String,
    },
    /// A post each time a Twitch or YouTube channel goes live, with keys
    /// given to the bot ([`MiscordClient::workflow_keys`]): `platform` is
    /// `twitch` or `youtube`, `channel` its name, handle, ID or address,
    /// `name` what the post calls them.
    Live {
        platform: String,
        channel: String,
        name: String,
    },
}

/// Which live-alert keys the Workflows bot has for a server: only whether,
/// never what.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct WorkflowKeys {
    pub twitch: bool,
    pub youtube: bool,
}

/// A field of a workflow's form.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct WorkflowField {
    pub id: String,
    pub label: String,
    pub paragraph: bool,
    pub required: bool,
}

impl From<core::Workflow> for Workflow {
    fn from(w: core::Workflow) -> Self {
        let core::Then::Post { room, text } = w.then;
        Self {
            id: w.id,
            name: w.name,
            enabled: w.enabled,
            when: match w.when {
                core::When::Join => WorkflowWhen::Join,
                core::When::Schedule {
                    every,
                    weekday,
                    time,
                    tz,
                } => WorkflowWhen::Schedule {
                    weekly: every == core::Every::Week,
                    weekday,
                    time,
                    tz,
                },
                core::When::Form {
                    room,
                    text,
                    button,
                    title,
                    fields,
                } => WorkflowWhen::Form {
                    room,
                    text,
                    button,
                    title,
                    fields: fields
                        .into_iter()
                        .map(|f| WorkflowField {
                            id: f.id,
                            label: f.label,
                            paragraph: f.style == "paragraph",
                            required: f.required,
                        })
                        .collect(),
                },
                core::When::Follow { room, server, via, source } => WorkflowWhen::Follow { room, server, via, source },
                core::When::GameServer { game, address, name } => WorkflowWhen::GameServer { game, address, name },
                core::When::Live { platform, channel, name } => WorkflowWhen::Live { platform, channel, name },
            },
            post_room: room,
            post_text: text,
        }
    }
}

impl From<Workflow> for core::Workflow {
    fn from(w: Workflow) -> Self {
        Self {
            id: w.id,
            name: w.name,
            enabled: w.enabled,
            when: match w.when {
                WorkflowWhen::Join => core::When::Join,
                WorkflowWhen::Schedule {
                    weekly,
                    weekday,
                    time,
                    tz,
                } => core::When::Schedule {
                    every: if weekly { core::Every::Week } else { core::Every::Day },
                    weekday,
                    time,
                    tz,
                },
                WorkflowWhen::Form {
                    room,
                    text,
                    button,
                    title,
                    fields,
                } => core::When::Form {
                    room,
                    text,
                    button,
                    title,
                    fields: fields
                        .into_iter()
                        .map(|f| core::FormField {
                            id: f.id,
                            label: f.label,
                            style: if f.paragraph {
                                "paragraph".into()
                            } else {
                                "short".into()
                            },
                            required: f.required,
                        })
                        .collect(),
                },
                WorkflowWhen::Follow { room, server, via, source } => core::When::Follow { room, server, via, source },
                WorkflowWhen::GameServer { game, address, name } => core::When::GameServer { game, address, name },
                WorkflowWhen::Live { platform, channel, name } => core::When::Live { platform, channel, name },
            },
            then: core::Then::Post {
                room: w.post_room,
                text: w.post_text,
            },
        }
    }
}

impl MiscordClient {
    /// Follows another server's announcement channel into `post_room` of
    /// our server: its Workflows bot reposts each message.
    pub async fn follow_channel(
        &self,
        server_id: String,
        post_room: String,
        source_room: String,
        source_server: String,
        source_name: String,
    ) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move {
            session.follow_channel(&server_id, &post_room, &source_room, &source_server, &source_name).await
        })
        .await?)
    }

    /// Gives the server's Workflows bot an admin's own keys for live
    /// alerts, or forgets them: Twitch's application client ID and secret,
    /// a YouTube Data API key (each only if given). Says which are set.
    #[allow(clippy::too_many_arguments)]
    pub async fn workflow_keys(
        &self,
        server_id: String,
        twitch_client_id: Option<String>,
        twitch_client_secret: Option<String>,
        youtube_key: Option<String>,
        forget_twitch: bool,
        forget_youtube: bool,
    ) -> anyhow::Result<WorkflowKeys> {
        let session = self.session();
        let change = miscord_core::workflow_keys::KeysChange {
            twitch: twitch_client_id.zip(twitch_client_secret).filter(|(i, s)| !i.trim().is_empty() && !s.trim().is_empty()),
            youtube: youtube_key.filter(|k| !k.trim().is_empty()),
            forget_twitch,
            forget_youtube,
        };
        let set = on_runtime(async move { session.workflow_keys(&server_id, &change).await }).await?;
        Ok(WorkflowKeys { twitch: set.twitch, youtube: set.youtube })
    }

    /// A server's workflows, for its settings.
    pub async fn server_workflows(&self, server_id: String) -> anyhow::Result<Vec<Workflow>> {
        let session = self.session();
        let all = on_runtime(async move { session.server_workflows(&server_id).await }).await?;
        Ok(all.into_iter().map(Into::into).collect())
    }

    /// Keeps a server's workflows, for its Workflows bot to run.
    pub async fn set_server_workflows(&self, server_id: String, workflows: Vec<Workflow>) -> anyhow::Result<()> {
        let session = self.session();
        let all = workflows.into_iter().map(Into::into).collect();
        Ok(on_runtime(async move { session.set_server_workflows(&server_id, all).await }).await?)
    }
}

/// This device's time zone, by its IANA name, for a new schedule.
#[flutter_rust_bridge::frb(sync)]
pub fn device_time_zone() -> String {
    miscord_core::server_events::local_zone().1
}
