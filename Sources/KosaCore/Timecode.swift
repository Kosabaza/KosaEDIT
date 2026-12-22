import Foundation

public enum TimecodeError: Error, Equatable, LocalizedError {
    case malformed(String)
    case outOfRange(String)
    case skippedDropFrameLabel
    public var errorDescription: String? {
        switch self {
        case .malformed(let value): "Invalid timecode: \(value). Use HH:MM:SS:FF (HH:MM:SS;FF for drop frame)."
        case .outOfRange(let value): "Timecode component is out of range: \(value)."
        case .skippedDropFrameLabel: "Drop-frame labels 00 and 01 do not exist at the start of minutes other than every tenth minute."
        }
    }
}

public extension FrameRate {
    var framesPerDay: Int64 { dropFrame ? 2_589_408 : Int64(nominal * 86_400) }
    /// Frame duration as an exact fraction of a second.
    var frameDurationNumerator: Int64 { self == .fps2997 || self == .fps2997DF ? 1001 : 1 }
    var frameDurationDenominator: Int64 { self == .fps2997 || self == .fps2997DF ? 30_000 : Int64(nominal) }
}

/// SMPTE labels are converted to frame counts once; scheduling never compares floating point seconds.
public enum Timecode {
    public static func parse(_ text: String, rate: FrameRate) throws -> Int64 {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let chars = Array(value)
        guard chars.count == 11, chars[2] == ":", chars[5] == ":", chars[8] == ":" || (rate.dropFrame && chars[8] == ";") else { throw TimecodeError.malformed(text) }
        let components = value.split(whereSeparator: { $0 == ":" || $0 == ";" })
        guard components.count == 4, components.allSatisfy({ $0.count == 2 && $0.allSatisfy(\.isNumber) }),
              let hours = Int(components[0]), let minutes = Int(components[1]),
              let seconds = Int(components[2]), let frames = Int(components[3]) else { throw TimecodeError.malformed(text) }
        guard (0..<24).contains(hours), (0..<60).contains(minutes), (0..<60).contains(seconds), (0..<rate.nominal).contains(frames) else { throw TimecodeError.outOfRange(text) }
        guard !value.contains(";") || rate.dropFrame else { throw TimecodeError.malformed(text) }
        if rate.dropFrame && minutes % 10 != 0 && seconds == 0 && frames < 2 { throw TimecodeError.skippedDropFrameLabel }
        let totalMinutes = hours * 60 + minutes
        let nominalFrames = ((hours * 3600 + minutes * 60 + seconds) * rate.nominal) + frames
        let dropped = rate.dropFrame ? 2 * (totalMinutes - totalMinutes / 10) : 0
        return Int64(nominalFrames - dropped)
    }

    public static func normalized(_ frame: Int64, rate: FrameRate) -> Int64 {
        let remainder = frame % rate.framesPerDay
        return remainder < 0 ? remainder + rate.framesPerDay : remainder
    }

    public static func format(_ frame: Int64, rate: FrameRate) -> String {
        var labeled = normalized(frame, rate: rate)
        if rate.dropFrame {
            let tenMinuteBlocks = labeled / 17_982
            let remainder = labeled % 17_982
            labeled += 18 * tenMinuteBlocks
            if remainder >= 2 { labeled += 2 * ((remainder - 2) / 1_798) }
        }
        let nominal = Int64(rate.nominal)
        let ff = labeled % nominal
        let totalSeconds = labeled / nominal
        let ss = totalSeconds % 60
        let mm = totalSeconds / 60 % 60
        let hh = totalSeconds / 3600 % 24
        return String(format: "%02lld:%02lld:%02lld%@%02lld", hh, mm, ss, rate.dropFrame ? ";" : ":", ff)
    }

    public static func advancing(_ frame: Int64, by frames: Int64, rate: FrameRate) -> Int64 {
        normalized(normalized(frame, rate: rate) + frames % rate.framesPerDay, rate: rate)
    }

    /// Forward distance across midnight. Use only when direction is known (a seek may move backwards).
    public static func forwardDistance(from: Int64, to: Int64, rate: FrameRate) -> Int64 {
        normalized(normalized(to, rate: rate) - normalized(from, rate: rate), rate: rate)
    }
}
