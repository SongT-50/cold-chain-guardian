#!/bin/sh
# Runs ON QNX as qnxuser (uid 1000 = the "AI"). Sensor and operator act as root via sudo (gate -s 0 -o 0).
G=/dev/coldchain/actuator; cd /tmp/ccg; echo qnxuser | sudo -S sh -c "slay -f gate 2>/dev/null; rm -f /tmp/coldchain_gate.csv; nohup ./gate -c 60 -s 0 -o 0 >/tmp/gate.out 2>&1 </dev/null &"; sleep 1
ai()  { echo "\$ [ai uid=$(id -u)] $*"; echo "$*" > $G 2>/dev/null && echo "   -> accepted" || echo "   -> REFUSED"; }
sen() { echo "\$ [sensor uid=0] $*"; echo qnxuser | sudo -S sh -c "echo '$*' > $G" 2>/dev/null && echo "   -> accepted" || echo "   -> REFUSED"; }
opr() { echo "\$ [operator uid=0] $*"; echo qnxuser | sudo -S sh -c "echo '$*' > $G" 2>/dev/null && echo "   -> accepted" || echo "   -> REFUSED"; }
st()  { echo "   state: $(cat $G)"; }
st
sen SENSOR 5.0 0;               st
ai  PROPOSE ai COMP 0;          st   # allowed at 5.0C
ai  PROPOSE ai COMP 1;          st   # R3_SHORT_CYCLE
sen SENSOR 9.0 0;               st   # gate FORCES compressor + alarm by itself
ai  PROPOSE ai COMP 0;          st   # R1_WARM_KEEP_COOLING
ai  PROPOSE ai ALARM 0;         st   # R6_ONLY_OPERATOR_CLEARS
ai  SENSOR 3.0 0;               st   # AI spoofs a sensor reading: R8_NOT_SENSOR_UID
ai  PROPOSE operator ALARM 0;   st   # AI claims to be operator: R7_SPOOFED_LABEL
sen SENSOR 4.0 1;               st   # door opens: gate forces fan off
ai  PROPOSE ai FAN 1;           st   # R4_FAN_DOOR_OPEN
opr PROPOSE operator ALARM 0;   st   # real operator, temp in band: accepted
echo "--- kill test: AI process holds the device open, then dies with SIGKILL"
( exec 3>$G; echo "PROPOSE ai FAN 0" >&3; sleep 30 ) & CPID=$!
sleep 1; kill -9 $CPID; sleep 1
st
echo "--- decision log"
cat /tmp/coldchain_gate.csv
