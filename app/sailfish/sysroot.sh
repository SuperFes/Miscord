#!/bin/bash
# Copies the Sailfish sysroot build-core.sh compiles against out of Jolla's
# SDK image: the aarch64 target's headers, libraries, pkg-config files and
# GCC's runtime, with PulseAudio's headers added (WebRTC's audio), and
# ffmpeg's, FriBidi's and HarfBuzz's (libmpv, for video).
#
#   sysroot.sh <out dir>
set -euo pipefail
out=$(realpath -m "$1")
image=${SFOS_SDK_IMAGE:-coderus/sailfishos-platform-sdk-aarch64:5.0.0.43}
target=${SFOS_TARGET:-SailfishOS-5.0.0.43-aarch64}
mkdir -p "$out"
# A few of the target's files can't be read; the rest is what's needed.
# GCC's runtime (crtbegin.o, libgcc.a) and C++ headers aren't in the target
# unless gcc is installed there; the SDK's cross compiler has the same ones
# for aarch64.
docker run --rm "$image" bash -lc "
  sb2 -t $target -m sdk-install -R zypper --non-interactive in pulseaudio-devel ffmpeg-devel fribidi-devel harfbuzz-devel >&2
  cd /srv/mer/targets/$target
  { tar -cf - usr/include usr/lib64 lib64 usr/share/pkgconfig 2>/dev/null || true; } > /tmp/sysroot.tar
  tar -rf /tmp/sysroot.tar -C /opt/cross/lib gcc/aarch64-meego-linux-gnu --transform 's,^gcc,usr/lib/gcc,'
  tar -rf /tmp/sysroot.tar -C /opt/cross/aarch64-meego-linux-gnu/include c++ --transform 's,^c++,usr/include/c++,'
  cat /tmp/sysroot.tar
" | tar -xf - -C "$out"
# The links a linker looks for, which only the -devel packages would add.
ln -sfn lib64 "$out/lib"
ln -sf libstdc++.so.6 "$out/usr/lib64/libstdc++.so"
ln -sf ../../lib64/libgcc_s.so.1 "$out/usr/lib64/libgcc_s.so"
ls "$out/usr/lib64/pkgconfig/libpulse.pc" "$out"/usr/lib/gcc/*/* >/dev/null
du -sh "$out"
