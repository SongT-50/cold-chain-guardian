#!/bin/sh
# Runs ON QNX as root: start the full Cold-Chain Guardian set under SLM for a live demo.
B=/tmp/ccg; cd $B
[ -f /tmp/ccg_slm.pid ] && kill $(cat /tmp/ccg_slm.pid) 2>/dev/null
slay -f gate sensor_sim control 2>/dev/null; pkill -f predictor.py 2>/dev/null; pkill -f server.py 2>/dev/null
rm -f /tmp/coldchain_gate.csv /tmp/ccg_*.out
echo 0 > /tmp/coldchain_door; echo 1.0 > /tmp/coldchain_fault; chmod 666 /tmp/coldchain_door /tmp/coldchain_fault
cp $B/cold_chain_slm.xml /tmp/
/proc/boot/slm -n /dev/slm_ccg -b 1 -R 10/min /tmp/cold_chain_slm.xml </dev/null >/tmp/ccg_slm.out 2>&1 &
echo $! > /tmp/ccg_slm.pid
sleep 5
pidin -f anU | grep -E "gate|sensor_sim|control|python"
echo "dashboard: http://localhost:8080"
