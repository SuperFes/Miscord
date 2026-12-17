#!/bin/sh
# Runs the tests that talk to a desktop's D-Bus services against stand-ins
# on a session bus of their own, never the real one:
#   tool/private_bus_test.sh [test files…]
set -eu
cd "$(dirname "$0")/.."
runtime=$(mktemp -d)
trap 'rm -rf "$runtime"' EXIT
[ $# -gt 0 ] || set -- test/linux_reply_test.dart
XDG_RUNTIME_DIR="$runtime" MISCORD_PRIVATE_BUS=1 exec dbus-run-session -- flutter test "$@"
