import Testing
@testable import KosaCore

@Suite struct TimelineShuttleTests {
    @Test func bothDirectionsAccelerateAndSaturate() {
        for direction in [TimelineShuttleCommand.forward, .reverse] {
            let sign = direction == .forward ? 1.0 : -1.0
            var rate = TimelineShuttle.nextRate(direction, currentRate: 2, running: false)
            #expect(rate == sign)
            for expected in [1.25, 1.5, 2, 3, 4, 6, 8, 8] {
                rate = TimelineShuttle.nextRate(direction, currentRate: rate, running: true)
                #expect(rate == sign * expected)
            }
        }
    }
    @Test func oppositeKeyBrakesAcceleratedPlaybackBeforeReversing() {
        for direction in [TimelineShuttleCommand.forward, .reverse] {
            let opposite: TimelineShuttleCommand = direction == .forward ? .reverse : .forward
            let sign = direction == .forward ? 1.0 : -1.0
            var rate = sign * 8
            for expected in [6.0, 4, 3, 2, 1.5, 1.25, 1] {
                rate = TimelineShuttle.nextRate(opposite, currentRate: rate, running: true)
                #expect(rate == sign * expected)
            }
            #expect(TimelineShuttle.nextRate(opposite, currentRate: rate, running: true) == -sign)
        }
        #expect(TimelineShuttle.nextRate(.reverse, currentRate: 2.7, running: true) == 2)
        #expect(TimelineShuttle.nextRate(.forward, currentRate: -1.1, running: true) == -1)
    }
    @Test func pauseAndNormalDirectionChangesStartAtNormalSpeed() {
        #expect(TimelineShuttle.nextRate(.pause, currentRate: -2, running: true) == 0)
        #expect(TimelineShuttle.nextRate(.forward, currentRate: -1, running: true) == 1)
        #expect(TimelineShuttle.nextRate(.reverse, currentRate: 1, running: true) == -1)
        #expect(TimelineShuttle.nextRate(.forward, currentRate: -8, running: false) == 1)
        #expect(TimelineShuttle.nextRate(.reverse, currentRate: -.infinity, running: true) == -1)
        #expect(TimelineShuttle.nextRate(.forward, currentRate: .nan, running: true) == 1)
    }
    @Test func signedRatesHaveFiniteNonzeroMagnitudeBounds() {
        #expect(TimelinePlaybackSpeed.signedClamped(0) == nil)
        #expect(TimelinePlaybackSpeed.signedClamped(.nan) == nil)
        #expect(TimelinePlaybackSpeed.signedClamped(.infinity) == nil)
        #expect(TimelinePlaybackSpeed.signedClamped(-100) == -8)
        #expect(TimelinePlaybackSpeed.signedClamped(-0.01) == -0.25)
        #expect(TimelinePlaybackSpeed.signedClamped(100) == 8)
        #expect(TimelinePlaybackSpeed.signedClamped(0.01) == 0.25)
    }
}
