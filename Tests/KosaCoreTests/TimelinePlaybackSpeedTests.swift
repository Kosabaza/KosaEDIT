import Testing
@testable import KosaCore

@Suite struct TimelinePlaybackSpeedTests {
    @Test func invalidCommandsCannotEnterTheClock() {
        #expect(TimelinePlaybackSpeed.clamped(.nan) == nil)
        #expect(TimelinePlaybackSpeed.clamped(.infinity) == nil)
        #expect(TimelinePlaybackSpeed.clamped(-.infinity) == nil)
        #expect(TimelinePlaybackSpeed.validOrNormal(.nan) == 1)
    }

    @Test func operatorLimitsMatchTheAvailableControls() {
        #expect(TimelinePlaybackSpeed.clamped(-1) == 0.25)
        #expect(TimelinePlaybackSpeed.clamped(10) == 8)
        #expect(TimelinePlaybackSpeed.presets.contains(1))
        #expect(TimelinePlaybackSpeed.presets.allSatisfy { (0.25...8).contains($0) })
    }
}
