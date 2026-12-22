import Foundation
import Combine

enum DescriptionShortcutModifiers: String, Codable, CaseIterable, Identifiable {
    case commandShift, commandOption, commandControl, controlOption
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .commandShift: return "⌘⇧"
        case .commandOption: return "⌘⌥"
        case .commandControl: return "⌘⌃"
        case .controlOption: return "⌃⌥"
        }
    }
}

/// Portable physical keys keep the established J/K/L and arrow behaviour on
/// every keyboard layout. Zoom retains its character-based defaults.
struct TimelineShortcutBinding: Codable, Equatable, Hashable {
    var keyCode: UInt16
    /// Stable flags, independent of NSEvent's platform bit positions.
    var modifiers: Int
    static let shift = 1, control = 2, option = 4, command = 8
    init(_ keyCode: UInt16, _ modifiers: Int = 0) { self.keyCode = keyCode; self.modifiers = modifiers }
    static let keys: [(code: UInt16, label: String)] = [
        (0,"A"),(11,"B"),(8,"C"),(2,"D"),(14,"E"),(3,"F"),(5,"G"),(4,"H"),(34,"I"),
        (38,"J"),(40,"K"),(37,"L"),(46,"M"),(45,"N"),(31,"O"),(35,"P"),(12,"Q"),
        (15,"R"),(1,"S"),(17,"T"),(32,"U"),(9,"V"),(13,"W"),(7,"X"),(16,"Y"),(6,"Z"),
        (29,"0"),(18,"1"),(19,"2"),(20,"3"),(21,"4"),(23,"5"),(22,"6"),(26,"7"),(28,"8"),(25,"9"),
        (123,"←"),(124,"→"),(126,"↑"),(125,"↓"),(24,"="),(27,"−"),(69,"Keypad +"),(78,"Keypad −"),
        (33,"["),(30,"]"),(41,";"),(39,"'"),(43,","),(47,"."),(44,"/"),(42,"\\"),(50,"`"),
        (51,"⌫"),(117,"⌦"),(49,"Space"),(36,"Return"),(48,"Tab")]
    var display: String {
        (modifiers & Self.control != 0 ? "⌃" : "") + (modifiers & Self.option != 0 ? "⌥" : "") +
        (modifiers & Self.shift != 0 ? "⇧" : "") + (modifiers & Self.command != 0 ? "⌘" : "") +
        (Self.keys.first { $0.code == keyCode }?.label ?? "?")
    }
    var isValid: Bool { (0...15).contains(modifiers) && Self.keys.contains { $0.code == keyCode } }
    static func isReserved(_ binding: Self) -> Bool {
        let cmd = Self.command, shift = Self.shift, opt = Self.option, ctrl = Self.control
        let key = binding.keyCode, flags = binding.modifiers
        // Commands owned by macOS or the app's transport/document menus must
        // stay available. Editing copy/paste retain their native text context.
        let appReserved: [TimelineShortcutBinding] = [
            .init(12,cmd),.init(13,cmd),.init(13,cmd|shift),.init(4,cmd),.init(4,cmd|opt),.init(46,cmd),.init(46,cmd|opt),.init(48,cmd),.init(48,cmd|shift),.init(49,cmd),
            .init(49,ctrl),.init(49,ctrl|opt),.init(49,cmd|opt),.init(49,cmd|ctrl),.init(43,cmd),.init(31,cmd),.init(1,cmd),.init(1,cmd|shift),
            .init(6,cmd),.init(6,cmd|shift),.init(7,cmd),.init(45,cmd|shift),.init(49,cmd|shift),
            .init(47,cmd),.init(15,cmd),.init(15,cmd|shift),.init(15,cmd|opt),.init(46,cmd|shift),
            .init(3,cmd|shift),.init(37,cmd|shift),.init(37,cmd|opt),.init(36,cmd|opt),
            .init(20,cmd|shift),.init(21,cmd|shift),.init(23,cmd|shift),.init(12,cmd|ctrl),
            .init(50,cmd),.init(50,cmd|shift),.init(3,cmd|ctrl),.init(44,cmd|shift),.init(49),.init(36),.init(48)]
        return appReserved.contains(binding) || (flags == ctrl && [123,124,125,126].contains(key)) ||
            (flags & (cmd|shift) == (cmd|shift) && [20,21,23,22].contains(key)) ||
            (flags == cmd && [18,19,20,21,23,22,26,28,25].contains(key))
    }

}

enum TimelineShortcutAction: String, CaseIterable, Identifiable {
    case reverse, pause, forward, previousFrame, nextFrame, previousCut, nextCut, zoomIn, zoomOut
    case newShot, quickAdd, split, duplicate, deleteSelection, copy, paste
    case ripplePrevious, rippleNext, trimPrevious, trimNext, nudgePrevious, nudgeNext, nudgePreviousFive, nudgeNextFive
    case descriptionPalette, descriptionWorkspace, previousCameraDescription
    case favorite1, favorite2, favorite3, favorite4, favorite5, favorite6, favorite7, favorite8, favorite9
    var id: String { rawValue }
    var title: String {
        switch self {
        case .reverse: return "Reverse shuttle"
        case .pause: return "Pause shuttle"
        case .forward: return "Forward shuttle"
        case .previousFrame: return "Previous frame"
        case .nextFrame: return "Next frame"
        case .previousCut: return "Previous cut"
        case .nextCut: return "Next cut"
        case .zoomIn: return "Zoom in timeline"
        case .zoomOut: return "Zoom out timeline"
        case .newShot: return "New shot"
        case .quickAdd: return "Quick add at playhead"
        case .split: return "Split selected shot at playhead"
        case .duplicate: return "Duplicate shot"
        case .deleteSelection: return "Delete selected shots"
        case .copy: return "Copy selected shots"
        case .paste: return "Paste shots"
        case .ripplePrevious: return "Ripple previous edit to playhead"
        case .rippleNext: return "Ripple next edit to playhead"
        case .trimPrevious: return "Trim selected shot start without ripple"
        case .trimNext: return "Trim selected shot end without ripple"
        case .nudgePrevious: return "Move shared cut back one frame"
        case .nudgeNext: return "Move shared cut forward one frame"
        case .nudgePreviousFive: return "Move shared cut back five frames"
        case .nudgeNextFive: return "Move shared cut forward five frames"
        case .descriptionPalette: return "Quick description"
        case .descriptionWorkspace: return "Shot description workspace"
        case .previousCameraDescription: return "Copy previous camera description"
        default: return "Apply description favorite"
        }
    }
    var favoriteSlot: Int? { Self.favorites.firstIndex(of: self).map { $0 + 1 } }
    static let favorites: [Self] = [.favorite1,.favorite2,.favorite3,.favorite4,.favorite5,.favorite6,.favorite7,.favorite8,.favorite9]
    var isDescription: Bool { self == .descriptionPalette || self == .descriptionWorkspace || self == .previousCameraDescription || favoriteSlot != nil }
    func defaultBinding(_ preferences: UserPreferences) -> TimelineShortcutBinding {
        let command = TimelineShortcutBinding.command, option = TimelineShortcutBinding.option, shift = TimelineShortcutBinding.shift
        switch self {
        case .reverse: return .init(38)
        case .pause: return .init(40)
        case .forward: return .init(37)
        case .previousFrame: return .init(123)
        case .nextFrame: return .init(124)
        case .previousCut: return .init(126)
        case .nextCut: return .init(125)
        case .zoomIn: return .init(24)
        case .zoomOut: return .init(27)
        case .newShot: return .init(45,command)
        case .quickAdd: return .init(45,command|option)
        case .split: return .init(11,command)
        case .duplicate: return .init(2,command)
        case .deleteSelection: return .init(51)
        case .copy: return .init(8,command)
        case .paste: return .init(9,command)
        case .ripplePrevious: return .init(12)
        case .rippleNext: return .init(13)
        case .trimPrevious: return .init(12,option)
        case .trimNext: return .init(13,option)
        case .nudgePrevious: return .init(123,option)
        case .nudgeNext: return .init(124,option)
        case .nudgePreviousFive: return .init(123,option|shift)
        case .nudgeNextFive: return .init(124,option|shift)
        default:
            let modifiers = favoriteSlot == nil ? preferences.descriptionShortcutModifiers : preferences.favoriteShortcutModifiers
            let flags: Int
            switch modifiers {
            case .commandShift: flags = command|shift
            case .commandOption: flags = command|option
            case .commandControl: flags = command|TimelineShortcutBinding.control
            case .controlOption: flags = TimelineShortcutBinding.control|option
            }
            if let slot = favoriteSlot {
                let key = [UInt16(18),19,20,21,23,22,26,28,25][slot - 1]
                let legacy = TimelineShortcutBinding(key,flags)
                // Older profiles allowed screenshot combinations such as
                // Cmd-Shift-3. Migrate only those reserved slots; keep every
                // available legacy combination on its original key.
                return TimelineShortcutBinding.isReserved(legacy) ? .init(key,command|TimelineShortcutBinding.control) : legacy
            }
            return .init(self == .descriptionPalette ? 2 : self == .descriptionWorkspace ? 14 : 35,flags)
        }
    }
}

enum TimelineShortcutValidation: Equatable {
    case invalidKey, reserved, conflict(TimelineShortcutAction)
}

struct UserPreferences: Codable, Equatable {
    static let maximumNewShotSeconds = 86_400.0
    var reopenLastProject = true
    var restorePlayhead = true
    var language = "en"
    var shiftSongContents = true
    var newShotSeconds = 5.0
    var speedNudgePercent = 5.0
    var cueFollowActive = true
    var cueRowHeight = 38.0
    var cueFontSize = 13.0
    var cueStrongHighlight = true
    var cueVisibleColumns = ["status", "song", "timecode", "camera", "title", "notes", "route", "transition"]
    var cueColumnWidths: [String: Double] = [:]
    var videoFill = false
    var videoShowClock = true
    var videoShowShot = true
    var descriptionShortcutsEnabled = true
    var descriptionShortcutModifiers = DescriptionShortcutModifiers.commandShift
    var favoriteShortcutModifiers = DescriptionShortcutModifiers.commandControl
    var timelineShortcuts: [String: TimelineShortcutBinding] = [:]
    private enum CodingKeys: String, CodingKey {
        case reopenLastProject, restorePlayhead, language, shiftSongContents, newShotSeconds, speedNudgePercent
        case cueFollowActive, cueRowHeight, cueFontSize, cueStrongHighlight, cueVisibleColumns, cueColumnWidths
        case videoFill, videoShowClock, videoShowShot
        case descriptionShortcutsEnabled, descriptionShortcutModifiers, favoriteShortcutModifiers
        case timelineShortcuts
    }
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        reopenLastProject = (try? c.decode(Bool.self, forKey: .reopenLastProject)) ?? true
        restorePlayhead = (try? c.decode(Bool.self, forKey: .restorePlayhead)) ?? true
        language = (try? c.decode(String.self, forKey: .language)) ?? "en"
        shiftSongContents = (try? c.decode(Bool.self, forKey: .shiftSongContents)) ?? true
        newShotSeconds = (try? c.decode(Double.self, forKey: .newShotSeconds)) ?? 5
        speedNudgePercent = (try? c.decode(Double.self, forKey: .speedNudgePercent)) ?? 5
        cueFollowActive = (try? c.decode(Bool.self, forKey: .cueFollowActive)) ?? true
        cueRowHeight = (try? c.decode(Double.self, forKey: .cueRowHeight)) ?? 38
        cueFontSize = (try? c.decode(Double.self, forKey: .cueFontSize)) ?? 13
        cueStrongHighlight = (try? c.decode(Bool.self, forKey: .cueStrongHighlight)) ?? true
        cueVisibleColumns = (try? c.decode([String].self, forKey: .cueVisibleColumns)) ?? Self().cueVisibleColumns
        cueColumnWidths = (try? c.decode([String: Double].self, forKey: .cueColumnWidths)) ?? [:]
        videoFill = (try? c.decode(Bool.self, forKey: .videoFill)) ?? false
        videoShowClock = (try? c.decode(Bool.self, forKey: .videoShowClock)) ?? true
        videoShowShot = (try? c.decode(Bool.self, forKey: .videoShowShot)) ?? true
        descriptionShortcutsEnabled = (try? c.decode(Bool.self, forKey: .descriptionShortcutsEnabled)) ?? true
        descriptionShortcutModifiers = (try? c.decode(DescriptionShortcutModifiers.self, forKey: .descriptionShortcutModifiers)) ?? .commandShift
        favoriteShortcutModifiers = (try? c.decode(DescriptionShortcutModifiers.self, forKey: .favoriteShortcutModifiers)) ?? .commandControl
        timelineShortcuts = (try? c.decode([String: TimelineShortcutBinding].self, forKey: .timelineShortcuts)) ?? [:]
        self = sanitized()
    }
    func sanitized() -> Self {
        var p = self
        func finite(_ value: Double, _ fallback: Double, _ range: ClosedRange<Double>) -> Double { value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : fallback }
        p.language = language == "pl" ? "pl" : "en"
        p.newShotSeconds = finite(newShotSeconds, 5, 0.04...Self.maximumNewShotSeconds)
        p.speedNudgePercent = finite(speedNudgePercent, 5, 1...50)
        p.cueRowHeight = finite(cueRowHeight, 38, 24...80)
        p.cueFontSize = finite(cueFontSize, 13, 10...24)
        p.cueRowHeight = max(p.cueRowHeight, p.cueFontSize + 12)
        let known = Set(["status", "song", "timecode", "camera", "title", "notes", "route", "transition", "duration"])
        var seen = Set<String>()
        p.cueVisibleColumns = cueVisibleColumns.filter { known.contains($0) && seen.insert($0).inserted }
        if !seen.contains("status") { p.cueVisibleColumns.insert("status", at: 0) }
        if !seen.contains("timecode") { p.cueVisibleColumns.append("timecode") }
        p.cueColumnWidths = cueColumnWidths.filter { known.contains($0.key) }.mapValues { finite($0, 140, 60...900) }
        // Resolve the complete map before checking conflicts. A valid chain
        // can reuse a key released by a later action in the enum order.
        p.timelineShortcuts = timelineShortcuts.filter { key, binding in
            guard let action = TimelineShortcutAction(rawValue: key) else { return false }
            return binding.isValid && binding != action.defaultBinding(p)
        }
        while true {
            let rejected = TimelineShortcutAction.allCases.filter {
                guard let binding = p.timelineShortcuts[$0.rawValue] else { return false }
                return p.validateTimelineShortcut(binding, for: $0) != nil
            }
            guard !rejected.isEmpty else { break }
            for action in rejected { p.timelineShortcuts.removeValue(forKey: action.rawValue) }
            // Falling back to a default may create another collision. Repeat
            // until every retained override can coexist with every fallback.
        }
        return p
    }

    func timelineShortcut(_ action: TimelineShortcutAction) -> TimelineShortcutBinding {
        timelineShortcuts[action.rawValue] ?? action.defaultBinding(self)
    }
    func validateTimelineShortcut(_ binding: TimelineShortcutBinding, for action: TimelineShortcutAction) -> TimelineShortcutValidation? {
        guard binding.isValid else { return .invalidKey }
        if TimelineShortcutBinding.isReserved(binding) { return .reserved }
        let cmd = TimelineShortcutBinding.command, shift = TimelineShortcutBinding.shift
        for other in TimelineShortcutAction.allCases where other != action {
            if timelineShortcut(other) == binding { return .conflict(other) }
        }
        // Preserve the extra default Delete/zoom variants when detecting a
        // conflict, even though their primary editor value is one binding.
        if action != .deleteSelection && timelineShortcuts[TimelineShortcutAction.deleteSelection.rawValue] == nil &&
            [TimelineShortcutBinding(117), .init(51,cmd)].contains(binding) { return .conflict(.deleteSelection) }
        if action != .zoomIn && timelineShortcuts[TimelineShortcutAction.zoomIn.rawValue] == nil &&
            [TimelineShortcutBinding(24,shift), .init(69)].contains(binding) { return .conflict(.zoomIn) }
        if action != .zoomOut && timelineShortcuts[TimelineShortcutAction.zoomOut.rawValue] == nil && binding == .init(78) { return .conflict(.zoomOut) }
        return nil
    }
}

struct RecentProject: Codable, Equatable, Identifiable {
    var path: String
    var bookmark: Data?
    var lastOpened: Date
    var sceneID: UUID?
    var frame: Int64?
    var id: String { path }
    var name: String { URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent }
    var resolvedURL: URL {
        if let bookmark {
            var stale = false
            if let resolved = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting], relativeTo: nil, bookmarkDataIsStale: &stale) { return resolved }
        }
        return URL(fileURLWithPath: path)
    }
}

private struct PortableUserPreferences: Codable {
    var kind = "kosaedit-user-preferences"
    var version = 1
    var configuration: UserPreferences
}
enum UserPreferencesFileError: String, LocalizedError {
    case invalid = "This file is not a KosaEdit user preferences file."
    case version = "These user preferences need a newer KosaEdit version."
    case tooLarge = "The user preferences file is too large."
    var errorDescription: String? { rawValue }
}

/// Local operator preferences, independent of the show file and output policy.
@MainActor final class UserPreferencesStore: ObservableObject {
    @Published private(set) var configuration: UserPreferences
    @Published private(set) var recentProjects: [RecentProject]
    private let defaults: UserDefaults
    private static let configKey = "operator.preferences.v1"
    private static let recentsKey = "operator.recentProjects.v1"
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        configuration = defaults.data(forKey: Self.configKey).flatMap { try? JSONDecoder().decode(UserPreferences.self, from: $0) } ?? .init()
        let entries = defaults.data(forKey: Self.recentsKey).flatMap { try? JSONDecoder().decode([RecentProject].self, from: $0) } ?? []
        var seen = Set<String>()
        recentProjects = Array(entries.filter { !$0.path.isEmpty && $0.path.hasPrefix("/") && seen.insert($0.path).inserted }.prefix(12))
    }
    func update(_ body: (inout UserPreferences) -> Void) {
        var next = configuration; body(&next); next = next.sanitized()
        guard next != configuration else { return }
        configuration = next
        if let data = try? JSONEncoder().encode(next) { defaults.set(data, forKey: Self.configKey) }
    }
    func remember(_ url: URL, sceneID: UUID?, frame: Int64?) {
        guard url.isFileURL else { return }
        let canonical = url.standardizedFileURL
        let bookmark = try? canonical.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
        let entry = RecentProject(path: canonical.path, bookmark: bookmark, lastOpened: Date(), sceneID: sceneID, frame: frame)
        var next = recentProjects.filter { $0.path != entry.path && $0.resolvedURL.standardizedFileURL != canonical }
        next.insert(entry, at: 0); recentProjects = Array(next.prefix(12)); persistRecents()
    }
    func clearRecentProjects() { recentProjects = []; persistRecents() }
    func reset() { update { $0 = .init() } }
    @discardableResult func setTimelineShortcut(_ binding: TimelineShortcutBinding, for action: TimelineShortcutAction) -> TimelineShortcutValidation? {
        if let error = configuration.validateTimelineShortcut(binding, for: action) { return error }
        update {
            if binding == action.defaultBinding($0) { $0.timelineShortcuts.removeValue(forKey: action.rawValue) }
            else { $0.timelineShortcuts[action.rawValue] = binding }
        }
        return nil
    }
    func resetTimelineShortcuts() {
        update {
            $0.timelineShortcuts = [:]
            $0.descriptionShortcutModifiers = .commandShift
            $0.favoriteShortcutModifiers = .commandControl
        }
    }
    func export(to url: URL) throws {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(PortableUserPreferences(configuration: configuration)).write(to: url, options: .atomic)
    }
    func importConfiguration(from url: URL) throws {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= 1_048_576 else { throw UserPreferencesFileError.tooLarge }
        let data = try Data(contentsOf: url)
        guard data.count <= 1_048_576 else { throw UserPreferencesFileError.tooLarge }
        guard let values = try? JSONDecoder().decode(PortableUserPreferences.self, from: data), values.kind == "kosaedit-user-preferences" else { throw UserPreferencesFileError.invalid }
        guard values.version == 1 else { throw UserPreferencesFileError.version }
        update { $0 = values.configuration }
    }
    private func persistRecents() { if let data = try? JSONEncoder().encode(recentProjects) { defaults.set(data, forKey: Self.recentsKey) } }
}
