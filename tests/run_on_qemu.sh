#!/bin/bash
# From WSL: copy build outputs to QNX (qemu, ssh :2222, default qnxuser) and run the gate scenario.
set -e
R=/mnt/c/Users/samsung/2026/02/cold-chain-guardian
S="sshpass -p qnxuser"
O="-P 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"
SSH0="$S ssh -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR qnxuser@localhost"
$SSH0 'echo qnxuser | sudo -S slay -f gate 2>/dev/null; true'
sleep 1
$S scp $O $R/build/hello $R/build/gate $R/tests/gate_scenario.sh qnxuser@localhost:/tmp/
SSH="$S ssh -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR qnxuser@localhost"
$SSH 'chmod +x /tmp/hello /tmp/gate /tmp/gate_scenario.sh; /tmp/hello'
$SSH 'echo qnxuser | sudo -S sh -c "slay -f gate 2>/dev/null; rm -f /tmp/coldchain_gate.csv; nohup /tmp/gate -c 60 -s 0 -o 0 >/tmp/gate.out 2>&1 </dev/null &" ; sleep 1; ls -l /dev/coldchain/'
$SSH 'sh /tmp/gate_scenario.sh'
