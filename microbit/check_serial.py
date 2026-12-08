#!/usr/bin/env python3
"""Find the micro:bit COM port and print 10 lines of the CCG stream (needs: pip install pyserial)."""
import sys, serial, serial.tools.list_ports
ports = [p for p in serial.tools.list_ports.comports() if (p.vid == 0x0D28) or "mbed" in (p.description or "").lower() or "micro:bit" in (p.description or "").lower()]
if not ports: sys.exit("micro:bit not found. Ports: " + ", ".join(p.device + " " + (p.description or "") for p in serial.tools.list_ports.comports()))
with serial.Serial(ports[0].device, 115200, timeout=3) as s:
    print("port", ports[0].device)
    for _ in range(10): print(s.readline().decode(errors="replace").strip())
