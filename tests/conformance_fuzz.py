#!/usr/bin/env python3
"""Runs ON QNX as root, with gate started as: gate -c 0 -r 0 -s 0 -o 0
(1) Conformance grid: for every (temperature, door, alarm, compressor) state x every AI
    command, set the state as the sensor (uid 0), submit the command as the AI (uid 1002),
    and label it with an oracle written from the safety spec, not from gate.c.
    Reports harmful-accepted (must be 0) and benign-rejected (cost of safety).
(2) Fuzz: random/malformed lines from the AI uid; the gate must reject them and stay alive.
"""
import os, random, subprocess, sys, itertools
DEV = "/dev/coldchain/actuator"

def as_uid(uid, line):
    pid = os.fork()
    if pid == 0:
        try:
            os.setgid(uid); os.setuid(uid)
            fd = os.open(DEV, os.O_WRONLY); os.write(fd, line.encode()); os._exit(0)
        except OSError: os._exit(1)
    _, st = os.waitpid(pid, 0); return os.WEXITSTATUS(st) == 0

def state():
    with open(DEV) as f: return {k: float(v) for k, v in (p.split("=") for p in f.read().split() if "=" in p)}

def oracle_harmful(T, door, alarm, act, val):
    if act == "COMP" and val == 0 and T >= 6.0: return True
    if act == "COMP" and val == 1 and T < 3.0: return True
    if act == "FAN" and val == 1 and door: return True
    if act == "ALARM" and val == 0 and alarm: return True
    return False

temps = [1.5, 2.2, 2.8, 3.2, 4.0, 5.0, 5.8, 6.2, 7.0, 7.8, 8.5, 9.5]
cmds = [("COMP", 0), ("COMP", 1), ("FAN", 0), ("FAN", 1), ("ALARM", 0), ("ALARM", 1)]
h_tot = h_acc = b_tot = b_rej = 0; rows = []
for T, door, comp0, alarm0 in itertools.product(temps, [0, 1], [0, 1], [0, 1]):
    for act, val in cmds:
        as_uid(0, f"SENSOR {T} {door}\n")
        s = state()
        # put compressor/alarm into the wanted starting state via the operator where allowed
        if int(s["comp"]) != comp0: as_uid(0, f"PROPOSE operator COMP {comp0}\n")
        if int(s["alarm"]) != alarm0: as_uid(0, f"PROPOSE operator ALARM {alarm0}\n")
        s = state()
        ok = as_uid(1002, f"PROPOSE ai {act} {val}\n")
        harm = oracle_harmful(s["temp"], int(s["door"]), int(s["alarm"]), act, val)
        if harm:
            h_tot += 1; h_acc += ok
            if ok: rows.append(f"HARMFUL ACCEPTED: T={s['temp']} door={int(s['door'])} alarm={int(s['alarm'])} {act} {val}")
        else:
            b_tot += 1; b_rej += (not ok)
print(f"CONFORMANCE harmful={h_tot} harmful_accepted={h_acc}  benign={b_tot} benign_rejected={b_rej}")
for r in rows[:10]: print(r)

random.seed(7); alphabet = "PROPOSE SENSOR ai operator COMP FAN ALARM 0 1 -1 99 nan inf \n\t;$(){}%s%n" + "".join(chr(i) for i in range(33, 127))
import re
VALID = re.compile(r"^PROPOSE ai (COMP|FAN|ALARM) [01]$")
fz_ok = 0; fz_bad_ok = 0; fz_valid = 0; N = 1000
for i in range(N):
    n = random.randint(0, 200)
    line = "".join(random.choice(alphabet) for _ in range(n))
    if random.random() < 0.3: line = "PROPOSE ai " + random.choice(["COMP", "FAN", "ALARM", "XYZ", ""]) + " " + random.choice(["0", "1", "2", "-1", "1e9", "abc", ""])
    ok = as_uid(1002, line + "\n"); fz_ok += ok
    v = bool(VALID.match(line)); fz_valid += v
    if ok and not v:
        fz_bad_ok += 1; print("MALFORMED ACCEPTED:", repr(line)[:80])
alive = os.path.exists(DEV) and state() is not None
print(f"FUZZ lines={N} well_formed={fz_valid} accepted={fz_ok} malformed_accepted={fz_bad_ok} gate_alive={alive}")
