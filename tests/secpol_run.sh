#!/bin/sh
# Runs ON QNX as root. Security-policy demo: can a compromised process pose as the gate?
# Phase A: no policy. Phase B: the Cold-Chain Guardian policy pushed with secpolpush.
# (The policy stays in procnto until reboot; run this on a VM you then restart.)
B=/tmp/ccg; cd $B
slay -f gate sensor_sim control impostor 2>/dev/null; sleep 1
rm -f /tmp/coldchain_gate.csv; echo 0 > /tmp/coldchain_door; echo 1.0 > /tmp/coldchain_fault
P=$B/coldchain_secpol.bin
T() { t=$1; u=$2; shift 2; $B/typed $P $t $u "$@"; }
try() { echo "\$ $1"; sh -c "$2" 2>&1 | sed 's/^/   /'; }

echo "=== Phase A: no security policy ==="
./gate -c 9 -s 1003 -o 1500 >/tmp/ccg_gate.out 2>&1 &
sleep 1; ./runas 1003 ./sensor_sim -t 6.5 -x 20 >/dev/null 2>&1 &
sleep 2
try "client reads the gate" "cat /dev/coldchain/actuator"
./impostor 6 & sleep 1
try "root impostor attached; a client reads the 'gate' now" "cat /dev/coldchain/actuator"
try "AI proposes COMP 0 while above 5 C (the real gate refuses this: R1)" "./runas 1002 sh -c 'echo PROPOSE ai COMP 0 > /dev/coldchain/actuator' && echo '-> accepted (by the impostor)'"
wait $! 2>/dev/null; sleep 1
slay -f gate sensor_sim 2>/dev/null; sleep 1

echo "=== Phase B: push the policy ==="
secpolpush $P && echo "secpolpush: OK"
T gate_t - ./gate -c 9 -s 1003 -o 1500 >/tmp/ccg_gate.out 2>&1 &
sleep 1; head -1 /tmp/ccg_gate.out
T sensor_t 1003 ./sensor_sim -t 6.5 -x 20 >/dev/null 2>&1 &
sleep 2
try "impostor as root, type ai_t" "$B/typed $P ai_t - ./impostor 2"
try "impostor as root, no type" "./impostor 2"
try "AI (ai_t, uid 1002) reads, then proposes COMP 0 while above 5 C" "$B/typed $P ai_t 1002 sh -c 'cat /dev/coldchain/actuator; echo PROPOSE ai COMP 0 > /dev/coldchain/actuator && echo accepted || echo refused by the gate'"
try "operator console (operator_t, uid 1500) reads" "$B/typed $P operator_t 1500 cat /dev/coldchain/actuator"
try "unknown role (guest_t, uid 1005) opens the gate" "$B/typed $P guest_t 1005 cat /dev/coldchain/actuator"
echo "--- gate decision log"
cut -d, -f3-6 /tmp/coldchain_gate.csv | grep -v SENSOR | tail -5
slay -f gate sensor_sim 2>/dev/null
