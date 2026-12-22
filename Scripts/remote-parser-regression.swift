import Foundation

@main
enum RemoteParserRegression {
    static func main() {
        func string(_ value: String) -> Data {
            var result = Data(value.utf8); result.append(0)
            while result.count % 4 != 0 { result.append(0) }
            return result
        }
        func packet(_ action: String, argument: Int32? = nil, tags: String? = nil) -> Data {
            var result = string("/kosa/" + action)
            result.append(string(tags ?? (argument == nil ? ",s" : ",si")))
            result.append(string("disposable-test-token"))
            if let argument { var value = argument.bigEndian; withUnsafeBytes(of: &value) { result.append(contentsOf: $0) } }
            return result
        }
        func feedback(_ state: [String: Any]) -> [String: Any] {
            let data = try! JSONSerialization.data(withJSONObject: state)
            return (try! JSONSerialization.jsonObject(with: CompanionFeedback.encode(state: data))) as! [String: Any]
        }
        let tests: [(String, () -> Bool)] = [
            ("OSC ARM token string", { let value = OSCReceiver.parse(packet("arm")); return value?.action == "arm" && value?.token == "disposable-test-token" && value?.argument == nil }),
            ("OSC camera integer", { OSCReceiver.parse(packet("camera", argument: 5))?.argument == 5 }),
            ("OSC macro zero-based integer", { OSCReceiver.parse(packet("macro", argument: 0))?.argument == 0 }),
            ("OSC next song remains compatible", { OSCReceiver.parse(packet("next"))?.action == "next" }),
            ("OSC missing camera integer rejected", { OSCReceiver.parse(packet("camera")) == nil }),
            ("OSC negative camera rejected", { OSCReceiver.parse(packet("camera", argument: -1)) == nil }),
            ("OSC ARM with unexpected argument rejected", { OSCReceiver.parse(packet("arm", argument: 1)) == nil }),
            ("OSC unsupported action rejected", { OSCReceiver.parse(packet("wrong-action")) == nil }),
            ("OSC float tag rejected", { OSCReceiver.parse(packet("camera", argument: 5, tags: ",sf")) == nil }),
            ("OSC trailing bytes rejected", { var value = packet("arm"); value.append(contentsOf: [0,0,0,0]); return OSCReceiver.parse(value) == nil }),
            ("OSC truncated padding rejected", { var value = packet("arm"); value.removeLast(); return OSCReceiver.parse(value) == nil }),
            ("OSC nonzero padding rejected", { var value = packet("arm"); value[11] = 1; return OSCReceiver.parse(value) == nil }),
            ("feedback ARM is stable regardless of display capitalization", { let a = feedback(["automation":"Armed"]); let b = feedback(["automation":"ARMED"]); return a["armed"] as? Bool == true && b["armed"] as? Bool == true && a["disarmed"] as? Bool == false }),
            ("feedback paused reason is distinct from disarmed", { let value = feedback(["automation":"Manual override — outputs paused"]); return value["paused"] as? Bool == true && value["disarmed"] as? Bool == false && value["armed"] as? Bool == false }),
            ("feedback incoming LTC independent from following", { let value = feedback(["ltcActive":false,"ltcMonitoring":true,"ltcSignalPresent":true]); return value["ltcFollowing"] as? Bool == false && value["ltcSignalPresent"] as? Bool == true && value["ltcMonitoring"] as? Bool == true }),
            ("feedback maps physical input to project camera on every route", { let value = feedback(["sources":[["id":4,"name":"Closeup","inputID":"1004"]],"outputs":[["kind":"program","index":1,"inputID":"1004"],["kind":"preview","index":1,"inputID":"1004"],["kind":"aux","index":2,"inputID":"1004"]]]); let outputs = value["outputs"] as! [[String:Any]]; return outputs.count == 3 && outputs.allSatisfy { $0["cameraID"] as? Int == 4 && $0["cameraName"] as? String == "Closeup" } }),
            ("feedback unmapped input has no false camera ID", { let value = feedback(["sources":[["id":4,"inputID":"4"]],"outputs":[["inputID":""],["inputID":"999"]]]); return (value["outputs"] as! [[String:Any]]).allSatisfy { $0["cameraID"] as? Int == 0 } }),
            ("feedback publication age is preserved and secret fields excluded", { let value = feedback(["publishedAt":1234.5,"remoteToken":"DO-NOT-EXPOSE","captureRecording":["url":"PRIVATE-PATH","phase":"recording","seconds":4]]); let capture = value["captureRecording"] as! [String:Any]; return value["publishedAt"] as? Double == 1234.5 && value["remoteToken"] == nil && capture["url"] == nil && capture["active"] as? Bool == true }),
            ("feedback malformed JSON remains invalid for clients", { CompanionFeedback.encode(state: Data("invalid".utf8)) == Data("{}".utf8) })
            ,("feedback transport preserves signed speed independently from ARM", { let value = feedback(["automation":"Armed","playbackSpeed":-8,"basePlaybackSpeed":-6]); return value["armed"] as? Bool == true && value["playbackSpeed"] as? Int == -8 && value["basePlaybackSpeed"] as? Int == -6 })
            ,("feedback includes cue marker and pending choice identities", { let value = feedback(["cues":[["id":"CUE","camera":4,"active":true]],"markers":[["id":"MARKER","active":true]],"cameraChoices":[["requestID":"NONCE","primaryCamera":4,"alternativeCamera":8]]]); return (value["cues"] as? [[String:Any]])?.first?["id"] as? String == "CUE" && (value["cameraChoices"] as? [[String:Any]])?.first?["requestID"] as? String == "NONCE" })
            ,("new HTTP intents cannot fall through legacy OSC", { OSCReceiver.parse(packet("shuttle")) == nil && OSCReceiver.parse(packet("sync-camera-names")) == nil })
            ,("feedback carries document guards edit permission and selection without secrets", { let value = feedback(["projectID":"PROJECT","documentSessionID":"SESSION","editingAllowed":true,"projectLocked":false,"selectedCueID":"CUE","selectedCueCount":3,"editProtection":["verifier":"PRIVATE"]]); return value["projectID"] as? String == "PROJECT" && value["documentSessionID"] as? String == "SESSION" && value["editingAllowed"] as? Bool == true && value["projectLocked"] as? Bool == false && value["selectedCueID"] as? String == "CUE" && value["selectedCueCount"] as? Int == 3 && value["editProtection"] == nil })
            ,("feedback preserves camera REC default and multiline cue descriptions", { let value = feedback(["sources":[["id":4,"defaultShotTitle":"Lead"]],"cues":[["id":"CUE","notes":"Hold\nSlow push"]]]); return (value["sources"] as? [[String:Any]])?.first?["defaultShotTitle"] as? String == "Lead" && (value["cues"] as? [[String:Any]])?.first?["notes"] as? String == "Hold\nSlow push" })
        ]
        var failures = 0
        for (name, test) in tests { if test() { print("PASS " + name) } else { failures += 1; print("FAIL " + name) } }
        print("Remote parser regression: \(tests.count - failures) passed, \(failures) failed")
        if failures > 0 { exit(1) }
    }
}
