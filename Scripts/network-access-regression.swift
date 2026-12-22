import Foundation

@main
enum NetworkAccessRegression {
    static func main() throws {
        let legacy = "legacy-disposable-123456789"
        let director = "director-disposable-123456789"
        let companion = "companion-disposable-123456789"
        let operatorToken = "operator-disposable-123456789"
        var access = NetworkAccessConfiguration(directorToken: director, companionToken: companion,
            operatorGrants: [.init(label: "Camera one", sourceID: 1, token: operatorToken)])
        var passed = 0, failed = 0
        func check(_ label: String, _ condition: @autoclosure () -> Bool) {
            if condition() { passed += 1; print("PASS " + label) } else { failed += 1; print("FAIL " + label) }
        }
        check("director token is read-only", access.authenticate(director, legacyControllerToken: legacy)?.canControl == false)
        check("operator token has one camera scope", access.authenticate(operatorToken, legacyControllerToken: legacy)?.sourceID == 1)
        check("companion token controls", access.authenticate(companion, legacyControllerToken: legacy)?.canControl == true)
        check("existing controller remains compatible", access.authenticate(legacy, legacyControllerToken: legacy)?.canControl == true)
        check("empty token denied", access.authenticate("", legacyControllerToken: legacy) == nil)
        check("unknown token denied", access.authenticate("unknown-disposable-123456789", legacyControllerToken: legacy) == nil)
        var collision = access; collision.companionToken = director
        check("duplicate monitor/controller credential fails closed", collision.authenticate(director, legacyControllerToken: legacy) == nil)
        let encoded = try JSONEncoder().encode(access), restored = try JSONDecoder().decode(NetworkAccessConfiguration.self, from: encoded)
        check("project access list round-trips", access == restored)

        let server = RemoteServer(), ready = DispatchSemaphore(value: 0)
        var readyError = false
        server.onReady = { ready.signal() }; server.onError = { _ in readyError = true; ready.signal() }
        server.onCommand = { _, reply in reply(.accepted) }
        let port = UInt16.random(in: 50000...60000)
        try server.start(port: port, token: legacy, access: access)
        guard ready.wait(timeout: .now() + 5) == .success, !readyError else { print("FAIL loopback server startup"); exit(1) }
        defer { server.stop() }
        let state: [String: Any] = ["timecode": "01:00:00:00", "publishedAt": 123, "sources": [
            ["id": 1, "name": "One", "inputID": "101", "defaultShotTitle": "Private default"],
            ["id": 2, "name": "Two", "inputID": "102"]],
            "cues": [["id": "one", "camera": 1, "alternativeCamera": 0, "active": true],
                     ["id": "two", "camera": 2, "alternativeCamera": 0, "active": false],
                     ["id": "alternate", "camera": 2, "alternativeCamera": 1, "active": false],
                     ["id": "past-alternate", "camera": 2, "alternativeCamera": 1, "active": true]],
            "referenceMedia": ["status": "private-path"], "audioOutputs": [["uid": "private-device"]],
            "selectedCue": ["notes": "Other camera"], "monitorViews": ["operatorScope": "allCameras"], "editingAllowed": true]
        server.updateState(try JSONSerialization.data(withJSONObject: state))
        func request(_ path: String, token: String? = nil, post: Bool = false) -> (Int, [String: Any]) {
            let semaphore = DispatchSemaphore(value: 0)
            var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)" + path)!); request.timeoutInterval = 3
            if let token { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
            if post { request.httpMethod = "POST"; request.setValue("application/json", forHTTPHeaderField: "Content-Type"); request.httpBody = Data("{\"action\":\"arm\"}".utf8) }
            var result = (0, [String: Any]())
            URLSession.shared.dataTask(with: request) { data, response, _ in
                result = ((response as? HTTPURLResponse)?.statusCode ?? 0, data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]); semaphore.signal()
            }.resume()
            _ = semaphore.wait(timeout: .now() + 4)
            return result
        }
        check("anonymous state request denied", request("/api/state").0 == 401)
        let scoped = request("/api/state?camera=2&view=all&control=1", token: operatorToken)
        check("camera scope survives URL manipulation", (scoped.1["sources"] as? [[String: Any]])?.count == 1 && (scoped.1["sources"] as? [[String: Any]])?.first?["id"] as? Int == 1)
        check("operator receives own active and upcoming alternative only", (scoped.1["cues"] as? [[String: Any]])?.compactMap { $0["id"] as? String } == ["one", "alternate"])
        check("operator state excludes device and control fields", scoped.1["referenceMedia"] == nil && scoped.1["audioOutputs"] == nil && scoped.1["selectedCue"] == nil && scoped.1["editingAllowed"] == nil)
        check("operator state excludes input mapping", (scoped.1["sources"] as? [[String: Any]])?.first?["inputID"] == nil)
        check("operator cannot POST a command", request("/api/control", token: operatorToken, post: true).0 == 403)
        check("operator cannot legacy GET a command", request("/api/control?action=arm", token: operatorToken).0 == 403)
        check("operator cannot obtain global Companion feedback", request("/api/feedback", token: operatorToken).0 == 403)
        check("director cannot control", request("/api/control", token: director, post: true).0 == 403)
        check("director sees all cameras", (request("/api/state", token: director).1["sources"] as? [[String: Any]])?.count == 2)
        check("companion can POST control", request("/api/control", token: companion, post: true).0 == 202)
        check("legacy token still permits control", request("/api/control?action=arm&token=\(legacy)").0 == 202)
        check("companion feedback remains compatible", request("/api/feedback", token: companion).0 == 200)
        check("conflicting credentials fail closed", request("/api/state?token=\(operatorToken)", token: companion).0 == 401)
        check("session advertises read-only authorization", request("/api/session", token: operatorToken).1["canControl"] as? Bool == false)
        access.operatorGrants.removeAll(); access.allowLegacyControl = false; server.updateAccess(access)
        check("revoked operator token stops immediately", request("/api/state", token: operatorToken).0 == 401)
        check("legacy control can be revoked independently", request("/api/control", token: legacy, post: true).0 == 401)
        check("dedicated Companion token survives legacy revocation", request("/api/control", token: companion, post: true).0 == 202)
        print("Network access regression: \(passed) passed, \(failed) failed")
        if failed > 0 { exit(1) }
    }
}
