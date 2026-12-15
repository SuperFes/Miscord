#!/usr/bin/env bash
# Packs a `flutter build linux --release` bundle into a Debian package, for
# the Debian (or Ubuntu) it was built on: the system's own GTK, libmpv and
# the rest, worked out by dpkg-shlibdeps, rather than bundled as the
# AppImage does.
#
#   linux/packaging/build-deb.sh <build name> [arch]
#
# Run from app/, on the Debian it's for, with dpkg-dev. <build name> is the
# app's version (0.33.0, or 0.0.0-dev.<commit>). Writes
# build/miscord_<version>_<arch>.deb.
set -euo pipefail

build_name=${1:?usage: build-deb.sh <build name> [arch]}
arch=${2:-$(dpkg --print-architecture)}
case $arch in
  amd64) flutter_arch=x64 ;;
  arm64) flutter_arch=arm64 ;;
  *) echo "unsupported architecture $arch" >&2; exit 1 ;;
esac
# A dev build sorts before the release it leads to: 0.0.0~dev.abc1234.
version=${build_name//-/\~}

here=$(cd "$(dirname "$0")" && pwd)
bundle=build/linux/$flutter_arch/release/bundle
work=build/deb
root=$work/miscord_${version}_$arch
out=build/miscord_${version}_$arch.deb

if [[ ! -x $bundle/miscord ]]; then
  echo "no release bundle at $bundle; run flutter build linux --release first" >&2
  exit 1
fi

rm -rf "$work"
lib=$root/usr/lib/miscord
mkdir -p "$lib" "$root/usr/bin" "$root/DEBIAN"
cp -a "$bundle/miscord" "$bundle/lib" "$bundle/data" "$lib/"
# Our API from the command line (core/crates/miscord-ctl): `miscord ctl mute`.
if [[ -x $bundle/miscord-ctl ]]; then cp -a "$bundle/miscord-ctl" "$lib/"; fi

# `miscord` on the PATH: the app, or `miscord ctl …` for miscord-ctl, as the
# AppImage and the desktop file's actions have it.
cat > "$root/usr/bin/miscord" <<'EOF'
#!/bin/sh
if [ "${1:-}" = ctl ]; then shift; exec /usr/lib/miscord/miscord-ctl "$@"; fi
exec /usr/lib/miscord/miscord "$@"
EOF
chmod 755 "$root/usr/bin/miscord"

install -Dm644 "$here/app.miscord.miscord.desktop" "$root/usr/share/applications/app.miscord.miscord.desktop"
install -Dm644 "$here/app.miscord.miscord.png" "$root/usr/share/icons/hicolor/512x512/apps/app.miscord.miscord.png"
install -Dm644 "$here/../flatpak/app.miscord.miscord.metainfo.xml" \
  "$root/usr/share/metainfo/app.miscord.miscord.metainfo.xml"

# Stripped, as Debian's own are; Flutter's AOT snapshot (libapp.so) is data
# to strip, so it's left be.
find "$lib" -type f \( -name '*.so' -o -name miscord -o -name miscord-ctl -o -name miscord-web-qt \) \
  ! -name libapp.so -exec strip --strip-unneeded {} +

# What the system has to have: the libraries Miscord and its own load
# need. The sites' players (linux/web) are optional: Qt WebEngine is only
# suggested, as it's large, and WPE WebKit's engine isn't in the package
# (Debian stable's WPE has no platform API yet).
rm -f "$lib/lib/libmiscord_web_wpe.so"
mkdir -p "$work/shlibs/debian"
printf 'Source: miscord\n\nPackage: miscord\nArchitecture: any\n' > "$work/shlibs/debian/control"
own=$(realpath "$lib/lib")
needs=()
for file in "$lib/miscord" "$lib"/lib/*.so "$lib/miscord-ctl"; do
  if [[ -f $file && $(basename "$file") != libapp.so ]]; then needs+=("$(realpath "$file")"); fi
done
suggests=()
if [[ -f $lib/lib/miscord-web-qt ]]; then suggests=("-dSuggests" "$(realpath "$lib/lib/miscord-web-qt")"); fi
deps=$(cd "$work/shlibs" && dpkg-shlibdeps -O -l"$own" "${needs[@]}" "${suggests[@]}")
depends=$(sed -n 's/^shlibs:Depends=//p' <<<"$deps")
suggested=$(sed -n 's/^shlibs:Suggests=//p' <<<"$deps")
[[ -n $depends ]] || { echo "dpkg-shlibdeps found nothing to depend on" >&2; exit 1; }

size=$(du -sk --exclude=DEBIAN "$root" | cut -f1)
cat > "$root/DEBIAN/control" <<EOF
Package: miscord
Version: $version
Architecture: $arch
Maintainer: Miscord <noreply@miscord.me>
Installed-Size: $size
Depends: $depends
Recommends: gnome-keyring | kwalletmanager | keepassxc, xdg-desktop-portal
Suggests: ${suggested:+$suggested, }fonts-noto-color-emoji
Section: net
Priority: optional
Homepage: https://github.com/SuperFes/Miscord
Description: Matrix chat with Discord-style servers
 Miscord is a client for Matrix, the open chat network, laid out as Discord
 is: servers with channels, voice and video, roles and moderation, on any
 Matrix homeserver, encrypted end to end.
EOF

dpkg-deb --root-owner-group -Zxz --build "$root" "$out" >/dev/null
echo "$out"
