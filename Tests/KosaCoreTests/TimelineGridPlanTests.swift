import Foundation
import Testing
@testable import KosaCore

@Suite struct TimelineGridPlanTests {
    @Test func ordinaryBeatSpacingAndPhaseArePreserved() throws {
        let interval = try #require(TimelineBeatGrid.intervalSeconds(bpm: 120))
        let grid = try #require(TimelineGridPlan(pixels: 80..<500, pixelsPerSecond: 70, intervalSeconds: interval))
        #expect(grid.firstPixel == 70)
        #expect(grid.stepPixels == 35)
        #expect(grid.count == 13)
        #expect(grid.pixel(at: 0) == -10)
        #expect(TimelineBeatGrid.frameDelta(pixels: 35, pixelsPerSecond: 70, rate: .fps25, bpm: 120, snapToBeat: true) == 12)
        #expect(TimelineBeatGrid.frameDelta(pixels: -35, pixelsPerSecond: 70, rate: .fps25, bpm: 120, snapToBeat: true) == -12)
    }

    @Test func enormousTemposHaveABoundedDrawingBudgetAndSafeFrameSnapping() throws {
        for bpm in [1e6, 1e100, 1e300, Double.greatestFiniteMagnitude] {
            let interval = try #require(TimelineBeatGrid.intervalSeconds(bpm: bpm))
            for zoom in [10.0, 70, 220] {
                let grid = try #require(TimelineGridPlan(pixels: 1700..<37700, pixelsPerSecond: zoom, intervalSeconds: interval))
                #expect(grid.count <= 2048)
                #expect(grid.stepPixels >= 6)
                #expect((0..<grid.count).allSatisfy { grid.pixel(at: $0).isFinite })
                #expect(TimelineBeatGrid.frameDelta(pixels: 1700, pixelsPerSecond: zoom, rate: .fps25, bpm: bpm, snapToBeat: true) == Int64((1700 / zoom * 25).rounded()))
            }
        }
    }

    @Test func invalidTempoAndGeometryNeverCreateANonfiniteStrideOrIntegerConversion() {
        for bpm in [Double.nan, .infinity, -.infinity, 0, -1] {
            #expect(TimelineBeatGrid.intervalSeconds(bpm: bpm) == nil)
            #expect(TimelineBeatGrid.frameDelta(pixels: 35, pixelsPerSecond: 70, rate: .fps25, bpm: bpm, snapToBeat: true) == 13)
        }
        for zoom in [Double.nan, .infinity, -.infinity, 0, -1] {
            #expect(TimelineGridPlan(pixels: 0..<100, pixelsPerSecond: zoom, intervalSeconds: 1) == nil)
            #expect(TimelineBeatGrid.frameDelta(pixels: 35, pixelsPerSecond: zoom, rate: .fps25, bpm: 120, snapToBeat: true) == nil)
        }
        #expect(TimelineGridPlan(pixels: 0..<100, pixelsPerSecond: 70, intervalSeconds: .nan) == nil)
        #expect(TimelineBeatGrid.frameDelta(pixels: .infinity, pixelsPerSecond: 70, rate: .fps25, bpm: 120, snapToBeat: true) == nil)
        #expect(TimelineBeatGrid.frameDelta(pixels: Double.greatestFiniteMagnitude, pixelsPerSecond: 10, rate: .fps25, bpm: 120, snapToBeat: true) == nil)
    }

    @Test func decimatedLinesStillCoincideWithOriginalBeats() throws {
        let grid = try #require(TimelineGridPlan(pixels: 105..<400, pixelsPerSecond: 10, intervalSeconds: 0.5))
        #expect(grid.stepPixels == 10)
        #expect(grid.firstPixel == 100)
        #expect((0..<grid.count).allSatisfy { grid.pixel(at: $0) >= -10 })
    }
}
