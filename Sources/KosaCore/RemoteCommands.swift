import Foundation
import CoreFoundation

/// Validated operator intent. Route indexes are converted from the public,
/// one-based HTTP index into the switcher's zero-based model here.
public enum RemoteCommand: Equatable, Sendable {
    case arm, disarm, resume, play, stop
    case camera(sourceID: Int, route: SwitcherRoute)
    case macro(index: Int)
    case next, previous
    case selectSong(id: UUID)
    case selectSongIndex(index: Int)
    case seekFrame(frame: Int64)
    case seekTimecode(timecode: String)
    case nextMarker, previousMarker
    case recordStart, recordStop, ltcStart, ltcStop
    case shuttle(TimelineShuttleCommand)
    case playbackSpeed(Double)
    case seekCue(id: UUID), seekMarker(id: UUID)
    case renameCamera(sourceID: Int, name: String)
    case syncCameraNames([RemoteCameraName])
    case chooseCamera(requestID: UUID, sourceID: Int)
    case audioMute(Bool), audioVolume(Double), audioOutput(uid: String)
    case captureRecordStop
    case navigateTimeline(direction: RemoteTimelineNavigationDirection, wholeSetlist: Bool)
    case editCue(RemoteCueMetadataEdit)
    case cameraDefaultTitle(RemoteCameraDefaultTitleEdit)
    case applyDescriptionFavorite(RemoteDescriptionFavoriteEdit)
    case copyPreviousDescription(RemoteDescriptionCopyEdit)
    case descriptionReview(RemoteDescriptionReviewEdit)
    case descriptionQueue(RemoteDescriptionQueueNavigation)

    /// Legacy adapters are restricted to commands whose meaning has not changed.
    public var legacyControl: (action: String, argument: Int?)? {
        switch self {
        case .arm: return ("arm", nil)
        case .disarm: return ("disarm", nil)
        case .resume: return ("resume", nil)
        case .play: return ("play", nil)
        case .stop: return ("stop", nil)
        case .camera(let id, let route) where route == .init(): return ("camera", id)
        case .macro(let index): return ("macro", index)
        case .next: return ("next", nil)
        default: return nil
        }
    }
}

public enum RemoteTimelineNavigationDirection: String, Equatable, Sendable {
    case previousFrame = "previous-frame", nextFrame = "next-frame"
    case previousCut = "previous-cut", nextCut = "next-cut"
    public var timelineDirection: TimelineNavigation.Direction {
        switch self {
        case .previousFrame: return .previousFrame
        case .nextFrame: return .nextFrame
        case .previousCut: return .previousCut
        case .nextCut: return .nextCut
        }
    }
}

/// Explicit document and old-value checks prevent a delayed button press from
/// replacing another operator's edit or targeting a newly opened copy of a show.
public struct RemoteCueMetadataEdit: Equatable, Sendable {
    public var projectID: UUID
    public var documentSessionID: UUID
    public var cueID: UUID
    public var title: String?
    public var notes: String?
    public var expectedTitle: String?
    public var expectedNotes: String?
    public init(projectID: UUID, documentSessionID: UUID, cueID: UUID, title: String? = nil, notes: String? = nil,
                expectedTitle: String? = nil, expectedNotes: String? = nil) {
        self.projectID = projectID; self.documentSessionID = documentSessionID; self.cueID = cueID
        self.title = title; self.notes = notes; self.expectedTitle = expectedTitle; self.expectedNotes = expectedNotes
    }
}

public struct RemoteCameraDefaultTitleEdit: Equatable, Sendable {
    public var projectID: UUID
    public var documentSessionID: UUID
    public var sourceID: Int
    public var title: String
    public var expectedTitle: String
    public init(projectID: UUID, documentSessionID: UUID, sourceID: Int, title: String, expectedTitle: String) {
        self.projectID = projectID; self.documentSessionID = documentSessionID; self.sourceID = sourceID
        self.title = title; self.expectedTitle = expectedTitle
    }
}

/// Description actions never seek the playhead. Each edit identifies one cue and
/// the exact opened document; old values protect concurrent local edits.
public struct RemoteDescriptionFavoriteEdit: Equatable, Sendable {
    public var projectID: UUID
    public var documentSessionID: UUID
    public var cueID: UUID
    public var favoriteID: UUID
    public var expectedNotes: String
    public init(projectID: UUID, documentSessionID: UUID, cueID: UUID, favoriteID: UUID, expectedNotes: String) {
        self.projectID = projectID; self.documentSessionID = documentSessionID; self.cueID = cueID
        self.favoriteID = favoriteID; self.expectedNotes = expectedNotes
    }
}
public struct RemoteDescriptionCopyEdit: Equatable, Sendable {
    public var projectID: UUID
    public var documentSessionID: UUID
    public var cueID: UUID
    public var expectedNotes: String
    public init(projectID: UUID, documentSessionID: UUID, cueID: UUID, expectedNotes: String) {
        self.projectID = projectID; self.documentSessionID = documentSessionID; self.cueID = cueID; self.expectedNotes = expectedNotes
    }
}
public struct RemoteDescriptionReviewEdit: Equatable, Sendable {
    public var projectID: UUID
    public var documentSessionID: UUID
    public var cueID: UUID
    public var review: Bool
    public var expectedReview: Bool
    public init(projectID: UUID, documentSessionID: UUID, cueID: UUID, review: Bool, expectedReview: Bool) {
        self.projectID = projectID; self.documentSessionID = documentSessionID; self.cueID = cueID
        self.review = review; self.expectedReview = expectedReview
    }
}
public struct RemoteDescriptionQueueNavigation: Equatable, Sendable {
    public var projectID: UUID
    public var documentSessionID: UUID
    public var forward: Bool
    public var expectedSelectedCueID: UUID?
    public init(projectID: UUID, documentSessionID: UUID, forward: Bool, expectedSelectedCueID: UUID?) {
        self.projectID = projectID; self.documentSessionID = documentSessionID; self.forward = forward
        self.expectedSelectedCueID = expectedSelectedCueID
    }
}

public struct RemoteCameraName: Equatable, Sendable {
    public let sourceID: Int
    public let name: String
    public init(sourceID: Int, name: String) { self.sourceID = sourceID; self.name = name }
}

/// Reply after application-level validation and dispatch on the main thread.
/// Accepted confirms dispatch; it does not acknowledge a physical switcher cut.
public enum RemoteCommandResult: Equatable, Sendable {
    case accepted
    case rejected(String)
    case conflict(String)
}

public struct RemoteCommandParseError: Error, LocalizedError, Equatable, Sendable {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

public enum RemoteCommandParser {
    /// The envelope fits four maximum-size metadata fields even when JSON
    /// escapes every byte (for example U+0000 → six ASCII bytes).
    public static let maximumRequestBytes = 2_097_152
    public static let maximumHeaderBytes = 65_536
    public static let actions = ["arm", "disarm", "resume", "play", "stop", "camera", "macro", "next", "previous", "select-song", "seek", "next-marker", "previous-marker", "record-start", "record-stop", "ltc-start", "ltc-stop", "shuttle", "playback-speed", "seek-cue", "seek-marker", "rename-camera", "sync-camera-names", "choose-camera", "audio-mute", "audio-volume", "audio-output", "capture-record-stop", "navigate", "edit-cue", "camera-default-title", "apply-description-favorite", "copy-previous-description", "description-review", "description-queue"]

    public static func parseJSON(_ data: Data) throws -> RemoteCommand {
        guard data.count <= maximumRequestBytes else { throw RemoteCommandParseError("Request body exceeds the 2 MiB transport limit.") }
        let value: Any
        do { value = try JSONSerialization.jsonObject(with: data) }
        catch { throw RemoteCommandParseError("Request body must be a valid JSON object.") }
        guard let object = value as? [String: Any] else { throw RemoteCommandParseError("Request body must be a JSON object.") }
        return try parse(object, query: false)
    }

    /// GET compatibility. The server removes the authentication token first.
    public static func parseQuery(_ query: [String: String]) throws -> RemoteCommand {
        try parse(query.mapValues { $0 as Any }, query: true)
    }

    public static var capabilities: [String: Any] {
        ["apiVersion": "0.7", "controlEndpoint": "/api/control", "stateEndpoint": "/api/state", "recommendedMethod": "POST", "authentication": "Authorization: Bearer <token>", "routeIndexBase": 1, "macroIndexBase": 0,
         "maximumRequestBytes": maximumRequestBytes, "maximumHeaderBytes": maximumHeaderBytes,
         "actions": actions, "fields": ["camera": ["argument or sourceID: positive camera ID", "route: program | preview | aux (default program)", "index: one-based M/E or AUX (default 1)"], "macro": ["argument: zero-based macro index"], "select-song": ["songID: UUID or argument: one-based setlist position"], "seek": ["frame: nonnegative integer or timecode: HH:MM:SS:FF / HH:MM:SS;FF"], "shuttle": ["key: j | k | l (same transport rules as local keyboard)"], "playback-speed": ["speed: signed number, magnitude 0.25 through 8; negative reverses; use K to pause"], "seek-cue": ["cueID: UUID"], "seek-marker": ["markerID: UUID"], "rename-camera": ["sourceID: positive camera ID", "name: nonempty single line, at most 256 characters"], "sync-camera-names": ["names: JSON array of {sourceID,name}, 1–40 unique cameras; atomic update; POST only"], "choose-camera": ["requestID: active decision UUID", "sourceID: primary or alternative camera ID"], "audio-mute": ["muted: boolean"], "audio-volume": ["volume: number 0 through 1"], "audio-output": ["uid: available output UID, empty string selects macOS default"], "navigate": ["direction: previous-frame | next-frame | previous-cut | next-cut", "wholeSetlist: boolean (default false); follows local armed seek policy"], "edit-cue": ["POST only; projectID, documentSessionID and cueID: UUID", "title and/or notes: UTF-8 string, at most 65536 bytes each", "expectedTitle required with title; expectedNotes required with notes; atomic comparison and edit"], "camera-default-title": ["POST only; projectID, documentSessionID: UUID; sourceID: positive camera ID", "title and expectedTitle: single-line camera default shot name, at most 4096 UTF-8 bytes"]],
         "descriptionActions": ["apply-description-favorite": "POST projectID/documentSessionID/cueID/favoriteID UUIDs and expectedNotes (65536 UTF-8 bytes); camera assignment enforced", "copy-previous-description": "POST projectID/documentSessionID/cueID UUIDs and expectedNotes; copies nearest earlier shot of the same camera in the same song", "description-review": "POST projectID/documentSessionID/cueID UUIDs; review and expectedReview typed booleans", "description-queue": "POST projectID/documentSessionID UUIDs; direction next | previous; expectedSelectedCueID UUID or null; selects only, never seeks"],
         "responses": ["202": "Validated and dispatched; check state for the result", "400": "Invalid command or arguments", "401": "Invalid or missing token", "403": "Read-only token cannot access control or Companion feedback", "409": "Current application state prevents this command", "413": "Request or HTTP headers exceed the advertised byte limit", "503": "Command handler unavailable"]]
    }

    private static func parse(_ object: [String: Any], query: Bool) throws -> RemoteCommand {
        guard let action = object["action"] as? String, actions.contains(action) else { throw RemoteCommandParseError("Unknown or missing action.") }
        var allowed: Set<String> = ["action"]
        switch action {
        case "camera": allowed.formUnion(["argument", "sourceID", "route", "index"])
        case "macro": allowed.insert("argument")
        case "select-song": allowed.formUnion(["argument", "songID"])
        case "seek": allowed.formUnion(["frame", "timecode"])
        case "shuttle": allowed.insert("key")
        case "playback-speed": allowed.insert("speed")
        case "seek-cue": allowed.insert("cueID")
        case "seek-marker": allowed.insert("markerID")
        case "rename-camera": allowed.formUnion(["sourceID", "name"])
        case "sync-camera-names": allowed.insert("names")
        case "choose-camera": allowed.formUnion(["requestID", "sourceID"])
        case "audio-mute": allowed.insert("muted")
        case "audio-volume": allowed.insert("volume")
        case "audio-output": allowed.insert("uid")
        case "navigate": allowed.formUnion(["direction", "wholeSetlist"])
        case "edit-cue": allowed.formUnion(["projectID", "documentSessionID", "cueID", "title", "notes", "expectedTitle", "expectedNotes"])
        case "camera-default-title": allowed.formUnion(["projectID", "documentSessionID", "sourceID", "title", "expectedTitle"])
        case "apply-description-favorite": allowed.formUnion(["projectID", "documentSessionID", "cueID", "favoriteID", "expectedNotes"])
        case "copy-previous-description": allowed.formUnion(["projectID", "documentSessionID", "cueID", "expectedNotes"])
        case "description-review": allowed.formUnion(["projectID", "documentSessionID", "cueID", "review", "expectedReview"])
        case "description-queue": allowed.formUnion(["projectID", "documentSessionID", "direction", "expectedSelectedCueID"])
        default: break
        }
        guard Set(object.keys).isSubset(of: allowed) else { throw RemoteCommandParseError("Unexpected field for action '\(action)'.") }
        func integer(_ key: String) throws -> Int64 {
            guard let value = object[key] else { throw RemoteCommandParseError("Missing integer '\(key)'.") }
            let text: String
            if query, let string = value as? String { text = string }
            else if let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() { text = number.stringValue }
            else { throw RemoteCommandParseError("'\(key)' must be an integer.") }
            guard !text.isEmpty, text.utf8.allSatisfy({ ($0 >= 48 && $0 <= 57) || $0 == 45 }), let number = Int64(text) else { throw RemoteCommandParseError("'\(key)' must be an integer.") }
            return number
        }
        func positive(_ key: String) throws -> Int {
            let value = try integer(key)
            guard value > 0, value <= Int64(Int32.max) else { throw RemoteCommandParseError("'\(key)' must be a positive integer.") }
            return Int(value)
        }
        func number(_ key: String, range: ClosedRange<Double>) throws -> Double {
            let value: Double?
            if query, let text = object[key] as? String { value = Double(text) }
            else if let number = object[key] as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() { value = number.doubleValue }
            else { value = nil }
            guard let value, value.isFinite, range.contains(value) else { throw RemoteCommandParseError("'\(key)' must be a number between \(range.lowerBound) and \(range.upperBound).") }
            return value
        }
        func uuid(_ key: String) throws -> UUID {
            guard let text = object[key] as? String, let value = UUID(uuidString: text) else { throw RemoteCommandParseError("'\(key)' must be a UUID.") }
            return value
        }
        func cameraName(_ value: Any?) throws -> String {
            guard let proposed = value as? String, proposed.count <= 256,
                  let name = try? SourceEditing.normalizedName(proposed) else { throw RemoteCommandParseError("Camera name must be a nonempty single line of at most 256 characters.") }
            return name
        }
        func boolean(_ key: String) throws -> Bool {
            if query, let text = object[key] as? String, ["true", "false"].contains(text) { return text == "true" }
            guard let value = object[key] as? NSNumber, CFGetTypeID(value) == CFBooleanGetTypeID() else {
                throw RemoteCommandParseError("'\(key)' must be a boolean.")
            }
            return value.boolValue
        }
        func metadata(_ key: String) throws -> String {
            guard let text = object[key] as? String, text.utf8.count <= 65_536 else {
                throw RemoteCommandParseError("'\(key)' must be a string of at most 65536 UTF-8 bytes.")
            }
            return text
        }
        switch action {
        case "arm": return .arm
        case "disarm": return .disarm
        case "resume": return .resume
        case "play": return .play
        case "stop": return .stop
        case "next": return .next
        case "previous": return .previous
        case "next-marker": return .nextMarker
        case "previous-marker": return .previousMarker
        case "record-start": return .recordStart
        case "record-stop": return .recordStop
        case "ltc-start": return .ltcStart
        case "ltc-stop": return .ltcStop
        case "capture-record-stop": return .captureRecordStop
        case "navigate":
            guard let raw = object["direction"] as? String, let direction = RemoteTimelineNavigationDirection(rawValue: raw) else {
                throw RemoteCommandParseError("'direction' must be previous-frame, next-frame, previous-cut or next-cut.")
            }
            return .navigateTimeline(direction: direction, wholeSetlist: try object["wholeSetlist"].map { _ in try boolean("wholeSetlist") } ?? false)
        case "edit-cue":
            guard !query else { throw RemoteCommandParseError("Use POST with JSON to edit cue metadata.") }
            let hasTitle = object["title"] != nil, hasNotes = object["notes"] != nil
            guard hasTitle || hasNotes, hasTitle == (object["expectedTitle"] != nil), hasNotes == (object["expectedNotes"] != nil) else {
                throw RemoteCommandParseError("Provide title with expectedTitle and/or notes with expectedNotes.")
            }
            return .editCue(.init(projectID: try uuid("projectID"), documentSessionID: try uuid("documentSessionID"), cueID: try uuid("cueID"),
                title: hasTitle ? try metadata("title") : nil, notes: hasNotes ? try metadata("notes") : nil,
                expectedTitle: hasTitle ? try metadata("expectedTitle") : nil, expectedNotes: hasNotes ? try metadata("expectedNotes") : nil))
        case "apply-description-favorite":
            guard !query else { throw RemoteCommandParseError("Use POST with JSON for description actions.") }
            return .applyDescriptionFavorite(.init(projectID: try uuid("projectID"), documentSessionID: try uuid("documentSessionID"),
                cueID: try uuid("cueID"), favoriteID: try uuid("favoriteID"), expectedNotes: try metadata("expectedNotes")))
        case "copy-previous-description":
            guard !query else { throw RemoteCommandParseError("Use POST with JSON for description actions.") }
            return .copyPreviousDescription(.init(projectID: try uuid("projectID"), documentSessionID: try uuid("documentSessionID"),
                cueID: try uuid("cueID"), expectedNotes: try metadata("expectedNotes")))
        case "description-review":
            guard !query else { throw RemoteCommandParseError("Use POST with JSON for description actions.") }
            return .descriptionReview(.init(projectID: try uuid("projectID"), documentSessionID: try uuid("documentSessionID"),
                cueID: try uuid("cueID"), review: try boolean("review"), expectedReview: try boolean("expectedReview")))
        case "description-queue":
            guard !query else { throw RemoteCommandParseError("Use POST with JSON for description actions.") }
            guard let direction = object["direction"] as? String, ["next", "previous"].contains(direction), object["expectedSelectedCueID"] != nil else {
                throw RemoteCommandParseError("Provide direction next | previous and expectedSelectedCueID (UUID or null).")
            }
            let selected = object["expectedSelectedCueID"] is NSNull ? nil : try uuid("expectedSelectedCueID")
            return .descriptionQueue(.init(projectID: try uuid("projectID"), documentSessionID: try uuid("documentSessionID"), forward: direction == "next", expectedSelectedCueID: selected))
        case "camera-default-title":
            guard !query else { throw RemoteCommandParseError("Use POST with JSON to edit camera defaults.") }
            let title = try metadata("title"), expectedTitle = try metadata("expectedTitle")
            guard title.utf8.count <= SourceEditing.maximumDefaultShotTitleBytes, expectedTitle.utf8.count <= SourceEditing.maximumDefaultShotTitleBytes,
                  (try? SourceEditing.normalizedDefaultShotTitle(title)) != nil,
                  (try? SourceEditing.normalizedDefaultShotTitle(expectedTitle)) != nil else {
                throw RemoteCommandParseError("Camera default shot names must be single-line strings of at most 4096 UTF-8 bytes.")
            }
            return .cameraDefaultTitle(.init(projectID: try uuid("projectID"), documentSessionID: try uuid("documentSessionID"),
                sourceID: try positive("sourceID"), title: title, expectedTitle: expectedTitle))
        case "shuttle":
            switch (object["key"] as? String)?.lowercased() {
            case "j": return .shuttle(.reverse)
            case "k": return .shuttle(.pause)
            case "l": return .shuttle(.forward)
            default: throw RemoteCommandParseError("'key' must be j, k or l.")
            }
        case "playback-speed":
            let value = try number("speed", range: -8...8)
            guard abs(value) >= 0.25 else { throw RemoteCommandParseError("Playback speed magnitude must be 0.25 through 8. Use shuttle K to pause.") }
            return .playbackSpeed(value)
        case "seek-cue": return .seekCue(id: try uuid("cueID"))
        case "seek-marker": return .seekMarker(id: try uuid("markerID"))
        case "rename-camera": return .renameCamera(sourceID: try positive("sourceID"), name: try cameraName(object["name"]))
        case "sync-camera-names":
            guard !query, let values = object["names"] as? [[String: Any]], (1...40).contains(values.count) else { throw RemoteCommandParseError("Use POST with names: an array containing 1–40 camera names.") }
            var seen = Set<Int>(), result: [RemoteCameraName] = []
            for value in values {
                guard Set(value.keys) == ["sourceID", "name"], let id = value["sourceID"] as? NSNumber,
                      CFGetTypeID(id) != CFBooleanGetTypeID(), id.doubleValue.rounded(.towardZero) == id.doubleValue,
                      id.doubleValue > 0, id.doubleValue <= Double(Int32.max), seen.insert(id.intValue).inserted else { throw RemoteCommandParseError("Each camera name needs one unique positive sourceID and a name.") }
                result.append(.init(sourceID: id.intValue, name: try cameraName(value["name"])))
            }
            return .syncCameraNames(result)
        case "choose-camera": return .chooseCamera(requestID: try uuid("requestID"), sourceID: try positive("sourceID"))
        case "audio-mute":
            if query, let text = object["muted"] as? String, ["true", "false"].contains(text) { return .audioMute(text == "true") }
            guard let value = object["muted"] as? NSNumber, CFGetTypeID(value) == CFBooleanGetTypeID() else { throw RemoteCommandParseError("'muted' must be a boolean.") }
            return .audioMute(value.boolValue)
        case "audio-volume": return .audioVolume(try number("volume", range: 0...1))
        case "audio-output":
            guard let uid = object["uid"] as? String, uid.utf8.count <= 512,
                  uid.rangeOfCharacter(from: .controlCharacters) == nil else { throw RemoteCommandParseError("'uid' must be an audio output UID, or an empty string for the system default.") }
            return .audioOutput(uid: uid)
        case "camera":
            guard !(object["argument"] != nil && object["sourceID"] != nil) else { throw RemoteCommandParseError("Use either argument or sourceID, not both.") }
            let source = try positive(object["sourceID"] == nil ? "argument" : "sourceID")
            let kind: RouteKind
            if let route = object["route"] {
                guard let text = route as? String else { throw RemoteCommandParseError("'route' must be program, preview or aux.") }
                switch text.lowercased() { case "program": kind = .program; case "preview": kind = .preview; case "aux": kind = .aux; default: throw RemoteCommandParseError("'route' must be program, preview or aux.") }
            } else { kind = .program }
            let index = try object["index"].map { _ in try positive("index") } ?? 1
            guard index <= 64 else { throw RemoteCommandParseError("'index' must be between 1 and 64.") }
            return .camera(sourceID: source, route: .init(kind: kind, index: index - 1))
        case "macro":
            let value = try integer("argument")
            guard value >= 0, value <= Int64(Int32.max) else { throw RemoteCommandParseError("Macro argument must be a nonnegative, zero-based index.") }
            return .macro(index: Int(value))
        case "select-song":
            guard (object["songID"] != nil) != (object["argument"] != nil) else { throw RemoteCommandParseError("Use exactly one songID or one-based argument.") }
            if let value = object["songID"] {
                guard let text = value as? String, let id = UUID(uuidString: text) else { throw RemoteCommandParseError("songID must be a UUID.") }
                return .selectSong(id: id)
            }
            return .selectSongIndex(index: try positive("argument"))
        case "seek":
            guard (object["frame"] != nil) != (object["timecode"] != nil) else { throw RemoteCommandParseError("Use exactly one frame or timecode.") }
            if object["frame"] != nil {
                let value = try integer("frame")
                guard value >= 0 else { throw RemoteCommandParseError("frame must be nonnegative.") }
                return .seekFrame(frame: value)
            }
            guard let text = object["timecode"] as? String, validTimecodeShape(text) else { throw RemoteCommandParseError("timecode must be HH:MM:SS:FF or HH:MM:SS;FF.") }
            return .seekTimecode(timecode: text)
        default: throw RemoteCommandParseError("Unknown action.")
        }
    }

    private static func validTimecodeShape(_ text: String) -> Bool {
        let bytes = Array(text.utf8)
        guard bytes.count == 11, bytes[2] == 58, bytes[5] == 58, bytes[8] == 58 || bytes[8] == 59 else { return false }
        for i in [0, 1, 3, 4, 6, 7, 9, 10] where bytes[i] < 48 || bytes[i] > 57 { return false }
        let h = Int(bytes[0] - 48) * 10 + Int(bytes[1] - 48)
        let m = Int(bytes[3] - 48) * 10 + Int(bytes[4] - 48)
        let s = Int(bytes[6] - 48) * 10 + Int(bytes[7] - 48)
        return h < 24 && m < 60 && s < 60 // Frame validity depends on the project's rate.
    }
}
