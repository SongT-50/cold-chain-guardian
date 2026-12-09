#!/bin/sh
# Runs ON a fresh QNX 8.0 QEMU target as root, following the codelab step by step.
# Expects in /data/sandbox: demo_dev typed sandbox.bin sandbox_slm.xml llm_serve.sh model.gguf
cd /data/sandbox; exec > /data/sandbox/codelab_run.txt 2>&1
echo "== step: link the policy where SLM and on -T look for it, then push it"
ln -sP /data/sandbox/sandbox.bin /proc/boot/secpol.bin && echo linked
secpolmonitor -a -p -O -o /data/sandbox/secmon.txt & SM=$!; sleep 1
secpolpush /data/sandbox/sandbox.bin && echo "policy pushed"
echo "== step: start SLM as slm_t"
./typed sandbox.bin slm_t - /proc/boot/slm -n /dev/slm_demo -R 10/min sandbox_slm.xml &
i=0; until python3 -c 'import urllib.request;urllib.request.urlopen("http://127.0.0.1:8081/health",timeout=3)' 2>/dev/null || [ $i -ge 60 ]; do sleep 2; i=$((i+1)); done
echo "llama-server healthy after $((i*2)) s"
pidin -f anU | grep -E "demo_dev|llama-server"
echo "== step: the model answers"
python3 - <<'PY'
import json, urllib.request
req = urllib.request.Request("http://127.0.0.1:8081/completion", json.dumps({"prompt": "<|im_start|>user\nIn five words, why keep vaccines cold?<|im_end|>\n<|im_start|>assistant\n", "n_predict": 24}).encode(), {"Content-Type": "application/json"})
print(json.loads(urllib.request.urlopen(req, timeout=120).read())["content"].strip())
PY
echo "== step: a trusted client writes to the device"
./typed sandbox.bin client_t 1001 sh -c 'echo "COMP 1" > /dev/demo/actuator && echo "client_t: written"'
echo "== step: the model server's type tries the same"
./typed sandbox.bin llm_t 1005 sh -c 'echo "COMP 0" > /dev/demo/actuator && echo "llm_t: written" || echo "llm_t: refused"'
tail -2 demo_dev.out
echo "== step: kill llama-server, SLM brings it back with the same type and uid"
L1=$(pidin -f an | awk '/llama-server/ {print $1; exit}'); kill -9 $L1; sleep 10
pidin -f anU | grep llama-server
kill $SM; echo "== secpolmonitor denials"; grep '^error' secmon.txt | grep -v sshd | sed 's/pid:[0-9]*//' | sort | uniq -c
echo DONE
