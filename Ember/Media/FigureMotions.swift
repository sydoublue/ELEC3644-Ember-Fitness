import CoreGraphics

/// A stick-figure pose described by joint angles (degrees).
/// Direction convention: 0° = up, 90° = right, 180° = down, 270° = left. Side views face right.
/// "N" = near limb (drawn solid), "F" = far limb (drawn faded). In front views N is screen-right.
struct FigurePose {
    enum Anchor { case hip, footN, footF, handN, elbowN, kneeN }

    var torso: Double = 0, head: Double = 0
    var uaN: Double = 180, faN: Double = 180, uaF: Double = 180, faF: Double = 180
    var thN: Double = 180, shN: Double = 180, thF: Double = 180, shF: Double = 180
    /// Shoulder / hip width — 0 for side views.
    var sw: Double = 0, hw: Double = 0
    var backCurve: Double = 0
    var anchor: Anchor = .footN
    var ax: Double = 0.5, ay: Double = FigureMotion.ground

    func lerp(to b: FigurePose, _ t: Double) -> FigurePose {
        func m(_ x: Double, _ y: Double) -> Double { x + (y - x) * t }
        func angle(_ x: Double, _ y: Double) -> Double {
            let delta = (y - x + 540).truncatingRemainder(dividingBy: 360) - 180
            return x + delta * t
        }
        var p = self
        p.torso = angle(torso, b.torso); p.head = angle(head, b.head)
        p.uaN = angle(uaN, b.uaN); p.faN = angle(faN, b.faN); p.uaF = angle(uaF, b.uaF); p.faF = angle(faF, b.faF)
        p.thN = angle(thN, b.thN); p.shN = angle(shN, b.shN); p.thF = angle(thF, b.thF); p.shF = angle(shF, b.shF)
        p.sw = m(sw, b.sw); p.hw = m(hw, b.hw)
        p.backCurve = m(backCurve, b.backCurve)
        if anchor == b.anchor {
            p.ax = m(ax, b.ax); p.ay = m(ay, b.ay)
        } else {
            let start = joints.hip, end = b.joints.hip
            p.anchor = .hip
            p.ax = m(start.x, end.x); p.ay = m(start.y, end.y)
        }
        return p
    }
}

/// Joint positions in a unit square (0...1, y down).
struct FigureJoints {
    var hip, shoulderC, shoulderN, shoulderF, hipN, hipF, neck, head: CGPoint
    var elbowN, handN, elbowF, handF, kneeN, footN, kneeF, footF: CGPoint

    /// Place the palms on a support while retaining the upper-arm and forearm lengths.
    mutating func plantHands(at target: CGPoint) {
        func arm(from shoulder: CGPoint) -> (CGPoint, CGPoint) {
            let dx = target.x - shoulder.x, dy = target.y - shoulder.y
            let distance = hypot(dx, dy)
            guard distance > 0 else { return (shoulder, shoulder) }
            let upper = FigureLengths.upperArm, lower = FigureLengths.forearm
            let reach = min(max(distance, abs(upper - lower)), upper + lower)
            let x = dx / distance, y = dy / distance
            let along = (upper * upper - lower * lower + reach * reach) / (2 * reach)
            let bend = sqrt(max(0, upper * upper - along * along))
            return (CGPoint(x: shoulder.x + x * along - y * bend, y: shoulder.y + y * along + x * bend),
                    CGPoint(x: shoulder.x + x * reach, y: shoulder.y + y * reach))
        }
        (elbowN, handN) = arm(from: shoulderN)
        (elbowF, handF) = arm(from: shoulderF)
    }
}

enum FigureLengths {
    static let torso = 0.27, neck = 0.07, head = 0.058
    static let upperArm = 0.14, forearm = 0.13, thigh = 0.19, shin = 0.19
}

extension FigurePose {
    private static func dir(_ deg: Double) -> CGPoint {
        let r = deg * .pi / 180
        return CGPoint(x: sin(r), y: -cos(r))
    }

    private static func add(_ p: CGPoint, _ v: CGPoint, _ s: Double) -> CGPoint {
        CGPoint(x: p.x + v.x * s, y: p.y + v.y * s)
    }

    var joints: FigureJoints {
        typealias L = FigureLengths
        let d = FigurePose.dir
        let a = FigurePose.add
        let hip = CGPoint.zero
        let sc = a(hip, d(torso), L.torso)
        let perp = d(torso + 90)
        let shoN = a(sc, perp, sw / 2), shoF = a(sc, perp, -sw / 2)
        let hipN = a(hip, perp, hw / 2), hipF = a(hip, perp, -hw / 2)
        let neck = a(sc, d(head), L.neck)
        let headC = a(neck, d(head), L.head)
        let elN = a(shoN, d(uaN), L.upperArm), hdN = a(elN, d(faN), L.forearm)
        let elF = a(shoF, d(uaF), L.upperArm), hdF = a(elF, d(faF), L.forearm)
        let knN = a(hipN, d(thN), L.thigh), ftN = a(knN, d(shN), L.shin)
        let knF = a(hipF, d(thF), L.thigh), ftF = a(knF, d(shF), L.shin)

        let anchorPoint: CGPoint
        switch anchor {
        case .hip: anchorPoint = hip
        case .footN: anchorPoint = ftN
        case .footF: anchorPoint = ftF
        case .handN: anchorPoint = hdN
        case .elbowN: anchorPoint = elN
        case .kneeN: anchorPoint = knN
        }
        let ox = ax - anchorPoint.x, oy = ay - anchorPoint.y
        func o(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + ox, y: p.y + oy) }
        return FigureJoints(hip: o(hip), shoulderC: o(sc), shoulderN: o(shoN), shoulderF: o(shoF),
                            hipN: o(hipN), hipF: o(hipF), neck: o(neck), head: o(headC),
                            elbowN: o(elN), handN: o(hdN), elbowF: o(elF), handF: o(hdF),
                            kneeN: o(knN), footN: o(ftN), kneeF: o(knF), footF: o(ftF))
    }
}

/// Simple scenery drawn behind the figure.
enum FigureProp {
    case rect(CGRect)
    case line(CGPoint, CGPoint)
}

/// A looping animation between keyframes.
struct FigureMotion {
    static let ground = 0.90

    var frames: [FigurePose]
    var cycle: Double = 2.4
    var props: [FigureProp] = []
    var handSupport: CGPoint? = nil

    /// Small hand or foot segments make movement at the wrist and ankle visible.
    func extremities(at time: Double, kind: MotionKind, joints: FigureJoints) -> [(CGPoint, CGPoint)] {
        let phase = time.truncatingRemainder(dividingBy: cycle) / cycle * 2 * .pi
        switch kind {
        case .calfRaise:
            return [(joints.footN, CGPoint(x: joints.footN.x + 0.07, y: Self.ground))]
        case .seatedAnkle:
            let foot = joints.footN
            return [(foot, CGPoint(x: foot.x + 0.045 + 0.015 * sin(phase), y: foot.y + 0.035 * cos(phase)))]
        case .wristCircles:
            let near = joints.handN, far = joints.handF
            let reach = 0.04 + 0.015 * sin(phase), lift = 0.035 * cos(phase)
            return [(near, CGPoint(x: near.x + reach, y: near.y + lift)),
                    (far, CGPoint(x: far.x - reach, y: far.y + lift))]
        default:
            return []
        }
    }

    func joints(for pose: FigurePose) -> FigureJoints {
        var joints = pose.joints
        if let handSupport { joints.plantHands(at: handSupport) }
        return joints
    }

    /// Pose at time `t` (seconds). Two frames ping-pong; more frames loop.
    func pose(at t: Double) -> FigurePose {
        guard frames.count > 1 else { return frames.first ?? FigurePose() }
        let phase = (t.truncatingRemainder(dividingBy: cycle)) / cycle
        if frames.count == 2 {
            let x = 0.5 - 0.5 * cos(phase * 2 * .pi)
            return frames[0].lerp(to: frames[1], x)
        }
        let n = Double(frames.count)
        let pos = phase * n
        let i = Int(pos) % frames.count
        let j = (i + 1) % frames.count
        let local = pos - Double(Int(pos))
        let eased = local * local * (3 - 2 * local)
        return frames[i].lerp(to: frames[j], eased)
    }
}

// MARK: - Library of motions (designed & checked with a Python prototype)

extension FigureMotion {
    private static let G = FigureMotion.ground

    private static func P(torso: Double = 0, head: Double = 0, backCurve: Double = 0,
                          uaN: Double = 180, faN: Double = 180, uaF: Double = 180, faF: Double = 180,
                          thN: Double = 180, shN: Double = 180, thF: Double = 180, shF: Double = 180,
                          front: Bool = false, anchor: FigurePose.Anchor = .footN,
                          ax: Double = 0.5, ay: Double = FigureMotion.ground) -> FigurePose {
        FigurePose(torso: torso, head: head, uaN: uaN, faN: faN, uaF: uaF, faF: faF,
                   thN: thN, shN: shN, thF: thF, shF: shF,
                   sw: front ? 0.13 : 0, hw: front ? 0.08 : 0, backCurve: backCurve, anchor: anchor, ax: ax, ay: ay)
    }

    private static let chair: [FigureProp] = [
        .rect(CGRect(x: 0.20, y: 0.71, width: 0.20, height: 0.03)),
        .line(CGPoint(x: 0.22, y: 0.74), CGPoint(x: 0.22, y: G)),
        .line(CGPoint(x: 0.38, y: 0.74), CGPoint(x: 0.38, y: G)),
        .line(CGPoint(x: 0.21, y: 0.71), CGPoint(x: 0.21, y: 0.46)),
    ]

    private static let stool: [FigureProp] = [
        .rect(CGRect(x: 0.22, y: 0.71, width: 0.22, height: 0.03)),
        .line(CGPoint(x: 0.24, y: 0.74), CGPoint(x: 0.24, y: G)),
        .line(CGPoint(x: 0.42, y: 0.74), CGPoint(x: 0.42, y: G)),
    ]

    static func motion(for kind: MotionKind) -> FigureMotion {
        switch kind {
        // Legs
        case .squat:
            return FigureMotion(frames: [P(uaN: 170, faN: 170, uaF: 172, faF: 172),
                                         P(torso: 38, head: 30, uaN: 95, faN: 92, uaF: 97, faF: 94, thN: 97, shN: 203, thF: 99, shF: 205)])
        case .sitToStand:
            return FigureMotion(frames: [P(uaN: 100, faN: 95, uaF: 102, faF: 97, ax: 0.56),
                                         P(torso: 22, head: 15, uaN: 95, faN: 92, uaF: 97, faF: 94, thN: 90, shN: 182, thF: 92, shF: 184, ax: 0.56)],
                                cycle: 2.6, props: chair)
        case .wallSit:
            return FigureMotion(frames: [P(uaN: 178, faN: 178, uaF: 176, faF: 176, thN: 90, shN: 180, thF: 92, shF: 180, ax: 0.56),
                                         P(head: 4, uaN: 176, faN: 176, uaF: 174, faF: 174, thN: 90, shN: 180, thF: 92, shF: 180, ax: 0.56)],
                                cycle: 3.5, props: [.line(CGPoint(x: 0.37, y: 0.12), CGPoint(x: 0.37, y: G))])
        case .lunge:
            return FigureMotion(frames: [P(uaN: 175, faN: 175, ax: 0.55),
                                         P(torso: 4, uaN: 178, faN: 178, uaF: 182, faF: 182, thN: 100, shN: 180, thF: 190, shF: 262, ax: 0.58)])
        case .splitSquat:
            return FigureMotion(frames: [P(torso: 4, thN: 145, shN: 180, thF: 219, shF: 258, ax: 0.60),
                                         P(torso: 8, thN: 100, shN: 180, thF: 200, shF: 308, ax: 0.60)],
                                props: [.rect(CGRect(x: 0.08, y: 0.74, width: 0.22, height: G - 0.74))])
        case .jumpSquat:
            let crouch = P(torso: 38, head: 30, uaN: 175, faN: 175, uaF: 177, faF: 177,
                           thN: 97, shN: 203, thF: 99, shF: 205)
            let takeoff = P(uaN: 90, faN: 85, uaF: 92, faF: 87)
            let airborne = P(uaN: 55, faN: 50, uaF: 57, faF: 52, ay: G - 0.055)
            return FigureMotion(frames: [crouch, takeoff, airborne, takeoff], cycle: 1.8)
        case .calfRaise:
            return FigureMotion(frames: [P(uaN: 178, faN: 178), P(uaN: 178, faN: 178, ay: G - 0.05)], cycle: 2.0)
        case .highKnees:
            return FigureMotion(frames: [P(uaN: 215, faN: 160, uaF: 150, faF: 70, thN: 88, shN: 178, anchor: .footF, ay: G - 0.01),
                                         P(uaN: 150, faN: 70, uaF: 215, faF: 160, thF: 88, shF: 178, anchor: .footN, ay: G - 0.01)],
                                cycle: 0.8)
        case .jumpingJack:
            return FigureMotion(frames: [P(uaN: 172, faN: 174, uaF: 188, faF: 186, thN: 176, shN: 177, thF: 184, shF: 183, front: true, anchor: .hip, ay: 0.52),
                                         P(uaN: 35, faN: 20, uaF: 325, faF: 340, thN: 158, shN: 158, thF: 202, shF: 202, front: true, anchor: .hip, ay: 0.545)],
                                cycle: 1.1)
        case .sideLegLift:
            return FigureMotion(frames: [P(torso: 270, head: 288, uaN: 105, faN: 70, uaF: 255, faF: 35, thN: 90, shN: 90, thF: 92, shF: 92, anchor: .hip, ax: 0.50, ay: G - 0.04),
                                         P(torso: 270, head: 288, uaN: 105, faN: 70, uaF: 255, faF: 35, thN: 58, shN: 58, thF: 92, shF: 92, anchor: .hip, ax: 0.50, ay: G - 0.04)])
        // Hinge
        case .bridge:
            return FigureMotion(frames: [P(torso: 270, head: 282, uaN: 98, faN: 90, uaF: 98, faF: 90,
                                           thN: 52, shN: 143, thF: 52, shF: 143, ax: 0.73),
                                         P(torso: 247, head: 281, uaN: 98, faN: 90, uaF: 98, faF: 90,
                                           thN: 75, shN: 170, thF: 75, shF: 170, ax: 0.73)])
        case .singleBridge:
            return FigureMotion(frames: [P(torso: 270, head: 282, uaN: 98, faN: 90, uaF: 98, faF: 90,
                                           thN: 45, shN: 55, thF: 52, shF: 143, anchor: .footF, ax: 0.73),
                                         P(torso: 247, head: 281, uaN: 98, faN: 90, uaF: 98, faF: 90,
                                           thN: 67, shN: 67, thF: 75, shF: 170, anchor: .footF, ax: 0.73)])
        case .goodMorning:
            // Rotate the arms with the torso so the hands stay behind the head.
            return FigureMotion(frames: [P(uaN: 44, faN: 290, uaF: 40, faF: 294, ax: 0.43),
                                         P(torso: 58, head: 58, uaN: 102, faN: 348, uaF: 98, faF: 352,
                                           thN: 151, shN: 185, thF: 153, shF: 186, ax: 0.43)],
                                cycle: 3.0)
        case .superman:
            return FigureMotion(frames: [P(torso: 90, head: 77, uaN: 90, faN: 90, uaF: 92, faF: 92, thN: 270, shN: 270, thF: 270, shF: 270, anchor: .hip, ax: 0.43, ay: G - 0.03),
                                         P(torso: 80, head: 78, uaN: 75, faN: 75, uaF: 77, faF: 77, thN: 282, shN: 282, thF: 282, shF: 282, anchor: .hip, ax: 0.43, ay: G - 0.03)],
                                cycle: 3.0)
        case .singleLegRDL:
            return FigureMotion(frames: [P(uaN: 178, faN: 178, thF: 182, shF: 178),
                                         P(torso: 85, head: 82, uaN: 180, faN: 180, uaF: 182, faF: 182, thN: 185, shN: 178, thF: 268, shF: 272)],
                                cycle: 3.0)
        case .skater:
            let landRight = P(torso: 12, head: 3, uaN: 125, faN: 145, uaF: 145, faF: 70,
                              thN: 159, shN: 189, thF: 193, shF: 110, front: true, ax: 0.73)
            let landLeft = P(torso: -12, head: -3, uaN: 215, faN: 290, uaF: 235, faF: 215,
                             thN: 167, shN: 250, thF: 201, shF: 171, front: true, anchor: .footF, ax: 0.27)
            let hopLeft = P(uaN: 120, faN: 145, uaF: 245, faF: 223, thN: 156, shN: 211, thF: 216, shF: 184,
                            front: true, anchor: .hip, ay: 0.48)
            let hopRight = P(uaN: 115, faN: 137, uaF: 240, faF: 215, thN: 144, shN: 176, thF: 204, shF: 149,
                             front: true, anchor: .hip, ay: 0.48)
            return FigureMotion(frames: [landRight, hopLeft, landLeft, hopRight], cycle: 1.8)
        // Push
        case .wallPush:
            return FigureMotion(frames: [P(torso: 12, head: 10, thN: 192, shN: 192, thF: 192, shF: 192, ax: 0.38),
                                         P(torso: 27, head: 24, thN: 207, shN: 207, thF: 207, shF: 207, ax: 0.38)],
                                props: [.line(CGPoint(x: 0.78, y: 0.08), CGPoint(x: 0.78, y: G))],
                                handSupport: CGPoint(x: 0.78, y: 0.29))
        case .inclinePush:
            return FigureMotion(frames: [P(torso: 51, head: 51, thN: 231, shN: 231, thF: 231, shF: 231, ax: 0.17),
                                         P(torso: 68, head: 66, thN: 248, shN: 248, thF: 248, shF: 248, ax: 0.17)],
                                props: [.rect(CGRect(x: 0.65, y: 0.70, width: 0.26, height: G - 0.70))],
                                handSupport: CGPoint(x: 0.72, y: 0.70))
        case .kneePush:
            return FigureMotion(frames: [P(torso: 56, head: 57, thN: 236, shN: 278, thF: 236, shF: 282,
                                           anchor: .kneeN, ax: 0.29),
                                         P(torso: 80, head: 80, thN: 260, shN: 278, thF: 260, shF: 282,
                                           anchor: .kneeN, ax: 0.29)],
                                handSupport: CGPoint(x: 0.70, y: G))
        case .pushUp:
            return FigureMotion(frames: [P(torso: 66, head: 67, thN: 246, shN: 246, thF: 246, shF: 246, ax: 0.14),
                                         P(torso: 82, head: 80, thN: 262, shN: 262, thF: 262, shF: 262, ax: 0.14)],
                                handSupport: CGPoint(x: 0.73, y: G))
        case .declinePush:
            return FigureMotion(frames: [P(torso: 93, head: 96, thN: 273, shN: 273, thF: 273, shF: 273, ax: 0.12, ay: 0.60),
                                         P(torso: 106, head: 100, thN: 286, shN: 286, thF: 286, shF: 286, ax: 0.12, ay: 0.60)],
                                props: [.rect(CGRect(x: 0.02, y: 0.60, width: 0.22, height: G - 0.60))],
                                handSupport: CGPoint(x: 0.77, y: G))
        case .pikePush:
            return FigureMotion(frames: [P(torso: 118, head: 120, thN: 198, shN: 198, thF: 198, shF: 198, ax: 0.19),
                                         P(torso: 132, head: 130, thN: 213, shN: 213, thF: 213, shF: 213, ax: 0.19)],
                                handSupport: CGPoint(x: 0.63, y: G))
        // Core
        case .plank:
            return FigureMotion(frames: [P(torso: 77, head: 79, faN: 90, faF: 90, thN: 257, shN: 257, thF: 257, shF: 257, anchor: .elbowN, ax: 0.69, ay: G - 0.01),
                                         P(torso: 77, head: 77, faN: 90, faF: 90, thN: 257, shN: 257, thF: 257, shF: 257, anchor: .elbowN, ax: 0.69, ay: G - 0.01)],
                                cycle: 3.5)
        case .sidePlank:
            return FigureMotion(frames: [P(torso: 75, head: 75, faN: 90, uaF: 345, faF: 345, thN: 255, shN: 255, thF: 255, shF: 255, front: true, anchor: .elbowN, ax: 0.70, ay: G - 0.01),
                                         P(torso: 75, head: 73, faN: 90, uaF: 345, faF: 345, thN: 255, shN: 255, thF: 255, shF: 255, front: true, anchor: .elbowN, ax: 0.70, ay: G - 0.01)],
                                cycle: 3.0)
        case .shoulderTaps:
            return FigureMotion(frames: [P(torso: 65, head: 66, thN: 245, shN: 245, thF: 246, shF: 246, anchor: .handN, ax: 0.72),
                                         P(torso: 65, head: 66, uaF: 160, faF: 330, thN: 245, shN: 245, thF: 246, shF: 246, anchor: .handN, ax: 0.72)],
                                cycle: 1.6)
        case .mountainClimber:
            let right = P(torso: 65, head: 66, thN: 105, shN: 275, thF: 246, shF: 246,
                          anchor: .handN, ax: 0.72)
            let left = P(torso: 65, head: 66, thN: 246, shN: 246, thF: 105, shF: 275,
                         anchor: .handN, ax: 0.72)
            let switchFeet = P(torso: 65, head: 66, thN: 192, shN: 325, thF: 192, shF: 325,
                               anchor: .handN, ax: 0.72)
            return FigureMotion(frames: [right, switchFeet, left, switchFeet], cycle: 0.8)
        case .deadBug:
            return FigureMotion(frames: [P(torso: 270, head: 270, uaN: 0, faN: 0, uaF: 0, faF: 0, thN: 0, shN: 90, thF: 2, shF: 92, anchor: .hip, ax: 0.57, ay: G - 0.03),
                                         P(torso: 270, head: 270, uaN: 0, faN: 0, uaF: 300, faF: 290, thN: 55, shN: 80, thF: 2, shF: 92, anchor: .hip, ax: 0.57, ay: G - 0.03)],
                                cycle: 3.0)
        case .birdDog:
            return FigureMotion(frames: [P(torso: 72, head: 95, thN: 180, shN: 270, thF: 180, shF: 270, anchor: .hip, ax: 0.42, ay: G - 0.19),
                                         P(torso: 72, head: 92, uaF: 90, faF: 90, thN: 288, shN: 288, thF: 180, shF: 270, anchor: .hip, ax: 0.42, ay: G - 0.19)],
                                cycle: 3.0)
        case .bicycle:
            return FigureMotion(frames: [P(torso: 300, head: 320, uaN: 330, faN: 150, uaF: 330, faF: 150, thN: 40, shN: 110, thF: 80, shF: 80, anchor: .hip, ax: 0.52, ay: G - 0.03),
                                         P(torso: 300, head: 320, uaN: 330, faN: 150, uaF: 330, faF: 150, thN: 80, shN: 80, thF: 40, shF: 110, anchor: .hip, ax: 0.52, ay: G - 0.03)],
                                cycle: 1.6)
        case .crunch:
            return FigureMotion(frames: [P(torso: 270, head: 272, uaN: 90, faN: 90, uaF: 90, faF: 90, thN: 50, shN: 150, thF: 52, shF: 152, anchor: .footN, ax: 0.72),
                                         P(torso: 305, head: 320, uaN: 80, faN: 80, uaF: 82, faF: 82, thN: 50, shN: 150, thF: 52, shF: 152, anchor: .footN, ax: 0.72)],
                                cycle: 1.8)
        case .hollowHold:
            return FigureMotion(frames: [P(torso: 285, head: 300, uaN: 280, faN: 280, uaF: 282, faF: 282, thN: 75, shN: 75, thF: 76, shF: 76, anchor: .hip, ax: 0.56, ay: G - 0.03),
                                         P(torso: 282, head: 298, uaN: 278, faN: 278, uaF: 280, faF: 280, thN: 72, shN: 72, thF: 73, shF: 73, anchor: .hip, ax: 0.56, ay: G - 0.03)],
                                cycle: 3.0)
        // Mobility
        case .armCircles:
            return FigureMotion(frames: [P(uaN: 90, faN: 90, uaF: 270, faF: 270, front: true),
                                         P(uaN: 70, faN: 70, uaF: 290, faF: 290, front: true),
                                         P(uaN: 90, faN: 90, uaF: 270, faF: 270, front: true),
                                         P(uaN: 110, faN: 110, uaF: 250, faF: 250, front: true)], cycle: 1.6)
        case .wallAngel:
            return FigureMotion(frames: [P(uaN: 100, faN: 10, uaF: 260, faF: 350, thN: 178, shN: 178, thF: 182, shF: 182, front: true),
                                         P(uaN: 40, faN: 30, uaF: 320, faF: 330, thN: 178, shN: 178, thF: 182, shF: 182, front: true)],
                                cycle: 3.0)
        case .hipCircles:
            return FigureMotion(frames: [P(uaN: 150, faN: 240, uaF: 210, faF: 120, thN: 176, shN: 178, thF: 184, shF: 182, front: true, ax: 0.55),
                                         P(torso: 8, uaN: 150, faN: 240, uaF: 210, faF: 120, thN: 168, shN: 176, thF: 178, shF: 186, front: true, ax: 0.55),
                                         P(uaN: 150, faN: 240, uaF: 210, faF: 120, thN: 176, shN: 178, thF: 184, shF: 182, front: true, ax: 0.55),
                                         P(torso: -8, uaN: 150, faN: 240, uaF: 210, faF: 120, thN: 184, shN: 184, thF: 192, shF: 188, front: true, ax: 0.55)],
                                cycle: 3.2)
        case .catCow:
            return FigureMotion(frames: [P(torso: 88, head: 125, backCurve: -0.18, thN: 180, shN: 270, thF: 180, shF: 270,
                                           anchor: .hip, ax: 0.38, ay: G - 0.19),
                                         P(torso: 85, head: 60, backCurve: 0.10, thN: 180, shN: 270, thF: 180, shF: 270,
                                           anchor: .hip, ax: 0.38, ay: G - 0.19)],
                                cycle: 4.0, handSupport: CGPoint(x: 0.65, y: G))
        case .inchworm:
            let stand = P(uaN: 178, faN: 178, ax: 0.22)
            let fold = P(torso: 115, head: 145, uaN: 166, faN: 172, uaF: 170, faF: 172,
                         thN: 185, shN: 185, thF: 185, shF: 185, ax: 0.22)
            let plank = P(torso: 65, head: 66, thN: 245, shN: 245, thF: 245, shF: 245, ax: 0.22)
            return FigureMotion(frames: [stand, fold, plank, fold], cycle: 4.5)
        case .lungeReach:
            let base = P(torso: 89, head: 128, uaN: 146, faN: 147, uaF: 146, faF: 147,
                         thN: 100, shN: 180, thF: 230, shF: 239, ax: 0.62)
            let reach = P(torso: 89, head: 27, uaN: 146, faN: 147, uaF: 28, faF: 7,
                          thN: 100, shN: 180, thF: 230, shF: 239, ax: 0.62)
            return FigureMotion(frames: [base, reach], cycle: 3.2)
        case .legSwing:
            return FigureMotion(frames: [P(uaN: 120, faN: 110, uaF: 170, faF: 170, thN: 130, shN: 140, anchor: .footF),
                                         P(uaN: 200, faN: 200, uaF: 150, faF: 140, thN: 215, shN: 225, anchor: .footF)],
                                cycle: 1.6)
        // Recovery
        case .neckTilt:
            return FigureMotion(frames: [P(head: -25, front: true), P(head: 25, front: true)], cycle: 5.0)
        case .shoulderRoll:
            return FigureMotion(frames: [P(front: true), P(uaN: 165, faN: 175, uaF: 195, faF: 185, front: true)], cycle: 2.5)
        case .crossBody:
            return FigureMotion(frames: [P(uaN: 270, faN: 270, uaF: 210, faF: 60, front: true),
                                         P(uaN: 280, faN: 280, uaF: 215, faF: 70, front: true)], cycle: 4.0)
        case .wristCircles:
            return FigureMotion(frames: [P(uaN: 160, faN: 72, uaF: 200, faF: 288, front: true)], cycle: 1.4)
        case .childPose:
            return FigureMotion(frames: [P(torso: 95, head: 105, uaN: 100, faN: 95, uaF: 102, faF: 97, thN: 123, shN: 270, thF: 125, shF: 272, anchor: .kneeN, ax: 0.45, ay: G - 0.01),
                                         P(torso: 91, head: 101, uaN: 98, faN: 93, uaF: 100, faF: 95, thN: 123, shN: 270, thF: 125, shF: 272, anchor: .kneeN, ax: 0.45, ay: G - 0.01)],
                                cycle: 5.0)
        case .figure4:
            return FigureMotion(frames: [P(torso: 270, head: 272, uaN: 45, faN: 70, uaF: 47, faF: 72, thN: -15, shN: 102, thF: 40, shF: 150, anchor: .hip, ax: 0.47, ay: G - 0.03),
                                         P(torso: 270, head: 272, uaN: 35, faN: 60, uaF: 37, faF: 62, thN: -25, shN: 90, thF: 28, shF: 135, anchor: .hip, ax: 0.47, ay: G - 0.03)],
                                cycle: 5.0)
        case .kneeMassage:
            return FigureMotion(frames: [P(torso: 5, head: 10, uaN: 146, faN: 147, uaF: 149, faF: 149, thN: 90, shN: 180, thF: 92, shF: 182, ax: 0.62),
                                         P(torso: 8, head: 12, uaN: 160, faN: 165, uaF: 162, faF: 167, thN: 90, shN: 180, thF: 92, shF: 182, ax: 0.62)],
                                cycle: 2.0, props: stool)
        case .seatedAnkle:
            return FigureMotion(frames: [P(torso: 5, head: 10, uaN: 160, faN: 170, uaF: 165, faF: 175, thN: 90, shN: 134, thF: 92, shF: 182, anchor: .footF, ax: 0.60)],
                                cycle: 1.6, props: stool)
        }
    }
}
