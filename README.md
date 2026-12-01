# Miscord

A Matrix chat client with Discord-style servers, for desktop and mobile.
Rust core ([matrix-rust-sdk](https://github.com/matrix-org/matrix-rust-sdk)) with a Flutter UI, joined by [flutter_rust_bridge](https://cjycode.com/flutter_rust_bridge/).

What exists and what is planned: [ROADMAP.md](ROADMAP.md).

## Layout

```
core/                     Rust workspace
  crates/miscord-model    pure model: spaces → servers/categories/channels, roles → power levels
  crates/miscord-core     matrix-sdk: session, sync, server-list snapshots
  crates/miscord-bridge   flutter_rust_bridge API (crate name miscord_bridge)
app/                      Flutter app
  lib/src/rust/           generated bindings — don't edit
  rust_builder/           cargokit glue that builds miscord_bridge per platform
```

## Toolchain

- Flutter at `/Development/Flutter/bin`
- rustup's stable toolchain (`~/.cargo/bin`) with the Android targets
- `cargo install flutter_rust_bridge_codegen --version 2.13.0 --locked`

## Common commands

```sh
# Rust tests and lints
cd core && cargo test && cargo clippy --all-targets

# Sync tests against a throwaway Synapse in Docker (skipped without it)
scripts/test-homeserver.sh start
cd core && MISCORD_TEST_HOMESERVER=http://localhost:8008 cargo test --test homeserver
scripts/test-homeserver.sh stop

# Turning other apps down in calls, against a throwaway PulseAudio
scripts/test-pulse.sh start
cd core && MISCORD_TEST_PULSE=tcp:127.0.0.1:4713 cargo test -p miscord-core audio_devices
scripts/test-pulse.sh stop

# Regenerate bindings after changing anything under miscord-bridge/src/api
cd app && flutter_rust_bridge_codegen generate

# Flutter tests, then run on the desktop
cd app && flutter analyze && flutter test
cd app && flutter run -d linux

# Re-render the sample-data screenshots in app/test/screenshots/goldens
# after UI changes (uses made-up data, no homeserver needed)
cd app && flutter test --update-goldens test/screenshots
```

## Other clients

Miscord sticks to the spec and to Matrix proposals wherever they cover
something, and keeps its own `com.miscord.*` fields for what only it has.
[docs/matrix-fields.md](docs/matrix-fields.md) lists everything it stores,
for anyone building a client that wants to show the same things.

## Releases

Pushing a `v*` tag builds AppImages and Android APKs and drafts a GitHub
release; see [.github/RELEASING.md](.github/RELEASING.md).

## License

Miscord is under the [MIT License](LICENSE). The Inter font is under the
SIL Open Font License (`app/assets/fonts/Inter-LICENSE.txt`), and the
bundled colour themes come from the NED editor, most of them after MIT
licensed upstream themes (Nord, Dracula, Catppuccin, Solarized and others).
