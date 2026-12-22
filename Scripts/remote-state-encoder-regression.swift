import Foundation

private final class EncoderTrace {
    private let lock = NSLock()
    private var builtValues: [Int] = []
    private var deliveredValues: [Int] = []
    private var background = true
    func built(_ value: Int) { lock.lock(); builtValues.append(value); background = background && !Thread.isMainThread; lock.unlock() }
    func delivered(_ data: Data) {
        let value = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["value"] as? Int ?? -999
        lock.lock(); deliveredValues.append(value); background = background && !Thread.isMainThread; lock.unlock()
    }
    var values: (built: [Int], delivered: [Int], background: Bool) {
        lock.lock(); defer { lock.unlock() }; return (builtValues, deliveredValues, background)
    }
}

@main private struct RemoteEncoderRegressions {
    static func main() {
        var checks = 0
        func check(_ message: String, _ condition: @autoclosure () -> Bool) {
            guard condition() else { fputs("FAIL: \(message)\n", stderr); exit(1) }
            checks += 1; print("PASS: \(message)")
        }
        let encoder = RemoteStateEncoder(), trace = EncoderTrace()
        let building = DispatchSemaphore(value: 0), resume = DispatchSemaphore(value: 0), received = DispatchSemaphore(value: 0)
        encoder.submit(build: {
            trace.built(-1); building.signal(); _ = resume.wait(timeout: .now() + 5)
            return ["value": -1]
        }, deliver: { trace.delivered($0); received.signal() })
        check("slow deferred build starts on its worker", building.wait(timeout: .now() + 2) == .success)
        let start = ProcessInfo.processInfo.systemUptime
        for value in 0..<20_000 {
            encoder.submit(build: { trace.built(value); return ["value": value] }, deliver: { trace.delivered($0); received.signal() })
        }
        let admission = ProcessInfo.processInfo.systemUptime - start
        check("submitting replaceable snapshots does not execute their builders", trace.values.built == [-1])
        resume.signal()
        check("in-flight and latest snapshots both reach the consumer", received.wait(timeout: .now() + 2) == .success && received.wait(timeout: .now() + 2) == .success)
        check("20,000 pending snapshots build only the latest value", trace.values.built == [-1, 19_999])
        check("coalesced JSON contains the newest immutable snapshot", trace.values.delivered == [-1, 19_999])
        check("state construction and serialization callbacks stay off the main thread", trace.values.background)
        print(String(format: "BENCHMARK: 20,000 blocked-worker submissions %.3f ms; builders 2 instead of 20,001", admission * 1000))

        let deliveryTrace = EncoderTrace(), delivering = DispatchSemaphore(value: 0), continueDelivery = DispatchSemaphore(value: 0), lastDelivery = DispatchSemaphore(value: 0)
        encoder.submit(build: { deliveryTrace.built(-2); return ["value": -2] }, deliver: {
            deliveryTrace.delivered($0); delivering.signal(); _ = continueDelivery.wait(timeout: .now() + 5)
        })
        check("delivery callback can be backpressured independently", delivering.wait(timeout: .now() + 2) == .success)
        for value in 0..<5000 {
            encoder.submit(build: { deliveryTrace.built(value); return ["value": value] }, deliver: { deliveryTrace.delivered($0); lastDelivery.signal() })
        }
        continueDelivery.signal()
        check("backpressured callback still delivers latest state", lastDelivery.wait(timeout: .now() + 2) == .success)
        check("slow delivery queues one pending builder and no stale outputs", deliveryTrace.values.built == [-2, 4999] && deliveryTrace.values.delivered == [-2, 4999])

        let invalidStarted = DispatchSemaphore(value: 0), invalidResume = DispatchSemaphore(value: 0), validDelivered = DispatchSemaphore(value: 0)
        var rejectedDelivered = false
        let rejectionLock = NSLock()
        encoder.submit(build: {
            invalidStarted.signal(); _ = invalidResume.wait(timeout: .now() + 5); return ["value": Double.nan]
        }, deliver: { _ in rejectionLock.lock(); rejectedDelivered = true; rejectionLock.unlock() })
        check("invalid JSON fixture starts on the worker", invalidStarted.wait(timeout: .now() + 2) == .success)
        encoder.submit(["value": 42], deliver: { deliveryTrace.delivered($0); validDelivered.signal() })
        invalidResume.signal()
        check("legacy submit API works after an invalid snapshot", validDelivered.wait(timeout: .now() + 2) == .success && deliveryTrace.values.delivered.last == 42)
        rejectionLock.lock(); let rejectedWasDelivered = rejectedDelivered; rejectionLock.unlock()
        check("invalid snapshot is dropped without blocking later updates", !rejectedWasDelivered)
        print("Remote encoder regressions: \(checks) passed, 0 failed")
    }
}
