//! Forum channels; see miscord_core::forum.

use std::sync::Arc;

use flutter_rust_bridge::frb;
use futures_util::StreamExt;
use miscord_core::forum as core;

use crate::api::client::{MiscordClient, RUNTIME, on_runtime};
use crate::api::timeline_types::ThreadEvent;
use crate::frb_generated::StreamSink;

/// One of a forum's tags.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ForumTag {
    /// Empty for a new one: it's made from the name as it's saved.
    pub id: String,
    pub name: String,
    pub emoji: Option<String>,
}

/// One post in a forum: its thread, with its title and tags.
#[derive(Debug, Clone)]
pub struct ForumPost {
    pub root: ThreadEvent,
    pub latest: Option<ThreadEvent>,
    pub replies: u32,
    pub title: String,
    /// Its tags' IDs.
    pub tags: Vec<String>,
    /// The start of its message, after the title.
    pub excerpt: String,
    /// Its picture, as a serialized media source, if it has one.
    pub picture: Option<String>,
}

impl From<core::Tag> for ForumTag {
    fn from(t: core::Tag) -> Self {
        Self {
            id: t.id,
            name: t.name,
            emoji: t.emoji,
        }
    }
}

impl From<ForumTag> for core::Tag {
    fn from(t: ForumTag) -> Self {
        Self {
            id: t.id,
            name: t.name,
            emoji: t.emoji,
        }
    }
}

impl From<core::ForumPost> for ForumPost {
    fn from(p: core::ForumPost) -> Self {
        Self {
            root: p.root.into(),
            latest: p.latest.map(Into::into),
            replies: p.replies,
            title: p.title,
            tags: p.tags,
            excerpt: p.excerpt,
            picture: p.picture,
        }
    }
}

impl MiscordClient {
    /// A forum's posts. Keep the handle while they're on screen.
    pub async fn open_forum_posts(&self, room_id: String) -> anyhow::Result<ForumPostList> {
        let session = self.session();
        let inner = on_runtime(async move { session.forum_posts(&room_id).await }).await?;
        Ok(ForumPostList { inner: Arc::new(inner) })
    }

    /// A forum's tags; `None` if the channel's no forum.
    pub async fn forum_tags(&self, room_id: String) -> anyhow::Result<Option<Vec<ForumTag>>> {
        let session = self.session();
        let forum = on_runtime(async move { session.forum(&room_id).await }).await?;
        Ok(forum.map(|f| f.tags.into_iter().map(Into::into).collect()))
    }

    /// Saves a forum's tags (or makes a channel a forum), keeping its
    /// layout.
    pub async fn set_forum_tags(&self, room_id: String, tags: Vec<ForumTag>) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move {
            let gallery = session.forum(&room_id).await?.is_some_and(|f| f.gallery);
            let forum = core::Forum { tags: tags.into_iter().map(Into::into).collect(), gallery };
            session.set_forum(&room_id, &forum).await
        })
        .await?)
    }

    /// Whether a forum's laid out as a grid of its posts' pictures.
    pub async fn forum_gallery(&self, room_id: String) -> anyhow::Result<bool> {
        let session = self.session();
        Ok(on_runtime(async move { session.forum(&room_id).await }).await?.is_some_and(|f| f.gallery))
    }

    /// Lays a forum out as a gallery of pictures, or as a list.
    pub async fn set_forum_gallery(&self, room_id: String, gallery: bool) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move {
            let forum = session.forum(&room_id).await?.unwrap_or_default();
            session.set_forum(&room_id, &core::Forum { gallery, ..forum }).await
        })
        .await?)
    }

    /// Makes a server's text channel a forum, listed as one.
    pub async fn turn_into_forum(&self, server_id: String, room_id: String) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.turn_into_forum(&server_id, &room_id).await }).await?)
    }

    /// Posts in a forum with a picture, which its card and the gallery
    /// show. Returns the post's ID.
    pub async fn forum_post_picture(
        &self,
        room_id: String,
        title: String,
        text: String,
        tags: Vec<String>,
        data: Vec<u8>,
        filename: String,
    ) -> anyhow::Result<String> {
        let session = self.session();
        Ok(on_runtime(async move { session.forum_post_picture(&room_id, &title, &text, &tags, data, filename).await })
            .await?)
    }

    /// Posts in a forum: a title, a message (Markdown) and some of its
    /// tags. Returns the post's ID, its thread's root.
    pub async fn forum_post(
        &self,
        room_id: String,
        title: String,
        text: String,
        tags: Vec<String>,
    ) -> anyhow::Result<String> {
        let session = self.session();
        Ok(on_runtime(async move { session.forum_post(&room_id, &title, &text, &tags).await }).await?)
    }
}

#[frb(opaque)]
pub struct ForumPostList {
    inner: Arc<core::ForumPosts>,
}

impl ForumPostList {
    /// The loaded posts, most recently active first, now and after every
    /// change.
    #[frb(sync)]
    pub fn watch(&self, sink: StreamSink<Vec<ForumPost>>) {
        let inner = self.inner.clone();
        RUNTIME.spawn(async move {
            let mut stream = Box::pin(inner.subscribe().await);
            while let Some(posts) = stream.next().await {
                if sink.add(posts.into_iter().map(Into::into).collect()).is_err() {
                    break;
                }
            }
        });
    }

    /// Load the next page. Returns `true` once there are no more.
    pub async fn paginate(&self) -> anyhow::Result<bool> {
        let inner = self.inner.clone();
        Ok(on_runtime(async move { inner.paginate().await }).await?)
    }
}
