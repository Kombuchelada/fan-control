#!/bin/sh
# Builds the app and packages it for distribution as build/Fan-Control.zip and, with an
# installer certificate, build/Fan-Control.pkg.
#
#   scripts/package.sh
#       ad-hoc signed zip (Gatekeeper will block it on other Macs)
#   SIGN_IDENTITY="Developer ID Application: …" INSTALLER_IDENTITY="Developer ID Installer: …" \
#   NOTARY_PROFILE=<profile> scripts/package.sh
#       Developer ID signed zip and installer package, both notarized and stapled, ready to publish
#
# NOTARY_PROFILE names credentials saved with `xcrun notarytool store-credentials`.
# Leave out INSTALLER_IDENTITY to skip the .pkg.
#
# With SIGN_IDENTITY, the app checks for updates signed with the Sparkle key in your login
# keychain (README › Development › Updates): its public key goes into the app unless
# SPARKLE_PUBLIC_KEY is already set. A notarized release without one fails.
set -eu
cd "$(dirname "$0")/.."

APP="build/Fan Control.app"
ZIP="build/Fan-Control.zip"

zip_app() {
    rm -f "$ZIP"
    # ditto keeps the bundle's structure, symlinks and code signature intact.
    ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
}

if [ -n "${NOTARY_PROFILE:-}" ] && [ -z "${SIGN_IDENTITY:-}" ]; then
    echo "NOTARY_PROFILE needs SIGN_IDENTITY: Apple only notarizes Developer ID signed apps." >&2
    exit 64
fi
if [ -n "${SIGN_IDENTITY:-}" ] && [ -z "${SPARKLE_PUBLIC_KEY:-}" ]; then
    # -p only looks up the key; it never creates one. It prints its errors to standard output.
    if KEY="$(scripts/sparkle.sh generate_keys -p)"; then
        SPARKLE_PUBLIC_KEY="$KEY"
        export SPARKLE_PUBLIC_KEY
        echo "Using the Sparkle public key from your keychain: $KEY"
    else
        echo "$KEY" >&2
        echo "Building without updates: this app won't check for any." >&2
    fi
fi
if [ -n "${NOTARY_PROFILE:-}" ] && [ -z "${SPARKLE_PUBLIC_KEY:-}" ]; then
    echo "No Sparkle key: a release built without one could never update itself, and its users would" >&2
    echo "be stuck on it. Create the key once (README › Development › Updates) or set SPARKLE_PUBLIC_KEY." >&2
    exit 1
fi

scripts/build.sh
zip_app

if [ -n "${NOTARY_PROFILE:-}" ]; then
    echo "Submitting to Apple for notarization (usually a few minutes)…"
    xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait --timeout 30m
    # Attach the notarization ticket to the app so it also opens offline, then re-zip.
    xcrun stapler staple "$APP"
    xcrun stapler validate "$APP"
    zip_app
    spctl --assess --type execute --verbose=2 "$APP"
fi

shasum -a 256 "$ZIP"

if [ -n "${INSTALLER_IDENTITY:-}" ]; then
    scripts/make-pkg.sh "$APP" build/Fan-Control.pkg
fi
