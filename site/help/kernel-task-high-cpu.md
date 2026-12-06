---
title: kernel_task using a lot of CPU
order: 3
summary: Why macOS itself takes CPU time when your Mac is hot, why you shouldn't fight it, and how to find the real cause.
description: >-
  Why kernel_task uses a lot of CPU on a hot Intel Mac. It's macOS cooling the chip by keeping
  CPU time away from other apps. How to find the real cause of the heat.
---

## What kernel_task is

`kernel_task` is macOS itself: the core of the operating system. It shows up in Activity Monitor like any other process, but you can't quit it.

One of its jobs is managing temperature. When the CPU gets too hot, macOS has `kernel_task` take up CPU time, so busy apps get less of it. Less work means less heat. Apple describes this in its support article "If your Mac's kernel_task process is using a large percentage of CPU".

So a high `kernel_task` number on a hot Mac is the effect, not the cause. It's macOS slowing things down on purpose to cool the chip. The question to ask is what's making the heat.

## Finding the real cause

- **A busy app.** Sort Activity Monitor by **% CPU** and look at what's just below `kernel_task`.
- **Charging.** Some owners of 2019 MacBook Pros report `kernel_task` climbing while charging from the right-hand ports, and settling when they charge from the left. It's free to try.
- **An external display** on a MacBook Pro with a separate graphics chip.
- **Blocked vents, a warm room, dust or dried thermal paste.**

[Why your Intel Mac runs hot]({{ '/help/intel-mac-running-hot/' | relative_url }}) covers each of these.

## When it's not heat

`kernel_task` also counts other work macOS does for you, such as handling disks, the network and accessories. If it's high while the Mac is cool, heat isn't the reason. Try unplugging USB devices, hubs and docks one at a time, and pausing big file copies or syncs.

To check whether heat is involved, run `pmset -g therm` in Terminal. A `CPU_Speed_Limit` below 100 means macOS is limiting the CPU because of temperature.

<div class="fits" markdown="1">
## Where {{ site.name }} fits

When heat is the cause, running the fans harder can keep the Mac below the point where macOS steps in, so `kernel_task` takes less. Performance and Full Speed do this, and they're louder. If `kernel_task` is busy for a reason other than heat, a fan curve changes nothing.
</div>
