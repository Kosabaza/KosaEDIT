import Testing
import KosaCore
import KosaHardware

@Suite struct LTCDecoderTests {
    @Test func testKnownST12WordAndFrameStart() throws {
        // Independent LSB-first packed word for 12:34:56:20 at 25 fps.
        // 59 carries phase correction; FC BF are the chronological sync word.
        let packed: [UInt8] = [0x00, 0x02, 0x06, 0x05, 0x04, 0x03, 0x02, 0x09, 0xFC, 0xBF]
        let bits: [Bool] = packed.flatMap { (byte: UInt8) -> [Bool] in
            (0..<8).map { index in (byte & (UInt8(1) << index)) != 0 }
        }
        let decoded = try #require(LTCDecoder.decodeWord(bits, frameRate: .fps25, sampleIndex: 123))
        #expect(decoded.hours == 12)
        #expect(decoded.minutes == 34)
        #expect(decoded.seconds == 56)
        #expect(decoded.frames == 20)
        #expect(decoded.absoluteFrame == 1_132_420)
        #expect(decoded.sampleIndex == 123)
    }

    @Test func testAllProjectRatesAcrossAudioBufferBoundaries() throws {
        for rate in FrameRate.allCases {
            for sampleRate in [44_100.0, 48_000.0, 96_000.0] {
                let start = try Timecode.parse(rate.dropFrame ? "01:01:00;02" : "01:01:00:02", rate: rate)
                let addresses = (0..<12).map { start + Int64($0) }
                let words = addresses.map { word(address: $0, rate: rate) }
                let generated = waveform(words, sampleRate: sampleRate, rate: rate)
                let decoder = LTCDecoder(sampleRate: sampleRate, frameRate: rate)
                var actual: [LTCDecodedFrame] = []
                // Odd boundaries force edge pairs and codewords to span calls.
                var offset = 0
                while offset < generated.samples.count {
                    let size = min([137, 511, 97, 1_024][(offset / 97) % 4], generated.samples.count - offset)
                    actual += decoder.process(Array(generated.samples[offset..<(offset + size)]))
                    offset += size
                }
                #expect(actual.map(\.absoluteFrame) == addresses, "\(rate.rawValue) at \(sampleRate) Hz")
                for frame in actual {
                    let wordIndex = Int(frame.absoluteFrame - start)
                    #expect(abs(Double(frame.sampleIndex) - generated.starts[wordIndex]) <= 3, "The timestamp must refer to the frame start, not decoding completion")
                    #expect(frame.dropFrame == rate.dropFrame)
                }
                #expect(decoder.totalSamples == Int64(generated.samples.count))
            }
        }
    }

    @Test func testPolarityJitterDCNoiseAndBandwidthLimiting() throws {
        for inverted in [false, true] {
            let rate = FrameRate.fps25
            let addresses = Array(Int64(90_000)..<90_050)
            let generated = waveform(addresses.map { word(address: $0, rate: rate) }, sampleRate: 48_000, rate: rate,
                                     inverted: inverted, jitter: 0.04, noise: 0.03, dc: 0.12, filtered: true)
            let actual = LTCDecoder(sampleRate: 48_000, frameRate: rate).process(generated.samples)
            #expect(actual.map(\.absoluteFrame) == addresses)
        }
    }

    @Test func testRejectsRateMismatchInvalidBCDAndBadParity() {
        var invalidBCD = word(address: 90_000, rate: .fps25)
        invalidBCD[0] = true; invalidBCD[1] = true; invalidBCD[2] = true; invalidBCD[3] = true
        setParity(&invalidBCD, rate: .fps25)
        #expect(LTCDecoder.decodeWord(invalidBCD, frameRate: .fps25) == nil)
        var badParity = word(address: 90_000, rate: .fps25)
        badParity[12].toggle()
        #expect(LTCDecoder.decodeWord(badParity, frameRate: .fps25) == nil)
        #expect(LTCDecoder.decodeWord(word(address: 90_000, rate: .fps2997DF), frameRate: .fps2997) == nil)
        let generated = waveform((0..<8).map { word(address: 90_000 + Int64($0), rate: .fps25) }, sampleRate: 48_000, rate: .fps25)
        #expect(LTCDecoder(sampleRate: 48_000, frameRate: .fps24).process(generated.samples).isEmpty)
    }

    @Test func testDropFrameLabelsAndMinuteBoundary() throws {
        let rate = FrameRate.fps2997DF
        let start = try Timecode.parse("00:00:59;28", rate: rate)
        let generated = waveform((0..<8).map { word(address: start + Int64($0), rate: rate) }, sampleRate: 48_000, rate: rate)
        let actual = LTCDecoder(sampleRate: 48_000, frameRate: rate).process(generated.samples)
        #expect(actual.map(\.absoluteFrame) == (0..<8).map { start + Int64($0) })
        #expect(actual[2].minutes == 1)
        #expect(actual[2].seconds == 0)
        #expect(actual[2].frames == 2)
        var illegal = word(address: start + 2, rate: rate)
        for index in 0..<4 { illegal[index] = false }
        setParity(&illegal, rate: rate)
        #expect(LTCDecoder.decodeWord(illegal, frameRate: rate) == nil)
    }

    @Test func testSilenceCorruptionResetAndReacquisition() {
        let decoder = LTCDecoder(sampleRate: 48_000, frameRate: .fps25)
        #expect(decoder.process([Float](repeating: 0, count: 48_000)).isEmpty)
        let words = (0..<5).map { word(address: 90_000 + Int64($0), rate: .fps25) }
        var corrupt = words[2]; corrupt[20].toggle()
        let bad = waveform([words[0], words[1], corrupt, words[3], words[4]], sampleRate: 48_000, rate: .fps25)
        #expect(decoder.process(bad.samples).map(\.absoluteFrame) == [90_000, 90_001, 90_003, 90_004])
        decoder.reset()
        #expect(decoder.totalSamples == 0)
        let clean = waveform(words, sampleRate: 48_000, rate: .fps25)
        #expect(decoder.process(clean.samples).map(\.absoluteFrame) == [90_000, 90_001, 90_002, 90_003, 90_004])
        decoder.reset()
        // Capture often starts in the middle of an LTC word rather than at an
        // edge. Discard that partial word and lock on the next complete one.
        #expect(decoder.process(Array(clean.samples.dropFirst(531))).map(\.absoluteFrame) == [90_001, 90_002, 90_003, 90_004])
    }

    private func word(address: Int64, rate: FrameRate) -> [Bool] {
        let components = Timecode.format(address, rate: rate).split(whereSeparator: { $0 == ":" || $0 == ";" }).map { Int($0)! }
        var bits = [Bool](repeating: false, count: 80)
        func digit(_ value: Int, start: Int, width: Int) {
            for index in 0..<width { bits[start + index] = value & (1 << index) != 0 }
        }
        digit(components[3] % 10, start: 0, width: 4); digit(components[3] / 10, start: 8, width: 2)
        digit(components[2] % 10, start: 16, width: 4); digit(components[2] / 10, start: 24, width: 3)
        digit(components[1] % 10, start: 32, width: 4); digit(components[1] / 10, start: 40, width: 3)
        digit(components[0] % 10, start: 48, width: 4); digit(components[0] / 10, start: 56, width: 2)
        bits[10] = rate.dropFrame
        for index in 66...77 { bits[index] = true }
        bits[79] = true
        setParity(&bits, rate: rate)
        return bits
    }

    private func setParity(_ bits: inout [Bool], rate: FrameRate) {
        let position = rate == .fps25 ? 59 : 27
        bits[position] = false
        if !bits.filter({ !$0 }).count.isMultiple(of: 2) { bits[position] = true }
    }

    /// Independent forward biphase-mark signal encoder; every cell starts with
    /// an edge and a logical one adds a midpoint edge. Rounded continuous edge
    /// positions model non-integer audio/video clock ratios.
    private func waveform(_ words: [[Bool]], sampleRate: Double, rate: FrameRate,
                          inverted: Bool = false, jitter: Double = 0, noise: Float = 0,
                          dc: Float = 0, filtered: Bool = false) -> (samples: [Float], starts: [Double]) {
        var samples = [Float](repeating: 0, count: 23)
        var starts: [Double] = []
        var elapsed = 23.0
        var polarity: Float = inverted ? -0.8 : 0.8
        var smoothed: Float = 0
        var seed: UInt64 = 0xA17E_F1C
        func random() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            return Double((seed >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF) * 2 - 1
        }
        func segment(_ duration: Double) {
            elapsed += duration * (1 + jitter * random())
            while samples.count < Int(elapsed.rounded()) {
                smoothed += (polarity - smoothed) * (filtered ? 0.45 : 1)
                samples.append(min(1, max(-1, smoothed + dc + noise * Float(random()))))
            }
        }
        let half = sampleRate / (rate.actual * 160)
        for bits in words {
            starts.append(Double(samples.count))
            for bit in bits {
                polarity = -polarity
                if bit { segment(half); polarity = -polarity; segment(half) }
                else { segment(half * 2) }
            }
        }
        polarity = -polarity
        segment(half * 2)
        return (samples, starts)
    }
}
