# Security policy

## Supported versions

Only the [latest release](https://github.com/Kombuchelada/fanwise/releases/latest) gets security fixes. If you're on an older version, update first and check whether the problem is still there.

## Reporting a vulnerability

Please report vulnerabilities privately, not in a public issue. Use GitHub's private vulnerability reporting: on the repository's **Security** tab, click **Report a vulnerability**, or go straight to [the advisory form](https://github.com/Kombuchelada/fanwise/security/advisories/new).

Include the version, your Mac model and macOS version, and the steps to reproduce.

## Trust boundary

Setting fan speeds needs root, so Fanwise has a privileged helper: a LaunchDaemon (`io.github.kombuchelada.fanwise.helper`) that runs as root from inside the app bundle, at `Fanwise.app/Contents/Library/LaunchServices/io.github.kombuchelada.fanwise.helper`. That helper is the part worth attacking.

- **Who can talk to it.** The helper listens on the Mach service `io.github.kombuchelada.fanwise.helper` and accepts an XPC connection only if the client meets a code-signing requirement ([`ClientRequirement.swift`](Sources/FanwiseHelper/ClientRequirement.swift)). A Developer ID signed helper requires a client signed by Apple-issued certificates from the same team, with the identifier `io.github.kombuchelada.fanwise`. A helper built from source with an ad-hoc signature has no team to compare, so it only checks the client's signing identifier, which any local app can claim by signing itself with that identifier. A build from source therefore trusts every app on that Mac to set its fan speeds.
- **What a client can do.** The XPC interface ([`HelperProtocol.swift`](Sources/FanKit/HelperProtocol.swift)) has three calls: read the helper's version, follow a fan curve, and return to automatic control. Curves are validated, and target speeds are clamped to each fan's own minimum and top speed. A client can't run commands, read or write files, or write arbitrary SMC keys.
- **Installing it.** The app installs and removes the helper with the standard macOS administrator prompt; the `.pkg` installer does the same with the password it asks for.

Of particular interest: any way for another app or user to reach the helper, to make it write something other than a clamped fan target, or to keep the fans from returning to automatic control.
