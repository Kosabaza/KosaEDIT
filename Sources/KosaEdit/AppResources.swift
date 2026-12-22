import Foundation

enum AppResources {
    static func url(_ name: String, extension ext: String) -> URL? {
        let bundleName = "KosaEdit_KosaEdit.bundle"
        let candidates = [
            Bundle.main.resourceURL?.appendingPathComponent(bundleName),
            Bundle.main.bundleURL.appendingPathComponent(bundleName),
            Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent(bundleName)
        ].compactMap { $0 }
        for candidate in candidates {
            if let bundle = Bundle(url: candidate), let url = bundle.url(forResource: name, withExtension: ext, subdirectory: "Resources") { return url }
        }
        return nil
    }
}
