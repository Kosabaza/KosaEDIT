import SwiftUI
import AppKit
import Combine
import KosaCore

struct CueSummaryView<Content: View>: View {
    @ObservedObject var state: CueSummaryState
    let content: (Shot?) -> Content
    var body: some View { content(state.next) }
}

/// Fixed-size clock cells redraw their own text, without publishing SwiftUI
/// layout changes at the frame rate. Native timers also run during dragging.
struct ClockDisplay: NSViewRepresentable {
    enum Content: Equatable {
        case timecode
        case receivedLTC
        case countdown(frame: Int64, active: Bool, now: String)
    }
    let playback: PlaybackState
    var content: Content = .timecode
    var fontSize: CGFloat = 28
    var color: NSColor = .white
    var alignment: NSTextAlignment = .left

    func makeNSView(context: Context) -> ClockTextView { ClockTextView() }
    func updateNSView(_ view: ClockTextView, context: Context) {
        view.configure(playback: playback, content: content, fontSize: fontSize, color: color, alignment: alignment)
    }
    static func dismantleNSView(_ view: ClockTextView, coordinator: ()) { view.stopObserving() }

    /// Producers and the native display timer can report the same visible
    /// frame several times. Keep formatting work at the rate of changed text.
    struct TextCache {
        private enum Key: Equatable {
            case timecode(Int64, FrameRate)
            case missingLTC
            case countdown(Double)
            case label(String)
        }
        private var key: Key?
        private var text = "--:--:--:--"
        private(set) var formattingCount = 0

        mutating func value(sample: PlaybackState.Sample, content: Content, at now: Double) -> String {
            let next: Key
            switch content {
            case .timecode:
                next = .timecode(Timecode.normalized(sample.displayFrame(at: now), rate: sample.rate), sample.rate)
            case .receivedLTC:
                next = sample.receivedLTCFrame.map { .timecode(Timecode.normalized($0, rate: sample.rate), sample.rate) } ?? .missingLTC
            case let .countdown(target, active, label):
                if active { next = .label(label) }
                else {
                    let seconds = max(0, (Double(target) - sample.visualFrame(at: now)) / sample.rate.actual)
                    next = .countdown((seconds * 10).rounded(.toNearestOrEven) / 10)
                }
            }
            guard next != key else { return text }
            key = next; formattingCount += 1
            switch next {
            case let .timecode(frame, rate): text = Timecode.format(frame, rate: rate)
            case .missingLTC: text = "--:--:--:--"
            case let .countdown(seconds): text = String(format: "%.1f s", seconds)
            case let .label(label): text = label
            }
            return text
        }
    }

    final class ClockTextView: NSView {
        private weak var playback: PlaybackState?
        private var subscription: AnyCancellable?
        private var windowObservations: [NSObjectProtocol] = []
        private var timer: Timer?
        private var sample: PlaybackState.Sample?
        private var content = Content.timecode
        private var font = NSFont.monospacedDigitSystemFont(ofSize: 28, weight: .semibold)
        private var color = NSColor.white
        private var alignment = NSTextAlignment.left
        private var text = "--:--:--:--"
        private var textCache = TextCache()
        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect); setAccessibilityElement(true); setAccessibilityRole(.staticText)
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        override var isFlipped: Bool { true }
        // SwiftUI owns the cell width. A timecode-sized intrinsic minimum
        // would push right-aligned countdowns beyond their card's edge.
        override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: font.pointSize * 1.3) }

        func configure(playback: PlaybackState, content: Content, fontSize: CGFloat, color: NSColor, alignment: NSTextAlignment) {
            let styleChanged = self.content != content || font.pointSize != fontSize || self.color != color || self.alignment != alignment
            if self.content != content { timer?.invalidate(); timer = nil }
            self.content = content; self.color = color; self.alignment = alignment
            if font.pointSize != fontSize { font = .monospacedDigitSystemFont(ofSize: fontSize, weight: .semibold); invalidateIntrinsicContentSize() }
            if self.playback !== playback {
                subscription?.cancel(); self.playback = playback
                subscription = playback.$sample.sink { [weak self] sample in
                    self?.sample = sample; self?.updateTimer(); self?.refresh()
                }
            }
            updateTimer(); refresh()
            if styleChanged { needsDisplay = true }
        }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            for observation in windowObservations { NotificationCenter.default.removeObserver(observation) }; windowObservations = []
            if let window {
                for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification] {
                    windowObservations.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in self?.updateTimer(); self?.refresh() })
                }
            }
            updateTimer(); refresh()
        }
        override func viewDidHide() { super.viewDidHide(); updateTimer() }
        override func viewDidUnhide() { super.viewDidUnhide(); updateTimer(); refresh() }
        private func updateTimer() {
            let visible = window.map { $0.isVisible && !$0.isMiniaturized && $0.occlusionState.contains(.visible) } ?? false
            let shouldRun = sample?.running == true && content != .receivedLTC && visible && !isHiddenOrHasHiddenAncestor
            if shouldRun, timer == nil {
                let interval: Double
                if case .countdown = content { interval = 0.1 } else { interval = 1.0 / 60 }
                let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.refresh() }
                self.timer = timer; RunLoop.main.add(timer, forMode: .common)
            } else if !shouldRun { timer?.invalidate(); timer = nil }
        }
        private func refresh() {
            guard let sample, !isHiddenOrHasHiddenAncestor else { return }
            if let window, window.isMiniaturized || !window.occlusionState.contains(.visible) { return }
            let now = ProcessInfo.processInfo.systemUptime
            let next = textCache.value(sample: sample, content: content, at: now)
            guard text != next else { return }; text = next; needsDisplay = true
            setAccessibilityValue(next)
        }
        override func draw(_ dirtyRect: NSRect) {
            var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
            var size = (text as NSString).size(withAttributes: attributes)
            if size.width > bounds.width && bounds.width > 0 {
                attributes[.font] = NSFont.monospacedDigitSystemFont(ofSize: font.pointSize * bounds.width / size.width, weight: .semibold)
                size = (text as NSString).size(withAttributes: attributes)
            }
            let x: CGFloat = alignment == .right ? max(0, bounds.width - size.width) : alignment == .center ? max(0, (bounds.width - size.width) / 2) : 0
            (text as NSString).draw(at: .init(x: x, y: max(0, (bounds.height - size.height) / 2)), withAttributes: attributes)
        }
        func stopObserving() {
            timer?.invalidate(); timer = nil; subscription?.cancel(); subscription = nil; playback = nil
            for observation in windowObservations { NotificationCenter.default.removeObserver(observation) }; windowObservations = []
        }
    }
}
