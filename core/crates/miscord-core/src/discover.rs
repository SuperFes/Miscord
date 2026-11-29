//! Discover: public servers from a homeserver's room directory.
//!
//! Every homeserver keeps a directory of rooms published to it; spaces in
//! it are servers anyone may join. Ours is asked by default, and any
//! other homeserver can be browsed through ours.

use matrix_sdk::Client;
use matrix_sdk::ruma::api::client::directory::get_public_rooms_filtered;
use matrix_sdk::ruma::directory::{Filter, RoomTypeFilter};
use matrix_sdk::ruma::room::JoinRuleKind;
use matrix_sdk::ruma::{OwnedServerName, UInt};
use serde::Serialize;

use crate::session::Result;

/// Servers asked for at a time.
const PAGE: u32 = 30;

/// A public server, as the directory lists it.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct PublicServer {
    pub room_id: String,
    pub name: Option<String>,
    pub topic: Option<String>,
    pub avatar_url: Option<String>,
    /// Its address, like `#community:example.org`.
    pub alias: Option<String>,
    pub members: u64,
    /// Joining takes a knock that its admins accept, rather than walking in.
    pub knock: bool,
    /// The homeserver whose directory listed it, to join through.
    pub via: Option<String>,
}

/// One page of servers, and where the next starts.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct DiscoverPage {
    pub servers: Vec<PublicServer>,
    pub next: Option<String>,
    /// About how many there are in all, when the homeserver says.
    pub total: Option<u64>,
}

/// Public servers matching `term`, from `homeserver`'s directory (ours when
/// `None`), starting at `since` from an earlier page.
pub async fn discover(
    client: &Client,
    homeserver: Option<&str>,
    term: Option<&str>,
    since: Option<String>,
) -> Result<DiscoverPage> {
    let server: Option<OwnedServerName> = match homeserver.map(str::trim).filter(|s| !s.is_empty()) {
        Some(name) => Some(name.parse()?),
        None => None,
    };
    let mut filter = Filter::new();
    filter.generic_search_term = term.map(str::trim).filter(|t| !t.is_empty()).map(str::to_owned);
    filter.room_types = vec![RoomTypeFilter::Space];
    let mut request = get_public_rooms_filtered::v3::Request::new();
    request.server = server.clone();
    request.limit = Some(UInt::from(PAGE));
    request.since = since;
    request.filter = filter;
    let response = client.send(request).await?;
    let via = server.or_else(|| client.user_id().map(|u| u.server_name().to_owned()));
    Ok(DiscoverPage {
        servers: response
            .chunk
            .into_iter()
            .map(|room| PublicServer {
                room_id: room.room_id.to_string(),
                name: room.name,
                topic: room.topic,
                avatar_url: room.avatar_url.map(|u| u.to_string()),
                alias: room.canonical_alias.map(|a| a.to_string()),
                members: room.num_joined_members.into(),
                knock: matches!(room.join_rule, JoinRuleKind::Knock | JoinRuleKind::KnockRestricted),
                via: via.as_ref().map(|v| v.to_string()),
            })
            .collect(),
        next: response.next_batch,
        total: response.total_room_count_estimate.map(Into::into),
    })
}
