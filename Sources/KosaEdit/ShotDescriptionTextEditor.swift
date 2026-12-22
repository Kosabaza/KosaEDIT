import SwiftUI
import AppKit

/// A real multiline document view fills its scroll container. The explicit
/// Enter command applies the draft; Shift/Option+Enter retains native newlines.
struct ShotDescriptionTextEditor: NSViewRepresentable {
    @Binding var text: String
    let identifier: String
    let label: String
    var focusToken: UUID? = nil
    let commit: () -> Void
    let cancel: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = ShotDescriptionEditorScrollView()
        scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
        scroll.borderType = .bezelBorder; scroll.drawsBackground = true
        scroll.backgroundColor = .textBackgroundColor
        let editor = ShotDescriptionNativeTextView(frame: .init(x: 0, y: 0, width: 1, height: 1))
        editor.isRichText = false; editor.importsGraphics = false; editor.allowsUndo = true
        editor.isEditable = context.environment.isEnabled; editor.isSelectable = true
        editor.font = .systemFont(ofSize: 13); editor.textColor = .labelColor; editor.backgroundColor = .textBackgroundColor
        editor.isVerticallyResizable = true; editor.isHorizontallyResizable = false
        editor.minSize = .zero; editor.maxSize = .init(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        editor.autoresizingMask = [.width]; editor.textContainerInset = .init(width: 7, height: 7)
        editor.textContainer?.widthTracksTextView = true
        editor.textContainer?.containerSize = .init(width: 0, height: CGFloat.greatestFiniteMagnitude)
        editor.string = text; editor.delegate = context.coordinator
        editor.commit = commit; editor.cancel = cancel
        editor.focusToken = focusToken
        editor.setAccessibilityIdentifier(identifier); editor.setAccessibilityLabel(label)
        scroll.documentView = editor
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let modelChanged = context.coordinator.modelText != text
        context.coordinator.parent = self; context.coordinator.modelText = text
        guard let editor = scroll.documentView as? ShotDescriptionNativeTextView else { return }
        editor.isEditable = context.environment.isEnabled
        editor.commit = commit; editor.cancel = cancel
        editor.focusToken = focusToken
        if modelChanged && editor.string != text {
            editor.string = text
            editor.setSelectedRange(.init(location: min((text as NSString).length, editor.selectedRange().location), length: 0))
        }
    }
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ShotDescriptionTextEditor
        var modelText: String
        init(_ parent: ShotDescriptionTextEditor) { self.parent = parent; modelText = parent.text }
        func textDidChange(_ notification: Notification) {
            if let editor = notification.object as? NSTextView { parent.text = editor.string; modelText = editor.string }
        }
    }
}

final class ShotDescriptionNativeTextView: NSTextView {
    var commit: (() -> Void)?
    var cancel: (() -> Void)?
    var focusToken: UUID? { didSet { if focusToken != oldValue { requestFocus() } } }
    private var appliedFocusToken: UUID?
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); requestFocus() }
    private func requestFocus() {
        guard let token = focusToken, token != appliedFocusToken else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.focusToken == token, let window = self.window, window.isVisible, self.isEditable else { return }
            if window.makeFirstResponder(self) { self.appliedFocusToken = token; self.selectAll(nil) }
        }
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { cancel?(); return }
        if event.keyCode == 36 || event.keyCode == 76 {
            if event.modifierFlags.intersection([.shift, .option]).isEmpty { commit?() }
            else { insertNewline(nil) }
            return
        }
        super.keyDown(with: event)
    }
}

private final class ShotDescriptionEditorScrollView: NSScrollView {
    override func tile() {
        super.tile()
        guard let editor = documentView as? NSTextView else { return }
        let width = max(1, contentSize.width), height = max(1, contentSize.height)
        editor.minSize = .init(width: 0, height: height)
        if editor.frame.width != width || editor.frame.height < height {
            editor.setFrameSize(.init(width: width, height: max(height, editor.frame.height)))
        }
    }
}
