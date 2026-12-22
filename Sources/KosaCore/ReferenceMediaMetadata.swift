import Foundation

/// Timecode stored in the media container; independent of the show clock.
public struct EmbeddedVideoTimecode: Codable, Equatable, Sendable {
    public var startFrame: Int64
    public var nominalFrameRate: Int
    public var dropFrame: Bool
    public var rateNumerator: Int
    public var rateDenominator: Int
    public var source: String
    public init(startFrame: Int64, nominalFrameRate: Int, dropFrame: Bool, rateNumerator: Int? = nil, rateDenominator: Int = 1, source: String) {
        self.startFrame = startFrame; self.nominalFrameRate = nominalFrameRate; self.dropFrame = dropFrame
        self.rateNumerator = rateNumerator ?? nominalFrameRate; self.rateDenominator = rateDenominator; self.source = source
    }
    public var actualFrameRate: Double { rateDenominator > 0 ? Double(rateNumerator) / Double(rateDenominator) : 0 }
    public var isValid: Bool { startFrame >= 0 && (1...120).contains(nominalFrameRate) && rateNumerator > 0 && rateDenominator > 0 && (!dropFrame || nominalFrameRate == 30 || nominalFrameRate == 60) }
    public var label: String {
        guard isValid else { return "—" }
        let fps = Int64(nominalFrameRate)
        var value = startFrame
        if dropFrame {
            let skipped = fps / 15
            let tenMinutes = fps * 600 - skipped * 9
            let minute = fps * 60 - skipped
            let day = tenMinutes * 6 * 24
            value %= day
            let blocks = value / tenMinutes, remainder = value % tenMinutes
            value += skipped * 9 * blocks
            if remainder >= skipped { value += skipped * ((remainder - skipped) / minute) }
        } else { value %= fps * 86_400 }
        return String(format: "%02lld:%02lld:%02lld%@%02lld", value / (fps * 3600), value / (fps * 60) % 60, value / fps % 60, dropFrame ? ";" : ":", value % fps)
    }
    /// Integer rates (for example 50→25) share the same label clock. Their
    /// frame fraction is converted to the nearest project frame. Fractional
    /// NDF clocks must have the same actual/nominal ratio to avoid timecode drift.
    /// Drop-frame labels require the identical project rate and numbering mode.
    public func projectFrame(sourceInSeconds: Double, rate: FrameRate) -> Int64? {
        guard isValid, sourceInSeconds.isFinite, sourceInSeconds >= 0, dropFrame == rate.dropFrame else { return nil }
        let base: Int64
        if dropFrame {
            guard nominalFrameRate == rate.nominal, abs(actualFrameRate - rate.actual) < 0.01, let parsed = try? Timecode.parse(label, rate: rate) else { return nil }
            base = parsed
        } else {
            guard abs(actualFrameRate / Double(nominalFrameRate) - rate.actual / Double(rate.nominal)) < 0.000_01 else { return nil }
            let day = Int64(nominalFrameRate) * 86_400
            base = Int64((Double(startFrame % day) * Double(rate.nominal) / Double(nominalFrameRate)).rounded())
        }
        let offset = sourceInSeconds * rate.actual
        guard offset < Double(Int64.max) else { return nil }
        let rounded = Int64(offset.rounded())
        guard base <= Int64.max - rounded else { return nil }
        return base + rounded
    }
    public static func fromLabel(_ label: String, rateNumerator: Int, rateDenominator: Int, source: String) -> EmbeddedVideoTimecode? {
        guard rateNumerator > 0, rateDenominator > 0 else { return nil }
        let fps = Int((Double(rateNumerator) / Double(rateDenominator)).rounded())
        guard (1...120).contains(fps) else { return nil }
        let parts = label.trimmingCharacters(in: .whitespacesAndNewlines).split(whereSeparator: { $0 == ":" || $0 == ";" })
        guard parts.count == 4, let h = Int64(parts[0]), let m = Int64(parts[1]), let s = Int64(parts[2]), let f = Int64(parts[3]),
              (0..<24).contains(h), (0..<60).contains(m), (0..<60).contains(s), (0..<Int64(fps)).contains(f) else { return nil }
        let df = label.contains(";")
        guard !df || fps == 30 || fps == 60 else { return nil }
        let skip = Int64(fps / 15)
        guard !df || m.isMultiple(of: 10) || s != 0 || f >= skip else { return nil }
        var frame = ((h * 60 + m) * 60 + s) * Int64(fps) + f
        if df { let minutes = h * 60 + m; frame -= skip * (minutes - minutes / 10) }
        return .init(startFrame: frame, nominalFrameRate: fps, dropFrame: df, rateNumerator: rateNumerator, rateDenominator: rateDenominator, source: source)
    }
}

public struct ReferenceMediaMetadata: Codable, Equatable, Sendable {
    public var durationSeconds: Double?
    public var videoFrameRate: Double?
    public var codec: String?
    public var container: String?
    public var embeddedTimecode: EmbeddedVideoTimecode?
    public var inspectionSource: String
    public init(durationSeconds: Double? = nil, videoFrameRate: Double? = nil, codec: String? = nil, container: String? = nil, embeddedTimecode: EmbeddedVideoTimecode? = nil, inspectionSource: String = "") {
        self.durationSeconds = durationSeconds; self.videoFrameRate = videoFrameRate; self.codec = codec; self.container = container
        self.embeddedTimecode = embeddedTimecode; self.inspectionSource = inspectionSource
    }
}

public enum MediaMetadataError: Error, Equatable { case malformed, unsupported, ambiguous, nonzeroTrackOrigin }

/// Bounded MXF header KLV reader for standard local sets. It reads metadata only,
/// never essence, and resolves material-package tracks to their timecode component.
/// Standard properties are described by SMPTE 377M; this is not a video decoder.
public enum MXFTimecodeMetadata {
    private struct MetadataSet { let kind: UInt8; let values: [UInt16: Data] }
    public static func read(url: URL) throws -> EmbeddedVideoTimecode? {
        let file = try FileHandle(forReadingFrom: url); defer { try? file.close() }
        return try parse(file.read(upToCount: 8 * 1024 * 1024) ?? Data())
    }
    public static func parse(_ data: Data) throws -> EmbeddedVideoTimecode? {
        let bytes = [UInt8](data)
        guard bytes.count >= 20 else { throw MediaMetadataError.malformed }
        let signature: [UInt8] = [0x06, 0x0e, 0x2b, 0x34]
        var cursor = 0
        while cursor + 16 < bytes.count && cursor < 65_536 && Array(bytes[cursor..<cursor + 4]) != signature { cursor += 1 }
        guard cursor < 65_536, cursor + 16 < bytes.count else { throw MediaMetadataError.unsupported }
        var sets: [Data: MetadataSet] = [:], components: [EmbeddedVideoTimecode] = [], primer: [UInt16: UInt16] = [:]
        var mappedPrimerTags: Set<UInt16> = []
        while cursor + 17 <= bytes.count {
            guard Array(bytes[cursor..<cursor + 4]) == signature else { break }
            let key = Array(bytes[cursor..<cursor + 16]); cursor += 16
            let first = bytes[cursor]; cursor += 1
            var length = UInt64(first)
            if first & 0x80 != 0 {
                let count = Int(first & 0x7f)
                guard count > 0, count <= 8, cursor + count <= bytes.count else { throw MediaMetadataError.malformed }
                length = 0
                for byte in bytes[cursor..<cursor + count] { length = length << 8 | UInt64(byte) }
                cursor += count
            }
            // Stop at essence, even if the sampled header includes video bytes.
            if key[4] == 0x01 && key[8...11].elementsEqual([0x0d, 0x01, 0x03, 0x01]) { break }
            guard length <= UInt64(bytes.count - cursor) else {
                if key[4...6].elementsEqual([0x02, 0x53, 0x01]) { throw MediaMetadataError.malformed }
                break
            }
            let end = cursor + Int(length)
            let isPrimer = key[4...6].elementsEqual([0x02, 0x05, 0x01]) && key[8...15].elementsEqual([0x0d, 0x01, 0x02, 0x01, 0x01, 0x05, 0x01, 0x00])
            if isPrimer {
                guard end - cursor >= 8, let count = integer(bytes[cursor..<cursor + 4]), let itemSize = integer(bytes[cursor + 4..<cursor + 8]),
                      itemSize == 18, count <= 65_536, end - cursor == 8 + Int(count) * 18 else { throw MediaMetadataError.malformed }
                primer = [:]; mappedPrimerTags = []
                for index in 0..<Int(count) {
                    let at = cursor + 8 + index * 18
                    let tag = UInt16(bytes[at]) << 8 | UInt16(bytes[at + 1])
                    guard !mappedPrimerTags.contains(tag) else { throw MediaMetadataError.malformed }
                    mappedPrimerTags.insert(tag)
                    var ul = Array(bytes[at + 2..<at + 18]); ul[7] = 0
                    if let canonical = propertyTags[Data(ul)] { primer[tag] = canonical }
                }
            }
            let isSet = key[4...6].elementsEqual([0x02, 0x53, 0x01]) && key[8...13].elementsEqual([0x0d, 0x01, 0x01, 0x01, 0x01, 0x01])
            if isSet {
                var values: [UInt16: Data] = [:], at = cursor
                while at < end {
                    guard at + 4 <= end else { throw MediaMetadataError.malformed }
                    let localTag = UInt16(bytes[at]) << 8 | UInt16(bytes[at + 1])
                    let count = Int(bytes[at + 2]) << 8 | Int(bytes[at + 3]); at += 4
                    guard count <= end - at else { throw MediaMetadataError.malformed }
                    let tag = primer[localTag] ?? (!mappedPrimerTags.contains(localTag) && localTag < 0x8000 ? localTag : nil)
                    if let tag {
                        guard values[tag] == nil else { throw MediaMetadataError.malformed }
                        values[tag] = Data(bytes[at..<at + count])
                    }
                    at += count
                }
                let set = MetadataSet(kind: key[14], values: values)
                if let uid = values[0x3c0a], uid.count == 16 { sets[uid] = set }
                if let tc = timecode(set) { components.append(tc) }
            }
            cursor = end
        }
        var resolved: [EmbeddedVideoTimecode] = []
        for package in sets.values where package.kind == 0x36 {
            for trackID in references(package.values[0x4403]) {
                guard let track = sets[trackID], let sequenceID = track.values[0x4803], let sequence = sets[sequenceID] else { continue }
                let candidates = sequence.kind == 0x14 ? [sequence] : references(sequence.values[0x1001]).compactMap { sets[$0] }
                for component in candidates {
                    guard var tc = timecode(component) else { continue }
                    if let origin = track.values[0x4b02], origin.count != 8 || integer(origin) != 0 { throw MediaMetadataError.nonzeroTrackOrigin }
                    if let rational = track.values[0x4b01], rational.count == 8,
                       let numerator = integer(rational.prefix(4)), let denominator = integer(rational.suffix(4)), numerator > 0, denominator > 0 {
                        tc.rateNumerator = Int(numerator); tc.rateDenominator = Int(denominator)
                    }
                    resolved.append(tc)
                }
            }
        }
        let available = resolved.isEmpty ? components : resolved
        guard let first = available.first else { return nil }
        guard available.allSatisfy({ $0.startFrame == first.startFrame && $0.nominalFrameRate == first.nominalFrameRate && $0.dropFrame == first.dropFrame && abs($0.actualFrameRate - first.actualFrameRate) < 0.01 }) else { throw MediaMetadataError.ambiguous }
        return first
    }
    // SMPTE register property ULs; byte 7 (registry version) is normalized.
    private static let propertyTags: [Data: UInt16] = {
        let definitions: [(UInt16, [UInt8])] = [
            (0x3c0a, [0x01,0x01,0x15,0x02,0,0,0,0]),
            (0x4403, [0x06,0x01,0x01,0x04,0x06,0x05,0,0]),
            (0x4803, [0x06,0x01,0x01,0x04,0x02,0x04,0,0]),
            (0x4b01, [0x05,0x30,0x04,0x05,0,0,0,0]),
            (0x4b02, [0x07,0x02,0x01,0x03,0x01,0x03,0,0]),
            (0x1001, [0x06,0x01,0x01,0x04,0x06,0x09,0,0]),
            (0x1501, [0x07,0x02,0x01,0x03,0x01,0x05,0,0]),
            (0x1502, [0x04,0x04,0x01,0x01,0x02,0x06,0,0]),
            (0x1503, [0x04,0x04,0x01,0x01,0x05,0,0,0])
        ]
        return Dictionary(uniqueKeysWithValues: definitions.map { (Data([0x06,0x0e,0x2b,0x34,0x01,0x01,0x01,0] + $0.1), $0.0) })
    }()
    private static func timecode(_ set: MetadataSet) -> EmbeddedVideoTimecode? {
        guard set.kind == 0x14, let start = set.values[0x1501], start.count == 8, let frame = integer(start), frame <= UInt64(Int64.max),
              let rate = set.values[0x1502], rate.count == 2, let fps = integer(rate),
              let drop = set.values[0x1503], drop.count == 1, let flag = drop.first, flag <= 1 else { return nil }
        let tc = EmbeddedVideoTimecode(startFrame: Int64(frame), nominalFrameRate: Int(fps), dropFrame: flag == 1, source: "MXF header timecode")
        return tc.isValid ? tc : nil
    }
    private static func integer<S: Sequence>(_ bytes: S) -> UInt64? where S.Element == UInt8 {
        var value: UInt64 = 0, count = 0
        for byte in bytes { guard count < 8 else { return nil }; value = value << 8 | UInt64(byte); count += 1 }
        return count > 0 ? value : nil
    }
    private static func references(_ data: Data?) -> [Data] {
        guard let data, data.count >= 8, let count = integer(data.prefix(4)), let size = integer(data.dropFirst(4).prefix(4)), size == 16,
              count <= 4096, data.count == 8 + Int(count) * 16 else { return [] }
        return (0..<Int(count)).map { index in Data(data[(8 + index * 16)..<(24 + index * 16)]) }
    }
}

/// Parses the documented ffprobe JSON format without running external tools.
public enum FFprobeMetadataJSON {
    public static func parse(_ data: Data) throws -> ReferenceMediaMetadata {
        struct Stream: Decodable { var codec_type: String?; var codec_name: String?; var avg_frame_rate: String?; var r_frame_rate: String?; var duration: String?; var tags: [String: String]? }
        struct Format: Decodable { var format_name: String?; var duration: String?; var tags: [String: String]? }
        struct Document: Decodable { var streams: [Stream]?; var format: Format? }
        let document = try JSONDecoder().decode(Document.self, from: data)
        let stream = document.streams?.first { $0.codec_type == "video" }
        func rational(_ text: String?) -> (Int, Int)? {
            guard let parts = text?.split(separator: "/"), parts.count == 2, let n = Int(parts[0]), let d = Int(parts[1]), n > 0, d > 0 else { return nil }
            return (n, d)
        }
        let rate = rational(stream?.avg_frame_rate) ?? rational(stream?.r_frame_rate)
        let labels = [document.format?.tags?["timecode"], stream?.tags?["timecode"]].compactMap { $0 }
        let timecodes = rate.map { rate in labels.compactMap { EmbeddedVideoTimecode.fromLabel($0, rateNumerator: rate.0, rateDenominator: rate.1, source: "ffprobe container timecode") } } ?? []
        if let first = timecodes.first, timecodes.contains(where: { $0.label != first.label || $0.nominalFrameRate != first.nominalFrameRate || $0.dropFrame != first.dropFrame }) { throw MediaMetadataError.ambiguous }
        let tc = timecodes.first
        let duration = (document.format?.duration ?? stream?.duration).flatMap(Double.init)
        return .init(durationSeconds: duration.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }, videoFrameRate: rate.map { Double($0.0) / Double($0.1) },
                     codec: stream?.codec_name, container: document.format?.format_name, embeddedTimecode: tc, inspectionSource: "ffprobe")
    }
}
