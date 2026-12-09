#!/bin/sh
# Runs ON QNX as root.
B=/tmp/ccg; cd $B; exec > /tmp/ccg_gfuzz.txt 2>&1
slay -f gate sensor_sim control 2>/dev/null; rm -f /tmp/coldchain_gate.csv
./gate -c 0 -r 0 -s 1003 -o 1500 >/tmp/ccg_gate.out 2>&1 & sleep 1
python3 $B/grammar_fuzz.py ${N:-10000} 11
echo "gate log lines: $(wc -l < /tmp/coldchain_gate.csv)"
python3 $B/verify_log.py /tmp/coldchain_gate.csv
slay -f gate 2>/dev/null; echo DONE
