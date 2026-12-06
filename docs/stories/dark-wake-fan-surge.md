# Fans surging on every dark wake

Fixed in [#7](https://github.com/Kombuchelada/fan-control/pull/7), released in 1.1.1.

## Symptom

Overnight, with the lid open and the screen locked, the fans kept roaring to full speed for a few seconds at a time. Nobody was using the Mac.

## Investigation

The power log (`pmset -g log`) showed the Mac was not awake all night. It was asleep and dark-waking every few minutes, from 19:20 to 20:58 ET on 5 December.

To see what happens to the fans across a wake, the first commit of the fix added `fanctl watch` ([4cd122a](https://github.com/Kombuchelada/fan-control/commit/4cd122a)). Every half second it prints the raw temperatures and each fan's mode, target, speed, minimum and status, and it marks gaps such as sleep.

## Evidence

`fanctl watch` running through a sleep test caught the moment of a wake:

```text
13:21:59.150  cpu=-127 gpu=-127 | F0 Md=0 Tg=0    | F1 Md=0 Tg=0
13:21:59.718  cpu=35   gpu=45   | F0 Md=1 Tg=7600 | F1 Md=1 Tg=7040   ← helper's fail-safe
13:22:00.235  cpu=35   gpu=45   | F0 Md=1 Tg=2269 | F1 Md=1 Tg=2101
```

For a moment after the wake, every temperature sensor reads −127 °C, and the SMC drops both fans to automatic (`Md=0`) with a zero target. The helper's tick in that gap forces both fans to their top speeds, 7,600 and 7,040 rpm. On its next tick the readings are back and the fans return to the curve.

## Root cause

FanKit ignores sensor values outside 5–125 °C, so −127 °C counts as no reading. The helper treated any missing reading as a reason to fail safe at full speed, and held it until readings came back. Full speed on this Mac is 7,600 rpm, above macOS's own 5,297 rpm maximum (see [top speeds](top-speed.md)). So every wake, dark wakes included, ran the fans at top speed.

## Fix

The fail-safe stays, but a short gap no longer triggers it ([31d118b](https://github.com/Kombuchelada/fan-control/commit/31d118b)):

- `CurveController.update` takes an optional temperature. With no temperature, it holds its last speed for up to 10 seconds, then fails safe to full speed as before.
- If there has never been a reading, it fails safe at once. A Mac with no readable sensor still runs its fans at full speed.
- `FanService` passes missing readings through instead of handling them itself. For the [Siri pause](siri-quiets-the-fans.md), a missing reading counts as "too hot to wait" only once the controller is failing safe.
- The helper logs when the fail-safe starts.
- Helper version 7, so the app reinstalls the helper.

The trade-off: for up to 10 seconds with no reading, the fans keep their last speed rather than going to full speed.

## Test

`briefMissingReadingsHoldTheSpeedThenFailSafe` covers the contract: hold, then full speed, then resume when readings return. It fails against the old behavior, where a missing reading meant full speed at once, and it fails if the hold never ends. `noReadingYetFailsSafeAtOnce` keeps the fail-safe for a Mac with no readable sensor.

Before this change, nothing tested missing readings; the fail-safe lived untested in `FanService`. Both tests call `CurveController.update`, the same call the helper makes, with no test-only hooks. All 19 tests in `scripts/test.sh` pass.

## Still unexplained

After the full wake that night, the fans stayed fast at a low temperature until the curve was switched to Automatic and back. A kernel trace of the helper's SMC calls showed every tick in that minute saw the fans forced and on target. So the SMC was likely overriding the target without the readings showing it. That hasn't been captured yet. `fanctl watch` is logging to catch it.
