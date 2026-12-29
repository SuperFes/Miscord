# Ruma's client API crate, patched

`ruma-client-api` 0.26.0 from crates.io (MIT), with Miscord's change,
marked `Miscord:` in the source. It's used in place of the published crate
through `[patch.crates-io]` in `core/Cargo.toml`.

What's changed: the answer to the thread subscriptions catch-up (MSC4308,
`threads/get_thread_subscriptions_changes.rs`) reads a `subscribed` or
`unsubscribed` list that's left out as empty. Ruma leaves an empty list
out when writing one but required both when reading, and a server that
leaves one out (Synapse does, when nothing was unsubscribed) made every
answer fail. The SDK's catch-up asks again straight away when one fails,
so that was about a dozen requests a second, for as long as the app ran.

To move to a newer crate: copy its `src`, `Cargo.toml`, `README.md` and
`build.rs` here and carry over the marked change, unless Ruma has fixed it
(the two maps take `default`), in which case drop this patch.
