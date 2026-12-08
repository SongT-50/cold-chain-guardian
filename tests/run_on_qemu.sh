#!/bin/bash
# From WSL: copy x86_64 build + scripts to QNX (QEMU, ssh :2222, default qnxuser) and run a test as root.
# Usage: run_on_qemu.sh [system_run.sh|slm_probe_run.sh|llm_run.sh|...]
set -e
T=${1:-system_run.sh}
R=/mnt/c/Users/samsung/2026/02/cold-chain-guardian
O="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"
SSH="sshpass -p qnxuser ssh -p 2222 $O qnxuser@localhost"
$SSH 'echo qnxuser | sudo -S sh -c "[ -f /tmp/ccg_slm.pid ] && kill $(cat /tmp/ccg_slm.pid) 2>/dev/null; sleep 1; slay -f gate sensor_sim control 2>/dev/null; mkdir -p /tmp/ccg; chmod 777 /tmp/ccg"' 2>/dev/null || true
sshpass -p qnxuser scp -P 2222 $O $R/build/x86_64/* $R/src/ai/predictor.py $R/tests/*.sh $R/tests/*.py $R/src/ai/llm_advisor.py $R/build/coldchain_secpol.bin $R/config/*.xml $R/src/dashboard/* qnxuser@localhost:/tmp/ccg/
$SSH "chmod +x /tmp/ccg/*; echo qnxuser | sudo -S sh /tmp/ccg/$T" 2>&1 | grep -v '^Password'
