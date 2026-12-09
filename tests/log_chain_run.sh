#!/bin/sh
# Runs ON QNX as root. Hash-chained decision log: run, restart the gate (chain must continue),
# verify with Python hashlib, then show that hiding one refusal breaks the chain.
B=/tmp/ccg; cd $B
slay -f gate sensor_sim control 2>/dev/null; rm -f /tmp/coldchain_gate.csv
echo 0 > /tmp/coldchain_door; echo 0.15 > /tmp/coldchain_fault
./gate -c 9 -s 1003 -o 1500 >/tmp/ccg_gate.out 2>&1 & sleep 1
./runas 1003 ./sensor_sim -t 7.5 -x 20 >/dev/null 2>&1 & sleep 3
for i in 1 2 3; do ./runas 1002 sh -c 'echo PROPOSE ai COMP 0 > /dev/coldchain/actuator' 2>/dev/null; sleep 1; done
slay -f gate; sleep 1
echo "gate restarted"
./gate -c 9 -s 1003 -o 1500 >/tmp/ccg_gate.out 2>&1 & sleep 3
./runas 1002 sh -c 'echo PROPOSE ai ALARM 0 > /dev/coldchain/actuator' 2>/dev/null; sleep 1
slay -f gate sensor_sim
echo "log lines: $(wc -l < /tmp/coldchain_gate.csv), gate starts: $(grep -c ',start,' /tmp/coldchain_gate.csv)"
echo "--- last line"; tail -1 /tmp/coldchain_gate.csv
echo "--- verify (Python hashlib)"; python3 $B/verify_log.py /tmp/coldchain_gate.csv
echo "--- tamper demo"; python3 $B/verify_log.py --tamper-demo /tmp/coldchain_gate.csv
