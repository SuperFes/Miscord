#!/usr/bin/env bash
# Packs a `flutter build linux --release` bundle into an AppImage.
#
#   linux/packaging/build-appimage.sh [version]
#   MODE=profile linux/packaging/build-appimage.sh [version]
#
# Run from app/. Downloads linuxdeploy and its GTK plugin into build/appimage
# on first use. Writes build/Miscord-<version>-<arch>.AppImage, or with
# MODE=profile, a `flutter build linux --profile` bundle (DevTools can
# connect to it) as build/Miscord-<version>-<arch>-profile.AppImage.
set -euo pipefail

version=${1:-dev}
arch=$(uname -m)
case $arch in
  x86_64) flutter_arch=x64 ;;
  aarch64) flutter_arch=arm64 ;;
  *) echo "unsupported architecture $arch" >&2; exit 1 ;;
esac

here=$(cd "$(dirname "$0")" && pwd)
mode=${MODE:-release}
case $mode in
  release) suffix= ;;
  profile) suffix=-profile ;;
  *) echo "MODE is release or profile, not $mode" >&2; exit 1 ;;
esac
bundle=build/linux/$flutter_arch/$mode/bundle
work=build/appimage
appdir=$work/Miscord.AppDir
out=build/Miscord-$version-$arch$suffix.AppImage

if [[ ! -x $bundle/miscord ]]; then
  echo "no $mode bundle at $bundle; run flutter build linux --$mode first" >&2
  exit 1
fi

# Pinned so a release can be rebuilt the same way.
linuxdeploy_tag=1-alpha-20251107-1
gtk_plugin_commit=7a3fbc31a9e5075073ff8790f26effbac5f84453

mkdir -p "$work"
linuxdeploy=$work/linuxdeploy-$linuxdeploy_tag-$arch.AppImage
if [[ ! -x $linuxdeploy ]]; then
  curl -fsSL -o "$linuxdeploy" \
    "https://github.com/linuxdeploy/linuxdeploy/releases/download/$linuxdeploy_tag/linuxdeploy-$arch.AppImage"
  chmod +x "$linuxdeploy"
fi
gtk_plugin=$work/linuxdeploy-plugin-gtk.sh
if [[ ! -x $gtk_plugin ]]; then
  curl -fsSL -o "$gtk_plugin" \
    "https://raw.githubusercontent.com/linuxdeploy/linuxdeploy-plugin-gtk/$gtk_plugin_commit/linuxdeploy-plugin-gtk.sh"
  chmod +x "$gtk_plugin"
fi

# Flutter finds the AOT snapshot (lib/libapp.so) and data/ relative to the
# executable, so those keep the bundle's layout. The other libraries are
# found through LD_LIBRARY_PATH and land, stripped, in usr/lib with the
# system libraries they need.
rm -rf "$appdir"
mkdir -p "$appdir/usr/bin/lib"
cp -a "$bundle/miscord" "$bundle/data" "$appdir/usr/bin/"
cp -a "$bundle/lib/libapp.so" "$appdir/usr/bin/lib/"
# The sites' own players (linux/web): libmiscord_web.so and the engines
# beside it, which use the system's WPE WebKit or Qt WebEngine where it has
# one. linuxdeploy mustn't go looking for those, and doesn't in usr/bin/lib.
for file in libmiscord_web.so libmiscord_web_wpe.so miscord-web-qt; do
  if [[ -f $bundle/lib/$file ]]; then cp -a "$bundle/lib/$file" "$appdir/usr/bin/lib/"; fi
done
# Our API from the command line (core/crates/miscord-ctl), when it was
# built into the bundle: `Miscord.AppImage ctl mute`.
if [[ -x $bundle/miscord-ctl ]]; then cp -a "$bundle/miscord-ctl" "$appdir/usr/bin/"; fi
export LD_LIBRARY_PATH=$PWD/$bundle/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}

# CI runners have no FUSE.
export APPIMAGE_EXTRACT_AND_RUN=1
export LINUXDEPLOY_OUTPUT_VERSION=$version
# linuxdeploy looks for plugins on PATH.
export PATH=$PWD/$work:$PATH
export LDAI_OUTPUT=$out
# Where updates come from, for Gear Lever, AppImageUpdate and Miscord's own
# updater: the latest release's .zsync beside its AppImage, which lets them
# fetch only the pieces that changed. appimagetool embeds this and writes
# the .zsync beside the AppImage.
export LDAI_UPDATE_INFORMATION="gh-releases-zsync|SuperFes|Miscord|latest|Miscord-*-$arch$suffix.AppImage.zsync"

# Never bundled: what sits beside the GPU's drivers has to be the system's.
# An old libva, say, breaks the system's FFmpeg, which PipeWire's video
# plugin loads into us when the screen is shared (vaMapBuffer2 missing).
system_libs=(
  'libva.so*' 'libva-*.so*' 'libvulkan.so*' 'libOpenCL.so*' 'libdrm*.so*'
  # GLib, and what's beneath it, are the system's too: the system's WPE
  # WebKit (the sites' own players, linux/web) loads into us and needs a
  # GLib as new as the one it was built with, not the build machine's.
  # GLib keeps its old functions, so ours runs on a newer one. PulseAudio
  # and D-Bus come along, as they'd otherwise pull in this machine's
  # libsystemd, which distros without systemd don't have; libgcrypt too,
  # which wants the system's libgpg-error.
  'libglib-2.0.so*' 'libgio-2.0.so*' 'libgobject-2.0.so*' 'libgmodule-2.0.so*' 'libgthread-2.0.so*'
  'libffi.so*' 'libpcre2-8.so*' 'libmount.so*' 'libblkid.so*' 'libselinux.so*' 'libsystemd.so*'
  'libdbus-1.so*' 'libpulse.so*' 'libpulse-simple.so*' 'libpulsecommon-*.so*' 'libgcrypt.so*'
)
exclude=()
for lib in "${system_libs[@]}"; do exclude+=("--exclude-library=$lib"); done

rm -f "$out"
"$linuxdeploy" \
  --appdir "$appdir" \
  --executable "$appdir/usr/bin/miscord" \
  --desktop-file "$here/app.miscord.miscord.desktop" \
  --icon-file "$here/app.miscord.miscord.png" \
  "${exclude[@]}" \
  --plugin gtk

# The GTK plugin forces X11 (XWayland) on Wayland; Flutter runs on Wayland
# itself. MISCORD_X11=1 still asks for X11 where it's wanted.
hook=$appdir/apprun-hooks/linuxdeploy-plugin-gtk.sh
grep -q '^export GDK_BACKEND=x11' "$hook"
# `Miscord.AppImage ctl …` is miscord-ctl, before any of GTK's setup.
if [[ -x $appdir/usr/bin/miscord-ctl ]]; then
  sed -i '1i if [ "${1:-}" = ctl ]; then shift; exec "$APPDIR/usr/bin/miscord-ctl" "$@"; fi' "$hook"
fi
sed -i 's/^export GDK_BACKEND=x11.*/if [ -n "${MISCORD_X11:-}" ]; then export GDK_BACKEND=x11; fi/' "$hook"
# The caches of gdk-pixbuf's loaders and GTK's input methods name each
# module bare ("libpixbufloader-svg.so"), found only by a GLib that looks in
# the AppImage's usr/lib; the system's GLib doesn't, so without this the
# first SVG icon (the file dialog's) aborts GTK. Each start writes them with
# the full paths of this mount, in a folder named after it, and clears out
# those of mounts that are gone. AppRun runs with set -e: none of it may fail.
cat >> "$hook" <<'EOF'

miscord_caches="${XDG_RUNTIME_DIR:-/tmp}/miscord-gtk-$(basename "$APPDIR")"
for old in "${XDG_RUNTIME_DIR:-/tmp}"/miscord-gtk-*; do
  [ -d "$old" ] && [ ! -d "$(dirname "$APPDIR")/${old##*/miscord-gtk-}" ] && rm -rf "$old" || true
done
if mkdir -p "$miscord_caches" 2>/dev/null; then
  if sed "s|^\"\(libpixbufloader-[^\"/]*\)\"|\"$APPDIR/usr/lib/gdk-pixbuf-2.0/2.10.0/loaders/\1\"|" \
      "$GDK_PIXBUF_MODULE_FILE" > "$miscord_caches/loaders.cache" 2>/dev/null; then
    export GDK_PIXBUF_MODULE_FILE="$miscord_caches/loaders.cache"
  fi
  if sed "s|^\"\(im-[^\"/]*\.so\)\"|\"$APPDIR/usr/lib/gtk-3.0/3.0.0/immodules/\1\"|" \
      "$GTK_IM_MODULE_FILE" > "$miscord_caches/immodules.cache" 2>/dev/null; then
    # The system's ibus and fcitx, which aren't ours to bundle: their
    # entries (full paths already) from its own cache, for typing through
    # them where GTK's Wayland text input doesn't reach them (X11).
    for system in /usr/lib64/gtk-3.0/3.0.0/immodules.cache /usr/lib/*-linux-gnu*/gtk-3.0/3.0.0/immodules.cache \
        /usr/lib/gtk-3.0/3.0.0/immodules.cache; do
      if [ -r "$system" ]; then
        awk 'BEGIN { RS = ""; ORS = "\n\n" } /^"\/[^"]*\/im-(ibus|fcitx[0-9]*)\.so"/' "$system" \
          >> "$miscord_caches/immodules.cache" 2>/dev/null || true
        break
      fi
    done
    export GTK_IM_MODULE_FILE="$miscord_caches/immodules.cache"
  fi
fi
EOF
# The GTK plugin deploys its loaders' libraries itself, without the
# exclusions; out they go, and the last pass leaves them out.
bundled_system_libs() {
  local lib
  for lib in "${system_libs[@]}"; do find "$appdir/usr/lib" -maxdepth 1 -name "$lib"; done
}
bundled_system_libs | xargs -r rm -f

"$linuxdeploy" --appdir "$appdir" "${exclude[@]}" --output appimage
if [[ -n $(bundled_system_libs) ]]; then echo "still bundled: $(bundled_system_libs)" >&2; exit 1; fi
if [[ ! -f $out.zsync ]]; then
  # appimagetool names it after the AppImage, wherever it was run.
  zsync=$(find . -maxdepth 3 -name "$(basename "$out").zsync" -not -path "./$out.zsync" -print -quit)
  if [[ -n $zsync ]]; then mv "$zsync" "$out.zsync"; else echo "no .zsync written for $out" >&2; exit 1; fi
fi

echo "$out"
