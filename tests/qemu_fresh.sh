#!/bin/bash
# Fresh QNX boot in QEMU and wait until SSH answers.
R=/mnt/c/Users/samsung/2026/02/cold-chain-guardian
[ -f /root/qnxqemu/qemu.pid ] && kill $(cat /root/qnxqemu/qemu.pid) 2>/dev/null; sleep 2
bash $R/tests/qemu_up.sh
for i in $(seq 1 30); do
  sshpass -p qnxuser ssh -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5 qnxuser@localhost 'echo up' 2>/dev/null | grep -q up && { echo "SSH up after $((i*3))s"; exit 0; }
  sleep 3
done
echo SSH_TIMEOUT; exit 1
