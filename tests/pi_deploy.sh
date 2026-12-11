#!/bin/bash
# From the laptop (WSL): copy the aarch64 build + scripts to the Raspberry Pi and start the set.
#   PI=192.168.0.23 bash tests/pi_deploy.sh            (PI_USER/PI_PASS default to the image's qnxuser)
#   PI=... SIM=1 bash tests/pi_deploy.sh               dry run without the micro:bit
#   PI=... POLICY=0 bash tests/pi_deploy.sh            fallback without the security policy
set -e
[ -n "$PI" ] || { echo "set PI=<address of the Raspberry Pi>"; exit 1; }
U=${PI_USER:-qnxuser}; W=${PI_PASS:-qnxuser}
R=$(cd "$(dirname "$0")/.." && pwd)
O="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=10"
SSH="sshpass -p $W ssh $O $U@$PI"
$SSH "echo $W | sudo -S sh -c 'mkdir -p /tmp/ccg; chmod 777 /tmp/ccg; [ -f /tmp/ccg/pi_up.sh ] && STOP=1 sh /tmp/ccg/pi_up.sh'" 2>/dev/null || true   # running binaries cannot be overwritten
sshpass -p $W scp $O $R/build/aarch64le/* $R/build/coldchain_secpol.bin $R/config/pi/cold_chain_slm_pi.xml \
  $R/src/ai/predictor.py $R/src/ai/llm_advisor.py $R/src/actuator/actuator_gpio.py $R/src/dashboard/* \
  $R/tests/pi_up.sh $R/tests/starve_run.sh $R/tests/slm_secure_run.sh $U@$PI:/tmp/ccg/
SDP_SERUSB=${SDP_SERUSB:-/mnt/c/Users/samsung/qnx800/target/qnx/aarch64le/sbin/devc-serusb}   # USB serial driver (not in the image)
[ -f "$SDP_SERUSB" ] && { sshpass -p $W scp $O "$SDP_SERUSB" $U@$PI:/tmp/ccg/ 2>/dev/null || echo "devc-serusb already on the Pi (in use), kept"; }
$SSH "chmod +x /tmp/ccg/*; echo $W | sudo -S env SIM=$SIM POLICY=$POLICY STOP=$STOP SERIAL=$SERIAL sh /tmp/ccg/pi_up.sh" 2>&1 | grep -v '^Password'
