---
title: What a fan curve can and can't fix
order: 5
summary: What changing how the fans respond actually does, the problems it can't touch, and the trade-offs.
description: >-
  What a fan curve on an Intel Mac changes and what it can't: quieter or cooler, fewer surges, less
  throttling under load, but no fix for dust, dried thermal paste, background load or power limits.
---

## What a fan curve is

A fan curve is the rule that turns a temperature into a fan speed. macOS has its own, tuned to balance noise and heat. A fan app swaps in a different rule. With {{ site.name }} you pick one of five from the menu bar.

A curve controls:

- **When the fans start to speed up**, and how fast they spin at each temperature.
- **How quickly they react.** Smoothing ignores brief spikes. Rate limits stop sudden jumps.
- **How fast they can go.** On the 16-inch MacBook Pro (2019), {{ site.name }} runs the fans well past the maximum macOS uses.

## What it can do

- **Make the Mac quieter at light loads.** The chip runs warmer to get there, within the limits it's designed for.
- **Stop the fans surging** up and down on short spikes.
- **Keep the chip cooler under a long, heavy load.** That can mean less throttling: the CPU holds its boost speed for longer before heat pulls it back. How much depends on the Mac, the room and the work.
- **Cool the Mac down faster** after heavy work, so the case and keyboard are cooler.

## What it can't do

- **Make less heat.** The heat comes from the work the Mac is doing. Only doing less work, or Low Power Mode on a MacBook, reduces it.
- **Fix dust or dried thermal paste.** Faster fans push more air through clogged fins, which helps a little. The fix is cleaning the fans and replacing the paste.
- **Stop background work.** If Spotlight or a runaway app is using the CPU, the fix is in Activity Monitor.
- **Raise the chip's power limits.** An Intel chip drops to a lower power level after a short burst however cool it is.
- **Speed up a Mac that's slow for other reasons**, like too little memory or a full disk. See [the slowdowns that aren't heat]({{ '/help/intel-mac-slow-thermal-throttling/#slowdowns-that-arent-heat' | relative_url }}).
- **Fix a noisy, damaged fan.**
- **Work on Apple silicon.** M1 and later Macs control their fans differently, and run much cooler.

## The trade-offs

- Cooler means louder, and quieter means hotter. There's no curve that's both.
- Fans running faster than macOS runs them may wear sooner.
- Fans use a little power, so a faster curve costs a little battery.

## Try these first

These cost nothing and need no app:

1. Check Activity Monitor for anything using the CPU.
2. Use the Mac on a hard surface with the vents clear.
3. Try charging from the other side, and unplugging an external display.
4. On a Mac that's a few years old, have the fans cleaned and the thermal paste replaced.

<div class="fits" markdown="1">
## Where {{ site.name }} fits

If you've done those and want the fans to lean one way, quieter or cooler, that's what {{ site.name }} is for. It's free. [Download it]({{ '/#install' | relative_url }}) or read [the source]({{ site.repository }}).
</div>
