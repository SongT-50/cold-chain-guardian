#!/usr/bin/env python3
"""actuator_gpio.py - mirrors the GATE's actuator state onto Raspberry Pi pins (QNX rpi_gpio).

The gate (/dev/coldchain/actuator) is the only place where actuator state is decided.
This process only reads that state and drives the pins; it accepts no commands.
Runs as root under SLM; /dev/gpio must not be writable by the AI/control uids
(checked at start - see check_gpio_permissions).

Pins (BCM numbering; see docs/wiring.md):
  compressor  -> 5 V relay module   BCM17 (board pin 11)
  fan         -> BCM27 (board pin 13), not wired in the kit
  alarm       -> BCM22 (board pin 15), not wired in the kit (shown on the dashboard)
If the gate cannot be read for 3 s, the pins go to the SAFE state: compressor ON, fan OFF, alarm ON.

--comp-active-low: for a 5 V low-level-trigger relay module on the compressor pin (IN pulled up
to 5 V on the module, so a 3.3 V HIGH never releases it). ON = drive LOW, OFF = release the pin
(input, high impedance) so the module's pull-up switches the relay off.
"""
import os, stat, sys, time
import rpi_gpio as GPIO

DEV = "/dev/coldchain/actuator"
PINS = {"comp": 17, "fan": 27, "alarm": 22}
SAFE = {"comp": 1, "fan": 0, "alarm": 1}

def read_state():
    try:
        with open(DEV) as f:
            return {k: int(float(v)) for k, v in (p.split("=") for p in f.read().split() if "=" in p) if k in PINS}
    except OSError:
        return None

def check_gpio_permissions():
    """Report if non-root users could drive the pins directly (that would bypass the gate)."""
    for root, _, files in os.walk("/dev/gpio"):
        for n in files + ["."]:
            p = os.path.join(root, n)
            try: m = os.stat(p).st_mode
            except OSError: continue
            if m & (stat.S_IWOTH | stat.S_IWGRP):
                print(f"WARNING: {p} is writable by non-root users - restrict it (chmod 600) or the AI could bypass the gate", flush=True)

COMP_ACTIVE_LOW = "--comp-active-low" in sys.argv[1:]

def drive(k, p, on):
    if k == "comp" and COMP_ACTIVE_LOW:
        if on:
            GPIO.setup(p, GPIO.OUT); GPIO.output(p, GPIO.LOW)
        else:
            GPIO.setup(p, GPIO.IN)   # high impedance: the module's pull-up releases the relay
    else:
        GPIO.output(p, GPIO.HIGH if on else GPIO.LOW)

def main():
    check_gpio_permissions()
    GPIO.setmode(GPIO.BCM)
    for p in PINS.values(): GPIO.setup(p, GPIO.OUT)
    last, last_ok = None, time.time()
    while True:
        st = read_state()
        if st and len(st) == 3: last_ok = time.time()
        elif time.time() - last_ok > 3: st = SAFE
        else: st = last or SAFE
        if st != last:
            for k, p in PINS.items(): drive(k, p, st[k])
            print(f"pins comp={st['comp']} fan={st['fan']} alarm={st['alarm']}", flush=True)
            last = dict(st)
        time.sleep(0.1)

if __name__ == "__main__":
    try: main()
    finally: GPIO.cleanup()
