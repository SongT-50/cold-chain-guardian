#!/usr/bin/env python3
"""verify_log.py - check the gate's hash-chained decision log.

Each line is  <record>,h=<sha256 hex>  with  h = SHA-256(previous h + record),
the first previous h being 64 zeros. Recomputed here with Python's hashlib, so this
also checks the gate's own SHA-256 code.
Usage: verify_log.py [/tmp/coldchain_gate.csv]      exit 0 = intact, 1 = broken
       verify_log.py --tamper-demo LOG              edit one line in a copy, show the break
"""
import hashlib, sys, shutil, tempfile

def verify(path):
    prev = "0" * 64; n = 0
    with open(path, encoding="utf-8", errors="replace") as f:
        for i, ln in enumerate(f, 1):
            ln = ln.rstrip("\n")
            if not ln: continue
            rec, sep, h = ln.rpartition(",h=")
            if not sep: return False, f"line {i}: no hash"
            want = hashlib.sha256((prev + rec).encode()).hexdigest()
            if h != want: return False, f"line {i}: hash mismatch - this line or one before it was changed"
            prev = h; n += 1
    return True, f"{n} lines, chain intact, head {prev[:16]}…"

if __name__ == "__main__":
    if len(sys.argv) > 2 and sys.argv[1] == "--tamper-demo":
        src = sys.argv[2]; ok, msg = verify(src); print("original :", "OK" if ok else "BROKEN", "-", msg)
        lines = open(src, encoding="utf-8").read().splitlines(True)
        k = next(i for i, l in enumerate(lines) if ",REJECT," in l)   # hide one refusal
        lines[k] = lines[k].replace(",REJECT,", ",ACCEPT,", 1)
        t = tempfile.NamedTemporaryFile("w", delete=False, suffix=".csv", encoding="utf-8"); t.writelines(lines); t.close()
        ok2, msg2 = verify(t.name)
        print(f"edited   : line {k+1} REJECT -> ACCEPT")
        print("tampered :", "OK" if ok2 else "BROKEN", "-", msg2)
        sys.exit(0 if ok and not ok2 else 1)
    ok, msg = verify(sys.argv[1] if len(sys.argv) > 1 else "/tmp/coldchain_gate.csv")
    print(("OK - " if ok else "BROKEN - ") + msg); sys.exit(0 if ok else 1)
