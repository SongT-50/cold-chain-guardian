#!/bin/bash
# From WSL: fresh VM, deploy, start the demo set, keep the VM alive for an hour.
R=/mnt/c/Users/samsung/2026/02/cold-chain-guardian
bash $R/tests/qemu_fresh.sh || exit 1
bash $R/tests/run_on_qemu.sh demo_up.sh
sleep 3600
