//! Server insights: joins, leaves, messages and busy channels and hours.

use miscord_core::insights as core;

use crate::api::client::{MiscordClient, on_runtime};

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ChannelActivity {
    pub room_id: String,
    pub name: String,
    pub messages: u32,
    pub talkers: u32,
}

/// The last 30 days, each day's count oldest first.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ServerInsights {
    pub joins: Vec<u32>,
    pub leaves: Vec<u32>,
    pub messages: Vec<u32>,
    /// Messages by hour of the day, where we are.
    pub by_hour: Vec<u32>,
    /// Busiest first.
    pub channels: Vec<ChannelActivity>,
    pub members: u32,
    pub talkers_week: u32,
    pub talkers_month: u32,
    /// More history than was read: counts are low.
    pub partial: bool,
}

impl From<core::Insights> for ServerInsights {
    fn from(i: core::Insights) -> Self {
        Self {
            joins: i.joins,
            leaves: i.leaves,
            messages: i.messages,
            by_hour: i.by_hour,
            channels: i
                .channels
                .into_iter()
                .map(|c| ChannelActivity {
                    room_id: c.room_id,
                    name: c.name,
                    messages: c.messages,
                    talkers: c.talkers,
                })
                .collect(),
            members: i.members,
            talkers_week: i.talkers_week,
            talkers_month: i.talkers_month,
            partial: i.partial,
        }
    }
}

impl MiscordClient {
    /// A server's insights over the last 30 days, hours in a time zone
    /// `offset_minutes` east of UTC.
    pub async fn server_insights(&self, server_id: String, offset_minutes: i32) -> anyhow::Result<ServerInsights> {
        let session = self.session();
        Ok(
            on_runtime(async move { session.server_insights(&server_id, offset_minutes).await })
                .await?
                .into(),
        )
    }
}
