#!/bin/bash
# Builds a Sailfish OS RPM of a Flutter app with Miscord's runner.
#
#   build.sh <spec name> <flutter app dir> <engine dir> <out dir> [debug|release]
#
# EXTRA_LIBS: more .so files for /usr/share/<name>/lib. VERSION, BUILD_NUMBER: the
# package's (VERSION digits and dots only, as RPM wants); APP_VERSION: what the
# app says it is, VERSION if not given. DART_DEFINES: KEY=value pairs.
# <engine dir> holds libflutter_engine.so, flutter_embedder.h and icudtl.dat
# for aarch64 Linux (for release, also gen_snapshot able to run here).
# Uses Jolla's Sailfish SDK in Docker (SFOS_SDK_IMAGE, SFOS_TARGET).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
spec=$1
app=$(realpath "$2")
engine=$(realpath "$3")
out=$(realpath -m "$4")
mode=${5:-debug}
image=${SFOS_SDK_IMAGE:-coderus/sailfishos-platform-sdk-aarch64:5.0.0.43}
target=${SFOS_TARGET:-SailfishOS-5.0.0.43-aarch64}
flutter=${FLUTTER:-flutter}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
src=$work/src
mkdir -p "$src/stage/engine" "$src/stage/bundle/data" "$out"
chmod a+rwx "$out"
cp -r "$here/runner" "$here/rpm" "$src/"
[ -n "${VERSION:-}" ] && sed -i "s/^%define miscord_version .*/%define miscord_version $VERSION/" "$src/rpm/$spec.spec"
[ -n "${BUILD_NUMBER:-}" ] && sed -i "s/^Release: .*/Release:    $BUILD_NUMBER/" "$src/rpm/$spec.spec"
cp "$engine/libflutter_engine.so" "$engine/flutter_embedder.h" "$src/stage/engine/"
# Libraries the app loads itself (EXTRA_LIBS, e.g. the Rust core) go beside the engine.
mkdir -p "$src/stage/lib"
cp "$engine/libflutter_engine.so" "$src/stage/lib/"
for lib in ${EXTRA_LIBS:-}; do cp "$lib" "$src/stage/lib/"; done
# Laid out as Flutter's Linux bundles are (data/, lib/), which the Linux
# plugins look for beside the executable.
cp "$engine/icudtl.dat" "$src/stage/bundle/data/"

# The Dart side: assets (and, in debug, the kernel the engine compiles as it runs).
# DART_DEFINES: KEY=value pairs, apart by spaces, for both of Dart's compilers.
bundle_defines=() aot_defines=()
for define in ${DART_DEFINES:-}; do
  bundle_defines+=("--dart-define=$define")
  aot_defines+=("-D$define")
done
# The app's words write what translators still owe to build/, which a fresh
# checkout lacks.
mkdir -p "$app/build"
(cd "$app" && "$flutter" build bundle --"$mode" --target-platform linux-arm64 --asset-dir "$src/stage/bundle/data/flutter_assets" "${bundle_defines[@]}")
name=$(sed -n 's/^name: *//p' "$app/pubspec.yaml" | head -1)
# What package_info and the notifications plugin read on Linux; the app's
# name as the phone shows it, from the .desktop file.
title=$(sed -n 's/^Name=//p' "$here/rpm/$spec.desktop" 2>/dev/null | head -1)
printf '{"app_name":"%s","version":"%s","build_number":"%s","package_name":"%s"}\n' \
  "${title:-$name}" "${APP_VERSION:-${VERSION:-0.0.0}}" "${BUILD_NUMBER:-1}" "$spec" > "$src/stage/bundle/data/flutter_assets/version.json"
if [ "$mode" = release ]; then
  F=$(dirname "$(dirname "$(command -v "$flutter")")")/bin/cache
  # Dart-only plugins (path_provider, shared_preferences...) register here,
  # as flutter's own builds do; `flutter build bundle` has just written it.
  registrant=$app/.dart_tool/flutter_build/dart_plugin_registrant.dart
  [ -f "$registrant" ] || registrant=
  (cd "$app" && "$F/dart-sdk/bin/dartaotruntime" "$F/dart-sdk/bin/snapshots/frontend_server_aot.dart.snapshot" \
    --sdk-root "$F/artifacts/engine/common/flutter_patched_sdk_product/" --target=flutter --aot --tfa \
    --no-print-incremental-dependencies -Ddart.vm.product=true -Ddart.vm.profile=false "${aot_defines[@]}" \
    ${registrant:+--source "file://$registrant" --source package:flutter/src/dart_plugin_registrant.dart -Dflutter.dart_plugin_registrant="file://$registrant"} \
    --packages .dart_tool/package_config.json --output-dill "$work/app.dill" "package:$name/main.dart")
  "$engine/gen_snapshot" --deterministic --snapshot_kind=app-aot-elf --elf="$src/stage/lib/libapp.so" --strip "$work/app.dill"
  rm -f "$src/stage/bundle/data/flutter_assets/kernel_blob.bin"
fi

icon=${ICON:-$here/../assets/app-icons/default.png}
# ImageMagick 7's magick, or 6's convert.
$(command -v magick || echo convert) "$icon" -resize 172x172 "$src/stage/icon.png"

chmod -R a+rwX "$work"
docker run --rm -v "$src:/src:ro" -v "$out:/out" "$image" bash -lc "
  set -e
  cp -r /src ~/b && cd ~/b
  mb2 -t $target --specfile rpm/$spec.spec build >/tmp/mb2.log 2>&1 || { tail -60 /tmp/mb2.log; exit 1; }
  cp RPMS/*.rpm /out/
"
ls -la "$out"
