import Foundation

/// JSON work never competes with the main run loop. If serialization stalls,
/// keep one latest pending snapshot rather than queueing obsolete timecodes.
final class RemoteStateEncoder {
    private let queue = DispatchQueue(label: "pl.kosa.remote.state", qos: .utility)
    private let lock = NSLock()
    private var pending: (() -> [String: Any], (Data) -> Void)?
    private var scheduled = false
    func submit(_ state: [String: Any], deliver: @escaping (Data) -> Void) {
        submit(build: { state }, deliver: deliver)
    }
    /// Capture immutable input values in `build`: it runs on the utility queue,
    /// never on the caller's actor. Replaced snapshots discard their construction
    /// as well as their serialization, including expensive marker/timecode maps.
    func submit(build: @escaping () -> [String: Any], deliver: @escaping (Data) -> Void) {
        lock.lock(); pending = (build, deliver)
        let start = !scheduled; scheduled = true; lock.unlock()
        if start { queue.async { [weak self] in self?.drain() } }
    }
    private func drain() {
        while true {
            lock.lock()
            guard let value = pending else { scheduled = false; lock.unlock(); return }
            pending = nil; lock.unlock()
            autoreleasepool {
                let state = value.0()
                // Foundation raises an Objective-C exception for some invalid
                // values (including NaN), which Swift's `try?` cannot catch.
                if JSONSerialization.isValidJSONObject(state),
                   let data = try? JSONSerialization.data(withJSONObject: state) { value.1(data) }
            }
        }
    }
}
