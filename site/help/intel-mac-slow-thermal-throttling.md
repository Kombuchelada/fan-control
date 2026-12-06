---
title: Why a hot Intel Mac slows down (thermal throttling)
order: 2
summary: How heat and power limits slow an Intel Mac, how to tell if that's happening, and the slowdowns that have nothing to do with heat.
description: >-
  How thermal throttling and power limits slow down an Intel Mac, how to check whether it's
  happening with pmset and powermetrics, and the common slowdowns that aren't caused by heat.
---

## What throttling is

An Intel CPU runs faster than its base speed when it can. This is Turbo Boost. How long it can keep that up depends on two limits:

- **Power.** The chip can draw extra power for a short burst, then drops to a lower level it can sustain. That's why a long export starts fast and settles slower. It happens even when the cooling is fine.
- **Temperature.** When the chip nears its limit, around 100 °C, it lowers its own speed to stay below it. macOS can also limit the CPU when the Mac as a whole is too hot. One way it does that shows up as [`kernel_task` using a lot of CPU]({{ '/help/kernel-task-high-cpu/' | relative_url }}).

Both are protections, not faults. A thin laptop with a fast Intel chip will throttle under a long, heavy load. Better cooling means it throttles later and less.

## How to tell if it's happening

Check whether macOS has limited the CPU. In Terminal:

```sh
pmset -g therm
```

If it says no thermal warning has been recorded, macOS hasn't stepped in. A `CPU_Speed_Limit` below 100 is the percentage of full speed macOS is allowing. To watch it change while you work, run `pmset -g thermlog`.

The chip's own throttling doesn't always show there. To see the CPU's actual speed, run:

```sh
sudo powermetrics --samplers cpu_power -i 2000 -n 3
```

On an Intel Mac it reports the average CPU frequency as a fraction of its nominal speed. Under a sustained load, a number that drops well below 1 while the temperature sits near 100 °C means the chip is holding itself back to stay cool.

## Slowdowns that aren't heat

Many slow Macs aren't hot at all. If yours is slow while it's cool and quiet, faster fans won't change anything. Look at these instead:

- **Memory.** In Activity Monitor, choose **Memory** and look at **Memory Pressure** and **Swap Used** at the bottom. High pressure and several gigabytes of swap mean you're short of memory. Quit apps or browser tabs you're not using.
- **A nearly full disk.** macOS needs free space for swap and updates. Keep at least 10–15% free.
- **Background work.** Spotlight, Photos and Time Machine slow things down for a while after an update or a big import. See [why your Intel Mac runs hot]({{ '/help/intel-mac-running-hot/' | relative_url }}).
- **Age.** Newer versions of macOS and apps ask more of older hardware. No setting fixes that.

## What helps with throttling

- Reduce the load: close what you don't need while doing heavy work.
- Give it air: a hard surface, and a stand if you can.
- Clean the dust and replace the thermal paste on an older Mac. This is often the biggest single improvement on a Mac that's several years old.
- On a MacBook, **Low Power Mode** (System Settings → Battery) trades speed for much less heat and noise, on purpose.
- Run the fans harder, so the chip stays further from its limit.

<div class="fits" markdown="1">
## Where {{ site.name }} fits

A curve that ramps earlier and harder, such as Performance or Full Speed, keeps the chip cooler under a sustained load. That can let it hold its boost speed for longer. How much depends on the Mac, the room and the work. It can't raise the chip's power limits, which apply however cool it is. It also can't help a Mac that's slow for any of the reasons above that aren't heat.
</div>
