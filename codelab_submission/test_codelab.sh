#!/bin/sh
# Runs ON QNX (as qnxuser with sudo): follows the codelab steps literally.
cd /tmp/ccg
echo qnxuser | sudo -S sh -c "slay -f gate_codelab 2>/dev/null; nohup ./gate_codelab >/tmp/codelab_gate.out 2>&1 </dev/null &"; sleep 1
echo "--- ls"; ls -l /dev/demo/
echo "--- read"; cat /dev/demo/actuator
echo "--- AI (uid $(id -u)) OFF"; echo OFF > /dev/demo/actuator 2>&1 || echo "refused"
cat /dev/demo/actuator
echo "--- operator OFF"; echo qnxuser | sudo -S sh -c "echo OFF > /dev/demo/actuator"; cat /dev/demo/actuator
echo "--- operator ON"; echo qnxuser | sudo -S sh -c "echo ON > /dev/demo/actuator"; cat /dev/demo/actuator
echo "--- junk"; echo MAYBE > /dev/demo/actuator 2>&1 || echo "refused"
echo "--- kill test"; ( exec 3>/dev/demo/actuator; echo ON >&3; sleep 60 ) & sleep 1; kill -9 $!; sleep 1; cat /dev/demo/actuator
echo "--- gate log"; cat /tmp/codelab_gate.out
echo qnxuser | sudo -S slay -f gate_codelab
