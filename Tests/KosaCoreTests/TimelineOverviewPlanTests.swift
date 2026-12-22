import Foundation
import Testing
@testable import KosaCore

@Suite struct TimelineOverviewPlanTests {
    @Test func fortyThousandDenseCutsUseAPixelBudgetWithoutMutatingShots() {
        let shots = (0..<40_000).map { Shot(sourceID: $0 % 10 + 1, startFrame: Int64($0 * 6), durationFrames: 6, enabled: $0 % 9 != 0) }
        let before = shots
        for width in [340.0, 700, 1200, 20_000] {
            let plan = TimelineOverviewPlan(shots: shots, frames: 0..<240_000, pixelWidth: width)
            #expect(plan.columnCount == min(4096, Int(width)))
            #expect(plan.runs.count <= plan.columnCount)
            #expect(plan.runs.allSatisfy { !$0.columns.isEmpty && $0.columns.lowerBound >= 0 && $0.columns.upperBound <= plan.columnCount && (1...10).contains($0.sourceID) })
            #expect(plan.runs.reduce(0) { $0 + $1.columns.count } == plan.columnCount)
        }
        #expect(shots == before)
    }

    @Test func gapsAndDisabledSourceColorsRemainSeparateRuns() {
        let shots = [Shot(sourceID: 1, startFrame: 0, durationFrames: 20), Shot(sourceID: 2, startFrame: 40, durationFrames: 20, enabled: false), Shot(sourceID: 1, startFrame: 80, durationFrames: 20)]
        let plan = TimelineOverviewPlan(shots: shots, frames: 0..<100, pixelWidth: 10)
        #expect(plan.runs == [.init(columns: 0..<2, sourceID: 1, enabled: true), .init(columns: 4..<6, sourceID: 2, enabled: false), .init(columns: 8..<10, sourceID: 1, enabled: true)])
        #expect(plan.pixelRange(for: plan.runs[1]) == 4..<6)
    }

    @Test func dominantTemporalCoverageChoosesColorWhileClicksRemainExact() {
        let first = Shot(sourceID: 1, startFrame: 0, durationFrames: 6)
        let brief = Shot(sourceID: 2, startFrame: 6, durationFrames: 4)
        let shots = [first, brief]
        let plan = TimelineOverviewPlan(shots: shots, frames: 0..<10, pixelWidth: 1)
        #expect(plan.runs == [.init(columns: 0..<1, sourceID: 1, enabled: true)])
        let frame = plan.frame(atPixel: 0.9)
        #expect(frame == 9)
        #expect(shots.first { $0.startFrame <= frame! && $0.endFrame > frame! }?.id == brief.id)
        #expect(plan.frame(atPixel: 0) == 0)
        #expect(plan.frame(atPixel: 1) == nil)
    }

    @Test func coverageFromSeveralTinyShotsOfOneSourceCombines() {
        let shots = [Shot(sourceID: 1, startFrame: 0, durationFrames: 3), Shot(sourceID: 2, startFrame: 3, durationFrames: 4), Shot(sourceID: 1, startFrame: 7, durationFrames: 3)]
        #expect(TimelineOverviewPlan(shots: shots, frames: 0..<10, pixelWidth: 1).runs.first?.sourceID == 1)
    }

    @Test func longSpansAndViewportClippingKeepRealPositions() {
        let shots = [Shot(sourceID: 1, startFrame: 0, durationFrames: 500), Shot(sourceID: 2, startFrame: 500, durationFrames: 500)]
        let plan = TimelineOverviewPlan(shots: shots, frames: 400..<600, pixelWidth: 80)
        #expect(plan.runs == [.init(columns: 0..<40, sourceID: 1, enabled: true), .init(columns: 40..<80, sourceID: 2, enabled: true)])
        #expect(plan.frame(atPixel: 40) == 500)
    }

    @Test func onlyHalfOpenVisibleShotsReachTheOverview() {
        let shots = [Shot(sourceID: 1, startFrame: 0, durationFrames: 100), Shot(sourceID: 2, startFrame: 100, durationFrames: 100), Shot(sourceID: 3, startFrame: 200, durationFrames: 100)]
        let plan = TimelineOverviewPlan(shots: shots, frames: 100..<200, pixelWidth: 20)
        #expect(plan.runs == [.init(columns: 0..<20, sourceID: 2, enabled: true)])
    }

    @Test func enabledCoverageWinsAnExactTieWithDisabledCoverage() {
        let shots = [Shot(sourceID: 1, startFrame: 0, durationFrames: 5, enabled: false), Shot(sourceID: 2, startFrame: 5, durationFrames: 5)]
        #expect(TimelineOverviewPlan(shots: shots, frames: 0..<10, pixelWidth: 1).runs.first?.sourceID == 2)
    }

    @Test func unorderedInputRetainsSourceCoverageAndChronologicalTieBreaks() {
        let shots = [Shot(sourceID: 1, startFrame: 0, durationFrames: 50), Shot(sourceID: 2, startFrame: 50, durationFrames: 50)]
        #expect(TimelineOverviewPlan(shots: shots, frames: 0..<100, pixelWidth: 20).runs == TimelineOverviewPlan(shots: shots.reversed(), frames: 0..<100, pixelWidth: 20).runs)
    }

    @Test func overlappingImportedLongSpansStayBoundedAndRevealLatestSource() {
        let shots = (0..<40_000).map { Shot(sourceID: $0 % 40 + 1, startFrame: 0, durationFrames: 100_000) }
        let plan = TimelineOverviewPlan(shots: shots, frames: 0..<100_000, pixelWidth: 700)
        #expect(plan.columnCount == 700 && plan.runs.count == 1)
        #expect(plan.runs[0].sourceID == 40)
        #expect(plan.runs[0].columns == 0..<700)
    }

    @Test func invalidSizesAndInvalidShotIntervalsCannotOverflowGeometry() {
        let shots = [Shot(sourceID: 1, startFrame: Int64.max - 1, durationFrames: 10), Shot(sourceID: 2, startFrame: 20, durationFrames: 0)]
        for width in [Double.nan, .infinity, -.infinity, 0, -1] {
            let plan = TimelineOverviewPlan(shots: shots, frames: 0..<100, pixelWidth: width)
            #expect(plan.columnCount == 0 && plan.runs.isEmpty && plan.frame(atPixel: 0) == nil)
        }
        #expect(TimelineOverviewPlan(shots: shots, frames: 0..<100, pixelWidth: 100).runs.isEmpty)
        #expect(TimelineOverviewPlan(shots: [], frames: 10..<10, pixelWidth: 100).columnCount == 0)
        #expect(TimelineOverviewPlan(shots: [], frames: 0..<10, pixelWidth: 100, maximumColumns: 0).columnCount == 0)
    }

    @Test func columnCapAndFractionalPixelWidthsRemainFinite() {
        let shots = [Shot(sourceID: 1, startFrame: 0, durationFrames: 10)]
        let plan = TimelineOverviewPlan(shots: shots, frames: 0..<10, pixelWidth: 20.5, maximumColumns: 4)
        #expect(plan.columnCount == 4 && plan.runs.count == 1)
        #expect(plan.pixelRange(for: plan.runs[0]) == 0..<20.5)
        #expect(plan.frame(atPixel: .nan) == nil && plan.frame(atPixel: -1) == nil)
    }
}
