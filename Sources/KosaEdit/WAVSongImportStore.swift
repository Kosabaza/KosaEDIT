import Foundation
import KosaCore

@MainActor extension AppStore {
    @discardableResult func importWAVSongs(_ requests: [WAVSongImportRequest], projectID: UUID) throws -> [UUID] {
        guard project.id == projectID, canEdit, !recording, !projectDocumentActivity.isBusy else {
            throw ProjectIOError.invalid("The project changed or editing is locked. Reopen the WAV importer.")
        }
        guard requests.count <= 128 else { throw ProjectIOError.invalid("Import up to 128 LTC WAV files at a time.") }
        // The planner orders this batch by its final timecodes; appending
        // preserves the current manual arrangement of all existing songs.
        let additions = try WAVSongImport.prepare(requests: requests, project: project)
        mutate { $0.scenes.append(contentsOf: additions) }
        setlistEditingSceneID = additions.first?.id
        if sceneID == nil, let first = additions.first { selectScene(first.id, seekToStart: false) }
        return additions.map(\.id)
    }
}
