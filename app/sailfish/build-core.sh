#!/bin/bash
# Cross-compiles Miscord's Rust core (libmiscord_bridge.so) for Sailfish OS,
# aarch64, against a Sailfish sysroot so it needs nothing newer than the
# phone has (glibc 2.30, GCC 10's C++ library).
#
#   build-core.sh <sysroot> <out dir>
#
# <sysroot> is a copy of the SDK target's usr/include, usr/lib64, lib64 and
# usr/share/pkgconfig, plus GCC's runtime files in usr/lib/gcc (see
# sysroot.sh). Uses the host's rustup and clang.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
sr=$(realpath "$1")
out=$(realpath -m "$2")
gcc_dir=$(ls -d "$sr"/usr/lib/gcc/aarch64-meego-linux-gnu/* | head -1)
triple=aarch64-unknown-linux-gnu
CLANG=${CLANG:-clang}

flags="--target=aarch64-linux-gnu --sysroot=$sr --gcc-install-dir=$gcc_dir"
export CC_aarch64_unknown_linux_gnu="$CLANG"
export CXX_aarch64_unknown_linux_gnu="${CLANG}++"
export AR_aarch64_unknown_linux_gnu=${AR:-llvm-ar}
export CFLAGS_aarch64_unknown_linux_gnu="$flags"
export CXXFLAGS_aarch64_unknown_linux_gnu="$flags"
export CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER="$CLANG"
export CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_RUSTFLAGS="-C link-arg=--target=aarch64-linux-gnu -C link-arg=--sysroot=$sr -C link-arg=--gcc-install-dir=$gcc_dir -C link-arg=-fuse-ld=lld"
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-$here/../../core/target-sailfish}
# bindgen (the camera's V4L2 bindings) parses headers with clang too: the
# phone's, not the build machine's. Except V4L2's own: the SDK's kernel
# headers predate the fields the v4l crate reads (quantization, xfer_func),
# while the phones' kernels have them, so those three come from the build
# machine (they're the same on every architecture).
v4l2="$CARGO_TARGET_DIR/v4l2-headers"
mkdir -p "$v4l2/linux"
cp /usr/include/linux/{videodev2,v4l2-common,v4l2-controls}.h "$v4l2/linux/"
export BINDGEN_EXTRA_CLANG_ARGS_aarch64_unknown_linux_gnu="-isystem $v4l2 $flags"
export PKG_CONFIG_ALLOW_CROSS=1
export PKG_CONFIG_SYSROOT_DIR="$sr"
export PKG_CONFIG_LIBDIR="$sr/usr/lib64/pkgconfig:$sr/usr/share/pkgconfig"

cd "$here/../../core"
cargo build --release --locked -p miscord_bridge --target $triple
mkdir -p "$out"
cp "$CARGO_TARGET_DIR/$triple/release/libmiscord_bridge.so" "$out/"
# WebRTC calls GLib, GObject and GIO without saying so; on the desktop GTK has
# loaded them already, on Sailfish nothing has. Name them, and strip.
patchelf --add-needed libgio-2.0.so.0 --add-needed libgobject-2.0.so.0 --add-needed libglib-2.0.so.0 \
  "$out/libmiscord_bridge.so"
"${STRIP:-llvm-strip}" --strip-unneeded "$out/libmiscord_bridge.so"
ls -la "$out/libmiscord_bridge.so"
