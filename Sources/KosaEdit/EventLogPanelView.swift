import SwiftUI

/// An independent dock panel, so a long log never reduces inspector form space.
struct EventLogPanelView: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                if store.logs.isEmpty { Text(store.tr("No events yet")).foregroundStyle(Theme.muted) }
                ForEach(store.logs) { event in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(event.date, style: .time).foregroundStyle(Theme.muted).font(.system(size: 9, design: .monospaced))
                        Text(event.text).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
        }.frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity).background(Theme.panel)
    }
}
