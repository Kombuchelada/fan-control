<img src="assets/icon.png" width="96" height="96" alt="">

# Fan Control

[![CI](https://github.com/Kombuchelada/fan-control/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Kombuchelada/fan-control/actions/workflows/ci.yml)

A native macOS menu bar app for choosing how your Intel Mac's fans respond to heat. Pick a fan curve from the menu bar, from near-silent to full blast, and see live temperatures and fan speeds at a glance.

<img src="assets/demo.gif" width="292" alt="Choosing Full Speed from the Fan Control menu. The fan icon in the menu bar fills in, the check mark moves from Automatic to Full Speed, and both fans climb from about 1,800 rpm to over 6,900 rpm.">

<p>
  <img src="assets/menu.png" width="292" alt="The Fan Control menu, showing temperatures, fan speeds and the five fan curves">
  &nbsp;
  <img src="assets/settings.png" width="380" alt="The Fan Curve tab in Settings, charting each curve against the current temperature">
</p>

**Website:** [kombuchelada.github.io/fan-control](https://kombuchelada.github.io/fan-control/), with help for Intel Macs that run hot, slow down or get loud.

| Curve | Behavior |
| --- | --- |
| **Automatic** | macOS manages the fans, as it does without this app. |
| **Quiet** | Minimum speed until 62 °C, then an unhurried ramp. Brief load spikes go unheard. |
| **Balanced** | A gentle ramp from 52 °C, with smoothing so the fans don't hunt up and down. |
| **Performance** | Ramps early and fast to keep the CPU cool enough to hold boost clocks. |
| **Full Speed** | Every fan at its top speed. |

On the 16-inch MacBook Pro (2019), the top speed is well above what macOS ever uses: about 7,600 rpm rather than 5,300. See [Top speeds](#top-speeds).

## Requirements

- **An Intel Mac with fans.** Apple silicon (M1 and later) Macs control their fans differently, and this app doesn't support them.
- **macOS 14 Sonoma or later.**

In practice, that means:

| macOS | Intel Macs that can run it |
| --- | --- |
| 26 | MacBook Pro 16" (2019), MacBook Pro 13" (2020, four Thunderbolt ports), iMac 27" (2020), Mac Pro (2019) |
| 15 Sequoia | The above, plus MacBook Pro (2018 and later), MacBook Air (2020), iMac (2019), iMac Pro, Mac mini (2018) |
| 14 Sonoma | The above, plus MacBook Air (2018–2019) |

It has been tested on a 16-inch MacBook Pro (2019). MacBook Pro and MacBook Air models use the same fan controls and should work the same way. iMac, Mac mini and especially Mac Pro are untested. If the app can't read a temperature on your Mac, it runs the fans at full speed rather than guessing.

Don't run Fan Control at the same time as another app that sets fan speeds, such as Macs Fan Control. The two will fight over the fans.

## Installing

### Homebrew

```sh
brew install --cask kombuchelada/tap/fan-control
```

`brew upgrade` keeps it up to date. `brew uninstall --cask fan-control` removes the app; add `--zap` to also remove its helper and settings.

### Download

1. Download **Fan-Control.pkg** from the [latest release](https://github.com/Kombuchelada/fan-control/releases/latest).
2. Open it and follow the installer. It asks for your administrator password, installs Fan Control in **Applications** and opens the app.

Prefer not to use an installer? Download **Fan-Control.zip** instead, drag **Fan Control** into **Applications** and open it.

Releases, including the installer, are signed with a Developer ID and notarized by Apple.

### Build from source

You need the Xcode Command Line Tools; the full Xcode app isn't required. Apps you build yourself aren't blocked by Gatekeeper, so the app opens without any signing setup; whether its helper runs is less certain (see below).

1. Install the Command Line Tools, if you don't have them:

   ```sh
   xcode-select --install
   ```

2. Clone the repository, then build and install the app:

   ```sh
   git clone https://github.com/Kombuchelada/fan-control.git
   cd fan-control
   scripts/build.sh --install
   ```

   This builds `Fan Control.app`, copies it to `/Applications` and opens it. A fan icon appears in the menu bar.

To build without installing, run `scripts/build.sh`. The app is written to `build/Fan Control.app`.

Choose your first fan curve from the copy in `/Applications`, not from `build/`: the app registers the helper inside the copy you're running.

Builds from source are ad-hoc signed, so they have no team ID. The helper accepts an ad-hoc signed app by its bundle identifier instead. It hasn't been confirmed yet whether macOS lets an ad-hoc signed app register its helper this way, and runs the helper once you allow it. If curves don't start after you allow the helper, signing the build with a certificate from an Apple developer account may help, such as `SIGN_IDENTITY="Apple Development: …" scripts/build.sh --install`; that hasn't been tested either.

### Allowing the helper

Fan Control sets fan speeds through a small helper that runs from inside the app (see [How it works](#how-it-works)). The first time you choose a fan curve, macOS asks you to allow it, however you installed the app:

1. Click **Open System Settings** in the alert Fan Control shows. (Later, **Settings… → General → Open Login Items…** does the same.)
2. Under **Allow in the Background**, turn on **Fan Control**. This is in **General → Login Items & Extensions** (**General → Login Items** on macOS 14), and needs an administrator's approval.

The curve you chose starts as soon as you allow it, and from then on macOS starts the helper at every startup. It hasn't been confirmed yet whether it stays allowed when you update or reinstall the app. If a curve doesn't start after an update, check that Fan Control is still turned on there.

**Updating from Fan Control 1.1.1 or earlier,** which installed the helper in `/Library` instead: the old helper has to go before the new one can run. The installer package removes it for you. Otherwise Fan Control asks for your administrator password to remove it, the first time it opens with a curve saved or when you next choose a curve. Either way, macOS controls the fans from the moment the old helper is removed until you allow the new one as above.

## Using it

**Choose a fan curve.** Click the fan icon in the menu bar and pick a curve. The first time you choose anything other than Automatic, macOS asks you to allow Fan Control's helper (see [Allowing the helper](#allowing-the-helper)). After that, switching curves is instant.

While a curve is active, the menu bar icon is filled in. Choose **Automatic** to hand the fans back to macOS.

**Check temperatures.** The menu shows the CPU and graphics temperatures and each fan's speed, updated every second while the menu is open.

**Settings** (menu → **Settings…**, or ⌘, while the menu is open) has three tabs:

- **Fan Curve:** a chart of every curve, with the current temperature and fan speed marked, and an explanation of the selected curve.
- **Sensors:** live readings, including each fan's minimum and maximum speed.
- **General:**
  - **Show temperature in menu bar** puts the current temperature next to the fan icon.
  - **Open at login** starts Fan Control when you log in. Your last curve is restored automatically.
  - **Check for updates automatically** looks for a new version once a day. **Check for Updates…** in the menu looks right away. Builds from source have neither.
  - **Uninstall…** removes the helper.

**Quitting** Fan Control returns the fans to automatic control, unless another user's Fan Control is still running a curve.

**Several users on one Mac.** Each user can run Fan Control with their own curve. The fans follow the choice of the user at the screen; with nobody at the screen, they follow the most recent choice. When one user quits Fan Control or logs out, the fans switch to whatever the remaining users chose, and go back to automatic control once nobody wants a curve.

## Safety

- Above 90 °C every curve ramps toward full speed, reaching it at 97 °C, whatever the chosen curve says.
- Fans go back to automatic control when no running copy of the app wants a curve (for example after it quits or crashes), when the helper is stopped, and at every boot.
- If no temperature can be read for 10 seconds, the helper runs the fans at full speed. Shorter gaps, like the moment after every wake when the SMC reports no valid temperatures, keep the fans at the speed they had.
- Target speeds are always clamped to each fan's own minimum and top speed.
- If something else changes a fan's speed while a curve is active, the helper sets it back after a few seconds. macOS does this when Siri opens, to quiet the fans for about five seconds; the helper allows that pause, then returns to the curve. Above 90 °C it doesn't wait.

## Uninstalling

If you installed with Homebrew, run `brew uninstall --zap --cask fan-control`. Otherwise:

1. Open **Settings… → General** and click **Uninstall…** next to **Fan control helper**.
2. Quit Fan Control and delete it from `/Applications`.
3. If you used the installer, you can also remove its receipt: `sudo pkgutil --forget app.fancontrol.FanControl.pkg`.

If you delete the app without uninstalling the helper first, the running helper notices within a few seconds that its program is gone, hands the fans back to macOS and stops. It hasn't been confirmed yet whether macOS then drops Fan Control from **Allow in the Background** by itself; if it's still listed there, turn it off.

If you installed Fan Control 1.1.1 or earlier and have already deleted the app, remove its helper from Terminal:

```sh
sudo launchctl bootout system/app.fancontrol.helper
sudo rm /Library/PrivilegedHelperTools/app.fancontrol.helper /Library/LaunchDaemons/app.fancontrol.helper.plist
```

## How it works

Fan speeds and temperatures live in the Mac's System Management Controller (SMC). Anyone can read them, but only root can change them, so the project has four parts:

- **`FanControl`**: the menu bar app (AppKit `NSStatusItem` and `NSMenu`; SwiftUI and Swift Charts for Settings). It reads sensors directly from the SMC.
- **`FanControlHelper`**: a small root LaunchDaemon (`app.fancontrol.helper`). It runs the control loop once a second, and it accepts XPC connections only from the Fan Control app: one signed by the same Developer ID team as the helper, or, for builds from source, one signed as `app.fancontrol.FanControl`. It runs from inside the app bundle: the app registers it with `SMAppService`, and you allow it once in System Settings.
- **`FanKit`**: shared code: SMC access, sensors, the curve definitions and the curve controller.
- **`fanctl`**: a diagnostic command line tool: `fanctl status`, `fanctl keys [prefix]`, `fanctl watch [seconds]` (a timestamped log of temperatures and each fan's mode, target and speed, kept across sleep), `sudo fanctl set <fan> <rpm>`, `sudo fanctl auto` and `sudo fanctl top-speed`.

```mermaid
flowchart LR
    subgraph user ["Runs as you"]
        app(["FanControl<br/>menu bar app"])
        cli[/"fanctl<br/>command line tool"/]
    end
    subgraph root ["Runs as root"]
        launchd{{"launchd"}}
        helper[["FanControlHelper<br/>control loop, once a second"]]
    end
    smc[("SMC<br/>via IOKit")]
    fankit>"FanKit: shared code,<br/>linked into all three programs"]

    launchd -- "starts at boot" --> helper
    app -- "XPC: a curve or Automatic,<br/>only if the caller meets<br/>the code-signing requirement" --> helper
    helper -- "writes fan mode<br/>and target speeds" --> smc
    app -. "reads temperatures<br/>and fan speeds" .-> smc
    cli -. "reads; sets speeds with sudo" .-> smc
```

Only the helper and `sudo fanctl` write to the SMC. The app reads temperatures and fan speeds from it directly, and asks the helper for any change.

Each curve maps temperature to a speed between a fan's minimum and its top speed. The input is the hotter of the CPU and GPU die temperatures. Each curve also sets how quickly the fans respond:

- **Smoothing:** temperature changes are averaged over time, so brief spikes don't make the fans surge.
- **Hysteresis:** temperatures must fall a few degrees before the fans slow down.
- **Rate limits:** how fast the fans may speed up or slow down.

The curves are defined in [`Sources/FanKit/FanProfile.swift`](Sources/FanKit/FanProfile.swift).

### Top speeds

The maximum the SMC lists for a fan is only where macOS stops. The SMC accepts higher targets, and the fan follows them until its motor is at full drive. On a 16-inch MacBook Pro (2019), the listed maximums are 5,297 and 4,905 rpm, and the fans top out near 7,800 and 7,900 rpm.

Fan Control goes past the listed maximum only on models where the top speed has been measured, listed in [`Sources/FanKit/TopSpeeds.swift`](Sources/FanKit/TopSpeeds.swift). So far that is the 16-inch MacBook Pro (2019), at 7,600 and 7,040 rpm: a little under where the left fan stops gaining, and the same 8% apart that macOS keeps the two fans. On every other Mac, the listed maximum is the top speed.

The first 60% of a curve's speed scale covers a fan's minimum to its listed maximum, and the rest covers the listed maximum to its top speed. Quiet stays within the speeds macOS uses until 93 °C, Balanced until 89 °C and Performance until 75 °C.

Running fans faster than macOS does is louder and may wear them sooner.

To measure another model, choose **Automatic**, then run `sudo .build/debug/fanctl top-speed` after `swift build --product fanctl`. It steps every fan up from its listed maximum until its speed stops rising, which takes a minute or two and is loud, then returns the fans to automatic control.

## How this was built

I built Fan Control by directing AI agents, not by writing the code by hand. Claude Code, run inside [T3 Code](https://github.com/pingdotgg/t3code), wrote the code, tests and scripts. My part is deciding what the app should do, finding where it falls short, and deciding what ships.

- **Trade-offs.** Each PR states what a change costs, and I decide whether to accept it. For example, the 16-inch MacBook Pro's fans run past macOS's listed maximum but stop at 7,600 rpm, short of the measured 7,797, so both fans can hold their targets.
- **Bugs found in use.** Most bugs fixed so far showed up on my 2019 16-inch MacBook Pro, such as fans roaring on every dark wake overnight and fans stuck at minimum after Siri opened.
- **Evidence from the hardware.** Fixes are checked on that Mac with `pmset` logs, `fanctl watch` captures across sleep, `fanctl top-speed` sweeps, and scripts that must fail against the old helper before they pass against the new one.
- **The process.** Each change starts as a GitHub issue with acceptance criteria and agreed testing decisions ([#8](https://github.com/Kombuchelada/fan-control/issues/8)–[#12](https://github.com/Kombuchelada/fan-control/issues/12)). An orchestrator agent splits it into tickets for implementer agents, which work test-first in their own git worktrees. Separate agents review the code and audit the tests: each test must protect a real contract and fail without the fix, and the commit message records why under "Test gate". The result is a PR that I review and merge.

More in [How this was built](docs/how-this-was-built.md), and the engineering stories behind the fixes:

- [Fans surging on every dark wake](docs/stories/dark-wake-fan-surge.md)
- [Measuring the fans' true top speed](docs/stories/top-speed.md)
- [Siri quieting the fans, and the helper never restoring them](docs/stories/siri-quiets-the-fans.md)
- [One user's app quitting dropped another user's curve](docs/stories/multi-user.md)
- [Signed, notarized releases and an installer](docs/stories/signed-releases.md)

## Development

```sh
scripts/build.sh                # build build/Fan Control.app (ad-hoc signed)
scripts/package.sh              # build and zip it as build/Fan-Control.zip
scripts/test.sh                 # unit tests for the curves, fan speeds, the controller and multi-user arbitration
scripts/format.sh               # format the Swift sources (swift-format, configured in .swift-format)
scripts/format.sh --check       # fail on misformatted files, without changing them
SIGN_IDENTITY=… scripts/check-multi-client.sh   # two-app check against the installed helper
SIGN_IDENTITY=… scripts/check-siri-override.sh  # opens Siri; the fans must go quiet, then return to the curve
swift scripts/make-icon.swift   # regenerate Resources/AppIcon.icns
```

- CI ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)) runs the format check, builds every product, runs the tests and assembles the app on every pull request and push to `main`.
- The helper's launchd plist is `Resources/LaunchDaemons/app.fancontrol.helper.plist`; `scripts/build.sh` puts it in the app's `Contents/Library/LaunchDaemons`, where `SMAppService` looks for it. There is no helper version to bump. When Sparkle installs an update, it replaces the app in place and opens the new one. The running helper exits within a few seconds of its file being replaced, and the updated app registers the helper again the first time it opens, since Apple's `SMAppService.h` says a launch daemon whose executable or plist changed "must be re-registered or it may not launch". The app tells that it was updated from a SHA-256 of the helper and its plist, saved with each registration, and restores the saved curve once the new helper answers. Apple's developer support says this unregister-and-register path is meant to keep the helper allowed without asking again ([forum thread](https://developer.apple.com/forums/thread/783539)), but neither that nor the curve coming back has been confirmed on a real update yet: the hardware check for the Sparkle work covers both.
- Debug builds can save their own menu and Settings window as PNGs, which is handy for checking layout without screen-recording permission. Run the debug binary from inside an app bundle with `FANCONTROL_SNAPSHOT=/some/dir`.

### Signed, notarized releases

Releases need a **Developer ID Application** certificate in your keychain, plus notarization credentials saved once with:

```sh
xcrun notarytool store-credentials <profile> --apple-id <email> --team-id <TEAMID>
```

Then:

```sh
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
INSTALLER_IDENTITY="Developer ID Installer: Your Name (TEAMID)" \
NOTARY_PROFILE=<profile> scripts/package.sh
```

This signs the app and helper with the hardened runtime, submits the zip to Apple, staples the notarization ticket to the app, and re-zips it. It then wraps the app in `build/Fan-Control.pkg` with `scripts/make-pkg.sh`, which is signed with the Developer ID Installer certificate, notarized and stapled. Attach both files to a GitHub release.

The installer copies the app into `/Applications` (never into another copy elsewhere), then its `postinstall` script (`Resources/pkg/postinstall`) removes a helper installed by Fan Control 1.1.1 or earlier and opens the app for the user at the screen. It refuses to install on Apple silicon or before macOS 14.

Once the release is published, update the Homebrew cask:

```sh
scripts/update-cask.sh 1.2     # opens a PR on Kombuchelada/homebrew-tap
```

When the helper is Developer ID signed, it only accepts connections from apps signed by the same team. Builds without a Developer ID fall back to checking the app's bundle identifier.

## License

Released into the public domain under [the Unlicense](LICENSE). Use it for anything, with or without credit.
