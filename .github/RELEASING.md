# Releasing

`.github/workflows/release.yml` builds:

- `Miscord-<version>-x86_64.AppImage` and `Miscord-<version>-aarch64.AppImage`
- `Miscord-<version>-android-{arm64-v8a,armeabi-v7a,x86_64,universal}.apk`
- `Miscord-<version>-windows-x64.zip`: unzip anywhere and run `miscord.exe`
- `SHA256SUMS`

## Cutting a release

Write the notes first, in `app/assets/notes/<version>.md` (Markdown,
`###` headings, like the ones there). They're bundled with the app, shown
once after an update and under Settings → About, and the workflow uses
them for the GitHub release, with a "Full Changelog" link added. Without
the file, the app has nothing to show and the release gets GitHub's
generated notes.

If `core/Cargo.lock` changed since the last release, refresh the Rust
licences shown under Settings → About first (a test fails when they're
behind): build the Rust library once, then run `scripts/rust-licenses.py`
and commit `app/assets/licenses/rust.json`.

```sh
git tag -s v0.1.0 -m "Miscord 0.1.0"   # or -a if you don't sign tags
git push origin v0.1.0
```

The workflow drafts a GitHub release named after the tag, with those
notes and the files attached. Check it and publish it.
A tag with a hyphen (`v0.2.0-beta.1`) is marked as a pre-release.

To get the files without releasing, run **Release** from the Actions tab
(*Run workflow*); they show up as artifacts on the run, versioned
`dev-<commit>`.

## Update signing key

Miscord puts no update in place (the AppImage, Windows) unless the
release's `SHA256SUMS` carries its signature, `SHA256SUMS.sig`, made by
the release workflow with an Ed25519 key. The public half is built into
Miscord (`core/crates/miscord-core/src/update_signature.rs`); tag builds
refuse to run without the private half, or with another key.

It's in the maintainer's keyring, made once with:

```sh
openssl genpkey -algorithm ed25519 | secret-tool store \
  --label='Miscord update signing key (Ed25519)' service miscord key update-signing
```

and given to GitHub, from the keyring, as the `UPDATE_SIGNING_KEY` secret:

```sh
secret-tool lookup service miscord key update-signing | gh secret set UPDATE_SIGNING_KEY
```

Back it up as the Android key is. Losing it means a new key, built into
a release people download by hand once; a leaked one means the same, soon.

## Android signing key

Android only installs an update signed with the same key as the installed
app, so every release must use one key, kept forever. Tag builds refuse to
run without it; manual runs fall back to a throwaway debug key.

Create it once, somewhere that isn't the repository:

```sh
keytool -genkeypair -keystore miscord-release.jks -storetype PKCS12 \
  -alias miscord -keyalg RSA -keysize 4096 -validity 10000 \
  -dname "CN=Miscord"
```

Then give it to GitHub as repository secrets; `gh` reads each value from
stdin, so nothing lands in shell history:

```sh
base64 -w0 miscord-release.jks | gh secret set ANDROID_KEYSTORE_BASE64
gh secret set ANDROID_KEYSTORE_PASSWORD   # prompts
gh secret set ANDROID_KEY_ALIAS --body miscord
```

`ANDROID_KEY_PASSWORD` is only needed if the key's password differs from
the keystore's (PKCS12 keystores use one password for both).

Back up the `.jks` file and its password, for example in your password
manager, then delete the loose copy. Losing it means users have to
uninstall to get updates.

Locally, a release build is signed with the same key when these are set
(pull the password from your keyring rather than typing it in):

```sh
MISCORD_KEYSTORE=/path/to/miscord-release.jks \
MISCORD_KEYSTORE_PASSWORD=... MISCORD_KEY_ALIAS=miscord \
flutter build apk --release
```

## AppImage

`app/linux/packaging/build-appimage.sh` packs the bundle from
`flutter build linux --release` with linuxdeploy and its GTK plugin,
bringing along libmpv, libsecret and the GTK stack. It is built on
Ubuntu 22.04 so it runs on distros with glibc 2.35 or newer. The
keychain needs a Secret Service (GNOME Keyring, KWallet 6, KeePassXC…)
running on the host.

## Windows

`flutter build windows --release` on GitHub's Windows runner, zipped as
it comes out of `build/windows/x64/runner/Release`. Voice calls have no
sound there yet (`cfg(voice)` is Linux and Android), spell checking finds
no Hunspell dictionaries unless `DICPATH` points at some, and the zip
isn't code-signed, so SmartScreen warns on first run.
