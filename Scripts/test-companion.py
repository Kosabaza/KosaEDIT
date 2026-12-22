#!/usr/bin/env python3
"""Explicit smoke tests for a disposable KosaEdit API 0.7 REHEARSAL server.

Requires the server to be started locally first. Never prints the access token.
Stops transport/REC and disarms the disposable project on completion or failure.
It does not start LTC, connect a switcher, or enable real hardware outputs.
"""
import argparse
import json
import socket
import time
from urllib.error import HTTPError
from urllib.request import Request, urlopen

parser = argparse.ArgumentParser()
parser.add_argument("--port", type=int, default=8088)
auth = parser.add_mutually_exclusive_group(required=True)
auth.add_argument("--token")
auth.add_argument("--token-file")
args = parser.parse_args()
if args.token_file:
    from pathlib import Path
    args.token = Path(args.token_file).read_text().strip()
base = f"http://127.0.0.1:{args.port}"
passed = 0


def request(path, payload=None, method=None, authenticate=True, content_type="application/json", raw=None):
    headers = {}
    if authenticate:
        headers["Authorization"] = "Bearer " + args.token
    if payload is not None or raw is not None:
        headers["Content-Type"] = content_type
    body = raw if raw is not None else None if payload is None else json.dumps(payload).encode()
    req = Request(base + path, data=body, headers=headers, method=method)
    try:
        with urlopen(req, timeout=3) as response:
            return response.status, response.read()
    except HTTPError as error:
        return error.code, error.read()


def state():
    code, body = request("/api/state")
    assert code == 200, f"state HTTP {code}"
    return json.loads(body)


def feedback():
    code, body = request("/api/feedback")
    assert code == 200, f"feedback HTTP {code}"
    return json.loads(body)


def check(name, condition):
    global passed
    assert condition, name
    passed += 1
    print("PASS " + name)


def command(payload, expected=202):
    code, body = request("/api/control", payload)
    assert code == expected, f"{payload.get('action')} HTTP {code}, expected {expected}: {body.decode()}"
    return json.loads(body)


def wait_for(predicate):
    for _ in range(40):
        current = state()
        if predicate(current):
            return current
        time.sleep(0.05)
    raise AssertionError("state did not confirm the requested change")


def raw_status(header, body=b""):
    """Only used after the disposable-Rehearsal identity guards below."""
    with socket.create_connection(("127.0.0.1", args.port), timeout=3) as connection:
        connection.settimeout(3)
        connection.sendall(header + body)
        response = b""
        while b"\r\n" not in response:
            chunk = connection.recv(4096)
            assert chunk, "raw HTTP request closed without a status"
            response += chunk
        return int(response.split(b" ", 2)[1])


initial = state()
assert initial.get("rehearsal") is True, "REFUSED: only Rehearsal outputs may be tested"
assert initial.get("show") == "KosaEdit · Concert rehearsal", "REFUSED: load a disposable demo show"
assert len(initial.get("setlist", [])) == 2, "REFUSED: expected the untouched two-song demo structure"
assert initial.get("apiVersion") == "0.7", "REFUSED: this smoke test requires API 0.7"
first_song, second_song = initial["setlist"]
try:
    command({"action": "disarm"})
    command({"action": "record-stop"})
    command({"action": "ltc-stop"})
    command({"action": "stop"})
    command({"action": "select-song", "songID": first_song["id"]})
    command({"action": "seek", "timecode": "01:00:00:00"})
    wait_for(lambda s: s["sceneID"] == first_song["id"] and s["frame"] == 90000)
    check("authenticated state exposes raw LTC, markers and route arrays", all(k in state() for k in ["receivedTimecode", "ltcMonitoring", "ltcSignalPresent", "markers"]) and all("routesUsed" in x and "plannedRoutes" in x for x in state()["sources"]))
    check("state exposes output ownership and capture recorder status", all(k in state() for k in ["outputs", "allowMacros", "captureRecording"]) and all(k in state()["captureRecording"] for k in ["phase", "seconds", "videoFrames", "audioFrames"]))
    check("unowned AUX is monitor-only", command({"action":"camera","argument":4,"route":"aux","index":1},409)["accepted"] is False)
    check("unowned M/E is monitor-only", command({"action":"camera","argument":4,"route":"program","index":2},409)["accepted"] is False)
    check("disabled macro is rejected", command({"action":"macro","argument":0},409)["accepted"] is False)
    check("missing token is rejected", request("/api/state", authenticate=False)[0] == 401)
    check("feedback endpoint requires authentication", request("/api/feedback", authenticate=False)[0] == 401)
    check("feedback endpoint rejects writes", request("/api/feedback", method="POST")[0] == 405)
    f = feedback()
    check("feedback exposes typed flags and publication timestamp", f.get("feedbackVersion") == 1 and isinstance(f.get("armed"), bool) and f.get("publishedAt", 0) > 0)
    time.sleep(0.3)
    check("feedback publication continues with stopped timecode", feedback()["publishedAt"] > f["publishedAt"])
    code, body = request("/api/capabilities")
    check("capabilities publish all 35 actions", code == 200 and len(json.loads(body)["actions"]) == 35)
    capabilities = json.loads(body)
    check("capabilities advertise a 2 MiB request envelope and 64 KiB header budget", capabilities.get("maximumRequestBytes") == 2_097_152 and capabilities.get("maximumHeaderBytes") == 65_536)
    check("feedback exposes transport, cue, marker and audio state", all(k in feedback() for k in ["playbackSpeed", "cues", "markers", "cameraChoices", "referenceMedia", "audioOutputs"]))
    metadata_state = state()
    context = {key: metadata_state[key] for key in ["projectID", "documentSessionID"]}
    check("feedback exposes document identity editing permission and selection count", all(feedback().get(key) == metadata_state[key] for key in ["projectID", "documentSessionID", "editingAllowed", "projectLocked", "selectedCueID", "selectedCueCount"]) and metadata_state["editingAllowed"] is True)
    metadata_cue = metadata_state["cues"][0]
    edit = {"action": "edit-cue", **context, "cueID": metadata_cue["id"], "title": 'Companion "wide" · Żółć', "notes": "Hold\nSlow push", "expectedTitle": metadata_cue["title"], "expectedNotes": metadata_cue["notes"]}
    command(edit)
    wait_for(lambda s: next(c for c in s["cues"] if c["id"] == metadata_cue["id"])["notes"] == "Hold\nSlow push")
    current_cue = next(c for c in state()["cues"] if c["id"] == metadata_cue["id"])
    check("atomic cue metadata preserves camera timecode route and transport", current_cue["title"] == edit["title"] and all(current_cue[key] == metadata_cue[key] for key in ["frame", "camera", "route"]) and state()["frame"] == 90000 and state()["running"] is False)
    check("stale cue text returns conflict", command(edit, 409)["accepted"] is False)
    check("stale document session returns conflict", command({**edit, "documentSessionID": "00000000-0000-0000-0000-000000000000"}, 409)["accepted"] is False)
    command({**edit, "title": metadata_cue["title"], "notes": metadata_cue["notes"], "expectedTitle": edit["title"], "expectedNotes": edit["notes"]})
    description_state = state()
    favorite = description_state["descriptionFavorites"][0]
    check("description favorite feedback omits full template text", "text" not in favorite and favorite["slot"] == 1 and favorite["cameraIDs"] == [1])
    check("description queue feedback exposes bounded project completion counts", all(key in feedback()["descriptionQueue"] for key in ["remaining", "completed", "total", "progress"]))
    favorite_edit = {"action": "apply-description-favorite", **context, "cueID": metadata_cue["id"], "favoriteID": favorite["id"], "expectedNotes": metadata_cue["notes"]}
    command(favorite_edit)
    favorite_state = wait_for(lambda s: next(c for c in s["cues"] if c["id"] == metadata_cue["id"])["notes"] == "Favorite slow push")
    check("camera favorite applies without moving the playhead", favorite_state["frame"] == 90000 and favorite_state["running"] is False)
    check("favorite rejects stale notes comparison", command(favorite_edit, 409)["accepted"] is False)
    command({"action": "edit-cue", **context, "cueID": metadata_cue["id"], "notes": metadata_cue["notes"], "expectedNotes": "Favorite slow push"})
    wait_for(lambda s: next(c for c in s["cues"] if c["id"] == metadata_cue["id"])["notes"] == metadata_cue["notes"])
    review = {"action": "description-review", **context, "cueID": metadata_cue["id"], "review": True, "expectedReview": False}
    command(review)
    wait_for(lambda s: next(c for c in s["cues"] if c["id"] == metadata_cue["id"])["needsReview"] is True)
    check("review flag rejects stale comparison", command(review, 409)["accepted"] is False)
    selection = state()["selectedCueID"] or None
    queue_request = {"action": "description-queue", **context, "direction": "next", "expectedSelectedCueID": selection}
    command(queue_request)
    selected = wait_for(lambda s: bool(s["selectedCueID"]))
    check("description queue selects a cue without seeking or starting playback", selected["frame"] == 90000 and selected["running"] is False and selected["selectedCue"]["id"] == selected["selectedCueID"])
    if selected["selectedCueID"] != selection:
        check("queue rejects stale selection", command(queue_request, 409)["accepted"] is False)
    command({**review, "review": False, "expectedReview": True})
    wait_for(lambda s: next(c for c in s["cues"] if c["id"] == metadata_cue["id"])["needsReview"] is False)
    # One-byte controls take six bytes each when JSON escaped. Four full fields
    # (new + expected title/notes) are the worst valid metadata envelope.
    large_title, large_notes = "\x00" * 65_536, "\x01" * 65_536
    large_edit = {**edit, "title": large_title, "notes": large_notes, "expectedTitle": metadata_cue["title"], "expectedNotes": metadata_cue["notes"]}
    command(large_edit)
    large_state = wait_for(lambda s: next(c for c in s["cues"] if c["id"] == metadata_cue["id"])["notes"] == large_notes)
    large_cue = next(c for c in large_state["cues"] if c["id"] == metadata_cue["id"])
    check("full-size escaped cue name and description pass authenticated HTTP without altering timing", large_cue["title"] == large_title and all(large_cue[key] == metadata_cue[key] for key in ["frame", "camera", "route"]))
    replacement_title, replacement_notes = "\x02" * 65_536, "\x03" * 65_536
    replacement = {**large_edit, "title": replacement_title, "notes": replacement_notes, "expectedTitle": large_title, "expectedNotes": large_notes}
    check("four maximally escaped text fields fit the advertised request budget", 1_500_000 < len(json.dumps(replacement).encode()) < capabilities["maximumRequestBytes"] - capabilities["maximumHeaderBytes"])
    command(replacement)
    replace_state = wait_for(lambda s: next(c for c in s["cues"] if c["id"] == metadata_cue["id"])["notes"] == replacement_notes)
    check("full-size existing metadata can be atomically replaced through Companion API", next(c for c in replace_state["cues"] if c["id"] == metadata_cue["id"])["title"] == replacement_title)
    command({**replacement, "title": "", "notes": "", "expectedTitle": replacement_title, "expectedNotes": replacement_notes})
    cleared = wait_for(lambda s: next(c for c in s["cues"] if c["id"] == metadata_cue["id"])["notes"] == "")
    check("large expected metadata can be cleared without stranding an uneditable cue", next(c for c in cleared["cues"] if c["id"] == metadata_cue["id"])["title"] == "")
    command({**edit, "title": metadata_cue["title"], "notes": metadata_cue["notes"], "expectedTitle": "", "expectedNotes": ""})
    raw_prefix = b"POST /api/control HTTP/1.1\r\nHost: localhost\r\nAuthorization: Bearer " + args.token.encode() + b"\r\nContent-Type: application/json\r\n"
    check("oversize declared request body rejects with 413 before receiving it", raw_status(raw_prefix + b"Content-Length: 2097153\r\n\r\n") == 413)
    oversized_header = raw_prefix + b"X-Large: " + b"a" * 65_536
    check("complete headers retain the 64 KiB limit even with incomplete UTF8 body", raw_status(oversized_header + b"\r\nContent-Length: 2\r\n\r\n", b"\xc5") == 413)
    check("incomplete headers reject at 64 KiB without waiting for the 2 MiB body budget", raw_status(oversized_header) == 413)
    check("duplicate Content-Length remains invalid", raw_status(raw_prefix + b"Content-Length: 0\r\nContent-Length: 0\r\n\r\n") == 400)
    check("chunked HTTP requests remain rejected", raw_status(raw_prefix + b"Transfer-Encoding: chunked\r\n\r\n") == 400)
    check("unpaired cue metadata is rejected before dispatch", command({"action": "edit-cue", **context, "cueID": metadata_cue["id"], "notes": "No expected value"}, 400)["accepted"] is False)
    original_default = metadata_state["sources"][0]["defaultShotTitle"]
    default_edit = {"action": "camera-default-title", **context, "sourceID": 1, "title": "REC wide", "expectedTitle": original_default}
    command(default_edit)
    wait_for(lambda s: s["sources"][0]["defaultShotTitle"] == "REC wide")
    check("camera REC naming is exposed in Companion feedback", feedback()["sources"][0]["defaultShotTitle"] == "REC wide")
    check("camera default stale expected value returns conflict", command(default_edit, 409)["accepted"] is False)
    command({**default_edit, "title": original_default, "expectedTitle": "REC wide"})
    command({"action": "navigate", "direction": "next-frame"})
    wait_for(lambda s: s["frame"] == 90001)
    command({"action": "navigate", "direction": "previous-frame"})
    wait_for(lambda s: s["frame"] == 90000)
    check("remote frame navigation steps in both directions", True)
    next_cut = min(c["frame"] for c in state()["cues"] if c["frame"] > 90000)
    command({"action": "navigate", "direction": "next-cut", "wholeSetlist": False})
    wait_for(lambda s: s["frame"] == next_cut)
    command({"action": "navigate", "direction": "previous-cut", "wholeSetlist": False})
    wait_for(lambda s: s["frame"] == 90000)
    check("remote cut navigation uses enabled timeline cuts", True)
    original_names = {x["id"]: x["name"] for x in state()["sources"]}
    command({"action":"rename-camera", "sourceID":1, "name":'  Wide "stage" · Żółć  '})
    wait_for(lambda s: s["sources"][0]["name"] == 'Wide "stage" · Żółć')
    check("single Companion camera name preserves quotes and Polish text", state()["sources"][0]["inputID"] == initial["sources"][0]["inputID"])
    command({"action":"sync-camera-names", "names":[{"sourceID":1,"name":"Companion wide"},{"sourceID":2,"name":"Companion vocal"}]})
    wait_for(lambda s: s["sources"][0]["name"] == "Companion wide" and s["sources"][1]["name"] == "Companion vocal")
    check("bulk name synchronization reaches application and feedback", feedback()["sources"][0]["name"] == "Companion wide")
    command({"action":"sync-camera-names", "names":[{"sourceID":1,"name":"Must not apply"},{"sourceID":2147483647,"name":"Missing"}]},400)
    check("invalid bulk mapping leaves every camera unchanged", state()["sources"][0]["name"] == "Companion wide")
    check("duplicate bulk camera IDs rejected", command({"action":"sync-camera-names", "names":[{"sourceID":1,"name":"A"},{"sourceID":1,"name":"B"}]},400)["accepted"] is False)
    command({"action":"sync-camera-names", "names":[{"sourceID":key,"name":value} for key,value in original_names.items()]})
    command({"action":"audio-volume", "volume":0.35})
    command({"action":"audio-mute", "muted":False})
    command({"action":"audio-output", "uid":""})
    wait_for(lambda s: s["referenceMedia"]["volume"] == 0.35 and s["referenceMedia"]["muted"] is False)
    check("reference audio gain mute and system output are explicit settings", state()["referenceMedia"]["outputUID"] == "")
    check("unavailable audio output returns conflict", command({"action":"audio-output", "uid":"missing-private-test-output"},409)["accepted"] is False)
    check("out of range gain and zero speed rejected", command({"action":"audio-volume", "volume":1.1},400)["accepted"] is False and command({"action":"playback-speed", "speed":0},400)["accepted"] is False)
    command({"action":"audio-mute", "muted":True})
    command({"action":"capture-record-stop"})
    check("capture stop is idempotent when no recorder is active", state()["captureRecording"]["phase"] == "idle")
    check("wrong control method is rejected", request("/api/control", method="PUT")[0] == 405)
    check("wrong state method is rejected", request("/api/state", method="POST")[0] == 405)
    check("wrong POST content type is rejected", request("/api/control", raw=b'{"action":"arm"}', content_type="text/plain")[0] == 415)
    check("malformed JSON is rejected", request("/api/control", raw=b'{"action":')[0] == 400)
    check("JSON arrays are rejected", request("/api/control", raw=b'[]')[0] == 400)
    check("missing camera argument is rejected", command({"action": "camera"}, 400)["accepted"] is False)
    check("boolean camera argument is rejected", command({"action": "camera", "argument": True}, 400)["accepted"] is False)
    check("fractional camera argument is rejected", command({"action": "camera", "argument": 2.5}, 400)["accepted"] is False)
    check("nonexistent camera is rejected by application", command({"action": "camera", "argument": 2147483647}, 400)["accepted"] is False)
    check("unexpected command fields are rejected", command({"action": "arm", "argument": 1}, 400)["accepted"] is False)
    check("unsupported output is rejected by application", command({"action": "camera", "argument": 4, "route": "aux", "index": 64}, 400)["accepted"] is False)
    command({"action": "camera", "argument": 4})
    wait_for(lambda s: s["onAir"] == 4)
    check("Program route sends a virtual CUT", True)
    command({"action": "camera", "argument": 4, "route": "preview", "index": 1})
    wait_for(lambda s: "PREVIEW · M/E 1" in next(x for x in s["sources"] if x["id"] == 4)["routesUsed"])
    check("same camera can simultaneously use Program and Preview", "PROGRAM · M/E 1" in next(x for x in state()["sources"] if x["id"] == 4)["routesUsed"])
    command({"action": "camera", "argument": 4, "route": "aux", "index": 2})
    wait_for(lambda s: "AUX 2" in next(x for x in s["sources"] if x["id"] == 4)["routesUsed"])
    check("same camera additionally uses AUX 2", True)
    check("Companion maps camera tally on simultaneous Program Preview AUX", len([o for o in feedback()["outputs"] if o.get("cameraID") == 4 and o["kind"] in ["program", "preview", "aux"]]) >= 3)
    code, _ = request("/api/control?action=camera&argument=3&route=preview&index=2")
    check("legacy authenticated GET retains route arguments", code == 202)
    wait_for(lambda s: "PREVIEW · M/E 2" in next(x for x in s["sources"] if x["id"] == 3)["routesUsed"])
    command({"action": "next-marker"})
    wait_for(lambda s: s["frame"] == 90750)
    check("next marker seeks to absolute frame", True)
    command({"action": "previous-marker"})
    wait_for(lambda s: s["frame"] == 90000)
    check("previous marker seeks to absolute frame", True)
    marker = next(x for x in state()["markers"] if x["frame"] == 90750)
    command({"action":"seek-marker", "markerID":marker["id"]})
    wait_for(lambda s: s["frame"] == 90750)
    check("marker UUID selects deterministic destination", True)
    cue = next(x for x in state()["cues"] if x["frame"] > 90750)
    command({"action":"seek-cue", "cueID":cue["id"]})
    wait_for(lambda s: s["frame"] == cue["frame"])
    check("cue UUID selects its song and destination", state()["sceneID"] == first_song["id"])
    check("unknown cue and marker reject without jumping", command({"action":"seek-cue", "cueID":"00000000-0000-0000-0000-000000000000"},400)["accepted"] is False and command({"action":"seek-marker", "markerID":"00000000-0000-0000-0000-000000000000"},400)["accepted"] is False)
    command({"action":"seek", "frame":90000})
    check("invalid frame-rate timecode is rejected", command({"action": "seek", "timecode": "01:00:00:25"}, 400)["accepted"] is False)
    command({"action": "select-song", "argument": 2})
    wait_for(lambda s: s["sceneID"] == second_song["id"])
    check("one-based setlist selection succeeds", True)
    command({"action": "previous"})
    wait_for(lambda s: s["sceneID"] == first_song["id"])
    check("previous song succeeds", True)
    check("missing setlist position is rejected", command({"action": "select-song", "argument": 99}, 400)["accepted"] is False)
    command({"action": "arm"})
    wait_for(lambda s: s["automation"] == "Armed")
    check("ARM dispatches automation", True)
    check("Companion ARM feedback follows observed state", feedback()["armed"] is True and feedback()["disarmed"] is False)
    check("armed edit permission is visible and enforced remotely", feedback()["editingAllowed"] is False and command(edit, 409)["accepted"] is False)
    command({"action":"rename-camera", "sourceID":1, "name":"ARM metadata name"})
    wait_for(lambda s: s["sources"][0]["name"] == "ARM metadata name")
    check("names synchronize while ARM without disarming", state()["automation"] == "Armed")
    command({"action":"rename-camera", "sourceID":1, "name":original_names[1]})
    for _ in range(8): command({"action":"shuttle", "key":"l"})
    wait_for(lambda s: s["playbackSpeed"] == 8 and s["running"] is True)
    check("Companion L accelerates armed internal clock to 8x", state()["automation"] == "Armed")
    command({"action":"shuttle", "key":"j"})
    wait_for(lambda s: s["playbackSpeed"] == 6)
    check("J decelerates accelerated forward playback one step", state()["running"] is True)
    command({"action":"shuttle", "key":"k"})
    wait_for(lambda s: s["running"] is False)
    check("K pauses while retaining ARM", state()["automation"] == "Armed")
    command({"action":"playback-speed", "speed":-8})
    command({"action":"play"})
    wait_for(lambda s: s["playbackSpeed"] == -8 and s["running"] is True)
    command({"action":"shuttle", "key":"l"})
    wait_for(lambda s: s["playbackSpeed"] == -6)
    check("L decelerates accelerated reverse playback one step", state()["automation"] == "Armed")
    command({"action":"shuttle", "key":"k"})
    command({"action":"playback-speed", "speed":1})
    command({"action":"seek", "frame":90130})
    wait_for(lambda s: s["automation"] != "Armed")
    check("remote seek retains operator-confirmation policy while armed", feedback()["paused"] is True)
    command({"action":"resume"})
    decision_state = wait_for(lambda s: len(s["cameraChoices"]) > 0)
    decision = decision_state["cameraChoices"][0]
    check("pending alternative decision has nonce and camera IDs", decision["primaryCamera"] == 2 and decision["alternativeCamera"] == 3)
    command({"action":"choose-camera", "requestID":decision["requestID"], "sourceID":4},400)
    command({"action":"choose-camera", "requestID":decision["requestID"], "sourceID":3})
    wait_for(lambda s: not s["cameraChoices"])
    check("Companion resolves the active alternative decision", True)
    check("expired alternative nonce never dispatches another decision", command({"action":"choose-camera", "requestID":decision["requestID"], "sourceID":3},409)["accepted"] is False)
    command({"action": "disarm"})
    wait_for(lambda s: s["automation"] == "Disarmed")
    check("DISARM dispatches automation", True)
    check("Companion DISARM feedback follows observed state", feedback()["disarmed"] is True and feedback()["armed"] is False)
    command({"action": "record-start"})
    wait_for(lambda s: s["recording"] is True)
    command({"action": "record-start"})
    check("repeated REC START remains recording", state()["recording"] is True)
    check("Companion recording feedback independent of capture recording", feedback()["recording"] is True and feedback()["captureRecording"]["active"] is False)
    check("seeking while REC is active is rejected", command({"action": "seek", "frame": 90000}, 409)["accepted"] is False)
    check("JKL and speed respect switch recording lock", command({"action":"shuttle", "key":"l"},409)["accepted"] is False and command({"action":"playback-speed", "speed":8},409)["accepted"] is False)
    check("changing song while REC is active is rejected", command({"action": "select-song", "argument": 2}, 409)["accepted"] is False)
    command({"action": "record-stop"})
    wait_for(lambda s: s["recording"] is False)
    command({"action": "record-stop"})
    check("repeated REC STOP remains stopped", state()["recording"] is False)
    code, page = request("/")
    check("updated bilingual operator page includes markers and route filters", code == 200 and b'raw-ltc' in page and b'cut-route' in page and b'Polski' in page)
finally:
    command({"action": "disarm"})
    command({"action": "record-stop"})
    command({"action": "ltc-stop"})
    command({"action": "stop"})
    command({"action": "select-song", "songID": first_song["id"]})
    command({"action": "seek", "timecode": "01:00:00:00"})
print(f"Companion API smoke: {passed} passed, 0 failed")
