import SwiftUI
import AppKit
import Combine
import KosaCore

/// Progress repaints this small native strip, never the cue card or workspace.
struct CueProgressView: NSViewRepresentable {
    let playback: PlaybackState
    let targetFrame: Int64
    let active: Bool
    let windowSeconds: Double
    let label: String
    func makeNSView(context: Context) -> ProgressStrip { ProgressStrip() }
    func updateNSView(_ view: ProgressStrip, context: Context) {
        view.configure(playback: playback, target: targetFrame, active: active, window: windowSeconds, label: label)
    }
    static func dismantleNSView(_ view: ProgressStrip, coordinator: ()) { view.stopObserving() }

    final class ProgressStrip: NSView {
        private weak var playback: PlaybackState?
        private var subscription: AnyCancellable?
        private var timer: Timer?
        private var observations: [NSObjectProtocol] = []
        private var sample: PlaybackState.Sample?
        private var target: Int64 = 0
        private var active = false
        private var windowSeconds = 15.0
        private(set) var fraction = 0.0
        override var isFlipped: Bool { true }
        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            setAccessibilityElement(true); setAccessibilityRole(.progressIndicator)
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        func configure(playback: PlaybackState, target: Int64, active: Bool, window: Double, label: String) {
            let changed = self.active != active || self.target != target || windowSeconds != window
            self.target = target; self.active = active; windowSeconds = window
            setAccessibilityLabel(label)
            if self.playback !== playback {
                subscription?.cancel(); self.playback = playback
                subscription = playback.$sample.sink { [weak self] sample in self?.sample = sample; self?.updateTimer(); self?.refresh() }
            }
            updateTimer(); refresh(); if changed { needsDisplay = true }
        }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observations.forEach(NotificationCenter.default.removeObserver); observations = []
            if let window {
                observations = [NSWindow.didChangeOcclusionStateNotification, NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification].map {
                    NotificationCenter.default.addObserver(forName: $0, object: window, queue: .main) { [weak self] _ in self?.updateTimer(); self?.refresh() }
                }
            }
            updateTimer(); refresh()
        }
        override func viewDidHide() { super.viewDidHide(); updateTimer() }
        override func viewDidUnhide() { super.viewDidUnhide(); updateTimer(); refresh() }
        override func setFrameSize(_ newSize: NSSize) { super.setFrameSize(newSize); refresh() }
        private func updateTimer() {
            let visible = window.map { $0.isVisible && !$0.isMiniaturized && $0.occlusionState.contains(.visible) } ?? false
            let shouldRun = visible && !isHiddenOrHasHiddenAncestor && sample?.running == true && !active
            if shouldRun, timer == nil {
                let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.refresh() }
                self.timer = timer; RunLoop.main.add(timer, forMode: .common)
            } else if !shouldRun { timer?.invalidate(); timer = nil }
        }
        private func refresh() {
            guard let sample else { return }
            let remaining = (Double(target) - sample.visualFrame(at: ProcessInfo.processInfo.systemUptime)) / sample.rate.actual
            let value = CueProgress.fraction(remainingSeconds: remaining, windowSeconds: windowSeconds, active: active)
            guard abs(value - fraction) * max(1, bounds.width) >= 0.5 || (value == 0 || value == 1) && value != fraction else { return }
            fraction = value; needsDisplay = true
            setAccessibilityValue(Int((value * 100).rounded()))
        }
        override func draw(_ dirtyRect: NSRect) {
            let track = NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2)
            NSColor.white.withAlphaComponent(0.09).setFill(); track.fill()
            guard fraction > 0 else { return }
            NSGraphicsContext.saveGraphicsState(); track.addClip()
            (active ? NSColor.systemRed : NSColor.systemGreen).setFill()
            NSBezierPath(rect: .init(x: 0, y: 0, width: bounds.width * fraction, height: bounds.height)).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        func stopObserving() {
            timer?.invalidate(); timer = nil; subscription?.cancel(); subscription = nil; playback = nil
            observations.forEach(NotificationCenter.default.removeObserver); observations = []
        }
    }
}
