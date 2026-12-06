# Measuring the fans' true top speed

Shipped in [#6](https://github.com/Kombuchelada/fan-control/pull/6), released in 1.1.

## Question

Each fan lists a maximum speed in the SMC. Is that the fan's limit, or only where macOS stops?

## Measurement

`fanctl top-speed` answers it. It steps every fan up from its listed maximum until the speed stops rising, then returns the fans to automatic control. On a 16-inch MacBook Pro (2019), with listed maximums of 5,297 rpm (left) and 4,905 rpm (right):

```text
target   left fan            right fan
1.00     5229 rpm  62% drive    4850 rpm  56% drive
1.25     6567 rpm  82% drive    6064 rpm  74% drive
1.50     7796 rpm 100% drive    7355 rpm  92% drive
1.60     7796 rpm 100% drive    7846 rpm  99% drive
1.70     7797 rpm 100% drive    7900 rpm 100% drive
```

The target is a multiple of the listed maximum. The SMC accepts targets past the listed maximum, and the fans follow them until the motor is at full drive.

## Decisions

- **Top speeds of 7,600 and 7,040 rpm, not the measured 7,797 and 7,900.** 7,600 is a little under where the left fan stops gaining, so both fans can hold their targets. The two values are the same 8% apart as the listed maximums.
- **Only on measured models.** `TopSpeeds.swift` holds the measured values by model identifier. Every other Mac keeps its listed maximum as its top speed.
- **A two-part speed scale.** A curve's speed runs from the fan's minimum (0) through its listed maximum (0.6) to its top speed (1). Below 0.6, the retuned curves ask for the same speed as before or slightly more. Ramp rates are scaled by 0.6, so fans change speed as fast as before.

Before and after, Full Speed on the 16-inch:

```text
before  Left Fan  5303 rpm  forced target 5297  61% drive
        Right Fan 4909 rpm  forced target 4905  55% drive
after   Left Fan  7643 rpm  forced target 7600  95% drive
        Right Fan 7064 rpm  forced target 7040  86% drive
```

## Tests

`FanSpeedTests` covers the speed-to-rpm mapping: 0.6 is the listed maximum on every fan, 1 is the top speed, and a fan with no known headroom is never asked for more than its listed maximum. A mistake in the two-part mapping would put wrong targets on every curve, or push an unmeasured Mac's fans past their listed maximum. The integration checks only look at Full Speed on one Mac, so they would miss it.

## Known costs and gaps

- On the 16-inch, Full Speed and the hot end of every curve run about 44% faster than macOS ever does: louder, and possibly more wear.
- The table is keyed by model but measured on one machine.
- Not measured: temperatures or noise under load on the new curves, and how the fans take sustained running at these speeds.
