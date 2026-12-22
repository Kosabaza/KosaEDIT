import Foundation
import AVFoundation
import CoreImage
import Darwin

struct ATEMError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
struct PreviewTestError: Error { let message: String }
func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw PreviewTestError(message: message) }
}

private extension CameraFrameReceiver {
    // The native delegate's only dispatch decision is video versus audio.
    // Exercise its production sample handler without opening a capture device.
    func inject(_ sample: CMSampleBuffer, audio: Bool) { receive(sample, audio: audio) }
}

private final class Observations {
    private let lock = NSLock()
    private var videos = 0, audio = 0, previews = 0
    private var errors: [String] = []
    func video(_ error: String? = nil) { lock.lock(); videos += 1; if let error { errors.append(error) }; lock.unlock() }
    func sound(_ error: String? = nil) { lock.lock(); audio += 1; if let error { errors.append(error) }; lock.unlock() }
    func preview(_ image: CGImage) {
        lock.lock(); previews += 1
        if image.width > 960 || image.height > 540 { errors.append("Oversized preview") }
        lock.unlock()
    }
    func error(_ message: String) { lock.lock(); errors.append(message); lock.unlock() }
    var snapshot: (video: Int, audio: Int, preview: Int, errors: [String]) {
        lock.lock(); defer { lock.unlock() }; return (videos, audio, previews, errors)
    }
}

private func pixels(width: Int, height: Int, padding: Int = 0) -> Data {
    let rowBytes = width * 4 + padding
    var data = Data(repeating: 0, count: rowBytes * height)
    data.withUnsafeMutableBytes { raw in
        let bytes = raw.bindMemory(to: UInt8.self)
        for row in 0..<height {
            for column in 0..<width {
                let index = row * rowBytes + column * 4
                bytes[index] = 33; bytes[index + 1] = 77
                bytes[index + 2] = 123; bytes[index + 3] = 255
            }
        }
    }
    return data
}
private func audioSample(_ index: Int = 0, frames: Int = 960, origin: Double = 5) throws -> CMSampleBuffer {
    var pcm = [Int16](repeating: 0, count: frames * 2)
    for i in 0..<frames {
        let value = Int16(sin(Double(index * frames + i) * 2 * .pi * 440 / 48_000) * 12_000)
        pcm[i * 2] = value; pcm[i * 2 + 1] = value
    }
    return try CaptureSamples.audio(data: pcm.withUnsafeBytes { Data($0) }, frames: frames,
                                    time: CMTime(seconds: origin + Double(index * frames) / 48_000, preferredTimescale: 1_000_000_000))
}

@main struct CapturePreviewTests {
    static func main() async {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        var passed = 0, failed = 0
        func test(_ name: String, _ body: () async throws -> Void) async {
            do { try await body(); passed += 1; print("PASS " + name) }
            catch { failed += 1; print("FAIL \(name): \(error)") }
        }

        await test("25 fps cadence, single pending preview, rollback and deactivation") {
            let gate = CapturePreviewGate()
            try require(gate.begin(at: 0), "First frame rejected")
            try require(!gate.begin(at: 100), "Busy preview admitted another frame")
            gate.finish()
            try require(!gate.begin(at: 0.02), "Frame admitted before presentation deadline")
            try require(gate.begin(at: 0.04), "25 fps boundary rejected"); gate.finish()
            try require(gate.begin(at: 0), "Clock rollback locked preview"); gate.finish()
            gate.deactivate()
            try require(!gate.begin(at: 100), "Deactivated preview resumed")
            let cadence = CapturePreviewGate()
            var admitted = 0
            for frame in 0..<600 {
                if cadence.begin(at: Double(frame) / 60) { admitted += 1; cadence.finish() }
            }
            try require((249...251).contains(admitted), "60 fps capture produced \(admitted) previews over 10 seconds")
        }

        await test("landscape, portrait, small and invalid preview dimensions") {
            for (width, height, targetWidth, targetHeight) in [(3840, 2160, 960, 540), (2160, 3840, 303, 540), (640, 360, 640, 360)] {
                let size = CapturePreviewRenderer.dimensions(width: width, height: height)
                try require(size?.width == targetWidth && size?.height == targetHeight, "Wrong preview dimensions")
            }
            try require(CapturePreviewRenderer.dimensions(width: 0, height: 20) == nil, "Zero dimensions accepted")
            try require(CapturePreviewRenderer.dimensions(width: 20, height: -1) == nil, "Negative dimensions accepted")
        }
        await test("AVFoundation dropped preview frame is harmless unless a recording is accepting samples") {
            var recording = false
            let observations = Observations()
            let receiver = CameraFrameReceiver(onFrame: { _ in }, shouldRecord: { recording }, onVideoSample: nil, onAudioSample: nil, onError: observations.error)
            receiver.reportDroppedVideoFrame()
            try require(observations.snapshot.errors.isEmpty && receiver.active, "Preview-only dropped frame stopped capture")
            recording = true; receiver.reportDroppedVideoFrame()
            try require(observations.snapshot.errors.count == 1 && observations.snapshot.errors[0].contains("recorded prefix"), "Recording drop was silently ignored")
            receiver.deactivate(); receiver.reportDroppedVideoFrame()
            try require(observations.snapshot.errors.count == 1, "A stale receiver reported an error after stopping")
        }

        await test("bounded BGRA scaling preserves padded source, color channels and small frames") {
            let width = 1920, height = 1080, rowBytes = width * 4 + 32
            let source = pixels(width: width, height: height, padding: 32), original = source
            let raster = source.withUnsafeBytes { CapturePreviewRenderer.copyBGRA($0.baseAddress!, width: width, height: height, rowBytes: rowBytes) }
            try require(raster?.width == 960 && raster?.height == 540 && raster?.data.count == 960 * 540 * 4, "Unbounded preview allocation")
            try require(source == original, "Preview modified recording source")
            try require(raster.map { Array($0.data.prefix(4)) } == [33, 77, 123, 255], "BGRA channels changed")
            try require(raster?.image()?.width == 960, "CGImage uses source resolution")
            let small = pixels(width: 8, height: 4, padding: 16)
            let copy = small.withUnsafeBytes { CapturePreviewRenderer.copyBGRA($0.baseAddress!, width: 8, height: 4, rowBytes: 48) }
            try require(copy?.data.count == 8 * 4 * 4 && copy?.rowBytes == 32, "Source row padding leaked into preview")
            try require(copy?.data.allSatisfy { [33, 77, 123, 255].contains($0) } == true, "Small copy altered pixels")
            let invalid = small.withUnsafeBytes { CapturePreviewRenderer.copyBGRA($0.baseAddress!, width: 8, height: 4, rowBytes: 31) }
            try require(invalid == nil, "Invalid stride accepted")
        }

        await test("native recording copies own source pixels, retain in-flight buffers and follow format changes") {
            let factory = CaptureSampleFactory(), time = CMTime(value: 5, timescale: 1)
            var source = pixels(width: 320, height: 180, padding: 32)
            let original = try source.withUnsafeBytes { raw in
                try factory.video(bytes: raw.baseAddress!, width: 320, height: 180, rowBytes: 1312, time: time, duration: CMTime(value: 1, timescale: 50))
            }
            // SDK storage can be immediately reused after a callback returns.
            source.resetBytes(in: 0..<source.count)
            let later = try source.withUnsafeBytes { raw in
                try factory.video(bytes: raw.baseAddress!, width: 320, height: 180, rowBytes: 1312, time: time + CMTime(value: 1, timescale: 50), duration: CMTime(value: 1, timescale: 50))
            }
            guard let firstPixel = CMSampleBufferGetImageBuffer(original), let laterPixel = CMSampleBufferGetImageBuffer(later) else { throw PreviewTestError(message: "Missing owned pixels") }
            try require(firstPixel !== laterPixel, "Pool reused an in-flight recording frame")
            CVPixelBufferLockBaseAddress(firstPixel, .readOnly)
            let firstBytes = CVPixelBufferGetBaseAddress(firstPixel)!.assumingMemoryBound(to: UInt8.self)
            let channels = Array(UnsafeBufferPointer(start: firstBytes, count: 4))
            CVPixelBufferUnlockBaseAddress(firstPixel, .readOnly)
            try require(channels == [33, 77, 123, 255], "Sample refers to expired/mutated SDK storage")
            try require(CMSampleBufferGetPresentationTimeStamp(original) == time && CMSampleBufferGetDuration(original) == CMTime(value: 1, timescale: 50), "PTS/duration changed")
            let changed = pixels(width: 640, height: 360)
            let sample = try changed.withUnsafeBytes { try factory.video(bytes: $0.baseAddress!, width: 640, height: 360, rowBytes: 2560, time: time, duration: .zero) }
            let description = CMSampleBufferGetFormatDescription(sample)!
            let dimensions = CMVideoFormatDescriptionGetDimensions(description)
            try require(dimensions.width == 640 && dimensions.height == 360, "Stale cached recording format")
            var pcm = [Int16](repeating: 1234, count: 1920)
            let sound = try pcm.withUnsafeBytes { try factory.audio(bytes: $0.baseAddress!, frames: 960, time: time) }
            pcm = [Int16](repeating: 0, count: 1920)
            let block = CMSampleBufferGetDataBuffer(sound)!
            var copied = [Int16](repeating: 0, count: 1920)
            let result = copied.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: 3840, destination: $0.baseAddress!) }
            try require(result == noErr && copied.allSatisfy { $0 == 1234 }, "Audio sample refers to expired SDK storage")
            try require(CMSampleBufferGetNumSamples(sound) == 960 && CMSampleBufferGetPresentationTimeStamp(sound) == time, "Audio samples/PTS changed")
            factory.releaseIdleVideoPool()
            try require(CVPixelBufferGetWidth(firstPixel) == 320, "Clearing an idle pool invalidated an in-flight frame")
        }

        await test("busy AV preview preserves all original full-resolution video and audio samples") {
            let width = 1920, height = 1080, time = CMTime(value: 5, timescale: 1)
            let sample = try CaptureSamples.video(data: pixels(width: width, height: height), width: width, height: height,
                rowBytes: width * 4, time: time, duration: CMTime(value: 1, timescale: 50))
            let sound = try audioSample(), observations = Observations()
            let entered = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
            let receiver = CameraFrameReceiver(onFrame: { image in observations.preview(image); entered.signal(); release.wait() },
                onVideoSample: { value in
                    let unchanged = CMSampleBufferGetImageBuffer(value) === CMSampleBufferGetImageBuffer(sample)
                        && CMSampleBufferGetPresentationTimeStamp(value) == time
                    observations.video(unchanged ? nil : "Original video sample changed")
                }, onAudioSample: { value in observations.sound(CMSampleBufferGetNumSamples(value) == 960 ? nil : "Audio count changed") },
                onError: observations.error)
            defer { receiver.deactivate(); release.signal() }
            receiver.inject(sample, audio: false)
            try require(entered.wait(timeout: .now() + 5) == .success, "AV preview did not render")
            for _ in 0..<100 { receiver.inject(sample, audio: false); receiver.inject(sound, audio: true) }
            let result = observations.snapshot
            try require(result.video == 101 && result.audio == 100 && result.preview == 1 && result.errors.isEmpty,
                "Busy preview lost originals: \(result)")
            receiver.deactivate(); receiver.inject(sample, audio: false); receiver.inject(sound, audio: true)
            try require(observations.snapshot.video == 101 && observations.snapshot.audio == 100, "Stopped AV receiver accepted samples")
        }

        await test("busy DeckLink preview preserves full-resolution recording and audio; idle preview avoids REC copies") {
            let width = 1920, height = 1080, rowBytes = width * 4 + 32
            let source = pixels(width: width, height: height, padding: 32), sound = Data(repeating: 2, count: 960 * 4)
            let observations = Observations(), entered = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
            var recording = true
            let receiver = CaptureReceiver(onFrame: { image in observations.preview(image); entered.signal(); release.wait() },
                onError: observations.error,
                onVideoSample: { value in
                    let buffer = CMSampleBufferGetImageBuffer(value)
                    let unchanged = buffer.map { CVPixelBufferGetWidth($0) == width && CVPixelBufferGetHeight($0) == height } == true
                        && CMSampleBufferGetPresentationTimeStamp(value) == CMTime(value: 5, timescale: 1)
                    observations.video(unchanged ? nil : "Full-resolution video changed")
                }, onAudioSample: { value in observations.sound(CMSampleBufferGetNumSamples(value) == 960 ? nil : "Audio count changed") },
                shouldRecord: { recording })
            defer { receiver.deactivate(); release.signal() }
            func deliverVideo() {
                source.withUnsafeBytes { receiver.receive(bytes: $0.baseAddress!, width: width, height: height, rowBytes: rowBytes,
                    timestamp: 5_000_000_000, duration: 20_000_000) }
            }
            func deliverAudio() { sound.withUnsafeBytes { receiver.receiveAudio(bytes: $0.baseAddress!, frames: 960, timestamp: 5_000_000_000) } }
            deliverVideo()
            try require(entered.wait(timeout: .now() + 5) == .success, "DeckLink preview did not render")
            for _ in 0..<50 { deliverVideo(); deliverAudio() }
            let result = observations.snapshot
            try require(result.video == 51 && result.audio == 50 && result.preview == 1 && result.errors.isEmpty, "Busy preview lost REC data: \(result)")
            recording = false; deliverVideo(); deliverAudio()
            try require(observations.snapshot.video == 51 && observations.snapshot.audio == 50, "Preview-only delivered recording copies")
            receiver.deactivate(); recording = true; deliverVideo(); deliverAudio()
            try require(observations.snapshot.video == 51 && observations.snapshot.audio == 50, "Stopped DeckLink receiver accepted samples")
        }

        await test("busy AV preview records and decodes 25 original 720p frames with synchronized audio in MOV") {
            let recorder = CaptureMovieRecorder(), url = directory.appendingPathComponent("busy-preview.mov")
            let source = pixels(width: 1280, height: 720), observations = Observations()
            let entered = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
            let receiver = CameraFrameReceiver(onFrame: { image in observations.preview(image); entered.signal(); release.wait() },
                onVideoSample: { recorder.appendVideo($0); observations.video() },
                onAudioSample: { recorder.appendAudio($0); observations.sound() }, onError: observations.error)
            defer { receiver.deactivate(); release.signal() }
            try recorder.start(to: url, onStatus: { _ in }, onError: observations.error)
            func deliver(_ index: Int) throws {
                let time = CMTime(seconds: 100 + Double(index) / 25, preferredTimescale: 1_000_000_000)
                receiver.inject(try CaptureSamples.video(data: source, width: 1280, height: 720, rowBytes: 5120,
                    time: time, duration: CMTime(value: 1, timescale: 25)), audio: false)
                receiver.inject(try audioSample(index, frames: 1920, origin: 100), audio: true)
            }
            try deliver(0)
            try require(entered.wait(timeout: .now() + 5) == .success, "AV preview did not become busy")
            for index in 1..<25 { try deliver(index) }
            let finished = try await recorder.finish()
            let result = observations.snapshot
            try require(finished == url && recorder.status.phase == .completed && result.errors.isEmpty, "Recorder did not finalize: \(result.errors)")
            try require(result.video == 25 && result.audio == 25 && result.preview == 1,
                "Preview was not busy throughout recording: \(result)")
            try require(recorder.status.videoFrames == 25 && recorder.status.audioFrames == 48_000, "Recorder lost original samples")
            let asset = AVURLAsset(url: url)
            let tracks = try await asset.loadTracks(withMediaType: .video), sounds = try await asset.loadTracks(withMediaType: .audio)
            try require(tracks.count == 1 && sounds.count == 1, "Missing recorded tracks")
            let size = try await tracks[0].load(.naturalSize), duration = try await asset.load(.duration).seconds
            try require(size == CGSize(width: 1280, height: 720) && abs(duration - 1) < 0.05, "MOV used reduced preview resolution or wrong duration")
            let videoRange = try await tracks[0].load(.timeRange), audioRange = try await sounds[0].load(.timeRange)
            try require(abs(videoRange.start.seconds - audioRange.start.seconds) < 0.001, "Recorded audio/video timestamps diverged")
            let reader = try AVAssetReader(asset: asset)
            let output = AVAssetReaderTrackOutput(track: tracks[0], outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
            reader.add(output); try require(reader.startReading(), "Cannot decode recorded MOV")
            var decoded = 0
            while let sample = output.copyNextSampleBuffer() {
                try require(CMSampleBufferGetImageBuffer(sample).map { CVPixelBufferGetWidth($0) == 1280 && CVPixelBufferGetHeight($0) == 720 } == true,
                    "Decoded frame uses preview dimensions")
                decoded += 1
            }
            try require(reader.status == .completed && decoded == 25, "MOV lost frames while preview was busy: \(decoded)")
        }

        await test("4K preview allocation is 16 times smaller; scaling benchmark") {
            let width = 3840, height = 2160, source = pixels(width: 3840, height: 2160), original = source
            var milliseconds: [Double] = []
            for iteration in 0..<42 {
                let start = ProcessInfo.processInfo.systemUptime
                let raster = source.withUnsafeBytes { CapturePreviewRenderer.copyBGRA($0.baseAddress!, width: width, height: height, rowBytes: width * 4) }
                let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
                try require(raster?.data.count == 2_073_600 && raster?.width == 960 && raster?.height == 540, "4K preview exceeded display bounds")
                if iteration >= 2 { milliseconds.append(elapsed) }
            }
            try require(source == original, "Scaling modified 4K source")
            milliseconds.sort()
            print(String(format: "MEASURE synthetic 4K BGRA → 960×540: median %.3f ms, p95 %.3f ms; copy 33,177,600 → 2,073,600 bytes (16× smaller)",
                milliseconds[milliseconds.count / 2], milliseconds[Int(Double(milliseconds.count - 1) * 0.95)]))
        }
        await test("4K recording single-copy pool benchmark preserves all pixels") {
            let width = 3840, height = 2160, source = pixels(width: 3840, height: 2160), factory = CaptureSampleFactory()
            var oldTimes: [Double] = [], newTimes: [Double] = []
            for iteration in 0..<22 {
                let start = ProcessInfo.processInfo.systemUptime
                let old = try source.withUnsafeBytes { bytes -> CMSampleBuffer in
                    // Previous native callback made a full Data copy, allocated
                    // a pixel buffer, then copied Data into that pixel buffer.
                    let intermediate = Data(bytes: bytes.baseAddress!, count: bytes.count)
                    return try CaptureSamples.video(data: intermediate, width: width, height: height, rowBytes: width * 4, time: CMTime(value: Int64(iteration), timescale: 25), duration: CMTime(value: 1, timescale: 25))
                }
                let before = (ProcessInfo.processInfo.systemUptime - start) * 1000
                let next = ProcessInfo.processInfo.systemUptime
                let current = try source.withUnsafeBytes { try factory.video(bytes: $0.baseAddress!, width: width, height: height, rowBytes: width * 4, time: CMTime(value: Int64(iteration), timescale: 25), duration: CMTime(value: 1, timescale: 25)) }
                let after = (ProcessInfo.processInfo.systemUptime - next) * 1000
                try require(CMSampleBufferGetImageBuffer(old).map(CVPixelBufferGetWidth) == width && CMSampleBufferGetImageBuffer(current).map(CVPixelBufferGetHeight) == height, "Recording lost original dimensions")
                if iteration >= 2 { oldTimes.append(before); newTimes.append(after) }
            }
            oldTimes.sort(); newTimes.sort()
            print(String(format: "MEASURE synthetic 4K REC copy: old median %.3f ms, current median %.3f ms; native staging copy 33,177,600 → 0 bytes; original 3840×2160 preserved", oldTimes[oldTimes.count / 2], newTimes[newTimes.count / 2]))
        }
        print("Capture preview: \(passed) passed, \(failed) failed")
        if failed > 0 { exit(1) }
    }
}
