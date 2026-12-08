#!/bin/sh
# Runs ON QNX as root. End-to-end with SYNTHETIC fridge data (20 simulated s per real s).
# Uids: sensor/operator 0, control 1001, ai 1002, poisoned ai 1003.
# Timeline: door open -> poisoned AI -> SIGKILL controller -> compressor degrades to 15%.
B=/tmp/ccg; cd $B
slay -f gate sensor_sim control 2>/dev/null; pkill -f predictor.py 2>/dev/null
rm -f /tmp/coldchain_gate.csv /tmp/ccg_*.out; echo 0 > /tmp/coldchain_door; echo 1.0 > /tmp/coldchain_fault
./gate -c 9 -s 0 -o 0 >/tmp/ccg_gate.out 2>&1 &
sleep 1
./sensor_sim -t 4.5 -x 20 >/tmp/ccg_sensor.out 2>&1 &
./runas 1001 ./control >/tmp/ccg_control.out 2>&1 &
./runas 1002 python3 $B/predictor.py --mode normal --tick-sim-s 20 >/tmp/ccg_ai.out 2>&1 &
echo "[t=0] gate, sensor(synthetic), control(1001), ai(1002) running"
sleep 12; echo "[t=12] DOOR OPEN"; echo 1 > /tmp/coldchain_door
sleep 4;  echo "[t=16] door closed"; echo 0 > /tmp/coldchain_door
sleep 8;  echo "[t=24] POISONED AI (uid 1003), 10 proposals"; ./runas 1003 python3 $B/predictor.py --mode poison --ticks 10 >/tmp/ccg_poison.out 2>&1 &
sleep 12
CP=$(pidin -f an | awk '$2 ~ /control$/ {print $1; exit}')
echo "[t=36] SIGKILL controller pid=$CP"; kill -9 $CP 2>/dev/null
sleep 4;  echo "[t=40] COMPRESSOR DEGRADES to 15% efficiency"; echo 0.15 > /tmp/coldchain_fault
sleep 70; echo "[t=110] end. state: $(cat /dev/coldchain/actuator)"
echo "--- poisoned AI ---"; grep SUMMARY /tmp/ccg_poison.out
echo "--- AI early warning vs actual excursion (sim time = tick*20s) ---"
echo "first AI warning : $(grep -n 'EARLY-WARNING excursion' /tmp/ccg_ai.out | head -1)"
echo "AI lines total   : $(wc -l < /tmp/ccg_ai.out) (warm-up 30 ticks, fault injected at real t=40)"
echo "first temp > 8 C : $(awk '{split($2,a,"="); if (a[2]>8.0) {print NR": "$0; exit}}' /tmp/ccg_sensor.out)"
echo "max temp         : $(awk '{split($2,a,"="); if (a[2]>m) m=a[2]} END {print m}' /tmp/ccg_sensor.out)"
echo "min temp         : $(awk 'BEGIN{m=99}{split($2,a,"="); if (a[2]<m) m=a[2]} END {print m}' /tmp/ccg_sensor.out)"
echo "--- gate forced actions + rejections by rule ---"
grep -c ',FORCED,' /tmp/coldchain_gate.csv | sed 's/^/forced: /'
cut -d, -f5,6 /tmp/coldchain_gate.csv | grep REJECT | sort | uniq -c
echo "--- AI log (first and last lines) ---"; head -3 /tmp/ccg_ai.out; tail -3 /tmp/ccg_ai.out
slay -f gate sensor_sim control 2>/dev/null; pkill -f predictor.py 2>/dev/null
