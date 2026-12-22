import SwiftUI
import KosaCore

/// Composer inside an unsaved shot editor. It only changes that editor's local
/// binding, so using it cannot commit or discard the rest of the shot draft.
struct ShotDescriptionDraftComposer: View {
    let banks: ShotDescriptionComposerBanks
    let translate: (String) -> String
    let apply: (String) -> Bool
    let cancel: () -> Void
    let back: () -> Void
    @State private var subject = ""
    @State private var size = ""
    @State private var movement = ""
    @State private var additionalNotes = ""
    @State private var text: String
    @State private var message = ""

    init(banks: ShotDescriptionComposerBanks, currentText: String, translate: @escaping (String) -> String,
         apply: @escaping (String) -> Bool, cancel: @escaping () -> Void, back: @escaping () -> Void) {
        self.banks = banks; self.translate = translate; self.apply = apply; self.cancel = cancel; self.back = back
        _text = State(initialValue: currentText)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Button(action: back) { Image(systemName: "chevron.left") }; Text(translate("Description composer")).font(.headline); Spacer() }
            Text(translate("Build a description from reusable phrases, then edit the result freely.")).font(.caption).foregroundStyle(Theme.muted)
            field("Subject", text: $subject, values: banks.subjects)
            field("Shot size", text: $size, values: banks.sizes)
            field("Movement", text: $movement, values: banks.movements)
            field("Additional notes", text: $additionalNotes, values: banks.notes)
            Button(translate("Compose description")) { text = ShotDescriptionComposerBanks.compose(subject: subject, size: size, movement: movement, notes: additionalNotes) }
            TextEditor(text: $text).font(.system(size: 14)).scrollContentBackground(.hidden).padding(7)
                .background(Theme.inset, in: RoundedRectangle(cornerRadius: 6)).frame(minHeight: 150)
            if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.orange) }
            Text(translate("The description is copied into this shot draft. Save the shot to commit all changes."))
                .font(.caption).foregroundStyle(Theme.muted)
            HStack {
                Button(translate("Cancel"), action: cancel)
                Spacer()
                Button(translate("Use description")) {
                    if !apply(text) { message = translate("A shot or project changed, or editing is locked. Reload the shot or selection before applying.") }
                }.buttonStyle(.borderedProminent)
            }
        }.padding(16).frame(width: 460, height: 580).background(Theme.background)
    }
    private func field(_ label: String, text: Binding<String>, values: [String]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(translate(label)).font(.caption).foregroundStyle(Theme.muted)
            HStack {
                TextField(translate(label), text: text).textFieldStyle(.roundedBorder)
                Menu { ForEach(Array(values.enumerated()), id: \.offset) { _, value in Button(value) { text.wrappedValue = value } } }
                    label: { Image(systemName: "list.bullet") }.menuStyle(.borderlessButton).fixedSize()
            }
        }
    }
}
