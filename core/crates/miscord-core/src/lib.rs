//! Matrix client core for Miscord.
//!
//! Owns the matrix-sdk [`Client`](matrix_sdk::Client), persists the session,
//! runs sync, and after every sync publishes a fresh server tree built by
//! [`miscord_model::spaces`]. The Flutter UI only ever sees model types.

// matrix-sdk-ui timeline futures nest deeply enough to hit the default limit.
#![recursion_limit = "256"]

pub mod activity;
pub mod activity_art;
pub mod activity_players;
#[cfg(any(target_os = "linux", windows))]
pub mod activity_games;
#[cfg(target_os = "linux")]
pub mod activity_mpris;
pub mod activity_obs;
// Everywhere, for its reports, which only fill on Linux and Windows.
pub mod activity_rpc;
pub mod activity_servers;
#[cfg(windows)]
pub mod activity_smtc;
pub mod audio;
pub mod sound_schemes;
#[cfg(target_os = "linux")]
pub mod audio_devices;
#[cfg(target_os = "android")]
#[path = "audio_devices_android.rs"]
pub mod audio_devices;
#[cfg(any(windows, target_os = "ios"))]
#[path = "audio_devices_windows.rs"]
pub mod audio_devices;
pub mod auth;
pub mod bots;
pub mod bridged_rooms;
pub mod bot_commands;
pub mod hookshot;
pub mod calendar_busy;
pub mod calendar_feeds;
pub mod call_ink;
pub mod call_links;
pub mod call_quality;
pub mod call_reactions;
pub mod call_video;
pub mod call_watch;
pub mod stage;
pub mod jellyfin;
pub mod clips;
pub mod data_saver;
pub mod camera;
pub mod camera_backdrop;
pub mod qr_scan;
pub mod hw_video;
pub mod screen;
pub mod cadence;
pub mod vip;
pub mod calls;
pub mod code_links;
pub mod discord_bridge;
pub mod invites;
pub mod social_posts;
pub mod compose;
pub mod account_export;
pub mod account_handover;
pub mod account_history;
pub mod identity;
pub mod identity_warnings;
pub mod invite_rules;
pub mod anonymous_polls;
pub mod audit;
pub mod backgrounds;
pub mod automod;
pub mod desktop;
pub mod desktop_awake;
pub mod desktop_watch;
#[cfg(target_os = "linux")]
pub mod desktop_dbus;
#[cfg(target_os = "linux")]
pub mod desktop_krunner;
#[cfg(target_os = "linux")]
pub mod desktop_mpris;
#[cfg(windows)]
pub mod desktop_pipe;
pub mod dehydration;
pub mod devices;
pub mod discover;
pub mod dms;
pub mod friends;
pub mod join;
pub mod room_state;
pub mod effects;
pub mod emotes;
pub mod pack_import;
pub mod formats;
pub mod forward;
pub mod heic;
pub mod gifs;
pub mod history_share;
pub mod link_preview;
pub mod live;
pub mod location;
pub mod lockdown;
pub mod mentions;
pub mod net;
pub mod zsync;
pub mod update_signature;
pub mod resume_sends;
pub mod message_status;
pub mod message_lang;
pub mod message_time;
pub mod new_sessions;
pub mod notes;
pub mod notifications;
pub mod notify_rules;
pub mod own_sounds;
pub mod out_of_office;
pub mod ownership;
pub mod pictures;
pub mod pins;
pub mod polls;
pub mod prompts;
pub mod workflow_keys;
pub mod workflows;
pub mod presence;
pub mod privacy;
pub mod reaction_notifications;
pub mod responses;
pub mod catch_up;
pub mod read_aloud;
pub mod read_here;
pub mod recent_emoji;
pub mod roles;
pub mod scheduled;
pub mod profile_cache;
pub mod profiles;
pub mod search;
pub mod recurrence;
pub mod server_events;
pub mod servers;
pub mod media;
pub mod members;
pub mod moderation;
pub mod lastfm;
pub mod scrobble;
pub mod session;
pub mod snapshot;
pub mod speech;
pub mod spelling;
pub mod super_reactions;
pub mod thread_follows;
mod tokens;
pub mod checklists;
pub mod lfg;
pub mod linked_accounts;
pub mod linked_roles;
pub mod game_servers;
pub mod disappearing;
pub mod docs;
pub mod forum;
pub mod insights;
pub mod threads;
pub mod transcripts;
pub mod timeline;
pub mod unreads;
pub mod upgrades;
pub mod carry_on;
pub mod chat_bridges;
pub mod limits;
pub mod user_tags;
pub mod verification;
pub mod video_frames;
pub mod webm_frames;
pub mod videos;
pub mod voice_messages;
pub mod voice_status;

pub use miscord_model as model;
pub use session::{Error, Profile, Recovery, Security, Session, SessionEvent, SyncState};
