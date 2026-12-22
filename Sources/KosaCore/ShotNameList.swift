import Foundation

/// Reusable shot titles belong to a project, and may be shared by several cameras.
public struct ShotNameList: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var titles: [String]
    public var cameraIDs: [Int]
    public var appliesToAllCameras: Bool

    public init(id: UUID = UUID(), name: String, titles: [String] = [], cameraIDs: [Int] = [], appliesToAllCameras: Bool = true) {
        self.id = id
        self.name = name
        self.titles = titles
        self.cameraIDs = cameraIDs
        self.appliesToAllCameras = appliesToAllCameras
    }
}

public enum ShotNameCatalogError: Error, LocalizedError, Equatable, Sendable {
    case tooManyLists, duplicateID, emptyName, nameTooLong, titleTooLong, tooManyTitles, invalidText, unknownCamera

    public var errorDescription: String? {
        switch self {
        case .tooManyLists: return "The project supports at most 128 shot name lists."
        case .duplicateID: return "Shot name list IDs must be unique."
        case .emptyName: return "Enter a name for each shot name list."
        case .nameTooLong: return "Shot name list names must have at most 80 characters."
        case .titleTooLong: return "Shot titles must have at most 256 characters."
        case .tooManyTitles: return "Shot name lists support at most 512 titles each."
        case .invalidText: return "Shot name lists cannot contain control characters."
        case .unknownCamera: return "Shot name lists reference a camera that no longer exists."
        }
    }
}

public enum ShotNameCatalog {
    public static let maximumLists = 128
    public static let maximumTitlesPerList = 512
    public static let maximumNameLength = 80
    public static let maximumTitleLength = 256

    /// An empty, explicitly assigned camera set is an unassigned list.
    public static func lists(for cameraID: Int, in lists: [ShotNameList]) -> [ShotNameList] {
        lists.filter { $0.appliesToAllCameras || $0.cameraIDs.contains(cameraID) }
    }

    public static func titles(for cameraID: Int, in lists: [ShotNameList]) -> [String] {
        var seen: Set<String> = []
        return self.lists(for: cameraID, in: lists).flatMap(\.titles).filter { seen.insert($0).inserted }
    }

    /// Validation returns a normalized copy. List and title order remain stable,
    /// and title spelling/case remains available for the operator to choose.
    public static func validated(_ lists: [ShotNameList], cameraIDs: Set<Int>) throws -> [ShotNameList] {
        guard lists.count <= maximumLists else { throw ShotNameCatalogError.tooManyLists }
        var seenIDs: Set<UUID> = []
        return try lists.map { original in
            guard seenIDs.insert(original.id).inserted else { throw ShotNameCatalogError.duplicateID }
            var result = original
            result.name = try normalizedText(original.name)
            guard !result.name.isEmpty else { throw ShotNameCatalogError.emptyName }
            guard result.name.count <= maximumNameLength else { throw ShotNameCatalogError.nameTooLong }

            var seenTitles: Set<String> = []
            result.titles = []
            for proposed in original.titles {
                let title = try normalizedText(proposed)
                guard title.count <= maximumTitleLength else { throw ShotNameCatalogError.titleTooLong }
                if !title.isEmpty, seenTitles.insert(title).inserted { result.titles.append(title) }
                guard result.titles.count <= maximumTitlesPerList else { throw ShotNameCatalogError.tooManyTitles }
            }
            var seenCameras: Set<Int> = []
            result.cameraIDs = try original.cameraIDs.filter { cameraID in
                guard cameraIDs.contains(cameraID) else { throw ShotNameCatalogError.unknownCamera }
                return seenCameras.insert(cameraID).inserted
            }
            return result
        }
    }

    private static func normalizedText(_ text: String) throws -> String {
        let normalized = text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        guard normalized.rangeOfCharacter(from: .controlCharacters) == nil else { throw ShotNameCatalogError.invalidText }
        return normalized
    }
}
