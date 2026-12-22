import Foundation
import AVFoundation

@main struct SetlistWaveformRegression {
    @MainActor static func main() async throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1])
        let first = directory.appendingPathComponent("one.wav"), second = directory.appendingPathComponent("two.wav")
        try fixture(first, amplitude: 0.25, seconds: 1)
        try fixture(second, amplitude: 0.75, seconds: 2)
        var checks = 0
        func check(_ name: String, _ passes: Bool) throws {
            guard passes else { throw NSError(domain: "FAIL " + name, code: 1) }
            checks += 1; print("PASS " + name)
        }
        let one = ShowScene(name: "One", startFrame: 100, durationFrames: 100, audioPath: first.path)
        let two = ShowScene(name: "Two", startFrame: 300, durationFrames: 100, audioPath: second.path)
        var project = ShowProject(scenes: [one, two])
        let cache = SetlistWaveformCache()
        cache.sync(project: project)
        try await until { cache.waveform(for: two) != nil }
        try check("both songs load without selecting either song", cache.waveform(for: one) != nil && cache.waveform(for: two) != nil)
        try check("envelopes retain independent source durations", cache.waveform(for: one)?.duration == 1 && cache.waveform(for: two)?.duration == 2)
        try check("every envelope has bounded peaks", cache.waveforms.values.allSatisfy { $0.peaks.count == 1200 })
        try check("real sample peaks are not copied from selected song", abs((cache.waveform(for: one)?.peaks.max() ?? 0) - 0.25) < 0.0001 && abs((cache.waveform(for: two)?.peaks.max() ?? 0) - 0.75) < 0.0001)
        let oldRevision = cache.revision
        project.scenes.append(.init(name: "Repeat", startFrame: 500, durationFrames: 100, audioPath: second.path))
        cache.sync(project: project)
        try await Task.sleep(for: .milliseconds(100))
        try check("duplicate file shares one waveform and no decode", cache.waveforms.count == 2 && cache.revision == oldRevision)
        let duplicate = project.scenes[2]
        try check("duplicate song can retrieve the same envelope", cache.waveform(for: duplicate) == cache.waveform(for: two))
        project.scenes.removeFirst(); cache.sync(project: project)
        try await until { cache.waveform(for: one) == nil }
        try check("removed links leave the cache", cache.waveforms.count == 1)
        try fixture(second, amplitude: 0.5, seconds: 3)
        cache.sync(project: project)
        try await until { cache.waveform(for: two)?.duration == 3 }
        try check("same-path replacement refreshes file metadata", abs((cache.waveform(for: two)?.peaks.max() ?? 0) - 0.5) < 0.0001)
        let missing = directory.appendingPathComponent("missing.wav")
        let missingSong = ShowScene(name: "Missing", startFrame: 1000, durationFrames: 100, audioPath: missing.path)
        project.scenes.append(missingSong); cache.sync(project: project)
        try await Task.sleep(for: .milliseconds(100))
        try check("missing recording does not remove readable envelopes", cache.waveform(for: missingSong) == nil && cache.waveform(for: two) != nil)
        try fixture(missing, amplitude: 0.6, seconds: 1)
        cache.sync(project: project)
        try await until { cache.waveform(for: missingSong) != nil }
        try check("relinked missing recording can be retried", cache.waveform(for: missingSong)?.duration == 1)
        let knownLTC = WAVLTCReference(path: first.path, channel: 0, frameRate: .fps25, sampleRate: 48000,
                                       sampleCount: 48000, firstDecodedFrame: 100, firstSampleIndex: 0, detectedStartFrame: 100)
        let ltcSong = ShowScene(name: "LTC", startFrame: 2000, durationFrames: 100, audioPath: first.path, ltcReference: knownLTC)
        let replacement = ShowProject(scenes: [ltcSong])
        cache.sync(project: project); cache.sync(project: replacement)
        try await Task.sleep(for: .milliseconds(100))
        try check("stale project callbacks cannot repopulate replacement", cache.waveforms.isEmpty)
        try check("known LTC provenance is not a listening envelope", cache.waveform(for: ltcSong) == nil)
        cache.sync(project: project); cache.cancel()
        try await Task.sleep(for: .milliseconds(100))
        try check("cancel invalidates metadata and decode completions", cache.waveforms.isEmpty)
        print("Setlist waveform regressions: \(checks) passed, 0 failed")
    }

    @MainActor private static func until(_ condition: () -> Bool) async throws {
        for _ in 0..<300 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw NSError(domain: "Waveform timeout", code: 2)
    }
    private static func fixture(_ url: URL, amplitude: Float, seconds: Int) throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(48_000 * seconds))!
        buffer.frameLength = buffer.frameCapacity
        for index in 0..<Int(buffer.frameLength) { buffer.floatChannelData![0][index] = index % 2 == 0 ? amplitude : -amplitude }
        try file.write(from: buffer)
    }
}
