import Testing
import KosaHardware

struct AVFoundationCaptureTests {
    @Test func invalidCameraCannotStartOrProduceFramesWithoutPermissionRequest() {
        let capture = AVFoundationCapture()
        #expect(!capture.isRunning)
        #expect(throws: (any Error).self) {
            try capture.start(deviceID: "KosaEdit-test-device-that-does-not-exist", onFrame: { _ in Issue.record("Invalid camera delivered a frame") }, onError: { _ in })
        }
        #expect(!capture.isRunning)
        capture.stop(); capture.stop()
    }
    @Test func unknownUnifiedSourceRejectsWithoutOpeningEitherBackend() async {
        let capture = UnifiedCaptureController()
        #expect(!capture.isRunning)
        do {
            try await capture.start(sourceID: "unknown-backend:123", onFrame: { _ in Issue.record("Unknown backend delivered a frame") }, onError: { _ in })
            Issue.record("Unknown backend was accepted")
        } catch { #expect(error is ATEMError) }
        #expect(!capture.isRunning)
        capture.stop()
    }
}
