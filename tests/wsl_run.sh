#!/bin/bash
# Entry point from Windows: wsl -d Ubuntu-24.04 -u root -- bash /mnt/c/.../tests/wsl_run.sh <test.sh>
# Always boots a fresh QNX VM in the same WSL session (a VM left from an earlier session may be gone or stale).
R=/mnt/c/Users/samsung/2026/02/cold-chain-guardian
T=${1:-system_run.sh}
bash $R/tests/qemu_fresh.sh || exit 1
bash $R/tests/run_on_qemu.sh $T > $R/tests/${T%.sh}_last.txt 2>&1
echo "exit=$?" >> $R/tests/${T%.sh}_last.txt
cat $R/tests/${T%.sh}_last.txt
