// Sustained real decoder + production clock measurements with fake hardware.
// The production clock is compiled with a test-only 5 ms tick probe.
import Foundation
import Darwin

private extension Conductor {
    func flushBenchmark() { queue.sync {} }
    func stopBenchmarkTimer() { timer?.cancel(); queue.sync {} }
}

private func percentile(_ values: [Double], _ fraction: Double) -> Double {
    let sorted = values.sorted()
    return sorted[min(sorted.count - 1, max(0, Int(Double(sorted.count - 1) * fraction)))]
}
private func report(_ name: String, _ values: [Double]) {
    guard !values.isEmpty else { print("FAIL no measurements: \(name)"); exit(1) }
    print(String(format: "%@ count=%d p50=%.3f ms p95=%.3f ms max=%.3f ms", name, values.count,
                 percentile(values, 0.5) * 1000, percentile(values, 0.95) * 1000, values.max()! * 1000))
}

private func word(_ address: Int64, _ rate: FrameRate) -> [Bool] {
    let components = Timecode.format(address, rate: rate).split(whereSeparator: { $0 == ":" || $0 == ";" }).map { Int($0)! }
    var bits = [Bool](repeating: false, count: 80)
    func digit(_ value: Int, _ start: Int, _ count: Int) { for i in 0..<count { bits[start + i] = value & (1 << i) != 0 } }
    digit(components[3] % 10, 0, 4); digit(components[3] / 10, 8, 2)
    digit(components[2] % 10, 16, 4); digit(components[2] / 10, 24, 3)
    digit(components[1] % 10, 32, 4); digit(components[1] / 10, 40, 3)
    digit(components[0] % 10, 48, 4); digit(components[0] / 10, 56, 2)
    bits[10] = rate.dropFrame; for i in 66...77 { bits[i] = true }; bits[79] = true
    if !bits.filter({ !$0 }).count.isMultiple(of: 2) { bits[rate == .fps25 ? 59 : 27] = true }
    return bits
}
private func signal(_ count: Int, _ rate: FrameRate, _ sampleRate: Double) -> [Float] {
    var samples = [Float](repeating: 0, count: 23), polarity: Float = 0.8
    samples.reserveCapacity(Int(Double(count + 1) * sampleRate / rate.actual))
    var end = 23.0
    let half = sampleRate / (rate.actual * 160)
    func segment(_ duration: Double) { end += duration; while samples.count < Int(end.rounded()) { samples.append(polarity) } }
    for i in 0..<count {
        for bit in word(90_000 + Int64(i), rate) {
            polarity = -polarity
            if bit { segment(half); polarity = -polarity; segment(half) } else { segment(half * 2) }
        }
    }
    polarity = -polarity; segment(half * 2)
    return samples
}

for rate in FrameRate.allCases {
    let sampleRate = 96_000.0, words = 300
    let samples = signal(words, rate, sampleRate), decoder = LTCDecoder(sampleRate: sampleRate, frameRate: rate)
    var blocks: [Double] = [], decoded: [LTCDecodedFrame] = []
    samples.withUnsafeBufferPointer { storage in
        var offset = 0
        while offset < storage.count {
            let count = min(512, storage.count - offset), start = ProcessInfo.processInfo.systemUptime
            decoded += decoder.process(UnsafeBufferPointer(start: storage.baseAddress!.advanced(by: offset), count: count))
            blocks.append(ProcessInfo.processInfo.systemUptime - start); offset += count
        }
    }
    guard decoded.map(\.absoluteFrame) == (0..<words).map({ 90_000 + Int64($0) }) else { print("FAIL \(rate) decoder words"); exit(1) }
    report("LTC \(rate.rawValue) 96kHz/512", blocks)
}

var benchmarkProject = ShowProject(sources: (1...40).map { .init(id: $0, inputID: UInt64($0), name: "CAM \($0)") }, scenes: [])
benchmarkProject.settings.autoScene = true
for scene in 0..<25 {
    let start = Int64(scene * 10_000)
    let shots: [Shot] = (0..<1_000).map { i in
        .init(sourceID: i % 40 + 1, startFrame: start + Int64(i * 10), durationFrames: 10)
    }
    benchmarkProject.scenes.append(.init(name: "Song \(scene)", startFrame: start, durationFrames: 10_000, shots: shots))
}
let clock = Conductor(project: benchmarkProject)
let probeLock = NSLock()
var ticks: [Double] = [], deliveries: [Double] = []
clock.benchmarkTick = { time in probeLock.lock(); ticks.append(time); probeLock.unlock() }
clock.onUpdate = { _ in probeLock.lock(); deliveries.append(ProcessInfo.processInfo.systemUptime); probeLock.unlock() }
clock.play(); clock.arm(); clock.flushBenchmark()
let start = ProcessInfo.processInfo.systemUptime
// This top-level thread is Main. Hold it busy for 750 ms while the clock runs.
while ProcessInfo.processInfo.systemUptime - start < 0.75 { _ = sin(ProcessInfo.processInfo.systemUptime) }
Thread.sleep(forTimeInterval: 0.75)
var edited = benchmarkProject
for _ in 0..<12 { edited.name += "x"; clock.update(edited, sceneID: edited.scenes[0].id) }
Thread.sleep(forTimeInterval: 0.75)
clock.stop(); clock.flushBenchmark(); clock.stopBenchmarkTimer()
probeLock.lock(); let capturedTicks = ticks, capturedDeliveries = deliveries; probeLock.unlock()
report("Clock 25k shots 5ms lateness", zip(capturedTicks.dropFirst(), capturedTicks).map { max(0, $0 - $1 - 0.005) })
report("Clock update interval", zip(capturedDeliveries.dropFirst(), capturedDeliveries).map { $0 - $1 })
guard capturedTicks.count > 200, capturedDeliveries.count > 30 else { print("FAIL clock stopped under Main stall"); exit(1) }
print("PASS sustained clock while Main is busy; all LTC rates decoded 300 consecutive words")
