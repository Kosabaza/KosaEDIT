import Foundation

/// Resolves a physical switcher input independently of project camera numbering.
/// Internal switcher sources are ordinary CameraSource entries once recorded.
public struct RehearsalSourceResolution: Equatable, Sendable {
    public let source: CameraSource
    public let isNew: Bool
}

public enum RehearsalRecordingSource {
    public static func resolve(inputID: UInt64, descriptor: ATEMInput?, sources: [CameraSource]) -> RehearsalSourceResolution? {
        // An operator's label and REC default always take precedence over SDK
        // metadata; another output must never create a duplicate input mapping.
        if let source = sources.first(where: { $0.inputID == inputID }) {
            return .init(source: source, isNew: false)
        }
        guard let descriptor, descriptor.id == inputID else { return nil }
        let occupied = Set(sources.map(\.id))
        var id = 1
        while occupied.contains(id) {
            guard id < Int(Int32.max) else { return nil }
            id += 1
        }
        let name = [descriptor.name, descriptor.shortName].compactMap { proposed -> String? in
            guard let normalized = try? SourceEditing.normalizedName(proposed) else { return nil }
            let bounded = String(normalized.prefix(256))
            return bounded.utf8.count <= SourceEditing.maximumDefaultShotTitleBytes ? bounded : nil
        }.first ?? "Input \(inputID)"
        return .init(source: .init(id: id, inputID: inputID, name: name), isNew: true)
    }
}
