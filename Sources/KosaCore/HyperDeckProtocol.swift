import Foundation

/// Project preferences only: an open project never reconnects or starts a deck.
public struct HyperDeckConfiguration: Codable, Equatable, Sendable {
    public var host: String
    public var port: Int
    public var pollInterval: Double
    public var loop: Bool
    public var singleClip: Bool
    public var playbackSpeed: Int
    public var recordingName: String
    public var chase: HyperDeckChaseConfiguration
    public init(host: String = "", port: Int = 9993, pollInterval: Double = 0.5, loop: Bool = false,
                singleClip: Bool = true, playbackSpeed: Int = 100, recordingName: String = "", chase: HyperDeckChaseConfiguration = .init()) {
        self.host = host; self.port = port; self.pollInterval = pollInterval; self.loop = loop
        self.singleClip = singleClip; self.playbackSpeed = playbackSpeed; self.recordingName = recordingName; self.chase = chase
    }
    enum CodingKeys: String, CodingKey { case host, port, pollInterval, loop, singleClip, playbackSpeed, recordingName, chase }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        host = try c.decodeIfPresent(String.self, forKey: .host) ?? ""
        port = try c.decodeIfPresent(Int.self, forKey: .port) ?? 9993
        pollInterval = try c.decodeIfPresent(Double.self, forKey: .pollInterval) ?? 0.5
        loop = try c.decodeIfPresent(Bool.self, forKey: .loop) ?? false
        singleClip = try c.decodeIfPresent(Bool.self, forKey: .singleClip) ?? true
        playbackSpeed = try c.decodeIfPresent(Int.self, forKey: .playbackSpeed) ?? 100
        recordingName = try c.decodeIfPresent(String.self, forKey: .recordingName) ?? ""
        chase = try c.decodeIfPresent(HyperDeckChaseConfiguration.self, forKey: .chase) ?? .init()
    }
    public var normalized: Self {
        .init(host: String(host.trimmingCharacters(in: .whitespacesAndNewlines).prefix(253)), port: (1...65535).contains(port) ? port : 9993,
              pollInterval: pollInterval.isFinite ? min(5, max(0.25, pollInterval)) : 0.5,
              loop: loop, singleClip: singleClip, playbackSpeed: min(800, max(-800, playbackSpeed)),
              recordingName: String(recordingName.prefix(100)), chase: chase.normalized)
    }
    public var hasValidAddress: Bool {
        let value = normalized.host
        return !value.isEmpty && !value.unicodeScalars.contains { CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0) }
    }
}

public struct HyperDeckProtocolError: LocalizedError, Equatable, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

public struct HyperDeckMessage: Equatable, Sendable {
    public let code: Int
    public let text: String
    public let lines: [String]
    public init(code: Int, text: String, lines: [String] = []) { self.code = code; self.text = text; self.lines = lines }
    public var isFailure: Bool { (100...199).contains(code) }
    public var isNotification: Bool { (500...599).contains(code) }
    public var fields: [String: String] {
        var value: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            value[String(line[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()] = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
        }
        return value
    }
}

/// CRLF/LF stream parser. UTF-8 is decoded only after a complete line arrives.
/// Limits are applied to both partial lines and complete multiline messages.
public struct HyperDeckMessageFramer: Sendable {
    private var bytes = Data()
    private var pending: HyperDeckMessage?
    private var body: [String] = []
    private var bodyBytes = 0
    public let maximumMessageBytes: Int
    public init(maximumMessageBytes: Int = 4 * 1024 * 1024) { self.maximumMessageBytes = max(64, maximumMessageBytes) }
    public mutating func append(_ data: Data) throws -> [HyperDeckMessage] {
        bytes.append(data)
        var result: [HyperDeckMessage] = []
        while let newline = bytes.firstIndex(of: 10) {
            let length = bytes.distance(from: bytes.startIndex, to: newline)
            guard length + bodyBytes <= maximumMessageBytes else { throw HyperDeckProtocolError("HyperDeck response exceeded the message limit.") }
            var lineData = bytes[..<newline]
            if lineData.last == 13 { lineData = lineData.dropLast() }
            guard let line = String(data: lineData, encoding: .utf8) else { throw HyperDeckProtocolError("HyperDeck returned invalid UTF-8.") }
            bytes.removeSubrange(...newline)
            if let header = pending {
                if line.isEmpty {
                    result.append(.init(code: header.code, text: header.text, lines: body)); pending = nil; body = []; bodyBytes = 0
                } else { body.append(line); bodyBytes += length + 1 }
            } else if !line.isEmpty {
                let prefix = line.prefix(3)
                guard prefix.count == 3, let code = Int(prefix), (100...599).contains(code), line.count >= 4,
                      line[line.index(line.startIndex, offsetBy: 3)] == " " else { throw HyperDeckProtocolError("HyperDeck returned a malformed response header.") }
                let text = String(line.dropFirst(4))
                let message = HyperDeckMessage(code: code, text: text)
                if text.hasSuffix(":") { pending = message; bodyBytes = length + 1 } else { result.append(message) }
            }
        }
        guard bytes.count + bodyBytes <= maximumMessageBytes else { throw HyperDeckProtocolError("HyperDeck response exceeded the message limit.") }
        return result
    }
}

public enum HyperDeckCommand: Equatable, Sendable {
    case play(speed: Int = 100, loop: Bool = false, singleClip: Bool = true)
    case pause, stop, record(name: String), gotoClip(Int), gotoClipFrame(clipID: Int, frame: Int64), gotoTimelineFrame(Int64), gotoTimecode(String), stepFrames(Int), jogTimecode(String), shuttle(Int), remoteOverride(Bool)
    public var name: String {
        switch self { case .play: return "play"; case .pause, .stop: return "stop"; case .record: return "record"
        case .gotoClip, .gotoClipFrame, .gotoTimelineFrame, .gotoTimecode, .stepFrames: return "goto"; case .jogTimecode: return "jog"; case .shuttle: return "shuttle"; case .remoteOverride: return "remote" }
    }
    public var requiredParameters: [String] {
        switch self {
        case .play: return ["speed", "loop", "single clip"]
        case .record(let name): return name.isEmpty ? [] : ["name"]
        case .gotoClip: return ["clip id"]; case .gotoClipFrame: return ["clip id", "clip"]; case .gotoTimelineFrame: return ["timeline"]; case .gotoTimecode: return ["timecode"]; case .stepFrames: return ["timeline"]
        case .jogTimecode: return ["timecode"]; case .shuttle: return ["speed"]; case .remoteOverride: return ["override"]; default: return []
        }
    }
    public func wire() throws -> String {
        switch self {
        case let .play(speed, loop, single):
            guard (-1600...1600).contains(speed) else { throw HyperDeckProtocolError("HyperDeck playback speed is out of range.") }
            return "play: speed: \(speed) loop: \(loop) single clip: \(single)\r\n"
        case .pause, .stop: return "stop\r\n"
        case .record(let name):
            guard name.count <= 100, !name.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) || $0 == ":" }) else {
                throw HyperDeckProtocolError("The HyperDeck recording name cannot contain control characters or a colon.")
            }
            return name.isEmpty ? "record\r\n" : "record: name: \(name)\r\n"
        case .gotoClip(let id):
            guard id > 0 else { throw HyperDeckProtocolError("Choose a valid HyperDeck clip.") }
            return "goto: clip id: \(id)\r\n"
        case let .gotoClipFrame(id, frame):
            guard id > 0, frame >= 0, frame <= 10_000_000 else { throw HyperDeckProtocolError("HyperDeck clip position is out of range.") }
            return "goto: clip id: \(id) clip: \(frame)\r\n"
        case .gotoTimelineFrame(let frame):
            guard frame >= 0, frame <= 10_000_000 else { throw HyperDeckProtocolError("HyperDeck timeline position is out of range.") }
            return "goto: timeline: \(frame)\r\n"
        case .gotoTimecode(let timecode):
            guard Self.isTimecode(timecode) else { throw HyperDeckProtocolError("Enter a HyperDeck timecode as HH:MM:SS:FF.") }
            return "goto: timecode: \(timecode)\r\n"
        case .stepFrames(let frames):
            guard frames != 0, (-1_000_000...1_000_000).contains(frames) else { throw HyperDeckProtocolError("HyperDeck frame step is out of range.") }
            return "goto: timeline: \(frames > 0 ? "+" : "")\(frames)\r\n"
        case .jogTimecode(let timecode):
            let unsigned = timecode.hasPrefix("+") || timecode.hasPrefix("-") ? String(timecode.dropFirst()) : timecode
            guard Self.isTimecode(unsigned) else { throw HyperDeckProtocolError("Enter a HyperDeck timecode as HH:MM:SS:FF.") }
            return "jog: timecode: \(timecode)\r\n"
        case .shuttle(let speed):
            guard (-1600...1600).contains(speed) else { throw HyperDeckProtocolError("HyperDeck shuttle speed is out of range.") }
            return "shuttle: speed: \(speed)\r\n"
        case .remoteOverride(let enable): return "remote: override: \(enable)\r\n"
        }
    }
    public static func isTimecode(_ value: String) -> Bool {
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 4, parts.allSatisfy({ $0.count == 2 && $0.allSatisfy({ $0.isASCII && $0.isNumber }) }),
              let hour = Int(parts[0]), let minute = Int(parts[1]), let second = Int(parts[2]), let frame = Int(parts[3]) else { return false }
        return hour < 24 && minute < 60 && second < 60 && frame < 60
    }
}

public struct HyperDeckClip: Identifiable, Equatable, Sendable {
    public let id: Int
    public let name: String
    public let startTimecode: String
    public let duration: String
    public init(id: Int, name: String, startTimecode: String, duration: String) { self.id = id; self.name = name; self.startTimecode = startTimecode; self.duration = duration }
    /// Version 1: the final two timecodes follow the entire, possibly spaced filename.
    public static func parse(_ line: String) -> Self? {
        guard let colon = line.firstIndex(of: ":"), let id = Int(line[..<colon]), id > 0 else { return nil }
        let tokens = line[line.index(after: colon)...].split(whereSeparator: { $0.isWhitespace })
        guard tokens.count >= 3 else { return nil }
        // Version 2 also occurs when another client has changed the deck response format.
        if tokens.count >= 5, tokens.prefix(4).allSatisfy({ HyperDeckCommand.isTimecode(String($0)) }) {
            return .init(id: id, name: tokens.dropFirst(4).joined(separator: " "), startTimecode: String(tokens[0]), duration: String(tokens[1]))
        }
        guard HyperDeckCommand.isTimecode(String(tokens[tokens.count - 2])), HyperDeckCommand.isTimecode(String(tokens.last!)) else { return nil }
        return .init(id: id, name: tokens.dropLast(2).joined(separator: " "), startTimecode: String(tokens[tokens.count - 2]), duration: String(tokens.last!))
    }
}

public struct HyperDeckCapabilities: Equatable, Sendable {
    public let commands: [String: Set<String>]
    public init(commands: [String: Set<String>]) { self.commands = commands }
    public func supports(_ command: HyperDeckCommand) -> Bool {
        guard let parameters = commands[command.name] else { return false }
        return command.requiredParameters.allSatisfy(parameters.contains)
    }
    public static func parse(xml: String) -> Self? {
        final class Delegate: NSObject, XMLParserDelegate {
            var commands: [String: Set<String>] = [:]
            var current: String?
            func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes a: [String: String]) {
                if elementName == "command", let name = a["name"] { current = name; commands[name] = [] }
                if elementName == "parameter", let name = a["name"], let current { commands[current, default: []].insert(name) }
            }
            func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
                if elementName == "command" { current = nil }
            }
            func parser(_ parser: XMLParser, resolveExternalEntityName name: String, systemID: String?) -> Data? { nil }
        }
        guard let data = xml.data(using: .utf8), data.count <= 1024 * 1024 else { return nil }
        let parser = XMLParser(data: data); let delegate = Delegate(); parser.delegate = delegate; parser.shouldResolveExternalEntities = false
        guard parser.parse(), !delegate.commands.isEmpty else { return nil }
        return .init(commands: delegate.commands)
    }
}

public struct HyperDeckSnapshot: Equatable, Sendable {
    public var model = ""
    public var protocolVersion = ""
    public var softwareVersion = ""
    public var deviceName = ""
    public var status = "unknown"
    public var speed = 0
    public var timecode = "--:--:--:--"
    public var displayTimecode = "--:--:--:--"
    public var videoFormat = ""
    public var timelineFrame: Int64?
    public var clipID: Int?
    public var slotID: Int?
    public var slotCount = 0
    public var slotStatus = "unknown"
    public var slotBlocked = false
    public var volumeName = ""
    public var remainingRecordingSeconds: Int?
    public var remoteEnabled = false
    public var remoteOverride = false
    public var loop = false
    public var singleClip = true
    public var clips: [HyperDeckClip] = []
    public var capabilities: HyperDeckCapabilities?
    public init() {}
    /// Interlaced format numbers describe fields; timeline frames are half that rate.
    public var videoFrameRate: Double? {
        let value = videoFormat.lowercased()
        guard let marker = value.lastIndex(where: { $0 == "p" || $0 == "i" }) else { return nil }
        let label = String(value[value.index(after: marker)...])
        let rate: Double?
        switch label {
        case "23976", "23.98", "23.976": rate = 24_000.0 / 1001
        case "2997", "29.97": rate = 30_000.0 / 1001
        case "5994", "59.94": rate = 60_000.0 / 1001
        default: rate = Double(label)
        }
        return rate.map { value[marker] == "i" ? $0 / 2 : $0 }
    }
    public var canControl: Bool { remoteEnabled || remoteOverride }
    public var isRecording: Bool { status == "record" }
    public mutating func apply(_ message: HyperDeckMessage) {
        let f = message.fields
        switch message.code {
        case 500, 204:
            model = f["model"] ?? model; protocolVersion = f["protocol version"] ?? protocolVersion
            softwareVersion = f["software version"] ?? softwareVersion; deviceName = f["name"] ?? deviceName
            slotCount = f["slot count"].flatMap(Int.init) ?? slotCount
        case 208, 508:
            status = f["status"] ?? status; speed = f["speed"].flatMap(Int.init) ?? speed
            timecode = f["timecode"] ?? timecode; displayTimecode = f["display timecode"] ?? displayTimecode
            timelineFrame = f["timeline"].flatMap(Int64.init) ?? timelineFrame
            videoFormat = f["video format"] ?? videoFormat; loop = f["loop"].map { $0 == "true" } ?? loop
            singleClip = f["single clip"].map { $0 == "true" } ?? singleClip
            if let value = f["clip id"] { clipID = Int(value) }; if let value = f["slot id"] { slotID = Int(value) }
        case 513: displayTimecode = f["display timecode"] ?? f["timecode"] ?? displayTimecode
        case 210, 510:
            remoteEnabled = f["enabled"].map { $0 == "true" } ?? remoteEnabled
            remoteOverride = f["override"].map { $0 == "true" } ?? remoteOverride
        case 202, 502:
            slotStatus = f["status"] ?? slotStatus; slotBlocked = f["blocked"].map { $0 == "true" } ?? slotBlocked; slotID = f["slot id"].flatMap(Int.init) ?? slotID
            volumeName = f["volume name"] ?? volumeName
            if let value = f["recording time"] { remainingRecordingSeconds = Int(value) }
        case 205:
            clips = message.lines.compactMap(HyperDeckClip.parse)
        case 212:
            capabilities = HyperDeckCapabilities.parse(xml: message.lines.joined(separator: "\n"))
        default: break
        }
    }
}
