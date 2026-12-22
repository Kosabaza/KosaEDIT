import Foundation
import Testing
@testable import KosaCore

@Suite struct ReferenceMediaSynchronizationTests {
    private func decision(_ planner: inout ReferenceMediaSynchronization, desired: Double? = 10, current: Double = 10,
                          running: Bool = true, rate: Double = 1, native: Bool = true, pending: Bool = false,
                          force: Bool = false, ready: Bool = true, now: Double = 10) -> ReferenceMediaSynchronization.Decision {
        planner.plan(desired: desired, current: current, running: running, rate: rate, nativePlayback: native,
                     frameRate: 25, ready: ready, seekPending: pending, forceSeek: force, now: now)
    }
    @Test func continuousHalfHourAudioDoesNotSeekForDecoderJitter() {
        var planner = ReferenceMediaSynchronization()
        _ = decision(&planner, desired: 0, current: 0, now: 0)
        var seekCount = 0
        for tick in 1...18_000 {
            let now = Double(tick) / 10, jitter = 0.09 + 0.025 * sin(Double(tick))
            let planned = decision(&planner, desired: now, current: now - jitter, now: now)
            if planned.seek != nil { seekCount += 1 }
            #expect(planned.rate == 1)
        }
        #expect(seekCount == 0)
    }
    @Test func integratedNativePlaybackRetainsExactRateAcrossTwoAndFiveSecondDecoderJitter() {
        for requestedRate in [0.5, 1.0, 1.25, 8.0] {
            for jitterPeriod in [2.0, 5.0] {
                var planner = ReferenceMediaSynchronization()
                _ = decision(&planner, rate: requestedRate, now: 0)
                var current = 9.85, issuedRate = requestedRate, rateChanges = 0
                for tick in 1...1800 {
                    let now = Double(tick) / 10, desired = 10 + now * requestedRate
                    // Integrate the previously issued rate, rather than reset
                    // current to the show clock on every sample. Both a slow
                    // audio clock and decoder timestamp jitter remain visible.
                    current += issuedRate * 0.1 * (1 - 250 * 0.000_001)
                    let reported = current + 0.15 * sin(now * 2 * .pi / jitterPeriod)
                    let planned = decision(&planner, desired: desired, current: reported,
                                           rate: requestedRate, now: now)
                    #expect(planned.seek == nil)
                    #expect(planned.rate == requestedRate)
                    if let rate = planned.rate, rate != issuedRate { rateChanges += 1; issuedRate = rate }
                }
                #expect(rateChanges == 0)
                let expectedOffset = 0.15 + 180 * requestedRate * 250 * 0.000_001
                #expect(abs((10 + 180 * requestedRate - current) - expectedOffset) < 0.000_001)
            }
        }
    }
    @Test func speedChangesAndOppositeBrakingDoNotSeekAnAlignedPlayer() {
        var planner = ReferenceMediaSynchronization()
        for rate in [1.0, 1.25, 1.5, 2, 3, 4, 6, 8, 6, 4, 3, 2, 1.5, 1.25, 1, -1, -2, -8, -6] {
            let planned = decision(&planner, rate: rate)
            #expect(planned.seek == nil)
            #expect(planned.rate == rate)
        }
    }
    @Test func pausingAlignsOnceAndDoesNotLoop() {
        var planner = ReferenceMediaSynchronization()
        _ = decision(&planner)
        #expect(decision(&planner, current: 9.95, running: false).seek == 10)
        planner.seekStarted(at: 10); planner.seekFinished(at: 10.1)
        #expect(decision(&planner, running: false, now: 11).seek == nil)
    }
    @Test func explicitScrubsReplaceQueuedDestinationsEvenDuringDecoderWork() {
        var planner = ReferenceMediaSynchronization()
        let planned = decision(&planner, desired: 100, current: 10, pending: true, force: true)
        #expect(planned.seek == 100)
        #expect(planned.rate == 1)
        #expect(decision(&planner, desired: 100, current: 10, pending: true).seek == nil)
    }
    @Test func persistentDecoderLagCannotRestartAudioOnATwoSecondCycle() {
        var planner = ReferenceMediaSynchronization()
        _ = decision(&planner, now: 0)
        for tick in 1...600 {
            let now = Double(tick) / 10
            let lag = tick % 20 < 4 ? 1.2 : 0.65
            let planned = decision(&planner, desired: 10 + now, current: 10 + now - lag, now: now)
            #expect(planned.seek == nil)
            #expect(planned.rate == 1)
        }
    }
    @Test func newMediaAndRangeEntryAlignWithoutContinuingAnOldSeekBudget() {
        var planner = ReferenceMediaSynchronization()
        #expect(decision(&planner, current: 0).seek == 10)
        planner.seekStarted(at: 10); planner.seekFinished(at: 10.2)
        #expect(decision(&planner, desired: nil).rate == 0)
        #expect(decision(&planner, desired: 20, current: 10, now: 10.3).seek == 20)
        planner.reset()
        #expect(decision(&planner, desired: 5, current: 0, now: 10.4).seek == 5)
    }
    @Test func fallbackReverseAndUnsupportedFastPlaybackPauseAndSeekVideoOnly() {
        var planner = ReferenceMediaSynchronization()
        for rate in [-1.0, -8, 8] {
            let planned = decision(&planner, current: 9, rate: rate, native: false)
            #expect(planned.rate == 0)
            #expect(planned.seek == 10)
            #expect(decision(&planner, current: 9, rate: rate, native: false, pending: true).seek == nil)
        }
    }
    @Test func unreadyItemsDoNotSeekAndReversePlaybackRetainsItsExactRequestedRate() {
        var planner = ReferenceMediaSynchronization()
        #expect(decision(&planner, current: 0, force: true, ready: false) == .init())
        #expect(decision(&planner, current: 0).seek == 10)
        planner.reset(); _ = decision(&planner, rate: -1)
        let ahead = decision(&planner, current: 10.1, rate: -1).rate
        planner.reset(); _ = decision(&planner, rate: -1)
        let behind = decision(&planner, current: 9.9, rate: -1).rate
        #expect(ahead == -1 && behind == -1)
    }
    @Test func invalidTimesAndRatesCannotReachPlayerCommands() {
        var planner = ReferenceMediaSynchronization()
        #expect(decision(&planner, desired: .nan).rate == 0)
        #expect(decision(&planner, desired: -1).rate == 0)
        #expect(decision(&planner, rate: .nan).rate == 0)
        #expect(decision(&planner, rate: 0).rate == 0)
        #expect(decision(&planner, current: .nan).seek == 10)
    }
    @Test func discontinuousTimecodeBypassesDecoderGraceAndPreservesItsLatestTarget() {
        var planner = ReferenceMediaSynchronization()
        _ = decision(&planner, now: 0)
        planner.seekStarted(at: 0); planner.seekFinished(at: 0.1)
        #expect(decision(&planner, desired: 100, current: 10.2, now: 0.2).seek == 100)
        planner.seekStarted(at: 0.2)
        #expect(decision(&planner, desired: 20, current: 10.3, pending: true, now: 0.3).seek == 20)
    }
    @Test func continuousEightTimesClockIsNotMisclassifiedAsATimecodeJump() {
        var planner = ReferenceMediaSynchronization()
        _ = decision(&planner, desired: 0, current: 0, rate: 8, now: 0)
        for tick in 1...100 {
            let now = Double(tick) / 10, desired = now * 8
            #expect(decision(&planner, desired: desired, current: desired - 0.1, rate: 8, now: now).seek == nil)
        }
    }
    @Test func pauseAndRateCommandsRemainImmediateDuringAnOutstandingSeek() {
        var planner = ReferenceMediaSynchronization()
        _ = decision(&planner)
        #expect(decision(&planner, running: false, pending: true).rate == 0)
        #expect(decision(&planner, rate: 2, pending: true).rate == 2)
        #expect(decision(&planner, rate: -8, native: false, pending: true).rate == 0)
    }
    @Test func bufferingAndRecoveryDoNotCreateAnAutomaticSeekLoop() {
        var planner = ReferenceMediaSynchronization()
        _ = decision(&planner, now: 0)
        for tick in 1...300 {
            let now = Double(tick) / 10, buffering = tick % 20 < 5
            let planned = planner.plan(desired: 10 + now, current: 9 + now, running: true, rate: 1,
                nativePlayback: true, frameRate: 25, ready: true, seekPending: false,
                forceSeek: false, now: now, decoderPlaying: !buffering)
            #expect(planned.seek == nil)
            #expect(planned.rate == 1)
        }
        #expect(decision(&planner, desired: 40.1, current: 39.1, force: true, now: 30.1).seek == 40.1)
    }
    @Test func decoderBufferGapsDoNotChangeTheNativeRateOrRestartItsStream() {
        for requestedRate in [1.0, -1.0, 1.5] {
            var planner = ReferenceMediaSynchronization(), current = 300.0
            _ = decision(&planner, desired: current, current: current, rate: requestedRate, now: 0)
            var issuedRate = requestedRate
            for tick in 1...600 {
                let now = Double(tick) / 10, buffering = tick % 20 < 3
                if !buffering { current += issuedRate * 0.1 }
                let planned = planner.plan(desired: 300 + now * requestedRate, current: current,
                    running: true, rate: requestedRate, nativePlayback: true, frameRate: 25,
                    ready: true, seekPending: false, forceSeek: false, now: now, decoderPlaying: !buffering)
                #expect(planned.seek == nil)
                #expect(planned.rate == requestedRate)
                issuedRate = planned.rate ?? issuedRate
            }
        }
    }
}
