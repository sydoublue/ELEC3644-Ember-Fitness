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
