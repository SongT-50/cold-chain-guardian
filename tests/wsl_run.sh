#!/bin/bash
# Entry point from Windows: wsl -d Ubuntu-24.04 -u root -- bash /mnt/c/.../tests/wsl_run.sh <test.sh>
R=/mnt/c/Users/samsung/2026/02/cold-chain-guardian
T=${1:-system_run.sh}
sshpass -p qnxuser ssh -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5 qnxuser@localhost true 2>/dev/null || { bash $R/tests/qemu_up.sh; sleep 10; }
timeout 300 bash $R/tests/run_on_qemu.sh $T 2>&1 | tee $R/tests/${T%.sh}_last.txt
