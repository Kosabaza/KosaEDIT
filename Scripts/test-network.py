#!/usr/bin/env python3
"""Smoke-test an explicitly started REHEARSAL server. Token is never printed."""
import argparse
import json
import socket
import struct
import time
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

parser = argparse.ArgumentParser()
parser.add_argument("--port", type=int, default=8088)
parser.add_argument("--osc-port", type=int, default=9000)
parser.add_argument("--token", required=True)
args = parser.parse_args()
base = f"http://127.0.0.1:{args.port}"
query = urlencode({"token": args.token})

def request(path, payload=None):
    req = Request(base + path, data=None if payload is None else json.dumps(payload).encode(), headers={"Content-Type": "application/json"})
    try:
        with urlopen(req, timeout=3) as response:
            return response.status, response.read()
    except HTTPError as error:
        return error.code, error.read()

def state():
    code, body = request("/api/state?" + query)
    assert code == 200, f"state HTTP {code}"
    return json.loads(body)

def wait_for(key, value):
    for _ in range(20):
        if state().get(key) == value:
            return
        time.sleep(0.05)
    raise AssertionError(f"state did not reach {key}={value}")

initial = state()
assert initial.get("rehearsal") is True, "REFUSED: only rehearsal outputs may be tested"
assert initial.get("show") == "KosaEdit · Concert rehearsal", "REFUSED: load the disposable demo show"
print("PASS authenticated state returns rehearsal demo")
assert request("/api/state")[0] == 401
print("PASS missing token is rejected with 401")
code, page = request("/?" + query)
assert code == 200 and b"KosaEdit" in page and b"/api/state" in page
print("PASS packaged operator HTML is served")
assert request("/api/control?" + query, {"action": "camera", "argument": 4})[0] == 202
wait_for("onAir", 4)
print("PASS HTTP camera selection reaches virtual Program")
assert request("/api/control?" + query, {"action": "arm"})[0] == 202
wait_for("automation", "Armed")
print("PASS HTTP arm reaches armed state")
assert request("/api/control?" + query, {"action": "disarm"})[0] == 202
wait_for("automation", "Disarmed")
print("PASS HTTP disarm reaches disarmed state")

def osc_string(value):
    result = value.encode() + b"\0"
    return result + b"\0" * (-len(result) % 4)

packet = osc_string("/kosa/camera") + osc_string(",si") + osc_string(args.token) + struct.pack(">i", 5)
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as udp:
    udp.sendto(packet, ("127.0.0.1", args.osc_port))
wait_for("onAir", 5)
print("PASS OSC selects virtual Program using token and integer argument")
assert request("/api/control?" + query, {"action": "unknown"})[0] == 400
print("PASS unknown control action is rejected with 400")
print("Network smoke: 8 passed, 0 failed")
