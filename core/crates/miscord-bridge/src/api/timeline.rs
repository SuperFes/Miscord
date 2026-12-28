//! A room timeline handle for Dart.

use std::sync::Arc;

use flutter_rust_bridge::frb;
use futures_util::StreamExt;
use miscord_core::threads::ThreadList as CoreThreadList;
use miscord_core::timeline::{RoomTimeline as CoreTimeline, Upload};

use crate::api::client::{on_runtime, MiscordClient, RUNTIME};
use crate::api::timeline_types::{Draft, EditVersion, PollTally, PromptAnswer, PromptFieldValue, ExternalGif, FoundPack, ImagePack, ItemId, NewPackImage, PackFileRead, PackImage, PackImageFailure, PackServer, RoomPacks, ThreadItem, TimelineDiff, TimelineKind, UploadOptions};
use crate::frb_generated::StreamSink;

#[frb(opaque)]
pub struct RoomTimeline {
    inner: Arc<CoreTimeline>,
}

impl MiscordClient {
    /// Open a joined room's timeline, or with `thread` (a root event ID) one
    /// thread's. Keep the handle while it's on screen.
    pub async fn open_timeline(
        &self,
        room_id: String,
        kind: TimelineKind,
        thread: Option<String>,
    ) -> anyhow::Result<RoomTimeline> {
        let session = self.session();
        let inner = on_runtime(async move { session.timeline(&room_id, kind.into(), thread.as_deref()).await }).await?;
        Ok(RoomTimeline { inner: Arc::new(inner) })
    }

    /// A room's history around `event_id`, for a message too old to scroll
    /// back to in the live timeline. New messages don't arrive in it.
    pub async fn open_timeline_around(
        &self,
        room_id: String,
        kind: TimelineKind,
        event_id: String,
    ) -> anyhow::Result<RoomTimeline> {
        let session = self.session();
        let inner = on_runtime(async move { session.timeline_around(&room_id, kind.into(), &event_id).await }).await?;
        Ok(RoomTimeline { inner: Arc::new(inner) })
    }

    /// A room's pinned messages, oldest first, kept up to date as they're
    /// pinned and unpinned.
    pub async fn open_pinned_timeline(&self, room_id: String, kind: TimelineKind) -> anyhow::Result<RoomTimeline> {
        let session = self.session();
        let inner = on_runtime(async move { session.pinned_timeline(&room_id, kind.into()).await }).await?;
        Ok(RoomTimeline { inner: Arc::new(inner) })
    }

    /// Stream a room's pinned event IDs: the current ones first, then each change.
    #[frb(sync)]
    pub fn watch_pins(&self, room_id: String, sink: StreamSink<Vec<String>>) -> anyhow::Result<()> {
        let (now, changes) = self.session().pins(&room_id)?;
        RUNTIME.spawn(async move {
            if sink.add(now).is_err() {
                return;
            }
            let mut changes = Box::pin(changes);
            while let Some(ids) = changes.next().await {
                if sink.add(ids).is_err() {
                    break;
                }
            }
        });
        Ok(())
    }

    /// Whether we may pin and unpin messages in a room.
    pub async fn can_pin(&self, room_id: String) -> anyhow::Result<bool> {
        let session = self.session();
        Ok(on_runtime(async move { session.can_pin(&room_id).await }).await?)
    }

    /// Pin a message, or with `pinned` false unpin it.
    pub async fn set_pinned(&self, room_id: String, event_id: String, pinned: bool) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.set_pinned(&room_id, &event_id, pinned).await }).await?)
    }

    /// Forwards a message from `room_id` into each room of `to`, after
    /// `comment` where given. Returns the rooms it couldn't go to, as
    /// "room ID: why".
    pub async fn forward_message(
        &self,
        room_id: String,
        event_id: String,
        to: Vec<String>,
        comment: Option<Draft>,
    ) -> anyhow::Result<Vec<String>> {
        let session = self.session();
        let comment = comment.map(miscord_core::compose::Draft::from);
        let failed = on_runtime(async move {
            session.forward_message(&room_id, &event_id, &to, comment.as_ref()).await
        })
        .await?;
        Ok(failed.into_iter().map(|(room, why)| format!("{room}: {why}")).collect())
    }

    /// Sends a poll in a room (in `thread` where given): `max_selections`
    /// answers each, results shown as votes come in when `disclosed`,
    /// ending by itself at `ends_at` (ms since the epoch) where given.
    #[allow(clippy::too_many_arguments)]
    pub async fn send_poll(
        &self,
        room_id: String,
        thread: Option<String>,
        question: String,
        answers: Vec<String>,
        max_selections: u32,
        disclosed: bool,
        ends_at: Option<u64>,
        anonymous: bool,
    ) -> anyhow::Result<String> {
        let session = self.session();
        Ok(on_runtime(async move {
            session
                .send_poll(&room_id, thread.as_deref(), &question, &answers, max_selections, disclosed, ends_at, anonymous)
                .await
        })
        .await?)
    }

    /// Sends where we are, once: `latitude` and `longitude` in degrees,
    /// `accuracy` in metres, with what the place is if said.
    pub async fn send_location(
        &self,
        room_id: String,
        latitude: f64,
        longitude: f64,
        accuracy: Option<f64>,
        description: Option<String>,
    ) -> anyhow::Result<()> {
        let session = self.session();
        let at = miscord_core::location::Position { latitude, longitude, accuracy_m: accuracy };
        Ok(on_runtime(async move { session.send_location(&room_id, at, description.as_deref()).await }).await?)
    }

    /// Starts sharing where we are live in `room_id` for `for_ms`.
    pub async fn start_live_location(
        &self,
        room_id: String,
        for_ms: u64,
        description: Option<String>,
    ) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.start_live_location(&room_id, for_ms, description).await }).await?)
    }

    /// Where we are now, to the live share in `room_id`; false when it's
    /// no longer live.
    pub async fn send_live_position(
        &self,
        room_id: String,
        latitude: f64,
        longitude: f64,
        accuracy: Option<f64>,
    ) -> anyhow::Result<bool> {
        let session = self.session();
        let at = miscord_core::location::Position { latitude, longitude, accuracy_m: accuracy };
        Ok(on_runtime(async move { session.send_live_position(&room_id, at).await }).await?)
    }

    /// Stops sharing where we are live in `room_id`.
    pub async fn stop_live_location(&self, room_id: String) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.stop_live_location(&room_id).await }).await?)
    }

    /// Whether our server can count anonymous votes.
    pub async fn anonymous_polls(&self) -> bool {
        let session = self.session();
        on_runtime(async move { session.anonymous_polls().await }).await
    }

    /// An anonymous poll's totals, from its `counter`.
    pub async fn poll_tally(&self, room_id: String, event_id: String, counter: String) -> anyhow::Result<PollTally> {
        let session = self.session();
        Ok(on_runtime(async move { session.poll_tally(&room_id, &event_id, &counter).await }).await?.into())
    }

    /// Votes in an anonymous poll: the answers picked, none to take it back.
    pub async fn anonymous_vote(
        &self,
        room_id: String,
        event_id: String,
        counter: String,
        answers: Vec<String>,
    ) -> anyhow::Result<PollTally> {
        let session = self.session();
        Ok(on_runtime(async move { session.anonymous_vote(&room_id, &event_id, &counter, &answers).await }).await?.into())
    }

    /// Ends an anonymous poll of ours at its counter.
    pub async fn end_anonymous_poll(&self, room_id: String, event_id: String, counter: String) -> anyhow::Result<PollTally> {
        let session = self.session();
        Ok(on_runtime(async move { session.end_anonymous_poll(&room_id, &event_id, &counter).await }).await?.into())
    }

    /// The custom emoji and sticker packs usable in a room.
    pub async fn image_packs(&self, room_id: String) -> anyhow::Result<Vec<ImagePack>> {
        let session = self.session();
        let packs = on_runtime(async move { session.image_packs(&room_id).await }).await?;
        Ok(packs.into_iter().map(Into::into).collect())
    }

    /// A room's (or server's) own packs, for managing them.
    pub async fn room_packs(&self, room_id: String) -> anyhow::Result<RoomPacks> {
        let session = self.session();
        let (packs, can_edit, new_pack_id) = on_runtime(async move {
            let (packs, can_edit) = session.room_packs(&room_id).await?;
            anyhow::Ok((packs, can_edit, session.new_room_pack_id(&room_id)?))
        })
        .await?;
        Ok(RoomPacks { packs: packs.into_iter().map(Into::into).collect(), can_edit, new_pack_id })
    }

    /// Our own pack, which may have no images yet. Its ID is `user`.
    pub async fn personal_pack(&self) -> ImagePack {
        let session = self.session();
        on_runtime(async move { session.personal_pack().await }).await.into()
    }

    /// Upload a picture into a pack under `shortcode`.
    pub async fn add_pack_image(
        &self,
        pack_id: String,
        shortcode: String,
        data: Vec<u8>,
        filename: String,
        emoticon: bool,
        sticker: bool,
    ) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move {
            session.add_pack_image(&pack_id, &shortcode, data, &filename, emoticon, sticker).await
        })
        .await?)
    }

    pub async fn remove_pack_image(&self, pack_id: String, shortcode: String) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.remove_pack_image(&pack_id, &shortcode).await }).await?)
    }

    /// Uploads several pictures into a pack at once, saving it once. Returns
    /// those that couldn't be added.
    pub async fn add_pack_images(
        &self,
        pack_id: String,
        images: Vec<NewPackImage>,
        emoticon: bool,
        sticker: bool,
    ) -> anyhow::Result<Vec<PackImageFailure>> {
        let session = self.session();
        let images = images.into_iter().map(|i| (i.shortcode, i.data, i.filename)).collect();
        let failed = on_runtime(async move { session.add_pack_images(&pack_id, images, emoticon, sticker).await }).await?;
        Ok(failed.into_iter().map(|(shortcode, error)| PackImageFailure { shortcode, error }).collect())
    }

    /// Uploads pictures into a server we may change as a new pack named
    /// `name`, saving it once. Returns those that couldn't be added.
    pub async fn add_pack_images_as_pack(
        &self,
        room_id: String,
        name: String,
        images: Vec<NewPackImage>,
        emoticon: bool,
        sticker: bool,
    ) -> anyhow::Result<Vec<PackImageFailure>> {
        let session = self.session();
        let images = images.into_iter().map(|i| (i.shortcode, i.data, i.filename)).collect();
        let failed =
            on_runtime(async move { session.add_pack_images_as_pack(&room_id, &name, images, emoticon, sticker).await })
                .await?;
        Ok(failed.into_iter().map(|(shortcode, error)| PackImageFailure { shortcode, error }).collect())
    }

    /// Every pack in the rooms and servers we're in, ours first, then
    /// servers', then the rest.
    pub async fn browse_packs(&self) -> Vec<FoundPack> {
        let session = self.session();
        on_runtime(async move { session.browse_packs().await }).await.into_iter().map(Into::into).collect()
    }

    /// The packs of the room at a link (an address, room ID, `matrix.to` or
    /// `matrix:` link), whether we're in it or not.
    pub async fn packs_at(&self, link: String) -> anyhow::Result<Vec<FoundPack>> {
        let session = self.session();
        Ok(on_runtime(async move { session.packs_at(&link).await }).await?.into_iter().map(Into::into).collect())
    }

    /// The servers whose emoji we may change, by name.
    pub async fn pack_servers(&self) -> Vec<PackServer> {
        let session = self.session();
        on_runtime(async move { session.pack_servers().await })
            .await
            .into_iter()
            .map(|(room_id, name, avatar_url)| PackServer { room_id, name, avatar_url })
            .collect()
    }

    /// Adds pictures from another pack or a message to one of ours, re-using
    /// them rather than uploading them again: how many went in (those it
    /// has already are skipped).
    pub async fn copy_pack_images(&self, pack_id: String, images: Vec<PackImage>) -> anyhow::Result<u32> {
        let session = self.session();
        let images: Vec<miscord_core::emotes::PackImage> = images.into_iter().map(Into::into).collect();
        let added = on_runtime(async move { session.copy_pack_images(&pack_id, &images).await }).await?;
        Ok(u32::try_from(added).unwrap_or(u32::MAX))
    }

    /// Copies a whole pack into a server we may change, as a pack of its
    /// own: the new pack's ID.
    pub async fn copy_pack_into(&self, room_id: String, pack: ImagePack) -> anyhow::Result<String> {
        let session = self.session();
        let pack: miscord_core::emotes::Pack = pack.into();
        Ok(on_runtime(async move { session.copy_pack_into(&room_id, &pack).await }).await?)
    }

    /// Gives a pack's image a new shortcode.
    pub async fn rename_pack_image(&self, pack_id: String, old: String, new: String) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.rename_pack_image(&pack_id, &old, &new).await }).await?)
    }

    /// A pack's name, or none for its room's.
    pub async fn set_pack_name(&self, pack_id: String, name: Option<String>) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.set_pack_name(&pack_id, name.as_deref()).await }).await?)
    }

    /// A pack's icon from picture bytes, or none for its room's.
    pub async fn set_pack_icon(&self, pack_id: String, data: Option<Vec<u8>>, filename: String) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.set_pack_icon(&pack_id, data.map(|d| (d, filename))).await }).await?)
    }

    /// The room packs we enabled in every room, by ID.
    pub async fn packs_enabled_everywhere(&self) -> Vec<String> {
        let session = self.session();
        on_runtime(async move { session.packs_enabled_everywhere().await }).await
    }

    /// Makes a room's pack usable in every room of ours, or only its own.
    pub async fn set_pack_everywhere(&self, pack_id: String, enabled: bool) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.set_pack_everywhere(&pack_id, enabled).await }).await?)
    }

    /// A joined room's threads. Keep the handle while the list is on screen.
    pub async fn open_threads(&self, room_id: String) -> anyhow::Result<ThreadList> {
        let session = self.session();
        let inner = on_runtime(async move { session.threads(&room_id) }).await?;
        Ok(ThreadList { inner: Arc::new(inner) })
    }

    /// When we last read a room (milliseconds), by our newest read receipt
    /// covering `thread`: that thread's own with a root, or the unthreaded
    /// one, which covers the whole room. `None` when there's none we know.
    pub async fn read_at(&self, room_id: String, thread: Option<String>) -> anyhow::Result<Option<u64>> {
        let session = self.session();
        Ok(on_runtime(async move { session.read_at(&room_id, thread.as_deref()).await }).await?)
    }

    /// Whether we follow the thread from `root`: every reply in it notifies,
    /// even where the channel only notifies for mentions.
    pub async fn thread_following(&self, room_id: String, root: String) -> anyhow::Result<bool> {
        let session = self.session();
        Ok(on_runtime(async move { session.thread_following(&room_id, &root).await }).await?)
    }

    pub async fn set_thread_following(&self, room_id: String, root: String, follow: bool) -> anyhow::Result<()> {
        let session = self.session();
        Ok(on_runtime(async move { session.set_thread_following(&room_id, &root, follow).await }).await?)
    }
}

#[frb(opaque)]
pub struct ThreadList {
    inner: Arc<CoreThreadList>,
}

impl ThreadList {
    /// The loaded threads, newest activity first, now and after every change.
    #[frb(sync)]
    pub fn watch(&self, sink: StreamSink<Vec<ThreadItem>>) {
        let inner = self.inner.clone();
        RUNTIME.spawn(async move {
            let mut stream = Box::pin(inner.subscribe());
            while let Some(items) = stream.next().await {
                if sink.add(items.into_iter().map(Into::into).collect()).is_err() {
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

impl RoomTimeline {
    /// How many bytes `text`, sent here, would be over the server's limit
    /// on a message; 0 when it fits.
    #[frb(sync)]
    pub fn message_over(&self, text: String) -> u64 {
        self.inner.message_over(&text)
    }

    /// Stream of diffs; the first is always a `Reset` with the current entries.
    #[frb(sync)]
    pub fn watch(&self, sink: StreamSink<Vec<TimelineDiff>>) {
        let inner = self.inner.clone();
        RUNTIME.spawn(async move {
            let (initial, mut stream) = inner.subscribe().await;
            let reset = vec![TimelineDiff::Reset { values: initial.into_iter().map(Into::into).collect() }];
            if sink.add(reset).is_err() {
                return;
            }
            while let Some(diffs) = stream.next().await {
                if sink.add(diffs.into_iter().map(Into::into).collect()).is_err() {
                    break;
                }
            }
        });
    }

    /// Stream of who else is typing, after every change.
    #[frb(sync)]
    pub fn watch_typing(&self, sink: StreamSink<Vec<String>>) {
        let inner = self.inner.clone();
        RUNTIME.spawn(async move {
            let mut stream = Box::pin(inner.typing());
            while let Some(users) = stream.next().await {
                if sink.add(users).is_err() {
                    break;
                }
            }
        });
    }

    /// Whether we're typing. Cheap to call often; repeats aren't sent.
    pub async fn set_typing(&self, typing: bool) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        Ok(on_runtime(async move { inner.set_typing(typing).await }).await?)
    }

    /// Load older messages. Returns `true` once the start of the room is reached.
    pub async fn paginate_back(&self, count: u16) -> anyhow::Result<bool> {
        let inner = self.inner.clone();
        Ok(on_runtime(async move { inner.paginate_back(count).await }).await?)
    }

    /// Load newer messages into a timeline opened around a message. Returns
    /// `true` once the newest message is in.
    pub async fn paginate_forward(&self, count: u16) -> anyhow::Result<bool> {
        let inner = self.inner.clone();
        Ok(on_runtime(async move { inner.paginate_forward(count).await }).await?)
    }

    /// Send what was written, optionally replying to `reply_to` (an event ID).
    pub async fn send(&self, draft: Draft, reply_to: Option<String>) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        let draft = draft.into();
        Ok(on_runtime(async move { inner.send(&draft, reply_to.as_deref()).await }).await?)
    }

    /// Sends `bot`'s command `name`, its arguments as written in a box
    /// each (`id` the argument's name), optionally replying to `reply_to`.
    pub async fn send_bot_command(
        &self,
        bot: String,
        name: String,
        written: Vec<PromptFieldValue>,
        silent: bool,
        reply_to: Option<String>,
    ) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        let written: Vec<(String, String)> = written.into_iter().map(|f| (f.id, f.value)).collect();
        Ok(on_runtime(async move {
            inner.send_bot_command(&bot, &name, &written, silent, reply_to.as_deref()).await
        })
        .await?)
    }

    /// Votes in a poll: the answers picked, none to take our vote back.
    pub async fn vote(&self, item: ItemId, answers: Vec<String>) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        Ok(on_runtime(async move { inner.vote(&item.into(), answers).await }).await?)
    }

    /// Ends a poll now.
    pub async fn end_poll(&self, item: ItemId) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        Ok(on_runtime(async move { inner.end_poll(&item.into()).await }).await?)
    }

    /// Answers a bot's prompt on `item`: a reply in its thread the bot reads.
    pub async fn answer_prompt(&self, item: ItemId, prompt_id: String, answer: PromptAnswer) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        Ok(on_runtime(async move { inner.answer_prompt(&item.into(), &prompt_id, answer.into()).await }).await?)
    }

    /// Send a pack image as a sticker.
    pub async fn send_sticker(&self, image: PackImage) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        Ok(on_runtime(async move { inner.send_sticker(&image.into()).await }).await?)
    }

    /// Send a GIF or sticker from the GIF search, as its link.
    pub async fn send_gif(&self, gif: ExternalGif) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        Ok(on_runtime(async move { inner.send_gif(&gif.into()).await }).await?)
    }

    /// Upload the file at `path` and send it, with an optional Markdown caption.
    pub async fn send_file(
        &self,
        path: String,
        caption: Option<Draft>,
        reply_to: Option<String>,
        options: UploadOptions,
    ) -> anyhow::Result<()> {
        self.send_upload(Upload::Path(path.into()), caption, reply_to, options).await
    }

    /// Send in-memory data, such as a pasted image, as `filename`.
    pub async fn send_bytes(
        &self,
        data: Vec<u8>,
        filename: String,
        caption: Option<Draft>,
        reply_to: Option<String>,
        options: UploadOptions,
    ) -> anyhow::Result<()> {
        self.send_upload(Upload::Bytes { data, filename }, caption, reply_to, options).await
    }

    /// Send a recorded voice message, replying to `reply_to` where given.
    pub async fn send_voice(&self, clip: crate::api::voice_messages::VoiceClip, reply_to: Option<String>) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        Ok(on_runtime(async move { inner.send_voice(clip.into(), reply_to.as_deref()).await }).await?)
    }

    async fn send_upload(
        &self,
        upload: Upload,
        caption: Option<Draft>,
        reply_to: Option<String>,
        options: UploadOptions,
    ) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        let caption = caption.map(Into::into);
        Ok(on_runtime(async move {
            inner.send_attachment(upload, caption.as_ref(), reply_to.as_deref(), options.into()).await
        })
        .await?)
    }

    pub async fn edit(&self, item: ItemId, draft: Draft) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        let draft = draft.into();
        Ok(on_runtime(async move { inner.edit(&item.into(), &draft).await }).await?)
    }

    /// Takes the link previews off one of our messages.
    pub async fn remove_previews(&self, item: ItemId) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        Ok(on_runtime(async move { inner.remove_previews(&item.into()).await }).await?)
    }

    pub async fn toggle_reaction(&self, item: ItemId, key: String) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        Ok(on_runtime(async move { inner.toggle_reaction(&item.into(), &key).await }).await?)
    }

    /// The super reactions on the messages loaded, which the timeline itself
    /// doesn't keep: so they stay super after a restart.
    pub async fn super_reactions(&self) -> Vec<crate::api::types::SuperReaction> {
        let inner = self.inner.clone();
        on_runtime(async move { inner.super_reactions().await }).await.into_iter().map(Into::into).collect()
    }

    /// Reacts with `key` as a super reaction, shown off with a burst.
    pub async fn send_super_reaction(&self, item: ItemId, key: String) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        Ok(on_runtime(async move { inner.send_super_reaction(&item.into(), &key).await }).await?)
    }

    pub async fn redact(&self, item: ItemId, reason: Option<String>) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        Ok(on_runtime(async move { inner.redact(&item.into(), reason.as_deref()).await }).await?)
    }

    /// Reports a message to the homeserver's admins.
    pub async fn report(&self, item: ItemId, reason: Option<String>) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        Ok(on_runtime(async move { inner.report(&item.into(), reason.as_deref()).await }).await?)
    }

    /// What a message said before each of its edits, oldest first, ending
    /// with what it says now.
    pub async fn edit_history(&self, event_id: String) -> anyhow::Result<Vec<EditVersion>> {
        let inner = self.inner.clone();
        let versions = on_runtime(async move { inner.edit_history(&event_id).await }).await?;
        Ok(versions.into_iter().map(Into::into).collect())
    }

    pub async fn fetch_reply(&self, event_id: String) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        Ok(on_runtime(async move { inner.fetch_reply(&event_id).await }).await?)
    }

    /// Whether to show link previews in this room: not in encrypted rooms,
    /// where asking would tell the homeserver what was linked.
    pub async fn previews_allowed(&self) -> bool {
        let inner = self.inner.clone();
        on_runtime(async move { inner.previews_allowed().await }).await
    }

    /// Whether to show link previews the sender bundled in their message:
    /// unless previews are off, here or everywhere.
    pub async fn bundled_previews_allowed(&self) -> bool {
        let inner = self.inner.clone();
        on_runtime(async move { inner.bundled_previews_allowed().await }).await
    }

    pub async fn mark_read(&self) -> anyhow::Result<()> {
        let inner = self.inner.clone();
        Ok(on_runtime(async move { inner.mark_read().await }).await?)
    }
}

/// Reads an emoji pack from elsewhere before it's added: a zip of pictures,
/// Misskey's export, a Pleroma or Akkoma pack, or a pack's JSON from Matrix.
pub fn read_pack_file(data: Vec<u8>, filename: String) -> anyhow::Result<PackFileRead> {
    miscord_core::pack_import::read(&data, &filename).map(Into::into).map_err(anyhow::Error::msg)
}
