import Foundation

/// A readable fixed palette works in native and tablet views without storing
/// arbitrary CSS. Absence of a label retains the show's normal accent colour.
public enum SongColorLabel: String, Codable, CaseIterable, Identifiable, Sendable {
    case red, orange, yellow, green, teal, blue, purple, pink
    public var id: String { rawValue }
    public var titleKey: String { rawValue.capitalized }
    public var colorHex: String {
        switch self {
        case .red: return "#EC6B72"
        case .orange: return "#F2A15B"
        case .yellow: return "#E9CE68"
        case .green: return "#79CB91"
        case .teal: return "#65C9C3"
        case .blue: return "#74B4EE"
        case .purple: return "#B199E9"
        case .pink: return "#E996C3"
        }
    }
}

public enum SongMetadataError: Error, LocalizedError, Equatable {
    case descriptionTooLong, invalidDescription
    public var errorDescription: String? {
        switch self {
        case .descriptionTooLong: return "Song description is limited to 10000 characters."
        case .invalidDescription: return "Song description contains an unsupported control character."
        }
    }
}

public enum SongMetadata {
    public static let maximumDescriptionLength = 10_000
    public static func normalizedDescription(_ text: String) throws -> String? {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalized.count <= maximumDescriptionLength else { throw SongMetadataError.descriptionTooLong }
        guard !normalized.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) && $0 != "\n" && $0 != "\t" }) else {
            throw SongMetadataError.invalidDescription
        }
        return normalized.isEmpty ? nil : normalized
    }
}
