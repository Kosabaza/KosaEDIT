import Foundation

enum ProjectDocumentActivity: String {
    case idle, opening, saving, opened, saved, failed
    var isBusy: Bool { self == .opening || self == .saving }
}

extension AppStore {
    var documentDisplayName: String { documentURL?.lastPathComponent ?? tr("Unsaved project") }
    var documentSummary: String {
        "\(project.scenes.count) \(tr("songs")) · \(project.sources.count) \(tr("cameras")) · \(project.scenes.reduce(0) { $0 + $1.shots.count }) \(tr("shots"))"
    }
    func updateDocumentWindow() {
        mainWindow?.title = "KosaEdit · \(project.name) · \(documentDisplayName)"
        mainWindow?.representedURL = documentURL
        mainWindow?.isDocumentEdited = dirty
    }
}
