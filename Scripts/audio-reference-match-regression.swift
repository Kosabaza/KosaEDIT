import Foundation
import AVFoundation

@main struct AudioMatchRegression {
    static func main() async throws {
        if CommandLine.arguments.count > 2 {
            let job = AudioReferenceMatchJob()
            let tool = CommandLine.arguments.count > 3 ? URL(fileURLWithPath: CommandLine.arguments[3]) : nil
            func decoded(_ path: String, start: Double = 0, duration: Double?, key: String) async throws -> AudioReferenceMatchJob.Decoded {
                let folder = ProcessInfo.processInfo.environment["KOSA_MATCH_QA_CACHE"].map { URL(fileURLWithPath: $0) }
                let metadata = folder?.appendingPathComponent(key + "-v2.json")
                let bytes = folder?.appendingPathComponent(key + "-v2.bin")
                if let metadata, let bytes, let raw = try? Data(contentsOf: metadata),
                   let info = try? JSONSerialization.jsonObject(with: raw) as? [String: Any], info["path"] as? String == path, (info["start"] as? Double ?? 0) == start,
                   let duration = info["duration"] as? Double, let count = info["featureCount"] as? Int,
                   let data = try? Data(contentsOf: bytes), data.count >= count, (data.count - count) % 4 == 0 {
                    let features = data.prefix(count).map { Int8(bitPattern: $0) }
                    let hashes: [UInt32] = data.withUnsafeBytes { pointer in
                        stride(from: count, to: data.count, by: 4).map { pointer.loadUnaligned(fromByteOffset: $0, as: UInt32.self) }
                    }
                    return .init(fingerprint: .init(features: features, hashes: hashes), assetDuration: duration, method: "AVFoundation (QA fingerprint cache)")
                }
                let value = try await job.decode(url: URL(fileURLWithPath: path), start: start, duration: duration, ffmpeg: tool) { _ in }
                if let folder, let metadata, let bytes {
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    var data = Data(value.fingerprint.features.map { UInt8(bitPattern: $0) })
                    value.fingerprint.hashes.withUnsafeBytes { data.append(contentsOf: $0) }
                    try data.write(to: bytes)
                    try JSONSerialization.data(withJSONObject: ["path": path, "start": start, "duration": value.assetDuration, "featureCount": value.fingerprint.features.count], options: [.sortedKeys]).write(to: metadata)
                }
                return value
            }
            let windows: [Double] = CommandLine.arguments.count > 4 && CommandLine.arguments[4] == "both" ? [0, 60] : [CommandLine.arguments.count > 4 ? Double(CommandLine.arguments[4]) ?? 0 : 0]
            var results: [[String: Any]] = []
            for queryStart in windows {
            let start = Date()
            let audio = try await decoded(CommandLine.arguments[1], start: queryStart, duration: 90, key: queryStart == 0 ? "audio" : "audio-" + String(queryStart))
            let audioElapsed = Date().timeIntervalSince(start)
            let video = try await decoded(CommandLine.arguments[2], duration: nil, key: "video")
            let decodeElapsed = Date().timeIntervalSince(start)
            let result = try AudioReferenceMatcher.match(query: audio.fingerprint, source: video.fingerprint)
            let values: [String: Any] = ["queryInSeconds": queryStart, "audioDuration": audio.assetDuration, "audioMethod": audio.method,
                "videoDuration": video.assetDuration, "videoMethod": video.method,
                "querySeconds": result.queryDuration, "sourceSeconds": result.sourceDuration,
                "analysisGridSeconds": result.precisionSeconds, "ambiguous": result.ambiguous,
                "audioDecodeSeconds": audioElapsed, "totalDecodeSeconds": decodeElapsed,
                "elapsedSeconds": Date().timeIntervalSince(start),
                "fingerprintBytes": audio.fingerprint.features.count + audio.fingerprint.hashes.count * 4 + video.fingerprint.features.count + video.fingerprint.hashes.count * 4,
                "candidates": result.candidates.map { ["sourceInSeconds": $0.sourceInSeconds, "suggestedVideoAtAudioStart": $0.sourceInSeconds - queryStart, "tentative": $0.tentative, "similarity": $0.similarity, "anchors": $0.matchingAnchors, "coverage": $0.coverage] }]
            results.append(values)
            }
            let output: Any
            if results.count == 1 { output = results[0] } else { output = ["windows": results] }
            print(String(data: try JSONSerialization.data(withJSONObject: output, options: [.prettyPrinted, .sortedKeys]), encoding: .utf8)!)
            return
        }
        var passed = 0
        func check(_ condition: Bool, _ message: String) { if !condition { fatalError(message) }; passed += 1; print("PASS \(message)") }
        func signal(seconds: Double, seed: Int) -> [Float] {
            let count = Int(seconds * 8000)
            return (0..<count).map { i in
                let t = Double(i) / 8000, section = Int(t * (4.3 + Double(seed) * 0.271))
                let a = Double(170 + ((section * section * 97 + seed * 193 + section * seed * 37) % 1500))
                let b = Double(220 + ((section * section * 71 + seed * 353 + section * seed * 73) % 1800))
                let envelope = 0.3 + 0.2 * sin(t * 3.3 + Double(seed))
                return Float(envelope * (sin(t * a * 2 * .pi) + 0.6 * sin(t * b * 2 * .pi)))
            }
        }
        func fingerprint(_ samples: [Float]) throws -> AudioFingerprint {
            let builder = AudioFingerprintBuilder()
            for start in stride(from: 0, to: samples.count, by: 4096) { try builder.append(Array(samples[start..<min(start + 4096, samples.count)])) }
            return builder.finish()
        }
        let music = signal(seconds: 14, seed: 1), prefix = signal(seconds: 7.232, seed: 9), suffix = signal(seconds: 8, seed: 8)
        let query = try fingerprint(music)
        let source = try fingerprint(prefix + music + suffix)
        let aligned = try AudioReferenceMatcher.match(query: query, source: source)
        check(abs((aligned.candidates.first?.sourceInSeconds ?? -100) - 7.232) <= 0.064, "known spectral offset within 64 ms")
        check((aligned.candidates.first?.similarity ?? 0) > 0.8, "same soundtrack strong verification")
        let noisy = (prefix + music + suffix).enumerated().map { index, sample in sample * 0.35 + Float(sin(Double(index) * 0.783)) * 0.015 }
        let altered = try AudioReferenceMatcher.match(query: query, source: fingerprint(noisy))
        check(abs((altered.candidates.first?.sourceInSeconds ?? -100) - 7.232) <= 0.064, "gain and noise retain offset")
        let repeated = try AudioReferenceMatcher.match(query: query, source: fingerprint(prefix + music + suffix + music + suffix))
        check(repeated.candidates.count >= 2 && repeated.ambiguous, "repeated music produces ambiguous distinct candidates")
        let unrelated = try AudioReferenceMatcher.match(query: query, source: fingerprint(signal(seconds: 40, seed: 12)))
        check(unrelated.candidates.isEmpty, "unrelated recording is not accepted")
        do { _ = try AudioReferenceMatcher.match(query: query, source: source, cancelled: { true }); fatalError("cancellation ignored") }
        catch is CancellationError { check(true, "matching cancellation") }
        do { _ = try AudioReferenceMatcher.match(query: fingerprint([Float](repeating: 0, count: 8000)), source: source); fatalError("short query accepted") }
        catch AudioMatchingError.insufficientAudio { check(true, "short query rejected") }
        let zero = try fingerprint([Float](repeating: 0, count: 8000 * 6))
        do { let silent = try AudioReferenceMatcher.match(query: zero, source: source); check(silent.candidates.isEmpty, "silence cannot become a match") }
        catch AudioMatchingError.noDistinctiveAudio { check(true, "silence cannot become a match") }
        let bounded = AudioFingerprintBuilder(maximumSeconds: 0.5)
        do { try bounded.append([Float](repeating: 0, count: 4001)); fatalError("unbounded fingerprint accepted") }
        catch AudioMatchingError.tooLong { check(true, "streaming duration cap rejects overflow before retaining PCM") }
        let finite = AudioFingerprintBuilder()
        try finite.append([Float](repeating: .nan, count: 48000))
        check(finite.finish().features.allSatisfy { $0 == 0 }, "nonfinite PCM is sanitized without contaminating descriptors")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("KosaMatchFixture-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let fixture = folder.appendingPathComponent("stereo-48k.wav")
        let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
        do {
            var settings = format.settings; settings[AVLinearPCMIsNonInterleaved] = false
            let file = try AVAudioFile(forWriting: fixture, settings: settings)
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4800)!
            for start in stride(from: 0, to: music.count * 6, by: 4800) {
                let count = min(4800, music.count * 6 - start); buffer.frameLength = AVAudioFrameCount(count)
                for channel in 0..<2 { for i in 0..<count { buffer.floatChannelData![channel][i] = music[(start + i) / 6] * (channel == 0 ? 0.8 : 0.6) } }
                try file.write(from: buffer)
            }
        }
        let native = try await AudioReferenceMatchJob().decode(url: fixture, start: 2, duration: 6, ffmpeg: nil) { _ in }
        check(abs(native.assetDuration - 14) < 0.001 && abs(native.fingerprint.duration - 6) < 0.07, "native stereo48k is streamed down to mono8k with exact source range")
        let cachedNative = try await AudioReferenceMatchJob().decode(url: fixture, start: 2, duration: 6, ffmpeg: nil) { _ in }
        check(cachedNative.method.contains("cached fingerprint") && cachedNative.fingerprint.features == native.fingerprint.features,
              "unchanged soundtrack reuses bounded fingerprint cache without decoding")
        let nativeMatch = try AudioReferenceMatcher.match(query: native.fingerprint, source: fingerprint(music))
        check(abs((nativeMatch.candidates.first?.sourceInSeconds ?? -100) - 2) <= 0.064, "native resampling retains source In offset")
        let originalAsset = AVURLAsset(url: fixture)
        let audioTrack = try await originalAsset.loadTracks(withMediaType: .audio).first!
        let composition = AVMutableComposition()
        let shiftedTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!
        try shiftedTrack.insertTimeRange(.init(start: .zero, duration: CMTime(seconds: 14, preferredTimescale: 48000)), of: audioTrack,
                                        at: CMTime(seconds: 1.504, preferredTimescale: 48000))
        let shiftedURL = folder.appendingPathComponent("nonzero-track-start.mov")
        let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough)!
        var exported = false
        if #available(macOS 15, *) {
            try await exporter.export(to: shiftedURL, as: .mov); exported = true
        } else {
            exporter.outputURL = shiftedURL; exporter.outputFileType = .mov
            await exporter.export(); exported = exporter.status == .completed
        }
        check(exported, "native delayed-audio edit-list fixture exports offline")
        let shifted = try await AudioReferenceMatchJob().decode(url: shiftedURL, start: 0, duration: nil, ffmpeg: nil) { _ in }
        let shiftedMatch = try AudioReferenceMatcher.match(query: query, source: shifted.fingerprint)
        check(abs((shiftedMatch.candidates.first?.sourceInSeconds ?? -100) - 1.504) <= 0.064, "nonzero audio track start remains in original video source coordinates")
        let attributes = try FileManager.default.attributesOfItem(atPath: fixture.path)
        let originalModified = attributes[.modificationDate] as! Date, fileSize = (attributes[.size] as! NSNumber).uint64Value
        let change = try FileHandle(forUpdating: fixture); try change.seek(toOffset: fileSize / 3)
        try change.write(contentsOf: Data(repeating: 0, count: 32)); try change.close()
        try FileManager.default.setAttributes([.modificationDate: originalModified], ofItemAtPath: fixture.path)
        let replaced = try await AudioReferenceMatchJob().decode(url: fixture, start: 2, duration: 6, ffmpeg: nil) { _ in }
        check(!replaced.method.contains("cached fingerprint"), "same-size same-mtime changed audio invalidates cached descriptors through ctime")
        let cancelledJob = AudioReferenceMatchJob(); cancelledJob.cancel()
        do { _ = try await cancelledJob.decode(url: URL(fileURLWithPath: "/offline/not-read.wav"), start: 0, duration: 4, ffmpeg: nil) { _ in }; fatalError("decoder cancellation ignored") }
        catch is CancellationError { check(true, "cancelled decoder performs no file read") }
        print("Audio reference matching: \(passed) passed, 0 failed")
    }
}
