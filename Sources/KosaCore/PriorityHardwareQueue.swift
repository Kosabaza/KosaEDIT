import Foundation

/// One SDK worker with admission priority. Running SDK calls are never interrupted;
/// pending control requests precede telemetry. FIFO is preserved within each class.
public final class PriorityHardwareQueue: @unchecked Sendable {
    public enum Priority { case control, background }
    private let worker: DispatchQueue
    private let lock = NSLock()
    private var controls: [() -> Void] = []
    private var background: [() -> Void] = []
    private var draining = false

    public init(label: String) { worker = DispatchQueue(label: label, qos: .userInteractive) }
    public func async(priority: Priority = .control, execute: @escaping () -> Void) {
        lock.lock()
        if priority == .control { controls.append(execute) } else { background.append(execute) }
        let start = !draining; draining = true
        lock.unlock()
        if start { worker.async { self.drain() } }
    }
    /// Intended for tests/shutdown only. Never call from a queued operation.
    public func sync(execute: @escaping () -> Void) {
        let done = DispatchSemaphore(value: 0)
        async(priority: .background) { execute(); done.signal() }
        done.wait()
    }
    private func drain() {
        while true {
            lock.lock()
            let operation: (() -> Void)?
            if !controls.isEmpty { operation = controls.removeFirst() }
            else if !background.isEmpty { operation = background.removeFirst() }
            else { operation = nil; draining = false }
            lock.unlock()
            guard let operation else { return }
            operation()
        }
    }
}
