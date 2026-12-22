import AppKit
import KosaCore

enum ShotDescriptionWorkspaceMode: String, CaseIterable, Identifiable {
    case queue, sequential, batch, favorites, composer
    var id: String { rawValue }
}

/// The native timeline can request an anchored palette without depending on its
/// SwiftUI implementation. Isolated keyboard fixtures leave the presenter unset.
@MainActor enum ShotDescriptionUIActions {
    static var presentPalette: ((AppStore, UUID, UUID, NSView, CGRect?) -> Bool)?

    @discardableResult static func quickDescription(store: AppStore, shotID: UUID? = nil,
                                                   sceneID: UUID? = nil, anchor: NSView? = nil) -> Bool {
        guard store.canEdit, !store.projectDocumentActivity.isBusy,
              let id = shotID ?? store.selectedShotID,
              let owner = store.project.scenes.first(where: { scene in
                  (sceneID == nil || scene.id == sceneID) && scene.shots.contains(where: { $0.id == id })
              }), let shot = owner.shots.first(where: { $0.id == id }) else { return false }
        store.selectTimelineShot(shot, sceneID: owner.id)
        let window = anchor?.window ?? NSApp.keyWindow
        let shotIdentifier = "timeline-shot-\(id.uuidString)-body"
        func find(_ view: NSView) -> NSView? {
            if view.accessibilityIdentifier() == shotIdentifier { return view }
            for child in view.subviews { if let result = find(child) { return result } }
            return nil
        }
        let target = window?.contentView.flatMap(find) ?? anchor ?? window?.contentView
        if let target, presentPalette?(store, id, owner.id, target, nil) == true { return true }
        store.openDescriptionWorkspace(.sequential)
        return true
    }
}

@MainActor extension AppStore {
    /// A slot can be reused by different cameras. A mixed selection is applied
    /// atomically only when every shot resolves to the same favorite.
    @discardableResult func applyDescriptionFavoriteSlot(_ slot: Int) -> Bool {
        guard (1...9).contains(slot), canEdit, !projectDocumentActivity.isBusy else { return false }
        let targets = shotDescriptionTargets()
        guard !targets.isEmpty else { return false }
        let favorites = project.shotDescriptionWorkspace.favorites.filter { $0.shortcutSlot == slot }
        let matches = targets.map { target in
            favorites.filter { $0.appliesToAllCameras || $0.cameraIDs.contains(target.sourceID) }
        }
        guard matches.allSatisfy({ $0.count == 1 }),
              let favorite = matches.first?.first,
              matches.allSatisfy({ $0.first?.id == favorite.id }) else {
            errorMessage = tr("Choose one camera's shots or assign a shared favorite to this shortcut slot.")
            return false
        }
        return applyFavoriteDescription(favorite.id, to: targets, expectedProjectID: project.id,
                                        expectedDocumentSessionID: documentSessionID)
    }
}
