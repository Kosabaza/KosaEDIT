import Foundation
import Testing
@testable import KosaCore

struct RemoteCommandsTests {
    private func command(_ json: String) throws -> RemoteCommand { try RemoteCommandParser.parseJSON(Data(json.utf8)) }
    private func rejects(_ json: String) { #expect(throws: RemoteCommandParseError.self) { try command(json) } }

    @Test func transportAndIdempotentControls() throws {
        let pairs: [(String, RemoteCommand)] = [("arm", .arm), ("disarm", .disarm), ("resume", .resume), ("play", .play), ("stop", .stop), ("next", .next), ("previous", .previous), ("next-marker", .nextMarker), ("previous-marker", .previousMarker), ("record-start", .recordStart), ("record-stop", .recordStop), ("ltc-start", .ltcStart), ("ltc-stop", .ltcStop)]
        for (action, expected) in pairs { #expect(try command("{\"action\":\"\(action)\"}") == expected) }
    }
    @Test func routesAreIndependentAndPublicIndexesAreOneBased() throws {
        #expect(try command(#"{"action":"camera","argument":4}"#) == .camera(sourceID: 4, route: .init()))
        #expect(try command(#"{"action":"camera","sourceID":8,"route":"preview","index":2}"#) == .camera(sourceID: 8, route: .init(kind: .preview, index: 1)))
        #expect(try command(#"{"action":"camera","argument":8,"route":"aux","index":64}"#) == .camera(sourceID: 8, route: .init(kind: .aux, index: 63)))
        #expect(try command(#"{"action":"camera","argument":8,"route":"Program","index":4}"#) == .camera(sourceID: 8, route: .init(kind: .program, index: 3)))
    }
    @Test func malformedCameraAndRouteArgumentsAreRejected() {
        for json in [#"{"action":"camera"}"#, #"{"action":"camera","argument":0}"#, #"{"action":"camera","argument":-1}"#, #"{"action":"camera","argument":2,"sourceID":2}"#, #"{"action":"camera","argument":2,"route":"output"}"#, #"{"action":"camera","argument":2,"index":0}"#, #"{"action":"camera","argument":2,"index":65}"#, #"{"action":"camera","argument":2,"route":null}"#] { rejects(json) }
    }
    @Test func jsonIntegersDoNotSilentlyAcceptBooleansFloatsOrStrings() {
        for json in [#"{"action":"camera","argument":true}"#, #"{"action":"camera","argument":false}"#, #"{"action":"camera","argument":2.5}"#, #"{"action":"camera","argument":"2"}"#, #"{"action":"camera","argument":9223372036854775808}"#, #"{"action":"camera","argument":null}"#] { rejects(json) }
    }
    @Test func explicitSongSelectionUsesStableIDOrSetlistPosition() throws {
        let id = UUID()
        #expect(try command("{\"action\":\"select-song\",\"songID\":\"\(id)\"}") == .selectSong(id: id))
        #expect(try command(#"{"action":"select-song","argument":2}"#) == .selectSongIndex(index: 2))
        rejects(#"{"action":"select-song","songID":"not-a-uuid"}"#)
        rejects(#"{"action":"select-song","argument":0}"#)
        rejects(#"{"action":"select-song","argument":2,"songID":"not-a-uuid"}"#)
    }
    @Test func seekRequiresOneUnambiguousDestination() throws {
        #expect(try command(#"{"action":"seek","frame":90000}"#) == .seekFrame(frame: 90000))
        #expect(try command(#"{"action":"seek","timecode":"01:00:00:00"}"#) == .seekTimecode(timecode: "01:00:00:00"))
        #expect(try command(#"{"action":"seek","timecode":"01:00:00;02"}"#) == .seekTimecode(timecode: "01:00:00;02"))
        for json in [#"{"action":"seek"}"#, #"{"action":"seek","frame":-1}"#, #"{"action":"seek","frame":1,"timecode":"01:00:00:00"}"#, #"{"action":"seek","timecode":"1:00:00:00"}"#, #"{"action":"seek","timecode":"24:00:00:00"}"#, #"{"action":"seek","timecode":"00:60:00:00"}"#] { rejects(json) }
    }
    @Test func macrosRetainLegacyZeroBasedIndex() throws {
        #expect(try command(#"{"action":"macro","argument":0}"#) == .macro(index: 0))
        rejects(#"{"action":"macro","argument":-1}"#)
        rejects(#"{"action":"macro"}"#)
    }
    @Test func unexpectedFieldsAndInvalidJSONCannotBecomeAcceptedCommands() {
        for json in ["", "[]", "null", "{", #"{"action":"arm","argument":1}"#, #"{"action":"stop","typo":1}"#, #"{"action":"does-not-exist"}"#, #"{"action":3}"#] { rejects(json) }
    }
    @Test func legacyGETUsesTheSameCommandValidation() throws {
        #expect(try RemoteCommandParser.parseQuery(["action": "camera", "argument": "4", "route": "aux", "index": "2"]) == .camera(sourceID: 4, route: .init(kind: .aux, index: 1)))
        #expect(try RemoteCommandParser.parseQuery(["action": "seek", "frame": "90000"]) == .seekFrame(frame: 90000))
        #expect(throws: RemoteCommandParseError.self) { try RemoteCommandParser.parseQuery(["action": "camera", "argument": "2.5"]) }
        #expect(throws: RemoteCommandParseError.self) { try RemoteCommandParser.parseQuery(["action": "arm", "argument": "1"]) }
    }
    @Test func legacyFallbackNeverDropsRouteIntent() {
        #expect(RemoteCommand.camera(sourceID: 4, route: .init()).legacyControl?.argument == 4)
        #expect(RemoteCommand.camera(sourceID: 4, route: .init(kind: .preview)).legacyControl == nil)
        #expect(RemoteCommand.camera(sourceID: 4, route: .init(kind: .aux)).legacyControl == nil)
        #expect(RemoteCommand.recordStart.legacyControl == nil)
    }
    @Test func capabilityDescriptionIsValidJSONAndListsEveryAction() throws {
        let data = try JSONSerialization.data(withJSONObject: RemoteCommandParser.capabilities)
        let decoded = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(decoded["apiVersion"] as? String == "0.7")
        #expect(decoded["actions"] as? [String] == RemoteCommandParser.actions)
        #expect(decoded["maximumRequestBytes"] as? Int == 2_097_152)
        #expect(decoded["maximumHeaderBytes"] as? Int == 65_536)
    }
    @Test func shuttleAndSignedSpeedUseExplicitValidatedIntent() throws {
        #expect(try command(#"{"action":"shuttle","key":"J"}"#) == .shuttle(.reverse))
        #expect(try command(#"{"action":"shuttle","key":"k"}"#) == .shuttle(.pause))
        #expect(try command(#"{"action":"shuttle","key":"l"}"#) == .shuttle(.forward))
        #expect(try command(#"{"action":"playback-speed","speed":-8}"#) == .playbackSpeed(-8))
        for json in [#"{"action":"shuttle","key":"q"}"#, #"{"action":"playback-speed","speed":0}"#, #"{"action":"playback-speed","speed":0.1}"#, #"{"action":"playback-speed","speed":9}"#, #"{"action":"playback-speed","speed":true}"#, #"{"action":"playback-speed","speed":"2"}"#] { rejects(json) }
    }
    @Test func cameraNamesAreSingleLineNormalizedAndBulkUnique() throws {
        #expect(try command(#"{"action":"rename-camera","sourceID":4,"name":"  Lead vocal  "}"#) == .renameCamera(sourceID: 4, name: "Lead vocal"))
        #expect(try command(#"{"action":"sync-camera-names","names":[{"sourceID":4,"name":"Lead vocal"},{"sourceID":1,"name":"Wide"}]}"#) == .syncCameraNames([.init(sourceID: 4, name: "Lead vocal"), .init(sourceID: 1, name: "Wide")]))
        for json in [#"{"action":"rename-camera","sourceID":4,"name":" "}"#, #"{"action":"rename-camera","sourceID":4,"name":"a\nb"}"#, #"{"action":"sync-camera-names","names":[]}"#, #"{"action":"sync-camera-names","names":[{"sourceID":4,"name":"A"},{"sourceID":4,"name":"B"}]}"#, #"{"action":"sync-camera-names","names":[{"sourceID":true,"name":"A"}]}"#, #"{"action":"sync-camera-names","names":[{"sourceID":4,"name":"A","inputID":1}]}"#] { rejects(json) }
    }
    @Test func stableCueMarkerAndDecisionIDsAreRequired() throws {
        let id = UUID()
        #expect(try command("{\"action\":\"seek-cue\",\"cueID\":\"\(id)\"}") == .seekCue(id: id))
        #expect(try command("{\"action\":\"seek-marker\",\"markerID\":\"\(id)\"}") == .seekMarker(id: id))
        #expect(try command("{\"action\":\"choose-camera\",\"requestID\":\"\(id)\",\"sourceID\":2}") == .chooseCamera(requestID: id, sourceID: 2))
        rejects(#"{"action":"seek-cue","cueID":"next"}"#)
        rejects(#"{"action":"choose-camera","sourceID":2}"#)
    }
    @Test func audioRequiresTypedBooleansBoundedGainAndUID() throws {
        #expect(try command(#"{"action":"audio-mute","muted":false}"#) == .audioMute(false))
        #expect(try command(#"{"action":"audio-volume","volume":0.75}"#) == .audioVolume(0.75))
        #expect(try command(#"{"action":"audio-output","uid":""}"#) == .audioOutput(uid: ""))
        for json in [#"{"action":"audio-mute","muted":1}"#, #"{"action":"audio-volume","volume":true}"#, #"{"action":"audio-volume","volume":1.1}"#, #"{"action":"audio-volume","volume":-1}"#, #"{"action":"audio-output","uid":null}"#] { rejects(json) }
    }
    @Test func newGETFieldsRemainStrictAndBulkRequiresJSON() throws {
        #expect(try RemoteCommandParser.parseQuery(["action": "playback-speed", "speed": "-8"]) == .playbackSpeed(-8))
        #expect(try RemoteCommandParser.parseQuery(["action": "audio-mute", "muted": "true"]) == .audioMute(true))
        #expect(throws: RemoteCommandParseError.self) { try RemoteCommandParser.parseQuery(["action": "playback-speed", "speed": "nan"]) }
        #expect(throws: RemoteCommandParseError.self) { try RemoteCommandParser.parseQuery(["action": "sync-camera-names", "names": "[]"]) }
        #expect(RemoteCommand.shuttle(.forward).legacyControl == nil)
    }
    @Test func timelineNavigationHasExplicitDirectionAndTypedScope() throws {
        for direction in ["previous-frame", "next-frame", "previous-cut", "next-cut"] {
            #expect(try command("{\"action\":\"navigate\",\"direction\":\"\(direction)\"}") ==
                .navigateTimeline(direction: try #require(RemoteTimelineNavigationDirection(rawValue: direction)), wholeSetlist: false))
        }
        #expect(try command(#"{"action":"navigate","direction":"next-cut","wholeSetlist":true}"#) == .navigateTimeline(direction: .nextCut, wholeSetlist: true))
        #expect(try RemoteCommandParser.parseQuery(["action": "navigate", "direction": "previous-cut", "wholeSetlist": "true"]) == .navigateTimeline(direction: .previousCut, wholeSetlist: true))
        for json in [#"{"action":"navigate"}"#, #"{"action":"navigate","direction":"next"}"#, #"{"action":"navigate","direction":"next-cut","wholeSetlist":1}"#, #"{"action":"navigate","direction":"next-cut","wholeSetlist":"true"}"#] { rejects(json) }
    }
    @Test func cueMetadataRequiresDocumentIdentityAndPairedComparisons() throws {
        let project = UUID(), session = UUID(), cue = UUID()
        var payload: [String: Any] = ["action": "edit-cue", "projectID": project.uuidString, "documentSessionID": session.uuidString, "cueID": cue.uuidString,
            "title": "Close · Żółć", "expectedTitle": "Wide", "notes": "Verse\nHold\tuntil beat", "expectedNotes": ""]
        func parse() throws -> RemoteCommand { try RemoteCommandParser.parseJSON(JSONSerialization.data(withJSONObject: payload)) }
        #expect(try parse() == .editCue(.init(projectID: project, documentSessionID: session, cueID: cue, title: "Close · Żółć", notes: "Verse\nHold\tuntil beat", expectedTitle: "Wide", expectedNotes: "")))
        payload["notes"] = nil; payload["expectedNotes"] = nil
        #expect(try parse() == .editCue(.init(projectID: project, documentSessionID: session, cueID: cue, title: "Close · Żółć", expectedTitle: "Wide")))
        payload["title"] = ""
        #expect(try parse() == .editCue(.init(projectID: project, documentSessionID: session, cueID: cue, title: "", expectedTitle: "Wide")))
        for field in ["projectID", "documentSessionID", "cueID", "expectedTitle"] {
            let valid = payload.removeValue(forKey: field)
            #expect(throws: RemoteCommandParseError.self) { try parse() }
            payload[field] = valid
        }
        payload["expectedNotes"] = "Unpaired"
        #expect(throws: RemoteCommandParseError.self) { try parse() }
        #expect(throws: RemoteCommandParseError.self) { try RemoteCommandParser.parseQuery(["action": "edit-cue", "projectID": project.uuidString, "documentSessionID": session.uuidString, "cueID": cue.uuidString, "title": "A", "expectedTitle": "B"]) }
    }
    @Test func cueMetadataRejectsNullWrongTypesAndUTF8Overflow() throws {
        let base: [String: Any] = ["action": "edit-cue", "projectID": UUID().uuidString, "documentSessionID": UUID().uuidString, "cueID": UUID().uuidString, "title": "A", "expectedTitle": "B"]
        for invalid: Any in [NSNull(), 4, true, String(repeating: "ą", count: 32_769)] {
            var payload = base; payload["title"] = invalid
            #expect(throws: RemoteCommandParseError.self) { try RemoteCommandParser.parseJSON(JSONSerialization.data(withJSONObject: payload)) }
        }
        var payload = base; payload["title"] = String(repeating: "ą", count: 32_768)
        #expect(throws: Never.self) { try RemoteCommandParser.parseJSON(JSONSerialization.data(withJSONObject: payload)) }
    }
    @Test func cameraDefaultMetadataRequiresCASAndKeepsExistingByteBound() throws {
        let project = UUID(), session = UUID()
        var payload: [String: Any] = ["action": "camera-default-title", "projectID": project.uuidString, "documentSessionID": session.uuidString, "sourceID": 4, "title": "", "expectedTitle": "Old"]
        func parse() throws -> RemoteCommand { try RemoteCommandParser.parseJSON(JSONSerialization.data(withJSONObject: payload)) }
        #expect(try parse() == .cameraDefaultTitle(.init(projectID: project, documentSessionID: session, sourceID: 4, title: "", expectedTitle: "Old")))
        payload["title"] = String(repeating: "ą", count: 2048)
        #expect(throws: Never.self) { try parse() }
        for invalid: Any in [String(repeating: "ą", count: 2049), "A\nB", NSNull(), 7] {
            payload["title"] = invalid
            #expect(throws: RemoteCommandParseError.self) { try parse() }
        }
        payload["title"] = "New"; payload["expectedTitle"] = nil
        #expect(throws: RemoteCommandParseError.self) { try parse() }
        #expect(throws: RemoteCommandParseError.self) { try RemoteCommandParser.parseQuery(["action": "camera-default-title", "projectID": project.uuidString, "documentSessionID": session.uuidString, "sourceID": "4", "title": "New", "expectedTitle": "Old"]) }
    }
    @Test func transportEnvelopeFitsAllMaximumMetadataFieldsUnderWorstJSONEscaping() throws {
        let project = UUID(), session = UUID(), cue = UUID(), controlText = String(repeating: "\u{0000}", count: 65_536)
        let value: [String: Any] = ["action": "edit-cue", "projectID": project.uuidString, "documentSessionID": session.uuidString,
            "cueID": cue.uuidString, "title": controlText, "expectedTitle": controlText, "notes": controlText, "expectedNotes": controlText]
        let payload = try JSONSerialization.data(withJSONObject: value)
        #expect(payload.count >= 4 * 65_536 * 6)
        #expect(payload.count + RemoteCommandParser.maximumHeaderBytes < RemoteCommandParser.maximumRequestBytes)
        #expect(try RemoteCommandParser.parseJSON(payload) == .editCue(.init(projectID: project, documentSessionID: session, cueID: cue,
            title: controlText, notes: controlText, expectedTitle: controlText, expectedNotes: controlText)))
    }
    @Test func directParserRejectsBodyBeyondBoundedTransportEnvelope() {
        let payload = Data(repeating: 32, count: RemoteCommandParser.maximumRequestBytes + 1)
        #expect(throws: RemoteCommandParseError.self) { try RemoteCommandParser.parseJSON(payload) }
    }
    @Test func descriptionFavoritesAndPreviousCopyAreDocumentScopedWithExactNotes() throws {
        let project = UUID(), session = UUID(), cue = UUID(), favorite = UUID()
        var payload: [String: Any] = ["action": "apply-description-favorite", "projectID": project.uuidString,
            "documentSessionID": session.uuidString, "cueID": cue.uuidString, "favoriteID": favorite.uuidString, "expectedNotes": "Żółć\nHold"]
        func parse() throws -> RemoteCommand { try RemoteCommandParser.parseJSON(JSONSerialization.data(withJSONObject: payload)) }
        #expect(try parse() == .applyDescriptionFavorite(.init(projectID: project, documentSessionID: session, cueID: cue, favoriteID: favorite, expectedNotes: "Żółć\nHold")))
        for field in ["projectID", "documentSessionID", "cueID", "favoriteID", "expectedNotes"] {
            let value = payload.removeValue(forKey: field)
            #expect(throws: RemoteCommandParseError.self) { try parse() }
            payload[field] = value
        }
        payload["expectedNotes"] = String(repeating: "ą", count: 32768)
        #expect(throws: Never.self) { try parse() }
        payload["expectedNotes"] = String(repeating: "ą", count: 32769)
        #expect(throws: RemoteCommandParseError.self) { try parse() }
        payload["action"] = "copy-previous-description"; payload["favoriteID"] = nil; payload["expectedNotes"] = ""
        #expect(try parse() == .copyPreviousDescription(.init(projectID: project, documentSessionID: session, cueID: cue, expectedNotes: "")))
        #expect(throws: RemoteCommandParseError.self) { try RemoteCommandParser.parseQuery(["action": "copy-previous-description", "projectID": project.uuidString, "documentSessionID": session.uuidString, "cueID": cue.uuidString, "expectedNotes": ""]) }
    }
    @Test func descriptionReviewRequiresRealBooleanComparisonAndQueueUsesNullableSelection() throws {
        let project = UUID(), session = UUID(), cue = UUID()
        var payload: [String: Any] = ["action": "description-review", "projectID": project.uuidString,
            "documentSessionID": session.uuidString, "cueID": cue.uuidString, "review": true, "expectedReview": false]
        func parse() throws -> RemoteCommand { try RemoteCommandParser.parseJSON(JSONSerialization.data(withJSONObject: payload)) }
        #expect(try parse() == .descriptionReview(.init(projectID: project, documentSessionID: session, cueID: cue, review: true, expectedReview: false)))
        for invalid: Any in [1, "true", NSNull()] {
            payload["review"] = invalid
            #expect(throws: RemoteCommandParseError.self) { try parse() }
        }
        payload = ["action": "description-queue", "projectID": project.uuidString, "documentSessionID": session.uuidString,
            "direction": "next", "expectedSelectedCueID": NSNull()]
        #expect(try parse() == .descriptionQueue(.init(projectID: project, documentSessionID: session, forward: true, expectedSelectedCueID: nil)))
        payload["direction"] = "previous"; payload["expectedSelectedCueID"] = cue.uuidString
        #expect(try parse() == .descriptionQueue(.init(projectID: project, documentSessionID: session, forward: false, expectedSelectedCueID: cue)))
        for invalid: Any in ["", true, 2] {
            payload["expectedSelectedCueID"] = invalid
            #expect(throws: RemoteCommandParseError.self) { try parse() }
        }
        payload["expectedSelectedCueID"] = nil
        #expect(throws: RemoteCommandParseError.self) { try parse() }
        payload["expectedSelectedCueID"] = NSNull(); payload["direction"] = "right"
        #expect(throws: RemoteCommandParseError.self) { try parse() }
    }

}
