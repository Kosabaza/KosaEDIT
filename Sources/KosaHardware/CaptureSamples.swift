import Foundation
import AVFoundation

enum CaptureSamples {
    static func video(data: Data, width: Int, height: Int, rowBytes: Int, time: CMTime, duration: CMTime) throws -> CMSampleBuffer {
        guard CaptureSampleFactory.validVideo(width: width, height: height, rowBytes: rowBytes), data.count >= rowBytes * height else { throw ATEMError("Invalid DeckLink video frame.") }
        return try data.withUnsafeBytes { bytes in
            try CaptureSampleFactory().video(bytes: bytes.baseAddress!, width: width, height: height, rowBytes: rowBytes, time: time, duration: duration)
        }
    }
    static func audio(data: Data, frames: Int, time: CMTime) throws -> CMSampleBuffer {
        guard frames > 0, frames <= Int.max / 4, data.count == frames * 4 else { throw ATEMError("Invalid DeckLink stereo audio packet.") }
        return try data.withUnsafeBytes { bytes in try CaptureSampleFactory().audio(bytes: bytes.baseAddress!, frames: frames, time: time) }
    }
}

/// One factory per native receiver. The SDK's memory expires at callback return,
/// so copy directly into the final owned media buffer instead of first making a
/// full-size Data and copying it again. Pools reuse storage only after consumers
/// release their samples; an in-flight recording frame is never overwritten.
final class CaptureSampleFactory: @unchecked Sendable {
    private let videoLock = NSLock()
    private let audioLock = NSLock()
    private var videoPool: CVPixelBufferPool?
    private var videoSize: (width: Int, height: Int)?
    private var videoDescription: CMVideoFormatDescription?
    private var audioDescription: CMAudioFormatDescription?

    func releaseIdleVideoPool() {
        videoLock.lock(); videoPool = nil; videoSize = nil; videoDescription = nil; videoLock.unlock()
    }

    static func validVideo(width: Int, height: Int, rowBytes: Int) -> Bool {
        width > 0 && height > 0 && width <= Int.max / 4 && rowBytes >= width * 4 && rowBytes <= Int.max / height
    }

    func video(bytes: UnsafeRawPointer, width: Int, height: Int, rowBytes: Int, time: CMTime, duration: CMTime) throws -> CMSampleBuffer {
        guard Self.validVideo(width: width, height: height, rowBytes: rowBytes) else { throw ATEMError("Invalid DeckLink video frame.") }
        videoLock.lock(); defer { videoLock.unlock() }
        if videoSize?.width != width || videoSize?.height != height || videoPool == nil {
            var pool: CVPixelBufferPool?
            let attributes: [String: Any] = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:]]
            guard CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool) == kCVReturnSuccess, let pool else { throw ATEMError("Cannot allocate capture video pool.") }
            videoPool = pool; videoSize = (width, height); videoDescription = nil
        }
        guard let videoPool else { throw ATEMError("Cannot allocate capture video pool.") }
        var pixel: CVPixelBuffer?
        // Match the writer's 128-sample/256 MiB bound. The pool must not grow
        // without limit if the encoder retains buffers during a storage stall.
        let maximumBuffers = max(1, min(128, (256 * 1024 * 1024) / (width * 4 * height)))
        let allocation = [kCVPixelBufferPoolAllocationThresholdKey as String: maximumBuffers] as CFDictionary
        guard CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(nil, videoPool, allocation, &pixel) == kCVReturnSuccess, let pixel else { throw ATEMError("Capture dropped a video frame: recording cannot keep up with capture.") }
        guard CVPixelBufferLockBaseAddress(pixel, []) == kCVReturnSuccess else { throw ATEMError("Cannot lock capture video buffer.") }
        guard let destination = CVPixelBufferGetBaseAddress(pixel) else {
            CVPixelBufferUnlockBaseAddress(pixel, []); throw ATEMError("Capture video buffer has no pixel storage.")
        }
        let stride = CVPixelBufferGetBytesPerRow(pixel)
        if stride == rowBytes && rowBytes == width * 4 { memcpy(destination, bytes, rowBytes * height) }
        else {
            for y in 0..<height { memcpy(destination.advanced(by: y * stride), bytes.advanced(by: y * rowBytes), width * 4) }
        }
        CVPixelBufferUnlockBaseAddress(pixel, [])
        if videoDescription == nil {
            guard CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: pixel, formatDescriptionOut: &videoDescription) == noErr else { throw ATEMError("Cannot describe capture video buffer.") }
        }
        guard let videoDescription else { throw ATEMError("Cannot describe capture video buffer.") }
        var timing = CMSampleTimingInfo(duration: duration, presentationTimeStamp: time, decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        guard CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: pixel, formatDescription: videoDescription, sampleTiming: &timing, sampleBufferOut: &sample) == noErr, let sample else { throw ATEMError("Cannot create capture video sample.") }
        return sample
    }
    func audio(bytes: UnsafeRawPointer, frames: Int, time: CMTime) throws -> CMSampleBuffer {
        guard frames > 0, frames <= Int.max / 4 else { throw ATEMError("Invalid DeckLink stereo audio packet.") }
        audioLock.lock(); defer { audioLock.unlock() }
        if audioDescription == nil {
            var format = AudioStreamBasicDescription(mSampleRate: 48_000, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 2, mBitsPerChannel: 16, mReserved: 0)
            guard CMAudioFormatDescriptionCreate(allocator: nil, asbd: &format, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &audioDescription) == noErr else { throw ATEMError("Cannot describe capture audio.") }
        }
        guard let audioDescription else { throw ATEMError("Cannot describe capture audio.") }
        let count = frames * 4
        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: count, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: count, flags: 0, blockBufferOut: &block) == noErr, let block else { throw ATEMError("Cannot allocate capture audio buffer.") }
        let copied = CMBlockBufferReplaceDataBytes(with: bytes, blockBuffer: block, offsetIntoDestination: 0, dataLength: count)
        guard copied == noErr else { throw ATEMError("Cannot copy capture audio buffer.") }
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 48_000), presentationTimeStamp: time, decodeTimeStamp: .invalid)
        var bytesPerSample = 4
        var sample: CMSampleBuffer?
        guard CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: audioDescription, sampleCount: frames, sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleSizeEntryCount: 1, sampleSizeArray: &bytesPerSample, sampleBufferOut: &sample) == noErr, let sample else { throw ATEMError("Cannot create capture audio sample.") }
        return sample
    }
}
