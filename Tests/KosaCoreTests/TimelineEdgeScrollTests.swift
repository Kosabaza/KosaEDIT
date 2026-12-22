import Testing
@testable import KosaCore

@Suite struct TimelineEdgeScrollTests {
    @Test func directionsAndCentre() {
        #expect(TimelineEdgeScroll.velocity(pointerX: 0, viewportWidth: 800) == -900)
        #expect(TimelineEdgeScroll.velocity(pointerX: 800, viewportWidth: 800) == 900)
        #expect(TimelineEdgeScroll.velocity(pointerX: 400, viewportWidth: 800) == 0)
        #expect(TimelineEdgeScroll.velocity(pointerX: 28, viewportWidth: 800) == -450)
        #expect(TimelineEdgeScroll.velocity(pointerX: 772, viewportWidth: 800) == 450)
    }
    @Test func refreshRateDoesNotChangeSpeed() {
        var a = 500.0, b = 500.0
        for _ in 0..<60 { a = TimelineEdgeScroll.offset(current: a, pointerX: 800, viewportWidth: 800, documentWidth: 10_000, elapsed: 1.0 / 60) }
        for _ in 0..<30 { b = TimelineEdgeScroll.offset(current: b, pointerX: 800, viewportWidth: 800, documentWidth: 10_000, elapsed: 1.0 / 30) }
        #expect(abs(a - b) < 0.00001 && abs(a - 1400) < 0.00001)
    }
    @Test func boundsAndStalledDisplayAreSafe() {
        #expect(TimelineEdgeScroll.offset(current: 0, pointerX: -500, viewportWidth: 800, documentWidth: 1000, elapsed: 1) == 0)
        #expect(TimelineEdgeScroll.offset(current: 190, pointerX: 800, viewportWidth: 800, documentWidth: 1000, elapsed: 1) == 200)
        #expect(TimelineEdgeScroll.offset(current: 0, pointerX: 800, viewportWidth: 800, documentWidth: 10_000, elapsed: 10) == 45)
        #expect(TimelineEdgeScroll.offset(current: 0, pointerX: 800, viewportWidth: 0, documentWidth: 10_000, elapsed: 1) == 0)
        #expect(TimelineEdgeScroll.velocity(pointerX: .nan, viewportWidth: 800) == 0)
    }
}
