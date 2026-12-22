import Foundation

/// Small, language-independent snapshot for control surfaces. Built on the
/// existing remote encoder queue; it never publishes UI state or samples audio.
enum CompanionFeedback {
    static func encode(state data: Data) -> Data {
        guard let state = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return Data("{}".utf8) }
        let automation = (state["automation"] as? String ?? "").lowercased()
        let capture = state["captureRecording"] as? [String: Any] ?? [:]
        let capturePhase = capture["phase"] as? String ?? "idle"
        let sources = state["sources"] as? [[String: Any]] ?? []
        let outputs = (state["outputs"] as? [[String: Any]] ?? []).map { output -> [String: Any] in
            var result = output
            result["kind"] = (output["kind"] as? String ?? "").lowercased()
            let input = output["inputID"] as? String ?? ""
            let source = input.isEmpty ? nil : sources.first { ($0["inputID"] as? String) == input }
            result["cameraID"] = source?["id"] ?? 0
            result["cameraName"] = source?["name"] ?? ""
            return result
        }
        let feedback: [String: Any] = [
            "feedbackVersion": 1, "apiVersion": state["apiVersion"] ?? "0.7",
            "publishedAt": state["publishedAt"] ?? 0,
            // Conductor exposes pause reasons directly as the automation text.
            "armed": automation == "armed", "disarmed": automation == "disarmed", "paused": !automation.isEmpty && automation != "armed" && automation != "disarmed",
            "automation": state["automation"] ?? "", "running": state["running"] ?? false,
            "playbackSpeed": state["playbackSpeed"] ?? 1, "basePlaybackSpeed": state["basePlaybackSpeed"] ?? 1,
            "recording": state["recording"] ?? false,
            "captureRecording": ["phase": capturePhase, "active": ["waitingForSamples", "recording", "finishing"].contains(capturePhase), "seconds": capture["seconds"] ?? 0],
            "ltcFollowing": state["ltcActive"] ?? false, "ltcMonitoring": state["ltcMonitoring"] ?? false,
            "ltcSignalPresent": state["ltcSignalPresent"] ?? false,
            "switcherConnected": state["switcherConnected"] ?? false, "switcherStatus": state["switcherStatus"] ?? "",
            "rehearsal": state["rehearsal"] ?? false, "show": state["show"] ?? "", "scene": state["scene"] ?? "", "sceneID": state["sceneID"] ?? "",
            "projectID": state["projectID"] ?? "", "documentSessionID": state["documentSessionID"] ?? "",
            "editingAllowed": state["editingAllowed"] ?? false, "projectLocked": state["projectLocked"] ?? false,
            "selectedCueID": state["selectedCueID"] ?? "", "selectedCueCount": state["selectedCueCount"] ?? 0,
            "selectedCue": state["selectedCue"] ?? [:], "descriptionFavorites": state["descriptionFavorites"] ?? [], "descriptionQueue": state["descriptionQueue"] ?? [:],
            "timecode": state["timecode"] ?? "", "receivedTimecode": state["receivedTimecode"] ?? "", "frame": state["frame"] ?? 0, "clock": state["clock"] ?? "",
            "outputs": outputs, "sources": sources.map { ["id": $0["id"] ?? 0, "name": $0["name"] ?? "", "inputID": $0["inputID"] ?? "", "defaultShotTitle": $0["defaultShotTitle"] ?? ""] },
            "setlist": state["setlist"] ?? [], "cues": state["cues"] ?? [], "markers": state["markers"] ?? [],
            "cameraChoices": state["cameraChoices"] ?? [], "referenceMedia": state["referenceMedia"] ?? [:],
            "audioOutputs": state["audioOutputs"] ?? []
        ]
        return (try? JSONSerialization.data(withJSONObject: feedback)) ?? Data("{}".utf8)
    }
}
