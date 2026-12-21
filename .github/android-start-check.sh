#!/usr/bin/env bash
# Installs an APK on the running emulator, opens it as the launcher does, and
# fails if Miscord closes itself or hasn't drawn within two minutes. 0.44 and
# 0.45 closed themselves on start on every phone, which nothing before the
# release noticed. A screenshot and the log are left in $2 to look at.
#
#   android-start-check.sh <apk> <output folder>
set -uo pipefail
apk=$1
out=$2
pkg=app.miscord.miscord
mkdir -p "$out"

adb wait-for-device
adb install -r "$apk" || { echo "::error::$(basename "$apk") didn't install"; exit 1; }
# Android's own question would cover Miscord in the screenshot.
adb shell pm grant "$pkg" android.permission.POST_NOTIFICATIONS
adb logcat -c
adb logcat -b crash -c
adb shell monkey -p "$pkg" -c android.intent.category.LAUNCHER 1 >/dev/null

crashed() { adb logcat -d -b crash | grep -q "Process: $pkg\|>>> $pkg <<<"; }

drawn=0
for _ in $(seq 60); do
  sleep 2
  crashed && break
  if adb logcat -d | grep -q "Displayed $pkg/"; then drawn=1; break; fi
done
# Drawn once isn't enough: the Rust core and the first screen's work follow.
((drawn)) && sleep 20

adb exec-out screencap -p >"$out/start.png" 2>/dev/null
adb logcat -d >"$out/logcat.txt"
adb logcat -d -b crash >"$out/crash.txt"

if crashed; then
  echo "::error::Miscord closed itself on start on the emulator:"
  cat "$out/crash.txt"
  exit 1
fi
if ((!drawn)); then
  echo "::error::Miscord didn't draw within two minutes of being opened on the emulator"
  grep -E "$pkg|flutter|AndroidRuntime" "$out/logcat.txt" | tail -60
  exit 1
fi
if [[ -z $(adb shell pidof "$pkg" | tr -d '\r') ]]; then
  echo "::error::Miscord drew, then wasn't running any more"
  grep -E "$pkg|flutter|AndroidRuntime" "$out/logcat.txt" | tail -60
  exit 1
fi
# Dart errors don't close the app, but are worth seeing.
if grep -q 'E flutter\|E/flutter' "$out/logcat.txt"; then
  echo "::warning::Flutter logged errors on start; see the android-start artifact"
  grep 'E flutter\|E/flutter' "$out/logcat.txt" | head -20
fi
echo "Miscord opened and drew on the emulator"
