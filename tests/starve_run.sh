#!/bin/sh
# Runs ON QNX as root. Can a busy AI starve the safety path?
# Safety path: gate SCHED_FIFO 40, sensor-class client (probe) priority 38.
# Simulated AI inference: 4 busy threads on all 4 cores at increasing priority.
#   9  = how the AI is deployed (well below the safety path)
#   35 = the most aggressive AI the configuration allows (just under the safety path)
#   45 = negative control, a MISCONFIGURED AI above the gate: shows priority is what protects it
B=/tmp/ccg; cd $B
exec > /tmp/ccg_starve.txt 2>&1   # a priority-45 load stalls the network stack; read the file afterwards
slay -f gate sensor_sim control cpuhog probe 2>/dev/null; rm -f /tmp/coldchain_gate.csv
echo 0 > /tmp/coldchain_door; echo 1.0 > /tmp/coldchain_fault
./gate -c 9 -s 1003 -o 1500 >/tmp/ccg_gate.out 2>&1 & sleep 1
echo "gate: SCHED_FIFO 40; probe client: priority 38; deadline 1000 us; CPUs: $(pidin info | awk '/Processor/ {n++} END {print n}')"
# The probe (priority 38) is started first, then the load, so the shell that launches
# them (priority 10) never has to run while the load is on.
run() { echo "--- $1"; ./probe 1500 1000 38 3000; }
load() { echo "--- $2"; ./probe 1500 1000 38 3000 > /tmp/ccg_probe.txt & PR=$!; ./cpuhog 4 $1 7 & H=$!
         wait $PR; wait $H; cat /tmp/ccg_probe.txt; }
run "idle"
load 9  "AI load: 4 busy threads at priority 9"
load 35 "AI load: 4 busy threads at priority 35 (just under the safety path)"
load 45 "MISCONFIGURED AI: 4 busy threads at priority 45 (above the gate)"
echo DONE
slay -f gate 2>/dev/null
