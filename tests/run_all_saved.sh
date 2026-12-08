#!/bin/bash
# From WSL: fresh QNX VM, then every evidence test; each log saved as tests/<name>_last.txt
R=/mnt/c/Users/samsung/2026/02/cold-chain-guardian
bash $R/tests/qemu_fresh.sh || exit 1
for T in gate_scenario.sh conformance_run.sh watchdog_poison_run.sh slm_probe_run.sh system_run.sh; do
  echo "##### $T"
  timeout 400 bash $R/tests/run_on_qemu.sh $T > $R/tests/${T%.sh}_last.txt 2>&1
  tail -4 $R/tests/${T%.sh}_last.txt
done
