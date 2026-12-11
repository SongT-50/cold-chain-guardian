#!/bin/sh
# Runs ON the Pi as root while the set is live: the terminal shots for the video.
echo "\$ uname -a"; uname -a; echo
echo "\$ pidin -f anU   (each component: own process, own user id)"
pidin -f anU | grep -E "gate|sensor_serial|control|predictor|actuator|server.py|llama|pid" | grep -v grep; echo
echo "\$ ls -l /dev/coldchain"; ls -l /dev/coldchain; echo
echo "\$ the model server's own type (llm_t) tries to write to the gate"
sh /tmp/ccg/pi_llm_live.sh deny; echo
echo "\$ cat /dev/coldchain/actuator"; cat /dev/coldchain/actuator
