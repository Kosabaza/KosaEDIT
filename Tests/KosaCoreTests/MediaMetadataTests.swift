import Foundation
import Testing
import KosaCore

struct MediaMetadataTests {
    @Test func embeddedLabelMatchesSourceInAndRejectsProjectRateMismatch() throws {
        let tc = try #require(EmbeddedVideoTimecode.fromLabel("12:34:56:20", rateNumerator: 25, rateDenominator: 1, source: "test"))
        #expect(tc.label == "12:34:56:20")
        #expect(tc.projectFrame(sourceInSeconds: 2, rate: .fps25) == 1_132_470)
        #expect(tc.projectFrame(sourceInSeconds: 0, rate: .fps24) == 1_087_123)
        #expect(tc.projectFrame(sourceInSeconds: 0, rate: .fps2997) == nil)
        #expect(tc.projectFrame(sourceInSeconds: .infinity, rate: .fps25) == nil)
    }
    @Test func sony50FPSConvertsLabelClockTo25FPSProject() throws {
        let tc = try #require(EmbeddedVideoTimecode.fromLabel("01:09:07:00", rateNumerator: 50, rateDenominator: 1, source: "Sony FX6 MXF"))
        #expect(tc.startFrame == 207_350)
        #expect(tc.projectFrame(sourceInSeconds: 0, rate: .fps25) == 103_675)
        #expect(tc.projectFrame(sourceInSeconds: 2, rate: .fps25) == 103_725)
        let fractional = try #require(EmbeddedVideoTimecode.fromLabel("01:09:07:01", rateNumerator: 50, rateDenominator: 1, source: "MXF"))
        #expect(fractional.projectFrame(sourceInSeconds: 0, rate: .fps25) == 103_676)
    }
    @Test func dropFrameLabelsAreValidatedWithoutLosingActualRate() throws {
        let tc = try #require(EmbeddedVideoTimecode.fromLabel("01:01:00;02", rateNumerator: 30_000, rateDenominator: 1001, source: "test"))
        #expect(tc.label == "01:01:00;02")
        #expect(tc.projectFrame(sourceInSeconds: 0, rate: .fps2997DF) == tc.startFrame)
        #expect(tc.projectFrame(sourceInSeconds: 0, rate: .fps2997) == nil)
        #expect(EmbeddedVideoTimecode.fromLabel("00:01:00;00", rateNumerator: 30_000, rateDenominator: 1001, source: "test") == nil)
        #expect(EmbeddedVideoTimecode.fromLabel("00:00:00;01", rateNumerator: 25, rateDenominator: 1, source: "test") == nil)
        let high = try #require(EmbeddedVideoTimecode.fromLabel("00:01:00;04", rateNumerator: 60_000, rateDenominator: 1001, source: "test"))
        #expect(high.label == "00:01:00;04")
        #expect(high.projectFrame(sourceInSeconds: 0, rate: .fps30) == nil)
    }
    @Test func mxfHeaderReadsBigEndianStartAndLongBERLength() throws {
        let header = localSet(kind: 0x14, values: [(0x1501, integer(1_132_420, bytes: 8)), (0x1502, integer(25, bytes: 2)), (0x1503, Data([0]))], longBER: true)
        let tc = try #require(try MXFTimecodeMetadata.parse(Data(repeating: 0, count: 31) + header))
        #expect(tc.label == "12:34:56:20")
        #expect(tc.source == "MXF header timecode")
    }
    @Test func mxfResolvesMaterialPackageInsteadOfUnrelatedTimecode() throws {
        let packageID = Data(repeating: 1, count: 16), trackID = Data(repeating: 2, count: 16), sequenceID = Data(repeating: 3, count: 16), tcID = Data(repeating: 4, count: 16)
        let package = localSet(kind: 0x36, values: [(0x3c0a, packageID), (0x4403, refs([trackID]))])
        let track = localSet(kind: 0x3b, values: [(0x3c0a, trackID), (0x4803, sequenceID), (0x4b01, integer(30_000, bytes: 4) + integer(1001, bytes: 4))])
        let sequence = localSet(kind: 0x0f, values: [(0x3c0a, sequenceID), (0x1001, refs([tcID]))])
        let tc = localSet(kind: 0x14, values: [(0x3c0a, tcID), (0x1501, integer(109_692, bytes: 8)), (0x1502, integer(30, bytes: 2)), (0x1503, Data([1]))])
        let unused = localSet(kind: 0x14, values: [(0x1501, integer(0, bytes: 8)), (0x1502, integer(30, bytes: 2)), (0x1503, Data([0]))])
        let result = try #require(try MXFTimecodeMetadata.parse(package + track + sequence + tc + unused))
        #expect(result.label == "01:01:00;02")
        #expect(result.rateNumerator == 30_000 && result.rateDenominator == 1001)
    }
    @Test func mxfRejectsConflictingAndMalformedMetadata() {
        let first = localSet(kind: 0x14, values: [(0x1501, integer(0, bytes: 8)), (0x1502, integer(25, bytes: 2)), (0x1503, Data([0]))])
        let second = localSet(kind: 0x14, values: [(0x1501, integer(25, bytes: 8)), (0x1502, integer(25, bytes: 2)), (0x1503, Data([0]))])
        #expect(throws: MediaMetadataError.ambiguous) { try MXFTimecodeMetadata.parse(first + second) }
        #expect(throws: MediaMetadataError.malformed) { try MXFTimecodeMetadata.parse(first.dropLast()) }
        #expect(throws: MediaMetadataError.malformed) { try MXFTimecodeMetadata.parse(Data([1, 2, 3])) }
    }
    @Test func mxfPrimerRemapsDynamicTimecodePropertiesByUniversalLabel() throws {
        let properties: [(UInt16, [UInt8])] = [
            (0x8001, [0x07,0x02,0x01,0x03,0x01,0x05,0,0]),
            (0x8002, [0x04,0x04,0x01,0x01,0x02,0x06,0,0]),
            (0x8003, [0x04,0x04,0x01,0x01,0x05,0,0,0])
        ]
        let body = integer(3, bytes: 4) + integer(18, bytes: 4) + properties.reduce(Data()) { $0 + integer(UInt64($1.0), bytes: 2) + Data([0x06,0x0e,0x2b,0x34,0x01,0x01,0x01,0x02] + $1.1) }
        let primer = Data([0x06,0x0e,0x2b,0x34,0x02,0x05,0x01,0x01,0x0d,0x01,0x02,0x01,0x01,0x05,0x01,0]) + Data([UInt8(body.count)]) + body
        let component = localSet(kind: 0x14, values: [(0x8001, integer(207_350, bytes: 8)), (0x8002, integer(50, bytes: 2)), (0x8003, Data([0]))])
        #expect(try MXFTimecodeMetadata.parse(primer + component)?.label == "01:09:07:00")
    }
    @Test func mxfNonzeroTrackOriginRequiresManualPlacement() {
        let trackID = Data(repeating: 2, count: 16), tcID = Data(repeating: 4, count: 16)
        let package = localSet(kind: 0x36, values: [(0x3c0a, Data(repeating: 1, count: 16)), (0x4403, refs([trackID]))])
        let track = localSet(kind: 0x3b, values: [(0x3c0a, trackID), (0x4803, tcID), (0x4b02, integer(50, bytes: 8))])
        let tc = localSet(kind: 0x14, values: [(0x3c0a, tcID), (0x1501, integer(0, bytes: 8)), (0x1502, integer(25, bytes: 2)), (0x1503, Data([0]))])
        #expect(throws: MediaMetadataError.nonzeroTrackOrigin) { try MXFTimecodeMetadata.parse(package + track + tc) }
    }
    @Test func ffprobeContainerAndStreamMetadataDecodeWithoutExternalExecutable() throws {
        let data = Data(#"{"streams":[{"codec_type":"video","codec_name":"h264","avg_frame_rate":"25000/1000","duration":"20.5","tags":{"timecode":"12:34:56:20"}}],"format":{"format_name":"mxf","duration":"20.5"}}"#.utf8)
        let metadata = try FFprobeMetadataJSON.parse(data)
        #expect(metadata.durationSeconds == 20.5 && metadata.videoFrameRate == 25)
        #expect(metadata.codec == "h264" && metadata.container == "mxf")
        #expect(metadata.embeddedTimecode?.label == "12:34:56:20")
    }
    @Test func malformedProbeRateDoesNotInventTimecodeOrDuration() throws {
        let data = Data(#"{"streams":[{"codec_type":"video","avg_frame_rate":"0/0","r_frame_rate":"bad","tags":{"timecode":"12:34:56:20"}}],"format":{"duration":"NaN"}}"#.utf8)
        let metadata = try FFprobeMetadataJSON.parse(data)
        #expect(metadata.embeddedTimecode == nil && metadata.videoFrameRate == nil && metadata.durationSeconds == nil)
    }
    @Test func conflictingProbeTimecodeTagsCannotSilentlySelectOne() {
        let data = Data(#"{"streams":[{"codec_type":"video","avg_frame_rate":"25/1","tags":{"timecode":"12:34:56:20"}}],"format":{"tags":{"timecode":"00:00:00:00"}}}"#.utf8)
        #expect(throws: MediaMetadataError.ambiguous) { try FFprobeMetadataJSON.parse(data) }
    }
    @Test func legacyReferenceClipDecodesAndMetadataProxyRoundTripKeepsOriginal() throws {
        let old = Data(#"{"path":"/camera.mxf","sourceInSeconds":0,"timelineStartFrame":90000}"#.utf8)
        var clip = try JSONDecoder().decode(ReferenceVideoClip.self, from: old)
        #expect(clip.playbackPath == "/camera.mxf" && clip.metadata == nil)
        clip.proxyPath = "/proxy.mov"; clip.metadata = .init(codec: "h264", embeddedTimecode: .init(startFrame: 90_000, nominalFrameRate: 25, dropFrame: false, source: "MXF"))
        let result = try JSONDecoder().decode(ReferenceVideoClip.self, from: JSONEncoder().encode(clip))
        #expect(result == clip && result.path == "/camera.mxf" && result.playbackPath == "/proxy.mov")
    }
    private func integer(_ value: UInt64, bytes: Int) -> Data { Data((0..<bytes).reversed().map { UInt8((value >> ($0 * 8)) & 255) }) }
    private func refs(_ ids: [Data]) -> Data { integer(UInt64(ids.count), bytes: 4) + integer(16, bytes: 4) + ids.reduce(Data(), +) }
    private func localSet(kind: UInt8, values: [(UInt16, Data)], longBER: Bool = false) -> Data {
        let key = Data([0x06, 0x0e, 0x2b, 0x34, 0x02, 0x53, 0x01, 0x01, 0x0d, 0x01, 0x01, 0x01, 0x01, 0x01, kind, 0])
        let body = values.reduce(Data()) { $0 + integer(UInt64($1.0), bytes: 2) + integer(UInt64($1.1.count), bytes: 2) + $1.1 }
        let length = longBER || body.count > 127 ? Data([0x82]) + integer(UInt64(body.count), bytes: 2) : Data([UInt8(body.count)])
        return key + length + body
    }
}
