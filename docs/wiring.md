# Wiring (Raspberry Pi 5, ELECFREAKS 3-pin modules)

> **Safety rule:** everything here runs on the Raspberry Pi's own 3.3 V / 5 V supply.
> The relay switches only the kit's LED / buzzer / motor. It is **never** connected to mains (220 V)
> or to any part of a real refrigerator. The household fridge is only *measured* (micro:bit on a shelf).

Each module has three pins: **S** (signal), **V** (power), **G** (ground). Use the kit's female-female jumper wires.

```
 Raspberry Pi 5 header (USB/Ethernet ports facing down, pin 1 = top-left, odd pins on the left)

   3V3  (1) ●  ● (2)  5V      ← motor V
        (3) ●  ● (4)  5V
        (5) ●  ● (6)  GND     ← LED G
        (7) ●  ● (8)
   GND  (9) ●  ● (10)         ← motor G
 BCM17 (11) ●  ● (12)         ← LED S        (compressor)
 BCM27 (13) ●  ● (14) GND     ← motor S (fan) / buzzer G
 BCM22 (15) ●  ● (16)         ← buzzer S     (alarm)
   3V3 (17) ●  ● (18)         ← LED V and buzzer V (use pin 1 and pin 17)
```

| Module | S (signal) | V (power) | G (ground) | Meaning |
|---|---|---|---|---|
| Blue LED | pin 11 (BCM17) | pin 1 (3.3 V) | pin 6 | compressor |
| 130 motor | pin 13 (BCM27) | pin 2 (5 V) | pin 9 | fan |
| Buzzer | pin 15 (BCM22) | pin 17 (3.3 V) | pin 14 | alarm |
| Relay module (optional, compressor stand-in) | IN = pin 11 (BCM17, shared with the LED) | VCC = pin 4 (5 V) | GND = pin 20 | clicks with the compressor command; its contacts switch only the 5 V motor line |

micro:bit → any Raspberry Pi USB port with the 2 m data cable (QNX: `/dev/serusb1`).
Power off the Pi before plugging jumper wires. Never connect anything to mains-powered fridge parts.
