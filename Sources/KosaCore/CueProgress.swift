import Foundation

/// A fixed look-ahead window gives every operator the same preparation scale.
/// Seeking backwards or reverse playback naturally reduces the filled region.
public enum CueProgress {
    public static func fraction(remainingSeconds: Double, windowSeconds: Double, active: Bool = false) -> Double {
        if active { return 1 }
        guard remainingSeconds.isFinite else { return 0 }
        let window = windowSeconds.isFinite ? min(120, max(1, windowSeconds)) : 15
        return min(1, max(0, 1 - remainingSeconds / window))
    }
}
