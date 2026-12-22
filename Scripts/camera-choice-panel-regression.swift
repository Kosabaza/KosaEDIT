import Foundation
import AppKit
import SwiftUI

@MainActor private extension CameraChoicePanelHost.Coordinator {
    func showTestRequests() { displayedIDs = visibleRequests.map(\.id) }
    var testVisibleRequests: [CameraChoiceRequest] { visibleRequests }
    var testDismissedCount: Int { dismissedIDs.count }
    var testOwnerObserverCount: Int { ownerObservers.count }
}
@MainActor private extension AppStore {
    var testCameraDecisions: [(UUID, Int, UUID)] { conductor.choices }
}

@main @MainActor enum CameraChoicePanelRegression {
    static func main() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        var checks = 0, failures = 0
        func check(_ label: String, _ value: @autoclosure () -> Bool) {
            checks += 1
            if value() { print("PASS " + label) } else { failures += 1; print("FAIL " + label) }
        }
        let store = AppStore(initialProject: .demo())
        store.project = .init(sources: [.init(id: 1, inputID: 1, name: "Sony FX6 · planned camera with a long descriptive name"),
            .init(id: 2, inputID: 2, name: "Sony FX6 · alternative camera with a long descriptive name")],
            scenes: [.init(name: "Rehearsal", startFrame: 0, durationFrames: 2000)])
        store.automationState = "Armed"; store.frame = 875
        store.cameraChoices = (0..<4).map { index in
            let shot = Shot(sourceID: 1, startFrame: 1000, durationFrames: 100, transition: .mix,
                route: .init(index: index), title: "A detailed shot title for selecting the best camera before the mix", alternativeSourceID: 2)
            return CameraChoiceRequest(projectID: store.project.id, sceneID: store.project.scenes[0].id, shot: shot, showFrame: 1000)
        }
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap { descendants($0) } }
        let output = URL(fileURLWithPath: "build/camera-choice-tests", isDirectory: true)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for language in ["pl", "en"] {
            store.language = language; store.loadTranslations()
            // Language and fixture selection are project-owned settings. Flush
            // their deferred persistence before comparing the whole project
            // across a camera decision; do not mistake configuration capture
            // for a camera-choice mutation.
            store.persistProjectConfiguration(markDirty: false)
            let original = store.project
            for size in [CGSize(width: 440, height: 520), CGSize(width: 760, height: 640)] {
                let host = NSHostingView(rootView: CameraChoicePromptView().environmentObject(store)
                    .preferredColorScheme(.dark).environment(\.locale, Locale(identifier: language)))
                host.sizingOptions = []; host.frame.size = size
                let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false; window.contentView = host
                for _ in 0..<4 { host.layoutSubtreeIfNeeded(); window.displayIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.025)) }
                let label = "choice \(Int(size.width))×\(Int(size.height)) \(language)"
                check(label + " keeps its assigned extent", host.frame.size == size)
                check(label + " never opens a user window", !window.isVisible)
                let scrolls = descendants(host).compactMap { $0 as? NSScrollView }
                check(label + " provides scrolling for all four M/E decisions", !scrolls.isEmpty)
                func render(_ suffix: String) {
                    if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                        host.cacheDisplay(in: host.bounds, to: bitmap)
                        if let data = bitmap.representation(using: .png, properties: [:]) {
                            try? data.write(to: output.appendingPathComponent("choice-\(Int(size.width))-\(language)-\(suffix).png"))
                        }
                    }
                }
                render("top")
                if let scroll = scrolls.first, let document = scroll.documentView {
                    check(label + " content stays within panel width", document.frame.width <= scroll.contentView.bounds.width + 1)
                    scroll.contentView.scroll(to: .init(x: 0, y: max(0, document.frame.height - scroll.contentView.bounds.height)))
                    scroll.reflectScrolledClipView(scroll.contentView)
                    check(label + " reaches the final camera buttons", scroll.documentVisibleRect.maxY >= document.frame.height - 1)
                }
                render("bottom")
                let request = store.cameraChoices[0]
                store.chooseCamera(request, sourceID: request.alternativeSourceID)
                check(label + " camera decision does not mutate project", store.project == original)
                window.contentView = nil; window.close()
            }
        }
        let coordinator = CameraChoicePanelHost.Coordinator(store: store)
        let owner = NSWindow(contentRect: .init(x: 0, y: 0, width: 560, height: 560), styleMask: .borderless, backing: .buffered, defer: false)
        owner.isReleasedWhenClosed = false
        coordinator.attachOwner(owner)
        check("owner visibility notifications are registered", coordinator.testOwnerObserverCount == 3)
        coordinator.showTestRequests()
        let originalRequests = store.cameraChoices, before = store.testCameraDecisions.count
        check("closing permits native window closure", coordinator.windowShouldClose(owner))
        check("closing chooses every displayed planned camera", store.testCameraDecisions.count == before + originalRequests.count && store.testCameraDecisions.suffix(originalRequests.count).allSatisfy { $0.1 == 1 })
        coordinator.refresh()
        check("log refresh cannot reopen unchanged dismissed nonces", coordinator.testVisibleRequests.isEmpty)
        let old = originalRequests[0]
        let nextPassShot = Shot(id: old.shotID, sourceID: 1, startFrame: old.startFrame, durationFrames: 100, alternativeSourceID: 2)
        let fresh = CameraChoiceRequest(projectID: store.project.id, sceneID: old.sceneID, shot: nextPassShot, showFrame: old.showFrame)
        store.cameraChoices.append(fresh)
        coordinator.refresh()
        check("fresh request remains visible alongside pending closed requests", coordinator.testVisibleRequests.map(\.id) == [fresh.id])
        store.cameraChoices = [fresh]; coordinator.refresh()
        check("retired dismissed nonces are released", coordinator.testDismissedCount == 0 && coordinator.testVisibleRequests.map(\.id) == [fresh.id])
        coordinator.attachOwner(nil)
        check("detaching editor releases all owner notifications", coordinator.testOwnerObserverCount == 0 && coordinator.owner == nil && !owner.isVisible)
        owner.close()
        print("Camera choice panel regression: \(checks - failures) passed, \(failures) failed")
        if failures > 0 { exit(1) }
    }
}
