#!/bin/sh
# Records the README's demo GIF on a Mac with Fanwise installed: builds a debug app,
# signs it like the installed one, and lets it switch curves through the installed helper
# while it captures its own menu (no screen-recording permission needed).
#
#   SIGN_IDENTITY="Developer ID Application: …" scripts/record-demo.sh <frames-dir> [out.gif]
#
# SIGN_IDENTITY must be the identity the installed helper was signed with ("-" for an
# ad-hoc build). FANWISE_DEMO_STEPS, FANWISE_DEMO_SETTLE and FANWISE_DEMO_INTERVAL
# pass through (see Sources/Fanwise/DebugDemo.swift). The default runs Full Speed for
# about ten seconds, which is loud. When the recording ends, the fans go back to the curve
# a running Fanwise app has chosen, or to automatic control. To trim the frames or
# change the timing, run scripts/make-gif.swift on <frames-dir> yourself.
set -eu
cd "$(dirname "$0")/.."

IDENTITY="${SIGN_IDENTITY:?set SIGN_IDENTITY to the identity the installed helper was signed with}"
FRAMES="${1:?usage: scripts/record-demo.sh <frames-dir> [out.gif]}"
OUT="${2:-}"
mkdir -p "$FRAMES"
rm -f "$FRAMES"/frame-*.png

swift build --product Fanwise >/dev/null
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
APP="$WORK/Fanwise Demo.app"
mkdir -p "$APP/Contents/MacOS"
cp .build/debug/Fanwise "$APP/Contents/MacOS/Fanwise"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign "$IDENTITY" --identifier io.github.kombuchelada.fanwise "$APP" 2>/dev/null

echo "Recording to ${FRAMES}…"
FANWISE_DEMO="$(cd "$FRAMES" && pwd)" "$APP/Contents/MacOS/Fanwise"
echo "$(ls "$FRAMES" | grep -c '^frame-') frames"
swift build --product fanctl >/dev/null
.build/debug/fanctl status

if [ -n "$OUT" ]; then
    swift scripts/make-gif.swift "$FRAMES" "$OUT"
fi
