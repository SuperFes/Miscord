# LiveKit's WebRTC bindings, patched

`webrtc-sys` 0.3.55 from crates.io (Apache-2.0), the version `livekit` 0.12
uses, with Miscord's changes marked `Miscord:` in the source. It's used in
place of the published crate through `[patch.crates-io]` in `core/Cargo.toml`.
Its tests aren't kept.

What's changed:

- `src/vaapi/vaapi_h264_encoder_wrapper.cpp`, `bitstream_put_ui`: writing a
  whole 32-bit value at a word boundary shifted the empty word by 32, which
  is undefined; built with clang it left the H.264 start code as
  `00 00 00 00`, and Mesa's VA-API driver (radeonsi) aborted the app with
  "buffer overflow detected" on the first frame it was handed, unable to
  find the NAL in the packed sequence header. Still there in 0.4.2.

To move to a newer version: copy the crate here (without `test`) and carry
over each `Miscord:` change, unless upstream has fixed it.
