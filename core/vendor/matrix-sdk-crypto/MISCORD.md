# The Matrix SDK's crypto crate, patched

`matrix-sdk-crypto` 0.20.0 from crates.io (Apache-2.0), with Miscord's
changes, marked `Miscord:` in the source. It's used in place of the
published crate through `[patch.crates-io]` in `core/Cargo.toml`.

What's changed: bridged rooms can be read with "only messages from verified
sessions" on.

A bridge such as mautrix-slack encrypts everything with one device, its
bot's, while its messages come from its users (`@slack_…`). The crate calls
that a mismatched sender and, needing trusted senders, won't decrypt it.
`miscord_bridges` (new) holds which rooms have which bridge, which Miscord
learns from the room's MSC2346 bridge state sent by the bot itself. In
`OlmMachine::get_room_event_verification_state`, a message keyed by that
bot's device, from a user on its server named with its prefix, is trusted
as the bot's device is rather than refused. Any other mismatch is still
refused.

To move to a newer crate: copy its `src`, `Cargo.toml` and `README.md`
here, add `src/miscord_bridges.rs` back to `lib.rs`, and carry over the
marked change in `machine/mod.rs`.
