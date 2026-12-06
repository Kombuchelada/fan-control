#!/bin/sh
# Builds "build/Fan Control.app".
#   scripts/build.sh            build the app
#   scripts/build.sh --install  also copy it to /Applications and launch it
#
# By default the app is ad-hoc signed. That is enough for the app to open on your own Mac;
# whether macOS runs an ad-hoc signed helper registered with SMAppService is unconfirmed.
# Set SIGN_IDENTITY to a "Developer ID Application: …" certificate in your keychain
# to sign for distribution (hardened runtime and a secure timestamp, as notarization requires).
#
# Set SPARKLE_PUBLIC_KEY to the EdDSA public key that release updates are signed with, and the
# app checks SPARKLE_FEED_URL (scripts/release.env) for updates. Without it the app offers none.
set -eu
cd "$(dirname "$0")/.."
. scripts/release.env

APP="build/Fan Control.app"
HELPER_ID="app.fancontrol.helper"
APP_ID="app.fancontrol.FanControl"

swift build -c release --product FanControl
swift build -c release --product FanControlHelper
BIN="$(swift build -c release --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks" \
    "$APP/Contents/Library/LaunchServices" "$APP/Contents/Library/LaunchDaemons"
cp "$BIN/FanControl" "$APP/Contents/MacOS/FanControl"
# SwiftPM leaves Sparkle next to the executable and links the app to look for it there.
# ditto keeps the framework's symlinks.
ditto "$BIN/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
install_name_tool -add_rpath @executable_path/../Frameworks "$APP/Contents/MacOS/FanControl"
cp "$BIN/FanControlHelper" "$APP/Contents/Library/LaunchServices/$HELPER_ID"
# The app registers the helper with SMAppService.daemon(plistName:), which looks here.
cp "Resources/LaunchDaemons/$HELPER_ID.plist" "$APP/Contents/Library/LaunchDaemons/"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ -n "${SPARKLE_PUBLIC_KEY:-}" ]; then
    plutil -insert SUFeedURL -string "$SPARKLE_FEED_URL" "$APP/Contents/Info.plist"
    plutil -insert SUPublicEDKey -string "$SPARKLE_PUBLIC_KEY" "$APP/Contents/Info.plist"
fi
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# The helper only accepts XPC connections from a client signed as $APP_ID and, when
# it is Developer ID signed, by the same team. So both must use the same identity.
IDENTITY="${SIGN_IDENTITY:--}"
if [ "$IDENTITY" = "-" ]; then
    SIGN_FLAGS="--options runtime"
else
    SIGN_FLAGS="--options runtime --timestamp"
fi
sign() {
    # shellcheck disable=SC2086
    codesign --force --sign "$IDENTITY" $SIGN_FLAGS "$@"
}
# Sparkle's nested code first, inside out, as Sparkle's documentation lists it
# (https://sparkle-project.org/documentation/sandboxing/#code-signing).
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
SPARKLE_VERSION="$SPARKLE/Versions/$(readlink "$SPARKLE/Versions/Current")"
sign "$SPARKLE_VERSION/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$SPARKLE_VERSION/XPCServices/Downloader.xpc"
sign "$SPARKLE_VERSION/Autoupdate"
sign "$SPARKLE_VERSION/Updater.app"
sign "$SPARKLE"
sign --identifier "$HELPER_ID" "$APP/Contents/Library/LaunchServices/$HELPER_ID"
sign --identifier "$APP_ID" "$APP"
codesign --verify --strict --deep "$APP"
echo "Built $APP (signed with ${SIGN_IDENTITY:-ad-hoc signature})"

if [ "${1:-}" = "--install" ]; then
    osascript -e 'tell application id "app.fancontrol.FanControl" to quit' 2>/dev/null || true
    rm -rf "/Applications/Fan Control.app"
    cp -R "$APP" /Applications/
    open "/Applications/Fan Control.app"
    echo "Installed to /Applications"
fi
