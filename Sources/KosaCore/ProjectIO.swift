import Foundation

public enum ValidationSeverity: String, Sendable { case error, warning }
public struct ProjectValidationIssue: Identifiable, Equatable, Sendable {
    public var id: String { "\(severity.rawValue):\(message)" }
    public var severity: ValidationSeverity
    public var message: String
    public init(_ message: String, severity: ValidationSeverity = .error) { self.message = message; self.severity = severity }
}
public enum ProjectIOError: Error, LocalizedError {
    case invalid(String)
    case unsupported(String)
    public var errorDescription: String? {
        switch self { case .invalid(let message), .unsupported(let message): message }
    }
}

public enum ProjectIO {
    public static func validate(_ project: ShowProject) -> [ProjectValidationIssue] {
        var issues: [ProjectValidationIssue] = []
        func error(_ text: String) { issues.append(.init(text)) }
        if project.schemaVersion != 1 { error("Unsupported project schema \(project.schemaVersion); this build supports version 1.") }
        if Set(project.sources.map(\.id)).count != project.sources.count { error("Source IDs must be unique.") }
        if Set(project.scenes.map(\.id)).count != project.scenes.count { error("Scene IDs must be unique.") }
        let allShots = project.scenes.flatMap(\.shots)
        if Set(allShots.map(\.id)).count != allShots.count { error("Shot IDs must be unique across the project.") }
        if project.sources.count > 40 { issues.append(.init("More than 40 source labels; verify target switcher capabilities.", severity: .warning)) }
        for source in project.sources {
            do { _ = try SourceEditing.normalizedDefaultShotTitle(source.defaultShotTitle) }
            catch let titleError { error(titleError.localizedDescription) }
        }
        let sources = Set(project.sources.map(\.id))
        do { _ = try ShotNameCatalog.validated(project.shotNameLists, cameraIDs: sources) }
        catch let catalogError { error(catalogError.localizedDescription) }
        do { _ = try ShotDescriptionCatalog.validated(project.shotDescriptionLists, cameraIDs: sources) }
        catch let catalogError { error(catalogError.localizedDescription) }
        do { _ = try ShotDescriptionWorkspaceCatalog.validated(project.shotDescriptionWorkspace, cameraIDs: sources, shotIDs: Set(allShots.map(\.id))) }
        catch let workspaceError { error(workspaceError.localizedDescription) }
        let day = project.frameRate.framesPerDay
        let ltcOnlyFiles = Set(project.scenes.compactMap { $0.ltcReference?.path }.map {
            URL(fileURLWithPath: $0).standardizedFileURL.path
        })
        for scene in project.scenes {
            let validScene = scene.startFrame >= 0 && scene.startFrame < day && scene.durationFrames > 0 && scene.durationFrames <= day - min(scene.startFrame, day)
            if !validScene { error("Scene '\(scene.name)' has an invalid timecode range or crosses midnight; split it into two scenes.") }
            let sceneEnd = validScene ? scene.startFrame + scene.durationFrames : scene.startFrame
            if !scene.bpm.isFinite || scene.bpm <= 0 { error("Scene '\(scene.name)' must have a positive BPM.") }
            if let clip = scene.effectiveVideoClip, !clip.validSourceRange { error("Scene '\(scene.name)' has an invalid reference video segment.") }
            do { _ = try SongMetadata.normalizedDescription(scene.songDescription ?? "") }
            catch let descriptionError { error(descriptionError.localizedDescription) }
            if let reference = scene.ltcReference, !reference.isValid { error("Scene '\(scene.name)' has invalid LTC source metadata.") }
            if let clip = scene.audioClip, !clip.validSourceRange || clip.timelineStartFrame >= day {
                error("Scene '\(scene.name)' has an invalid audio segment.")
            }
            if let clip = scene.effectiveAudioClip,
               ltcOnlyFiles.contains(URL(fileURLWithPath: clip.path).standardizedFileURL.path) {
                error("Scene '\(scene.name)' uses its LTC-only WAV as listening audio.")
            }
            for shot in scene.shots {
                let label = shot.title.isEmpty ? shot.id.uuidString : shot.title
                if !sources.contains(shot.sourceID) { error("Shot '\(label)' references unmapped source \(shot.sourceID).") }
                if let alternative = shot.alternativeSourceID {
                    if !sources.contains(alternative) { error("Shot '\(label)' references unmapped alternative source \(alternative).") }
                    if alternative == shot.sourceID { error("Shot '\(label)' uses the same primary and alternative camera.") }
                    if shot.route.kind != .program { error("Shot '\(label)' has an alternative camera on \(shot.route.label); only Program routes support camera choices.") }
                }
                if !shot.cameraChoiceLeadSeconds.isFinite || !(0...120).contains(shot.cameraChoiceLeadSeconds) { error("Shot '\(label)' has an invalid camera choice lead time; use 0…120 seconds.") }
                let validRange = shot.startFrame >= 0 && shot.startFrame < day && shot.durationFrames > 0 && shot.durationFrames <= day - max(0, shot.startFrame)
                if !validRange { error("Shot '\(label)' has an invalid range or crosses midnight.") }
                else if validScene && (shot.startFrame < scene.startFrame || shot.endFrame > sceneEnd) { error("Shot '\(label)' lies outside scene '\(scene.name)'.") }
                if shot.route.index < 0 || shot.route.index > (shot.route.kind == .aux ? 63 : 3) { error("Shot '\(label)' has an unsupported M/E or AUX index.") }
                if let macro = shot.macroIndex, !(0...99).contains(macro) { error("Shot '\(label)' has an unsupported macro index; use 0…99.") }
                if shot.transitionFrames < 0 || (shot.transition != .cut && shot.transitionFrames == 0) { error("Shot '\(label)' has an invalid transition duration.") }
                if shot.transition != .cut && (shot.route.kind == .aux || shot.route.kind == .preview) { error("Shot '\(label)' uses a transition on \(shot.route.label); only Program routes support timed transitions.") }
            }
            for marker in scene.markers where !validScene || marker.frame < scene.startFrame || marker.frame >= sceneEnd { error("Marker '\(marker.title)' lies outside scene '\(scene.name)'.") }
            checkOverlap(scene.shots.filter(\.enabled), context: "scene '\(scene.name)'", issues: &issues)
        }
        if project.settings.autoScene { checkOverlap(allShots.filter(\.enabled), context: "automatic scene selection", issues: &issues) }
        if !project.settings.ltcTimeoutSeconds.isFinite || project.settings.ltcTimeoutSeconds <= 0 { error("LTC timeout must be a positive number of seconds.") }
        if !project.settings.holdoverLimitSeconds.isFinite || project.settings.holdoverLimitSeconds < 0 { error("Holdover limit must be zero (unlimited) or positive.") }
        let unique = Dictionary(issues.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return unique.keys.sorted().compactMap { unique[$0] }
    }

    private static func checkOverlap(_ shots: [Shot], context: String, issues: inout [ProjectValidationIssue]) {
        for (route, lane) in Dictionary(grouping: shots, by: \.route) {
            let sorted = lane.sorted { $0.startFrame < $1.startFrame }
            var maximumEnd: Int64 = -1
            for shot in sorted {
                if shot.startFrame < maximumEnd { issues.append(.init("Overlapping enabled shots on \(route.label) in \(context).")) }
                if shot.durationFrames > 0 && shot.startFrame <= Int64.max - shot.durationFrames { maximumEnd = max(maximumEnd, shot.endFrame) }
            }
        }
    }

    private static func check(_ project: ShowProject) throws {
        let errors = validate(project).filter { $0.severity == .error }
        if !errors.isEmpty { throw ProjectIOError.invalid(errors.map(\.message).joined(separator: "\n")) }
    }
    public static func save(_ project: ShowProject, to url: URL) throws {
        try check(project)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(project).write(to: url, options: .atomic)
    }
    public static func load(from url: URL) throws -> ShowProject {
        let project: ShowProject
        do { project = try JSONDecoder().decode(ShowProject.self, from: Data(contentsOf: url)) }
        catch { throw ProjectIOError.invalid("Could not read KosaEdit project: \(error.localizedDescription)") }
        let resolved = ProjectMediaCatalog.resolvingRelativePaths(project, relativeTo: url.deletingLastPathComponent())
        try check(resolved)
        return resolved
    }

    /// CSV is a lossless shot interchange (media and markers remain in the .kosa project).
    public static func exportCSV(scene: ShowScene, project: ShowProject) -> String {
        let header = ["source_id", "input_id", "source_name", "start_tc", "duration_frames", "transition", "transition_frames", "route", "index", "title", "notes", "enabled", "frame_rate", "macro_index", "alternative_source_id", "alternative_input_id", "alternative_source_name", "camera_choice_lead_seconds"]
        var records = [header]
        for shot in scene.shots.sorted(by: { $0.startFrame < $1.startFrame }) {
            let source = project.sources.first { $0.id == shot.sourceID }
            let alternative = shot.alternativeSourceID.flatMap { id in project.sources.first { $0.id == id } }
            records.append([String(shot.sourceID), source.map { String($0.inputID) } ?? "", source?.name ?? "", Timecode.format(shot.startFrame, rate: project.frameRate), String(shot.durationFrames), shot.transition.rawValue, String(shot.transitionFrames), shot.route.kind.rawValue, String(shot.route.index + 1), shot.title, shot.notes, shot.enabled ? "true" : "false", project.frameRate.rawValue, shot.macroIndex.map(String.init) ?? "", shot.alternativeSourceID.map(String.init) ?? "", alternative.map { String($0.inputID) } ?? "", alternative?.name ?? "", String(shot.cameraChoiceLeadSeconds)])
        }
        return records.map { $0.map(csvField).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }
    public static func importCSV(_ text: String, into project: ShowProject, sceneID: UUID) throws -> ShowProject {
        let rows = try csvRecords(text)
        guard let header = rows.first else { throw ProjectIOError.invalid("CSV is empty.") }
        guard Set(header).count == header.count else { throw ProjectIOError.invalid("CSV has duplicate column names.") }
        let columns = Dictionary(uniqueKeysWithValues: header.enumerated().map { ($0.element, $0.offset) })
        let required = ["source_id", "start_tc", "duration_frames", "transition", "transition_frames", "route", "index", "title", "notes", "enabled"]
        guard required.allSatisfy({ columns[$0] != nil }) else { throw ProjectIOError.unsupported("CSV must use KosaEdit's exported columns: \(required.joined(separator: ", ")).") }
        var result = project
        var shots: [Shot] = []
        for (rowIndex, row) in rows.dropFirst().enumerated() {
            guard row.count == header.count else { throw ProjectIOError.invalid("CSV row \(rowIndex + 2) has \(row.count) cells; expected \(header.count).") }
            func value(_ name: String) -> String { columns[name].map { row[$0] } ?? "" }
            if columns["frame_rate"] != nil && value("frame_rate") != project.frameRate.rawValue { throw ProjectIOError.invalid("CSV frame rate differs from the project's \(project.frameRate.rawValue).") }
            guard let sourceID = Int(value("source_id")), let duration = Int64(value("duration_frames")), let transition = TransitionKind(rawValue: value("transition")), let transitionFrames = Int(value("transition_frames")), let routeKind = RouteKind(rawValue: value("route")), let index = Int(value("index")), index >= 1, ["true", "false"].contains(value("enabled")) else { throw ProjectIOError.invalid("CSV row \(rowIndex + 2) has an invalid source, duration, transition, route, or enabled flag.") }
            if let source = result.sources.first(where: { $0.id == sourceID }) {
                if columns["input_id"] != nil && value("input_id") != String(source.inputID) { throw ProjectIOError.invalid("Source \(sourceID) maps to input \(source.inputID) in this project, but the CSV specifies \(value("input_id")).") }
            } else if let inputID = UInt64(value("input_id")), !value("source_name").isEmpty {
                result.sources.append(.init(id: sourceID, inputID: inputID, name: value("source_name")))
            } else { throw ProjectIOError.invalid("CSV source \(sourceID) is not mapped. Include input_id and source_name or add it to the project first.") }
            let macroText = value("macro_index")
            let macro = macroText.isEmpty ? nil : Int(macroText)
            guard macroText.isEmpty || macro != nil else { throw ProjectIOError.invalid("CSV row \(rowIndex + 2) has an invalid macro_index.") }
            let alternativeText = value("alternative_source_id")
            let alternativeID = alternativeText.isEmpty ? nil : Int(alternativeText)
            guard alternativeText.isEmpty || alternativeID != nil else { throw ProjectIOError.invalid("CSV row \(rowIndex + 2) has an invalid alternative_source_id.") }
            if let alternativeID {
                if let source = result.sources.first(where: { $0.id == alternativeID }) {
                    if columns["alternative_input_id"] != nil && value("alternative_input_id") != String(source.inputID) { throw ProjectIOError.invalid("Alternative source \(alternativeID) maps to input \(source.inputID) in this project, but the CSV specifies \(value("alternative_input_id")).") }
                } else if let inputID = UInt64(value("alternative_input_id")), !value("alternative_source_name").isEmpty {
                    result.sources.append(.init(id: alternativeID, inputID: inputID, name: value("alternative_source_name")))
                } else { throw ProjectIOError.invalid("CSV alternative source \(alternativeID) is not mapped. Add it to the project or include alternative_input_id and alternative_source_name.") }
            }
            let leadText = value("camera_choice_lead_seconds")
            guard let lead = leadText.isEmpty ? 5 : Double(leadText), lead.isFinite, (0...120).contains(lead) else { throw ProjectIOError.invalid("CSV row \(rowIndex + 2) has an invalid camera_choice_lead_seconds; use 0…120.") }
            shots.append(.init(sourceID: sourceID, startFrame: try Timecode.parse(value("start_tc"), rate: project.frameRate), durationFrames: duration, transition: transition, transitionFrames: transitionFrames, route: .init(kind: routeKind, index: index - 1), title: value("title"), notes: value("notes"), enabled: value("enabled") == "true", macroIndex: macro, alternativeSourceID: alternativeID, cameraChoiceLeadSeconds: lead))
        }
        try replaceShots(shots, in: &result, sceneID: sceneID)
        try check(result)
        return result
    }

    /// CMX3600 subset: one Program M/E 1 lane, video-only CUT and MIX. Reel Cxxxxxxx is the source ID.
    /// Other routes/transitions are rejected. Operator notes, disabled shots, media and markers are not EDL data.
    public static func exportEDL(scene: ShowScene, project: ShowProject) throws -> String {
        try check(project)
        let shots = scene.shots.filter(\.enabled).sorted { $0.startFrame < $1.startFrame }
        guard shots.count <= 999 else { throw ProjectIOError.unsupported("CMX3600 export supports at most 999 events.") }
        guard shots.allSatisfy({ $0.route == SwitcherRoute() && ($0.transition == .cut || $0.transition == .mix) && $0.transitionFrames <= 999 && $0.macroIndex == nil && $0.alternativeSourceID == nil && (0...9_999_999).contains($0.sourceID) }) else { throw ProjectIOError.unsupported("EDL supports only Program M/E 1, CUT/MIX (at most 999 transition frames), no macro actions or alternative cameras and source IDs 0…9999999. Use CSV or .kosa for complete project data.") }
        var lines = ["TITLE: \(scene.name.components(separatedBy: .newlines).joined(separator: " "))", "FCM: \(project.frameRate.dropFrame ? "DROP FRAME" : "NON-DROP FRAME")", "* KOSAEDIT RATE: \(project.frameRate.rawValue)", ""]
        for (index, shot) in shots.enumerated() {
            let reel = String(format: "C%07d", shot.sourceID)
            let transition = shot.transition == .cut ? "C" : String(format: "D %03d", shot.transitionFrames)
            let sourceIn = Timecode.format(0, rate: project.frameRate)
            let sourceOut = Timecode.format(shot.durationFrames, rate: project.frameRate)
            let recordIn = Timecode.format(shot.startFrame, rate: project.frameRate)
            let recordOut = Timecode.format(shot.endFrame, rate: project.frameRate)
            if shot.transition == .mix {
                // CMX's paired dissolve form identifies outgoing and incoming reels under one event number.
                let outgoing = index > 0 ? shots[index - 1] : nil
                let outgoingReel = String(format: "C%07d", outgoing?.sourceID ?? 0)
                let outgoingTime = Timecode.format(outgoing?.durationFrames ?? 0, rate: project.frameRate)
                lines.append(String(format: "%03d  %@ V C %@ %@ %@ %@", index + 1, outgoingReel, outgoingTime, outgoingTime, recordIn, recordIn))
            }
            lines.append(String(format: "%03d  %@ V %@ %@ %@ %@ %@", index + 1, reel, transition, sourceIn, sourceOut, recordIn, recordOut))
            if !shot.title.isEmpty { lines.append("* FROM CLIP NAME: \(shot.title.components(separatedBy: .newlines).joined(separator: " "))") }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }
    public static func importEDL(_ text: String, into project: ShowProject, sceneID: UUID, reelMap: [String: Int] = [:]) throws -> ShowProject {
        var result = project
        var shots: [Shot] = []
        var sawFCM = false
        for (lineIndex, rawLine) in text.components(separatedBy: .newlines).enumerated() {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("TITLE:") { continue }
            if line.hasPrefix("FCM:") {
                let mode = line.dropFirst(4).trimmingCharacters(in: .whitespaces)
                guard mode == "DROP FRAME" || mode == "NON-DROP FRAME" else { throw ProjectIOError.unsupported("Unknown EDL FCM on line \(lineIndex + 1).") }
                guard (mode == "DROP FRAME") == project.frameRate.dropFrame else { throw ProjectIOError.invalid("EDL drop-frame mode differs from the project.") }
                sawFCM = true; continue
            }
            if line.hasPrefix("* KOSAEDIT RATE:") {
                guard line.dropFirst("* KOSAEDIT RATE:".count).trimmingCharacters(in: .whitespaces) == project.frameRate.rawValue else { throw ProjectIOError.invalid("EDL frame rate differs from the project.") }
                continue
            }
            if line.hasPrefix("* FROM CLIP NAME:") {
                if !shots.isEmpty { shots[shots.count - 1].title = line.dropFirst("* FROM CLIP NAME:".count).trimmingCharacters(in: .whitespaces) }
                continue
            }
            if line.hasPrefix("*") { continue }
            let fields = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard fields.count >= 8, Int(fields[0]) != nil, fields[2] == "V" else { throw ProjectIOError.unsupported("Unsupported EDL line \(lineIndex + 1). Only video CUT/MIX events are supported.") }
            let kind: TransitionKind
            let transitionFrames: Int
            let tcIndex: Int
            if fields[3] == "C" { kind = .cut; transitionFrames = 0; tcIndex = 4 }
            else if fields[3] == "D", fields.count == 9, let duration = Int(fields[4]), duration > 0 { kind = .mix; transitionFrames = duration; tcIndex = 5 }
            else { throw ProjectIOError.unsupported("Unsupported EDL transition on line \(lineIndex + 1). Only CUT and MIX are supported.") }
            guard fields.count == tcIndex + 4 else { throw ProjectIOError.unsupported("Unexpected EDL fields on line \(lineIndex + 1).") }
            _ = try Timecode.parse(fields[tcIndex], rate: project.frameRate)
            _ = try Timecode.parse(fields[tcIndex + 1], rate: project.frameRate)
            let start = try Timecode.parse(fields[tcIndex + 2], rate: project.frameRate)
            var end = try Timecode.parse(fields[tcIndex + 3], rate: project.frameRate)
            if end == 0 && start > 0 { end = project.frameRate.framesPerDay }
            if end == start && kind == .cut { continue } // CMX dissolve's zero-length outgoing event.
            guard end > start else { throw ProjectIOError.unsupported("EDL event on line \(lineIndex + 1) crosses midnight. Split the timeline at midnight.") }
            let reel = fields[1]
            let inferred = reel.hasPrefix("C") ? Int(reel.dropFirst()) : nil
            guard let sourceID = reelMap[reel] ?? inferred, project.sources.contains(where: { $0.id == sourceID }) else { throw ProjectIOError.invalid("EDL reel '\(reel)' is not mapped. Supply reelMap or use KosaEdit reels Cxxxxxxx.") }
            shots.append(.init(sourceID: sourceID, startFrame: start, durationFrames: end - start, transition: kind, transitionFrames: transitionFrames))
        }
        guard sawFCM else { throw ProjectIOError.invalid("EDL must declare FCM: DROP FRAME or NON-DROP FRAME. The project determines 24/25/29.97/30 fps.") }
        try replaceShots(shots, in: &result, sceneID: sceneID)
        try check(result)
        return result
    }
    private static func replaceShots(_ shots: [Shot], in project: inout ShowProject, sceneID: UUID) throws {
        guard let index = project.scenes.firstIndex(where: { $0.id == sceneID }) else { throw ProjectIOError.invalid("Select a scene before importing.") }
        guard !shots.isEmpty else { throw ProjectIOError.invalid("Import contains no shot events.") }
        project.scenes[index].shots = shots
        let day = project.frameRate.framesPerDay
        let validShots = shots.filter { $0.startFrame >= 0 && $0.startFrame < day && $0.durationFrames > 0 && $0.durationFrames <= day - min($0.startFrame, day) }
        guard validShots.count == shots.count else { throw ProjectIOError.invalid("Import has an invalid shot range.") }
        guard project.scenes[index].startFrame >= 0 && project.scenes[index].startFrame < day else { throw ProjectIOError.invalid("The selected scene has an invalid start timecode.") }
        let start = min(project.scenes[index].startFrame, shots.map(\.startFrame).min()!)
        let end = max(start + 1, shots.map(\.endFrame).max()!)
        project.scenes[index].startFrame = start
        project.scenes[index].durationFrames = end - start
        project.scenes[index].markers.removeAll { $0.frame < start || $0.frame >= end }
    }
    private static func csvField(_ text: String) -> String {
        // CRLF is one Character in Swift; testing membership in a string that
        // contains CRLF misses individual CR/LF characters in multiline notes.
        let needsQuotes = text.unicodeScalars.contains { scalar in
            switch scalar.value { case 10, 13, 34, 44: return true; default: return false }
        }
        return needsQuotes ? "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : text
    }
    private static func csvRecords(_ text: String) throws -> [[String]] {
        // Swift treats CRLF as one extended grapheme cluster. Preserve it inside quoted notes,
        // but recognize it as a record delimiter outside quotes.
        let chars = Array(text.first == "\u{FEFF}" ? String(text.dropFirst()) : text)
        var rows: [[String]] = [], row: [String] = [], field = "", quoted = false, closedQuote = false, i = 0
        while i < chars.count {
            let char = chars[i]
            if quoted {
                if char == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" { field.append("\""); i += 1 }
                    else { quoted = false; closedQuote = true }
                } else { field.append(char) }
            } else if char == "\"" {
                guard field.isEmpty && !closedQuote else { throw ProjectIOError.invalid("CSV contains a quote inside an unquoted field.") }
                quoted = true
            } else if char == "," { row.append(field); field = ""; closedQuote = false }
            else if char == "\n" || char == "\r" || char == "\r\n" {
                if char == "\r" && i + 1 < chars.count && chars[i + 1] == "\n" { i += 1 }
                row.append(field)
                if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
                row = []; field = ""; closedQuote = false
            } else {
                guard !closedQuote else { throw ProjectIOError.invalid("CSV has characters after a closing quote.") }
                field.append(char)
            }
            i += 1
        }
        guard !quoted else { throw ProjectIOError.invalid("CSV contains an unterminated quoted field.") }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows
    }
}
