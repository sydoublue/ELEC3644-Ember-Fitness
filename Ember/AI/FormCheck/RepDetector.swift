import Foundation

/// Counts completed reps from the live Form Check pose stream.
/// Uses a down-then-up (or up-then-down) angle cycle with hysteresis so a partial dip does not count.
nonisolated struct RepDetector: Equatable, Sendable {
    private var exerciseId = ""
    private var family: RepCountFamily?
    private var reachedTarget = false

    mutating func setExercise(_ id: String) {
        guard exerciseId != id else { return }
        exerciseId = id
        family = FormEvaluator.repCountFamily(for: id)
        reachedTarget = false
    }

    mutating func reset() {
        reachedTarget = false
    }

    /// Returns true when a full cycle has just completed.
    mutating func ingest(_ joints: [PoseJoint: PosePoint]) -> Bool {
        guard let family,
              let metric = FormEvaluator.repMetric(family: family, exerciseId: exerciseId, joints: joints) else {
            return false
        }
        let thresholds = Self.thresholds(for: family)
        if !reachedTarget {
            if thresholds.hasReachedTarget(metric) {
                reachedTarget = true
            }
            return false
        }
        if thresholds.hasReturned(metric) {
            reachedTarget = false
            return true
        }
        return false
    }

    private struct Thresholds {
        var target: Double
        var returnValue: Double
        /// True when the working end of the movement is a smaller angle (squat, push, lunge, hinge).
        var targetIsLower: Bool

        func hasReachedTarget(_ metric: Double) -> Bool {
            targetIsLower ? metric <= target : metric >= target
        }

        func hasReturned(_ metric: Double) -> Bool {
            targetIsLower ? metric >= returnValue : metric <= returnValue
        }
    }

    /// Thresholds follow the existing Form Check angle rules, with a wide gap so one frame cannot count twice.
    private static func thresholds(for family: RepCountFamily) -> Thresholds {
        switch family {
        case .squat:
            // Depth looks right at ≤115°, standing tall at ≥155°.
            Thresholds(target: 115, returnValue: 155, targetIsLower: true)
        case .push:
            // Chest down at ≤100° elbow, arms straight at ≥155°.
            Thresholds(target: 100, returnValue: 155, targetIsLower: true)
        case .lunge:
            // Front thigh about level at ≤115°, standing at ≥155°.
            Thresholds(target: 115, returnValue: 155, targetIsLower: true)
        case .hinge:
            // Hinge looks right at ≤125° hip, standing at ≥160°.
            Thresholds(target: 125, returnValue: 160, targetIsLower: true)
        case .bridge:
            // Hips open at the top at ≥150°, hips down at ≤120°.
            Thresholds(target: 150, returnValue: 120, targetIsLower: false)
        }
    }
}
