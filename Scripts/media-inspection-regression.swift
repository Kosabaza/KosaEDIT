import Foundation
import AVFoundation
import CoreVideo

private enum FixtureFailure: Error { case failed(String) }
private func require(_ condition: @autoclosure () -> Bool, _ message: String) throws { if !condition() { throw FixtureFailure.failed(message) } }

private actor InspectionWorkProbe {
    private var total = 0, active = 0, peak = 0
    func begin() { total += 1; active += 1; peak = max(peak, active) }
    func end() { active -= 1 }
    var counts: (total: Int, peak: Int) { (total, peak) }
}
private extension MediaInspectionCache {
    var cachedCountForTests: Int { entries.count }
    var jobCountForTests: Int { jobs.count }
}
private func inspectionKey(_ url: URL, probe: URL? = nil) throws -> MediaInspectionCacheKey {
    guard let file = MediaInspectionFileIdentity.read(url) else { throw FixtureFailure.failed("Fixture has no file identity") }
    return .init(file: file, probe: probe.flatMap(MediaInspectionFileIdentity.read))
}
private func preserveModifiedTime(_ url: URL, from key: MediaInspectionCacheKey) throws {
    var times = [timespec(tv_sec: Int(key.file.modifiedSeconds), tv_nsec: Int(key.file.modifiedNanoseconds)),
                 timespec(tv_sec: Int(key.file.modifiedSeconds), tv_nsec: Int(key.file.modifiedNanoseconds))]
    let result = url.withUnsafeFileSystemRepresentation { path in path.map { utimensat(AT_FDCWD, $0, &times, 0) } ?? -1 }
    try require(result == 0, "Cannot retain fixture mtime")
}

private func writeTimecodeFixture(_ url: URL) async throws {
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    let video = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64])
    let pixels = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 64])
    var format: CMTimeCodeFormatDescription?
    try require(CMTimeCodeFormatDescriptionCreate(allocator: kCFAllocatorDefault, timeCodeFormatType: kCMTimeCodeFormatType_TimeCode32,
                frameDuration: CMTime(value: 1, timescale: 25), frameQuanta: 25, flags: kCMTimeCodeFlag_24HourMax, extensions: nil, formatDescriptionOut: &format) == noErr, "Timecode format creation failed")
    let timecode = AVAssetWriterInput(mediaType: .timecode, outputSettings: nil, sourceFormatHint: format!)
    try require(writer.canAdd(video) && writer.canAdd(timecode), "Fixture writer rejected inputs")
    writer.add(video); writer.add(timecode)
    video.addTrackAssociation(withTrackOf: timecode, type: AVAssetTrack.AssociationType.timecode.rawValue)
    try require(writer.startWriting(), writer.error?.localizedDescription ?? "Fixture writer did not start")
    writer.startSession(atSourceTime: .zero)
    for index in 0..<10 {
        let deadline = Date().addingTimeInterval(5)
        while !video.isReadyForMoreMediaData && Date() < deadline { try await Task.sleep(nanoseconds: 1_000_000) }
        try require(video.isReadyForMoreMediaData, "Fixture video input timed out")
        var buffer: CVPixelBuffer?
        try require(CVPixelBufferPoolCreatePixelBuffer(nil, pixels.pixelBufferPool!, &buffer) == kCVReturnSuccess, "Fixture pixel allocation failed")
        CVPixelBufferLockBaseAddress(buffer!, [])
        memset(CVPixelBufferGetBaseAddress(buffer!)!, Int32(index * 20), CVPixelBufferGetDataSize(buffer!))
        CVPixelBufferUnlockBaseAddress(buffer!, [])
        try require(pixels.append(buffer!, withPresentationTime: CMTime(value: Int64(index), timescale: 25)), "Fixture frame append failed")
    }
    var block: CMBlockBuffer?
    try require(CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: 4, blockAllocator: kCFAllocatorDefault,
                customBlockSource: nil, offsetToData: 0, dataLength: 4, flags: 0, blockBufferOut: &block) == noErr, "Fixture timecode block failed")
    var frame = Int32(90_000).bigEndian
    try require(CMBlockBufferReplaceDataBytes(with: &frame, blockBuffer: block!, offsetIntoDestination: 0, dataLength: 4) == noErr, "Fixture timecode sample bytes failed")
    var timing = CMSampleTimingInfo(duration: CMTime(value: 10, timescale: 25), presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
    var size = 4, sample: CMSampleBuffer?
    try require(CMSampleBufferCreateReady(allocator: kCFAllocatorDefault, dataBuffer: block!, formatDescription: format!, sampleCount: 1,
                sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample) == noErr, "Fixture timecode sample failed")
    try require(timecode.isReadyForMoreMediaData && timecode.append(sample!), "Fixture timecode append failed")
    video.markAsFinished(); timecode.markAsFinished()
    writer.endSession(atSourceTime: CMTime(value: 10, timescale: 25))
    await withCheckedContinuation { continuation in writer.finishWriting { continuation.resume() } }
    try require(writer.status == .completed, writer.error?.localizedDescription ?? "Fixture finalization failed")
}

@main private struct MediaInspectionRegressions {
    static func main() async {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("KosaMediaFixture-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directory) }
            let file = directory.appendingPathComponent("timecode.mov")
            try await writeTimecodeFixture(file)
            let result = await MediaInspector.inspect(file)
            try require(result.nativePlayable, "Native H264 MOV fixture is not playable")
            print("PASS actual AVFoundation MOV is playable")
            try require(result.metadata.embeddedTimecode?.label == "01:00:00:00", "MOV timecode track was not read: \(String(describing: result.metadata.embeddedTimecode))")
            print("PASS actual QuickTime tmcd track starts at 01:00:00:00")
            try require(result.metadata.embeddedTimecode?.projectFrame(sourceInSeconds: 2, rate: .fps25) == 90_050, "Actual MOV timecode did not map Source In")
            print("PASS actual MOV timecode placement includes Source In")
            try require(abs((result.metadata.durationSeconds ?? 0) - 0.4) < 0.01 && result.metadata.videoFrameRate == 25 && result.metadata.codec != nil, "Duration/rate/codec unavailable on actual MOV fixture")
            print("PASS actual MOV duration frame rate and codec are read")
            var passed = 4
            let coalesced = MediaInspectionCache(), calls = InspectionWorkProbe(), key = try inspectionKey(file)
            await withTaskGroup(of: MediaInspection.self) { group in
                for _ in 0..<16 {
                    group.addTask {
                        await coalesced.inspect(key: key, url: file, probe: nil) {
                            await calls.begin(); try? await Task.sleep(nanoseconds: 50_000_000)
                            await calls.end(); return result
                        }
                    }
                }
                for await item in group { precondition(item == result, "Coalesced result differs") }
            }
            let coalescedCalls = await calls.counts
            try require(coalescedCalls.total == 1 && coalescedCalls.peak == 1, "Same source launched repeated inspections: \(coalescedCalls)")
            print("PASS shared source coalesces 16 concurrent inspections into one worker"); passed += 1

            let limited = MediaInspectionCache(), workers = InspectionWorkProbe()
            var inspectionFiles: [(URL, MediaInspectionCacheKey)] = []
            for index in 0..<8 {
                let path = directory.appendingPathComponent("inspection-\(index).mov")
                try Data("fixture-\(index)".utf8).write(to: path)
                inspectionFiles.append((path, try inspectionKey(path)))
            }
            await withTaskGroup(of: MediaInspection.self) { group in
                for (path, key) in inspectionFiles {
                    group.addTask {
                        await limited.inspect(key: key, url: path, probe: nil) {
                            await workers.begin(); try? await Task.sleep(nanoseconds: 50_000_000)
                            await workers.end(); return result
                        }
                    }
                }
                for await item in group { precondition(item == result, "Limited result differs") }
            }
            let work = await workers.counts
            try require(work.total == 8 && work.peak == 2, "Inspection concurrency is unbounded or worker was lost: \(work)")
            print("PASS independent sources use at most two concurrent metadata workers"); passed += 1

            let cancellationCache = MediaInspectionCache(), sharedWork = InspectionWorkProbe()
            let firstSubscriber = Task { await cancellationCache.inspect(key: key, url: file, probe: nil) {
                await sharedWork.begin(); try? await Task.sleep(nanoseconds: 150_000_000)
                await sharedWork.end(); return result
            } }
            for _ in 0..<100 { if await sharedWork.counts.total == 1 { break }; try await Task.sleep(nanoseconds: 1_000_000) }
            let remainingSubscriber = Task { await cancellationCache.inspect(key: key, url: file, probe: nil) { preconditionFailure("Coalesced source restarted") } }
            try await Task.sleep(nanoseconds: 10_000_000)
            firstSubscriber.cancel()
            let cancelledResult = await firstSubscriber.value, sharedResult = await remainingSubscriber.value
            let sharedCounts = await sharedWork.counts
            try require(cancelledResult.diagnostic == "Media inspection cancelled." && sharedResult == result && sharedCounts.total == 1, "One subscriber cancellation killed another subscriber's inspection")
            print("PASS cancellation detaches one subscriber while preserving shared inspection"); passed += 1

            let queuedCache = MediaInspectionCache(), queuedWork = InspectionWorkProbe()
            var occupied: [Task<MediaInspection, Never>] = []
            for (path, key) in inspectionFiles.prefix(2) {
                occupied.append(Task { await queuedCache.inspect(key: key, url: path, probe: nil) {
                    await queuedWork.begin(); try? await Task.sleep(nanoseconds: 150_000_000)
                    await queuedWork.end(); return result
                } })
            }
            for _ in 0..<100 { if await queuedWork.counts.total == 2 { break }; try await Task.sleep(nanoseconds: 1_000_000) }
            let pending = Task { await queuedCache.inspect(key: inspectionFiles[2].1, url: inspectionFiles[2].0, probe: nil) {
                await queuedWork.begin(); await queuedWork.end(); return result
            } }
            for _ in 0..<100 { if await queuedCache.jobCountForTests == 3 { break }; try await Task.sleep(nanoseconds: 1_000_000) }
            pending.cancel(); _ = await pending.value
            for task in occupied { _ = await task.value }
            let queuedCounts = await queuedWork.counts
            try require(queuedCounts.total == 2 && queuedCounts.peak == 2, "Cancelled queued source still acquired a worker")
            print("PASS last-subscriber cancellation removes pending metadata work before launch"); passed += 1

            let deadlineCache = MediaInspectionCache(timeout: 0.04), deadlineStart = ProcessInfo.processInfo.systemUptime
            let expired = await deadlineCache.inspect(key: key, url: file, probe: nil) {
                try? await Task.sleep(nanoseconds: 5_000_000_000); return result
            }
            try require(expired.diagnostic == "Media inspection timed out. Try again." && ProcessInfo.processInfo.systemUptime - deadlineStart < 1, "Inspection deadline did not bound a stalled source")
            let retried = await deadlineCache.inspect(key: key, url: file, probe: nil) { result }
            try require(retried == result, "Timed-out source could not be retried")
            print("PASS metadata deadline ends stalled requests and leaves the source retryable"); passed += 1

            let processStart = ProcessInfo.processInfo.systemUptime
            do {
                _ = try MediaProcess.run(executable: URL(fileURLWithPath: "/bin/sleep"), arguments: ["10"], timeout: 0.05)
                throw FixtureFailure.failed("Timed-out process unexpectedly succeeded")
            } catch let error as NSError { try require(error.localizedDescription == "Media inspection timed out. Try again.", "Process deadline returned an unrelated error: \(error)") }
            try require(ProcessInfo.processInfo.systemUptime - processStart < 1, "Process deadline left a tool running")
            let cancellableProcess = Task.detached { try MediaProcess.run(executable: URL(fileURLWithPath: "/bin/sleep"), arguments: ["10"]) }
            try await Task.sleep(nanoseconds: 50_000_000); cancellableProcess.cancel()
            do { _ = try await cancellableProcess.value; throw FixtureFailure.failed("Cancelled process succeeded") }
            catch is CancellationError {}
            print("PASS media processes enforce explicit deadlines and cancel without pipe stalls"); passed += 1

            final class ConverterFixture: @unchecked Sendable { var converter: ReferenceProxyConverter?; var inspections = 0 }
            let converterFixture = ConverterFixture(), proxyDestination = directory.appendingPathComponent("cancelled-proxy.mov")
            let fakeTool = directory.appendingPathComponent("fixture-copy")
            try Data("#!/bin/sh\nfor output in \"$@\"; do :; done\ncp \"\(file.path)\" \"$output\"\n".utf8).write(to: fakeTool)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: fakeTool.path)
            let converter = ReferenceProxyConverter(inspect: { _ in
                converterFixture.inspections += 1
                if converterFixture.inspections == 2 { converterFixture.converter?.cancel() }
                return result
            })
            converterFixture.converter = converter
            do { try await converter.convert(source: file, destination: proxyDestination, executable: fakeTool, timecode: nil); throw FixtureFailure.failed("Cancelled validated proxy was published") }
            catch is CancellationError {}
            try require(converterFixture.inspections == 2 && !FileManager.default.fileExists(atPath: proxyDestination.path), "Cancellation during final proxy validation left a published file")
            let stagedProxies = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            try require(stagedProxies.allSatisfy { !$0.hasPrefix(".kosa-proxy-") }, "Cancelled proxy left temporary media")
            print("PASS proxy cancellation during final validation prevents publication and removes its stage"); passed += 1

            let failedCache = MediaInspectionCache(), failures = InspectionWorkProbe()
            for _ in 0..<2 {
                _ = await failedCache.inspect(key: key, url: file, probe: nil) {
                    await failures.begin(); await failures.end()
                    return .init(metadata: .init(), nativePlayable: false, diagnostic: "Transient inspection failure")
                }
            }
            let retries = await failures.counts
            try require(retries.total == 2, "Failed inspection became a permanent cached error")
            print("PASS failed/incomplete inspections retry rather than being cached"); passed += 1

            let replaced = directory.appendingPathComponent("replace.mov")
            try Data("FIRST".utf8).write(to: replaced)
            let originalIdentity = try inspectionKey(replaced)
            try Data("OTHER".utf8).write(to: replaced)
            try preserveModifiedTime(replaced, from: originalIdentity)
            let editedIdentity = try inspectionKey(replaced)
            try require(originalIdentity.file.size == editedIdentity.file.size && originalIdentity.file.modifiedSeconds == editedIdentity.file.modifiedSeconds && originalIdentity.file.modifiedNanoseconds == editedIdentity.file.modifiedNanoseconds,
                "Mutation fixture did not preserve size/mtime")
            try require(editedIdentity != originalIdentity, "Same-size/mtime mutation was not invalidated by ctime")
            try Data("THIRD".utf8).write(to: replaced, options: .atomic)
            try preserveModifiedTime(replaced, from: originalIdentity)
            let replacementIdentity = try inspectionKey(replaced)
            try require(replacementIdentity.file.size == editedIdentity.file.size && replacementIdentity != editedIdentity, "Atomic replacement was not invalidated by inode/ctime")
            let probe = directory.appendingPathComponent("probe")
            try Data("ONE".utf8).write(to: probe)
            let beforeProbe = try inspectionKey(file, probe: probe)
            try Data("TWO".utf8).write(to: probe, options: .atomic)
            let afterProbe = try inspectionKey(file, probe: probe)
            try require(beforeProbe != afterProbe, "Changed metadata tool did not invalidate source cache")
            print("PASS source mutation/replacement with same size and mtime and tool replacement invalidate cache"); passed += 1

            let bounded = MediaInspectionCache()
            for index in 0..<32 {
                let path = directory.appendingPathComponent("bounded-\(index).mov")
                try Data("bounded-\(index)".utf8).write(to: path)
                _ = await bounded.inspect(key: try inspectionKey(path), url: path, probe: nil) { result }
            }
            let stored = await bounded.cachedCountForTests
            try require(stored == 24, "Metadata cache exceeded its 24-source bound: \(stored)")
            print("PASS completed metadata cache evicts old entries at 24 sources"); passed += 1

            let start = ProcessInfo.processInfo.systemUptime
            for _ in 0..<100 { _ = await MediaInspector.inspect(file) }
            print(String(format: "MEASURE actual repeated MOV metadata lookup: %.3f ms per cached request (100 requests)", (ProcessInfo.processInfo.systemUptime - start) * 10))
            let vendorTool = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Vendor/FFmpeg/bin/ffmpeg")
            if let ffmpeg = MediaToolLocator.url("ffmpeg") ?? (FileManager.default.isExecutableFile(atPath: vendorTool.path) ? vendorTool : nil) {
                let destination = directory.appendingPathComponent("proxy.mov")
                try await ReferenceProxyConverter().convert(source: file, destination: destination, executable: ffmpeg, timecode: result.metadata.embeddedTimecode)
                let proxy = await MediaInspector.inspect(destination)
                try require(proxy.nativePlayable && proxy.metadata.embeddedTimecode?.label == "01:00:00:00", "Production proxy converter did not preserve playable video and timecode")
                try require(FileManager.default.fileExists(atPath: file.path), "Proxy converter removed the original")
                print("PASS production FFmpeg converter creates a native playable proxy and retains source timecode")
                passed += 1
            }
            // Optional real-camera fixture. Read only: no proxy creation,
            // preference change or source modification in this measurement.
            if CommandLine.arguments.count > 1 {
                let source = URL(fileURLWithPath: CommandLine.arguments[1]), probe = vendorTool.deletingLastPathComponent().appendingPathComponent("ffprobe")
                let cache = MediaInspectionCache()
                func inspectSource() async throws -> MediaInspection {
                    await cache.inspect(key: try inspectionKey(source, probe: probe), url: source, probe: probe)
                }
                let started = ProcessInfo.processInfo.systemUptime
                let original = try await inspectSource()
                let cold = (ProcessInfo.processInfo.systemUptime - started) * 1000
                try require((original.metadata.durationSeconds ?? 0) > 0 && original.metadata.videoFrameRate != nil && original.metadata.embeddedTimecode != nil,
                    "Real camera metadata/timecode could not be read")
                let warmStart = ProcessInfo.processInfo.systemUptime
                for _ in 0..<100 { let cached = try await inspectSource(); try require(cached == original, "Real source cached metadata changed") }
                let warm = (ProcessInfo.processInfo.systemUptime - warmStart) * 10
                print(String(format: "MEASURE real source %@: cold %.3f ms, cached mean %.3f ms/request; TC %@, %.3f fps, %.3f s, native=%@", source.lastPathComponent, cold, warm,
                             original.metadata.embeddedTimecode?.label ?? "none", original.metadata.videoFrameRate ?? 0,
                             original.metadata.durationSeconds ?? 0, String(original.nativePlayable)))
                print("PASS real camera metadata and timecode remain equal across 100 cached reads"); passed += 1
            }
            print("Media inspection regressions: \(passed) passed, 0 failed")
        } catch { print("FAIL media inspection regression: \(error)"); exit(1) }
    }
}
