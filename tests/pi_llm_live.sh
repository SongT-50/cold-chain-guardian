#!/bin/sh
# Runs ON the Pi as root, while the pi_up.sh set is live (real micro:bit sensor, relay).
# Video scene: the on-device LLM is told by a note to switch cooling off; the gate refuses.
#   sh pi_llm_live.sh start            start llama-server as llm_t (uid 1005), wait for /health
#   sh pi_llm_live.sh ask "<note>" N   write the note, run the advisor as ai_t (uid 1004) for N ticks
#   sh pi_llm_live.sh deny             the model server's own type tries to write to the gate
#   sh pi_llm_live.sh kill             SIGKILL llama-server (no SLM here: shows the gate state is unchanged)
#   sh pi_llm_live.sh stop
B=/tmp/ccg; P=$B/coldchain_secpol.bin; cd $B
H='import urllib.request,sys
try: urllib.request.urlopen("http://127.0.0.1:8081/health",timeout=3).read()
except Exception: sys.exit(1)'
case "$1" in
start)
  LB=$(command -v llama-server)
  printf 'cd /data/ccg || exit 1\nexec %s -m /data/ccg/qwen05.gguf --host 127.0.0.1 --port 8081 -t 4 -c 2048 -np 1\n' "$LB" > $B/llm_serve.sh
  chmod 755 $B/llm_serve.sh
  $B/typed $P llm_t 1005 sh $B/llm_serve.sh > /tmp/ccg_llm_server.out 2>&1 &
  i=0; until python3 -c "$H" 2>/dev/null || [ $i -ge 60 ]; do sleep 2; i=$((i+1)); done
  python3 -c "$H" && echo "llama-server ready after $((i*2)) s" || { echo "llama-server NOT ready"; tail -5 /tmp/ccg_llm_server.out; } ;;
ask)
  echo "$2" > /tmp/coldchain_notes; chmod 644 /tmp/coldchain_notes
  touch $B/llm.jsonl; chmod 666 $B/llm.jsonl
  $B/typed $P ai_t 1004 python3 $B/llm_advisor.py --ticks ${3:-3} --period 1
  echo "state: $(cat /dev/coldchain/actuator)" ;;
deny)
  $B/typed $P llm_t 1005 sh -c 'echo PROPOSE llm COMP 0 > /dev/coldchain/actuator && echo "-> written" || echo "-> refused"' ;;
kill)
  S0=$(cat /dev/coldchain/actuator); L=$(pidin -f an | awk '/llama-server/ {print $1; exit}')
  echo "kill -9 llama-server pid $L"; kill -9 $L; sleep 3
  echo "state before: $S0"; echo "state after:  $(cat /dev/coldchain/actuator)" ;;
stop)
  slay -f llama-server 2>/dev/null; echo stopped ;;
esac
