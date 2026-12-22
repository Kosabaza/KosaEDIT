import Foundation

/// A slow consumer receives the newest state, with at most one pending callback.
/// Use only for replaceable display state, never for commands or recording events.
public final class LatestValueDelivery<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private let queue: DispatchQueue
    private let interval: Double
    private let receive: (Value) -> Void
    private var pending: Value?
    private var scheduled = false
    private var lastDelivery = -Double.infinity

    public init(queue: DispatchQueue = .main, minimumInterval: Double = 0, receive: @escaping (Value) -> Void) {
        self.queue = queue; interval = max(0, minimumInterval); self.receive = receive
    }

    public func submit(_ value: Value) {
        lock.lock()
        pending = value
        guard !scheduled else { lock.unlock(); return }
        scheduled = true
        let delay = max(0, lastDelivery + interval - ProcessInfo.processInfo.systemUptime)
        lock.unlock()
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in self?.deliver() }
    }

    private func deliver() {
        lock.lock()
        let value = pending; pending = nil; scheduled = false
        lastDelivery = ProcessInfo.processInfo.systemUptime
        lock.unlock()
        if let value { receive(value) }
    }
}
