#!/bin/sh
# Runs ON QNX as root.
B=/tmp/ccg; cd $B
slay -f gate sensor_sim control 2>/dev/null; rm -f /tmp/coldchain_gate.csv
./gate -c 0 -r 0 -s 0 -o 0 >/tmp/ccg_gate.out 2>&1 &
sleep 1
python3 $B/conformance_fuzz.py
echo "gate decisions logged: $(wc -l < /tmp/coldchain_gate.csv)"
slay -f gate 2>/dev/null
