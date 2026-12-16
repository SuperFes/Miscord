//! Out of office, and being in a meeting by our calendar; see
//! miscord_core::out_of_office and miscord_core::calendar_busy.

use miscord_core::out_of_office as core;

use crate::api::client::{MiscordClient, on_runtime};

/// Away, and what people who message us in a DM are told.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct OutOfOffice {
    pub message: String,
    /// Since then (ms since the epoch).
    pub since_ms: u64,
    /// Back then, if it's said.
    pub until_ms: Option<u64>,
}

impl From<core::Away> for OutOfOffice {
    fn from(a: core::Away) -> Self {
        Self { message: a.message, since_ms: a.since_ms, until_ms: a.until_ms }
    }
}

impl From<OutOfOffice> for core::Away {
    fn from(a: OutOfOffice) -> Self {
        Self { message: a.message, since_ms: a.since_ms, until_ms: a.until_ms }
    }
}

/// In a meeting until then, by the calendar.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CalendarBusy {
    pub until_ms: u64,
    pub title: String,
}

impl MiscordClient {
    /// Whether we're away, as the account has it.
    pub async fn out_of_office(&self) -> Option<OutOfOffice> {
        let session = self.session();
        on_runtime(async move { core::get(session.client()).await }).await.map(Into::into)
    }

    /// Goes away, or comes back with `None`.
    pub async fn set_out_of_office(&self, away: Option<OutOfOffice>) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { core::set(session.client(), away.map(Into::into)).await }).await?)
    }
}

/// Whether we're in a meeting now, by the calendar at `url` (read again
/// every ten minutes at most).
pub async fn calendar_busy(url: String) -> anyhow::Result<Option<CalendarBusy>> {
    let busy = on_runtime(async move { miscord_core::calendar_busy::busy_now(&url).await }).await?;
    Ok(busy.map(|b| CalendarBusy { until_ms: b.until_ms, title: b.title }))
}
