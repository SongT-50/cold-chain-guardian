#!/bin/sh
# Runs ON QNX as root. (1) SLM launches the whole set with per-component uids,
# (2) SIGKILL the controller and the AI -> SLM restarts them, actuator state untouched,
# (3) gate decision round-trip measured by our probe, idle vs. under heavy simulated AI load.
B=/tmp/ccg; cd $B
slay -f gate sensor_sim control cpuhog probe 2>/dev/null; pkill -f predictor.py 2>/dev/null
[ -f /tmp/ccg_slm.pid ] && kill $(cat /tmp/ccg_slm.pid) 2>/dev/null   # only OUR slm; the system slm runs sshd
rm -f /tmp/coldchain_gate.csv /tmp/ccg_*.out; echo 0 > /tmp/coldchain_door; echo 1.0 > /tmp/coldchain_fault
cp $B/cold_chain_slm.xml /tmp/ 2>/dev/null
/proc/boot/slm -n /dev/slm_ccg -b 1 -R 10/min /tmp/cold_chain_slm.xml &
echo $! > /tmp/ccg_slm.pid
sleep 6
echo "--- processes started by SLM (name uid) ---"
pidin -f anU 2>/dev/null | grep -E "gate|sensor_sim|control|python" || pidin -f an | grep -E "gate|sensor_sim|control|python"
pid_of() { pidin -f an | awk -v n="$1" '$2 ~ n {print $1; exit}'; }
ai_pid() { pidin ar | awk '/[p]redictor.py/ {print $1; exit}'; }
C1=$(pid_of 'control$'); A1=$(ai_pid); S0="$(cat /dev/coldchain/actuator)"
echo "[kill] control pid=$C1 and ai pid=$A1 with SIGKILL; state before: $S0"
kill -9 $C1 $A1
sleep 4
C2=$(pid_of 'control$'); A2=$(ai_pid)
echo "[after 4s] control pid=$C2 (was $C1), ai pid=$A2 (was $A1)"
echo "state after: $(cat /dev/coldchain/actuator)"
[ -n "$C2" ] && [ "$C2" != "$C1" ] && echo "RESULT control restarted by SLM: YES" || echo "RESULT control restarted by SLM: NO"
[ -n "$A2" ] && [ "$A2" != "$A1" ] && echo "RESULT ai restarted by SLM: YES" || echo "RESULT ai restarted by SLM: NO"
echo "dashboard (uid 1500 under SLM): $(python3 -c 'import urllib.request,json;print("alive, state temp=%s" % json.loads(urllib.request.urlopen("http://127.0.0.1:8080/api/state",timeout=3).read())["state"]["temp"])' 2>&1 | tail -1)"
echo "--- gate decision round-trip (our software only) ---"
./probe 2000 1000 30 3000
./cpuhog 4 9 25 & sleep 1
echo "(4 busy threads of simulated AI inference on all 4 cores, priority 9)"
./probe 2000 1000 30 3000
wait
kill $(cat /tmp/ccg_slm.pid) 2>/dev/null; slay -f gate sensor_sim control 2>/dev/null; pkill -f predictor.py 2>/dev/null
