// matrix-sdk-ui timeline futures nest deeply enough to hit the default limit.
#![recursion_limit = "256"]

#[cfg(target_os = "android")]
mod android;
pub mod api;
mod frb_generated;
mod logging;
mod problems;
#[cfg(any(target_os = "android", test))]
mod screen_sound;
mod video;
