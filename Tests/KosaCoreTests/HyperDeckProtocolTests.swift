import Foundation
import Testing
@testable import KosaCore

@Suite struct HyperDeckProtocolTests {
    @Test func configurationDefaultsAndNormalizationNeverContainLiveState() throws {
        let defaults = try JSONDecoder().decode(HyperDeckConfiguration.self, from: Data("{}".utf8))
        #expect(try JSONDecoder().decode(HyperDeckConfiguration.self, from: Data("{\"chase\":{}}".utf8)).chase == .init())
        #expect(defaults.port == 9993); #expect(defaults.host.isEmpty); #expect(defaults.singleClip)
        var bad = HyperDeckConfiguration(host: " host.local ", port: -1, pollInterval: .nan, playbackSpeed: Int.max)
        bad.chase.offsetFrames = Int64.max
        #expect(bad.normalized.host == "host.local"); #expect(bad.normalized.port == 9993)
        #expect(bad.normalized.pollInterval == 0.5); #expect(bad.normalized.playbackSpeed == 800)
        #expect(bad.normalized.chase.offsetFrames == 10_000_000)
        #expect(!HyperDeckConfiguration(host: "foo\nrecord").hasValidAddress)
        let encoded = try JSONEncoder().encode(defaults)
        #expect(try JSONDecoder().decode(HyperDeckConfiguration.self, from: encoded) == defaults)
        #expect(!String(data: encoded, encoding: .utf8)!.contains("chaseEnabled"))
    }
    @Test func fragmentedUTF8AndMultilineMessagesAreFramedWithoutMixingReplies() throws {
        let bytes = Data("500 connection info:\r\nmodel: HyperDeck Extreme\r\nprotocol version: 1.12\r\n\r\n200 ok\r\n508 transport info:\r\nstatus: record\r\ntimecode: 01:02:03:04\r\n\r\n205 clips info:\r\n1: Zażółć gęślą.mov 01:00:00:00 00:00:10:00\r\n\r\n".utf8)
        var framer = HyperDeckMessageFramer(); var messages: [HyperDeckMessage] = []
        for byte in bytes { messages += try framer.append(Data([byte])) }
        #expect(messages.map(\.code) == [500, 200, 508, 205])
        #expect(messages[0].fields["model"] == "HyperDeck Extreme")
        #expect(messages[1].lines.isEmpty)
        #expect(messages[2].isNotification); #expect(messages[2].fields["status"] == "record")
        #expect(HyperDeckClip.parse(messages[3].lines[0])?.name == "Zażółć gęślą.mov")
    }
    @Test func lfSingleErrorsAndSafetyLimits() throws {
        var parser = HyperDeckMessageFramer(maximumMessageBytes: 64)
        let result = try parser.append(Data("111 remote control disabled\n\n200 ok\n".utf8))
        #expect(result.count == 2); #expect(result[0].isFailure); #expect(!result[1].isNotification)
        #expect(throws: HyperDeckProtocolError.self) { _ = try parser.append(Data(repeating: 65, count: 65)) }
        var multiline = HyperDeckMessageFramer(maximumMessageBytes: 64)
        #expect(throws: HyperDeckProtocolError.self) { _ = try multiline.append(Data(("205 clips:\n" + String(repeating: "x\n", count: 100)).utf8)) }
        var invalid = HyperDeckMessageFramer()
        #expect(throws: HyperDeckProtocolError.self) { _ = try invalid.append(Data("oops\n".utf8)) }
        var utf8 = HyperDeckMessageFramer()
        #expect(throws: HyperDeckProtocolError.self) { _ = try utf8.append(Data([255, 10])) }
    }
    @Test func commandSerializationRejectsInjectionAndOutOfRangeValues() throws {
        #expect(try HyperDeckCommand.play(speed: -800, loop: true).wire() == "play: speed: -800 loop: true single clip: true\r\n")
        #expect(try HyperDeckCommand.pause.wire() == "stop\r\n")
        #expect(try HyperDeckCommand.jogTimecode("-00:00:00:01").wire() == "jog: timecode: -00:00:00:01\r\n")
        #expect(try HyperDeckCommand.record(name: "Concert take 2").wire() == "record: name: Concert take 2\r\n")
        #expect(try HyperDeckCommand.stepFrames(1).wire() == "goto: timeline: +1\r\n")
        #expect(try HyperDeckCommand.gotoClipFrame(clipID: 2, frame: 41).wire() == "goto: clip id: 2 clip: 41\r\n")
        #expect(throws: HyperDeckProtocolError.self) { _ = try HyperDeckCommand.record(name: "test\r\nformat").wire() }
        #expect(throws: HyperDeckProtocolError.self) { _ = try HyperDeckCommand.record(name: "speed: 900").wire() }
        #expect(throws: HyperDeckProtocolError.self) { _ = try HyperDeckCommand.gotoClip(0).wire() }
        #expect(throws: HyperDeckProtocolError.self) { _ = try HyperDeckCommand.gotoTimecode("01:99:00:00").wire() }
        #expect(throws: HyperDeckProtocolError.self) { _ = try HyperDeckCommand.play(speed: 50_000).wire() }
        #expect(throws: HyperDeckProtocolError.self) { _ = try HyperDeckCommand.stepFrames(Int.min).wire() }
    }
    @Test func xmlCapabilitiesRestrictCommandsAndParameters() throws {
        let xml = "<commands><command name=\"play\"><parameter name=\"speed\"/><parameter name=\"loop\"/><parameter name=\"single clip\"/></command><command name=\"stop\"/><command name=\"goto\"><parameter name=\"clip id\"/></command></commands>"
        let caps = try #require(HyperDeckCapabilities.parse(xml: xml))
        #expect(caps.supports(.play())); #expect(caps.supports(.pause)); #expect(caps.supports(.gotoClip(1)))
        #expect(!caps.supports(.gotoClipFrame(clipID: 1, frame: 0))); #expect(!caps.supports(.record(name: "")))
        #expect(HyperDeckCapabilities.parse(xml: "<commands>") == nil)
        #expect(HyperDeckCapabilities.parse(xml: "<commands/>") == nil)
    }
    @Test func clipsKeepSpacedNamesAndAcceptVersionTwoWithoutGuessingIDs() {
        let first = HyperDeckClip.parse("23: Band song 01.mov 10:00:00:00 00:05:00:00")
        #expect(first?.id == 23); #expect(first?.name == "Band song 01.mov"); #expect(first?.duration == "00:05:00:00")
        let second = HyperDeckClip.parse("4: 01:00:00:00 00:03:00:00 00:00:00:00 00:02:59:24 folder/My song.mov")
        #expect(second?.name == "folder/My song.mov"); #expect(second?.startTimecode == "01:00:00:00")
        #expect(HyperDeckClip.parse("clip count: 10") == nil)
        #expect(HyperDeckClip.parse("0: bad 00:00:00:00 00:00:00:01") == nil)
    }
    @Test func videoRateParsingUsesFramesForInterlacedFormats() {
        var deck = HyperDeckSnapshot()
        deck.videoFormat = "1080i50"; #expect(deck.videoFrameRate == 25)
        deck.videoFormat = "2160p5994"; #expect(abs((deck.videoFrameRate ?? 0) - 60_000.0 / 1001) < 0.0001)
        deck.videoFormat = "2160p29.97"; #expect(abs((deck.videoFrameRate ?? 0) - 30_000.0 / 1001) < 0.0001)
        deck.videoFormat = "1080p25"; #expect(deck.videoFrameRate == 25)
        deck.videoFormat = "unknown"; #expect(deck.videoFrameRate == nil)
    }
    @Test func onlyConfirmedTransportStateIndicatesRecording() {
        var snapshot = HyperDeckSnapshot()
        snapshot.apply(.init(code: 200, text: "ok")); #expect(!snapshot.isRecording)
        snapshot.apply(.init(code: 508, text: "transport info:", lines: ["status: record", "timecode: 01:00:00:04", "clip id: 3", "speed: 100"]))
        #expect(snapshot.isRecording); #expect(snapshot.clipID == 3); #expect(snapshot.timecode == "01:00:00:04")
        snapshot.apply(.init(code: 508, text: "transport info:", lines: ["status: stopped", "clip id: none"]))
        #expect(!snapshot.isRecording); #expect(snapshot.clipID == nil)
        snapshot.apply(.init(code: 510, text: "remote info:", lines: ["enabled: false", "override: true"]))
        #expect(snapshot.canControl)
        snapshot.apply(.init(code: 205, text: "clips info:", lines: ["1: Song.mov 01:00:00:00 00:03:00:00"]))
        #expect(snapshot.clips.count == 1)
        snapshot.apply(.init(code: 205, text: "clips info:", lines: ["clip count: 0"]))
        #expect(snapshot.clips.isEmpty)
    }
}

@Suite struct HyperDeckChaseTests {
    let session = UUID()
    func sample(_ frame: Int64, running: Bool = true, speed: Double = 1, at: Double = 10) -> HyperDeckTimelineSample {
        .init(frame: frame, rate: .fps25, running: running, speed: speed, sampledAt: at, documentSessionID: session)
    }
    @Test func initialAnchorAndOffsetThenStablePlaybackDoNotSeekEveryFrame() {
        var plan = HyperDeckChasePlanner()
        let configuration = HyperDeckChaseConfiguration(projectAnchorFrame: 1000, deckAnchorFrame: 500, offsetFrames: 3)
        #expect(plan.commands(sample: sample(1000), configuration: configuration, deckPosition: nil, now: 10) == [.gotoTimelineFrame(503), .play(speed: 100, loop: false, singleClip: false)])
        for frame in 1...100 {
            let timestamp = 10 + Double(frame) / 25
            #expect(plan.commands(sample: sample(1000 + Int64(frame), at: timestamp), configuration: configuration, deckPosition: 503 + Double(frame), now: timestamp).isEmpty)
        }
    }
    @Test func pauseResumeReverseRateAndManualSeekEmitTransportTransitionsOnly() {
        var planner = HyperDeckChasePlanner(); let c = HyperDeckChaseConfiguration(target: .clip, clipID: 7)
        #expect(planner.commands(sample: sample(100, running: false), configuration: c, deckPosition: nil, now: 10) == [.stop, .gotoClipFrame(clipID: 7, frame: 100)])
        #expect(planner.commands(sample: sample(100, running: false, at: 11), configuration: c, deckPosition: nil, now: 11).isEmpty)
        #expect(planner.commands(sample: sample(100, at: 11), configuration: c, deckPosition: nil, now: 11) == [.gotoClipFrame(clipID: 7, frame: 100), .play(speed: 100, loop: false, singleClip: true)])
        #expect(planner.commands(sample: sample(125, speed: 8, at: 12), configuration: c, deckPosition: nil, now: 12) == [.play(speed: 800, loop: false, singleClip: true)])
        #expect(planner.commands(sample: sample(325, speed: -2, at: 13), configuration: c, deckPosition: nil, now: 13) == [.play(speed: -200, loop: false, singleClip: true)])
        #expect(planner.commands(sample: sample(1000, speed: -2, at: 14), configuration: c, deckPosition: nil, now: 14) == [.gotoClipFrame(clipID: 7, frame: 1000), .play(speed: -200, loop: false, singleClip: true)])
    }
    @Test func driftCorrectionsAreBoundedAndIgnoreStaleInvalidOrNegativePositions() {
        var plan = HyperDeckChasePlanner(); let c = HyperDeckChaseConfiguration(toleranceFrames: 8, correctionInterval: 2)
        _ = plan.commands(sample: sample(100), configuration: c, deckPosition: nil, now: 10)
        #expect(plan.commands(sample: sample(125, at: 11), configuration: c, deckPosition: 0, now: 11).isEmpty)
        #expect(plan.commands(sample: sample(150, at: 12), configuration: c, deckPosition: 0, now: 12).count == 2)
        #expect(plan.commands(sample: sample(175, at: 13), configuration: c, deckPosition: 0, now: 13).isEmpty)
        #expect(plan.commands(sample: sample(175, at: 13), configuration: c, deckPosition: nil, now: 20).isEmpty)
        #expect(plan.commands(sample: sample(Int64.max), configuration: c, deckPosition: nil, now: 10).isEmpty)
        #expect(plan.commands(sample: sample(0), configuration: .init(projectAnchorFrame: 100), deckPosition: nil, now: 10) == [.stop])
        #expect(plan.commands(sample: sample(0), configuration: .init(projectAnchorFrame: 100), deckPosition: nil, now: 10).isEmpty)
        #expect(plan.commands(sample: sample(0, speed: .nan), configuration: c, deckPosition: nil, now: 10).isEmpty)
    }
    @Test func replacingSameProjectDocumentSessionResetsTransportPlanner() {
        var plan = HyperDeckChasePlanner(); let c = HyperDeckChaseConfiguration()
        _ = plan.commands(sample: sample(100, running: false), configuration: c, deckPosition: nil, now: 10)
        var replacement = sample(100, running: false); replacement.documentSessionID = UUID()
        #expect(plan.commands(sample: replacement, configuration: c, deckPosition: nil, now: 10) == [.stop, .gotoTimelineFrame(100)])
        plan.reset()
        #expect(plan.commands(sample: replacement, configuration: c, deckPosition: nil, now: 10).count == 2)
    }
}
