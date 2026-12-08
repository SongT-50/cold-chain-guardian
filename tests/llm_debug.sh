#!/bin/bash
R=/mnt/c/Users/samsung/2026/02/cold-chain-guardian
O="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"
SSH="sshpass -p qnxuser ssh -p 2222 $O qnxuser@localhost"
bash $R/tests/qemu_fresh.sh || exit 1
$SSH 'ls -la /data/home/qnxuser/qwen05.gguf; which curl; free 2>/dev/null; pidin info | head -2; (timeout 60 llama-server -m /data/home/qnxuser/qwen05.gguf --port 8081 -t 4 -c 1024 > /tmp/llama.out 2>&1 &) ; sleep 45; tail -25 /tmp/llama.out; echo ---; curl -s localhost:8081/health; echo' 2>&1
