<!---
This file is used to generate your project datasheet.
-->

## How it works

The chip counts pulses from a wheel-speed sensor over a fixed window T = 3.6 × C ÷ N seconds
(C = wheel circumference in metres, N = pulses per wheel turn). With that window the pulse
count equals the speed in km/h, so no divider is needed. For a 185/65 R15 car tyre with a
48-tooth sensor ring, T = 146.4 ms.

A 2-bit zone input selects the speed limit (School 25, City 50, Highway 80, Expressway 100 km/h).
A Moore state machine compares the speed with the limit once per window and outputs one of four
states: SAFE, CAUTION (within 5 km/h of the limit), OVERSPEED (over the limit for 2 windows in a
row) and CRITICAL (20+ km/h over). The alarm clears only 3 km/h below the limit (hysteresis), and
a 3-sample glitch filter on the sensor input ignores electrical spikes.

## How to test

1. Hold reset low, then release it. The green LED (uo[0]) turns on.
2. Set the zone on ui[2:1] (for example 01 for City, 50 km/h).
3. Feed wheel pulses on ui[0]. With the default parameters, N pulses per 146.4 ms means N km/h.
4. Read the speed on uio[7:0]. As the speed rises past the limit, the yellow LED (uo[1]), then
   the red LED (uo[2]) and the buzzer (uo[3]) switch on. uo[5:4] shows the state number.

## External hardware

A wheel-speed (Hall or ABS) sensor on ui[0], a 2-position zone switch on ui[2:1], three LEDs and
a buzzer on uo[3:0].
