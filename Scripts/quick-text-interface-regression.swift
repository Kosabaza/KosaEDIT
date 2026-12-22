import AppKit
import SwiftUI

@MainActor func runQuickTextInterfaceRegressions(store: AppStore, check: (String, Bool) -> Void) {
    final class Draft { var text = "Initial shot title"; var committed = "Initial shot title"; var commits = 0; var cancels = 0 }
    func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    for multiline in [false, true] {
        let draft = Draft()
        let editor = ShotQuickNativeEditor(text: .init(get: { draft.text }, set: { draft.text = $0 }), multiline: multiline,
            label: multiline ? "Shot notes" : "Shot title", commit: { draft.committed = draft.text; draft.commits += 1 }, cancel: { draft.cancels += 1 })
        let host = NSHostingView(rootView: editor.environmentObject(store).frame(width: 450, height: multiline ? 100 : 32))
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 450, height: 120), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.contentView = nil; window.close() }
        for _ in 0..<4 { host.layoutSubtreeIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
        guard let field = descendants(host).compactMap({ $0 as? NSTextField }).first(where: { $0.accessibilityIdentifier() == "shot-quick-text-editor" }),
              let delegate = field.delegate as? ShotQuickNativeEditor.Coordinator else {
            check("quick text native editor exists for multiline=\(multiline)", false); continue
        }
        let text = field.currentEditor() as? NSTextView ?? NSTextView()
        check("quick text input has native editing and correct line mode multiline=\(multiline)", field.isEditable && field.isSelectable && field.usesSingleLineMode == !multiline)
        field.stringValue = "J K L · Łódź"; text.string = field.stringValue
        delegate.controlTextDidChange(.init(name: NSControl.textDidChangeNotification, object: field))
        check("quick text draft preserves letters and Unicode without committing multiline=\(multiline)", draft.text == "J K L · Łódź" && draft.committed == "Initial shot title" && draft.commits == 0)
        let consumed = delegate.control(field, textView: text, doCommandBy: #selector(NSResponder.insertNewline(_:)))
        check("native Enter commits text and consumes the default sheet action multiline=\(multiline)", consumed && draft.committed == "J K L · Łódź" && draft.commits == 1)
        text.string = "Discarded text"
        let cancelled = delegate.control(field, textView: text, doCommandBy: #selector(NSResponder.cancelOperation(_:)))
        check("native Escape cancels without committing a replacement multiline=\(multiline)", cancelled && draft.cancels == 1 && draft.commits == 1 && draft.committed == "J K L · Łódź")
    }
}
