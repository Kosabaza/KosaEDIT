import Foundation
import AVFoundation
import KosaCore

public enum CaptureRecordingPhase: String, Sendable { case idle, waitingForSamples, recording, finishing, completed, failed }
public struct CaptureRecordingStatus: Equatable, Sendable {
    public var phase: CaptureRecordingPhase = .idle
    public var url: URL? = nil
    public var elapsedSeconds: Double = 0
    public var videoFrames: Int = 0
    public var audioFrames: Int = 0
    public var bytesWritten: Int64 = 0
    public var freeDiskBytes: Int64? = nil
    public var queuedSamples: Int = 0
    public var queuedBytes: Int = 0
    public var videoWidth: Int = 0
    public var videoHeight: Int = 0
    public var audioChannels: Int = 0
    public var audioSampleRate: Double = 0
    /// The audio layout is fixed when recording starts; selected audio is never
    /// silently discarded if samples are missing or stop arriving.
    public var recordsAudio: Bool = true
    public var codec: CaptureVideoCodec = .h264
    public var message: String = ""
    public init() {}
    public var isActive: Bool { [.waitingForSamples, .recording, .finishing].contains(phase) }
}

/// Original samples feed the writer independently of the throttled UI preview.
/// Buffering is bounded. Overload produces an explicit error, never a silent cut.
public final class CaptureMovieRecorder: @unchecked Sendable {
    private let queue = DispatchQueue(label: "pl.kosa.capture.writer", qos: .userInitiated)
    private let lock = NSLock()
    private var state = CaptureRecordingStatus()
    private var accepting = false
    private var bufferedCount = 0
    private var bufferedBytes = 0
    private var sessionID = UUID()
    private var finalizationStarted = false
    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var videoSamples: [CMSampleBuffer] = []
    private var audioSamples: [CMSampleBuffer] = []
    private var videoDescription: CMFormatDescription?
    private var audioDescription: CMFormatDescription?
    private var lastVideoTime = CMTime.invalid
    private var lastAudioTime = CMTime.invalid
    private var firstTime = CMTime.invalid
    private var endTime = CMTime.invalid
    private var timer: DispatchSourceTimer?
    private var lastVideoReceipt = Date()
    private var lastAudioReceipt = Date()
    private var startedAt = Date()
    private var lastStatus = Date.distantPast
    private var fastDrainTimer = false
    private var statusCallback: ((CaptureRecordingStatus) -> Void)?
    private var errorCallback: ((String) -> Void)?
    private var finishCallbacks: [(Result<URL, Error>) -> Void] = []
    private var options = CaptureRecordingOptions()
    private var lastDiskCheck = Date.distantPast
    private var diskSpaceProvider: ((URL) -> Int64?)? = nil
    public init() {}
    init(diskSpaceProvider: @escaping (URL) -> Int64?) { self.diskSpaceProvider = diskSpaceProvider }
    deinit { timer?.cancel(); if writer?.status == .writing { writer?.cancelWriting() } }
    public var status: CaptureRecordingStatus { lock.lock(); defer { lock.unlock() }; return state }
    /// Avoid constructing full-resolution recording buffers during finalization.
    public var acceptsSamples: Bool { lock.lock(); defer { lock.unlock() }; return accepting }
    public func start(to url: URL, options: CaptureRecordingOptions = .init(), recordsAudio: Bool = true, onStatus: @escaping (CaptureRecordingStatus) -> Void, onError: @escaping (String) -> Void) throws {
        try queue.sync {
            guard !status.isActive else { throw ATEMError("A capture recording is already active.") }
            guard url.isFileURL, url.pathExtension.lowercased() == "mov" else { throw ATEMError("Choose a local .mov recording file.") }
            guard !FileManager.default.fileExists(atPath: url.path) else { throw ATEMError("Recording destination already exists. Choose a new file.") }
            let configuration = options.normalized
            let freeDisk = try preflight(url: url, options: configuration)
            let newWriter = try AVAssetWriter(outputURL: url, fileType: .mov)
            newWriter.shouldOptimizeForNetworkUse = false
            finalizationStarted = false; writer = newWriter; videoInput = nil; audioInput = nil
            videoSamples = []; audioSamples = []; videoDescription = nil; audioDescription = nil
            lastVideoTime = .invalid; lastAudioTime = .invalid; firstTime = .invalid; endTime = .invalid
            finishCallbacks = []; statusCallback = onStatus; errorCallback = onError; startedAt = Date(); lastStatus = .distantPast
            self.options = configuration; lastDiskCheck = Date()
            lock.lock(); sessionID = UUID(); state = .init(); state.url = url; state.codec = configuration.videoCodec; state.recordsAudio = recordsAudio && configuration.audioChannels != .none; state.freeDiskBytes = freeDisk; state.phase = .waitingForSamples; accepting = true; bufferedCount = 0; bufferedBytes = 0; lock.unlock()
            let timer = DispatchSource.makeTimerSource(queue: queue)
            fastDrainTimer = false
            timer.schedule(deadline: .now(), repeating: .milliseconds(250), leeway: .milliseconds(10))
            timer.setEventHandler { [weak self] in
                guard let self else { return }
                if self.status.phase == .waitingForSamples && Date().timeIntervalSince(self.startedAt) > self.options.signalTimeoutSeconds { self.fail("Recording stopped: no complete \(self.status.recordsAudio ? "video/audio" : "video") signal within \(self.options.signalTimeoutSeconds.formatted()) seconds."); return }
                if self.status.phase == .recording && (Date().timeIntervalSince(self.lastVideoReceipt) > self.options.signalTimeoutSeconds || (self.status.recordsAudio && Date().timeIntervalSince(self.lastAudioReceipt) > self.options.signalTimeoutSeconds)) {
                    // Finalize the healthy prefix when a signal disappears;
                    // cancelling the writer would discard the entire take.
                    self.beginFinishing(message: self.status.recordsAudio ? "Recording stopped: video or audio samples stopped arriving." : "Recording stopped: video samples stopped arriving.")
                }
                if self.status.phase == .recording, self.options.maximumDurationSeconds > 0,
                   self.status.elapsedSeconds >= self.options.maximumDurationSeconds {
                    self.beginFinishing(message: "Automatic recording duration reached.")
                }
                self.checkDiskSpace()
                self.drain(); self.updateDrainCadence(); self.notify()
            }
            self.timer = timer; timer.resume(); notify(force: true)
        }
    }
    public func appendVideo(_ sample: CMSampleBuffer) { append(sample, video: true) }
    public func appendAudio(_ sample: CMSampleBuffer) { append(sample, video: false) }
    private func size(_ sample: CMSampleBuffer) -> Int {
        if let pixel = CMSampleBufferGetImageBuffer(sample) { return CVPixelBufferGetDataSize(pixel) }
        return CMSampleBufferGetTotalSampleSize(sample)
    }
    private func append(_ sample: CMSampleBuffer, video: Bool) {
        let bytes = size(sample)
        lock.lock()
        guard accepting, video || state.recordsAudio else { lock.unlock(); return }
        guard bufferedCount < 128, bufferedBytes + bytes < 256 * 1024 * 1024 else {
            accepting = false; lock.unlock()
            queue.async { self.fail("Recording stopped: storage or encoding cannot keep up with capture.") }; return
        }
        bufferedCount += 1; bufferedBytes += bytes; let token = sessionID
        // Enqueue while holding the admission lock so finish cannot overtake
        // an already accepted sample from a concurrent hardware callback.
        queue.async { [self] in
            guard token == sessionID else { return }
            guard status.phase == .waitingForSamples || status.phase == .recording else { release(sample); return }
            let time = CMSampleBufferGetPresentationTimeStamp(sample)
            guard time.isNumeric, CMSampleBufferDataIsReady(sample), let description = CMSampleBufferGetFormatDescription(sample) else { release(sample); fail("Recording stopped: invalid capture sample."); return }
            let previous = video ? lastVideoTime : lastAudioTime
            guard !previous.isValid || time > previous else { release(sample); fail("Recording stopped: capture timestamps went backwards or repeated."); return }
            if video {
                if let videoDescription, !CMFormatDescriptionEqual(videoDescription, otherFormatDescription: description) { release(sample); fail("Recording stopped: video format changed. Start a new recording."); return }
                lastVideoReceipt = Date(); videoDescription = description; lastVideoTime = time; videoSamples.append(sample)
            } else {
                if let audioDescription, !CMFormatDescriptionEqual(audioDescription, otherFormatDescription: description) { release(sample); fail("Recording stopped: audio format changed. Start a new recording."); return }
                lastAudioReceipt = Date(); audioDescription = description; lastAudioTime = time; audioSamples.append(sample)
            }
            if status.phase == .waitingForSamples, videoDescription != nil, !status.recordsAudio || audioDescription != nil { configure() }
            drain(); updateDrainCadence()
        }
        lock.unlock()
    }
    private func configure() {
        guard let writer, let videoDescription, let v = videoSamples.first else { return }
        let includesAudio = status.recordsAudio
        let audio = audioDescription.flatMap { CMAudioFormatDescriptionGetStreamBasicDescription($0) }
        if includesAudio, audio == nil || audioSamples.first == nil { return }
        let dimensions = CMVideoFormatDescriptionGetDimensions(videoDescription)
        let sourceChannels = audio.map { Int($0.pointee.mChannelsPerFrame) } ?? 0
        let sampleRate = audio?.pointee.mSampleRate ?? 0
        guard dimensions.width > 0, dimensions.height > 0,
              !includesAudio || (sampleRate.isFinite && sampleRate > 0 && (1...32).contains(sourceChannels)) else { fail("Recording format has invalid video dimensions or audio channels."); return }
        let channels = includesAudio ? options.audioChannels.count(sourceChannels: sourceChannels) : 0
        let codec: AVVideoCodecType = options.videoCodec == .h264 ? .h264 : options.videoCodec == .hevc ? .hevc : .proRes422
        var videoSettings: [String: Any] = [AVVideoCodecKey: codec, AVVideoWidthKey: Int(dimensions.width), AVVideoHeightKey: Int(dimensions.height)]
        if options.videoCodec != .proRes422 {
            let duration = CMSampleBufferGetDuration(v).seconds
            let fps = duration.isFinite && duration > 0 ? min(120, max(1, 1 / duration)) : 25
            let bitRate = min(100_000_000, max(500_000, Double(dimensions.width) * Double(dimensions.height) * fps * (options.videoQuality == .high ? 0.25 : 0.12)))
            videoSettings[AVVideoCompressionPropertiesKey] = [AVVideoAverageBitRateKey: Int(bitRate), AVVideoExpectedSourceFrameRateKey: fps, AVVideoMaxKeyFrameIntervalDurationKey: 2]
        }
        var audioSettings: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: channels, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false]
        if channels > 2, let audioDescription {
            var layoutSize = 0
            if let layout = CMAudioFormatDescriptionGetChannelLayout(audioDescription, sizeOut: &layoutSize), layoutSize > 0 {
                audioSettings[AVChannelLayoutKey] = Data(bytes: layout, count: layoutSize)
            } else {
                var layout = AudioChannelLayout(mChannelLayoutTag: kAudioChannelLayoutTag_DiscreteInOrder | UInt32(channels), mChannelBitmap: [], mNumberChannelDescriptions: 0, mChannelDescriptions: AudioChannelDescription())
                audioSettings[AVChannelLayoutKey] = Data(bytes: &layout, count: MemoryLayout<AudioChannelLayout>.size)
            }
        }
        guard writer.canApply(outputSettings: videoSettings, forMediaType: .video), !includesAudio || writer.canApply(outputSettings: audioSettings, forMediaType: .audio) else { fail("The selected recording codec or audio channel layout is unsupported on this Mac."); return }
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings, sourceFormatHint: videoDescription)
        let sound = includesAudio ? AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings, sourceFormatHint: audioDescription) : nil
        video.expectsMediaDataInRealTime = true; sound?.expectsMediaDataInRealTime = true
        guard writer.canAdd(video), sound.map({ writer.canAdd($0) }) ?? true else { fail("Recording format is unsupported by AVAssetWriter."); return }
        writer.add(video); if let sound { writer.add(sound) }; videoInput = video; audioInput = sound
        guard writer.startWriting() else { fail(writer.error?.localizedDescription ?? "Cannot start recording writer."); return }
        firstTime = CMSampleBufferGetPresentationTimeStamp(v)
        if includesAudio, let a = audioSamples.first { firstTime = min(firstTime, CMSampleBufferGetPresentationTimeStamp(a)) }
        writer.startSession(atSourceTime: firstTime)
        lock.lock(); state.phase = .recording; state.videoWidth = Int(dimensions.width); state.videoHeight = Int(dimensions.height); state.audioChannels = channels; state.audioSampleRate = includesAudio ? sampleRate : 0; lock.unlock(); notify(force: true)
    }
    private func drain() {
        guard status.phase == .recording || status.phase == .finishing, let writer, writer.status == .writing else {
            if writer?.status == .failed { fail(writer?.error?.localizedDescription ?? "Recording writer failed.") }; return
        }
        drain(video: true); drain(video: false)
        if status.phase == .finishing, videoSamples.isEmpty, audioSamples.isEmpty { finishWriter() }
    }
    private func drain(video: Bool) {
        guard let input = video ? videoInput : audioInput else { return }
        while input.isReadyForMoreMediaData, !(video ? videoSamples : audioSamples).isEmpty {
            let sample = video ? videoSamples.removeFirst() : audioSamples.removeFirst()
            guard input.append(sample) else { release(sample); fail(writer?.error?.localizedDescription ?? "Cannot append capture sample."); return }
            var duration = CMSampleBufferGetDuration(sample)
            if !duration.isNumeric || duration <= .zero { duration = video ? CMTime(value: 1, timescale: 25) : .zero }
            let end = CMSampleBufferGetPresentationTimeStamp(sample) + duration
            if !endTime.isValid || end > endTime { endTime = end }
            lock.lock(); if video { state.videoFrames += 1 } else { state.audioFrames += CMSampleBufferGetNumSamples(sample) }; state.elapsedSeconds = max(0, (endTime - firstTime).seconds); lock.unlock()
            release(sample)
        }
    }
    private func release(_ sample: CMSampleBuffer) { lock.lock(); bufferedCount -= 1; bufferedBytes -= size(sample); lock.unlock() }
    private func updateDrainCadence() {
        let needsRetry = (!videoSamples.isEmpty || !audioSamples.isEmpty) && (status.phase == .recording || status.phase == .finishing)
        guard needsRetry != fastDrainTimer, let timer else { return }
        fastDrainTimer = needsRetry
        // Append drains immediately. Poll writer readiness at 100 Hz only while
        // backpressured; healthy capture otherwise needs four watchdog wakeups.
        timer.schedule(deadline: .now() + .milliseconds(needsRetry ? 10 : 250), repeating: .milliseconds(needsRetry ? 10 : 250), leeway: .milliseconds(needsRetry ? 1 : 10))
    }
    public func finish() async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in finish { continuation.resume(with: $0) } }
    }
    public func finish(_ completion: @escaping (Result<URL, Error>) -> Void) {
        lock.lock(); accepting = false
        queue.async { [self] in
            if status.phase == .completed, let url = status.url { completion(.success(url)); return }
            guard status.isActive else { completion(.failure(ATEMError(status.message.isEmpty ? "No recording is active." : status.message))); return }
            finishCallbacks.append(completion)
            beginFinishing()
        }
        lock.unlock()
    }
    private func beginFinishing(message: String = "") {
        guard status.phase != .finishing else { return }
        guard writer?.status == .writing else { fail(status.recordsAudio ? "Recording has no complete video and audio samples." : "Recording has no complete video samples."); return }
        lock.lock(); accepting = false; state.phase = .finishing; if !message.isEmpty { state.message = message }; lock.unlock(); startedAt = Date(); notify(force: true)
        let token = sessionID
        queue.asyncAfter(deadline: .now() + 10) { if token == self.sessionID && self.status.phase == .finishing { self.fail("Recording could not finish within 10 seconds.") } }
        drain(); updateDrainCadence()
    }
    private func finishWriter() {
        guard let writer, status.phase == .finishing, !finalizationStarted else { return }
        finalizationStarted = true; let token = sessionID
        timer?.cancel(); timer = nil
        videoInput?.markAsFinished(); audioInput?.markAsFinished()
        writer.finishWriting { [self] in queue.async {
            guard token == self.sessionID, self.status.phase == .finishing else { return }
            guard writer.status == .completed, let url = self.status.url else { self.fail(writer.error?.localizedDescription ?? "Recording finalization failed."); return }
            self.lock.lock(); self.state.phase = .completed; self.lock.unlock(); self.notify(force: true)
            let callbacks = self.finishCallbacks; self.finishCallbacks = []; callbacks.forEach { $0(.success(url)) }
        } }
    }
    public func abort(_ message: String) { lock.lock(); accepting = false; lock.unlock(); queue.async { self.fail(message) } }
    /// Preserve already accepted samples when capture stops or loses its signal.
    public func finishAfterSignalLoss(_ message: String) {
        lock.lock(); accepting = false
        queue.async { [self] in
            guard status.isActive else { return }
            if writer?.status == .writing { beginFinishing(message: message) } else { fail(message) }
        }
        lock.unlock()
    }
    private func fail(_ message: String) {
        guard status.isActive else { return }
        timer?.cancel(); timer = nil; writer?.cancelWriting()
        for sample in videoSamples + audioSamples { release(sample) }; videoSamples = []; audioSamples = []
        lock.lock(); accepting = false; state.phase = .failed; state.message = message; lock.unlock()
        notify(force: true); errorCallback?(message)
        let callbacks = finishCallbacks; finishCallbacks = []; callbacks.forEach { $0(.failure(ATEMError(message))) }
    }
    private func preflight(url: URL, options: CaptureRecordingOptions) throws -> Int64? {
        let directory = url.deletingLastPathComponent()
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue,
              FileManager.default.isWritableFile(atPath: directory.path) else { throw ATEMError("Recording folder is unavailable or not writable.") }
        let free = freeDiskBytes(at: directory)
        if options.minimumFreeDiskMB > 0 {
            guard let free else { throw ATEMError("Cannot verify free disk space for this recording folder.") }
            guard free > Int64(options.minimumFreeDiskMB) * 1024 * 1024 else { throw ATEMError("Not enough free disk space for the configured recording safety limit.") }
        }
        return free
    }
    private func freeDiskBytes(at url: URL) -> Int64? {
        if let diskSpaceProvider { return diskSpaceProvider(url) }
        if let value = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage { return value }
        return (try? FileManager.default.attributesOfFileSystem(forPath: url.path)[.systemFreeSize] as? NSNumber)?.int64Value
    }
    private func checkDiskSpace() {
        guard status.phase == .recording, Date().timeIntervalSince(lastDiskCheck) >= 2, let url = status.url else { return }
        lastDiskCheck = Date()
        let free = freeDiskBytes(at: url.deletingLastPathComponent())
        lock.lock(); state.freeDiskBytes = free; lock.unlock()
        if options.minimumFreeDiskMB > 0, let free, free <= Int64(options.minimumFreeDiskMB) * 1024 * 1024 { beginFinishing(message: "Recording stopped at the free disk space safety limit.") }
    }
    private func notify(force: Bool = false) {
        guard force || Date().timeIntervalSince(lastStatus) >= 0.25 else { return }
        lastStatus = Date()
        let bytes = status.url.flatMap { (try? FileManager.default.attributesOfItem(atPath: $0.path)[.size] as? NSNumber)?.int64Value } ?? 0
        lock.lock(); state.bytesWritten = bytes; state.queuedSamples = bufferedCount; state.queuedBytes = bufferedBytes; let value = state; lock.unlock()
        statusCallback?(value)
    }
}
