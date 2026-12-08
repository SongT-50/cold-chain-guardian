# micro:bit fridge probe

1. Open https://makecode.microbit.org → New Project → JavaScript tab → paste `fridge_probe.js` → Download.
2. Plug the micro:bit into the laptop; drag the downloaded `.hex` onto the MICROBIT drive.
3. Put the micro:bit on a fridge shelf, the USB cable through the door seal (flat cable works on most fridges).
4. Check the stream on the laptop: `python microbit/check_serial.py` (finds the COM port, prints 10 lines).
5. On QNX (Raspberry Pi): `sensor_serial -d /dev/serusb1` replaces `sensor_sim`.

Notes
- `input.temperature()` is the chip temperature (whole degrees, reads a bit warm). One-time calibration: leave it 30 min in the fridge next to a kitchen thermometer, set the offset with `-o`.
- Door detection uses the fridge lamp; threshold set with `-l` (default 40).
- This is a household fridge, not a vaccine refrigerator. The video says so.

## Overnight logger (no cable) — `microbit-ccg-fridge-logger.hex`
- Same serial stream as above, plus an on-board flash log (temp, light, door) every 30 s and on every door change.
- Runs from the kit's AA battery box (JST socket on the top edge). The centre LED blinks once a second = running.
- Button A shows the temperature. Buttons A+B together ERASE the log.
- Read the log: plug into a computer, open `MY_DATA.HTM` on the MICROBIT drive (or copy `MY_DATA.HTM` to `microbit/data/`).
