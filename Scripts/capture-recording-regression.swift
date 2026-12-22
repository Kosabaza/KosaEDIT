import Foundation
import AVFoundation
import Darwin

struct ATEMError: LocalizedError { var message: String; init(_ message: String) { self.message = message }; var errorDescription: String? { message } }
struct CaptureTestError: Error { var message: String }
func require(_ condition: @autoclosure () -> Bool, _ message: String) throws { if !condition() { throw CaptureTestError(message: message) } }
func video(_ index: Int, origin: Double = 100) throws -> CMSampleBuffer {
    let color = UInt8(index * 4 % 255)
    var data = Data(repeating: color, count: 320 * 180 * 4)
    data.withUnsafeMutableBytes { raw in for index in stride(from: 3, to: raw.count, by: 4) { raw[index] = 255 } }
    return try CaptureSamples.video(data: data, width: 320, height: 180, rowBytes: 1280, time: CMTime(seconds: origin + Double(index) / 25, preferredTimescale: 1_000_000_000), duration: CMTime(value: 1, timescale: 25))
}
func audio(_ index: Int, origin: Double = 100) throws -> CMSampleBuffer {
    let frames = 1920
    var samples = [Int16](repeating: 0, count: frames * 2)
    for i in 0..<frames { let value = Int16(sin(Double(index * frames + i) * 2 * .pi * 440 / 48_000) * 12_000); samples[i * 2] = value; samples[i * 2 + 1] = value }
    let data = samples.withUnsafeBytes { Data($0) }
    return try CaptureSamples.audio(data: data, frames: frames, time: CMTime(seconds: origin + Double(index) / 25, preferredTimescale: 1_000_000_000))
}
func multichannelAudio(_ index: Int, channels: Int = 4) throws -> CMSampleBuffer {
    let frames = 1920, frameBytes = channels * 2
    let samples = (0..<(frames * channels)).map { offset in Int16(sin(Double(index * frames + offset / channels) * 2 * .pi * Double(220 * (offset % channels + 1)) / 48_000) * 12_000) }
    let data = samples.withUnsafeBytes { Data($0) }
    var block: CMBlockBuffer?
    try require(CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: data.count, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: data.count, flags: 0, blockBufferOut: &block) == noErr && block != nil, "Cannot create multichannel block")
    _ = data.withUnsafeBytes { CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block!, offsetIntoDestination: 0, dataLength: data.count) }
    var asbd = AudioStreamBasicDescription(mSampleRate: 48_000, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, mBytesPerPacket: UInt32(frameBytes), mFramesPerPacket: 1, mBytesPerFrame: UInt32(frameBytes), mChannelsPerFrame: UInt32(channels), mBitsPerChannel: 16, mReserved: 0)
    var description: CMAudioFormatDescription?
    var layout = AudioChannelLayout(mChannelLayoutTag: kAudioChannelLayoutTag_Quadraphonic, mChannelBitmap: [], mNumberChannelDescriptions: 0, mChannelDescriptions: AudioChannelDescription())
    try require(CMAudioFormatDescriptionCreate(allocator: nil, asbd: &asbd, layoutSize: MemoryLayout<AudioChannelLayout>.size, layout: &layout, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &description) == noErr, "Cannot describe multichannel PCM")
    var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 48_000), presentationTimeStamp: CMTime(seconds: 100 + Double(index) / 25, preferredTimescale: 1_000_000_000), decodeTimeStamp: .invalid)
    var sample: CMSampleBuffer?, sampleBytes = frameBytes
    try require(CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: description, sampleCount: frames, sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleSizeEntryCount: 1, sampleSizeArray: &sampleBytes, sampleBufferOut: &sample) == noErr && sample != nil, "Cannot create multichannel sample")
    return sample!
}

@main struct CaptureRecordingTests {
    static func main() async {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        var passed = 0, failed = 0
        func test(_ name: String, _ body: () async throws -> Void) async {
            do { try await body(); passed += 1; print("PASS " + name) }
            catch { failed += 1; print("FAIL \(name): \(error)") }
        }
        await test("real MOV includes 50 video frames and audible synchronized stereo audio") {
            let recorder = CaptureMovieRecorder(), url = directory.appendingPathComponent("capture.mov")
            try recorder.start(to: url, onStatus: { _ in }, onError: { _ in })
            for i in 0..<50 { recorder.appendVideo(try video(i)); recorder.appendAudio(try audio(i)) }
            let result = try await recorder.finish()
            try require(result == url && recorder.status.phase == .completed, "File was not finalized")
            try require(recorder.status.videoFrames == 50 && recorder.status.audioFrames == 96_000, "Recorder lost samples")
            let asset = AVURLAsset(url: url)
            let duration = try await asset.load(.duration).seconds
            let videos = try await asset.loadTracks(withMediaType: .video), sounds = try await asset.loadTracks(withMediaType: .audio)
            try require(videos.count == 1 && sounds.count == 1 && abs(duration - 2) < 0.05, "Invalid tracks or normalized duration: \(duration)")
            let audioRange = try await sounds[0].load(.timeRange)
            let videoRange = try await videos[0].load(.timeRange)
            try require(abs(audioRange.start.seconds - videoRange.start.seconds) < 0.001 && abs(audioRange.duration.seconds - videoRange.duration.seconds) < 0.05, "A/V timestamps differ")
            let reader = try AVAssetReader(asset: asset)
            let output = AVAssetReaderTrackOutput(track: sounds[0], outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsNonInterleaved: false])
            reader.add(output); try require(reader.startReading(), "Cannot decode recorded audio")
            var energy: Double = 0, count = 0
            while let sample = output.copyNextSampleBuffer() {
                guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }
                let length = CMBlockBufferGetDataLength(block); var bytes = Data(count: length)
                let result = bytes.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: $0.baseAddress!) }
                try require(result == noErr, "Cannot read audio bytes")
                bytes.withUnsafeBytes { raw in for value in raw.bindMemory(to: Int16.self) { energy += Double(value) * Double(value); count += 1 } }
            }
            try require(reader.status == .completed && count > 0 && sqrt(energy / Double(count)) > 1000, "Audio track is silent or undecodable")
            let videoReader = try AVAssetReader(asset: asset)
            let videoOutput = AVAssetReaderTrackOutput(track: videos[0], outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
            videoReader.add(videoOutput); try require(videoReader.startReading(), "Cannot decode recorded video")
            var decoded = 0
            while let sample = videoOutput.copyNextSampleBuffer() { try require(CMSampleBufferGetImageBuffer(sample) != nil, "No video image"); decoded += 1 }
            try require(decoded == 50 && videoReader.status == .completed, "Video lost frames")
        }
        await test("existing recording file is preserved") {
            let url = directory.appendingPathComponent("existing.mov"), data = Data("KEEP".utf8)
            try data.write(to: url)
            let recorder = CaptureMovieRecorder()
            do { try recorder.start(to: url, onStatus: { _ in }, onError: { _ in }); throw CaptureTestError(message: "Accepted overwrite") } catch is ATEMError {}
            let saved = try Data(contentsOf: url); try require(saved == data, "Existing file changed")
        }
        await test("recording cannot succeed without audio") {
            let recorder = CaptureMovieRecorder()
            try recorder.start(to: directory.appendingPathComponent("no-audio.mov"), onStatus: { _ in }, onError: { _ in })
            recorder.appendVideo(try video(0))
            do { _ = try await recorder.finish(); throw CaptureTestError(message: "Saved without audio") } catch is ATEMError {}
            try require(recorder.status.phase == .failed, "Missing audio did not fail explicitly")
        }
        for codec in CaptureVideoCodec.allCases {
            await test("\(codec.rawValue) video-only MOV preserves all source frames without waiting for audio") {
                let recorder = CaptureMovieRecorder(), url = directory.appendingPathComponent("video-only-\(codec.id).mov")
                try recorder.start(to: url, options: .init(videoCodec: codec), recordsAudio: false, onStatus: { _ in }, onError: { _ in })
                for i in 0..<25 { recorder.appendVideo(try video(i, origin: 237.4)) }
                _ = try await recorder.finish()
                let asset = AVURLAsset(url: url)
                let videos = try await asset.loadTracks(withMediaType: .video), sounds = try await asset.loadTracks(withMediaType: .audio)
                let duration = try await asset.load(.duration).seconds
                try require(videos.count == 1 && sounds.isEmpty && abs(duration - 1) < 0.005, "Video-only tracks or timestamps incorrect")
                let reader = try AVAssetReader(asset: asset)
                let output = AVAssetReaderTrackOutput(track: videos[0], outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
                reader.add(output); try require(reader.startReading(), "Cannot decode video-only MOV")
                var decoded = 0
                while let sample = output.copyNextSampleBuffer() { try require(CMSampleBufferGetImageBuffer(sample) != nil, "Missing decoded image"); decoded += 1 }
                try require(reader.status == .completed && decoded == 25, "Video-only writer lost frames")
                let status = recorder.status
                try require(status.phase == .completed && !status.recordsAudio && status.videoFrames == 25 && status.audioFrames == 0 && status.audioChannels == 0 && status.audioSampleRate == 0 && status.queuedBytes == 0, "Video-only status claimed audio or lost samples")
            }
        }
        await test("explicit no-audio channel mode ignores incoming sound without adding a track") {
            let recorder = CaptureMovieRecorder(), url = directory.appendingPathComponent("explicit-video-only.mov")
            try recorder.start(to: url, options: .init(audioChannels: .none), onStatus: { _ in }, onError: { _ in })
            for i in 0..<5 { recorder.appendAudio(try audio(i)); recorder.appendVideo(try video(i)) }
            _ = try await recorder.finish()
            let sounds = try await AVURLAsset(url: url).loadTracks(withMediaType: .audio)
            try require(sounds.isEmpty && !recorder.status.recordsAudio && recorder.status.audioFrames == 0 && recorder.status.queuedSamples == 0, "Explicit video-only captured or retained audio")
            let restored = try JSONDecoder().decode(CaptureRecordingOptions.self, from: JSONEncoder().encode(CaptureRecordingOptions(audioChannels: .none)))
            try require(restored.audioChannels == .none && restored.normalized.audioChannels == .none, "Video-only option was not persisted")
            let legacy = try JSONDecoder().decode(CaptureRecordingOptions.self, from: Data("{}".utf8))
            try require(legacy.audioChannels == .source, "Legacy project silently disabled chosen audio")
        }
        await test("video-only watchdog ignores absent audio while live video keeps arriving") {
            let recorder = CaptureMovieRecorder(), url = directory.appendingPathComponent("video-only-watchdog.mov")
            try recorder.start(to: url, options: .init(signalTimeoutSeconds: 1), recordsAudio: false, onStatus: { _ in }, onError: { _ in })
            for i in 0..<30 { recorder.appendVideo(try video(i)); try await Task.sleep(nanoseconds: 50_000_000) }
            try require(recorder.status.phase == .recording && recorder.status.message.isEmpty, "Missing unconfigured audio stopped live video")
            _ = try await recorder.finish()
            try require(recorder.status.videoFrames == 30 && recorder.status.phase == .completed, "Watchdog lost valid video prefix")
        }
        await test("video-only startup still rejects missing video without claiming a saved take") {
            let recorder = CaptureMovieRecorder(), url = directory.appendingPathComponent("video-only-no-samples.mov")
            try recorder.start(to: url, options: .init(signalTimeoutSeconds: 1), recordsAudio: false, onStatus: { _ in }, onError: { _ in })
            recorder.appendAudio(try audio(0))
            try await Task.sleep(nanoseconds: 1_350_000_000)
            try require(recorder.status.phase == .failed && recorder.status.message.contains("video signal") && recorder.status.audioFrames == 0, "Video-only wait did not fail without video")
        }
        await test("backward timestamps stop the recording") {
            let recorder = CaptureMovieRecorder()
            try recorder.start(to: directory.appendingPathComponent("backwards.mov"), onStatus: { _ in }, onError: { _ in })
            recorder.appendVideo(try video(2)); recorder.appendAudio(try audio(2)); recorder.appendVideo(try video(1))
            do { _ = try await recorder.finish(); throw CaptureTestError(message: "Accepted backward timestamp") } catch is ATEMError {}
            try require(recorder.status.phase == .failed && recorder.status.message.contains("timestamps"), "Unexpected failure")
        }
        await test("concurrent finish calls finalize one file") {
            let recorder = CaptureMovieRecorder(), url = directory.appendingPathComponent("double-stop.mov")
            try recorder.start(to: url, onStatus: { _ in }, onError: { _ in })
            for i in 0..<5 { recorder.appendAudio(try audio(i)); recorder.appendVideo(try video(i)) }
            async let first = recorder.finish(); async let second = recorder.finish()
            let values = try await [first, second]
            try require(values == [url, url] && recorder.status.phase == .completed, "Finish is not idempotent")
        }
        await test("MOV preserves an audio delay on the shared capture clock") {
            let recorder = CaptureMovieRecorder(), url = directory.appendingPathComponent("offset.mov")
            try recorder.start(to: url, onStatus: { _ in }, onError: { _ in })
            for i in 0..<10 { recorder.appendVideo(try video(i)); recorder.appendAudio(try audio(i, origin: 100.12)) }
            _ = try await recorder.finish()
            let asset = AVURLAsset(url: url)
            let videos = try await asset.loadTracks(withMediaType: .video), sounds = try await asset.loadTracks(withMediaType: .audio)
            let videoRange = try await videos[0].load(.timeRange), audioRange = try await sounds[0].load(.timeRange)
            let reader = try AVAssetReader(asset: asset)
            let output = AVAssetReaderTrackOutput(track: sounds[0], outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false])
            reader.add(output); try require(reader.startReading(), "Cannot read offset audio")
            var onset: Double?
            while let sample = output.copyNextSampleBuffer(), onset == nil {
                guard let block = CMSampleBufferGetDataBuffer(sample), let format = CMSampleBufferGetFormatDescription(sample), let audio = CMAudioFormatDescriptionGetStreamBasicDescription(format) else { continue }
                let length = CMBlockBufferGetDataLength(block); var data = Data(count: length)
                let copied = data.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: $0.baseAddress!) }
                try require(copied == noErr, "Cannot decode offset audio bytes")
                let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                data.withUnsafeBytes { bytes in
                    for (index, value) in bytes.bindMemory(to: Int16.self).enumerated() where abs(Int(value)) > 1000 {
                        onset = time + Double(index / Int(audio.pointee.mChannelsPerFrame)) / audio.pointee.mSampleRate
                        break
                    }
                }
            }
            // AVAssetWriter represents the leading gap as PCM silence. Measure
            // the first audible sample, rather than the track's padded start.
            try require(onset != nil && abs((onset ?? -1) - videoRange.start.seconds - 0.12) < 0.001, "Recorder changed audible A/V offset: onset=\(String(describing: onset)), audioRange=\(audioRange)")
        }
        await test("missing initial audio times out without claiming a completed file") {
            let recorder = CaptureMovieRecorder()
            try recorder.start(to: directory.appendingPathComponent("timeout.mov"), onStatus: { _ in }, onError: { _ in })
            recorder.appendVideo(try video(0))
            try await Task.sleep(nanoseconds: 3_200_000_000)
            try require(recorder.status.phase == .failed && recorder.status.message.contains("3 seconds"), "Missing input remained armed indefinitely")
        }
        for codec in CaptureVideoCodec.allCases {
            await test("\(codec.rawValue) MOV uses selected mono PCM layout and reports encoding details") {
                let recorder = CaptureMovieRecorder(), url = directory.appendingPathComponent("codec-\(codec.id).mov")
                let options = CaptureRecordingOptions(videoCodec: codec, videoQuality: .high, audioChannels: .mono)
                try recorder.start(to: url, options: options, onStatus: { _ in }, onError: { _ in })
                for i in 0..<10 { recorder.appendVideo(try video(i)); recorder.appendAudio(try audio(i)) }
                _ = try await recorder.finish()
                let asset = AVURLAsset(url: url)
                let videos = try await asset.loadTracks(withMediaType: .video), sounds = try await asset.loadTracks(withMediaType: .audio)
                let descriptions = try await sounds[0].load(.formatDescriptions)
                let channels = descriptions.first.flatMap { CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee.mChannelsPerFrame }
                let videoDescriptions = try await videos[0].load(.formatDescriptions)
                let expected: FourCharCode = codec == .h264 ? kCMVideoCodecType_H264 : codec == .hevc ? kCMVideoCodecType_HEVC : kCMVideoCodecType_AppleProRes422
                try require(channels == 1 && videoDescriptions.first.map { CMFormatDescriptionGetMediaSubType($0) } == expected, "Wrong codec/audio layout")
                let videoReader = try AVAssetReader(asset: asset)
                let videoOutput = AVAssetReaderTrackOutput(track: videos[0], outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
                videoReader.add(videoOutput); try require(videoReader.startReading(), "Cannot decode selected video codec")
                var decodedFrames = 0
                while let sample = videoOutput.copyNextSampleBuffer() { try require(CMSampleBufferGetImageBuffer(sample) != nil, "Codec did not decode a video image"); decodedFrames += 1 }
                try require(videoReader.status == .completed && decodedFrames == 10, "Selected codec did not decode every recorded video frame")
                let soundReader = try AVAssetReader(asset: asset)
                let soundOutput = AVAssetReaderTrackOutput(track: sounds[0], outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsNonInterleaved: false])
                soundReader.add(soundOutput); try require(soundReader.startReading(), "Cannot decode selected mono audio layout")
                var pcmSamples = 0, energy: Double = 0
                while let sample = soundOutput.copyNextSampleBuffer(), let block = CMSampleBufferGetDataBuffer(sample) {
                    let length = CMBlockBufferGetDataLength(block); var bytes = Data(count: length)
                    _ = bytes.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: $0.baseAddress!) }
                    bytes.withUnsafeBytes { for value in $0.bindMemory(to: Int16.self) { pcmSamples += 1; energy += Double(value) * Double(value) } }
                }
                try require(soundReader.status == .completed && pcmSamples == 19_200 && sqrt(energy / Double(pcmSamples)) > 1000, "Mono audio was silent or lost samples")
                let status = recorder.status
                try require(status.videoWidth == 320 && status.videoHeight == 180 && status.audioChannels == 1 && status.audioSampleRate == 48_000 && status.codec == codec && status.bytesWritten > 0 && status.freeDiskBytes != nil, "Missing recording diagnostics")
                try require(status.queuedSamples == 0 && status.queuedBytes == 0 && status.videoFrames == 10 && status.audioFrames == 19_200, "Diagnostics lost accepted samples")
            }
        }
        await test("disk preflight rejects destination before creating a writer") {
            let recorder = CaptureMovieRecorder(diskSpaceProvider: { _ in 512 * 1024 * 1024 })
            let url = directory.appendingPathComponent("too-small.mov")
            do { try recorder.start(to: url, options: .init(minimumFreeDiskMB: 1024), onStatus: { _ in }, onError: { _ in }); throw CaptureTestError(message: "Accepted low disk") } catch is ATEMError {}
            try require(!FileManager.default.fileExists(atPath: url.path) && !recorder.status.isActive, "Rejected disk destination was changed")
        }
        await test("disk preflight rejects a missing folder and respects disabled safety threshold") {
            let recorder = CaptureMovieRecorder(diskSpaceProvider: { _ in nil })
            do { try recorder.start(to: directory.appendingPathComponent("missing/file.mov"), options: .init(minimumFreeDiskMB: 0), onStatus: { _ in }, onError: { _ in }); throw CaptureTestError(message: "Accepted missing folder") } catch is ATEMError {}
            let url = directory.appendingPathComponent("disabled-disk-check.mov")
            try recorder.start(to: url, options: .init(minimumFreeDiskMB: 0), onStatus: { _ in }, onError: { _ in })
            for i in 0..<3 { recorder.appendAudio(try audio(i)); recorder.appendVideo(try video(i)) }
            _ = try await recorder.finish(); try require(recorder.status.phase == .completed, "Disabled disk threshold rejected unknown disk capacity")
        }
        await test("signal loss finalizes the healthy prefix and preserves an explicit stop reason") {
            let recorder = CaptureMovieRecorder(), url = directory.appendingPathComponent("signal-loss.mov")
            try recorder.start(to: url, onStatus: { _ in }, onError: { _ in })
            for i in 0..<10 { recorder.appendAudio(try audio(i)); recorder.appendVideo(try video(i)) }
            recorder.finishAfterSignalLoss("Synthetic capture input disconnected")
            let result = try await recorder.finish()
            try require(result == url && recorder.status.phase == .completed && recorder.status.message.contains("disconnected"), "Lost the recorded prefix or stop reason")
            try require(recorder.status.videoFrames == 10 && recorder.status.audioFrames == 19_200, "Signal loss discarded accepted buffers")
        }
        await test("automatic duration stop saves accepted samples without blocking capture") {
            let recorder = CaptureMovieRecorder(), url = directory.appendingPathComponent("auto-stop.mov")
            try recorder.start(to: url, options: .init(maximumDurationSeconds: 0.5), onStatus: { _ in }, onError: { _ in })
            for i in 0..<20 { recorder.appendVideo(try video(i)); recorder.appendAudio(try audio(i)) }
            try await Task.sleep(nanoseconds: 600_000_000)
            let result = try await recorder.finish()
            try require(result == url && recorder.status.phase == .completed && recorder.status.message.contains("duration") && !recorder.acceptsSamples, "Automatic stop did not finalize")
            try require(recorder.status.videoFrames == 20 && recorder.status.audioFrames == 38_400, "Automatic stop discarded previously accepted samples")
        }
        await test("a missing signal after recording begins saves the take instead of cancelling it") {
            let recorder = CaptureMovieRecorder(), url = directory.appendingPathComponent("watchdog-prefix.mov")
            try recorder.start(to: url, options: .init(signalTimeoutSeconds: 1), onStatus: { _ in }, onError: { _ in })
            for i in 0..<5 { recorder.appendVideo(try video(i)); recorder.appendAudio(try audio(i)) }
            try await Task.sleep(nanoseconds: 1_600_000_000)
            _ = try await recorder.finish()
            try require(recorder.status.phase == .completed && recorder.status.message.contains("stopped arriving") && recorder.status.videoFrames == 5, "Watchdog discarded the healthy take")
        }
        await test("recording options clamp nonfinite and unsafe values") {
            let options = CaptureRecordingOptions(minimumFreeDiskMB: -50, signalTimeoutSeconds: .nan, maximumDurationSeconds: .infinity)
            try require(options.minimumFreeDiskMB == 0 && options.signalTimeoutSeconds == 3 && options.maximumDurationSeconds == 0, "Unsafe options were retained")
            var decoded = CaptureRecordingOptions(); decoded.signalTimeoutSeconds = 0; decoded.maximumDurationSeconds = -1
            try require(decoded.normalized.signalTimeoutSeconds == 1 && decoded.normalized.maximumDurationSeconds == 0, "Normalization accepted malformed project values")
        }
        await test("ongoing disk watchdog finalizes the prefix at the configured safety threshold") {
            var checks = 0
            let recorder = CaptureMovieRecorder(diskSpaceProvider: { _ in checks += 1; return checks == 1 ? 2 * 1024 * 1024 * 1024 : 0 })
            let url = directory.appendingPathComponent("disk-watchdog.mov")
            try recorder.start(to: url, options: .init(minimumFreeDiskMB: 1024, signalTimeoutSeconds: 30), onStatus: { _ in }, onError: { _ in })
            for i in 0..<5 { recorder.appendVideo(try video(i)); recorder.appendAudio(try audio(i)) }
            try await Task.sleep(nanoseconds: 2_400_000_000)
            _ = try await recorder.finish()
            try require(recorder.status.phase == .completed && recorder.status.message.contains("disk space") && recorder.status.freeDiskBytes == 0 && recorder.status.videoFrames == 5, "Low disk discarded the take or was ignored")
        }
        for channelPolicy in [CaptureAudioChannels.source, .stereo] {
            await test("four-channel capture records \(channelPolicy.rawValue) with audible PCM and preserved timing") {
                let recorder = CaptureMovieRecorder(), url = directory.appendingPathComponent("channels-\(channelPolicy.rawValue).mov")
                try recorder.start(to: url, options: .init(audioChannels: channelPolicy), onStatus: { _ in }, onError: { _ in })
                for i in 0..<10 { recorder.appendAudio(try multichannelAudio(i)); recorder.appendVideo(try video(i)) }
                _ = try await recorder.finish()
                let asset = AVURLAsset(url: url), tracks = try await asset.loadTracks(withMediaType: .audio)
                let expected = channelPolicy == .source ? 4 : 2
                let descriptions = try await tracks[0].load(.formatDescriptions)
                let recordedChannels = descriptions.first.flatMap { CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee.mChannelsPerFrame }
                try require(Int(recordedChannels ?? 0) == expected, "Audio layout differs from selection")
                let reader = try AVAssetReader(asset: asset)
                let output = AVAssetReaderTrackOutput(track: tracks[0], outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsNonInterleaved: false])
                reader.add(output); try require(reader.startReading(), "Cannot decode multichannel take")
                var samples = 0, energy: Double = 0
                while let sample = output.copyNextSampleBuffer(), let block = CMSampleBufferGetDataBuffer(sample) {
                    let length = CMBlockBufferGetDataLength(block); var bytes = Data(count: length)
                    _ = bytes.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: $0.baseAddress!) }
                    bytes.withUnsafeBytes { for value in $0.bindMemory(to: Int16.self) { samples += 1; energy += Double(value) * Double(value) } }
                }
                try require(reader.status == .completed && samples == 19_200 * expected && sqrt(energy / Double(samples)) > 1000 && abs(recorder.status.elapsedSeconds - 0.4) < 0.01, "Silent, missing or mistimed multichannel PCM")
            }
        }
        print("Capture recording: \(passed) passed, \(failed) failed")
        if failed > 0 { exit(1) }
    }
}
