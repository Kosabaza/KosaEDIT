import AppKit
import SwiftUI
import Combine
import Foundation
import Darwin

private struct PlaybackFailure: Error { let message: String }
@MainActor private extension ClockDisplay.ClockTextView {
    var drawnText: String { text }
    var textFits: Bool { (text as NSString).size(withAttributes: [.font: font]).width <= bounds.width }
}
@main private struct PlaybackRegressions {
    @MainActor static func main() async {
        var passed = 0, failed = 0
        func require(_ value: @autoclosure () -> Bool, _ message: String) throws { if !value() { throw PlaybackFailure(message: message) } }
        func test(_ name: String, _ run: () throws -> Void) {
            do { try run(); passed += 1; print("PASS \(name)") }
            catch { failed += 1; print("FAIL \(name): \(error)") }
        }
        test("interpolation uses the original clock phase after delayed delivery") {
            let sample = PlaybackState.Sample(frame: 100, receivedLTCFrame: nil, sampledAt: 10, receivedLTCSampledAt: nil, running: true, rate: .fps25)
            try require(abs(sample.visualFrame(at: 10.05) - 101.25) < 0.00001, "Delivery reset or discarded the fractional clock phase")
            try require(sample.displayFrame(at: 10.05) == 101, "Clock label disagrees with the playhead")
        }
        test("a stalled producer has a bounded visual prediction horizon") {
            let sample = PlaybackState.Sample(frame: 100, receivedLTCFrame: nil, sampledAt: 10, receivedLTCSampledAt: nil, running: true, rate: .fps25)
            try require(sample.visualFrame(at: 50) <= 102.00001, "A stopped producer let the display run indefinitely")
            try require(sample.visualFrame(at: 9) == 100, "Future sample timestamps ran backwards")
        }
        test("manual speed affects the timecode and playhead with the same phase") {
            for speed in TimelinePlaybackSpeed.presets {
                let sample = PlaybackState.Sample(frame: 100, receivedLTCFrame: 800, sampledAt: 10,
                    receivedLTCSampledAt: 10, running: true, rate: .fps25, playbackSpeed: speed)
                let expected = 100 + 0.05 * 25 * speed
                try require(abs(sample.visualFrame(at: 10.05) - expected) < 0.00001, "Visual playhead ignored \(speed)x")
                try require(sample.displayFrame(at: 10.05) == Int64(expected.rounded(.down)), "Clock label diverged from visual playhead")
                try require(sample.receivedLTCFrame == 800, "Manual speed scaled raw LTC")
            }
        }
        test("signed reverse samples retain exact fractional phase in every clock format") {
            // A binary-exact duration tests clock math at the same represented
            // interval. 10.05 - 10 is not the same Double as literal 0.05;
            // comparing their floors can falsely flag an integer boundary.
            let interval = 1.0 / 16
            for rate in FrameRate.allCases {
                for magnitude in TimelineShuttle.speeds {
                    let sample = PlaybackState.Sample(frame: 100, receivedLTCFrame: 800, sampledAt: 10,
                        receivedLTCSampledAt: 10, running: true, rate: rate, playbackSpeed: -magnitude, visualPosition: 100.75)
                    let expected = 100.75 - interval * rate.actual * magnitude
                    try require(abs(sample.visualFrame(at: 10 + interval) - expected) < 0.000_001, "Reverse phase drifted for \(rate) at \(magnitude)x")
                    try require(sample.displayFrame(at: 10 + interval) == Int64(expected.rounded(.down)), "Reverse timecode differs from its visual playhead")
                    try require(sample.receivedLTCFrame == 800, "Reverse modified raw LTC")
                }
            }
        }
        test("timecode and playhead preserve the two sides of a represented frame boundary") {
            // At 30 fps and 2x, exactly 1/16 s advances 3.75 frames.
            // These literal expected labels independently exercise the frame
            // boundary, including adjacent timestamps and a long uptime.
            for origin in [10.0, 1_048_576.0] {
                let boundary = origin + 1.0 / 16
                for reverse in [false, true] {
                    let sample = PlaybackState.Sample(frame: reverse ? 100 : 93, receivedLTCFrame: nil,
                        sampledAt: origin, receivedLTCSampledAt: nil, running: true, rate: .fps30,
                        playbackSpeed: reverse ? -2 : 2, visualPosition: reverse ? 100.75 : 93.25)
                    let expected: [Int64] = reverse ? [97, 97, 96] : [96, 97, 97]
                    let labels = reverse ? ["00:00:03:07", "00:00:03:07", "00:00:03:06"] : ["00:00:03:06", "00:00:03:07", "00:00:03:07"]
                    var cache = ClockDisplay.TextCache()
                    for (index, timestamp) in [boundary.nextDown, boundary, boundary.nextUp].enumerated() {
                        try require(sample.displayFrame(at: timestamp) == expected[index], "Timecode crossed its true boundary early or late")
                        try require(cache.value(sample: sample, content: .timecode, at: timestamp) == labels[index], "Native clock text disagrees with its frame boundary")
                    }
                    try require(sample.visualFrame(at: boundary) == 97, "Exact binary boundary lost its integral phase")
                    try require(reverse ? sample.visualFrame(at: boundary.nextUp) < 97 : sample.visualFrame(at: boundary.nextDown) < 97,
                                "Playhead artificially rounded a position below its boundary")
                }
            }
        }
        test("reverse preview reaches zero instead of wrapping to the previous day") {
            for rate in FrameRate.allCases {
                let sample = PlaybackState.Sample(frame: 0, receivedLTCFrame: nil, sampledAt: 10,
                    receivedLTCSampledAt: nil, running: true, rate: rate, playbackSpeed: -2, visualPosition: 0.25)
                try require(sample.visualFrame(at: 100) == 0 && sample.displayFrame(at: 100) == 0, "Reverse wrapped before timecode zero")
            }
        }
        test("paused fractional positions stay fixed and publish genuine phase changes") {
            let state = PlaybackState()
            let sample = PlaybackState.Sample(frame: 100, receivedLTCFrame: nil, sampledAt: 10,
                receivedLTCSampledAt: nil, running: false, rate: .fps25, playbackSpeed: -1.5, visualPosition: 100.75)
            state.apply(sample)
            try require(state.sample.visualFrame(at: 1000) == 100.75, "Pause dropped the fractional phase")
            var updated = sample; updated.visualPosition = 100.25
            state.apply(updated)
            try require(state.sample.visualFrame(at: 1000) == 100.25, "An idle fractional change was ignored")
            state.setFrame(200)
            try require(state.sample.visualFrame(at: 1000) == 200, "Explicit seek retained a stale fractional position")
        }
        test("invalid visual positions fall back to the coherent integer sample") {
            let sample = PlaybackState.Sample(frame: 100, receivedLTCFrame: nil, sampledAt: 10,
                receivedLTCSampledAt: nil, running: true, rate: .fps25, playbackSpeed: -1, visualPosition: .nan)
            try require(abs(sample.visualFrame(at: 10.04) - 99) < 0.000_001, "A malformed phase entered the clock display")
        }
        test("a stopped speed change publishes once without clock timestamp churn") {
            let state = PlaybackState(); var sample = state.sample
            var notifications = 0; let sub = state.objectWillChange.sink { notifications += 1 }
            sample.playbackSpeed = 2; state.apply(sample)
            for i in 0..<100 { sample.sampledAt += Double(i); state.apply(sample) }
            try require(notifications == 1 && state.sample.playbackSpeed == 2, "Stopped speed changed silently or repainted on every diagnostic")
            withExtendedLifetime(sub) {}
        }
        test("stopped clocks never interpolate") {
            let sample = PlaybackState.Sample(frame: 100, receivedLTCFrame: nil, sampledAt: 10, receivedLTCSampledAt: nil, running: false, rate: .fps25)
            try require(sample.visualFrame(at: 100) == 100, "A stopped display advanced")
        }
        test("every supported clock format wraps at its exact midnight") {
            for rate in FrameRate.allCases {
                let sample = PlaybackState.Sample(frame: rate.framesPerDay - 1, receivedLTCFrame: nil, sampledAt: 10, receivedLTCSampledAt: nil, running: true, rate: rate)
                try require(abs(sample.visualFrame(at: 10 + 1.5 / rate.actual) - 0.5) < 0.00001, "Wrong midnight for \(rate)")
            }
        }
        test("idle timestamp changes do not republish clock observations") {
            let state = PlaybackState(); var sample = state.sample
            var notifications = 0; let sub = state.objectWillChange.sink { notifications += 1 }
            for i in 0..<1000 { sample.sampledAt += Double(i); state.apply(sample) }
            try require(notifications == 0, "Idle packets repainted the clock")
            withExtendedLifetime(sub) {}
        }
        test("one coherent sample contains show frame and raw LTC together") {
            let state = PlaybackState(); var observed: [PlaybackState.Sample] = []
            let sub = state.$sample.dropFirst().sink { observed.append($0) }
            state.apply(.init(frame: 300, receivedLTCFrame: 200, sampledAt: 10, receivedLTCSampledAt: 9.99, running: true, rate: .fps2997DF))
            try require(observed.count == 1 && observed[0].frame == 300 && observed[0].receivedLTCFrame == 200 && observed[0].rate == .fps2997DF, "Subscribers saw half of a clock packet")
            withExtendedLifetime(sub) {}
        }
        test("native timecode cell follows clock without a SwiftUI body") {
            let state = PlaybackState(); let cell = ClockDisplay.ClockTextView(frame: .init(x: 0, y: 0, width: 218, height: 36))
            cell.configure(playback: state, content: .timecode, fontSize: 28, color: .white, alignment: .left)
            state.setFrame(25 * 62 + 7)
            try require(cell.drawnText == "00:01:02:07" && cell.textFits, "Native clock did not update or clipped its final digits")
            cell.stopObserving()
        }
        test("native monitor cell displays raw LTC while the show is stopped") {
            let state = PlaybackState(); let cell = ClockDisplay.ClockTextView(frame: .init(x: 0, y: 0, width: 190, height: 31))
            cell.configure(playback: state, content: .receivedLTC, fontSize: 24, color: .systemGreen, alignment: .left)
            state.setReceivedFrame(123)
            try require(cell.drawnText == "00:00:04:23" && state.sample.frame == 90_000 && cell.textFits, "Raw monitor sought the show or clipped its value")
            state.setReceivedFrame(nil)
            try require(cell.drawnText == "--:--:--:--", "Lost LTC retains a false live value")
            cell.stopObserving()
        }
        test("director and operator native clock widths fit all eleven characters") {
            let state = PlaybackState(); state.setFrame(2_159_999)
            for size: CGFloat in [15, 21, 24, 28, 38, 48, 92, 138] {
                let cell = ClockDisplay.ClockTextView(frame: .init(x: 0, y: 0, width: size * 7.1, height: size * 1.3))
                cell.configure(playback: state, content: .timecode, fontSize: size, color: .white, alignment: .left)
                try require(cell.textFits, "Timecode clipped at font \(size)"); cell.stopObserving()
            }
        }
        test("countdown cell follows coherent frame and active NOW state") {
            let state = PlaybackState(); state.setFrame(100)
            let cell = ClockDisplay.ClockTextView(frame: .init(x: 0, y: 0, width: 190, height: 47))
            cell.configure(playback: state, content: .countdown(frame: 125, active: false, now: "NOW"), fontSize: 36, color: .systemGreen, alignment: .right)
            try require(cell.drawnText == "1.0 s", "Wrong countdown")
            cell.configure(playback: state, content: .countdown(frame: 125, active: true, now: "NOW"), fontSize: 36, color: .systemRed, alignment: .right)
            try require(cell.drawnText == "NOW", "Active take did not replace countdown")
            try require(cell.intrinsicContentSize.width == NSView.noIntrinsicMetric, "Countdown enforces a timecode-width minimum and clips its card")
            cell.stopObserving()
        }
        test("native text drawing has a bounded fixed-size surface") {
            let state = PlaybackState()
            let cell = ClockDisplay.ClockTextView(frame: .init(x: 0, y: 0, width: 218, height: 36))
            cell.configure(playback: state, content: .timecode, fontSize: 28, color: .white, alignment: .left)
            let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 218, pixelsHigh: 36, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            let context = NSGraphicsContext(bitmapImageRep: image)!
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = context
            defer { NSGraphicsContext.restoreGraphicsState(); cell.stopObserving() }
            var durations: [Double] = []
            for i in 0..<1000 {
                let before = ProcessInfo.processInfo.systemUptime
                state.setFrame(90_000 + Int64(i)); cell.draw(cell.bounds)
                durations.append((ProcessInfo.processInfo.systemUptime - before) * 1000)
            }
            durations.sort()
            print(String(format: "Native clock offscreen sample+text draw: median %.3f ms, p95 %.3f ms (CPU, not display FPS)", durations[500], durations[950]))
            try require(image.bitmapData != nil && cell.textFits, "Clock drawing did not have valid storage")
        }
        let encoder = RemoteStateEncoder()
        let result: (Bool, Int)? = await withCheckedContinuation { continuation in
            encoder.submit(["frame": 321]) { data in
                let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                continuation.resume(returning: (Thread.isMainThread, object?["frame"] as? Int ?? -1))
            }
        }
        test("remote JSON serialization and delivery run off the main thread") {
            try require(result?.0 == false && result?.1 == 321, "Remote JSON blocked the main run loop or changed content")
        }
        print("Playback regressions: \(passed) passed, \(failed) failed")
        if failed > 0 { exit(1) }
    }
}
