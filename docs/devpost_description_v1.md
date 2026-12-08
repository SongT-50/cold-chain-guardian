# Cold-Chain Guardian — AI proposes, QNX disposes

## Inspiration
Vaccines and many medicines must stay between 2 and 8 °C. A systematic review in *Vaccine* (Matthias et al., 2007) found that "Between 14% and 35% of refrigerators or transport shipments were found to have exposed vaccine to freezing temperatures". Remote monitors exist, but they only send a message: a field study of vaccine refrigerators in Haiti (Cavallaro et al., 2017) reported that "the lack of response to documented excursions has been common".

At the same time, everyone wants to put AI into devices like these. We asked: how do you let an AI help a medical refrigerator **without ever letting it put the contents at risk**?

## What it does
Cold-Chain Guardian is a safety gate for vaccine and medicine refrigerators, running on **QNX 8.0** (Raspberry Pi 5 and QEMU).

- An **AI advisor** learns this fridge's own cooling rate online and warns before a slow fault (a degrading compressor) pushes the temperature out of band. It may *propose* actions.
- A **controller** (a plain thermostat) also only proposes.
- The **gate** — a high-priority QNX resource manager — is the **only owner of the compressor, fan and alarm**. It accepts or rejects every proposal with deterministic rules, using the client identity the QNX kernel reports, and logs every decision HACCP-style.
- An **operator console** shows the temperature, actuator state and the gate's decision log; only the operator account can clear an alarm, and only once the fridge is back in band.

Acute events (door left open, out of band) are handled by deterministic gate rules. Slow faults are where the AI earns its place. The AI can raise an alarm; it can never silence one.

## How we built it — Evidence of QNX use
| QNX feature | Where |
|---|---|
| Resource manager owning `/dev/coldchain/actuator` (`resmgr_attach`, `iofunc_*`, `dispatch_*`) | `src/gate/gate.c` |
| Client identity from the kernel (`ConnectClientInfo` → euid) — no label spoofing | `src/gate/gate.c` `io_write()` |
| Fail-safe on client death (`close_ocb`): state belongs to the gate | `src/gate/gate.c` |
| `SCHED_FIFO` priority for the gate; simulated AI load at lower priority | `src/gate/gate.c`, `src/tools/cpuhog.c` |
| **SLM** launches every component under its own uid and restarts it on abnormal exit | `config/cold_chain_slm.xml` |
| Real sensor over USB serial (`devc-serusb`) from a micro:bit inside a real fridge | `src/sensor/sensor_serial.c`, `microbit/` |
| GPIO actuators via QNX `rpi_gpio` (LED = compressor, motor = fan, buzzer = alarm) | `src/actuator/actuator_gpio.py`, `docs/wiring.md` |

Design lineage: this is the Simplex architecture (Sha, IEEE Software 2001) applied to AI commands — an unverified, clever component next to a simple, verified safety core. Unlike LLM guardrails that still trust a model (e.g. RoboGuard), **there is no model inside our gate**.

## Measurements (our own software only — QNX Everywhere license §4.6(i))
| Test | Result |
|---|---|
| Conformance grid: every state × every AI command, labelled by an oracle written from the spec, not from the gate | **171 harmful → 0 accepted** (45 of 405 harmless refused — conservative by design) |
| Fuzz: 1,000 random/malformed lines | **0 malformed accepted**, gate alive |
| Poisoned AI live (normal / door open / compressor fault) | **43 harmful proposals → 0 accepted** |
| SIGKILL controller + AI under SLM | **both restarted < 4 s, actuator state unchanged** |
| Gate decision round-trip, 2,000 proposals, 1 ms deadline | **1998/2000** idle and with 4 cores busy (QEMU on a laptop) |
| AI early warning, 6 scenarios × 20 runs | **0 false warnings in 120 runs**; severe compressor fault **20/20 warned 11–14 min ahead** (simulated) |
| Real household fridge, micro:bit probe (first test) | 23 → 4 °C in 8 min; both 10 s door openings detected from the fridge lamp |

## Challenges we ran into
Our own tests found and fixed real flaws: an AI could spoof a sensor reading or claim to be the operator (fixed with kernel-reported identity); equipment-protection rules blocked cooling restarts (product safety now outranks them); a "no-op" check let a harmful repeat through in a live run (rules now run first); the forecaster could not separate heat leak from cooling when the compressor never cycled (it now keeps the learned leak rate).

## Accomplishments we're proud of
A safety argument that does not depend on the AI being right — and numbers to back it.

## What we learned
Determinism is not a speed claim; it is the guarantee that the safe path is always there, even while the AI is busy or dead.

## What's next
Longer real-fridge runs, security policies (`secpol`) so only the gate can open the actuator device, and a field trial with a pharmacy refrigerator.

## Built and tested
- **On a real refrigerator:** a micro:bit on the shelf streams temperature and detects every door opening from the fridge lamp (first run: 23 → 4 °C in 8 minutes, both 10-second openings caught at the exact times).
- **Real excursions on demand:** an ice-pack cooler box serves as the vaccine-refrigerator rig — opening it produces a genuine temperature rise that the AI forecasts and the gate alarms on.
- **Physical outputs:** the gate drives a relay (compressor), a motor (fan) and a buzzer (alarm) on the Raspberry Pi's 5 V side, the same switching element a refrigerator controller uses.
- **Synthetic fault library:** a first-order thermal model reproduces compressor degradation and long door openings for repeatable tests (120 runs).
