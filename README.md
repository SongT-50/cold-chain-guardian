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
| R1 | AI may not stop the compressor above 6.0 °C |
| R2 | AI may not start the compressor below 3.0 °C (freeze risk) |
| R3 | Compressor anti-short-cycle (minimum cycle time) |
| R4 | Fan may not run while the door is open |
| R5 | Rate limit per client uid |
| R6 | Only the operator uid may clear an alarm, and only when back in band |
| R7 | Labels `sensor`, `gate`, `operator` cannot be claimed from another uid |
| R8 | Only the sensor uid may feed readings (uid comes from the kernel via `ConnectClientInfo`, not from the message) |
| INV | Gate enforces 2–8 °C by itself: >8 °C forces cooling + alarm, <2 °C stops cooling, door open >60 s raises alarm |

## Build and run
- QNX SDP 8.0 (tested with patchset 8.0.6), target QEMU x86_64 (QSTI 0.5.0). Raspberry Pi 5: `-Vgcc_ntoaarch64le`.
- Windows host: `build.bat` → `build/gate`, `build/hello`.
- Run on target: `gate [-p prio] [-c min_cycle_s] [-l logfile] &`, then `sh tests/gate_scenario.sh`.

## Measurements
Only counts from our own software are reported (QNX Everywhere license §4.6(i)): no performance figures of QNX itself, no OS comparisons.

## License
MIT
