#!/bin/sh
# Signs a release's zip for Sparkle and lists it in the appcast the app checks for updates.
#
#   scripts/update-appcast.sh <version>        e.g. scripts/update-appcast.sh 1.2.0
#       downloads Fan-Control.zip from the published GitHub release v<version>, signs it with the
#       EdDSA key in your login keychain and adds its entry to site/appcast.xml, replacing an
#       existing entry for the same version
#
# Options:
#   --archive <zip>        sign this local zip instead of downloading the release
#   --url <url>            where the app downloads the zip from (default: the GitHub release)
#   --appcast <file>       the appcast to update (default: site/appcast.xml; created if missing)
#   --ed-key-file <file>   sign with a private key file (generate_keys -x) instead of the keychain
#
# The version numbers and minimum macOS version come from the app inside the zip. The release
# notes are the version's section of CHANGELOG.md, if it has one.
set -eu
cd "$(dirname "$0")/.."
. scripts/release.env

usage() {
    # The comment block at the top of this file.
    awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "$0" >&2
    exit 64
}

[ $# -ge 1 ] || usage
VERSION="$1"
shift
ARCHIVE=""
URL="$(release_zip_url "$VERSION")"
APPCAST="site/appcast.xml"
KEY_FILE=""
while [ $# -gt 0 ]; do
    [ $# -ge 2 ] || usage
    case "$1" in
    --archive) ARCHIVE="$2" ;;
    --url) URL="$2" ;;
    --appcast) APPCAST="$2" ;;
    --ed-key-file) KEY_FILE="$2" ;;
    *) usage ;;
    esac
    shift 2
done

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

if [ -z "$ARCHIVE" ]; then
    ARCHIVE="$WORK/Fan-Control.zip"
    echo "Downloading $URL"
    curl -fsSL -o "$ARCHIVE" "$URL"
fi

ditto -x -k "$ARCHIVE" "$WORK/unzipped"
PLIST="$WORK/unzipped/Fan Control.app/Contents/Info.plist"
[ -f "$PLIST" ] || { echo "$ARCHIVE doesn't contain Fan Control.app." >&2; exit 1; }
plist() {
    value="$(plutil -extract "$1" raw -o - "$PLIST" 2>/dev/null)" || value=""
    [ -n "$value" ] || { echo "The app in $ARCHIVE has no $1 in its Info.plist." >&2; exit 1; }
    echo "$value"
}
# Assigned one by one, because set -e doesn't see a failure inside a command's arguments.
SHORT_VERSION="$(plist CFBundleShortVersionString)"
BUILD="$(plist CFBundleVersion)"
MINIMUM_SYSTEM_VERSION="$(plist LSMinimumSystemVersion)"
if [ "$SHORT_VERSION" != "$VERSION" ]; then
    echo "The app in $ARCHIVE is version $SHORT_VERSION, not $VERSION." >&2
    exit 1
fi

if [ -n "$KEY_FILE" ]; then
    set -- --ed-key-file "$KEY_FILE"
else
    set --
fi
# sign_update prints its errors to standard output.
if ! SIGNATURE="$(scripts/sparkle.sh sign_update -p "$@" "$ARCHIVE")"; then
    echo "$SIGNATURE" >&2
    exit 1
fi

LENGTH="$(wc -c < "$ARCHIVE" | tr -d ' ')"
mkdir -p "$(dirname "$APPCAST")"
python3 -I scripts/appcast.py "$APPCAST" \
    --version "$VERSION" \
    --build "$BUILD" \
    --minimum-system-version "$MINIMUM_SYSTEM_VERSION" \
    --url "$URL" \
    --length "$LENGTH" \
    --signature "$SIGNATURE" \
    --changelog CHANGELOG.md
echo "Listed $VERSION in $APPCAST"
