import Foundation

public struct SourceUsage: Equatable, Sendable {
    public let sceneID: UUID
    public let sceneName: String
    public let shotCount: Int
    public let routes: [SwitcherRoute]
}

public enum SourceEditingError: LocalizedError {
    case missingSource, invalidReplacement, sourceIsUsed, emptyName, invalidName, invalidDefaultShotTitle, defaultShotTitleTooLong
    public var errorDescription: String? {
        switch self {
        case .missingSource: return "The camera no longer exists."
        case .invalidReplacement: return "Choose a different existing camera."
        case .sourceIsUsed: return "This camera is used on the timeline. Reassign or remove its shots first."
        case .emptyName: return "Enter a camera name."
        case .invalidName: return "Use a single line for the camera name."
        case .invalidDefaultShotTitle: return "Use a single line for the default shot name."
        case .defaultShotTitleTooLong: return "Use no more than 4096 UTF-8 bytes for the default shot name."
        }
    }
}

public enum SourceEditing {
    public static let maximumDefaultShotTitleBytes = 4096

    /// Empty text opts into the current camera label when a new REC cue is
    /// created. Normalize only this metadata, never existing cue titles.
    public static func normalizedDefaultShotTitle(_ proposed: String) throws -> String {
        let title = proposed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard title.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil else {
            throw SourceEditingError.invalidDefaultShotTitle
        }
        guard title.utf8.count <= maximumDefaultShotTitleBytes else { throw SourceEditingError.defaultShotTitleTooLong }
        return title
    }

    public static func settingDefaultShotTitle(_ sourceID: Int, to proposed: String, in original: ShowProject) throws -> ShowProject {
        guard let index = original.sources.firstIndex(where: { $0.id == sourceID }) else { throw SourceEditingError.missingSource }
        var updated = original
        updated.sources[index].defaultShotTitle = try normalizedDefaultShotTitle(proposed)
        return updated
    }

    public static func normalizedName(_ proposed: String) throws -> String {
        let name = proposed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw SourceEditingError.emptyName }
        guard name.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil else {
            throw SourceEditingError.invalidName
        }
        return name
    }

    /// A camera's display name is metadata. Its stable source/input IDs and all
    /// route, cue and alternative-camera assignments remain untouched.
    public static func renaming(_ sourceID: Int, to proposed: String, in original: ShowProject) throws -> ShowProject {
        guard let index = original.sources.firstIndex(where: { $0.id == sourceID }) else {
            throw SourceEditingError.missingSource
        }
        let name = try normalizedName(proposed)
        var updated = original
        updated.sources[index].name = name
        return updated
    }

    public static func usage(of sourceID: Int, in project: ShowProject) -> [SourceUsage] {
        project.scenes.compactMap { scene in
            let shots = scene.shots.filter { $0.sourceID == sourceID || $0.alternativeSourceID == sourceID }
            guard !shots.isEmpty else { return nil }
            return SourceUsage(sceneID: scene.id, sceneName: scene.name, shotCount: shots.count,
                               routes: Array(Set(shots.map(\.route))).sorted { $0.label < $1.label })
        }
    }

    /// One project edit keeps camera removal and all timeline references atomic for Undo.
    public static func removing(_ sourceID: Int, from original: ShowProject,
                                replacementID: Int? = nil, removeShots: Bool = false) throws -> ShowProject {
        guard original.sources.contains(where: { $0.id == sourceID }) else { throw SourceEditingError.missingSource }
        if let replacementID {
            guard replacementID != sourceID, original.sources.contains(where: { $0.id == replacementID }) else { throw SourceEditingError.invalidReplacement }
        }
        guard usage(of: sourceID, in: original).isEmpty || replacementID != nil || removeShots else {
            throw SourceEditingError.sourceIsUsed
        }
        var project = original
        for i in project.scenes.indices {
            if let replacementID {
                for j in project.scenes[i].shots.indices {
                    if project.scenes[i].shots[j].sourceID == sourceID { project.scenes[i].shots[j].sourceID = replacementID }
                    if project.scenes[i].shots[j].alternativeSourceID == sourceID { project.scenes[i].shots[j].alternativeSourceID = replacementID }
                    if project.scenes[i].shots[j].alternativeSourceID == project.scenes[i].shots[j].sourceID { project.scenes[i].shots[j].alternativeSourceID = nil }
                }
            } else if removeShots {
                project.scenes[i].shots.removeAll { $0.sourceID == sourceID }
                for j in project.scenes[i].shots.indices where project.scenes[i].shots[j].alternativeSourceID == sourceID {
                    project.scenes[i].shots[j].alternativeSourceID = nil
                }
            }
        }
        project.sources.removeAll { $0.id == sourceID }
        for index in project.shotNameLists.indices {
            project.shotNameLists[index].cameraIDs.removeAll { $0 == sourceID }
        }
        for index in project.shotDescriptionLists.indices {
            project.shotDescriptionLists[index].cameraIDs.removeAll { $0 == sourceID }
        }
        project.shotDescriptionWorkspace = ShotDescriptionWorkspaceCatalog.pruningReferences(project.shotDescriptionWorkspace,
            cameraIDs: Set(project.sources.map(\.id)), shotIDs: project.shotDescriptionWorkspace.reviewShotIDs.isEmpty ? [] : Set(project.scenes.lazy.flatMap(\.shots).map(\.id)))
        return project
    }
}
