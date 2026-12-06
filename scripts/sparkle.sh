#!/bin/sh
# Runs one of Sparkle's command-line tools from the Sparkle package SwiftPM downloads,
# fetching the package first if needed.
#
#   scripts/sparkle.sh <tool> [arguments…]     e.g. scripts/sparkle.sh generate_keys -p
#
# The tools are generate_keys, sign_update and generate_appcast.
set -eu
TOOL="${1:?usage: scripts/sparkle.sh <tool> [arguments…]}"
shift
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

find_tool() {
    # SwiftPM names the artifacts folder after the package; don't depend on its spelling.
    for f in "$ROOT"/.build/artifacts/*/Sparkle/bin/"$TOOL"; do
        [ -x "$f" ] && { echo "$f"; return; }
    done
    # Nothing found is an empty answer, not a failure that would stop the script (set -e).
    return 0
}

FOUND="$(find_tool)"
if [ -z "$FOUND" ]; then
    swift package --package-path "$ROOT" resolve >&2
    FOUND="$(find_tool)"
fi
[ -n "$FOUND" ] || { echo "Sparkle's $TOOL isn't in $ROOT/.build/artifacts." >&2; exit 1; }
exec "$FOUND" "$@"
