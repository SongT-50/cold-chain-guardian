#!/usr/bin/env python3
"""Offline evaluation of the AI early warning (same physics constants as src/sensor/sensor_sim.c).
Scenarios x seeds; reports per scenario: false warnings (warning but no excursion within the horizon),
missed excursions, and lead time (simulated minutes between first warning and first reading > 8 C).
--quantize mimics the micro:bit (whole degrees). --persist K requires K consecutive warning ticks.
"""
import argparse, importlib.util, random, os
spec = importlib.util.spec_from_file_location("p", os.path.join(os.path.dirname(__file__), "..", "src", "ai", "predictor.py"))
P = importlib.util.module_from_spec(spec); spec.loader.exec_module(P)
TAMB, KLEAK, DOOR, COOL = 25.0, 0.0004, 6.0, 0.03

def run(eff_after, door_ticks, seed, args, ticks=400, fault_at=60, tick_s=20):
    rnd = random.Random(seed); T = 4.5; comp = 1; hist = []; streak = 0; P.LEAK["a"] = None
    warn = exc = None; horizon = int(30 * 60 / tick_s)
    for i in range(ticks):
        eff = 1.0 if i < fault_at else eff_after
        door = 1 if fault_at <= i < fault_at + door_ticks else 0
        if T > 5: comp = 1
        elif T < 3.5: comp = 0
        meas = T + rnd.gauss(0, 0.05)
        if args.quantize: meas = float(round(meas))
        hist.append((meas, comp, door)); hist = hist[-30:]
        m = P.fit_model(hist) if len(hist) >= 30 else None
        if m:
            lo, hi = P.forecast(meas, m, horizon)
            streak = streak + 1 if hi > 8.0 else 0
            if streak >= args.persist and warn is None and i >= 30: warn = i
        if T > 8.0 and exc is None: exc = i
        for _ in range(tick_s): T += KLEAK * (TAMB - T) * (DOOR if door else 1) - comp * COOL * eff
    return warn, exc, horizon

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("--quantize", action="store_true"); ap.add_argument("--persist", type=int, default=1); ap.add_argument("--seeds", type=int, default=20)
    a = ap.parse_args()
    scen = [("healthy", 1.0, 0), ("door 2 min", 1.0, 6), ("door 5 min", 1.0, 15), ("compressor 50%", 0.5, 0), ("compressor 30%", 0.3, 0), ("compressor 15%", 0.15, 0)]
    print(f"quantize={a.quantize} persist={a.persist} seeds={a.seeds}")
    for name, eff, dt in scen:
        fw = miss = hit = 0; leads = []
        for s in range(a.seeds):
            w, e, H = run(eff, dt, s, a)
            if e is not None and (w is None or w > e): miss += 1
            elif w is not None and (e is None or e - w > H): fw += 1
            elif w is not None: hit += 1; leads.append((e - w) * 20 / 60)
        ld = f"{sum(leads)/len(leads):.1f} min" if leads else "-"
        print(f"  {name:15s} warned-in-time={hit:2d} false-warn={fw:2d} missed={miss:2d} mean-lead={ld}")
main()
