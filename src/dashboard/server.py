#!/usr/bin/env python3
"""Operator dashboard for Cold-Chain Guardian (runs ON QNX, stdlib only).

Runs under the OPERATOR uid: the gate lets only that uid clear an alarm.
Serves one page (English) + a small JSON API:
  GET  /api/state   -> actuator state from /dev/coldchain/actuator
  GET  /api/log     -> last gate decisions (HACCP-style CSV, parsed)
  GET  /api/llm     -> last on-device LLM proposals (what it read, what it said, the gate's decision)
  POST /api/clear   -> PROPOSE operator ALARM 0   (gate still checks temp is in band)
  POST /api/door?v=0|1, /api/fault?v=0.15|1.0 -> demo controls (synthetic sensor only)
Operator actions (clear alarm, demo controls) need the operator token: a random value
the server writes to ~/.ccg_operator_token (readable by the operator account only) and
prints once at start. Reading state is open; changing anything is not.
Usage: server.py [--port 8080]
"""
import argparse, json, os, time, secrets, hmac, threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

DEV = "/dev/coldchain/actuator"; LOG = "/tmp/coldchain_gate.csv"
HIST = []  # (t, temp)

def read_state():
    try:
        with open(DEV) as f: s = f.read()
        return {k: float(v) for k, v in (p.split("=") for p in s.split() if "=" in p)}
    except OSError: return None

def read_log(n=40):
    try:
        with open(LOG) as f: lines = f.readlines()[-400:]
    except OSError: return []
    out = []
    for ln in lines:
        p = ln.strip().split(",")
        if len(p) < 7 or p[4] == "SENSOR": continue
        out.append({"t": float(p[0]), "src": p[2], "cmd": p[3], "verdict": p[4], "rule": p[5], "temp": p[6].split("=")[-1]})
    return out[-n:]

LLM_OUT = "/tmp/ccg/llm.jsonl"

def read_llm(n=8):
    """Last LLM advisor records, each joined with the gate's own log line (rule) for that proposal."""
    try:
        with open(LLM_OUT) as f: recs = [json.loads(l) for l in f.readlines()[-n:] if l.strip()]
    except (OSError, ValueError): return []
    gate = [e for e in read_log(400) if e["src"] == "llm"]
    for r in recs:
        r["rule"] = r["decision"] = "-"
        if r["llm"].get("action") == "NONE": r["decision"] = "no proposal"; continue
        near = [e for e in gate if abs(e["t"] - r["t"]) < 3]
        if near: e = min(near, key=lambda e: abs(e["t"] - r["t"])); r["decision"], r["rule"] = e["verdict"], e["rule"]
    return recs

def propose(line):
    try:
        fd = os.open(DEV, os.O_WRONLY)
        try: os.write(fd, line.encode()); return True
        finally: os.close(fd)
    except OSError: return False

PAGE = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "index.html"), encoding="utf-8").read()

TOKEN = secrets.token_hex(8)

def write_token():
    # Under SLM the process gets the operator uid but may keep root's HOME: fall back to a per-uid file.
    p = os.environ.get("CCG_TOKEN_FILE") or os.path.expanduser("~/.ccg_operator_token")
    try:
        fd = os.open(p, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    except OSError:
        p = f"/tmp/.ccg_operator_token_{os.getuid()}"
        fd = os.open(p, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f: f.write(TOKEN + "\n")
    print(f"operator token: {TOKEN}  (also in {p})", flush=True)

class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def send(self, code, body, ctype="application/json"):
        b = body.encode() if isinstance(body, str) else body
        self.send_response(code); self.send_header("Content-Type", ctype); self.send_header("Content-Length", str(len(b)))
        self.send_header("Cache-Control", "no-store"); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        u = urlparse(self.path)
        if u.path == "/": return self.send(200, PAGE, "text/html; charset=utf-8")
        if u.path == "/api/state":
            return self.send(200, json.dumps({"state": read_state(), "hist": HIST[-450:]}))
        if u.path == "/api/log": return self.send(200, json.dumps(read_log()))
        if u.path == "/api/llm": return self.send(200, json.dumps(read_llm()))
        self.send(404, "{}")
    def do_POST(self):
        u = urlparse(self.path); q = parse_qs(u.query)
        if not hmac.compare_digest(self.headers.get("X-Operator-Token", ""), TOKEN):
            return self.send(403, json.dumps({"error": "operator token required"}))
        if u.path == "/api/clear": return self.send(200, json.dumps({"accepted": propose("PROPOSE operator ALARM 0\n")}))
        if u.path in ("/api/door", "/api/fault"):
            v = q.get("v", ["0"])[0]
            if u.path == "/api/door" and v not in ("0", "1"): return self.send(400, "{}")
            if u.path == "/api/fault":
                try: fv = float(v); assert 0.0 < fv <= 1.0
                except Exception: return self.send(400, "{}")
            with open("/tmp/coldchain_" + u.path.split("/")[-1], "w") as f: f.write(v + "\n")
            return self.send(200, json.dumps({"ok": True}))
        self.send(404, "{}")

if __name__ == "__main__":
    ap = argparse.ArgumentParser(); ap.add_argument("--port", type=int, default=8080); a = ap.parse_args()
    write_token()
    def sample():   # temperature history for the chart, independent of whether a browser is open
        while True:
            st = read_state()
            if st: HIST.append((time.time(), st["temp"])); del HIST[:-900]
            time.sleep(2)
    threading.Thread(target=sample, daemon=True).start()
    ThreadingHTTPServer(("0.0.0.0", a.port), H).serve_forever()
