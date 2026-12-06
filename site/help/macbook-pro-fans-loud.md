---
title: Why your MacBook Pro's fans are loud
order: 4
summary: Fans loud at idle, fans stuck at full speed, fans that surge up and down, and noises that mean a fan needs repair.
description: >-
  Why MacBook Pro fans get loud: heat at idle, fans stuck at full speed, fans surging up and down,
  and grinding or rattling noises. What to check, and what a fan curve can and can't change.
---

Fans are loud because the Mac is getting rid of heat. So the first question is always the same: what's making the heat? [Why your Intel Mac runs hot]({{ '/help/intel-mac-running-hot/' | relative_url }}) walks through the usual causes. Below are the fan problems that need something else.

## Loud while doing nothing

If the fans run while the Mac looks idle, something is still working.

- Sort Activity Monitor's **CPU** tab by **% CPU**. Spotlight and Photos often run after an update.
- Unplug an external display for a while. On MacBook Pros with a separate graphics chip, it can keep that chip drawing power at idle.
- Try charging from a different side. Some 2019 MacBook Pro owners report the left side runs cooler.

## Stuck at full speed

If the fans roar even when the Mac is cool, and nothing is using the CPU:

- If you've used another fan app, open it and set it back to automatic, or quit it. Two apps that set fan speeds will fight.
- Reset the SMC, the chip that runs the fans. Apple's article "How to reset the SMC of your Mac" gives the steps for each Intel model.
- If neither helps, a temperature sensor may have failed. The Mac then runs the fans at full speed to be safe. That needs a repair.

## Surging up and down

Fans that rise and fall every few seconds under a light, uneven load are reacting to short temperature spikes. The noise isn't loud so much as it is noticeable. This one is about how the fans respond, not how much heat there is.

## Grinding, rattling or whining

A noise that sounds rough, clicks or rattles, rather than a smooth rush of air, usually means a worn fan bearing or debris in the fan. Software can't fix it. A repair shop can clean or replace the fan.

<div class="fits" markdown="1">
## Where {{ site.name }} fits

{{ site.name }}'s **Quiet** curve keeps the fans at their minimum until 62 °C and ramps slowly after that, so brief load spikes go unheard. **Balanced** smooths out temperature changes so the fans don't surge up and down. The trade is that the Mac runs warmer. Under a long, heavy load the fans will still speed up: above 90 °C every curve ramps toward full speed. A fan curve doesn't help with fans stuck at full speed by a fault, or with a fan that sounds damaged.
</div>
