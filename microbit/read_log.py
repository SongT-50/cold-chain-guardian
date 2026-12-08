#!/usr/bin/env python3
"""Read the micro:bit flash log (MY_DATA.HTM on the MICROBIT drive), save it as CSV and summarise.
Usage: python microbit/read_log.py [path-to-MY_DATA.HTM]   (default: finds the MICROBIT drive)"""
import os, re, sys, csv, string, datetime, html

def find_drive():
    for d in string.ascii_uppercase:
        p = f"{d}:\MY_DATA.HTM"
        if os.path.exists(p): return p
    return None

src = sys.argv[1] if len(sys.argv) > 1 else find_drive()
if not src: sys.exit("MY_DATA.HTM not found - is the micro:bit plugged in?")
raw = open(src, "rb").read().decode("utf-8", errors="replace")
# The log is stored as CSV text inside the HTML file; find the header row.
m = re.search(r"(Time \(seconds\)|Time \([a-z]+\))?,?temp,light,door", raw)
if not m: sys.exit("no 'temp,light,door' header found in " + src)
body = raw[m.start():]
rows = []
for line in body.splitlines():
    line = html.unescape(line).strip()
    parts = line.split(",")
    if len(parts) >= 4 and re.match(r"^-?\d+(\.\d+)?$", parts[0]) and all(re.match(r"^-?\d+(\.\d+)?$", p) for p in parts[1:4]):
        rows.append([float(p) for p in parts[:4]])
    elif rows and not line: break
if not rows: sys.exit("header found but no data rows")
stamp = datetime.datetime.now().strftime("%Y%m%d_%H%M")
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "data", f"fridge_{stamp}.csv")
with open(out, "w", newline="") as f:
    w = csv.writer(f); w.writerow(["t_s", "temp_c", "light", "door"]); w.writerows(rows)
temps = [r[1] for r in rows]; lights = [r[2] for r in rows]
opens = [r for i, r in enumerate(rows) if r[3] == 1 and (i == 0 or rows[i-1][3] == 0)]
print(f"rows={len(rows)} span={rows[-1][0]-rows[0][0]:.0f}s  temp first={temps[0]} last={temps[-1]} min={min(temps)} max={max(temps)}")
print(f"light min={min(lights)} max={max(lights)}  door-open events={len(opens)} at t=" + ", ".join(f"{r[0]:.0f}s" for r in opens))
print("saved", out)
