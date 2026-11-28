import XCTest
@testable import Ember

final class RepDetectorTests: XCTestCase {

    func testFullSquatCycleCountsOnce() {
        var detector = RepDetector()
        detector.setExercise("bodyweight-squat")
        XCTAssertFalse(detector.ingest(PoseFixtures.squat(kneeAngle: 175)))
        XCTAssertFalse(detector.ingest(PoseFixtures.squat(kneeAngle: 140)))
        XCTAssertFalse(detector.ingest(PoseFixtures.squat(kneeAngle: 95)))
        XCTAssertFalse(detector.ingest(PoseFixtures.squat(kneeAngle: 140)))
        XCTAssertTrue(detector.ingest(PoseFixtures.squat(kneeAngle: 170)))
        XCTAssertFalse(detector.ingest(PoseFixtures.squat(kneeAngle: 175)))
    }

    func testPartialSquatDipDoesNotCount() {
        var detector = RepDetector()
        detector.setExercise("bodyweight-squat")
        XCTAssertFalse(detector.ingest(PoseFixtures.squat(kneeAngle: 175)))
        XCTAssertFalse(detector.ingest(PoseFixtures.squat(kneeAngle: 140)))
        XCTAssertFalse(detector.ingest(PoseFixtures.squat(kneeAngle: 175)))
        XCTAssertEqual(count(on: &detector, exercise: "bodyweight-squat", sequence: [
            PoseFixtures.squat(kneeAngle: 170),
            PoseFixtures.squat(kneeAngle: 130),
            PoseFixtures.squat(kneeAngle: 170)
        ]), 0)
    }

    func testTwoSquatCyclesCountTwice() {
        var detector = RepDetector()
        detector.setExercise("bodyweight-squat")
        let cycle = [
            PoseFixtures.squat(kneeAngle: 175),
            PoseFixtures.squat(kneeAngle: 90),
            PoseFixtures.squat(kneeAngle: 170)
        ]
        XCTAssertEqual(count(on: &detector, sequence: cycle + cycle), 2)
    }

    func testPushLungeHingeAndBridgeCyclesCount() {
        XCTAssertEqual(
            count(exercise: "push-up", sequence: [
                PoseFixtures.push(elbowAngle: 170),
                PoseFixtures.push(elbowAngle: 85),
                PoseFixtures.push(elbowAngle: 170)
            ]),
            1
        )
        XCTAssertEqual(
            count(exercise: "reverse-lunge", sequence: [
                PoseFixtures.lunge(frontKnee: 170, backKnee: 170),
                PoseFixtures.lunge(frontKnee: 95, backKnee: 110),
                PoseFixtures.lunge(frontKnee: 165, backKnee: 168)
            ]),
            1
        )
        XCTAssertEqual(
            count(exercise: "good-morning", sequence: [
                PoseFixtures.hinge(hipAngle: 175),
                PoseFixtures.hinge(hipAngle: 110),
                PoseFixtures.hinge(hipAngle: 170)
            ]),
            1
        )
        XCTAssertEqual(
            count(exercise: "glute-bridge", sequence: [
                PoseFixtures.bridge(hipAngle: 100),
                PoseFixtures.bridge(hipAngle: 165),
                PoseFixtures.bridge(hipAngle: 105)
            ]),
            1
        )
    }

    func testUnsupportedMovesStayManual() {
        let manual = [
            "calf-raise", "dead-bug", "bird-dog", "bicycle-crunch",
            "shoulder-taps", "wall-sit", "mountain-climbers", "forearm-plank"
        ]
        for id in manual {
            XCTAssertNil(FormEvaluator.repCountFamily(for: id), id)
            var detector = RepDetector()
            detector.setExercise(id)
            // A large angle swing would count on a supported family, but must be ignored here.
            XCTAssertEqual(
                count(on: &detector, sequence: [
                    PoseFixtures.squat(kneeAngle: 175),
                    PoseFixtures.squat(kneeAngle: 90),
                    PoseFixtures.squat(kneeAngle: 170)
                ]),
                0,
                id
            )
        }
    }

    func testSupportedFamiliesAreMapped() {
        XCTAssertEqual(FormEvaluator.repCountFamily(for: "bodyweight-squat"), .squat)
        XCTAssertEqual(FormEvaluator.repCountFamily(for: "sit-to-stand"), .squat)
        XCTAssertEqual(FormEvaluator.repCountFamily(for: "knee-push-up"), .push)
        XCTAssertEqual(FormEvaluator.repCountFamily(for: "split-squat"), .lunge)
        XCTAssertEqual(FormEvaluator.repCountFamily(for: "single-leg-hinge"), .hinge)
        XCTAssertEqual(FormEvaluator.repCountFamily(for: "single-leg-bridge"), .bridge)
    }

    func testChangingExerciseResetsInProgressRep() {
        var detector = RepDetector()
        detector.setExercise("bodyweight-squat")
        XCTAssertFalse(detector.ingest(PoseFixtures.squat(kneeAngle: 175)))
        XCTAssertFalse(detector.ingest(PoseFixtures.squat(kneeAngle: 90)))

        detector.setExercise("push-up")
        // Standing up after the switch must not close the squat, and a partial push must not count.
        XCTAssertFalse(detector.ingest(PoseFixtures.push(elbowAngle: 170)))
        XCTAssertFalse(detector.ingest(PoseFixtures.push(elbowAngle: 130)))
        XCTAssertFalse(detector.ingest(PoseFixtures.push(elbowAngle: 170)))

        XCTAssertFalse(detector.ingest(PoseFixtures.push(elbowAngle: 80)))
        XCTAssertTrue(detector.ingest(PoseFixtures.push(elbowAngle: 170)))
    }

    func testMissingJointsDoNotCountOrResetARepInProgress() {
        var detector = RepDetector()
        detector.setExercise("bodyweight-squat")
        XCTAssertFalse(detector.ingest(PoseFixtures.squat(kneeAngle: 175)))
        XCTAssertFalse(detector.ingest(PoseFixtures.squat(kneeAngle: 90)))
        XCTAssertFalse(detector.ingest([:]))
        XCTAssertTrue(detector.ingest(PoseFixtures.squat(kneeAngle: 170)))
    }

    private func count(exercise: String, sequence: [[PoseJoint: PosePoint]]) -> Int {
        var detector = RepDetector()
        detector.setExercise(exercise)
        return count(on: &detector, sequence: sequence)
    }

    private func count(
        on detector: inout RepDetector,
        exercise: String? = nil,
        sequence: [[PoseJoint: PosePoint]]
    ) -> Int {
        if let exercise {
            detector.setExercise(exercise)
        }
        return sequence.reduce(0) { total, joints in
            total + (detector.ingest(joints) ? 1 : 0)
        }
    }
}

private enum PoseFixtures {
    static func squat(kneeAngle: Double) -> [PoseJoint: PosePoint] {
        let left = limb(vertex: (0.42, 0.50), angle: kneeAngle)
        let right = limb(vertex: (0.58, 0.50), angle: kneeAngle)
        return points(
            leftHip: left.start, rightHip: right.start,
            leftKnee: left.vertex, rightKnee: right.vertex,
            leftAnkle: left.end, rightAnkle: right.end
        )
    }

    static func push(elbowAngle: Double) -> [PoseJoint: PosePoint] {
        let left = limb(vertex: (0.38, 0.55), angle: elbowAngle)
        let right = limb(vertex: (0.62, 0.55), angle: elbowAngle)
        return points(
            leftShoulder: left.start, rightShoulder: right.start,
            leftElbow: left.vertex, rightElbow: right.vertex,
            leftWrist: left.end, rightWrist: right.end
        )
    }

    static func lunge(frontKnee: Double, backKnee: Double) -> [PoseJoint: PosePoint] {
        let left = limb(vertex: (0.40, 0.48), angle: frontKnee)
        let right = limb(vertex: (0.62, 0.52), angle: backKnee)
        return points(
            leftHip: left.start, rightHip: right.start,
            leftKnee: left.vertex, rightKnee: right.vertex,
            leftAnkle: left.end, rightAnkle: right.end
        )
    }

    static func hinge(hipAngle: Double) -> [PoseJoint: PosePoint] {
        let left = limb(vertex: (0.45, 0.55), angle: hipAngle)
        let right = limb(vertex: (0.55, 0.55), angle: hipAngle)
        return points(
            leftShoulder: left.start, rightShoulder: right.start,
            leftHip: left.vertex, rightHip: right.vertex,
            leftKnee: left.end, rightKnee: right.end
        )
    }

    static func bridge(hipAngle: Double) -> [PoseJoint: PosePoint] {
        hinge(hipAngle: hipAngle)
    }

    /// Places start-vertex-end so the angle at the vertex is `angle` degrees.
    private static func limb(vertex: (Double, Double), angle: Double, length: Double = 0.2) -> (start: (Double, Double), vertex: (Double, Double), end: (Double, Double)) {
        let radians = angle * .pi / 180
        let start = (vertex.0 + length * sin(radians), vertex.1 - length * cos(radians))
        let end = (vertex.0, vertex.1 - length)
        return (start, vertex, end)
    }

    private static func point(_ pair: (Double, Double)) -> PosePoint {
        PosePoint(x: pair.0, y: pair.1, confidence: 1)
    }

    private static func points(
        leftShoulder: (Double, Double)? = nil,
        rightShoulder: (Double, Double)? = nil,
        leftElbow: (Double, Double)? = nil,
        rightElbow: (Double, Double)? = nil,
        leftWrist: (Double, Double)? = nil,
        rightWrist: (Double, Double)? = nil,
        leftHip: (Double, Double)? = nil,
        rightHip: (Double, Double)? = nil,
        leftKnee: (Double, Double)? = nil,
        rightKnee: (Double, Double)? = nil,
        leftAnkle: (Double, Double)? = nil,
        rightAnkle: (Double, Double)? = nil
    ) -> [PoseJoint: PosePoint] {
        var joints: [PoseJoint: PosePoint] = [:]
        func put(_ joint: PoseJoint, _ pair: (Double, Double)?) {
            guard let pair else { return }
            joints[joint] = point(pair)
        }
        put(.leftShoulder, leftShoulder)
        put(.rightShoulder, rightShoulder)
        put(.leftElbow, leftElbow)
        put(.rightElbow, rightElbow)
        put(.leftWrist, leftWrist)
        put(.rightWrist, rightWrist)
        put(.leftHip, leftHip)
        put(.rightHip, rightHip)
        put(.leftKnee, leftKnee)
        put(.rightKnee, rightKnee)
        put(.leftAnkle, leftAnkle)
        put(.rightAnkle, rightAnkle)
        return joints
    }
}
