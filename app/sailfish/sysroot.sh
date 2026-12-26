#!/bin/bash
# Copies the Sailfish sysroot build-core.sh compiles against out of Jolla's
# SDK image: the aarch64 target's headers, libraries, pkg-config files and
# GCC's runtime, with PulseAudio's headers added (WebRTC's audio).
#
#   sysroot.sh <out dir>
set -euo pipefail
out=$(realpath -m "$1")
image=${SFOS_SDK_IMAGE:-coderus/sailfishos-platform-sdk-aarch64:5.0.0.43}
target=${SFOS_TARGET:-SailfishOS-5.0.0.43-aarch64}
mkdir -p "$out"
# A few of the target's files can't be read; the rest is what's needed.
docker run --rm "$image" bash -lc "
  sb2 -t $target -m sdk-install -R zypper --non-interactive in pulseaudio-devel >&2
  cd /srv/mer/targets/$target
  tar -cf - usr/include usr/lib64 lib64 usr/share/pkgconfig usr/lib/gcc 2>/dev/null || true
" | tar -xf - -C "$out"
ls "$out/usr/lib64/pkgconfig/libpulse.pc" "$out"/usr/lib/gcc/*/* >/dev/null
du -sh "$out"
