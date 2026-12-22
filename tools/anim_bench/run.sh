#!/bin/sh
# Builds the harness in profile mode and measures every scenario, or those
# whose name contains $1. It opens its own window (app.miscord.anim_bench),
# signs nothing in and touches no Miscord data.
set -e
cd "$(dirname "$0")"
flutter build linux --profile
ANIM_BENCH_ONLY="${1:-}" ANIM_BENCH_OUT="${ANIM_BENCH_OUT:-bench.md}" build/linux/x64/profile/bundle/anim_bench
