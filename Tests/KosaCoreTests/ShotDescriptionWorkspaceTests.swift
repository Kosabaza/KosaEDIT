import Foundation
import Testing
@testable import KosaCore

@Suite struct ShotDescriptionWorkspaceTests {
    private func project() -> ShowProject {
        .init(sources: [.init(id: 1, inputID: 1, name: "Wide"), .init(id: 2, inputID: 2, name: "Vocal")],
              scenes: [.init(name: "Song", startFrame: 100, durationFrames: 100, shots: [
                .init(sourceID: 1, startFrame: 100, durationFrames: 25, title: "New shot", notes: ""),
                .init(sourceID: 2, startFrame: 125, durationFrames: 25, title: "Chorus", notes: "Hold steady")
              ])])
    }
    @Test func legacyAndNullWorkspaceDecodeWithoutLosingExistingInstructions() throws {
        let original = project(), encoder = JSONEncoder()
        var object = try #require(JSONSerialization.jsonObject(with: encoder.encode(original)) as? [String: Any])
        for replacement in [Optional<Any>.none, Optional<Any>.some(NSNull())] {
            object["shotDescriptionWorkspace"] = replacement
            let restored = try JSONDecoder().decode(ShowProject.self, from: JSONSerialization.data(withJSONObject: object))
            #expect(restored.shotDescriptionWorkspace == .init())
            #expect(restored.scenes == original.scenes && restored.schemaVersion == 1)
        }
    }
    @Test func allWorkspaceFieldsRoundTripThroughProjectAndRecoveryData() throws {
        var value = project()
        value.shotDescriptionWorkspace = .init(
            favorites: [.init(name: "Vocals", text: "Close-up\nSlow push", cameraIDs: [2], appliesToAllCameras: false, shortcutSlot: 2)],
            recents: [.init(cameraID: 1, text: "Wide")],
            composer: .init(subjects: ["Singer"], sizes: ["Close"], movements: ["Push"], notes: ["Hold"]),
            reviewShotIDs: [value.scenes[0].shots[1].id])
        let decoded = try JSONDecoder().decode(ShowProject.self, from: JSONEncoder().encode(value))
        #expect(decoded == value)
        #expect(ProjectIO.validate(decoded).filter { $0.severity == .error }.isEmpty)
    }
    @Test func favoritesNormalizeTextScopeAndAllowSameSlotForDifferentCameras() throws {
        let first = ShotDescriptionFavorite(name: "  Vocal \n close  ", text: "  Close\r\n\tPush  ", cameraIDs: [1, 1], appliesToAllCameras: false, shortcutSlot: 1)
        let second = ShotDescriptionFavorite(name: "Wide", text: "Hold", cameraIDs: [2], appliesToAllCameras: false, shortcutSlot: 1)
        let result = try ShotDescriptionWorkspaceCatalog.validated(.init(favorites: [first, second]), cameraIDs: [1, 2], shotIDs: [])
        #expect(result.favorites[0].name == "Vocal close" && result.favorites[0].text == "Close\n\tPush" && result.favorites[0].cameraIDs == [1])
        #expect(result.favorites[0].applies(to: 1) && !result.favorites[0].applies(to: 2))
        #expect(try ShotDescriptionWorkspaceCatalog.validated(result, cameraIDs: [1, 2], shotIDs: []) == result)
    }
    @Test func favoriteSlotConflictsAreRejectedAcrossOverlappingAndGlobalScopes() {
        let first = ShotDescriptionFavorite(name: "First", text: "Hold", cameraIDs: [1], appliesToAllCameras: false, shortcutSlot: 1)
        for second in [ShotDescriptionFavorite(name: "Second", text: "Push", cameraIDs: [1], appliesToAllCameras: false, shortcutSlot: 1),
                       ShotDescriptionFavorite(name: "Global", text: "Push", shortcutSlot: 1)] {
            #expect(throws: ShotDescriptionWorkspaceError.duplicateShortcut) {
                try ShotDescriptionWorkspaceCatalog.validated(.init(favorites: [first, second]), cameraIDs: [1, 2], shotIDs: [])
            }
        }
        #expect(throws: ShotDescriptionWorkspaceError.duplicateShortcut) {
            try ShotDescriptionWorkspaceCatalog.validated(.init(favorites: [
                .init(name: "First global", text: "Hold", shortcutSlot: 1),
                .init(name: "Second global", text: "Push", shortcutSlot: 1)
            ]), cameraIDs: [], shotIDs: [])
        }
    }
    @Test func favoriteBoundsRejectOversizeInvalidTextIdentityCameraAndSlot() {
        let first = ShotDescriptionFavorite(name: "First", text: "Hold")
        let invalid: [(ShotDescriptionWorkspace, ShotDescriptionWorkspaceError)] = [
            (.init(favorites: [first, first]), .duplicateFavorite),
            (.init(favorites: [.init(name: "", text: "Hold")]), .invalidFavoriteName),
            (.init(favorites: [.init(name: "First", text: String(repeating: "x", count: 4097))]), .invalidDescription),
            (.init(favorites: [.init(name: "First", text: "Hold\u{0000}")]), .invalidDescription),
            (.init(favorites: [.init(name: "First", text: "Hold", cameraIDs: [999])]), .unknownCamera),
            (.init(favorites: [.init(name: "First", text: "Hold", shortcutSlot: 0)]), .invalidShortcut),
            (.init(favorites: (0..<129).map { .init(name: "\($0)", text: "Hold") }), .tooManyFavorites)
        ]
        for (workspace, error) in invalid {
            #expect(throws: error) { try ShotDescriptionWorkspaceCatalog.validated(workspace, cameraIDs: [1], shotIDs: []) }
        }
    }
    @Test func combiningUnicodeBytesCannotBypassTextBound() {
        let text = "a" + String(repeating: "\u{0301}", count: 32_768)
        #expect(text.count == 1 && text.utf8.count > 65_536)
        #expect(throws: ShotDescriptionWorkspaceError.invalidDescription) { try ShotDescriptionWorkspaceCatalog.normalizedDescription(text) }
    }
    @Test func recentsKeepMostRecentTwelvePerCameraWithStableIdentityAndGlobalBound() throws {
        var workspace = ShotDescriptionWorkspace()
        for index in 0..<20 { workspace = ShotDescriptionWorkspaceCatalog.remembering("Entry \(index)", cameraIDs: [1, 2], in: workspace) }
        let id = try #require(workspace.recents.first { $0.cameraID == 1 && $0.text == "Entry 15" }?.id)
        workspace = ShotDescriptionWorkspaceCatalog.remembering(" Entry 15 ", cameraIDs: [1], in: workspace)
        #expect(workspace.recents.count == 24 && workspace.recents[0].text == "Entry 15" && workspace.recents[0].id == id)
        #expect(workspace.recents.filter { $0.cameraID == 2 }.first?.text == "Entry 19")
        #expect(try ShotDescriptionWorkspaceCatalog.validated(workspace, cameraIDs: [1, 2], shotIDs: []) == workspace)
        for cameraID in 3..<100 { workspace = ShotDescriptionWorkspaceCatalog.remembering("Extra", cameraIDs: [cameraID], in: workspace) }
        #expect(workspace.recents.count <= ShotDescriptionWorkspaceCatalog.maximumRecents)
    }
    @Test func recentValidationDeduplicatesAndDoesNotChangeInternalParagraphs() throws {
        let recent = ShotDescriptionRecent(cameraID: 1, text: " Hold\r\n\tArtist ")
        let result = try ShotDescriptionWorkspaceCatalog.validated(.init(recents: [recent, recent]), cameraIDs: [1], shotIDs: [])
        #expect(result.recents.count == 1 && result.recents[0].id == recent.id && result.recents[0].text == "Hold\n\tArtist")
    }
    @Test func composerProducesOrdinaryEditableTextAndBanksAreBounded() throws {
        #expect(ShotDescriptionComposerBanks.compose(subject: " Singer ", size: "Close-up", movement: "Push", notes: " Hold to phrase end ") == "Singer · Close-up · Push · Hold to phrase end")
        #expect(ShotDescriptionComposerBanks.compose(subject: "", size: "Wide", movement: " ", notes: "") == "Wide")
        let value = try ShotDescriptionWorkspaceCatalog.validated(.init(composer: .init(subjects: [" Singer ", "Singer", ""], sizes: [], movements: [], notes: [])), cameraIDs: [], shotIDs: [])
        #expect(value.composer.subjects == ["Singer"])
        #expect(throws: ShotDescriptionWorkspaceError.tooManyPhrases) {
            try ShotDescriptionWorkspaceCatalog.validated(.init(composer: .init(subjects: (0..<129).map(String.init))), cameraIDs: [], shotIDs: [])
        }
        #expect(throws: ShotDescriptionWorkspaceError.invalidPhrase) {
            try ShotDescriptionWorkspaceCatalog.validated(.init(composer: .init(notes: [String(repeating: "x", count: 257)])), cameraIDs: [], shotIDs: [])
        }
    }
    @Test func reviewQueueUnionsReasonsAndDoesNotTreatDisabledShotsAsComplete() {
        var value = project()
        value.scenes[0].shots[0].enabled = false
        value.shotDescriptionWorkspace.reviewShotIDs = [value.scenes[0].shots[1].id]
        let queue = ShotDescriptionReview.queue(in: value)
        #expect(queue.count == 2 && queue[0].reasons == [.missingDescription, .genericTitle] && queue[1].reasons == [.flagged])
        #expect(ShotDescriptionReview.queue(in: value, cameraID: 2).map(\.id) == [value.scenes[0].shots[1].id])
        #expect(ShotDescriptionReview.queue(in: value, reasons: [.missingDescription]).count == 1)
        #expect(ShotDescriptionReview.queue(in: value, sceneID: UUID()).isEmpty)
    }
    @Test func cameraDefaultAndPolishWorkingNamesAreRecognized() {
        var shot = Shot(sourceID: 1, startFrame: 0, durationFrames: 1, title: "NOWE UJĘCIE", notes: "Ready")
        #expect(ShotDescriptionReview.reasons(for: shot, camera: nil, reviewShotIDs: []) == [.genericTitle])
        shot.title = "Wide"
        #expect(ShotDescriptionReview.reasons(for: shot, camera: .init(id: 1, inputID: 1, name: "Wide"), reviewShotIDs: []) == [.genericTitle])
        shot.title = "Chorus"
        #expect(ShotDescriptionReview.reasons(for: shot, camera: nil, reviewShotIDs: []).isEmpty)
    }
    @Test func deletingCameraClearsWorkspaceAssignmentsAndReferencesWithoutBroadeningScope() throws {
        var value = project(), workspace = ShotDescriptionWorkspace()
        workspace.favorites = [.init(name: "Camera 1", text: "Hold", cameraIDs: [1], appliesToAllCameras: false)]
        workspace.recents = [.init(cameraID: 1, text: "Wide"), .init(cameraID: 2, text: "Close")]
        workspace.reviewShotIDs = value.scenes[0].shots.map(\.id)
        value.shotDescriptionWorkspace = workspace
        let removed = try SourceEditing.removing(1, from: value, removeShots: true)
        #expect(removed.shotDescriptionWorkspace.favorites[0].cameraIDs.isEmpty && !removed.shotDescriptionWorkspace.favorites[0].appliesToAllCameras)
        #expect(removed.shotDescriptionWorkspace.recents.map(\.cameraID) == [2])
        #expect(removed.shotDescriptionWorkspace.reviewShotIDs == [value.scenes[0].shots[1].id])
        #expect(ProjectIO.validate(removed).filter { $0.severity == .error }.isEmpty)
    }
    @Test func pruningStaleReviewIDsIsStableAndOnlyRemovesMissingShots() throws {
        let id = UUID(), workspace = ShotDescriptionWorkspace(reviewShotIDs: [UUID(), id, id])
        let normalized = try ShotDescriptionWorkspaceCatalog.validated(workspace, cameraIDs: [], shotIDs: [id])
        #expect(normalized.reviewShotIDs == [id])
    }
}
