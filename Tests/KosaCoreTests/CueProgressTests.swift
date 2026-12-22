import Testing
import KosaCore

struct CueProgressTests {
    @Test(arguments: [(-5.0, 1.0), (0.0, 1.0), (7.5, 0.5), (15.0, 0.0), (100.0, 0.0)])
    func countdownUsesPreparationWindow(_ input: (Double, Double)) {
        #expect(CueProgress.fraction(remainingSeconds: input.0, windowSeconds: 15) == input.1)
    }
    @Test func invalidValuesNeverEnterDrawingGeometry() {
        #expect(CueProgress.fraction(remainingSeconds: .infinity, windowSeconds: 15) == 0)
        #expect(CueProgress.fraction(remainingSeconds: .nan, windowSeconds: 15) == 0)
        #expect(CueProgress.fraction(remainingSeconds: 7.5, windowSeconds: .nan) == 0.5)
        #expect(CueProgress.fraction(remainingSeconds: 60, windowSeconds: 1_000) == 0.5)
        #expect(CueProgress.fraction(remainingSeconds: 0.5, windowSeconds: -1) == 0.5)
    }
    @Test func activeCueIsFullIndependentOfWindow() {
        #expect(CueProgress.fraction(remainingSeconds: 0, windowSeconds: 15, active: true) == 1)
    }
}
