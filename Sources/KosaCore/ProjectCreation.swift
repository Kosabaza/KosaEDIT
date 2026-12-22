import Foundation

public extension ShowProject {
    /// A fresh production project has camera labels and no demo timeline.
    static func blank(name: String = "Untitled show", frameRate: FrameRate = .fps25) -> ShowProject {
        let colors = ["#52B7F3", "#BB8EF5", "#F4B95B", "#57D1A4", "#EF8399", "#67D4DF", "#ED9A67", "#939EF8", "#BAD76D", "#D894DD"]
        return ShowProject(name: name, frameRate: frameRate, sources: (1...10).map {
            CameraSource(id: $0, inputID: UInt64($0), name: "Camera \($0)", colorHex: colors[$0 - 1])
        }, scenes: [])
    }
}
