import Foundation
import Testing
@testable import KosaCore

private final class MediaCopyFixtureState: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [ProjectMediaCopyProgress] = []
    private var cancelled = false
    func add(_ value: ProjectMediaCopyProgress, cancelAfterFirstChunk: Bool = false) {
        lock.lock(); defer { lock.unlock() }
        values.append(value)
        if cancelAfterFirstChunk && value.copiedBytes > 0 { cancelled = true }
    }
    func check() throws { lock.lock(); defer { lock.unlock() }; if cancelled { throw CancellationError() } }
    var progress: [ProjectMediaCopyProgress] { lock.lock(); defer { lock.unlock() }; return values }
}

struct ProjectMediaBackgroundTests {
    private func fixture() throws -> (URL, ShowProject) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("kosa-media-background-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("Concert.wav")
        try Data(repeating: 7, count: 8 * 1_048_576).write(to: source)
        var project = ShowProject.demo()
        project.scenes[0].audioClip = .init(path: source.path, timelineStartFrame: project.scenes[0].startFrame)
        return (root, project)
    }
    @Test func cancellationInterruptsInsideLargeFileAndRemovesOnlyStage() throws {
        let (root, project) = try fixture(); defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("Portable"), state = MediaCopyFixtureState()
        #expect(throws: CancellationError.self) {
            try ProjectMediaCatalog.collect(project, to: target, progress: { state.add($0, cancelAfterFirstChunk: true) }, cancellationCheck: state.check)
        }
        #expect(!FileManager.default.fileExists(atPath: target.path))
        #expect(state.progress.last?.copiedBytes == 1_048_576)
        #expect(state.progress.last?.completedFiles == 0)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path) == ["Concert.wav"])
    }
    @Test func progressReportsBytesFilesAndSharedSourceOnlyOnce() throws {
        let (root, original) = try fixture(); defer { try? FileManager.default.removeItem(at: root) }
        var project = original
        project.scenes[1].audioClip = project.scenes[0].audioClip
        let state = MediaCopyFixtureState(), target = root.appendingPathComponent("Portable")
        _ = try ProjectMediaCatalog.collect(project, to: target, progress: { state.add($0) })
        #expect(state.progress.first?.copiedBytes == 0)
        let last = try #require(state.progress.last)
        let expectedBytes: Int64 = 8 * 1_048_576
        #expect(last.completedFiles == 1)
        #expect(last.totalFiles == 1)
        #expect(last.copiedBytes == expectedBytes)
        #expect(last.totalBytes == expectedBytes)
        #expect(zip(state.progress, state.progress.dropFirst()).allSatisfy { $0.copiedBytes <= $1.copiedBytes })
        #expect(try FileManager.default.contentsOfDirectory(atPath: target.appendingPathComponent("Media").path).count == 1)
    }
    @Test func cancellationImmediatelyBeforePublicationLeavesNoPartialProject() throws {
        let (root, project) = try fixture(); defer { try? FileManager.default.removeItem(at: root) }
        final class Completion: @unchecked Sendable { var copied = false; var checks = 0 }
        let flag = Completion(), target = root.appendingPathComponent("Portable")
        #expect(throws: CancellationError.self) {
            try ProjectMediaCatalog.collect(project, to: target, progress: { if $0.completedFiles == $0.totalFiles { flag.copied = true } }, cancellationCheck: {
                if flag.copied { flag.checks += 1; if flag.checks == 2 { throw CancellationError() } }
            })
        }
        #expect(flag.checks == 2)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path) == ["Concert.wav"])
    }
    @Test func destinationCreatedDuringCopyIsPreserved() throws {
        let (root, project) = try fixture(); defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("Portable"), marker = target.appendingPathComponent("Keep.txt")
        #expect(throws: (any Error).self) {
            try ProjectMediaCatalog.collect(project, to: target, progress: { value in
                if value.completedFiles == value.totalFiles {
                    try? FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
                    try? Data("existing destination".utf8).write(to: marker)
                }
            })
        }
        #expect(try String(contentsOf: marker, encoding: .utf8) == "existing destination")
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).sorted() == ["Concert.wav", "Portable"])
    }
    @Test func cancelledRelinkScanNeverReturnsPartialProposals() throws {
        let (root, original) = try fixture(); defer { try? FileManager.default.removeItem(at: root) }
        var project = original; project.scenes[0].audioClip?.path = "/missing/Concert.wav"
        var checks = 0
        #expect(throws: CancellationError.self) {
            try ProjectMediaCatalog.relinkCandidates(project, searching: root, cancellationCheck: {
                checks += 1; if checks >= 2 { throw CancellationError() }
            })
        }
        #expect(checks == 2)
    }
}
