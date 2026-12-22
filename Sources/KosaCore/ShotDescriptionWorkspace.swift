import Foundation

/// Per-project writing aids. Choosing any entry copies ordinary text to the cue;
/// subsequent library edits never change already written operator instructions.
public struct ShotDescriptionFavorite: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var text: String
    public var cameraIDs: [Int]
    public var appliesToAllCameras: Bool
    public var shortcutSlot: Int?
    public init(id: UUID = UUID(), name: String, text: String, cameraIDs: [Int] = [], appliesToAllCameras: Bool = true, shortcutSlot: Int? = nil) {
        self.id = id; self.name = name; self.text = text; self.cameraIDs = cameraIDs
        self.appliesToAllCameras = appliesToAllCameras; self.shortcutSlot = shortcutSlot
    }
    public func applies(to cameraID: Int) -> Bool { appliesToAllCameras || cameraIDs.contains(cameraID) }
}

public struct ShotDescriptionRecent: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var cameraID: Int
    public var text: String
    public init(id: UUID = UUID(), cameraID: Int, text: String) { self.id = id; self.cameraID = cameraID; self.text = text }
}

public struct ShotDescriptionComposerBanks: Codable, Equatable, Sendable {
    public var subjects: [String]
    public var sizes: [String]
    public var movements: [String]
    public var notes: [String]
    public init(subjects: [String] = ["Vocalist", "Guitar", "Drums", "Audience", "Stage"],
                sizes: [String] = ["Wide", "Medium", "Close-up", "Detail"],
                movements: [String] = ["Hold steady", "Slow push in", "Slow pull out", "Follow artist"],
                notes: [String] = ["Hold to end of phrase", "Prepare for chorus", "Avoid screens"]) {
        self.subjects = subjects; self.sizes = sizes; self.movements = movements; self.notes = notes
    }
    public static func compose(subject: String, size: String, movement: String, notes: String) -> String {
        [subject, size, movement, notes].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

public struct ShotDescriptionWorkspace: Codable, Equatable, Sendable {
    public var favorites: [ShotDescriptionFavorite]
    public var recents: [ShotDescriptionRecent]
    public var composer: ShotDescriptionComposerBanks
    public var reviewShotIDs: [UUID]
    public init(favorites: [ShotDescriptionFavorite] = [], recents: [ShotDescriptionRecent] = [],
                composer: ShotDescriptionComposerBanks = .init(), reviewShotIDs: [UUID] = []) {
        self.favorites = favorites; self.recents = recents; self.composer = composer; self.reviewShotIDs = reviewShotIDs
    }
    private enum CodingKeys: String, CodingKey { case favorites, recents, composer, reviewShotIDs }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        favorites = try values.decodeIfPresent([ShotDescriptionFavorite].self, forKey: .favorites) ?? []
        recents = try values.decodeIfPresent([ShotDescriptionRecent].self, forKey: .recents) ?? []
        composer = try values.decodeIfPresent(ShotDescriptionComposerBanks.self, forKey: .composer) ?? .init()
        reviewShotIDs = try values.decodeIfPresent([UUID].self, forKey: .reviewShotIDs) ?? []
    }
}

public enum ShotDescriptionWorkspaceError: Error, LocalizedError, Equatable, Sendable {
    case tooManyFavorites, duplicateFavorite, invalidFavoriteName, invalidDescription, unknownCamera, invalidShortcut, duplicateShortcut, tooManyRecents, tooManyPhrases, invalidPhrase
    public var errorDescription: String? {
        switch self {
        case .tooManyFavorites: return "A project supports at most 128 favorite descriptions."
        case .duplicateFavorite: return "Favorite description IDs must be unique."
        case .invalidFavoriteName: return "Favorite names must contain 1–80 characters."
        case .invalidDescription: return "Descriptions must contain 1–4096 characters and at most 65,536 UTF-8 bytes, without unsupported control characters."
        case .unknownCamera: return "A description workspace entry references a camera that no longer exists."
        case .invalidShortcut: return "Favorite shortcut slots must be between 1 and 9."
        case .duplicateShortcut: return "Favorite shortcut slots must be unique for each camera."
        case .tooManyRecents: return "The project supports at most 512 recent descriptions."
        case .tooManyPhrases: return "Each description composer bank supports at most 128 phrases."
        case .invalidPhrase: return "Composer phrases must contain at most 256 characters and 4096 UTF-8 bytes, without unsupported control characters."
        }
    }
}

public enum ShotDescriptionWorkspaceCatalog {
    public static let maximumFavorites = 128
    public static let maximumRecents = 512
    public static let maximumRecentsPerCamera = 12
    public static let maximumPhrasesPerBank = 128
    private static let unsupportedControls = CharacterSet.controlCharacters.subtracting(CharacterSet(charactersIn: "\t\r\n"))
    public static func normalizedDescription(_ text: String) throws -> String {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty, normalized.count <= 4096, normalized.utf8.count <= 65_536,
              normalized.rangeOfCharacter(from: unsupportedControls) == nil else { throw ShotDescriptionWorkspaceError.invalidDescription }
        return normalized
    }
    public static func validated(_ proposed: ShotDescriptionWorkspace, cameraIDs: Set<Int>, shotIDs: Set<UUID>) throws -> ShotDescriptionWorkspace {
        guard proposed.favorites.count <= maximumFavorites else { throw ShotDescriptionWorkspaceError.tooManyFavorites }
        guard proposed.recents.count <= maximumRecents else { throw ShotDescriptionWorkspaceError.tooManyRecents }
        var result = proposed, seenIDs: Set<UUID> = []
        var slots: [Int: Set<Int>] = [:], globalSlots: Set<Int> = []
        result.favorites = try proposed.favorites.map { original in
            guard seenIDs.insert(original.id).inserted else { throw ShotDescriptionWorkspaceError.duplicateFavorite }
            var favorite = original
            favorite.name = original.name.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
            guard !favorite.name.isEmpty, favorite.name.count <= 80, favorite.name.utf8.count <= 4096,
                  favorite.name.rangeOfCharacter(from: .controlCharacters) == nil else { throw ShotDescriptionWorkspaceError.invalidFavoriteName }
            favorite.text = try normalizedDescription(original.text)
            guard original.cameraIDs.allSatisfy(cameraIDs.contains) else { throw ShotDescriptionWorkspaceError.unknownCamera }
            var seenCameras: Set<Int> = []
            favorite.cameraIDs = original.cameraIDs.filter { seenCameras.insert($0).inserted }
            if let slot = favorite.shortcutSlot {
                guard (1...9).contains(slot) else { throw ShotDescriptionWorkspaceError.invalidShortcut }
                let affected = favorite.appliesToAllCameras ? cameraIDs : Set(favorite.cameraIDs)
                guard (!favorite.appliesToAllCameras || !globalSlots.contains(slot)),
                      (!globalSlots.contains(slot) || affected.isEmpty),
                      slots[slot, default: []].isDisjoint(with: affected) else { throw ShotDescriptionWorkspaceError.duplicateShortcut }
                slots[slot, default: []].formUnion(affected)
                if favorite.appliesToAllCameras { globalSlots.insert(slot) }
            }
            return favorite
        }
        var recentCounts: [Int: Int] = [:], recentTexts: [Int: Set<String>] = [:], recentIDs: Set<UUID> = []
        result.recents = try proposed.recents.compactMap { original in
            guard cameraIDs.contains(original.cameraID) else { throw ShotDescriptionWorkspaceError.unknownCamera }
            let text = try normalizedDescription(original.text)
            guard recentTexts[original.cameraID, default: []].insert(text).inserted,
                  recentCounts[original.cameraID, default: 0] < maximumRecentsPerCamera else { return nil }
            recentCounts[original.cameraID, default: 0] += 1
            var recent = original; recent.text = text
            if !recentIDs.insert(recent.id).inserted { recent.id = UUID(); recentIDs.insert(recent.id) }
            return recent
        }
        func phrases(_ proposed: [String]) throws -> [String] {
            guard proposed.count <= maximumPhrasesPerBank else { throw ShotDescriptionWorkspaceError.tooManyPhrases }
            var seen: Set<String> = []
            return try proposed.compactMap { text in
                let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard normalized.count <= 256, normalized.utf8.count <= 4096,
                      normalized.rangeOfCharacter(from: unsupportedControls) == nil else { throw ShotDescriptionWorkspaceError.invalidPhrase }
                return !normalized.isEmpty && seen.insert(normalized).inserted ? normalized : nil
            }
        }
        result.composer = try .init(subjects: phrases(proposed.composer.subjects), sizes: phrases(proposed.composer.sizes), movements: phrases(proposed.composer.movements), notes: phrases(proposed.composer.notes))
        var seenReviews: Set<UUID> = []
        result.reviewShotIDs = proposed.reviewShotIDs.filter { shotIDs.contains($0) && seenReviews.insert($0).inserted }
        return result
    }
    /// Used when deleting cameras/cues. Removing an assignment never broadens a
    /// favorite's scope; an empty explicitly assigned favorite remains unused.
    public static func pruningReferences(_ workspace: ShotDescriptionWorkspace, cameraIDs: Set<Int>, shotIDs: Set<UUID>) -> ShotDescriptionWorkspace {
        var result = workspace
        for index in result.favorites.indices { result.favorites[index].cameraIDs.removeAll { !cameraIDs.contains($0) } }
        result.recents.removeAll { !cameraIDs.contains($0.cameraID) }
        result.reviewShotIDs.removeAll { !shotIDs.contains($0) }
        return result
    }
    public static func remembering(_ text: String, cameraIDs: Set<Int>, in workspace: ShotDescriptionWorkspace) -> ShotDescriptionWorkspace {
        guard let normalized = try? normalizedDescription(text) else { return workspace }
        var result = workspace
        for cameraID in cameraIDs.sorted().reversed() {
            let oldID = result.recents.first { $0.cameraID == cameraID && $0.text == normalized }?.id ?? UUID()
            result.recents.removeAll { $0.cameraID == cameraID && $0.text == normalized }
            result.recents.insert(.init(id: oldID, cameraID: cameraID, text: normalized), at: 0)
        }
        var counts: [Int: Int] = [:]
        result.recents = Array(result.recents.filter { recent in
            counts[recent.cameraID, default: 0] += 1
            return counts[recent.cameraID, default: 0] <= maximumRecentsPerCamera
        }.prefix(maximumRecents))
        return result
    }
}

public enum ShotDescriptionReviewReason: String, Codable, CaseIterable, Hashable, Sendable {
    case missingDescription = "Missing description", genericTitle = "Working name", flagged = "Marked for review"
}
public struct ShotDescriptionQueueEntry: Identifiable, Equatable, Sendable {
    public var id: UUID { shot.id }
    public let sceneID: UUID
    public let sceneName: String
    public let shot: Shot
    public let reasons: Set<ShotDescriptionReviewReason>
    public init(sceneID: UUID, sceneName: String, shot: Shot, reasons: Set<ShotDescriptionReviewReason>) {
        self.sceneID = sceneID; self.sceneName = sceneName; self.shot = shot; self.reasons = reasons
    }
}
public enum ShotDescriptionReview {
    public static func reasons(for shot: Shot, camera: CameraSource?, reviewShotIDs: Set<UUID>) -> Set<ShotDescriptionReviewReason> {
        var result: Set<ShotDescriptionReviewReason> = []
        if shot.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { result.insert(.missingDescription) }
        let title = shot.title.trimmingCharacters(in: .whitespacesAndNewlines).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let placeholders: Set<String> = ["", "new shot", "shot", "rehearsal take", "nowe ujecie", "ujecie", "cam \(shot.sourceID)", "camera \(shot.sourceID)", "kamera \(shot.sourceID)"]
        let cameraTitle = camera?.name.trimmingCharacters(in: .whitespacesAndNewlines).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        if placeholders.contains(title) || title == cameraTitle { result.insert(.genericTitle) }
        if reviewShotIDs.contains(shot.id) { result.insert(.flagged) }
        return result
    }
    public static func queue(in project: ShowProject, sceneID: UUID? = nil, cameraID: Int? = nil,
                             reasons included: Set<ShotDescriptionReviewReason> = Set(ShotDescriptionReviewReason.allCases)) -> [ShotDescriptionQueueEntry] {
        let reviews = Set(project.shotDescriptionWorkspace.reviewShotIDs)
        let cameras = Dictionary(project.sources.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return project.scenes.filter { sceneID == nil || $0.id == sceneID }.flatMap { scene in
            scene.shots.compactMap { shot -> ShotDescriptionQueueEntry? in
                guard cameraID == nil || shot.sourceID == cameraID else { return nil }
                let matched = reasons(for: shot, camera: cameras[shot.sourceID], reviewShotIDs: reviews).intersection(included)
                return matched.isEmpty ? nil : .init(sceneID: scene.id, sceneName: scene.name, shot: shot, reasons: matched)
            }
        }.sorted { lhs, rhs in
            if lhs.shot.startFrame != rhs.shot.startFrame { return lhs.shot.startFrame < rhs.shot.startFrame }
            if lhs.sceneID != rhs.sceneID { return lhs.sceneID.uuidString < rhs.sceneID.uuidString }
            if lhs.shot.sourceID != rhs.shot.sourceID { return lhs.shot.sourceID < rhs.shot.sourceID }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
}
