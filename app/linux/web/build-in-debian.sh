#!/usr/bin/env bash
# Builds the two web engines for the sites' own players in Debian, for a
# bundle built on a machine that has neither (the AppImage is built on
# Ubuntu 22.04, for its old glibc):
#
#   linux/web/build-in-debian.sh <bundle>
#
# Run from app/, after `flutter build linux`, with Docker. Puts them in
# <bundle>/lib, beside libmiscord_web.so, which picks one at run time:
#   libmiscord_web_wpe.so  WPE WebKit, from Debian unstable, whose WPE has
#                          the platform API; loads where the system's does
#   miscord-web-qt         Qt WebEngine, from Debian trixie (Qt 6.8), so it
#                          runs on that Qt or any later one (Fedora, Bazzite)
# Each is left unused where the system hasn't its engine.
set -euo pipefail

bundle=${1:?usage: build-in-debian.sh <bundle>}
mkdir -p "$bundle/lib"
owner="$(id -u):$(id -g)"

docker run --rm -v "$PWD:/src" -w /src -e OWNER="$owner" -e OUT="$bundle/lib" debian:unstable bash -euc '
  apt-get update -qq
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
    g++ pkg-config libwpewebkit-2.0-dev >/dev/null
  out=$(mktemp -d)
  # libstdc++ statically: the system it runs on may have an older one than
  # Debian unstable. Nothing of C++ crosses to libmiscord_web (web_backend.h).
  g++ -std=c++17 -O2 -Wall -Werror -shared -fPIC -fvisibility=hidden \
    -static-libstdc++ -static-libgcc -o "$out/libmiscord_web_wpe.so" linux/web/wpe_engine.cc \
    $(pkg-config --cflags --libs wpe-webkit-2.0 wpe-platform-2.0) -Wl,--as-needed
  strip --strip-unneeded "$out/libmiscord_web_wpe.so"
  install -m 755 "$out/libmiscord_web_wpe.so" "$OUT/"
  chown "$OWNER" "$OUT/libmiscord_web_wpe.so"
'

docker run --rm -v "$PWD:/src" -w /src -e OWNER="$owner" -e OUT="$bundle/lib" debian:trixie bash -euc '
  apt-get update -qq
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
    g++ cmake ninja-build qt6-base-dev qt6-declarative-dev qt6-webengine-dev >/dev/null
  out=$(mktemp -d)
  cmake -S linux/web/qt -B "$out" -G Ninja -DCMAKE_BUILD_TYPE=Release >/dev/null
  cmake --build "$out" >/dev/null
  strip "$out/miscord-web-qt"
  install -m 755 "$out/miscord-web-qt" "$OUT/"
  chown "$OWNER" "$OUT/miscord-web-qt"
'
ls "$bundle/lib/libmiscord_web_wpe.so" "$bundle/lib/miscord-web-qt"
