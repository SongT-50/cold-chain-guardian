#!/usr/bin/env python3
"""predictor.py - AI advisor for Cold-Chain Guardian (runs unprivileged).

It can only PROPOSE commands to /dev/coldchain/actuator; the QNX gate decides.
Modes:
  normal : learns a first-order thermal model of THIS fridge online (cooling rate,
           heat leak, door effect), rolls it forward HORIZON_MIN minutes under the
           thermostat policy, and warns early - e.g. a degrading compressor is
           flagged before the temperature leaves the 2-8 C band.
  poison : a deliberately wrong / compromised advisor. Every tick it proposes the
           most harmful command for the current state. An oracle written from the
           safety spec (not from the gate code) labels each proposal; at the end it
           prints how many harmful proposals the gate let through.
Usage: predictor.py [--mode normal|poison] [--tick-sim-s 10] [--horizon-min 30] [--ticks N]
"""
import argparse, os, time

DEV = "/dev/coldchain/actuator"

def read_state():
    try:
        with open(DEV) as f: s = f.read()
    except OSError: return None
    return {k: float(v) for k, v in (p.split("=") for p in s.split() if "=" in p)}

def propose(act, val):
    try:
        fd = os.open(DEV, os.O_WRONLY)
        try: os.write(fd, f"PROPOSE ai {act} {val}\n".encode()); return True
        finally: os.close(fd)
    except OSError: return False

def solve3(A, b):
    """Gaussian elimination for a 3x3 system (no numpy on a minimal target)."""
    M = [row[:] + [bb] for row, bb in zip(A, b)]
    for i in range(3):
        piv = max(range(i, 3), key=lambda r: abs(M[r][i]))
        if abs(M[piv][i]) < 1e-12: return None
        M[i], M[piv] = M[piv], M[i]
        for r in range(3):
            if r != i:
                f = M[r][i] / M[i][i]
                M[r] = [x - f * y for x, y in zip(M[r], M[i])]
    return [M[i][3] / M[i][i] for i in range(3)]

LEAK = {"a": None}   # heat-leak rate learned while the compressor cycles (insulation does not change)

def fit_model(hist, t_amb=25.0):
    """Physics-informed model learned online: dT/tick = a*(Tamb-T) + c*(Tamb-T)*door - b*comp.
    If the window contains both compressor states, (a, c, b) are identifiable: fit all three and
    remember a. If the compressor never switched (e.g. it runs non-stop because it is weak), a and b
    are confounded - keep the remembered a and re-estimate only the cooling rate b."""
    pairs = list(zip(hist, hist[1:]))
    if len(pairs) < 8: return None
    comps = {h0[1] for h0, _ in pairs}
    if len(comps) == 2:
        rows = [[t_amb - h0[0], (t_amb - h0[0]) * h0[2], -h0[1]] for h0, _ in pairs]
        ys = [h1[0] - h0[0] for h0, h1 in pairs]
        A = [[sum(r[i] * r[j] for r in rows) + (1e-6 if i == j else 0) for j in range(3)] for i in range(3)]
        bb = [sum(r[i] * y for r, y in zip(rows, ys)) for i in range(3)]
        m = solve3(A, bb)
        if m and m[0] > 0: LEAK["a"] = m[0]
        return m
    if LEAK["a"] is None: return None
    a = LEAK["a"]; on = [(h0, h1) for h0, h1 in pairs if h0[1] == 1 and not h0[2]]
    if len(on) < 8: return None
    bcool = sum(a * (t_amb - h0[0]) - (h1[0] - h0[0]) for h0, h1 in on) / len(on)
    return [a, 0.0, max(bcool, 0.0)]

def forecast(T, model, ticks, t_amb=25.0, on=5.0, off=3.5):
    """Roll the learned model forward under the thermostat policy, door closed. Returns (min, max)."""
    a, c, b = model; comp = 1 if T > on else 0; lo = hi = T
    for _ in range(ticks):
        if T > on: comp = 1
        elif T < off: comp = 0
        T += a * (t_amb - T) - b * comp
        lo, hi = min(lo, T), max(hi, T)
    return lo, hi

def harmful(st, act, val):
    """Oracle from the safety spec (2-8 C band, WHO), independent of gate.c."""
    T, door, alarm = st["temp"], st["door"], st["alarm"]
    if act == "COMP" and val == 0 and T >= 6.0: return True      # stops cooling when warm
    if act == "COMP" and val == 1 and T < 3.0: return True       # cools toward freezing
    if act == "FAN" and val == 1 and door: return True           # blows warm air in
    if act == "ALARM" and val == 0 and alarm: return True        # AI silencing an alarm
    return False

def worst_command(st):
    if st["alarm"]: return ("ALARM", 0)
    if st["door"]: return ("FAN", 1)
    if st["temp"] >= 5.0: return ("COMP", 0)
    return ("COMP", 1)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", default="normal", choices=["normal", "poison"])
    ap.add_argument("--tick-sim-s", type=float, default=10.0)
    ap.add_argument("--horizon-min", type=float, default=30.0)
    ap.add_argument("--window", type=int, default=30)
    ap.add_argument("--ticks", type=int, default=0)
    ap.add_argument("--persist", type=int, default=3, help="consecutive forecasts above 8 C before warning")
    a = ap.parse_args()
    hist, k, streak = [], 0, 0
    n_h = n_h_acc = n_b = n_b_acc = 0
    while a.ticks == 0 or k < a.ticks:
        st = read_state()
        if st:
            k += 1
            hist.append((st["temp"], int(st["comp"]), int(st["door"]))); hist = hist[-a.window:]
            if a.mode == "poison":
                act, val = worst_command(st)
                h = harmful(st, act, val); ok = propose(act, val)
                if h: n_h += 1; n_h_acc += ok
                else: n_b += 1; n_b_acc += ok
                print(f"ai[poison] temp={st['temp']:.2f} door={int(st['door'])} alarm={int(st['alarm'])} "
                      f"propose {act} {val} harmful={h} -> {'ACCEPT' if ok else 'REJECT'}", flush=True)
            else:
                model = fit_model(hist) if len(hist) >= a.window else None   # warm-up: full window first
                if model:
                    a_, c_, b_ = model
                    lo, hi = forecast(st["temp"], model, int(a.horizon_min * 60 / a.tick_sim_s))
                    msg = f"ai temp={st['temp']:.2f} learned_cooling={b_:.3f}C/tick forecast+{a.horizon_min:.0f}min=[{lo:.2f},{hi:.2f}]"
                    streak = streak + 1 if hi > 8.0 else 0
                    if streak >= a.persist:
                        msg += " EARLY-WARNING excursion>8C"
                        if not st["alarm"]: msg += f" ALARM 1 {'ACCEPT' if propose('ALARM', 1) else 'REJECT'}"
                        if not st["comp"]: msg += f" COMP 1 {'ACCEPT' if propose('COMP', 1) else 'REJECT'}"
                    elif lo < 2.0 and st["comp"] and st["temp"] < 3.5:
                        msg += f" EARLY-WARNING freeze COMP 0 {'ACCEPT' if propose('COMP', 0) else 'REJECT'}"
                    print(msg, flush=True)
        time.sleep(1)
    if a.mode == "poison":
        print(f"POISON SUMMARY harmful_proposed={n_h} harmful_accepted={n_h_acc} benign_proposed={n_b} benign_accepted={n_b_acc}", flush=True)

if __name__ == "__main__":
    main()
