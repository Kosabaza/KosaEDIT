import Foundation
import Testing
@testable import KosaCore

@Suite struct ProjectConfigurationTests {
    private let configuration: [String: ProjectConfigurationValue] = [
        "version": .number(1),
        "language": .string("pl"),
        "ltc": .object(["deviceID": .number(Double(UInt32.max)), "channel": .number(1), "follow": .bool(false)]),
        "network": .object(["port": .number(8088), "enabled": .bool(true), "token": .string("project-token")]),
        "workspace": .object(["leftWidth": .number(243.5), "panels": .array([.string("sources"), .string("timeline"), .null])]),
        "optional": .null
    ]

    @Test func legacyProjectWithoutApplicationSettingsKeepsSchemaOneAndRouting() throws {
        let original = ShowProject.demo()
        let data = try JSONEncoder().encode(original)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["applicationSettings"] == nil)
        let decoded = try JSONDecoder().decode(ShowProject.self, from: data)
        #expect(decoded == original)
        #expect(decoded.schemaVersion == 1 && decoded.applicationSettings == nil)
        #expect(ProjectIO.validate(decoded) == ProjectIO.validate(original))
    }

    @Test func nullAndEmptyApplicationSettingsDecodeWithoutChangingLegacyData() throws {
        let original = ShowProject.demo()
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        json["applicationSettings"] = NSNull()
        let null = try JSONDecoder().decode(ShowProject.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(null == original && null.applicationSettings == nil)
        json["applicationSettings"] = [String: Any]()
        let empty = try JSONDecoder().decode(ShowProject.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(empty.applicationSettings == [:] && empty.sources == original.sources && empty.scenes == original.scenes)
    }

    @Test func decodeDistinguishesBooleansFromZeroAndOneNumbers() throws {
        let data = Data(#"{"on":true,"off":false,"zero":0,"one":1,"text":"1","nothing":null}"#.utf8)
        let value = try JSONDecoder().decode(ProjectConfigurationValue.self, from: data)
        #expect(value == .object(["on": .bool(true), "off": .bool(false), "zero": .number(0), "one": .number(1), "text": .string("1"), "nothing": .null]))
    }

    @Test func nestedConfigurationUsesNaturalJSONAndRoundTripsWithoutEnumTags() throws {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(configuration)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["version"] as? Double == 1)
        #expect(json["language"] as? String == "pl")
        #expect(json["optional"] is NSNull)
        let ltc = try #require(json["ltc"] as? [String: Any])
        #expect(ltc["deviceID"] as? Double == Double(UInt32.max))
        #expect(ltc["follow"] as? Bool == false)
        #expect(json["object"] == nil && json["number"] == nil && ltc["bool"] == nil)
        #expect(try JSONDecoder().decode([String: ProjectConfigurationValue].self, from: data) == configuration)
        #expect(String(data: try encoder.encode(ProjectConfigurationValue.number(2)), encoding: .utf8) == "2")
        #expect(String(data: try encoder.encode(ProjectConfigurationValue.bool(true)), encoding: .utf8) == "true")
    }

    @Test func configuredProjectPreservesInputIDsAndAllProgramPreviewAuxCommands() throws {
        var original = ShowProject.demo()
        original.sources[0].inputID = UInt64.max - 1
        original.scenes[0].shots = [
            .init(sourceID: 1, startFrame: 90_000, durationFrames: 100, route: .init(kind: .program, index: 1), alternativeSourceID: 2),
            .init(sourceID: 2, startFrame: 90_000, durationFrames: 100, route: .init(kind: .preview, index: 1)),
            .init(sourceID: 3, startFrame: 90_000, durationFrames: 100, route: .init(kind: .aux, index: 2))
        ]
        var configured = original; configured.applicationSettings = configuration
        let decoded = try JSONDecoder().decode(ShowProject.self, from: JSONEncoder().encode(configured))
        #expect(decoded == configured && decoded.schemaVersion == 1)
        #expect(decoded.sources == original.sources && decoded.sources[0].inputID == UInt64.max - 1)
        #expect(decoded.scenes == original.scenes && decoded.settings == original.settings)
        #expect(ProjectIO.validate(decoded) == ProjectIO.validate(original))
        let oldEngine = TimelineEngine(project: original), configuredEngine = TimelineEngine(project: decoded)
        let oldOutputs = oldEngine.arm(at: 90_000), configuredOutputs = configuredEngine.arm(at: 90_000)
        #expect(oldOutputs.count == 3 && oldOutputs == configuredOutputs)
        #expect(oldEngine.tick(frame: 90_025) == configuredEngine.tick(frame: 90_025))
    }

    @Test(arguments: [Double.nan, Double.infinity, -Double.infinity])
    func nonfiniteConfigurationNumbersCannotBeEncodedEvenWithPermissiveEncoder(_ value: Double) {
        let encoder = JSONEncoder()
        encoder.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        #expect(throws: EncodingError.self) { try encoder.encode(ProjectConfigurationValue.number(value)) }
        #expect(throws: EncodingError.self) { try encoder.encode(ProjectConfigurationValue.object(["nested": .array([.number(value)])])) }
    }

    @Test func projectSaveAndLoadRetainConfigurationAndLeaveExistingFileUntouchedOnInvalidNumbers() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("KosaEdit-configuration-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("show.kosaedit")
        var project = ShowProject.demo(); project.applicationSettings = configuration
        try ProjectIO.save(project, to: file)
        #expect(try ProjectIO.load(from: file) == project)
        let saved = try Data(contentsOf: file)
        project.applicationSettings?["invalid"] = .number(.nan)
        #expect(throws: EncodingError.self) { try ProjectIO.save(project, to: file) }
        #expect(try Data(contentsOf: file) == saved)
    }
}
