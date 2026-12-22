import Foundation
import CoreGraphics
import AVFoundation
import CDeckLink

public struct CaptureDevice: Identifiable, Equatable, Sendable, Decodable {
    /// SDK enumeration index. Re-enumerate after devices are connected or removed.
    public var id: Int
    public var name: String
    public var supportsFormatDetection: Bool
    public init(id: Int, name: String, supportsFormatDetection: Bool = false) {
        self.id = id; self.name = name; self.supportsFormatDetection = supportsFormatDetection
    }
}
public enum CaptureConnection: UInt32, CaseIterable, Identifiable, Sendable {
    case sdi = 1, hdmi = 2
    public var id: UInt32 { rawValue }
    public var label: String { self == .sdi ? "SDI" : "HDMI" }
}

/// Native UltraStudio/DeckLink capture with SDK BGRA conversion.
/// Frames/errors are delivered on a dedicated background queue. Dispatch UI work to main.
/// Opening/stopping hardware may block; perform control calls on a worker queue.
public final class DeckLinkCapture: @unchecked Sendable {
    private let session: OpaquePointer?
    private let lock = NSRecursiveLock()
    private var receiver: CaptureReceiver?

    public init() { session = CDeckLinkCreate() }
    deinit { stop(); if let session { CDeckLinkDestroy(session) } }
    public var isRunning: Bool {
        lock.lock(); defer { lock.unlock() }
        return CDeckLinkIsRunning(session) != 0
    }

    public func devices() throws -> [CaptureDevice] {
        var error: UnsafeMutablePointer<CChar>?
        guard let json = CDeckLinkCopyDevicesJSON(&error) else { throw consumeError(error) }
        defer { CDeckLinkFreeString(json); if let error { CDeckLinkFreeString(error) } }
        do { return try JSONDecoder().decode([CaptureDevice].self, from: Data(bytes: json, count: strlen(json))) }
        catch { throw ATEMError("Nie można odczytać listy urządzeń DeckLink: \(error.localizedDescription)") }
    }

    /// Initial mode is a Blackmagic BMDDisplayMode code. Default 'Hp25' = 1080p25.
    /// Devices advertising format detection automatically follow supported signal changes.
    public func start(deviceIndex: Int, connection: CaptureConnection = .sdi, initialMode: UInt32 = 0x48703235,
                      shouldRecord: @escaping () -> Bool = { true }, onVideoSample: ((CMSampleBuffer) -> Void)? = nil, onAudioSample: ((CMSampleBuffer) -> Void)? = nil,
                      onFrame: @escaping (CGImage) -> Void, onError: @escaping (String) -> Void) throws {
        lock.lock(); defer { lock.unlock() }
        stop()
        guard deviceIndex >= 0, let index = UInt32(exactly: deviceIndex) else { throw ATEMError("Nieprawidłowy indeks urządzenia DeckLink.") }
        let target = CaptureReceiver(onFrame: onFrame, onError: onError, onVideoSample: onVideoSample, onAudioSample: onAudioSample, shouldRecord: shouldRecord)
        receiver = target
        let context = Unmanaged.passUnretained(target).toOpaque()
        var error: UnsafeMutablePointer<CChar>?
        let result = CDeckLinkStart(session, index, connection.rawValue, initialMode, { context, bytes, width, height, rowBytes, timestamp, duration in
            guard let context, let bytes, width > 0, height > 0, width <= Int32.max / 4, rowBytes >= width * 4 else { return }
            let receiver = Unmanaged<CaptureReceiver>.fromOpaque(context).takeUnretainedValue()
            // Admit preview before copying; recording still receives every frame.
            receiver.receive(bytes: bytes, width: Int(width), height: Int(height), rowBytes: Int(rowBytes), timestamp: timestamp, duration: duration)
        }, onAudioSample == nil ? nil : { context, bytes, frames, timestamp in
            guard let context, let bytes, frames > 0 else { return }
            let target = Unmanaged<CaptureReceiver>.fromOpaque(context).takeUnretainedValue()
            target.receiveAudio(bytes: bytes, frames: Int(frames), timestamp: timestamp)
        }, { context, message in
            guard let context, let message else { return }
            Unmanaged<CaptureReceiver>.fromOpaque(context).takeUnretainedValue().receive(error: String(cString: message))
        }, context, &error)
        if result == 0 { stop(); throw consumeError(error) }
        if let error { CDeckLinkFreeString(error) }
    }

    public func stop() {
        lock.lock(); defer { lock.unlock() }
        receiver?.deactivate()
        // Native stop joins its format-change worker and drains hardware callbacks before returning.
        CDeckLinkStop(session)
        receiver = nil
    }
    private func consumeError(_ error: UnsafeMutablePointer<CChar>?) -> ATEMError {
        guard let error else { return ATEMError("Nieznany błąd DeckLink SDK.") }
        defer { CDeckLinkFreeString(error) }
        return ATEMError(String(cString: error))
    }
}

private final class CaptureReceiver: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.kosaedit.decklink.preview", qos: .userInitiated)
    private let preview = CapturePreviewGate()
    private let samples = CaptureSampleFactory()
    private let onFrame: (CGImage) -> Void
    private let onError: (String) -> Void
    private let shouldRecord: () -> Bool
    private let onVideoSample: ((CMSampleBuffer) -> Void)?
    private let onAudioSample: ((CMSampleBuffer) -> Void)?
    init(onFrame: @escaping (CGImage) -> Void, onError: @escaping (String) -> Void, onVideoSample: ((CMSampleBuffer) -> Void)?, onAudioSample: ((CMSampleBuffer) -> Void)?, shouldRecord: @escaping () -> Bool) {
        self.shouldRecord = shouldRecord; self.onVideoSample = onVideoSample; self.onAudioSample = onAudioSample
        self.onFrame = onFrame; self.onError = onError
    }
    func deactivate() { preview.deactivate() }
    func receive(bytes: UnsafeRawPointer, width: Int, height: Int, rowBytes: Int, timestamp: Int64, duration: Int64) {
        guard preview.active else { return }
        if shouldRecord(), let onVideoSample {
            // A single SDK→owned pixel-buffer copy preserves recording quality.
            do { onVideoSample(try samples.video(bytes: bytes, width: width, height: height, rowBytes: rowBytes, time: CMTime(value: timestamp, timescale: 1_000_000_000), duration: CMTime(value: duration, timescale: 1_000_000_000))) }
            catch { receive(error: error.localizedDescription) }
        } else { samples.releaseIdleVideoPool() }
        guard preview.begin() else { return }
        // Native bytes expire at callback return. A 4K frame produces at most
        // a 960x540 copy here instead of retaining a full 33 MB BGRA image.
        guard let raster = CapturePreviewRenderer.copyBGRA(bytes, width: width, height: height, rowBytes: rowBytes) else { preview.finish(); return }
        queue.async { [self] in
            defer { preview.finish() }
            guard preview.active, let image = raster.image(), preview.active else { return }
            onFrame(image)
        }
    }
    func receiveAudio(bytes: UnsafeRawPointer, frames: Int, timestamp: Int64) {
        guard preview.active, shouldRecord(), let onAudioSample else { return }
        do { onAudioSample(try samples.audio(bytes: bytes, frames: frames, time: CMTime(value: timestamp, timescale: 1_000_000_000))) }
        catch { receive(error: error.localizedDescription) }
    }
    func receive(error: String) {
        queue.async { [self] in
            if preview.active { onError(error) }
        }
    }
}
