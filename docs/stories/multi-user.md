# One user's app quitting dropped another user's curve

Fixed in [#2](https://github.com/Kombuchelada/fan-control/pull/2), released in 1.0.2.

## Symptom

With Fan Control running in two user accounts, logging out of one account returned the fans to Automatic. The other account's app still showed, and wanted, Performance.

## Hypotheses ruled out

- The macOS 26.7.3 update restarting the helper. It had run once since boot and never exited.
- A second helper instance. There is only one system daemon.

## Cause

The helper tracked a single "owner" app. A second app taking over silently displaced the first. When the owner disconnected, or any app sent "automatic" as it quit, the helper released the fans, even though another app still wanted a curve.

## Fix

The helper keeps one request (a curve, or Automatic) per connected app, in a new FanKit type, `ControlArbiter`:

- The request of the user at the screen wins. The helper watches for console-user changes, so fast user switching hands control to whoever is now at the screen.
- Otherwise, the most recent request wins.
- A disconnect withdraws only that app's request. The fans return to automatic once nobody wants a curve.

The app no longer sends "automatic" as it quits. It registers its saved choice at launch and sends it again after a helper restart.

## Tests

- **Integration:** `scripts/check-multi-client.sh` uses `fanctl client` to act as two apps against the installed helper. App A follows Full Speed, app B takes over and quits, and A's curve must still be in effect. Red on every run against the old helper, both when B sends "automatic" on quit and on a plain disconnect. Green on every run against the new one.
- **Unit:** `ControlArbiterTests` covers a leaving app keeping another's curve, priority for the user at the screen, an explicit Automatic winning, and returning to automatic when every app has gone.

## Gap

Not covered: a real second macOS user. Priority for the user at the screen is covered only by the unit tests.
