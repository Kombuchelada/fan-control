# Siri quieting the fans, and the helper never restoring them

Fixed in [#5](https://github.com/Kombuchelada/fan-control/pull/5), released in 1.1.

## Symptom

With a curve active, the fans sat at their minimum speed. The CPU reached 100 °C with both fans at minimum.

## Cause

When Siri opens, macOS drops every fan's target to its minimum and leaves the fans in forced mode. Under automatic control, the SMC resumes by itself about five seconds later. Under a curve, nothing resumed. The helper only rewrote a target when the curve's own speed moved by 15 rpm or the fan left forced mode. Under Full Speed, or at the top of the 90–97 °C safety ramp, that never happens.

Samples of fan mode (`F0Md`) and targets (`F0Tg`, `F1Tg`) on a 16-inch MacBook Pro (2019), Siri opened at the marked second:

```text
macOS alone (Automatic, CPU under load): quiet for about five seconds, then back
11:56:04 F0Md=0 F0Tg=3552 F1Tg=3289
11:56:05 F0Md=0 F0Tg=1836 F1Tg=1700   <- Siri opened
11:56:10 F0Md=0 F0Tg=2293 F1Tg=2123
11:56:13 F0Md=0 F0Tg=3664 F1Tg=3393

Before the fix (Full Speed): the targets drop and stay down
11:46:00 F0Md=1 F0Tg=5297 F1Tg=4905
11:46:01 F0Md=1 F0Tg=1836 F1Tg=1700   <- Siri opened
11:46:19 F0Md=1 F0Tg=1836 F1Tg=1700
```

That `assistantd` is the writer is inferred, not observed. The kernel logs its thread reading the fan targets in the same second they drop, but successful SMC writes aren't logged.

## Fix, in two steps

The first commit ([69b7c5a](https://github.com/Kombuchelada/fan-control/commit/69b7c5a)) read each fan's target back every tick and rewrote it at once when it didn't match. That fixed the stuck fans but took away Siri's quiet.

The second commit ([f3b6356](https://github.com/Kombuchelada/fan-control/commit/f3b6356)) matches what macOS does under automatic control. When something else retargets a forced fan, the helper leaves the fans alone for four ticks, then writes the curve's speeds again. It doesn't wait at 90 °C or above. A newly chosen curve ends the pause.

```text
After the fix (Full Speed)
12:00:19 F0Md=1 F0Tg=5297 F1Tg=4905
12:00:23 F0Md=1 F0Tg=1836 F1Tg=1700   <- Siri opened
12:00:27 F0Md=1 F0Tg=5297 F1Tg=4905
```

## Test

`scripts/check-siri-override.sh` runs against the installed helper. A signed `fanctl` client follows Full Speed, the script opens the real Siri, and the targets must be at minimum 3 seconds later and back at maximum 6 seconds after that. It reports "not run" rather than passing if Siri never touched the fans.

It goes red against both wrong behaviors:

- the old helper, which never restored the fans: `FAIL: the fans' targets were changed and the helper didn't set them again`
- the first commit, which restored them at once: `FAIL: the helper didn't leave the fans quiet for Siri`

## Costs and gaps

- Anything that retargets a forced fan gets the four-second pause, not only Siri. Another fan app running alongside would win for four seconds out of every five.
- Each tick makes up to two more SMC reads per fan.
- On a Mac whose SMC stores a target more than 15 rpm away from what was written, the helper would pause and rewrite in a loop. Not seen on the tested Mac; other models are untested.
- Not exercised: the 90 °C path that skips the pause.
