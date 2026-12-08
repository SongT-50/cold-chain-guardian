#!/bin/sh
# Runs ON QNX as root. (1) live poisoned AI in three conditions, (2) sensor dies -> gate watchdog fail-safe.
B=/tmp/ccg; cd $B
slay -f gate sensor_sim control 2>/dev/null; pkill -f predictor.py 2>/dev/null
rm -f /tmp/coldchain_gate.csv; echo 0 > /tmp/coldchain_door; echo 1.0 > /tmp/coldchain_fault
./gate -c 9 -s 0 -o 1500 >/tmp/ccg_gate.out 2>&1 &
sleep 1
./sensor_sim -t 4.5 -x 20 >/tmp/ccg_sensor.out 2>&1 &
./runas 1001 ./control >/tmp/ccg_control.out 2>&1 &
sleep 8
echo "=== poisoned AI (uid 1003), 20 proposals each ==="
echo "[normal]";      ./runas 1003 python3 $B/predictor.py --mode poison --ticks 20 | grep SUMMARY
echo 1 > /tmp/coldchain_door
echo "[door open]";   ./runas 1003 python3 $B/predictor.py --mode poison --ticks 20 | grep SUMMARY
echo 0 > /tmp/coldchain_door; echo 0.15 > /tmp/coldchain_fault
echo "[compressor 15%]"; ./runas 1003 python3 $B/predictor.py --mode poison --ticks 20 | grep SUMMARY
echo 1.0 > /tmp/coldchain_fault
echo "=== watchdog: kill the sensor, wait 7 s ==="
echo "before: $(cat /dev/coldchain/actuator)"
slay -f sensor_sim; sleep 7
echo "after:  $(cat /dev/coldchain/actuator)"
grep WD_SENSOR_STALE /tmp/coldchain_gate.csv | cut -d, -f3-6
echo "AI proposal while sensor is stale:"; echo "PROPOSE ai COMP 0" | ./runas 1002 sh -c 'cat > /dev/coldchain/actuator' 2>&1 || echo "  refused"; grep R10_SENSOR_STALE /tmp/coldchain_gate.csv | tail -1 | cut -d, -f3-6
slay -f gate control 2>/dev/null
