Title: Add codelab: Keep an On-Device LLM Away from Your Hardware with SLM and a Security Policy on QNX 8.0

Adds a new codelab, `sandbox-llama-server-qnx`, in the repository's claat Markdown format (`markdown/sandbox-llama-server-qnx/sandbox-llama-server-qnx.md`).

**What it covers:** it picks up where *Running llama.cpp on QNX 8.0* (`running-llama-cpp-qnx`) ends. Once a model answers on the target, the next question is what that model is allowed to do — a prompt can talk it into anything. The reader:

- starts `llama-server` from **SLM** with its own security type, `llm_t`, and its own uid;
- writes a **security policy** that lets that type serve HTTP on localhost, but gives it no right to connect to a device's channel;
- builds a tiny resource manager, `demo_dev`, standing in for hardware, and watches a trusted client write to it while the model server's type is **refused by the kernel** ("Operation not permitted");
- kills the model server and watches SLM restart it with the same type and uid;
- uses `secpolmonitor` to find the abilities a component is missing.

All source (`demo_dev.c`, the `typed` launcher, the policy, the SLM configuration) is inline in the codelab. Every step was run on a fresh QNX 8.0 x86_64 QEMU target with `llama.cpp` from the QNX package repository, CPU backend, Qwen2.5-0.5B-Instruct Q4_K_M. The same pattern also runs on a Raspberry Pi 5 in the project it comes from.

**How it differs from related PRs:** #107 and #103 confine a resource manager that you wrote. Here the untrusted component is the on-device **LLM server itself**: it keeps working as a model server, but the kernel, not another model, decides that it can never touch the hardware.

Written for the QNX Global Hackathon (Best Codelab / Tutorial). Project: https://github.com/SongT-50/cold-chain-guardian
