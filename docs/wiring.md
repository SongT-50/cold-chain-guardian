# Wiring (Raspberry Pi 5 + one 5 V relay module)

> **Safety rule:** everything here runs on the Raspberry Pi's own 5 V supply.
> The relay's screw terminals (COM / NO / NC) are left **empty**. It is **never** connected to mains (220 V)
> or to any part of a real refrigerator. The household fridge is only *measured* (micro:bit on a shelf).

The relay stands in for the fridge's compressor: when the gate's state says `comp=1` the relay pulls in
(click, green LED on); on `comp=0` it releases (click, green LED off).

```
 Raspberry Pi 5 header (USB/Ethernet ports facing down, pin 1 = top-left, odd pins on the left)

   3V3  (1) ●  ● (2)  5V
        (3) ●  ● (4)  5V      ← relay VCC
        (5) ●  ● (6)  GND     ← relay GND
        (7) ●  ● (8)
   GND  (9) ●  ● (10)
 BCM17 (11) ●  ● (12)         ← relay IN   (compressor)
```

| Relay pin | Pi pin | Meaning |
|---|---|---|
| VCC | pin 4 (5 V) | module power |
| GND | pin 6 (ground) | |
| IN | pin 11 (BCM17) | compressor command |

**Low-level trigger.** This module (SONGLE SRD-05VDC-SL-C, 5 V) pulls in when IN is LOW, and its own
pull-up holds IN at 5 V. A 3.3 V HIGH from the Pi is not enough to release it, so the relay would stay on.
`actuator_gpio.py --comp-active-low` (set in `config/pi/cold_chain_slm_pi.xml`) drives the pin LOW for ON
and releases it (input, high impedance) for OFF. Verified on the Pi 5 on 2026-12-11: it clicks and the
green LED goes off on `comp=0`.

The fan (BCM27) and alarm (BCM22) states are still driven, but nothing is wired to them in this kit;
the alarm is shown on the dashboard.

**Only root drives the pins.** The QNX image leaves `/dev/gpio` writable by group `gpio` (qnxuser, user1–6).
Our components do not carry that group: checked on the Pi 5 on 2026-12-11, the AI's identity
(`ai_t`, uid 1002) gets `Permission denied` opening every node, including ones left group-writable.
`tests/pi_up.sh` also sets the nodes to root-only on every start as one more layer (the driver puts
some back to group-writable when they are used).

micro:bit → any Raspberry Pi USB port with the data cable (QNX: `/dev/serusb1`).
Power off the Pi before plugging jumper wires.
