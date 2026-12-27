#!/bin/bash
# Cross-compiles libmpv for Sailfish OS, aarch64, the player behind Miscord's
# video (media_kit), against the same sysroot as build-core.sh.
#
#   build-mpv.sh <sysroot> <out dir>
#
# mpv 0.35, the last that doesn't need libplacebo, decoding with the phone's
# own ffmpeg (Jolla's 5.1: H.264, VP8, VP9, AV1, AAC, Opus, MP3 and more) and
# playing through PulseAudio. libass, for subtitles, isn't on Sailfish, so
# it's built in. Only the render API's OpenGL is wanted: the runner draws
# mpv's frames into a texture of its own (app/sailfish/runner/video.h).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
sr=$(realpath "$1")
out=$(realpath -m "$2")
work=${MPV_WORK:-$out/work}
mkdir -p "$work" "$out"
gcc_dir=$(ls -d "$sr"/usr/lib/gcc/aarch64-meego-linux-gnu/* | head -1)
CLANG=${CLANG:-clang}
MPV_VERSION=0.35.1
LIBASS_VERSION=0.17.3

cd "$work"
[ -d "mpv-$MPV_VERSION" ] ||
  curl -fsSL "https://github.com/mpv-player/mpv/archive/refs/tags/v$MPV_VERSION.tar.gz" | tar xz
[ -d "libass-$LIBASS_VERSION" ] ||
  curl -fsSL "https://github.com/libass/libass/releases/download/$LIBASS_VERSION/libass-$LIBASS_VERSION.tar.xz" | tar xJ

# libass goes into a prefix of its own, which pkg-config sees beside the
# sysroot's.
prefix="$work/prefix"
cat > cross.txt <<EOF
[binaries]
c = ['$CLANG', '--target=aarch64-linux-gnu', '--sysroot=$sr', '--gcc-install-dir=$gcc_dir']
cpp = ['$CLANG++', '--target=aarch64-linux-gnu', '--sysroot=$sr', '--gcc-install-dir=$gcc_dir']
ar = '${AR:-llvm-ar}'
strip = '${STRIP:-llvm-strip}'
pkg-config = 'pkg-config'

[built-in options]
c_link_args = ['-fuse-ld=lld']
cpp_link_args = ['-fuse-ld=lld']

[host_machine]
system = 'linux'
cpu_family = 'aarch64'
cpu = 'aarch64'
endian = 'little'
EOF
export PKG_CONFIG_SYSROOT_DIR="$sr"
export PKG_CONFIG_LIBDIR="$sr/usr/lib64/pkgconfig:$sr/usr/share/pkgconfig"
export PKG_CONFIG_PATH="$prefix/lib/pkgconfig"

if [ ! -f "$prefix/lib/libass.a" ]; then
  rm -rf build-libass
  meson setup build-libass "libass-$LIBASS_VERSION" --cross-file cross.txt --prefix "$prefix" --libdir lib \
    --buildtype release --default-library static -Db_staticpic=true \
    -Dfontconfig=disabled -Drequire-system-font-provider=false -Dlibunibreak=disabled
  ninja -C build-libass install
fi
# libass's pkg-config file names the prefix as it is, where the sysroot's
# names /usr: pkg-config would put the sysroot in front of both. So mpv sees
# copies of the sysroot's with their paths made whole, and none prefixed.
export PKG_CONFIG_SYSROOT_DIR=
export PKG_CONFIG_LIBDIR="$prefix/lib/pkgconfig"
export PKG_CONFIG_PATH=
for pc in "$sr"/usr/lib64/pkgconfig/*.pc "$sr"/usr/share/pkgconfig/*.pc; do
  [ -f "$pc" ] || continue
  sed -E "s#(^[A-Za-z_]+=|-I|-L)/usr#\\1$sr/usr#g" "$pc" > "$prefix/lib/pkgconfig/$(basename "$pc")"
done

rm -rf build-mpv
meson setup build-mpv "mpv-$MPV_VERSION" --cross-file cross.txt --prefix "$prefix" --libdir lib \
  --buildtype release -Db_lto=false \
  -Dlibmpv=true -Dcplayer=false -Dbuild-date=false \
  -Dlua=disabled -Djavascript=disabled -Dlibarchive=disabled -Dlcms2=disabled -Djpeg=disabled \
  -Duchardet=disabled -Drubberband=disabled -Dzimg=disabled -Dvapoursynth=disabled -Dlibbluray=disabled \
  -Ddvdnav=disabled -Dcdda=disabled -Dmanpage-build=disabled -Dhtml-build=disabled -Dpdf-build=disabled \
  -Dcplugins=disabled -Diconv=disabled -Dlibavdevice=disabled -Dsdl2=disabled -Dopenal=disabled \
  -Dalsa=disabled -Djack=disabled -Dpipewire=disabled -Dpulse=enabled \
  -Dx11=disabled -Dwayland=disabled -Ddrm=disabled -Dgbm=disabled -Dvulkan=disabled -Dlibplacebo=disabled \
  -Dvaapi=disabled -Dvdpau=disabled -Dcaca=disabled -Dsixel=disabled \
  -Dgl=enabled -Degl=enabled -Dplain-gl=enabled
ninja -C build-mpv
cp -L build-mpv/libmpv.so.2 "$out/libmpv.so.2"
"${STRIP:-llvm-strip}" --strip-unneeded "$out/libmpv.so.2"
ls -la "$out/libmpv.so.2"
