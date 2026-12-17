# LiveKit's Rust SDK, patched

LiveKit's `livekit` crate 0.12.2 from crates.io (Apache-2.0), with Miscord's
changes, marked `Miscord:` in the source. It's used in place of the
published crate through `[patch.crates-io]` in `core/Cargo.toml`. Only
`src`, `build.rs` and the manifest are kept; its examples and tests aren't.

What's changed, all for stereo sound, which the SDK doesn't send (the JS
SDK does):

- `TrackPublishOptions::stereo`: asks the server for a stereo track
  (`AddTrackRequest.stereo`, `TF_STEREO`).
- The publisher's answer gets `stereo=1` on the Opus fmtp of that track's
  m-section, found by its msid in the offer sent, or libwebrtc's encoder
  folds it to mono.
- The subscriber's answer keeps `stereo=1` where the server offered it, so
  it's decoded in stereo.

To move to a newer SDK: copy its `src`, `build.rs` and `Cargo.toml` here
(dropping the `[[example]]` and `[[test]]` targets) and carry over each
`Miscord:` change, then run `a_screens_sound_arrives_in_stereo` against the
test homeserver (`scripts/test-homeserver.sh start`).
