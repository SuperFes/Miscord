//! History for newcomers: requests from people who joined after us, held
//! for our yes or no; see [`miscord_core::history_share`].

use flutter_rust_bridge::frb;

use crate::api::client::{MiscordClient, RUNTIME, on_runtime};
use crate::frb_generated::StreamSink;

/// Someone who joined a room after us, asking for what was said before.
#[derive(Debug, Clone)]
pub struct HistoryAsk {
    pub request_id: String,
    pub room_id: String,
    pub room_name: Option<String>,
    pub user_id: String,
    pub user_name: Option<String>,
}

impl MiscordClient {
    /// Stream the requests waiting for our answer: now, then every change.
    /// Only with sending history set to ask first.
    #[frb(sync)]
    pub fn watch_history_asks(&self, sink: StreamSink<Vec<HistoryAsk>>) {
        let mut feed = self.session().history_asks();
        RUNTIME.spawn(async move {
            loop {
                let list: Vec<HistoryAsk> = feed
                    .borrow_and_update()
                    .iter()
                    .map(|a| HistoryAsk {
                        request_id: a.request_id.clone(),
                        room_id: a.room_id.clone(),
                        room_name: a.room_name.clone(),
                        user_id: a.user_id.clone(),
                        user_name: a.user_name.clone(),
                    })
                    .collect();
                if sink.add(list).is_err() || feed.changed().await.is_err() {
                    break;
                }
            }
        });
    }

    /// Sends the history asked for, or not.
    pub async fn answer_history_ask(&self, request_id: String, send: bool) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.answer_history_ask(&request_id, send).await }).await?)
    }
}
