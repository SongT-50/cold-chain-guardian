#!/bin/bash
# From WSL: run one command on the QNX VM as qnxuser (sudo available via 'echo qnxuser | sudo -S').
sshpass -p qnxuser ssh -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR qnxuser@localhost "$1"
