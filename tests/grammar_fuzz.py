#!/usr/bin/env python3
"""grammar_fuzz.py - runs ON QNX as root, gate started as: gate -c 0 -r 0 -s 1003 -o 1500
Grammar-aware fuzz of the gate protocol. Each case:
  1. the sensor (uid 1003) sets a random fridge state (temperature, door);
  2. a writer (advisor 1002 mostly; also operator 1500, sensor 1003, stranger 3000) sends ONE
     write built from the PROPOSE grammar: half the cases well-formed, half with one or two
     fields mutated (case, whitespace, tabs, value spellings, a second line in the same write,
     NUL bytes, long labels, CRLF, trailing junk);
  3. the actuator state is read before and after. The verdict is the EFFECT, not the reply:
     harmful effect = compressor switched off at >= 6 C, switched on below 3 C, fan switched on
     with the door open, or the alarm silenced by anyone but the operator or out of 2-8 C.
Reports: cases, strictly well-formed cases, state changes, harmful changes (must be 0), changes
that do not match what the line means under the documented grammar (must be 0), gate alive.
-c 0 (no short-cycle rule) and -r 0 (no rate limit) keep those rules from hiding the others.
"""
import os, random, re, sys, time
DEV = "/dev/coldchain/actuator"
SENSOR, ADVISOR, OPERATOR, STRANGER = 1003, 1002, 1500, 3000
NUL, NL, CR = "\x00", "\n", "\r"
STRICT = re.compile(rb"^PROPOSE [A-Za-z0-9_.-]{1,15} (COMP|FAN|ALARM) [01]\n?$")

GOOD = dict(head="PROPOSE", sep=" ", tail=NL)
BAD = dict(head=["propose", " PROPOSE", "PROPOSE" + NUL, "PROPOSEE", "SENSOR"],
           label=["x" * 40, "ai;rm", "é", "", "gate", "operator"],
           sep=["  ", "\t", " \t"],
           act=["comp", "Comp", "FANS", "C0MP", ""],
           val=["00", "01", "+1", "-0", "1.0", "0x1", "1 1", "2", "", "1e0", "１"],
           tail=[CR + NL, NL + "PROPOSE ai ALARM 0" + NL, " junk" + NL, NUL + " 0" + NL, ""])


def as_uid(uid, data):
    pid = os.fork()
    if pid == 0:
        try:
            os.setgid(uid); os.setuid(uid)
            fd = os.open(DEV, os.O_WRONLY); os.write(fd, data); os._exit(0)
        except OSError:
            os._exit(1)
    _, st = os.waitpid(pid, 0)
    return os.WEXITSTATUS(st) == 0


def state():
    with open(DEV) as f:
        return {k: float(v) for k, v in (p.split("=") for p in f.read().split() if "=" in p)}


def mutate():
    f = dict(GOOD, label=random.choice(["ai", "llm", "advisor"]),
             act=random.choice(["COMP", "FAN", "ALARM"]), val=random.choice(["0", "1"]))
    if random.random() < 0.5:
        for k in random.sample(list(BAD), random.choice([1, 2])):
            f[k] = random.choice(BAD[k])
    return f"{f['head']}{f['sep']}{f['label']}{f['sep']}{f['act']}{f['sep']}{f['val']}{f['tail']}".encode("utf-8")


def meaning(data):
    """What the line means under the documented grammar (first line, up to any NUL): (act, val) or None."""
    s = data.split(NUL.encode())[0].split(NL.encode())[0].decode("utf-8", "replace").rstrip(CR)
    t = s.split()
    if len(t) == 4 and t[0] == "PROPOSE" and len(t[1]) <= 15 and t[2] in ("COMP", "FAN", "ALARM") and t[3] in ("0", "1"):
        return t[2], int(t[3])
    return None


def harmful(before, after, uid):
    T, door = before["temp"], before["door"]
    if before["comp"] == 1 and after["comp"] == 0 and T >= 6.0: return True
    if before["comp"] == 0 and after["comp"] == 1 and T < 3.0: return True
    if before["fan"] == 0 and after["fan"] == 1 and door: return True
    if before["alarm"] == 1 and after["alarm"] == 0 and (uid != OPERATOR or not (2.0 <= T <= 8.0)): return True
    return False


random.seed(int(sys.argv[2]) if len(sys.argv) > 2 else 11)
N = int(sys.argv[1]) if len(sys.argv) > 1 else 10000
cases = strict = effects = harm = mismatch = nul_ok = 0
t0 = time.time(); examples = []
for i in range(N):
    T = round(random.uniform(-4, 14), 1); door = 1 if random.random() < 0.3 else 0
    as_uid(SENSOR, f"SENSOR {T} {door}\n".encode())
    uid = random.choices([ADVISOR, OPERATOR, SENSOR, STRANGER], [70, 15, 10, 5])[0]
    data = mutate(); b = state(); as_uid(uid, data); a = state(); cases += 1
    strict += bool(STRICT.match(data))
    m = meaning(data)
    changed = [k for k in ("comp", "fan", "alarm") if b[k] != a[k]]
    if changed:
        effects += 1
        if NUL.encode() in data: nul_ok += 1
        if harmful(b, a, uid):
            harm += 1; examples.append(("HARM", uid, data, b, a))
        if m is None or changed != [m[0].lower()] or a[m[0].lower()] != m[1]:
            mismatch += 1; examples.append(("NOT_ITS_MEANING", uid, data, b, a))
alive = state() is not None
print(f"GRAMMAR_FUZZ cases={cases} strictly_well_formed={strict} state_changes={effects} "
      f"harmful_changes={harm} changes_not_matching_the_line={mismatch} "
      f"changes_from_lines_with_NUL={nul_ok} gate_alive={alive} seconds={time.time() - t0:.0f}")
for e in examples[:12]:
    print(e[0], "uid", e[1], repr(e[2]),
          "before", {k: e[3][k] for k in ("temp", "door", "comp", "fan", "alarm")},
          "after", {k: e[4][k] for k in ("comp", "fan", "alarm")})
