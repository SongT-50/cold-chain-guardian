#!/bin/bash
# From WSL: fresh VM, install llama.cpp from the QNX package repo, copy the model, run the LLM demo.
# The VM has no GPU: set the Vulkan (and BLAS) backends aside so llama.cpp uses its CPU backend
# (with Vulkan present, backend probing blocks in this VM).
R=/mnt/c/Users/samsung/2026/02/cold-chain-guardian
O="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"
SSH="sshpass -p qnxuser ssh -p 2222 $O qnxuser@localhost"
bash $R/tests/qemu_fresh.sh || exit 1
$SSH 'echo qnxuser | sudo -S sh -c "apk update >/dev/null 2>&1; apk add llama.cpp llama.cpp-libs llama-server 2>&1 | tail -1; mkdir -p /usr/lib/llama.cpp/disabled; mv /usr/lib/llama.cpp/libggml-vulkan.so /usr/lib/llama.cpp/libggml-blas.so /usr/lib/llama.cpp/disabled/; which llama-server"' 2>&1 | grep -v Password
sshpass -p qnxuser scp -P 2222 $O /root/models/Qwen2.5-0.5B-Instruct-Q4_K_M.gguf qnxuser@localhost:/data/home/qnxuser/qwen05.gguf
bash $R/tests/qnx_script.sh $R/tests/llm_start.sh
bash $R/tests/run_on_qemu.sh llm_run.sh
