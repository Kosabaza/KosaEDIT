import Foundation

/// Reusable instructions belong to a project and may be shared by several cameras.
/// Choosing an instruction copies its text into Shot.notes; shots never retain a
/// reference to this catalog, so later list edits cannot change an existing cue.
public struct ShotDescriptionList: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var descriptions: [String]
    public var cameraIDs: [Int]
    public var appliesToAllCameras: Bool

    public init(id: UUID = UUID(), name: String, descriptions: [String] = [], cameraIDs: [Int] = [], appliesToAllCameras: Bool = true) {
        self.id = id
        self.name = name
        self.descriptions = descriptions
        self.cameraIDs = cameraIDs
        self.appliesToAllCameras = appliesToAllCameras
    }
}

public enum ShotDescriptionCatalogError: Error, LocalizedError, Equatable, Sendable {
    case tooManyLists, duplicateID, emptyName, nameTooLong, descriptionTooLong, descriptionTooManyBytes, tooManyDescriptions, invalidText, unknownCamera

    public var errorDescription: String? {
        switch self {
        case .tooManyLists: return "The project supports at most 128 shot description lists."
        case .duplicateID: return "Shot description list IDs must be unique."
        case .emptyName: return "Enter a name for each shot description list."
        case .nameTooLong: return "Shot description list names must have at most 80 characters."
        case .descriptionTooLong: return "Shot descriptions must have at most 4096 characters."
        case .descriptionTooManyBytes: return "Shot descriptions must have at most 65,536 UTF-8 bytes."
        case .tooManyDescriptions: return "Shot description lists support at most 512 descriptions each."
        case .invalidText: return "Shot description lists cannot contain control characters other than tabs and line breaks."
        case .unknownCamera: return "Shot description lists reference a camera that no longer exists."
        }
    }
}

public enum ShotDescriptionCatalog {
    public static let maximumLists = 128
    public static let maximumDescriptionsPerList = 512
    public static let maximumNameLength = 80
    public static let maximumDescriptionLength = 4096
    public static let maximumDescriptionBytes = 65_536
    private static let unsupportedControls = CharacterSet.controlCharacters.subtracting(CharacterSet(charactersIn: "\t\r\n"))

    /// An empty, explicitly assigned camera set is an unassigned list.
    public static func lists(for cameraID: Int, in lists: [ShotDescriptionList]) -> [ShotDescriptionList] {
        lists.filter { $0.appliesToAllCameras || $0.cameraIDs.contains(cameraID) }
    }

    public static func descriptions(for cameraID: Int, in lists: [ShotDescriptionList]) -> [String] {
        var seen: Set<String> = []
        return self.lists(for: cameraID, in: lists).flatMap(\.descriptions).filter { seen.insert($0).inserted }
    }

    /// Returns a normalized copy in the original list and entry order. Unlike
    /// shot titles, descriptions retain internal whitespace and multiple lines.
    public static func validated(_ lists: [ShotDescriptionList], cameraIDs: Set<Int>) throws -> [ShotDescriptionList] {
        guard lists.count <= maximumLists else { throw ShotDescriptionCatalogError.tooManyLists }
        var seenIDs: Set<UUID> = []
        return try lists.map { original in
            guard seenIDs.insert(original.id).inserted else { throw ShotDescriptionCatalogError.duplicateID }
            var result = original
            result.name = try normalizedName(original.name)
            guard !result.name.isEmpty else { throw ShotDescriptionCatalogError.emptyName }
            guard result.name.count <= maximumNameLength else { throw ShotDescriptionCatalogError.nameTooLong }

            var seenDescriptions: Set<String> = []
            result.descriptions = []
            for proposed in original.descriptions {
                let description = try normalizedDescription(proposed)
                guard description.count <= maximumDescriptionLength else { throw ShotDescriptionCatalogError.descriptionTooLong }
                guard description.utf8.count <= maximumDescriptionBytes else { throw ShotDescriptionCatalogError.descriptionTooManyBytes }
                if !description.isEmpty, seenDescriptions.insert(description).inserted { result.descriptions.append(description) }
                guard result.descriptions.count <= maximumDescriptionsPerList else { throw ShotDescriptionCatalogError.tooManyDescriptions }
            }

            var seenCameras: Set<Int> = []
            result.cameraIDs = try original.cameraIDs.filter { cameraID in
                guard cameraIDs.contains(cameraID) else { throw ShotDescriptionCatalogError.unknownCamera }
                return seenCameras.insert(cameraID).inserted
            }
            return result
        }
    }

    private static func normalizedName(_ text: String) throws -> String {
        try rejectUnsupportedControls(in: text)
        return text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static func normalizedDescription(_ text: String) throws -> String {
        try rejectUnsupportedControls(in: text)
        return text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func rejectUnsupportedControls(in text: String) throws {
        guard text.rangeOfCharacter(from: unsupportedControls) == nil else { throw ShotDescriptionCatalogError.invalidText }
    }
}
