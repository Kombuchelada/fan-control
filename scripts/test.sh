#!/bin/sh
# Runs the unit tests, then the release scripts' checks (scripts/test-appcast.py). Works with
# just the Command Line Tools (no Xcode), which keep the Swift Testing framework outside the
# default search paths. Arguments go to `swift test`.
set -eu
cd "$(dirname "$0")/.."
DEV="$(xcode-select -p)"
case "$DEV" in
*CommandLineTools*)
    F="$DEV/Library/Developer/Frameworks"
    swift test -Xswiftc -F"$F" -Xlinker -F"$F" -Xlinker -rpath -Xlinker "$F" \
        -Xlinker -rpath -Xlinker "$DEV/Library/Developer/usr/lib" "$@"
    ;;
*) swift test "$@" ;;
esac
python3 scripts/test-appcast.py
