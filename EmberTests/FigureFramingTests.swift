import XCTest
@testable import Ember

final class FigureFramingTests: XCTestCase {
    private let padding = FigureMotion.framePadding
    private let epsilon = 0.001

    /// Motions whose unfitted drawing extends past the padded preview frame.
    private let overflowing: [MotionKind] = [
        .highKnees, .jumpSquat, .jumpingJack, .sideLegLift, .bridge, .singleBridge,
        .superman, .skater, .pushUp, .plank, .mountainClimber, .deadBug, .birdDog,
        .hollowHold, .wallAngel, .catCow, .inchworm, .figure4, .calfRaise,
        .goodMorning, .kneePush, .declinePush, .sidePlank, .crunch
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

    func testHighKneesNeededAVerticalCorrection() {
        let motion = FigureMotion.motion(for: .highKnees)
        XCTAssertGreaterThan(motion.drawingBounds().maxY, 1, "high knees should overflow the bottom before framing")
        let framing = motion.framing()
        XCTAssertLessThan(framing.scale, 1)
        XCTAssertLessThanOrEqual(framing.apply(motion.drawingBounds()).maxY, 1 - padding + epsilon)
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

    func testRepWorkPinsASmallerRingAboveTheControls() {
        XCTAssertEqual(ActiveSessionLayout.ringDiameter(isRepWork: false), 190)
        XCTAssertEqual(ActiveSessionLayout.ringDiameter(isRepWork: true), 160)
        XCTAssertFalse(ActiveSessionLayout.pinsTimerAboveControls(isRepWork: false))
        XCTAssertTrue(ActiveSessionLayout.pinsTimerAboveControls(isRepWork: true))
    }

    private func isComfortablyInside(_ rect: CGRect) -> Bool {
        rect.minX >= padding - epsilon
            && rect.minY >= padding - epsilon
            && rect.maxX <= 1 - padding + epsilon
            && rect.maxY <= 1 - padding + epsilon
    }
}
