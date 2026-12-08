#!/bin/bash
R=/mnt/c/Users/samsung/2026/02/cold-chain-guardian
bash $R/tests/qemu_fresh.sh || exit 1
O="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"
sshpass -p qnxuser ssh -p 2222 $O qnxuser@localhost 'mkdir -p /tmp/ccg'
sshpass -p qnxuser scp -P 2222 $O $R/codelab_submission/gate_codelab $R/codelab_submission/test_codelab.sh qnxuser@localhost:/tmp/ccg/
sshpass -p qnxuser ssh -p 2222 $O qnxuser@localhost 'chmod +x /tmp/ccg/gate_codelab; sh /tmp/ccg/test_codelab.sh' 2>&1 | grep -v Password
