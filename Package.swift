// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KosaEdit",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "KosaEdit", targets: ["KosaEdit"]), .library(name: "KosaCore", targets: ["KosaCore"])],
    targets: [
        .target(name: "KosaCore"),
        .target(name: "CATEM", publicHeadersPath: "include", linkerSettings: [.linkedFramework("CoreFoundation")]),
        .target(name: "CDeckLink", publicHeadersPath: "include", linkerSettings: [.linkedFramework("CoreFoundation")]),
        .target(name: "KosaHardware", dependencies: ["KosaCore", "CATEM", "CDeckLink"], linkerSettings: [.linkedFramework("AVFoundation"), .linkedFramework("CoreAudio"), .linkedFramework("CoreMIDI"), .linkedFramework("CoreGraphics")]),
        .executableTarget(name: "KosaEdit", dependencies: ["KosaCore", "KosaHardware"], resources: [.copy("Resources")], linkerSettings: [.linkedFramework("SwiftUI"), .linkedFramework("AppKit"), .linkedFramework("Network")]),
        .testTarget(name: "KosaCoreTests", dependencies: ["KosaCore", "KosaHardware"])
    ],
    swiftLanguageModes: [.v5],
    cxxLanguageStandard: .cxx17
)
