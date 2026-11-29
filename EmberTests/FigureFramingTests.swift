import XCTest
@testable import Ember

final class FigureFramingTests: XCTestCase {
    private let padding = FigureMotion.framePadding
    private let epsilon = 0.001

    /// Motions whose unfitted drawing extends past the padded preview frame.
    private let overflowing: [MotionKind] = [
        .jumpSquat, .jumpingJack, .sideLegLift, .bridge, .singleBridge,
        .superman, .pushUp, .plank, .deadBug, .birdDog,
        .hollowHold, .wallAngel, .inchworm, .figure4, .calfRaise,
        .goodMorning, .kneePush, .declinePush, .crunch
    ]

    func testOverflowingMotionsAreBroughtInsideThePreview() {
        for kind in overflowing {
            let motion = FigureMotion.motion(for: kind)
            let raw = motion.drawingBounds()
            XCTAssertFalse(isComfortablyInside(raw), "\(kind.rawValue) should need framing, bounds=\(raw)")
            let framing = motion.framing()
            XCTAssertNotEqual(framing, .identity, "\(kind.rawValue) should not keep identity framing")
            let fitted = framing.apply(raw)
            XCTAssertTrue(isComfortablyInside(fitted), "\(kind.rawValue) still overflows after framing: \(fitted)")
        }
    }

    func testEveryMotionFitsAfterFraming() {
        for kind in MotionKind.allCases {
            let motion = FigureMotion.motion(for: kind)
            let fitted = motion.framing().apply(motion.drawingBounds())
            XCTAssertTrue(isComfortablyInside(fitted), "\(kind.rawValue) overflows after framing: \(fitted)")
        }
    }

    func testComfortableMotionsKeepIdentityFraming() {
        for kind in [MotionKind.squat, .neckTilt, .shoulderRoll, .hipCircles, .pikePush] {
            let framing = FigureMotion.motion(for: kind).framing()
            XCTAssertEqual(framing, .identity, "\(kind.rawValue) should stay unchanged")
        }
    }

    func testHighKneesFitsWithoutScaling() {
        let framing = FigureMotion.motion(for: .highKnees).framing()
        XCTAssertEqual(framing, .identity, "high knees should stay at standing size after the ground-path fix")
    }

    func testEveryMotionKindIsTaggedFrontOrSide() {
        let front: Set<MotionKind> = [
            .jumpingJack, .skater, .sidePlank,
            .armCircles, .wallAngel, .hipCircles,
            .neckTilt, .shoulderRoll, .crossBody, .wristCircles
        ]
        XCTAssertEqual(Set(MotionKind.allCases.filter { $0.previewView == .front }), front)
        XCTAssertEqual(Set(MotionKind.allCases.filter { $0.previewView == .side }),
                       Set(MotionKind.allCases).subtracting(front))
        XCTAssertEqual(MotionKind.allCases.count, front.count + Set(MotionKind.allCases).subtracting(front).count)
        XCTAssertEqual(MotionPreviewView.front.title, "Front")
        XCTAssertEqual(MotionPreviewView.side.title, "Side")
        XCTAssertEqual(MotionKind.highKnees.previewView, .side, "high knees stay side so knee height reads clearly")
    }

    func testFrontTaggedMotionsUseFrontPoses() {
        for kind in MotionKind.allCases {
            let motion = FigureMotion.motion(for: kind)
            XCTAssertFalse(motion.frames.isEmpty, "\(kind.rawValue) should have frames")
            for (index, frame) in motion.frames.enumerated() {
                if kind.previewView == .front {
                    XCTAssertEqual(frame.sw, FigureMotion.frontShoulderWidth, accuracy: epsilon,
                                   "\(kind.rawValue) frame \(index) should use front shoulder width")
                    XCTAssertEqual(frame.hw, FigureMotion.frontHipWidth, accuracy: epsilon,
                                   "\(kind.rawValue) frame \(index) should use front hip width")
                } else {
                    XCTAssertEqual(frame.sw, 0, accuracy: epsilon, "\(kind.rawValue) frame \(index) should be a side pose")
                    XCTAssertEqual(frame.hw, 0, accuracy: epsilon, "\(kind.rawValue) frame \(index) should be a side pose")
                }
            }
        }
    }

    func testSkaterKeepsStandingSizeInsideThePreview() {
        XCTAssertEqual(MotionKind.skater.previewView, .front)
        let squat = FigureMotion.motion(for: .squat)
        let squatHeight = squat.framing().apply(squat.drawingBounds()).height
        let motion = FigureMotion.motion(for: .skater)
        let framing = motion.framing()
        let fitted = framing.apply(motion.drawingBounds())
        XCTAssertEqual(framing.scale, 1, accuracy: epsilon, "skater should not be scaled down")
        XCTAssertTrue(isComfortablyInside(fitted), "skater still overflows after framing: \(fitted)")
        XCTAssertGreaterThan(fitted.height, squatHeight - 0.04, "skater should stay close to standing height (squat \(squatHeight), skater \(fitted.height))")
        XCTAssertLessThan(motion.drawingBounds().width, 1, "skater travel should stay within the unit square")
        XCTAssertTrue(motion.frames.allSatisfy { $0.anchor == .hip }, "skater frames must share a hip anchor")
        XCTAssertTrue(motion.frames.allSatisfy { $0.sw == FigureMotion.frontShoulderWidth }, "skater should be drawn from the front")
    }


    func testJointsStayOnOrAboveTheGround() {
        let groundEpsilon = 0.008
        let samples = 64
        for kind in MotionKind.allCases {
            let motion = FigureMotion.motion(for: kind)
            for i in 0...samples {
                let joints = motion.pose(at: motion.cycle * Double(i) / Double(samples)).joints
                let contacts: [(String, CGPoint)] = [
                    ("footN", joints.footN), ("footF", joints.footF),
                    ("handN", joints.handN), ("handF", joints.handF),
                    ("kneeN", joints.kneeN), ("kneeF", joints.kneeF),
                    ("elbowN", joints.elbowN), ("elbowF", joints.elbowF),
                    ("hip", joints.hip), ("head", joints.head)
                ]
                for (name, point) in contacts {
                    XCTAssertLessThanOrEqual(
                        point.y, FigureMotion.ground + groundEpsilon,
                        "\(kind.rawValue) \(name) goes through the ground at sample \(i) (y=\(point.y), ground=\(FigureMotion.ground))"
                    )
                }
            }
        }
    }

    func testSkaterCycleIsSlowerAndHoldsTheLanding() {
        let motion = FigureMotion.motion(for: .skater)
        XCTAssertGreaterThanOrEqual(motion.cycle, 3.0, "skater cycle should be slower than the old 1.4s hop")
        XCTAssertGreaterThanOrEqual(motion.frames.count, 6, "skater should use enough keyframes for a land-hold-push path")
        XCTAssertEqual(motion.framing().scale, 1, accuracy: epsilon)
        var holds = 0
        if motion.frames.count >= 2 {
            for i in 0..<(motion.frames.count - 1) {
                if posesMatch(motion.frames[i], motion.frames[i + 1]) {
                    holds += 1
                }
            }
        }
        XCTAssertGreaterThanOrEqual(holds, 2, "skater should hold the landing on both sides")
    }

    func testRepWorkPinsASmallerRingAboveTheControls() {
        XCTAssertEqual(ActiveSessionLayout.ringDiameter(isRepWork: false), 190)
        XCTAssertEqual(ActiveSessionLayout.ringDiameter(isRepWork: true), 160)
        XCTAssertFalse(ActiveSessionLayout.pinsTimerAboveControls(phase: .work, isRepWork: false))
        XCTAssertTrue(ActiveSessionLayout.pinsTimerAboveControls(phase: .work, isRepWork: true))
    }

    func testRestPinsTheCountdownAboveTheControls() {
        // Rest uses the full 190pt ring, reserved above the rest buttons.
        XCTAssertEqual(ActiveSessionLayout.ringDiameter(isRepWork: false), 190)
        XCTAssertTrue(ActiveSessionLayout.pinsTimerAboveControls(phase: .rest, isRepWork: false))
        // Timed work and get-ready keep the ring in the scrolling stack.
        XCTAssertFalse(ActiveSessionLayout.pinsTimerAboveControls(phase: .work, isRepWork: false))
        XCTAssertFalse(ActiveSessionLayout.pinsTimerAboveControls(phase: .getReady, isRepWork: false))
        XCTAssertFalse(ActiveSessionLayout.pinsTimerAboveControls(phase: .finished, isRepWork: false))
    }


    private func posesMatch(_ a: FigurePose, _ b: FigurePose) -> Bool {
        let keys: [(Double, Double)] = [
            (a.torso, b.torso), (a.head, b.head),
            (a.uaN, b.uaN), (a.faN, b.faN), (a.uaF, b.uaF), (a.faF, b.faF),
            (a.thN, b.thN), (a.shN, b.shN), (a.thF, b.thF), (a.shF, b.shF),
            (a.ax, b.ax), (a.ay, b.ay)
        ]
        return a.anchor == b.anchor && keys.allSatisfy { abs($0.0 - $0.1) < 0.02 }
    }

    private func isComfortablyInside(_ rect: CGRect) -> Bool {
        rect.minX >= padding - epsilon
            && rect.minY >= padding - epsilon
            && rect.maxX <= 1 - padding + epsilon
            && rect.maxY <= 1 - padding + epsilon
    }
}
