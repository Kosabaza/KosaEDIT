import Foundation
import AVFoundation
import CoreVideo
import CryptoKit

private enum ReferenceAudioFailure: Error { case failed(String) }

private final class TrackedReferencePresentation: AVPlayerItemTrack {
    let source: AVAssetTrack
    var testEnabled: Bool
    var writes = 0
    override var assetTrack: AVAssetTrack? { source }
    override var isEnabled: Bool {
        get { testEnabled }
        set { testEnabled = newValue; writes += 1 }
    }
    init(source: AVAssetTrack, enabled: Bool) { self.source = source; self.testEnabled = enabled; super.init() }
}
private final class TrackedReferenceItem: AVPlayerItem {
    var presentations: [AVPlayerItemTrack] = []
    override var tracks: [AVPlayerItemTrack] { presentations }
}
private func requireAudio(_ value: @autoclosure () throws -> Bool, _ message: String) throws {
    if try !value() { throw ReferenceAudioFailure.failed(message) }
}

/// Pure asset encoding/decoding; no AVPlayer is created or played and no audio
/// device is opened. Four independent tracks each carry a known sine tone.
private func writeAudioFixture(_ url: URL, tones: [Double]) async throws {
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    let video = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: 64, AVVideoHeightKey: 64])
    let pixels = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 64])
    writer.add(video)
    let audio = tones.map { _ in AVAssetWriterInput(mediaType: .audio, outputSettings: [
        AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1,
        AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
        AVLinearPCMIsNonInterleaved: false]) }
    for input in audio { try requireAudio(writer.canAdd(input), "Fixture rejected audio input"); writer.add(input) }
    var description: CMAudioFormatDescription?
    var format = AudioStreamBasicDescription(mSampleRate: 48_000, mFormatID: kAudioFormatLinearPCM,
        mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, mBytesPerPacket: 2,
        mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0)
    try requireAudio(CMAudioFormatDescriptionCreate(allocator: kCFAllocatorDefault, asbd: &format,
        layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil,
        formatDescriptionOut: &description) == noErr, "Fixture audio format failed")
    try requireAudio(writer.startWriting(), "Fixture writer did not start")
    writer.startSession(atSourceTime: .zero)
    for index in 0..<25 {
        while !video.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 1_000_000) }
        var buffer: CVPixelBuffer?
        try requireAudio(CVPixelBufferPoolCreatePixelBuffer(nil, pixels.pixelBufferPool!, &buffer) == kCVReturnSuccess, "Fixture pixel allocation failed")
        CVPixelBufferLockBaseAddress(buffer!, []); memset(CVPixelBufferGetBaseAddress(buffer!)!, Int32(index * 8), CVPixelBufferGetDataSize(buffer!)); CVPixelBufferUnlockBaseAddress(buffer!, [])
        try requireAudio(pixels.append(buffer!, withPresentationTime: CMTime(value: Int64(index), timescale: 25)), "Fixture video append failed")
        let count = 1920
        for (track, frequency) in tones.enumerated() {
            while !audio[track].isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 1_000_000) }
            var samples = [Int16](repeating: 0, count: count)
            for position in 0..<count {
                let phase = Double(index * count + position) / 48_000
                samples[position] = Int16((sin(2 * .pi * frequency * phase) * 6553).rounded())
            }
            var block: CMBlockBuffer?
            try requireAudio(CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil,
                blockLength: count * 2, blockAllocator: kCFAllocatorDefault, customBlockSource: nil,
                offsetToData: 0, dataLength: count * 2, flags: 0, blockBufferOut: &block) == noErr, "Fixture audio block failed")
            let copied = samples.withUnsafeBytes { CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block!, offsetIntoDestination: 0, dataLength: count * 2) }
            try requireAudio(copied == noErr, "Fixture audio bytes failed")
            var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 48_000), presentationTimeStamp: CMTime(value: Int64(index * count), timescale: 48_000), decodeTimeStamp: .invalid)
            var sample: CMSampleBuffer?, size = 2
            try requireAudio(CMSampleBufferCreateReady(allocator: kCFAllocatorDefault, dataBuffer: block!, formatDescription: description!,
                sampleCount: count, sampleTimingEntryCount: 1, sampleTimingArray: &timing,
                sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample) == noErr, "Fixture audio sample failed")
            try requireAudio(audio[track].append(sample!), "Fixture audio append failed")
        }
    }
    video.markAsFinished(); audio.forEach { $0.markAsFinished() }
    writer.endSession(atSourceTime: CMTime(value: 1, timescale: 1))
    await withCheckedContinuation { continuation in writer.finishWriting { continuation.resume() } }
    try requireAudio(writer.status == .completed, writer.error?.localizedDescription ?? "Fixture writer failed")
}

private struct DecodedReferenceAudio {
    var samples: [Float]
    var bufferCount: Int
    var startSeconds: Double
    var endSeconds: Double
    var maximumGapSeconds: Double
}
private func decodedMonoResult(_ asset: AVAsset, tracks: [AVAssetTrack], mix: AVAudioMix? = nil) throws -> DecodedReferenceAudio {
    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: [AVFormatIDKey: kAudioFormatLinearPCM,
        AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 32,
        AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false])
    output.audioMix = mix
    try requireAudio(reader.canAdd(output), "Audio decoder rejected PCM mix output")
    reader.add(output); try requireAudio(reader.startReading(), reader.error?.localizedDescription ?? "Audio reader failed")
    var pcm: [Float] = [], bufferCount = 0
    var startSeconds: Double?, previousEnd: Double?, maximumGap = 0.0
    while let sample = output.copyNextSampleBuffer() {
        guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }
        let timestamp = CMSampleBufferGetPresentationTimeStamp(sample).seconds
        let sampleCount = CMSampleBufferGetNumSamples(sample)
        try requireAudio(timestamp.isFinite && sampleCount > 0, "PCM decoder returned invalid sample timing")
        if let previousEnd { maximumGap = max(maximumGap, abs(timestamp - previousEnd)) }
        if startSeconds == nil { startSeconds = timestamp }
        previousEnd = timestamp + Double(sampleCount) / 48_000
        bufferCount += 1
        let size = CMBlockBufferGetDataLength(block)
        try requireAudio(size == sampleCount * MemoryLayout<Float>.size, "PCM decoder sample count does not match its bytes")
        var values = [Float](repeating: 0, count: size / 4)
        let status = values.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: size, destination: $0.baseAddress!) }
        try requireAudio(status == noErr, "PCM decoder copy failed"); pcm.append(contentsOf: values)
    }
    try requireAudio(reader.status == .completed, reader.error?.localizedDescription ?? "PCM decode incomplete")
    return .init(samples: pcm, bufferCount: bufferCount, startSeconds: startSeconds ?? 0,
                 endSeconds: previousEnd ?? 0, maximumGapSeconds: maximumGap)
}
private func decodedMono(_ asset: AVAsset, tracks: [AVAssetTrack], mix: AVAudioMix? = nil) throws -> [Float] {
    try decodedMonoResult(asset, tracks: tracks, mix: mix).samples
}
private func amplitude(_ frequency: Double, samples: [Float]) -> Double {
    var cosine = 0.0, sine = 0.0
    for (index, sample) in samples.enumerated() {
        let angle = 2 * .pi * frequency * Double(index) / 48_000
        cosine += Double(sample) * cos(angle); sine += Double(sample) * sin(angle)
    }
    return 2 * hypot(cosine, sine) / Double(max(1, samples.count))
}

@main @MainActor private struct ReferenceAudioRegressions {
    static func main() async {
        setbuf(stdout, nil)
        var passed = 0
        func pass(_ message: String) { passed += 1; print("PASS " + message) }
        guard let namespace = Bundle.main.bundleIdentifier, namespace.hasPrefix("pl.kosa.KosaEdit.tests.ReferenceAudio.") else { exit(1) }
        defer { UserDefaults.standard.removePersistentDomain(forName: namespace) }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("KosaReferenceAudio-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directory) }
            let tool = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Vendor/FFmpeg/bin/ffmpeg")
            try requireAudio(FileManager.default.isExecutableFile(atPath: tool.path), "Bundled FFmpeg required for audio preservation regression")
            MediaToolLocator.configure(ffmpeg: tool)
            let tones = [440.0, 660.0, 880.0, 1100.0]
            let source = directory.appendingPathComponent("camera-four-mono.mov")
            try await writeAudioFixture(source, tones: tones)
            let originalHash = SHA256.hash(data: try Data(contentsOf: source))
            let inspection = await MediaInspector.inspect(source)
            try requireAudio(inspection.nativePlayable && inspection.hasAudio == true && inspection.audioTrackCount == 4, "Native audio metadata lost one of four independent tracks")
            pass("native inspection detects four mono audio tracks")
            let proxyURL = directory.appendingPathComponent("proxy-four-mono.mov")
            try await ReferenceProxyConverter().convert(source: source, destination: proxyURL, executable: tool, timecode: nil)
            let proxy = await MediaInspector.inspect(proxyURL)
            try requireAudio(proxy.nativePlayable && proxy.hasAudio == true && proxy.audioTrackCount == 4, "Proxy omitted camera audio tracks")
            pass("production proxy retains all four camera audio tracks")
            try requireAudio(SHA256.hash(data: try Data(contentsOf: source)) == originalHash, "Proxy conversion changed original source")
            pass("proxy conversion leaves the source bytes unchanged")
            let asset = AVURLAsset(url: proxyURL)
            let tracks = try await asset.loadTracks(withMediaType: .audio)
            let playbackItem = AVPlayerItem(asset: asset)
            ReferenceAudioPlayback.configure(playbackItem, tracks: tracks)
            try requireAudio(playbackItem.audioTimePitchAlgorithm == .timeDomain, "Reference audio uses expensive spectral processing instead of realtime time-domain processing")
            pass("reference item uses realtime time-domain pitch processing once per item")
            try requireAudio(playbackItem.audioMix?.inputParameters.count == tracks.count, "Item configuration omitted camera audio tracks")
            pass("configured reference item retains every audio mix input")
            let presentation = TrackedReferenceItem(asset: asset)
            let tracked = tracks.enumerated().map { TrackedReferencePresentation(source: $0.element, enabled: $0.offset % 2 == 0) }
            presentation.presentations = tracked
            await ReferenceAudioPlayback.enableTracks(in: presentation)
            await ReferenceAudioPlayback.enableTracks(in: presentation)
            try requireAudio(tracked.allSatisfy { $0.testEnabled } && tracked.enumerated().allSatisfy { $0.element.writes == ($0.offset % 2 == 0 ? 0 : 1) }, "Track preparation rewrote already enabled presentation flags")
            pass("repeated track preparation enables disabled audio only once without rewriting live tracks")
            for (index, track) in tracks.enumerated() {
                let format = try await track.load(.formatDescriptions).first!
                let description = CMAudioFormatDescriptionGetStreamBasicDescription(format)!.pointee
                try requireAudio(description.mFormatID == kAudioFormatLinearPCM && description.mSampleRate == 48_000 && description.mChannelsPerFrame == 1 && description.mBitsPerChannel == 16, "Proxy PCM channel format changed")
                let pcm = try decodedMono(asset, tracks: [track])
                try requireAudio(pcm.count == 48_000 && abs(amplitude(tones[index], samples: pcm) - 0.2) < 0.003, "Proxy track \(index + 1) lost its sine audio")
                pass("proxy PCM track \(index + 1) decodes its \(Int(tones[index])) Hz tone at 48 kHz")
                let enabled = try await track.load(.isEnabled)
                try requireAudio(enabled, "Proxy track \(index + 1) is disabled by MOV default flags")
                pass("proxy track \(index + 1) is enabled for native presentation")
            }
            let mediaSelection = try await asset.loadMediaSelectionGroup(for: .audible)
            print("MEASURE proxy audible selection options: \(mediaSelection?.options.count ?? 0); tracks=\(tracks.count)")
            let mix = ReferenceAudioPlayback.mix(for: tracks)
            let pcm = try decodedMono(asset, tracks: tracks, mix: mix)
            try requireAudio(pcm.count == 48_000, "Mixed PCM duration changed")
            for tone in tones {
                let measured = amplitude(tone, samples: pcm)
                print(String(format: "MEASURE normalized reference mix %.0f Hz amplitude %.5f", tone, measured))
                try requireAudio(abs(measured - 0.05) < 0.003, "Reference mix omitted/attenuated a camera channel incorrectly")
                pass("reference mix contains \(Int(tone)) Hz channel with normalized headroom")
            }
            try requireAudio(pcm.allSatisfy { $0.isFinite && abs($0) < 1 }, "Reference mix clips or contains nonfinite PCM")
            pass("reference mix retains finite PCM headroom without clipping")
            try requireAudio(ReferenceAudioPlayback.mix(for: []) == nil, "Audio-free clip acquired an invalid audio mix")
            pass("audio-free playback does not install an empty mix")
            let silentVideo = directory.appendingPathComponent("video-without-audio.mov")
            try await writeAudioFixture(silentVideo, tones: [])
            let silent = await MediaInspector.inspect(silentVideo)
            try requireAudio(silent.hasAudio == false && silent.audioTrackCount == 0, "Missing audio not distinguished from unknown metadata")
            pass("native video without an audio track reports missing audio")
            let silentProxy = directory.appendingPathComponent("silent-proxy.mov")
            try await ReferenceProxyConverter().convert(source: silentVideo, destination: silentProxy, executable: tool, timecode: nil)
            let silentConverted = await MediaInspector.inspect(silentProxy)
            try requireAudio(silentConverted.nativePlayable && silentConverted.hasAudio == false, "Optional audio mapping breaks video-only sources")
            pass("video-only proxy remains playable without fabricated audio")
            let missing = await MediaInspector.inspect(directory.appendingPathComponent("missing.mov"))
            try requireAudio(missing.hasAudio == nil, "Inaccessible media was incorrectly classified as a known silent track")
            pass("inaccessible media keeps unknown audio status")
            try requireAudio(try MediaInspector.parseProbeAudioTrackCount(Data("{\"streams\":[{\"codec_type\":\"video\"},{\"codec_type\":\"audio\"},{\"codec_type\":\"audio\"}]}".utf8)) == 2, "ffprobe audio track counting failed")
            pass("ffprobe parsing counts independent audio streams")
            try requireAudio(try MediaInspector.parseProbeAudioTrackCount(Data("{}".utf8)) == nil, "Absent ffprobe streams incorrectly mean no audio")
            pass("partial ffprobe data keeps unknown audio status")
            do {
                try await ReferenceProxyConverter().convert(source: source, destination: proxyURL, executable: tool, timecode: nil)
                throw ReferenceAudioFailure.failed("Existing proxy was overwritten")
            } catch let error as NSError { try requireAudio(error.domain == "KosaEdit.Media", "Unexpected overwrite rejection") }
            pass("proxy recreation requires a new file and cannot overwrite the old proxy")
            if CommandLine.arguments.count > 1 {
                let camera = URL(fileURLWithPath: CommandLine.arguments[1])
                let before = try FileManager.default.attributesOfItem(atPath: camera.path)
                let cameraInfo = await MediaInspector.inspect(camera)
                try requireAudio(cameraInfo.audioTrackCount == 4 && cameraInfo.hasAudio == true, "Actual Sony FX6 audio tracks could not be inspected")
                pass("real Sony FX6 MXF inspection detects four mono PCM tracks")
                let extraction = directory.appendingPathComponent("camera-audio-thirty-seconds.mov")
                let extracted = try MediaProcess.run(executable: tool, arguments: ["-nostdin", "-v", "error", "-threads", "2", "-i", camera.path,
                    "-t", "30", "-vn", "-map", "0:a?", "-c:a", "pcm_s16le", "-disposition:a", "default", extraction.path])
                try requireAudio(extracted.status == 0, "Read-only MXF audio sample extraction failed")
                let extractedAsset = AVURLAsset(url: extraction), extractedTracks = try await extractedAsset.loadTracks(withMediaType: .audio)
                try requireAudio(extractedTracks.count == 4, "Actual MXF audio extraction dropped tracks")
                var decodedChannels: [[Float]] = []
                for (index, track) in extractedTracks.enumerated() {
                    let decoded = try decodedMonoResult(extractedAsset, tracks: [track]), samples = decoded.samples
                    let rms = sqrt(samples.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(samples.count))
                    print(String(format: "MEASURE FX6 channel %d: %d samples, %d buffers, RMS %.6f, maximum timestamp gap %.9f s",
                        index + 1, samples.count, decoded.bufferCount, rms, decoded.maximumGapSeconds))
                    try requireAudio(samples.count == 1_440_000 && samples.allSatisfy { $0.isFinite }, "Actual MXF PCM sample decode failed")
                    try requireAudio(decoded.bufferCount > 1 && abs(decoded.startSeconds) <= 1 / 48_000 &&
                        abs(decoded.endSeconds - 30) <= 1 / 48_000 && decoded.maximumGapSeconds <= 1 / 48_000,
                        "Actual MXF PCM timestamps contain a gap or overlap")
                    decodedChannels.append(samples)
                    pass("actual FX6 channel \(index + 1) decodes 30 seconds of continuous finite PCM without playback")
                }
                let mixed = try decodedMonoResult(extractedAsset, tracks: extractedTracks,
                    mix: ReferenceAudioPlayback.mix(for: extractedTracks))
                try requireAudio(mixed.samples.count == 1_440_000 && mixed.maximumGapSeconds <= 1 / 48_000,
                    "Actual FX6 normalized mix has discontinuous PCM timing")
                var maximumMixError = 0.0
                for index in mixed.samples.indices {
                    let expected = decodedChannels.reduce(0.0) { $0 + Double($1[index]) } / Double(decodedChannels.count)
                    maximumMixError = max(maximumMixError, abs(Double(mixed.samples[index]) - expected))
                }
                print(String(format: "MEASURE FX6 30 s mix: %d samples, maximum channel-average error %.9f", mixed.samples.count, maximumMixError))
                try requireAudio(mixed.samples.allSatisfy { $0.isFinite && abs($0) <= 1 } && maximumMixError <= 0.000_01,
                    "Actual FX6 normalized mix omitted, clipped or changed an audio channel")
                pass("actual FX6 four-channel normalized mix decodes 30 seconds continuously and matches every source sample")
                let after = try FileManager.default.attributesOfItem(atPath: camera.path)
                try requireAudio(before[.size] as? NSNumber == after[.size] as? NSNumber && before[.modificationDate] as? Date == after[.modificationDate] as? Date, "Read-only FX6 test changed original size/date")
                pass("actual FX6 file size and modification date are unchanged")
            }
            print("Reference audio regressions: \(passed) checked, 0 failed")
        } catch { print("FAIL reference audio regression: \(error)"); exit(1) }
    }
}
