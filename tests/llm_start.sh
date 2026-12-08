#!/bin/sh
# Runs ON QNX: start one llama-server (CPU backend) and wait until /health answers.
L=/data/home/qnxuser/llama.out
pidin ar | grep -q "[l]lama-server -m" || {
  OPENBLAS_NUM_THREADS=1 nohup llama-server -m /data/home/qnxuser/qwen05.gguf --host 127.0.0.1 --port 8081 \
    -t ${THREADS:-4} -c 2048 -np 1 >$L 2>&1 </dev/null &
}
i=0; while [ $i -lt 40 ]; do
  python3 -c 'import urllib.request;print(urllib.request.urlopen("http://127.0.0.1:8081/health",timeout=3).read().decode())' 2>/dev/null && break
  echo "t=$((i*3))s $(pidin info | head -1 | sed 's/.*FreeMem/FreeMem/;s/ Boot.*//') log=$(wc -l < $L)"
  i=$((i+1)); sleep 3
done
tail -8 $L
