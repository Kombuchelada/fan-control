#!/bin/sh
# Points the Homebrew cask at a published release and opens a PR on the tap.
#
#   scripts/update-cask.sh <version>        e.g. scripts/update-cask.sh 1.1.1
#   scripts/update-cask.sh <version> --no-auto-updates
#       don't add `auto_updates true`, for the first release that updates itself (README › Development)
#
# Needs gh, logged in with push access to the tap. TAP overrides the tap repository.
set -eu
. "$(dirname "$0")/release.env"

usage() {
    echo "usage: scripts/update-cask.sh <version> [--no-auto-updates]" >&2
    exit 64
}

{ [ $# -ge 1 ] && [ $# -le 2 ]; } || usage
VERSION="$1"
AUTO_UPDATES=1
case "${2:-}" in
"") ;;
--no-auto-updates) AUTO_UPDATES=0 ;;
*) usage ;;
esac
TAP="${TAP:-Kombuchelada/homebrew-tap}"
CASK="Casks/fanwise.rb"
URL="$(release_zip_url "$VERSION")"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "Downloading $URL"
curl -fsSL -o "$WORK/Fanwise.zip" "$URL"
SHA="$(shasum -a 256 "$WORK/Fanwise.zip" | cut -d' ' -f1)"

gh repo clone "$TAP" "$WORK/tap" -- -q
cd "$WORK/tap"
BRANCH="fanwise-$VERSION"
git switch -q -c "$BRANCH"
sed -i '' -e "s/^  version \".*\"/  version \"$VERSION\"/" -e "s/^  sha256 \".*\"/  sha256 \"$SHA\"/" "$CASK"
# The app updates itself with Sparkle, so `brew upgrade` leaves it alone (unless --greedy) and
# `brew outdated` doesn't nag. Homebrew's stanza order puts it just before depends_on.
NOTE=""
if [ "$AUTO_UPDATES" = 1 ] && ! grep -q '^  auto_updates true$' "$CASK"; then
    if ! awk '!done && /^  (depends_on|app) / { print "  auto_updates true"; done = 1 } { print }
            END { exit !done }' "$CASK" > "$WORK/cask.rb"; then
        echo "Couldn't add \`auto_updates true\` to $CASK: it has no depends_on or app line to put it before." >&2
        exit 1
    fi
    mv "$WORK/cask.rb" "$CASK"
    NOTE=" Adds \`auto_updates true\`: the app updates itself with Sparkle from this release on."
fi
if git diff --quiet; then
    echo "The cask already points at $VERSION."
    exit 0
fi
git diff
git commit -qam "fanwise $VERSION"
git push -q -u origin "$BRANCH"
gh pr create --repo "$TAP" --base main --head "$BRANCH" \
    --title "fanwise $VERSION" \
    --body "Updates the fanwise cask to [$VERSION](https://github.com/$REPO/releases/tag/v$VERSION). sha256 computed from the published zip.$NOTE"
