# Cold-Chain Guardian — AI proposes, QNX disposes

A safety gate for vaccine and medicine refrigerators, built on **QNX 8.0**.
An AI predictor may *propose* actuator commands, but only a high-priority QNX
**resource manager** owns the compressor, fan and alarm. Every proposal is
accepted or rejected by deterministic rules and logged HACCP-style.

> Status: work in progress for the QNX Global Hackathon (Robotics & Medical).

## Evidence of QNX use
| QNX feature | Where |
|---|---|
| Resource manager owning `/dev/coldchain/actuator` (`resmgr_attach`, `iofunc_*`, `dispatch_*`) | `src/gate/gate.c` `main()`, `io_write()`, `io_read()` |
| Fail-safe on client close/death (`close_ocb`) | `src/gate/gate.c` `io_close_ocb()` |
| Client identity from the kernel (`ConnectClientInfo` → euid) | `src/gate/gate.c` `io_write()` |
| Real-time priority (`SCHED_FIFO`) for the gate | `src/gate/gate.c` `main()` |
| Native message passing (`ChannelCreate`) toolchain check | `src/tools/hello.c` |
| Runs on QNX 8.0 x86_64 (QEMU) — scenario output | `tests/last_run.txt` |

## Gate rules (v0)
| Rule | Meaning |
|---|---|
| R1 | No client may stop the compressor above 5.0 °C (thermostat cut-in), even as a no-op |
| R2 | AI may not start the compressor below 3.0 °C (freeze risk) |
| R3 | Compressor anti-short-cycle (minimum cycle time) |
| R4 | Fan may not run while the door is open |
| R5 | Rate limit per client uid |
| R6 | Only the operator uid may clear an alarm, and only when back in band |
| R7 | Labels `sensor`, `gate`, `operator` cannot be claimed from another uid |
| R8 | Only the sensor uid may feed readings (uid comes from the kernel via `ConnectClientInfo`, not from the message) |
| INV | Gate enforces 2–8 °C by itself: >8 °C forces cooling + alarm, <2 °C stops cooling, door open >60 s raises alarm |

## Operator dashboard
`src/dashboard/server.py` runs on QNX under the operator uid (SLM) and serves an English console on port 8080: live temperature against the 2–8 °C band, actuator state, the gate's HACCP decision log, and the only "Clear alarm" button in the system.

![dashboard](docs/screens/dashboard_fault_ai_blocked.jpg)

## Build and run
- QNX SDP 8.0 (tested with patchset 8.0.6), target QEMU x86_64 (QSTI 0.5.0). Raspberry Pi 5: `-Vgcc_ntoaarch64le`.
- Windows host: `build.bat` → `build/gate`, `build/hello`.
- Run on target: `gate [-p prio] [-c min_cycle_s] [-l logfile] &`, then `sh tests/gate_scenario.sh`.

## Measurements (QNX 8.0 x86_64 in QEMU, synthetic fridge data — 2026-12-08)
Only counts from our own software are reported (QNX Everywhere license §4.6(i)): no performance figures of QNX itself, no OS comparisons.

| Test | Result | Reproduce |
|---|---|---|
| Conformance grid: every state × every AI command, labelled by a spec oracle independent of `gate.c` | **171 harmful → 0 accepted**; 45 of 405 harmless commands refused (conservative: the AI can never touch "alarm off") | `tests/conformance_run.sh` |
| Fuzz: 1,000 random / malformed lines from the AI uid | **0 malformed accepted**, gate alive | same |
| Poisoned AI in the running system (3 runs, normal / door open / compressor fault, 63 proposals, 43 harmful) | **0 harmful accepted** | `tests/system_run.sh`, `predictor.py --mode poison` |
| Controller + AI killed with SIGKILL under SLM | **both restarted < 4 s, actuator state unchanged** | `tests/slm_probe_run.sh` |
| Gate decision round-trip seen by a client (2,000 proposals, 1 ms deadline) | **1998/2000** idle, **1998/2000** with 4 cores busy (VM on a laptop; jitter from the host) | same |
| Compressor degraded to 15 % (synthetic) | AI warned **~11 simulated minutes** before the temperature crossed 8 °C; the fridge stayed in 2–8 °C before the fault | `tests/system_run.sh` |

| AI early warning, offline evaluation (6 scenarios × 20 seeds, incl. whole-degree readings like the micro:bit) | **0 false warnings in 120 runs** (1/120 at whole-degree resolution); severe compressor fault **20/20 warned, 11–14 simulated min ahead**; a door left open is not predictable — the gate's own 60 s door alarm covers it | `tests/eval_forecaster.py` |

Test rigs: a real household refrigerator (micro:bit probe, temperature + door from the fridge lamp), an ice-pack cooler box for real excursions, and a first-order thermal model for repeatable fault scenarios. Actuators (relay, motor, buzzer) run on the Pi's 5 V side.

### Separation of duties
- **Acute events** (door left open, temperature out of band) → deterministic gate rules, no AI needed.
- **Slow faults** (a degrading compressor) → the AI advisor learns this fridge's cooling rate and warns early; it can raise an alarm, never silence one.

## License
MIT
