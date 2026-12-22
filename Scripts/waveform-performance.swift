import AVFoundation
import Foundation

/// Read-only comparison with the pre-0.8.5 scalar implementation. Creates a
/// disposable multichannel CAF; never opens a playback device or application.
@main private struct WaveformPerformance {
    private static func scalar(_ url: URL, bins: Int = 1200) throws -> ReferenceWaveformLoader.Waveform {
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let length = file.length, format = file.processingFormat
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16_384)!
        var peaks = [Float](repeating: 0, count: bins), offset: Int64 = 0
        while offset < length {
            try file.read(into: buffer, frameCount: AVAudioFrameCount(min(Int64(buffer.frameCapacity), length - offset)))
            let channels = buffer.floatChannelData!
            for frame in 0..<Int(buffer.frameLength) {
                var peak: Float = 0
                for channel in 0..<Int(format.channelCount) {
                    let sample = abs(channels[channel][frame])
                    if sample.isFinite { peak = max(peak, sample) }
                }
                let bin = min(bins - 1, Int(Double(offset + Int64(frame)) * Double(bins) / Double(max(1, length))))
                peaks[bin] = max(peaks[bin], peak)
            }
            offset += Int64(buffer.frameLength)
        }
        return (peaks, Double(length) / format.sampleRate)
    }

    private static func vector(_ url: URL) throws -> ReferenceWaveformLoader.Waveform {
        let loader = ReferenceWaveformLoader(), done = DispatchSemaphore(value: 0)
        var result: Result<ReferenceWaveformLoader.Waveform, Error>?
        loader.load(path: url.path) { result = $0; done.signal() }
        guard done.wait(timeout: .now() + 30) == .success, let result else { throw NSError(domain: "WaveformBenchmark", code: 1) }
        return try result.get()
    }

    private static func fixture(_ url: URL) throws {
        let layout = AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | 4)!
        let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, interleaved: false, channelLayout: layout)
        var settings = format.settings; settings[AVLinearPCMIsNonInterleaved] = false
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16_384)!
        for frame in 0..<16_384 {
            for channel in 0..<4 { buffer.floatChannelData![channel][frame] = Float((frame * 31 + channel * 17) % 2001 - 1000) / 1000 }
        }
        var remaining = 180 * 48_000
        while remaining > 0 {
            buffer.frameLength = AVAudioFrameCount(min(16_384, remaining))
            try file.write(from: buffer)
            remaining -= Int(buffer.frameLength)
        }
    }

    static func main() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("KosaWaveformBenchmark-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("four-channel.caf")
        try fixture(file)
        let reference = try scalar(file), optimized = try vector(file)
        guard reference.peaks == optimized.peaks && reference.duration == 180 && optimized.duration == 180 else {
            throw NSError(domain: "WaveformBenchmark", code: 2)
        }
        var scalarTimes: [Double] = [], vectorTimes: [Double] = []
        for _ in 0..<5 {
            var start = ProcessInfo.processInfo.systemUptime
            let old = try scalar(file)
            scalarTimes.append(ProcessInfo.processInfo.systemUptime - start)
            start = ProcessInfo.processInfo.systemUptime
            let new = try vector(file)
            vectorTimes.append(ProcessInfo.processInfo.systemUptime - start)
            guard old.peaks == new.peaks else { throw NSError(domain: "WaveformBenchmark", code: 3) }
        }
        let scalarMean = scalarTimes.reduce(0, +) / Double(scalarTimes.count)
        let vectorMean = vectorTimes.reduce(0, +) / Double(vectorTimes.count)
        let summary: [String: Any] = [
            "seconds": 180, "sampleRate": 48_000, "channels": 4, "frames": 8_640_000, "displayBins": 1200,
            "repetitions": 5, "exactPeaks": true, "optimizedBuild": true,
            "scalarMilliseconds": scalarTimes.map { $0 * 1000 }, "vectorMilliseconds": vectorTimes.map { $0 * 1000 },
            "scalarMeanMilliseconds": scalarMean * 1000, "vectorMeanMilliseconds": vectorMean * 1000,
            "speedup": scalarMean / vectorMean, "hardwarePlayback": false
        ]
        if CommandLine.arguments.count > 1 {
            try JSONSerialization.data(withJSONObject: summary, options: [.prettyPrinted, .sortedKeys])
                .write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .atomic)
        }
        print(String(format: "MEASURE 180 s / 4 channels / 48 kHz exact waveform: scalar %.3f ms, vector %.3f ms, %.2fx speedup, 5 repetitions",
                     scalarMean * 1000, vectorMean * 1000, scalarMean / vectorMean))
        print("PASS every display peak and duration match the previous scalar implementation on all five timed reads")
    }
}
