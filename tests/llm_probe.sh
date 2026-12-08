#!/bin/sh
echo qnxuser | sudo -S slay -f -9 llama-server 2>/dev/null; sleep 2
echo "free: $(pidin info | head -1 | sed 's/.*FreeMem/FreeMem/;s/ Boot.*//')"
for cfg in "default" "noblas"; do
  if [ $cfg = noblas ]; then echo qnxuser | sudo -S mv /usr/lib/llama.cpp/libggml-blas.so /usr/lib/llama.cpp/disabled/ 2>/dev/null; fi
  OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=2 llama-server --version > ~/v_$cfg.out 2>&1 &
  P=$!; sleep 10
  echo "== $cfg: $(cat ~/v_$cfg.out | head -5)"; pidin -p $P 2>/dev/null | tail -1
  echo "free: $(pidin info | head -1 | sed 's/.*FreeMem/FreeMem/;s/ Boot.*//')"
  kill -9 $P 2>/dev/null; sleep 2
done
