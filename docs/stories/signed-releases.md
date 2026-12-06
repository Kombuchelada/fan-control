# Signed, notarized releases and an installer

Shipped in [#1](https://github.com/Kombuchelada/fan-control/pull/1) (1.0.1) and [#4](https://github.com/Kombuchelada/fan-control/pull/4).

## Goal

Downloads that open without Gatekeeper's "Open Anyway" workaround, and an install that sets up the root helper with one password prompt.

## What changed

- **Signing and notarization (#1).** `scripts/build.sh` signs the app and helper with a Developer ID, the hardened runtime and a secure timestamp when `SIGN_IDENTITY` is set, and ad-hoc otherwise, so building from source needs no setup. `scripts/package.sh` notarizes and staples.
- **Stricter helper access (#1).** A Developer ID signed helper reads its own Team ID and accepts XPC clients only if Apple-issued certificates from the same team signed them. Builds from source keep a bundle-identifier check.
- **Installer package (#4).** `scripts/make-pkg.sh` wraps the app in a signed, notarized `.pkg`. It always installs into `/Applications`, so Installer never updates some other copy with the same bundle ID. Its post-install script sets up the helper, so the app doesn't need to ask for a password later. It refuses Apple silicon and macOS before 14.

## Evidence

- Notarization **Accepted** by Apple for the app and for the package. `spctl` reports `accepted, source=Notarized Developer ID`.
- Helper access: an ad-hoc signed client claiming the app's identifier is rejected (error 4097). The same client signed with the team's Developer ID is accepted.
- A real install from a copy marked as downloaded: no Gatekeeper warning, one password prompt, the helper reinstalled and the app relaunched as the user at the screen. The `build/` copy of the app was untouched, which confirms the package doesn't relocate.

## Gaps

- The Apple silicon refusal is untested; no Apple silicon Mac was available.
- How a fresh install's background item is labeled wasn't checked without resetting the Mac's background-item database.
