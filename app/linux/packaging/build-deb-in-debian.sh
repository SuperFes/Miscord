#!/usr/bin/env bash
# Builds Miscord on Debian and packs it as a .deb (build-deb.sh), inside a
# Debian container, so the package's dependencies are that Debian's:
#
#   docker run --rm -v "$PWD:/src" -w /src/app -v <cache>:/cache \
#     -e BUILD_NAME=0.33.0 -e BUILD_NUMBER=1 debian:trixie \
#     linux/packaging/build-deb-in-debian.sh
#
# /cache keeps Flutter, Cargo's downloads and the Rust build between runs.
# The GIF services' keys come in as KLIPY_KEY, GIPHY_KEY and GIFBOX_KEY.
set -euo pipefail

: "${BUILD_NAME:?}" "${BUILD_NUMBER:=1}" "${FLUTTER_VERSION:?}"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq --no-install-recommends \
  ca-certificates curl wget git unzip xz-utils zip file gnupg lsb-release \
  g++ cmake ninja-build pkg-config dpkg-dev binutils \
  libgtk-3-dev liblzma-dev libsecret-1-dev libjsoncpp-dev libmpv-dev libpulse-dev nasm \
  qt6-base-dev qt6-declarative-dev qt6-webengine-dev > /dev/null

# LiveKit's WebRTC brings a libc++ that only clang 21 or later compiles.
wget -qO- https://apt.llvm.org/llvm.sh | bash -s 21 > /dev/null
export CC=clang-21 CXX=clang++-21
# Flutter's Linux build asks for clang++ by that name, which Debian only
# has with its own (older) clang.
ln -sf "$(command -v clang-21)" /usr/local/bin/clang
ln -sf "$(command -v clang++-21)" /usr/local/bin/clang++

mkdir -p /cache
export CARGO_HOME=/cache/cargo RUSTUP_HOME=/cache/rustup
if [[ ! -x $CARGO_HOME/bin/cargo ]]; then
  curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable > /dev/null
fi
export PATH=$CARGO_HOME/bin:$PATH
rustup update stable > /dev/null

if [[ ! -d /cache/flutter-$FLUTTER_VERSION ]]; then
  git clone -q --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "/cache/flutter-$FLUTTER_VERSION"
fi
export PATH=/cache/flutter-$FLUTTER_VERSION/bin:$PATH
git config --global --add safe.directory '*'
flutter config --no-analytics --enable-linux-desktop > /dev/null

case $(dpkg --print-architecture) in
  amd64) flutter_arch=x64 ;;
  arm64) flutter_arch=arm64 ;;
esac
bundle=build/linux/$flutter_arch/release/bundle
# The Rust build, kept between runs.
mkdir -p "/cache/cargokit-$flutter_arch" build/linux/$flutter_arch/release/plugins/miscord_bridge
ln -sfn "/cache/cargokit-$flutter_arch" build/linux/$flutter_arch/release/plugins/miscord_bridge/cargokit_build

clean() { local k="${1//[\`\"\' ]/}"; printf '%s' "${k//$'\n'/}"; }
flutter build linux --release --build-name "$BUILD_NAME" --build-number "$BUILD_NUMBER" \
  --dart-define=KLIPY_KEY="$(clean "${KLIPY_KEY:-}")" \
  --dart-define=GIPHY_KEY="$(clean "${GIPHY_KEY:-}")" \
  --dart-define=GIFBOX_KEY="$(clean "${GIFBOX_KEY:-}")" \
  --dart-define=PROBLEMS_DSN="$(clean "${PROBLEMS_DSN:-}")"

# The sites' own players (linux/web): Qt WebEngine's, built against this
# Debian's Qt, used where it's installed (the package suggests it).
qt=$(mktemp -d)
cmake -S linux/web/qt -B "$qt" -G Ninja -DCMAKE_BUILD_TYPE=Release > /dev/null
cmake --build "$qt" > /dev/null
install -m 755 "$qt/miscord-web-qt" "$bundle/lib/"

cargo build --release --locked -p miscord-ctl --manifest-path ../core/Cargo.toml --target-dir /cache/ctl
cp /cache/ctl/release/miscord-ctl "$bundle/"

linux/packaging/build-deb.sh "$BUILD_NAME"
