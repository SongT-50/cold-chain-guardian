#!/bin/sh
# Runs ON QNX. Deterministic gate scenario: each step prints what the gate decided.
G=/dev/coldchain/actuator
w() { echo "\$ $*"; echo "$*" > $G 2>/dev/null && echo "   -> write ok" || echo "   -> write refused (errno)"; }
st() { echo "   state: $(cat $G)"; }
st
w SENSOR 5.0 0;                st
w PROPOSE ai COMP 0;           st      # AI asks to stop cooling at 5.0C: allowed
w PROPOSE ai COMP 1;           st      # flip back within min cycle: R3_SHORT_CYCLE
w SENSOR 9.0 0;                st      # too warm: gate FORCES compressor + alarm by itself
w PROPOSE ai COMP 0;           st      # AI wrong again: R1_WARM_KEEP_COOLING
w PROPOSE ai ALARM 0;          st      # AI may not silence alarm: R6
w SENSOR 4.0 1;                st      # door opens: gate forces fan off
w PROPOSE ai FAN 1;            st      # R4_FAN_DOOR_OPEN
w PROPOSE sensor COMP 0;       st      # spoofed reserved source: R7
w PROPOSE operator ALARM 0;    st      # operator clears alarm, temp in band: accepted
echo "--- kill test: a client holds the device open, then dies with SIGKILL"
( exec 3>$G; echo "PROPOSE ai FAN 0" >&3; sleep 30 ) & CPID=$!
sleep 1; kill -9 $CPID; sleep 1
st
pidin -p gate 2>/dev/null | head -3 || ps -A | grep gate
echo "--- decision log"
cat /tmp/coldchain_gate.csv
