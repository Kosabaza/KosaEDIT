import AVFoundation
import Foundation

@main struct KosaWaveformRegression {
    enum Failure: Error { case timeout, assertion(String) }
    final class Box<T> { let lock = NSLock(); var value: T?; func set(_ value: T) { lock.lock(); self.value = value; lock.unlock() }; func get() -> T? { lock.lock(); defer { lock.unlock() }; return value } }
    static func expect(_ condition: Bool, _ message: String) throws { if !condition { throw Failure.assertion(message) } }
    static func write(_ url: URL, seconds: Int = 1, left: Float, right: Float) throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
        var settings = format.settings
        settings[AVLinearPCMIsNonInterleaved] = false
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48000)!
        buffer.frameLength = 48000
        for i in 0..<48000 { buffer.floatChannelData![0][i] = i < 24000 ? left : left / 2; buffer.floatChannelData![1][i] = i < 24000 ? right : 0 }
        for _ in 0..<seconds { try file.write(from: buffer) }
    }
    static func wait(_ loader: ReferenceWaveformLoader, path: String?) throws -> ReferenceWaveformLoader.Waveform {
        let done = DispatchSemaphore(value: 0)
        let box = Box<Result<ReferenceWaveformLoader.Waveform, Error>>()
        loader.load(path: path) { result in box.set(result); done.signal() }
        guard done.wait(timeout: .now()+10) == .success else { throw Failure.timeout }
        return try box.get()!.get()
    }
    static func checkEveryBin(_ folder: URL, frames: Int, bins: Int, channels: Int = 3, nonfinite: Bool = false) throws {
        let url = folder.appendingPathComponent("exact-\(frames)-\(bins)-\(nonfinite).caf")
        let layout = AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | UInt32(channels))!
        let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, interleaved: false, channelLayout: layout)
        var settings = format.settings; settings[AVLinearPCMIsNonInterleaved] = false
        var file: AVAudioFile? = try AVAudioFile(forWriting: url, settings: settings)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))!
        buffer.frameLength = AVAudioFrameCount(frames)
        var expected = [Float](repeating: 0, count: bins)
        for frame in 0..<frames {
            for channel in 0..<channels {
                var sample = Float((frame * 31 + channel * 17) % 2001 - 1000) / 1000
                if nonfinite && frame % 7 == 0 { sample = channel == 0 ? .nan : channel == 1 ? .infinity : -.infinity }
                buffer.floatChannelData![channel][frame] = sample
                if sample.isFinite {
                    let bin = min(bins - 1, Int(Double(frame) * Double(bins) / Double(frames)))
                    expected[bin] = max(expected[bin], abs(sample))
                }
            }
        }
        try file!.write(from: buffer)
        file = nil
        let result = try wait(ReferenceWaveformLoader(binCount: bins), path: url.path)
        if result.peaks != expected {
            for bin in 0..<bins where result.peaks[bin] != expected[bin] {
                fputs("MISMATCH bin \(bin): actual \(result.peaks[bin]), expected \(expected[bin]), duration \(result.duration)\n", stderr)
                break
            }
        }
        try expect(result.peaks == expected, "Exact scalar peaks mismatch: frames \(frames), bins \(bins), nonfinite \(nonfinite)")
    }
    static func main() throws {
        let folder = URL(fileURLWithPath: "/private/tmp/KosaWaveform-"+UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let audio = folder.appendingPathComponent("stereo.caf")
        try write(audio, left: 0.25, right: 0.75)
        let loader = ReferenceWaveformLoader()
        let waveform = try wait(loader, path: audio.path)
        try expect(waveform.peaks.count == 1200 && abs(waveform.duration-1) < 0.000001, "bins and duration")
        try expect(abs(waveform.peaks[100]-0.75) < 0.000001 && abs(waveform.peaks[1000]-0.125) < 0.000001, "stereo peaks")
        print("PASS actual stereo AVAudioFile waveform and duration")
        let cached = try wait(loader, path: audio.path)
        try expect(cached.peaks == waveform.peaks, "cached peaks")
        print("PASS repeated path cache result")
        let empty = try wait(loader, path: nil)
        try expect(empty.peaks.isEmpty && empty.duration == 0, "nil resets")
        print("PASS nil clears waveform")
        let missing = folder.appendingPathComponent("missing.caf")
        do { _ = try wait(loader, path: missing.path); throw Failure.assertion("missing file succeeded") } catch let error as Failure { throw error } catch { print("PASS missing file failure") }
        try write(audio, seconds: 2, left: 0.4, right: 0.1)
        let changed = try wait(loader, path: audio.path)
        try expect(abs(changed.duration-2) < 0.000001 && abs(changed.peaks[100]-0.4) < 0.000001, "cache invalidation")
        print("PASS modified file metadata invalidates cache")
        let both = DispatchSemaphore(value: 0), callbacks = Box<Int>(); callbacks.set(0)
        for _ in 0..<2 { loader.load(path: audio.path) { result in if case .success = result { callbacks.set((callbacks.get() ?? 0)+1) }; both.signal() } }
        try expect(both.wait(timeout: .now()+10) == .success && both.wait(timeout: .now()+10) == .success && callbacks.get() == 2, "coalesced callbacks")
        print("PASS same path callback delivery")
        let longAudio = folder.appendingPathComponent("long.caf")
        try write(longAudio, seconds: 60, left: 0.1, right: 0.2)
        let obsolete = Box<Bool>(); obsolete.set(false)
        loader.load(path: longAudio.path) { _ in obsolete.set(true) }
        loader.cancel()
        _ = try wait(loader, path: nil)
        try expect(obsolete.get() == false, "cancelled request delivered")
        print("PASS cancel prevents stale callback")
        let background = Box<Bool>(); let done = DispatchSemaphore(value: 0)
        loader.load(path: audio.path) { _ in background.set(!Thread.isMainThread); done.signal() }
        try expect(done.wait(timeout: .now()+10) == .success && background.get() == true, "completion on main")
        print("PASS completion stays off main thread")
        try checkEveryBin(folder, frames: 37, bins: 1200)
        print("PASS short audio retains empty bins and exact multichannel sample peaks")
        try checkEveryBin(folder, frames: 35_791, bins: 1200)
        print("PASS irregular bin and audio block boundaries match scalar peaks exactly")
        try checkEveryBin(folder, frames: 16_417, bins: 97)
        print("PASS peaks spanning the read block boundary match scalar reduction")
        try checkEveryBin(folder, frames: 33_007, bins: 1)
        print("PASS one display bin reduces multiple complete audio blocks")
        try checkEveryBin(folder, frames: 129, bins: 120_000)
        print("PASS maximum bin count preserves sparse sample positions")
        try checkEveryBin(folder, frames: 35_791, bins: 97, nonfinite: true)
        print("PASS NaN and infinity never hide adjacent finite sample peaks")
        try checkEveryBin(folder, frames: 35_791, bins: 97, channels: 1, nonfinite: true)
        print("PASS mono NaN samples retain finite peaks without a second channel masking them")
        print("15/15 waveform regression checks passed")
    }
}
