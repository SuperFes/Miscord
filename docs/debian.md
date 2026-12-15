# Miscord on Debian

Each release has a Debian package for amd64 and arm64, built on Debian 13
(trixie) against the system's own libraries: GTK, libmpv, libsecret and the
rest. It installs on Debian 13 and later, and on Ubuntu 25.04 and later.

## Installing from the apt repository

```sh
sudo install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://superfes.github.io/Miscord/miscord.gpg | sudo tee /etc/apt/keyrings/miscord.gpg > /dev/null
echo "deb [signed-by=/etc/apt/keyrings/miscord.gpg] https://superfes.github.io/Miscord stable main" \
  | sudo tee /etc/apt/sources.list.d/miscord.list
sudo apt update
sudo apt install miscord
```

After that, `apt upgrade` brings each new release. Miscord installed this way
doesn't offer updates itself: apt brings them.

To install a single package instead, download `miscord_<version>_<arch>.deb`
from the release and run `sudo apt install ./miscord_<version>_<arch>.deb`.

The players of YouTube and other sites inside Miscord need Qt WebEngine. It's
only suggested, as it's large: `sudo apt install libqt6webenginequick6`.

## What's in it

- `/usr/lib/miscord`: Miscord, its own libraries, and `miscord-ctl`
- `/usr/bin/miscord`: starts it; `miscord ctl …` is `miscord-ctl`
- the desktop file, icon and AppStream metadata, under `/usr/share`

## Building one

On Debian, after `flutter build linux --release` in `app/`:

```sh
linux/packaging/build-deb.sh 0.33.0
```

To build it all in a clean Debian container, as the release does:

```sh
docker run --rm -v "$PWD/..:/src" -w /src/app -v ~/deb-cache:/cache \
  -e BUILD_NAME=0.33.0 -e FLUTTER_VERSION=3.50.1 debian:trixie \
  linux/packaging/build-deb-in-debian.sh
```

## The repository (for maintainers)

The release workflow's `apt` job publishes the repository to GitHub Pages
when a release is tagged. It needs three things set up once:

1. **A signing key**, kept as the `APT_SIGNING_KEY` secret: an armoured
   private key with no passphrase, used only for this.

   ```sh
   export GNUPGHOME=$(mktemp -d)
   gpg --batch --passphrase '' --quick-gen-key 'Miscord apt repository' ed25519 sign 5y
   gpg --armor --export-secret-keys | gh secret set APT_SIGNING_KEY
   gpg --armor --export > docs/apt/miscord.asc   # kept in the repository too
   rm -rf "$GNUPGHOME"
   ```

2. **GitHub Pages** on, with "GitHub Actions" as its source (Settings → Pages).
3. **Release tags allowed to publish it.** Pages' environment only lets
   `main` deploy at first, and the repository is published from a release's
   tag. In Settings → Environments → github-pages → Deployment branches and
   tags, add a tag rule `v*`, or:

   ```sh
   gh api -X POST repos/SuperFes/Miscord/environments/github-pages/deployment-branch-policies \
     -f name='v*' -f type=tag
   ```

Only the newest release's packages are kept: apt only needs the newest.
