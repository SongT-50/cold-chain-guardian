cd /data/sandbox || exit 1
exec /usr/bin/llama-server -m /data/sandbox/model.gguf --host 127.0.0.1 --port 8081 -t 4 -c 2048 -np 1
