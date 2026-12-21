#!/usr/bin/env bash
# Packs the release's AppImage into a Flatpak bundle, a single file that
# GNOME Software, Discover and `flatpak install` take, and that fetches the
# GNOME runtime from Flathub as it's installed.
#
#   linux/flatpak/build-flatpak.sh <Miscord-…-arch.AppImage> [version]
#
# Run from app/, where flatpak, flatpak-builder, unsquashfs and readelf
# are. The AppImage is read, never run. Writes
# build/Miscord-<version>-<arch>.flatpak.
#
# What goes in is the AppImage's own build, in its layout (bin/ and lib/
# under /app/lib/miscord, so its libraries find each other as they do
# there), less what the runtime has: GTK and GLib, PulseAudio, libsecret
# and the rest come from the runtime, and only what it lacks (libmpv and
# the libraries under it) comes from the AppImage. The sites' own players
# (linux/web) need the system's WPE WebKit or Qt WebEngine, which the
# runtime has neither of, so they're left out, and play opens the site.
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "usage: $0 <AppImage> [version]" >&2
  exit 1
fi
image=$(realpath "$1")
version=${2:-dev}
arch=$(uname -m)
id=app.miscord.miscord
here=$(cd "$(dirname "$0")" && pwd)
packaging=$here/../packaging
work=build/flatpak
stage=$work/stage
out=build/Miscord-$version-$arch.flatpak

runtime_version=$(sed -n "s/^runtime-version: '\(.*\)'/\1/p" "$here/$id.yml")
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user -y --noninteractive flathub "org.gnome.Platform//$runtime_version" "org.gnome.Sdk//$runtime_version"
platform=$(flatpak info --user --show-location "org.gnome.Platform//$runtime_version")/files

# The AppImage's squashfs starts where its ELF runtime ends: after the
# section headers.
shoff=$(od -An -t u8 -j 40 -N 8 "$image" | tr -d ' ')
read -r shentsize shnum < <(od -An -t u2 -j 58 -N 4 "$image")
rm -rf "$work"
mkdir -p "$work"
unsquashfs -q -n -d "$work/appimage" -o $((shoff + shentsize * shnum)) "$image" > /dev/null
usr=$work/appimage/usr

mkdir -p "$stage/miscord/lib"
cp -a "$usr/bin" "$stage/miscord/bin"
rm -f "$stage/miscord/bin/lib/libmiscord_web_wpe.so" "$stage/miscord/bin/lib/miscord-web-qt"
# The build's own libraries, some only ever opened by name.
for lib in "$usr"/lib/libflutter_linux_gtk.so "$usr"/lib/lib*_plugin.so "$usr"/lib/libmiscord_bridge.so; do
  cp -a "$lib" "$stage/miscord/lib/"
done

in_runtime() {
  local name=$1 dir
  for dir in "$platform/lib/$arch-linux-gnu" "$platform/lib"; do
    [[ -e $dir/$name ]] && return 0
  done
  return 1
}

# Every library each file needs: ours, the runtime's, or from the AppImage,
# whose own needs are then looked at in turn.
queue=()
while IFS= read -r -d '' file; do
  if [[ $(head -c 4 "$file" | od -An -c | tr -d ' ') == 177ELF ]]; then queue+=("$file"); fi
done < <(find "$stage/miscord" -type f -print0)
missing=()
while ((${#queue[@]})); do
  file=${queue[0]}
  queue=("${queue[@]:1}")
  while read -r name; do
    [[ -e $stage/miscord/lib/$name || -e $stage/miscord/bin/lib/$name ]] && continue
    in_runtime "$name" && continue
    if [[ -e $usr/lib/$name ]]; then
      cp -L "$usr/lib/$name" "$stage/miscord/lib/$name"
      queue+=("$stage/miscord/lib/$name")
    else
      missing+=("$name (for ${file##*/})")
    fi
  done < <(readelf -d "$file" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p')
done
if ((${#missing[@]})); then
  printf 'neither the runtime nor the AppImage has: %s\n' "${missing[@]}" >&2
  exit 1
fi
echo "from the AppImage: $(cd "$stage/miscord/lib" && ls | tr '\n' ' ')"

cat > "$stage/miscord.sh" <<'EOF'
#!/bin/sh
# `miscord ctl …` is miscord-ctl, as the menu entry's actions use it.
if [ "${1:-}" = ctl ]; then shift; exec /app/lib/miscord/bin/miscord-ctl "$@"; fi
exec /app/lib/miscord/bin/miscord "$@"
EOF
cp "$packaging/$id.desktop" "$packaging/$id.png" "$stage/"
release=$(printf '<release version="%s" date="%s"/>' "$version" "$(date -u +%F)")
sed "s|<!-- RELEASES -->|$release|" "$here/$id.metainfo.xml" > "$stage/$id.metainfo.xml"
cp "$here/$id.yml" "$work/"

flatpak-builder --user --force-clean --disable-rofiles-fuse --default-branch=stable --repo="$work/repo" "$work/build" "$work/$id.yml"
rm -f "$out"
# Installed from the bundle, Miscord is then updated from our own
# repository (on GitHub Pages, signed with the apt repository's key) like
# any other Flatpak, when that key's file is given as REPO_KEY.
repo=()
if [[ -n ${REPO_KEY:-} ]]; then
  repo=(--repo-url=https://superfes.github.io/Miscord/flatpak/ --gpg-keys="$REPO_KEY")
fi
flatpak build-bundle --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo "${repo[@]}" "$work/repo" "$out" "$id" stable
echo "$out"
