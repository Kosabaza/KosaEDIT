import Foundation
import AVFoundation
import CoreImage
import CoreGraphics
import KosaCore

public struct CaptureAudioDevice: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public init(id: String, name: String) { self.id = id; self.name = name }
}

public enum CaptureBackend: String, Codable, CaseIterable, Sendable { case deckLink = "DeckLink", avFoundation = "AVFoundation" }
public struct CaptureSourceDevice: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var backend: CaptureBackend
    public var supportsFormatDetection: Bool
    public init(id: String, name: String, backend: CaptureBackend, supportsFormatDetection: Bool = false) {
        self.id = id; self.name = name; self.backend = backend; self.supportsFormatDetection = supportsFormatDetection
    }
}

/// One preview source at a time. AVFoundation covers devices macOS exposes as
/// cameras (including UVC USB capture), while DeckLink uses the Blackmagic SDK.
public final class UnifiedCaptureController: @unchecked Sendable {
    private let deckLink = DeckLinkCapture()
    private let camera = AVFoundationCapture()
    private let recorder = CaptureMovieRecorder()
    private var hasAudio = false
    private let controlQueue = DispatchQueue(label: "pl.kosa.capture.unified", qos: .userInitiated)
    private let lock = NSLock()
    private var generation: UInt64 = 0
    public init() {}
    public var isRunning: Bool { deckLink.isRunning || camera.isRunning }
    public func devices() -> [CaptureSourceDevice] {
        let native = AVFoundationCapture.devices()
        let blackmagic = (try? deckLink.devices()) ?? []
        return blackmagic.map { .init(id: "decklink:\($0.id)", name: $0.name, backend: .deckLink, supportsFormatDetection: $0.supportsFormatDetection) } + native
    }
    public func audioDevices() -> [CaptureAudioDevice] { AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified).devices.map { .init(id: $0.uniqueID, name: $0.localizedName) } }
    public var recordingStatus: CaptureRecordingStatus { recorder.status }
    public func startRecording(to url: URL, options: CaptureRecordingOptions = .init(), onStatus: @escaping (CaptureRecordingStatus) -> Void, onError: @escaping (String) -> Void) throws {
        try controlQueue.sync {
            guard isRunning else { throw ATEMError("Start capture before recording.") }
            // A camera/USB source without a configured audio input can still
            // record video. If audio was selected, its samples remain required.
            try recorder.start(to: url, options: options, recordsAudio: hasAudio, onStatus: onStatus, onError: onError)
        }
    }
    public func stopRecording() async throws -> URL { try await recorder.finish() }
    public func finishRecording(_ completion: @escaping (Result<URL, Error>) -> Void) { recorder.finish(completion) }
    public func start(sourceID: String, connection: CaptureConnection = .sdi, initialMode: UInt32 = 0x48703235, audioDeviceID: String? = nil, resolution: CaptureVideoResolution = .hd720,
                      onFrame: @escaping (CGImage) -> Void, onError: @escaping (String) -> Void) async throws {
        let token = begin()
        controlQueue.sync { stopOnQueue() }
        let frame: (CGImage) -> Void = { [weak self] image in guard self?.current(token) == true else { return }; onFrame(image) }
        let error: (String) -> Void = { [weak self] message in guard let self, self.current(token) else { return }; if self.recorder.status.isActive { self.recorder.finishAfterSignalLoss(message) }; onError(message) }
        let video: (CMSampleBuffer) -> Void = { [weak self] sample in guard let self, self.current(token) else { return }; self.recorder.appendVideo(sample) }
        let audio: (CMSampleBuffer) -> Void = { [weak self] sample in guard let self, self.current(token) else { return }; self.recorder.appendAudio(sample) }
        if sourceID.hasPrefix("decklink:"), let index = Int(sourceID.dropFirst("decklink:".count)) {
            try await startOnQueue(token: token) { [self] in try deckLink.start(deviceIndex: index, connection: connection, initialMode: initialMode, shouldRecord: { [weak self] in self?.recorder.acceptsSamples == true }, onVideoSample: video, onAudioSample: audio, onFrame: frame, onError: error); hasAudio = true }
        } else if sourceID.hasPrefix("avfoundation:") {
            try await AVFoundationCapture.requestAuthorization()
            if audioDeviceID != nil { try await AVFoundationCapture.requestAudioAuthorization() }
            try await startOnQueue(token: token) { [self] in try camera.start(deviceID: String(sourceID.dropFirst("avfoundation:".count)), audioDeviceID: audioDeviceID, resolution: resolution, shouldRecord: { [weak self] in self?.recorder.acceptsSamples == true }, onVideoSample: video, onAudioSample: audio, onFrame: frame, onError: error); hasAudio = audioDeviceID != nil }
        } else { throw ATEMError("Choose an available capture device.") }
    }
    public func stop() { _ = begin(); controlQueue.sync { stopOnQueue() } }
    private func stopOnQueue() { deckLink.stop(); camera.stop(); hasAudio = false; if recorder.status.isActive { recorder.finish { _ in } } }
    private func startOnQueue(token: UInt64, _ start: @escaping () throws -> Void) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            controlQueue.async { [self] in
                guard current(token) else { continuation.resume(throwing: CancellationError()); return }
                do { try start(); continuation.resume() } catch { continuation.resume(throwing: error) }
            }
        }
    }
    private func begin() -> UInt64 { lock.lock(); defer { lock.unlock() }; generation &+= 1; return generation }
    private func current(_ token: UInt64) -> Bool { lock.lock(); defer { lock.unlock() }; return token == generation }
}

public final class AVFoundationCapture: @unchecked Sendable {
    private let queue = DispatchQueue(label: "pl.kosa.avcapture.control", qos: .userInitiated)
    private let queueKey = DispatchSpecificKey<Bool>()
    private var session: AVCaptureSession?
    private var receiver: CameraFrameReceiver?
    private var observers: [NSObjectProtocol] = []
    public init() { queue.setSpecific(key: queueKey, value: true) }
    deinit { stop() }
    public var isRunning: Bool { if DispatchQueue.getSpecific(key: queueKey) == true { return session?.isRunning == true }; return queue.sync { session?.isRunning == true } }
    public static func devices() -> [CaptureSourceDevice] {
        let discovery = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera], mediaType: .video, position: .unspecified)
        return discovery.devices.map { .init(id: "avfoundation:\($0.uniqueID)", name: $0.localizedName, backend: .avFoundation) }
    }
    /// Called only after the operator requests capture, never during discovery.
    public static func requestAuthorization() async throws {
        guard Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") is String else { throw ATEMError("Camera access is unavailable: this build is missing NSCameraUsageDescription.") }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return
        case .notDetermined:
            let allowed = await withCheckedContinuation { continuation in AVCaptureDevice.requestAccess(for: .video) { continuation.resume(returning: $0) } }
            if allowed { return }
            throw ATEMError("Camera permission was denied. Allow KosaEdit in System Settings → Privacy & Security → Camera.")
        default: throw ATEMError("Allow KosaEdit camera access in System Settings → Privacy & Security → Camera.")
        }
    }
    public static func requestAudioAuthorization() async throws {
        guard Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") is String else { throw ATEMError("This build is missing NSMicrophoneUsageDescription.") }
        if AVCaptureDevice.authorizationStatus(for: .audio) == .authorized { return }
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            let allowed = await withCheckedContinuation { continuation in AVCaptureDevice.requestAccess(for: .audio) { continuation.resume(returning: $0) } }
            if allowed { return }
        }
        throw ATEMError("Allow microphone access in System Settings → Privacy & Security → Microphone to record audio.")
    }
    public func start(deviceID: String, audioDeviceID: String? = nil, resolution: CaptureVideoResolution = .hd720, shouldRecord: @escaping () -> Bool = { true }, onVideoSample: ((CMSampleBuffer) -> Void)? = nil, onAudioSample: ((CMSampleBuffer) -> Void)? = nil, onFrame: @escaping (CGImage) -> Void, onError: @escaping (String) -> Void) throws {
        try queue.sync {
            stopOnQueue()
            guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { throw ATEMError("Camera permission is required before capture can start.") }
            guard let device = AVCaptureDevice(uniqueID: deviceID), device.hasMediaType(.video), device.isConnected else { throw ATEMError("The selected camera or USB capture device is disconnected. Refresh devices.") }
            let session = AVCaptureSession()
            let input = try AVCaptureDeviceInput(device: device)
            let output = AVCaptureVideoDataOutput()
            // Preview may discard work, but the recording callback must see all
            // delivered capture samples even when its own preview is busy.
            output.alwaysDiscardsLateVideoFrames = onVideoSample == nil
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            let receiver = CameraFrameReceiver(onFrame: onFrame, shouldRecord: shouldRecord, onVideoSample: onVideoSample, onAudioSample: onAudioSample, onError: onError)
            output.setSampleBufferDelegate(receiver, queue: receiver.queue)
            session.beginConfiguration()
            let preset: AVCaptureSession.Preset = resolution == .hd720 ? .hd1280x720 : resolution == .hd1080 ? .hd1920x1080 : .high
            guard session.canSetSessionPreset(preset) else { session.commitConfiguration(); throw ATEMError("The selected capture resolution is unavailable on this device. Choose Device default or 720p.") }
            session.sessionPreset = preset
            guard session.canAddInput(input), session.canAddOutput(output) else { session.commitConfiguration(); throw ATEMError("The selected device cannot provide video frames to AVFoundation.") }
            session.addInput(input); session.addOutput(output)
            var soundDevice: AVCaptureDevice?
            if let audioDeviceID {
                guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized, let sound = AVCaptureDevice(uniqueID: audioDeviceID), sound.hasMediaType(.audio), sound.isConnected else { session.commitConfiguration(); throw ATEMError("The selected capture audio input is unavailable or permission was denied.") }
                let soundInput = try AVCaptureDeviceInput(device: sound)
                let soundOutput = AVCaptureAudioDataOutput()
                soundOutput.setSampleBufferDelegate(receiver, queue: receiver.queue)
                guard session.canAddInput(soundInput), session.canAddOutput(soundOutput) else { session.commitConfiguration(); throw ATEMError("This capture session cannot receive the selected audio input.") }
                session.addInput(soundInput); session.addOutput(soundOutput); soundDevice = sound
            }
            session.commitConfiguration()
            self.session = session; self.receiver = receiver
            observers.append(NotificationCenter.default.addObserver(forName: .AVCaptureSessionRuntimeError, object: session, queue: nil) { [weak self, weak receiver, weak session] note in
                guard receiver?.active == true else { return }
                let message = (note.userInfo?[AVCaptureSessionErrorKey] as? Error)?.localizedDescription ?? "AVFoundation capture stopped unexpectedly."
                onError(message)
                self?.queue.async { [weak self, weak session] in guard let self, let session, self.session === session else { return }; self.stopOnQueue() }
            })
            observers.append(NotificationCenter.default.addObserver(forName: .AVCaptureDeviceWasDisconnected, object: nil, queue: nil) { [weak self, weak receiver, weak session] note in
                guard let removed = note.object as? AVCaptureDevice, removed.uniqueID == device.uniqueID || removed.uniqueID == soundDevice?.uniqueID else { return }
                guard receiver?.active == true else { return }; onError("The camera or USB capture device was disconnected.")
                self?.queue.async { [weak self, weak session] in guard let self, let session, self.session === session else { return }; self.stopOnQueue() }
            })
            session.startRunning()
            guard session.isRunning else { stopOnQueue(); throw ATEMError("AVFoundation could not start the capture session.") }
        }
    }
    public func stop() { if DispatchQueue.getSpecific(key: queueKey) == true { stopOnQueue() } else { queue.sync { stopOnQueue() } } }
    private func stopOnQueue() {
        receiver?.deactivate()
        observers.forEach { NotificationCenter.default.removeObserver($0) }; observers = []
        session?.stopRunning(); session = nil; receiver = nil
    }
}

private final class CameraFrameReceiver: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    let queue = DispatchQueue(label: "pl.kosa.avcapture.frames", qos: .userInitiated)
    private let previewQueue = DispatchQueue(label: "pl.kosa.avcapture.preview", qos: .userInitiated)
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let preview = CapturePreviewGate()
    private let onFrame: (CGImage) -> Void
    var active: Bool { preview.active }
    private let onVideoSample: ((CMSampleBuffer) -> Void)?
    private let onAudioSample: ((CMSampleBuffer) -> Void)?
    private let onError: (String) -> Void
    private let shouldRecord: () -> Bool
    init(onFrame: @escaping (CGImage) -> Void, shouldRecord: @escaping () -> Bool = { true }, onVideoSample: ((CMSampleBuffer) -> Void)?, onAudioSample: ((CMSampleBuffer) -> Void)?, onError: @escaping (String) -> Void) { self.onFrame = onFrame; self.shouldRecord = shouldRecord; self.onVideoSample = onVideoSample; self.onAudioSample = onAudioSample; self.onError = onError }
    func deactivate() { preview.deactivate() }
    func captureOutput(_ output: AVCaptureOutput, didDrop sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        reportDroppedVideoFrame()
    }
    func reportDroppedVideoFrame() {
        if active, shouldRecord() { onError("Capture dropped a video frame. The recorded prefix is being saved; check device bandwidth before recording again.") }
    }
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        receive(sampleBuffer, audio: output is AVCaptureAudioDataOutput)
    }
    private func receive(_ sampleBuffer: CMSampleBuffer, audio: Bool) {
        guard active else { return }
        if audio { onAudioSample?(sampleBuffer); return }
        onVideoSample?(sampleBuffer)
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer), preview.begin() else { return }
        // Retain at most one source buffer for display work. Rendering is off
        // the audio/video delivery queue and leaves recording samples untouched.
        previewQueue.async { [self] in
            defer { preview.finish() }
            guard active, let size = CapturePreviewRenderer.dimensions(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer)) else { return }
            let image = CIImage(cvPixelBuffer: buffer)
            let scaleX = Double(size.width) / image.extent.width
            let scaleY = Double(size.height) / image.extent.height
            let scaled = image.transformed(by: .init(scaleX: scaleX, y: scaleY))
            guard let cgImage = context.createCGImage(scaled, from: CGRect(x: 0, y: 0, width: size.width, height: size.height)), active else { return }
            onFrame(cgImage)
        }
    }
}
