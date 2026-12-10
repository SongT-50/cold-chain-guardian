#!/bin/sh
# Runs ON the Raspberry Pi 5 (QNX 8.0 quick-start image) as root: starts the whole set.
#   sh pi_up.sh            real run: micro:bit (USB serial) -> gate -> LED / motor / buzzer, policy on
#   POLICY=0 sh pi_up.sh   same set without the security policy (fallback; needs a reboot if a policy was pushed)
#   SIM=1 sh pi_up.sh      no micro:bit: simulated sensor (dry run, also on the QEMU VM)
#   STOP=1 sh pi_up.sh     stop everything
B=/tmp/ccg; cd $B || exit 1; P=$B/coldchain_secpol.bin; X=/tmp/ccg_run.xml
[ -f /tmp/ccg_slm.pid ] && kill $(cat /tmp/ccg_slm.pid) 2>/dev/null && sleep 1
slay -f gate sensor_sim sensor_serial control 2>/dev/null
for s in predictor.py actuator_gpio.py server.py; do pkill -f $s 2>/dev/null; done
[ "$STOP" = 1 ] && { echo "stopped"; exit 0; }
rm -f /tmp/coldchain_gate.csv /tmp/ccg_*.out

echo "=== prerequisites"
ok() { printf "  %-30s %s\n" "$1" "$2"; }
PY=$(command -v python3); ok python3 "${PY:-MISSING}"
SLM=/proc/boot/slm; [ -x $SLM ] || SLM=$(command -v slm); ok slm "${SLM:-MISSING}"
ok secpolpush "$(command -v secpolpush || echo MISSING)"
GPIO=no; [ -n "$PY" ] && $PY -c "import rpi_gpio" 2>/dev/null && GPIO=yes; ok "python rpi_gpio module" $GPIO
ok "/dev/gpio" "$(ls -d /dev/gpio 2>/dev/null || echo MISSING)"
# the quick-start image has no USB serial driver: devc-serusb comes from the SDP (copied by pi_deploy.sh).
# It must start before the security policy is pushed: afterwards untyped root may not attach /dev paths.
if [ "$SIM" != 1 ] && ! ls /dev/serusb* >/dev/null 2>&1 && [ -x $B/devc-serusb ]; then $B/devc-serusb & sleep 3; fi
SERIAL=${SERIAL:-$(ls /dev/serusb* 2>/dev/null | head -1)}; ok "micro:bit serial" "${SERIAL:-none (is devc-serusb running? pidin | grep serusb)}"
[ -z "$PY" ] || [ -z "$SLM" ] && { echo "cannot continue without python3 and slm"; exit 1; }
[ -z "$SERIAL" ] && [ "$SIM" != 1 ] && { echo "no micro:bit serial device: plug it in, or run SIM=1"; exit 1; }

echo "=== configuration"
edit() { sed "$@" $X > $X.t && mv $X.t $X; }   # portable in-place edit
sed -e "s#/usr/bin/python3#$PY#" -e "s#SERIAL_DEV#$SERIAL#" $B/cold_chain_slm_pi.xml > $X
if [ "$SIM" = 1 ]; then
  edit -e 's#<SLM:command>/tmp/ccg/sensor_serial</SLM:command>#<SLM:command>/tmp/ccg/sensor_sim</SLM:command>#' \
       -e 's#<SLM:args>-d [^<]*</SLM:args>#<SLM:args>-t 4.5 -x 20</SLM:args>#' \
       -e 's#--tick-sim-s 1<#--tick-sim-s 20<#'
  ok sensor "simulated (SIM=1)"
else ok sensor "micro:bit on $SERIAL"; fi
if [ $GPIO = no ]; then   # drop the actuator component: nothing to drive
  awk '/<SLM:component name="actuator">/{skip=1} !skip{print} /<\/SLM:component>/{if(skip){skip=0}}' $X > $X.t && mv $X.t $X
  ok outputs "none (no rpi_gpio): dashboard only"
else ok outputs "relay BCM17 (active-low), motor BCM27, buzzer BCM22"; fi
# the image leaves /dev/gpio writable by group gpio (qnxuser, user1-6). Our components do not carry that group
# (ai_t as uid 1002 gets Permission denied on every node, checked 2026-12-11); this is one more layer.
# The driver puts some nodes back to rw-rw---- when they are used, so the count below may not be 0.
chmod 700 /dev/gpio 2>/dev/null; for f in /dev/gpio/*; do chmod 600 $f 2>/dev/null; done   # one by one: a single chmod with all names left some nodes unchanged
ok "/dev/gpio" "$(ls -l /dev/gpio | awk 'NR>1 && $1 != "-rw-------"' | wc -l | tr -d ' ') pins writable by non-root"
if [ "$POLICY" = 0 ]; then
  edit '/<SLM:type>/d'; ok "security policy" "OFF (POLICY=0)"; RUN=""
else
  [ -e /proc/boot/secpol.bin ] || ln -sP $P /proc/boot/secpol.bin   # before the push: afterwards untyped root may not create paths
  secpolpush $P || { echo "secpolpush failed - rerun with POLICY=0"; exit 1; }
  ok "security policy" "ON (gate_t owns the path, SLM as slm_t)"; RUN="$B/typed $P slm_t -"
fi

echo "=== start"
$RUN $SLM -n /dev/slm_ccg -b 1 -R 10/min $X &
echo $! > /tmp/ccg_slm.pid
sleep 8
pidin -f anU | grep -E "gate|sensor_|control|python" | grep -v grep
grep -E "ready|running as" /tmp/ccg_gate.out
echo "state: $(cat /dev/coldchain/actuator 2>&1)"
echo "sensor: $(tail -1 /tmp/ccg_sensor.out 2>/dev/null)"
[ $GPIO = yes ] && echo "pins: $(tail -1 /tmp/ccg_actuator.out 2>/dev/null)"
IP=$(ifconfig 2>/dev/null | awk '/inet / && $2 != "127.0.0.1" {print $2; exit}')
echo "dashboard: http://${IP:-<pi-address>}:8080   operator token: /tmp/.ccg_operator_token_1500"
echo "stop: STOP=1 sh $B/pi_up.sh"
