import Testing
@testable import KosaCore

@Suite struct TimelineEditingTests {
    @Test func draggingCannotOverlapOtherCameraOnSameOutput() {
        let shot = Shot(sourceID: 1, startFrame: 10, durationFrames: 20)
        let other = Shot(sourceID: 2, startFrame: 40, durationFrames: 20)
        let result = TimelineEditing.move(shot, to: 35, within: 0..<100, neighbours: [shot, other])
        #expect(result?.startFrame == 20)
    }
    @Test func magnetSnapsBothClipEdges() {
        let shot = Shot(sourceID: 1, startFrame: 10, durationFrames: 20)
        let other = Shot(sourceID: 2, startFrame: 40, durationFrames: 20)
        #expect(TimelineEditing.move(shot, to: 18, within: 0..<100, neighbours: [other], snapFrames: 3)?.startFrame == 20)
        #expect(TimelineEditing.move(shot, to: 63, within: 0..<100, neighbours: [other], snapFrames: 3)?.startFrame == 60)
    }
    @Test func separateOutputsCanUseSameCameraAtSameTime() {
        let shot = Shot(sourceID: 1, startFrame: 10, durationFrames: 20)
        let preview = Shot(sourceID: 1, startFrame: 10, durationFrames: 20, route: .init(kind: .preview))
        let aux = Shot(sourceID: 1, startFrame: 10, durationFrames: 20, route: .init(kind: .aux))
        #expect(TimelineEditing.move(shot, to: 10, within: 0..<100, neighbours: [preview, aux])?.startFrame == 10)
    }
    @Test func resizingClampsToNeighbourAndKeepsMinimumOneFrame() {
        let shot = Shot(sourceID: 1, startFrame: 10, durationFrames: 20)
        let next = Shot(sourceID: 2, startFrame: 40, durationFrames: 20)
        #expect(TimelineEditing.resizeEnd(shot, to: 80, within: 0..<100, neighbours: [next])?.endFrame == 40)
        #expect(TimelineEditing.resizeEnd(shot, to: 0, within: 0..<100, neighbours: [next])?.durationFrames == 1)
        #expect(TimelineEditing.resizeEnd(shot, to: 38, within: 0..<100, neighbours: [next], snapFrames: 3)?.endFrame == 40)
    }
    @Test func fullRouteCannotAcceptMoveAndSceneBoundaryClamps() {
        let shot = Shot(sourceID: 1, startFrame: 0, durationFrames: 20)
        let full = Shot(sourceID: 2, startFrame: 0, durationFrames: 100)
        #expect(TimelineEditing.move(shot, to: 50, within: 0..<100, neighbours: [full]) == nil)
        #expect(TimelineEditing.move(shot, to: 100, within: 0..<100, neighbours: [])?.startFrame == 80)
    }
    @Test func markerDragSnapsAndStaysInsideScene() {
        let marker = TimelineMarker(frame: 10, title: "Beat")
        #expect(TimelineEditing.moveMarker(marker, to: 38, within: 0..<100, edges: [40], snapFrames: 3).frame == 40)
        #expect(TimelineEditing.moveMarker(marker, to: 200, within: 0..<100, edges: []).frame == 99)
    }
}
