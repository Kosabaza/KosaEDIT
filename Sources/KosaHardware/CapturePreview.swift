import Foundation
import CoreGraphics
import Accelerate

/// Preview is a disposable, bounded display stream. Recording never consults
/// this gate and retains the original video/audio samples at the capture rate.
final class CapturePreviewGate: @unchecked Sendable {
    static let maximumFramesPerSecond = 25.0
    private let lock = NSLock()
    private var enabled = true
    private var pending = false
    private var lastAdmission: Double?
    private var nextAdmission: Double?
    var active: Bool { lock.lock(); defer { lock.unlock() }; return enabled }
    func deactivate() { lock.lock(); enabled = false; lock.unlock() }
    func begin(at uptime: Double = ProcessInfo.processInfo.systemUptime) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard enabled, !pending, uptime.isFinite else { return false }
        let interval = 1 / Self.maximumFramesPerSecond
        if let previous = lastAdmission, uptime < previous { nextAdmission = nil }
        // Keep a presentation cadence instead of accumulating callback jitter.
        if let deadline = nextAdmission, uptime + 0.001 < deadline { return false }
        if let deadline = nextAdmission {
            let periods = max(1, floor(max(0, uptime - deadline) / interval) + 1)
            nextAdmission = deadline + periods * interval
        } else { nextAdmission = uptime + interval }
        pending = true; lastAdmission = uptime
        return true
    }
    func finish() { lock.lock(); pending = false; lock.unlock() }
}

struct CapturePreviewRaster {
    let data: Data
    let width: Int
    let height: Int
    var rowBytes: Int { width * 4 }
    func image() -> CGImage? {
        guard let provider = CGDataProvider(data: data as CFData),
              let color = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: rowBytes, space: color,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue).union(.byteOrder32Little),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

enum CapturePreviewRenderer {
    static let maximumWidth = 960
    static let maximumHeight = 540
    static func dimensions(width: Int, height: Int) -> (width: Int, height: Int)? {
        guard width > 0, height > 0 else { return nil }
        let scale = min(1, Double(maximumWidth) / Double(width), Double(maximumHeight) / Double(height))
        return (max(1, Int((Double(width) * scale).rounded(.down))),
                max(1, Int((Double(height) * scale).rounded(.down))))
    }

    /// Copies/resizes while SDK storage is valid. Only the small display raster
    /// survives the callback; the source bytes are neither retained nor mutated.
    static func copyBGRA(_ bytes: UnsafeRawPointer, width: Int, height: Int, rowBytes: Int) -> CapturePreviewRaster? {
        guard width > 0, height > 0, width <= Int.max / 4, rowBytes >= width * 4,
              rowBytes <= Int.max / height,
              let size = dimensions(width: width, height: height) else { return nil }
        let outputRowBytes = size.width * 4
        var data = Data(count: outputRowBytes * size.height)
        let success = data.withUnsafeMutableBytes { destination -> Bool in
            guard let output = destination.baseAddress else { return false }
            if size.width == width, size.height == height {
                for row in 0..<height { memcpy(output.advanced(by: row * outputRowBytes), bytes.advanced(by: row * rowBytes), outputRowBytes) }
                return true
            }
            var inputBuffer = vImage_Buffer(data: UnsafeMutableRawPointer(mutating: bytes), height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: rowBytes)
            var outputBuffer = vImage_Buffer(data: output, height: vImagePixelCount(size.height), width: vImagePixelCount(size.width), rowBytes: outputRowBytes)
            return vImageScale_ARGB8888(&inputBuffer, &outputBuffer, nil, vImage_Flags(kvImageNoFlags)) == kvImageNoError
        }
        return success ? .init(data: data, width: size.width, height: size.height) : nil
    }
}
