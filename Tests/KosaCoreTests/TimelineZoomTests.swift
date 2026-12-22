import Testing
@testable import KosaCore

@Suite struct TimelineZoomTests {
    private func near(_ actual: Double, _ expected: Double) -> Bool {
        abs(actual - expected) <= max(1, abs(expected)) * 1e-10
    }

    @Test func overviewAndExistingDetailScalesRemainAvailable() {
        #expect(TimelineZoom.maximum == 160)
        for zoom in [0.000001, 0.0001, 0.001, 0.005, 0.02, 0.08, 0.5, 1, 12, 65, 160] {
            #expect(TimelineZoom.clamped(zoom) == zoom)
        }
    }

    @Test func invalidAndOutOfRangeValuesCannotReachGeometry() {
        #expect(TimelineZoom.clamped(-1) == TimelineZoom.minimum)
        #expect(TimelineZoom.clamped(0) == TimelineZoom.minimum)
        #expect(TimelineZoom.clamped(Double.leastNonzeroMagnitude) == TimelineZoom.minimum)
        #expect(TimelineZoom.clamped(Double.greatestFiniteMagnitude) == TimelineZoom.maximum)
        for value in [Double.nan, .infinity, -.infinity] {
            #expect(TimelineZoom.clamped(value) == 65)
            for command in [TimelineZoom.Command.zoomIn, .zoomOut] {
                let adjusted = TimelineZoom.adjusted(value, command: command)
                #expect(adjusted.isFinite && (TimelineZoom.minimum...TimelineZoom.maximum).contains(adjusted))
            }
        }
    }

    @Test func zoomCommandsHaveTheSameRelativeStepAtEveryScale() {
        for initial in [0.02, 0.08, 1, 8, 65, 100] {
            let closer = TimelineZoom.adjusted(initial, command: .zoomIn)
            let wider = TimelineZoom.adjusted(initial, command: .zoomOut)
            #expect(near(closer, initial * 1.25))
            #expect(near(wider, initial / 1.25))
            #expect(near(TimelineZoom.adjusted(closer, command: .zoomOut), initial))
            #expect(near(TimelineZoom.adjusted(wider, command: .zoomIn), initial))
        }
    }

    @Test func repeatedCommandsSaturateWithoutCrossingDisplayBounds() {
        var zoom = 65.0
        for _ in 0..<200 { zoom = TimelineZoom.adjusted(zoom, command: .zoomOut) }
        #expect(zoom == TimelineZoom.minimum)
        #expect(TimelineZoom.adjusted(zoom, command: .zoomOut) == zoom)
        for _ in 0..<200 { zoom = TimelineZoom.adjusted(zoom, command: .zoomIn) }
        #expect(zoom == TimelineZoom.maximum)
        #expect(TimelineZoom.adjusted(zoom, command: .zoomIn) == zoom)
    }

    @Test func fiveMinuteSongFitsTheAvailableTrackWidth() {
        let duration: Int64 = 5 * 60 * 25
        let trackWidth = 1080.0 - 204 - 12
        let zoom = TimelineZoom.fitted(durationFrames: duration, rate: .fps25, viewportWidth: trackWidth)
        #expect(near(zoom, 2.88))
        #expect(near(Double(duration) / FrameRate.fps25.actual * zoom, trackWidth))
        #expect(zoom < 12)
    }

    @Test func threeHourSetlistFitsDespiteDifferentAbsoluteSongTimecodes() throws {
        let scenes = [
            ShowScene(name: "First", startFrame: try Timecode.parse("10:00:00:00", rate: .fps25), durationFrames: 60 * 60 * 25),
            ShowScene(name: "Repeated TC", startFrame: try Timecode.parse("10:00:00:00", rate: .fps25), durationFrames: 90 * 60 * 25),
            ShowScene(name: "Earlier TC", startFrame: 0, durationFrames: 30 * 60 * 25),
        ]
        let before = scenes
        let projection = TimelineProjection(scenes: scenes)
        let zoom = TimelineZoom.fitted(durationFrames: projection.duration, rate: .fps25, viewportWidth: 960)
        #expect(projection.duration == 3 * 60 * 60 * 25)
        #expect(near(zoom, 960 / 10800.0))
        #expect(near(10800 * zoom, 960))
        #expect(zoom > TimelineZoom.minimum && zoom < 0.1)
        #expect(scenes == before)
    }

    @Test func fullDayFitsForEverySupportedFrameRate() {
        for rate in FrameRate.allCases {
            let duration = rate.framesPerDay
            let zoom = TimelineZoom.fitted(durationFrames: duration, rate: rate, viewportWidth: 960)
            #expect(zoom > TimelineZoom.minimum && zoom < 0.02)
            #expect(near(Double(duration) / rate.actual * zoom, 960))
        }
    }

    @Test func fractionalFrameRateUsesElapsedTimeInsteadOfNominalLabels() {
        let ndf = TimelineZoom.fitted(durationFrames: 30_000, rate: .fps2997, viewportWidth: 600)
        let df = TimelineZoom.fitted(durationFrames: 30_000, rate: .fps2997DF, viewportWidth: 600)
        #expect(near(ndf, 600 / 1001.0))
        #expect(df == ndf)
        #expect(!near(ndf, 600 / 1000.0))
    }

    @Test func viewportChangesScaleTheOverviewProportionally() {
        let narrow = TimelineZoom.fitted(durationFrames: 270_000, rate: .fps25, viewportWidth: 720)
        let wide = TimelineZoom.fitted(durationFrames: 270_000, rate: .fps25, viewportWidth: 1440)
        #expect(near(wide, narrow * 2))
        #expect(near(narrow * 10800, 720))
    }

    @Test func fitClampsVeryShortAndExtremeDurations() {
        #expect(TimelineZoom.fitted(durationFrames: 1, rate: .fps30, viewportWidth: 900) == TimelineZoom.maximum)
        #expect(TimelineZoom.fitted(durationFrames: Int64.max, rate: .fps24, viewportWidth: 960) == TimelineZoom.minimum)
        #expect(TimelineZoom.fitted(durationFrames: Int64.max, rate: .fps30, viewportWidth: Double.leastNonzeroMagnitude) == TimelineZoom.minimum)
        #expect(TimelineZoom.fitted(durationFrames: 1, rate: .fps25, viewportWidth: Double.greatestFiniteMagnitude) == 65)
    }

    @Test func invalidFitInputsUseSafeDetailWithoutDivisionOrOverflow() {
        for duration in [Int64.min, -1, 0] {
            #expect(TimelineZoom.fitted(durationFrames: duration, rate: .fps25, viewportWidth: 960) == 65)
        }
        for width in [Double.nan, .infinity, -.infinity, 0, -100] {
            #expect(TimelineZoom.fitted(durationFrames: 7500, rate: .fps25, viewportWidth: width) == 65)
        }
    }

    @Test func sliderEndpointsAndInvalidValuesRemainBounded() {
        #expect(near(TimelineZoom.sliderPosition(TimelineZoom.minimum), 0))
        #expect(near(TimelineZoom.sliderPosition(TimelineZoom.maximum), 1))
        #expect(near(TimelineZoom.fromSliderPosition(0), TimelineZoom.minimum))
        #expect(near(TimelineZoom.fromSliderPosition(1), TimelineZoom.maximum))
        #expect(near(TimelineZoom.fromSliderPosition(-10), TimelineZoom.minimum))
        #expect(near(TimelineZoom.fromSliderPosition(10), TimelineZoom.maximum))
        for value in [Double.nan, .infinity, -.infinity] {
            #expect(TimelineZoom.fromSliderPosition(value) == 65)
            #expect((0...1).contains(TimelineZoom.sliderPosition(value)))
        }
    }

    @Test func logarithmicSliderRetainsOverviewAndDetailThroughRoundTrips() {
        for zoom in [0.001, 0.005, 0.011111111, 0.08, 0.5, 1, 12, 45, 65, 100, 160] {
            let position = TimelineZoom.sliderPosition(zoom)
            #expect(position.isFinite && (0...1).contains(position))
            #expect(near(TimelineZoom.fromSliderPosition(position), zoom))
        }
        for index in 0...100 {
            let position = Double(index) / 100
            #expect(near(TimelineZoom.sliderPosition(TimelineZoom.fromSliderPosition(position)), position))
        }
        #expect(near(TimelineZoom.fromSliderPosition(0.5), (TimelineZoom.minimum * TimelineZoom.maximum).squareRoot()))
    }

    @Test func overviewRulerRetainsAReadableDrawingBudget() {
        for seconds in [300.0, 10800, 86400] {
            let zoom = TimelineZoom.fitted(durationFrames: Int64(seconds * 25), rate: .fps25, viewportWidth: 960)
            let interval = TimelineZoom.rulerInterval(pixelsPerSecond: zoom)
            #expect(interval.isFinite && interval > 0)
            #expect(interval * zoom >= 90)
            #expect(seconds / interval < 12)
        }
        for value in [TimelineZoom.minimum, TimelineZoom.maximum, Double.nan, .infinity, -.infinity, -1] {
            let interval = TimelineZoom.rulerInterval(pixelsPerSecond: value)
            #expect(interval.isFinite && interval > 0)
        }
    }
    @Test func multiDaySetlistFitsEvenInANarrowDetachedPanel() {
        let day = ShowScene(name: "Day", startFrame: 0, durationFrames: FrameRate.fps25.framesPerDay)
        let projection = TimelineProjection(scenes: (0..<5).map { _ in ShowScene(name: day.name, startFrame: day.startFrame, durationFrames: day.durationFrames) })
        let zoom = TimelineZoom.fitted(durationFrames: projection.duration, rate: .fps25, viewportWidth: 160)
        #expect(zoom < 0.001)
        #expect(near(Double(projection.duration) / FrameRate.fps25.actual * zoom, 160))
        #expect(TimelineZoom.adjusted(zoom, command: .zoomOut) < zoom)
    }
}
