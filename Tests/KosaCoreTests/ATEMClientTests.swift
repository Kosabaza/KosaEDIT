import Testing
import KosaCore
import KosaHardware

struct ATEMClientTests {
    @Test
    func testDisconnectedHardwareCannotExecuteOrPretendToHaveSources() {
        let client = ATEMClient()
        #expect(!client.isConnected)
        #expect(throws: ATEMError.self) { try client.snapshot() }
        #expect(throws: ATEMError.self) { try client.execute(.source(inputID: 1, route: .init(), transition: .cut, frames: 0)) }
        #expect(throws: ATEMError.self) { try client.execute(.macro(index: 0)) }
        #expect(throws: ATEMError.self) { try client.performCut(meIndex: 0) }
        #expect(throws: ATEMError.self) { try client.performAuto(meIndex: 0) }
        client.disconnect()
        #expect(!client.isConnected)
    }

    @Test
    func testInvalidHostAndIndexesAreRejectedWithoutConnecting() {
        let client = ATEMClient()
        #expect(throws: ATEMError.self) { try client.connect(host: "  \n") }
        #expect(throws: ATEMError.self) { try client.execute(.macro(index: -1)) }
        #expect(throws: ATEMError.self) { try client.execute(.source(inputID: 1, route: .init(index: -1), transition: .cut, frames: 0)) }
        #expect(throws: ATEMError.self) { try client.execute(.source(inputID: 1, route: .init(kind: .aux), transition: .mix, frames: 25)) }
        #expect(throws: ATEMError.self) { try client.execute(.source(inputID: 1, route: .init(), transition: .mix, frames: 0)) }
        #expect(!client.isConnected)
    }
}

struct DeckLinkCaptureTests {
    @Test
    func testCaptureStartsInactiveAndRejectsInvalidDeviceWithoutProducingFrames() {
        let capture = DeckLinkCapture()
        #expect(!capture.isRunning)
        #expect(throws: ATEMError.self) {
            try capture.start(deviceIndex: -1, onFrame: { _ in Issue.record("Invalid device produced a frame") }, onError: { _ in })
        }
        #expect(!capture.isRunning)
        capture.stop()
        capture.stop()
        #expect(!capture.isRunning)
    }
}
