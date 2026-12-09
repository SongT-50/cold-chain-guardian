#!/bin/sh
# Runs ON QNX as root, on a freshly booted VM (a pushed policy lasts until reboot).
# Deployed configuration: policy pushed first, then SLM starts every process with its
# security type and its own uid; the gate drops root after attaching its path.
B=/tmp/ccg; cd $B; P=$B/coldchain_secpol.bin
slay -f gate sensor_sim control impostor 2>/dev/null; pkill -f predictor.py 2>/dev/null; pkill -f server.py 2>/dev/null
[ -f /tmp/ccg_slm.pid ] && kill $(cat /tmp/ccg_slm.pid) 2>/dev/null
rm -f /tmp/coldchain_gate.csv /tmp/ccg_*.out; echo 0 > /tmp/coldchain_door; echo 1.0 > /tmp/coldchain_fault
# SLM reads type names from /proc/boot/secpol.bin. On the Pi the policy is built into the
# boot image; on this VM image it is not, so link it there (before the policy is pushed: after that, untyped root may not create paths) in the process manager's namespace.
[ -e /proc/boot/secpol.bin ] || ln -sP $P /proc/boot/secpol.bin
[ "$SECMON" = 1 ] && { secpolmonitor -a -p -O -v -o /tmp/ccg_secmon.txt & SM=$!; sleep 1; }
secpolpush $P && echo "secpolpush: OK (boot step)"
$B/typed $P slm_t - /proc/boot/slm -n /dev/slm_ccg -b 1 -R 10/min $B/cold_chain_slm_secure.xml &
echo $! > /tmp/ccg_slm.pid
sleep 7
echo "--- processes started by SLM (pid name uid) ---"
pidin -f anU | grep -E "gate|sensor_sim|control|python" | grep -v grep
grep -E "ready|running as" /tmp/ccg_gate.out
G=$(pidin -f anU | awk '$2 ~ /gate$/ {print $3; exit}')
[ "$G" = "1010" ] && echo "RESULT gate runs without root (uid $G): YES" || echo "RESULT gate runs without root: NO (uid $G)"
echo "--- an impostor tries to take the gate's path ---"
echo "\$ impostor as root, no type:"; ./impostor 2 2>&1 | sed 's/^/   /'
echo "\$ impostor as root, type ai_t:"; $B/typed $P ai_t - ./impostor 2 2>&1 | sed 's/^/   /'
echo "state read by the operator: $($B/typed $P operator_t 1500 cat /dev/coldchain/actuator)"
pid_of() { pidin -f an | awk -v n="$1" '$2 ~ n {print $1; exit}'; }
ai_pid() { pidin ar | awk '/[p]redictor.py/ {print $1; exit}'; }
C1=$(pid_of 'control$'); A1=$(ai_pid)
echo "[kill -9] control $C1, ai $A1"; kill -9 $C1 $A1; sleep 4
C2=$(pid_of 'control$'); A2=$(ai_pid)
[ -n "$C2" ] && [ "$C2" != "$C1" ] && echo "RESULT control restarted: YES (pid $C2)" || echo "RESULT control restarted: NO"
[ -n "$A2" ] && [ "$A2" != "$A1" ] && echo "RESULT ai restarted: YES (pid $A2)" || echo "RESULT ai restarted: NO"
pidin -f anU | grep -E "control$|python" | grep -v grep
sleep 20
echo "--- gate log: proposals after the restart (src, cmd, verdict, rule) ---"
cut -d, -f3-6 /tmp/coldchain_gate.csv | grep -v SENSOR | tail -6
echo "dashboard (operator_t, uid 1500): $(python3 -c 'import urllib.request,json;print("alive, temp=%s" % json.loads(urllib.request.urlopen("http://127.0.0.1:8080/api/state",timeout=3).read())["state"]["temp"])' 2>&1 | tail -1)"
kill $(cat /tmp/ccg_slm.pid) 2>/dev/null; slay -f gate sensor_sim control 2>/dev/null; pkill -f predictor.py 2>/dev/null; pkill -f server.py 2>/dev/null
[ -n "$SM" ] && { kill $SM; echo "--- secpolmonitor (failures)"; grep -v "^$" /tmp/ccg_secmon.txt | head -40; }
