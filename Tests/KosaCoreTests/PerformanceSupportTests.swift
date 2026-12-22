import Foundation
import Testing
@testable import KosaCore

final class PerformanceSupportTests {
    @Test func intervalIndexPreservesOverlapsRoutesAndBoundaries() {
        let long = Shot(sourceID: 1, startFrame: 0, durationFrames: 500)
        let short = Shot(sourceID: 2, startFrame: 100, durationFrames: 10)
        let aux = Shot(sourceID: 1, startFrame: 100, durationFrames: 20, route: .init(kind: .aux))
        var disabled = short; disabled.id = UUID(); disabled.enabled = false
        let index = ShotIntervalIndex([aux, short, long, disabled])
        #expect(index.activeIDs(at: -1).isEmpty)
        #expect(index.activeIDs(at: 0) == [long.id])
        #expect(index.activeIDs(at: 100) == [long.id, short.id, aux.id])
        #expect(index.activeIDs(at: 110) == [long.id, aux.id])
        #expect(index.activeIDs(at: 499) == [long.id])
        #expect(index.activeIDs(at: 500).isEmpty)
    }

    @Test func intervalIndexMatchesScanOnLargeMultiRouteShow() {
        let shots = (0..<12000).map { i in
            Shot(sourceID: i % 40 + 1, startFrame: Int64(i / 12 * 50), durationFrames: 30,
                 route: .init(kind: i % 3 == 0 ? .program : i % 3 == 1 ? .preview : .aux, index: i % 4))
        }
        let index = ShotIntervalIndex(shots)
        for frame in stride(from: Int64(0), through: 51000, by: 37) {
            let expected = Set(shots.filter { $0.startFrame <= frame && frame < $0.endFrame }.map(\.id))
            #expect(index.activeIDs(at: frame) == expected)
        }
    }

    @Test func intervalIndexIgnoresInvalidOverflowAndNonpositiveDurations() {
        let invalid = [Shot(sourceID: 1, startFrame: Int64.max - 1, durationFrames: 10),
                       .init(sourceID: 1, startFrame: 0, durationFrames: 0),
                       .init(sourceID: 1, startFrame: 0, durationFrames: -1)]
        #expect(ShotIntervalIndex(invalid).activeIDs(at: Int64.max).isEmpty)
    }

    @Test func displayBacklogKeepsOnlyLatestValue() {
        let queue = DispatchQueue(label: "test.display.backlog")
        let completed = DispatchSemaphore(value: 0)
        var deliveries: [Int] = []
        queue.suspend()
        let mailbox = LatestValueDelivery<Int>(queue: queue) { deliveries.append($0); completed.signal() }
        for value in 0..<10000 { mailbox.submit(value) }
        queue.resume()
        #expect(completed.wait(timeout: .now() + 2) == .success)
        queue.sync { #expect(deliveries == [9999]) }
        withExtendedLifetime(mailbox) {}
    }

    @Test func displaySubmissionsDuringDeliveryRemainBoundedAndCurrent() {
        let queue = DispatchQueue(label: "test.display.inflight")
        let entered = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
        let completed = DispatchSemaphore(value: 0)
        var deliveries: [Int] = []
        let mailbox = LatestValueDelivery<Int>(queue: queue) { value in
            deliveries.append(value)
            if value == 0 { entered.signal(); release.wait() }
            else { completed.signal() }
        }
        mailbox.submit(0)
        #expect(entered.wait(timeout: .now() + 2) == .success)
        for value in 1...10000 { mailbox.submit(value) }
        release.signal()
        #expect(completed.wait(timeout: .now() + 2) == .success)
        queue.sync { #expect(deliveries == [0, 10000]) }
        withExtendedLifetime(mailbox) {}
    }

    @Test func recoveryFlushPersistsNewestEditBeforeShutdown() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".kosaedit")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = ProjectRecoveryWriter(url: url, delay: 60)
        var project = ShowProject.demo()
        for i in 0..<100 { project.name = "Edit \(i)"; writer.submit(project) }
        #expect(!FileManager.default.fileExists(atPath: url.path))
        writer.flush()
        #expect(try ProjectIO.load(from: url) == project)
        writer.flush()
        #expect(try ProjectIO.load(from: url) == project)
    }

    @Test func recoveryDoesNotReplaceValidSnapshotWithInvalidProject() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".kosaedit")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = ProjectRecoveryWriter(url: url, delay: 60)
        let valid = ShowProject.demo(); writer.submit(valid); writer.flush()
        var invalid = valid; invalid.sources = []
        writer.submit(invalid); writer.flush()
        #expect(try ProjectIO.load(from: url) == valid)
    }

    @Test func recoverySavesInBackgroundAfterDebounce() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".kosaedit")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = ProjectRecoveryWriter(url: url, delay: 0.03)
        var project = ShowProject.demo()
        for i in 0..<100 { project.name = "Latest edit \(i)"; writer.submit(project) }
        let deadline = ProcessInfo.processInfo.systemUptime + 2
        while !FileManager.default.fileExists(atPath: url.path), ProcessInfo.processInfo.systemUptime < deadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        #expect(try ProjectIO.load(from: url) == project)
        withExtendedLifetime(writer) {}
    }
}
