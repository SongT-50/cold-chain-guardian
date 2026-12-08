#!/bin/bash
# From WSL: run a local script file on the QNX VM via ssh stdin.
sshpass -p qnxuser ssh -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR qnxuser@localhost "sh -s" < "$1"
