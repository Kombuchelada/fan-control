---
title: Why your Intel Mac runs hot
order: 1
summary: What's normal, the usual causes of extra heat, and how to check temperatures without installing anything.
description: >-
  Why Intel MacBooks and iMacs run hot, which temperatures are normal, the usual causes of extra
  heat, and how to check them yourself without installing anything.
---

## Hot is often normal

Intel's laptop chips are designed to run hot when they're busy. Under a heavy load, a CPU at 90 to 100 °C is working as intended. The chip and macOS slow it down before it gets hot enough to damage itself.

So a MacBook Pro that's hot to the touch while exporting a video is usually fine. One that's hot while you're only reading email has a cause worth finding.

## Common causes of extra heat

**Something is using the CPU.** Open Activity Monitor (in Applications → Utilities), choose the **CPU** tab and sort by **% CPU**. Look for anything near the top that you didn't expect. Common ones:

- `mds`, `mds_stores` and `mdworker`: Spotlight indexing, often for hours after a macOS update or a big file copy.
- `photoanalysisd`: Photos analysing your library.
- `backupd`: Time Machine.
- A web browser, or one of its helper processes: often a single tab running video or heavy ads.

Indexing and photo analysis finish on their own. Leaving the Mac awake and plugged in for a few hours lets them get done. An app stuck using 100% of a core is a bug: quit it.

**An external display.** MacBook Pros with a separate graphics chip use it whenever an external display is connected. On some models and displays, that chip draws a lot of power even when the Mac is idle. Activity Monitor doesn't show this as CPU use, but the fans have to remove the heat. Try a while with the display unplugged and see if the fans settle.

**Charging.** Charging the battery makes heat. Some owners of 2019 MacBook Pros report that charging from a port on the left side runs cooler than charging from the right. It costs nothing to try.

**Blocked vents.** A bed, a sofa cushion or a lap blanket blocks the vents. Use the Mac on a hard, flat surface. A stand that lifts the back helps a little.

**A warm room.** The fans can only cool the chip toward the temperature of the air around it. Direct sun or a hot room leaves less headroom.

**Dust and old thermal paste.** After a few years, dust collects in the fans and the heatsink fins, and the thermal paste between the chip and the heatsink dries out. Either one means the same fan speed moves less heat. Signs are fans that are loud at light loads, and a Mac that runs much hotter than it did when it was new. Fixing it means opening the Mac. An Apple Authorized Service Provider or a repair shop can clean it and replace the paste.

## Check the temperature yourself

macOS doesn't show the CPU temperature, but its built-in `powermetrics` tool can. In Terminal:

```sh
sudo powermetrics --samplers smc -i 2000 -n 1
```

On an Intel Mac it prints the CPU die temperature and the fan speed. To see whether macOS has started limiting the CPU because of heat:

```sh
pmset -g therm
```

If it says no thermal warning has been recorded, macOS hasn't stepped in. A `CPU_Speed_Limit` below 100 means it has. See [why a hot Mac slows down]({{ '/help/intel-mac-slow-thermal-throttling/' | relative_url }}).

<div class="fits" markdown="1">
## Where {{ site.name }} fits

A fan curve doesn't make the Mac produce less heat. It changes how hard the fans work to remove it. The Performance and Full Speed curves keep the chip cooler, and you'll hear them. They can't make up for a process using the CPU, a blocked vent, clogged fins or dried paste. Fix those first. [What a fan curve can and can't fix]({{ '/help/what-a-fan-curve-can-fix/' | relative_url }}) goes into the details.
</div>
