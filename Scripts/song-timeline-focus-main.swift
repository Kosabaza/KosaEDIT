import Foundation
import AppKit
import SwiftUI
import Vision

@main @MainActor enum SongTimelineFocusedRegression {
    static func main() {
        setbuf(stdout, nil)
        guard let namespace = Bundle.main.bundleIdentifier, namespace.hasPrefix("pl.kosa.KosaEdit.tests.UserInterface.") else { exit(2) }
        defer { UserDefaults.standard.removePersistentDomain(forName: namespace) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["KOSA_INTERFACE_OUTPUT_DIRECTORY"] ?? "docs/qa/2026-10-14-v0.9.5/song-timeline/focused-images", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var checks = 0, failures = 0
        func check(_ name: String, _ pass: Bool) {
            checks += 1; if !pass { failures += 1 }; print((pass ? "PASS " : "FAIL ") + name)
        }
        func rasterText(_ view: NSView) -> String {
            guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return "" }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            guard let source = bitmap.cgImage else { return "" }
            let context = CGContext(data: nil, width: source.width * 3, height: source.height * 3,
                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.interpolationQuality = .high
            context?.draw(source, in: .init(x: 0, y: 0, width: source.width * 3, height: source.height * 3))
            let request = VNRecognizeTextRequest(); request.recognitionLevel = .accurate; request.recognitionLanguages = ["en-US"]; request.usesLanguageCorrection = false
            try? VNImageRequestHandler(cgImage: context?.makeImage() ?? source).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
        }
        runSongTimelineInterfaceRegression(store: AppStore(initialProject: .demo()), check: check, folder: folder, renderedText: rasterText)
        print("Song timeline native regressions: \(checks - failures) passed, \(failures) failed")
        if failures > 0 { exit(1) }
    }
}
