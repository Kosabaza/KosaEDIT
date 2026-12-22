import Foundation
import Testing
@testable import KosaCore

struct ProjectSafetyUpgradeTests {
    private func directory() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-safety-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }
    @Test func historyIsBoundedIsolatedAndRestorable() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let history = root.appendingPathComponent("History"), writer = ProjectRecoveryWriter(url: root.appendingPathComponent("recovery.kosaedit"), delay: 60, historyDirectory: root.appendingPathComponent("History"), maximumVersions: 3, versionInterval: 0)
        var project = ShowProject.demo()
        for index in 0..<8 { project.name = "Version \(index)"; writer.submit(project); writer.flush() }
        let versions = ProjectRecoveryWriter.versions(in: history, projectID: project.id)
        #expect(versions.count == 3)
        #expect(try versions.contains { try ProjectIO.load(from: $0.url).name == "Version 7" })
        #expect(ProjectRecoveryWriter.versions(in: history, projectID: UUID()).isEmpty)
        let permissions = try FileManager.default.attributesOfItem(atPath: versions[0].url.path)[.posixPermissions] as? NSNumber
        #expect(permissions?.intValue == 0o600)
    }
    @Test func failedRecoveryIsReportedAndCanBeRetried() throws {
        final class Statuses: @unchecked Sendable { let lock = NSLock(); var values: [RecoverySaveStatus] = []; func add(_ v: RecoverySaveStatus) { lock.lock(); values.append(v); lock.unlock() } }
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let destination = root.appendingPathComponent("missing/recovery.kosaedit"), statuses = Statuses()
        let writer = ProjectRecoveryWriter(url: destination, delay: 60, onStatus: { statuses.add($0) })
        let project = ShowProject.demo(); writer.submit(project); writer.flush()
        #expect(statuses.values.last?.error != nil)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        writer.flush()
        #expect(statuses.values.last?.error == nil)
        #expect(statuses.values.last?.lastSuccessfulSave != nil)
        #expect(try ProjectIO.load(from: destination) == project)
    }
    @Test func collectDeduplicatesAndSurvivesFolderMove() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let video = root.appendingPathComponent("Concert.mov"), audio = root.appendingPathComponent("Song.wav")
        try Data("fixture video".utf8).write(to: video); try Data("fixture audio".utf8).write(to: audio)
        var project = ShowProject.demo()
        for index in project.scenes.indices {
            project.scenes[index].videoClip = .init(path: video.path, sourceInSeconds: Double(index * 5), timelineStartFrame: project.scenes[index].startFrame)
            project.scenes[index].audioClip = .init(path: audio.path, timelineStartFrame: project.scenes[index].startFrame)
        }
        let target = root.appendingPathComponent("Portable"), moved = root.appendingPathComponent("Moved")
        _ = try ProjectMediaCatalog.collect(project, to: target)
        #expect(try FileManager.default.contentsOfDirectory(atPath: target.appendingPathComponent("Media").path).count == 2)
        let raw = try String(contentsOf: target.appendingPathComponent("Project.kosaedit"), encoding: .utf8)
        #expect(!raw.contains(root.path))
        try FileManager.default.moveItem(at: target, to: moved)
        let loaded = try ProjectIO.load(from: moved.appendingPathComponent("Project.kosaedit"))
        #expect(loaded.scenes[0].videoClip?.sourceInSeconds == 0)
        #expect(loaded.scenes[1].videoClip?.sourceInSeconds == 5)
        #expect(loaded.scenes[0].videoClip?.path == loaded.scenes[1].videoClip?.path)
        #expect(ProjectMediaCatalog.entries(in: loaded).allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
        #expect(loaded.scenes.map(\.shots) == project.scenes.map(\.shots))
    }
    @Test func relinkOnlySuggestsUnambiguousNamesAndPreservesTiming() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        var project = ShowProject.demo(); project.scenes[0].audioClip = .init(path: "/missing/Song.wav", sourceInSeconds: 3, sourceOutSeconds: 12, timelineStartFrame: 90_005)
        let candidate = root.appendingPathComponent("Song.wav"); try Data([1]).write(to: candidate)
        let paths = try ProjectMediaCatalog.relinkCandidates(project, searching: root)
        #expect(paths["/missing/Song.wav"].map { URL(fileURLWithPath: $0).resolvingSymlinksInPath() } == candidate.resolvingSymlinksInPath())
        let rewritten = ProjectMediaCatalog.rewriting(project, paths: paths)
        #expect(rewritten.scenes[0].audioClip?.sourceInSeconds == 3)
        #expect(rewritten.scenes[0].audioClip?.timelineStartFrame == 90_005)
        let nested = root.appendingPathComponent("Other"); try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data([2]).write(to: nested.appendingPathComponent("Song.wav"))
        #expect(try ProjectMediaCatalog.relinkCandidates(project, searching: root).isEmpty)
    }
    @Test func portablePendingRecordingArchivesResolveAndRelink() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let audio = root.appendingPathComponent("Pending.wav"); try Data([1,2,3]).write(to: audio)
        var project = ShowProject.demo()
        project.applicationSettings = ["pendingAudioPlacements": .array([.object(["path": .string(audio.path), "startFrame": .number(90000)])]),
            "lastRecordedAudioPlacement": .object(["path": .string(audio.path)]), "unrelated": .string("untouched")]
        #expect(ProjectMediaCatalog.entries(in: project).count == 1)
        let package = root.appendingPathComponent("Portable")
        _ = try ProjectMediaCatalog.collect(project, to: package)
        let loaded = try ProjectIO.load(from: package.appendingPathComponent("Project.kosaedit"))
        let entry = try #require(ProjectMediaCatalog.entries(in: loaded).first)
        #expect(entry.path.hasPrefix(package.path) || entry.path.hasPrefix(package.resolvingSymlinksInPath().path))
        #expect(FileManager.default.fileExists(atPath: entry.path))
        let changed = ProjectMediaCatalog.rewriting(loaded, paths: [entry.path: "/relinked/Pending.wav"])
        #expect(ProjectMediaCatalog.entries(in: changed).first?.path == "/relinked/Pending.wav")
        #expect(changed.applicationSettings?["unrelated"] == .string("untouched"))
    }
    @Test func failedCollectDoesNotLeavePartialOrReplaceDestination() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        var project = ShowProject.demo(); project.scenes[0].videoPath = "/missing/Concert.mov"
        let target = root.appendingPathComponent("Portable")
        #expect(throws: (any Error).self) { try ProjectMediaCatalog.collect(project, to: target) }
        #expect(!FileManager.default.fileExists(atPath: target.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        #expect(throws: (any Error).self) { try ProjectMediaCatalog.collect(ShowProject.demo(), to: target) }
        #expect(FileManager.default.fileExists(atPath: target.path))
    }
    @Test func journalRedactsSecretsAndRotates() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let journal = SessionJournal(directory: root.appendingPathComponent("logs"), maximumBytes: 1024)
        let secret = "private-controller-123456"
        for i in 0..<100 { journal.record("\(i) token=\(secret)&foo=1 Bearer \(secret) " + String(repeating: "X", count: 100), secrets: [secret]) }
        journal.flush()
        let files = try FileManager.default.contentsOfDirectory(at: root.appendingPathComponent("logs"), includingPropertiesForKeys: nil)
        #expect(files.count <= 4)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            #expect(!text.contains(secret)); #expect(text.contains("[REDACTED]"))
            #expect(try Data(contentsOf: file).count < 2048)
        }
    }
}
