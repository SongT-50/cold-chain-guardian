author: Cold-Chain Guardian contributors
summary: Build a QNX resource manager that lets an AI propose actuator commands but decides them with deterministic rules and kernel-checked identity.
id: build-a-safety-gate-resource-manager
categories: QNX, resource manager, safety, AI
environments: Web
status: Draft
feedback link: https://github.com/SongT-50/cold-chain-guardian/issues
tags: intermediate
featured: false

# Build a safety gate for AI commands with a QNX resource manager

## Overview
Duration: 2:00

You will build `/dev/demo/actuator`, a QNX 8.0 resource manager that **owns** an actuator. Other processes — including an AI model — can only *propose* commands by writing a line. The gate accepts or rejects each line with rules, using the client's uid reported by the kernel, and the actuator state survives any client crash.

What you will learn
- `resmgr_attach()`, `iofunc_*` defaults and a custom `io_write` / `io_read`
- Getting the client's identity with `ConnectClientInfo()` instead of trusting the message
- Why `close_ocb` makes a dying client harmless
- Running the gate at a real-time priority and restarting clients with SLM

Prerequisites: QNX SDP 8.0, a QEMU or Raspberry Pi QSTI target, basic C.

## Create the resource manager
Duration: 10:00

(steps: dispatch_create → iofunc_func_init → iofunc_attr_init → resmgr_attach → dispatch loop; full listing from `src/gate/gate.c`, trimmed to one actuator)

## Accept or reject a proposal
Duration: 10:00

(io_write: resmgr_msgget, strict parsing, ConnectClientInfo → euid, rule function, _IO_SET_WRITE_NBYTES or return EACCES)

## Prove it: a client that lies
Duration: 5:00

(shell: write as an unprivileged user, claim to be "operator", get EACCES; read the decision log)

## Kill the client, keep the state
Duration: 5:00

(kill -9 a client holding the fd; cat the device; SLM config to restart it)

## Next steps
Duration: 1:00

Security policies (secpol) to restrict who may open the device at all; measuring your own gate's response under load.
