import Foundation

/// Die Strichfigur, die jede Übung vormacht. Arme und Beine behalten in jeder Phase ihre Länge.
struct Pose: Equatable {
    enum Limb: Equatable {
        /// Zielpunkt von Hand oder Fuß, das Gelenk wird berechnet. side sagt, wohin es knickt.
        case to(Pt, side: Double)
        /// Winkel in Grad: 0 rechts, 90 unten, 180 links, 270 oben
        case angles(Double, Double)
        /// Verlängert den Körper gerade nach hinten (Liegestütz, Dragon Flag)
        case straight

        static func mix(_ a: Limb, _ b: Limb, _ t: Double) -> Limb {
            switch (a, b) {
            case let (.to(p, s), .to(q, _)): return .to(p + (q - p) * t, side: s)
            case let (.angles(a1, a2), .angles(b1, b2)): return .angles(a1 + (b1 - a1) * t, a2 + (b2 - a2) * t)
            default: return t < 0.5 ? a : b
            }
        }
    }

    enum Trunk: Equatable {
        case hip(Pt)
        /// Richtung des Oberkörpers von der Schulter aus, in Grad
        case angle(Double)
        /// Schulter und Füße liegen auf einer Geraden, die Füße bleiben stehen
        case toward(Pt)

        static func mix(_ a: Trunk, _ b: Trunk, _ t: Double) -> Trunk {
            switch (a, b) {
            case let (.hip(p), .hip(q)): return .hip(p + (q - p) * t)
            case let (.angle(p), .angle(q)): return .angle(p + (q - p) * t)
            case let (.toward(p), .toward(q)): return .toward(p + (q - p) * t)
            default: return t < 0.5 ? a : b
            }
        }
    }

    var shoulder: Pt
    var trunk: Trunk
    /// Kopf relativ zur Schulter
    var head: Pt
    var arm: Limb
    var arm2: Limb? = nil
    var leg: Limb
    var leg2: Limb? = nil

    static func mix(_ a: Pose, _ b: Pose, _ t: Double) -> Pose {
        func o(_ x: Limb?, _ y: Limb?) -> Limb? { if let x, let y { return Limb.mix(x, y, t) }; return nil }
        return Pose(shoulder: a.shoulder + (b.shoulder - a.shoulder) * t, trunk: Trunk.mix(a.trunk, b.trunk, t),
                    head: a.head + (b.head - a.head) * t, arm: Limb.mix(a.arm, b.arm, t), arm2: o(a.arm2, b.arm2),
                    leg: Limb.mix(a.leg, b.leg, t), leg2: o(a.leg2, b.leg2))
    }
}

enum Gear: Equatable {
    /// Scheibe von der Seite, an der Hand
    case plate(radius: Double)
    /// Kurzhantel längs, quer zum Unterarm
    case dumbbell(both: Bool)
    case kettlebell
}

enum Prop: Equatable {
    case line(Pt, Pt)
    case box(Double, Double, Double, Double) // x, y, Breite, Höhe
    case bar(Pt)
}

/// Welche Teile der Figur arbeiten
enum Part: String, CaseIterable { case upperArm, forearm, chest, belly }

struct Figure: Equatable {
    static let size = 120.0
    static let upperArm = 17.0, forearm = 16.0, thigh = 24.0, shank = 24.0, torso = 29.0, headRadius = 6.4

    var a: Pose
    var b: Pose
    var gear: Gear? = nil
    var props: [Prop] = []
    var parts: [Part]
    /// Sekunden: a→b, halten, b→a, halten
    var go = 1.6, stay = 0.25, back = 0.9, rest = 0.45

    var duration: Double { go + stay + back + rest }

    /// 0 = Stellung a, 1 = Stellung b
    func phase(_ time: Double) -> Double {
        var t = time.truncatingRemainder(dividingBy: duration)
        if t < 0 { t += duration }
        func ease(_ x: Double) -> Double { x * x * (3 - 2 * x) }
        if t < go { return ease(t / go) }
        t -= go
        if t < stay { return 1 }
        t -= stay
        if t < back { return 1 - ease(t / back) }
        return 0
    }

    func bones(at time: Double) -> Bones { Figure.bones(Pose.mix(a, b, phase(time))) }

    static func dir(_ deg: Double) -> Pt { let r = deg * .pi / 180; return Pt(x: cos(r), y: sin(r)) }

    /// Gelenk zwischen zwei Punkten bei festen Längen
    static func joint(_ p: Pt, _ q: Pt, _ l1: Double, _ l2: Double, _ side: Double) -> Pt {
        let d = q - p
        let len = min(max(d.length, abs(l1 - l2) + 0.01), l1 + l2 - 0.01)
        let u = d.length > 0.001 ? d * (1 / d.length) : Pt(x: 0, y: 1)
        let along = (l1 * l1 - l2 * l2 + len * len) / (2 * len)
        let off = max(0, l1 * l1 - along * along).squareRoot()
        return p + u * along + Pt(x: -u.y, y: u.x) * (off * side)
    }

    struct Bones: Equatable {
        var head: Pt, neck: Pt, shoulder: Pt, hip: Pt
        var elbow: Pt, hand: Pt, knee: Pt, foot: Pt
        var elbow2: Pt?, hand2: Pt?, knee2: Pt?, foot2: Pt?
    }

    static func bones(_ p: Pose) -> Bones {
        let toHead = p.head * (1 / max(0.001, p.head.length))
        let s = p.shoulder
        let hip: Pt
        switch p.trunk {
        case let .hip(h): hip = h
        case let .angle(d): hip = s + dir(d) * torso
        case let .toward(f): let d = f - s; hip = s + d * (torso / max(0.001, d.length))
        }
        let u = (hip - s) * (1 / max(0.001, (hip - s).length))

        func limb(_ l: Pose.Limb, from o: Pt, _ l1: Double, _ l2: Double) -> (Pt, Pt) {
            switch l {
            case let .to(q, side): return (joint(o, q, l1, l2, side), q)
            case let .angles(x, y): let j = o + dir(x) * l1; return (j, j + dir(y) * l2)
            case .straight: return (o + u * l1, o + u * (l1 + l2))
            }
        }
        let arm = limb(p.arm, from: s, upperArm, forearm), leg = limb(p.leg, from: hip, thigh, shank)
        let arm2 = p.arm2.map { limb($0, from: s, upperArm, forearm) }, leg2 = p.leg2.map { limb($0, from: hip, thigh, shank) }
        return Bones(head: s + p.head, neck: s + p.head - toHead * headRadius, shoulder: s, hip: hip,
                     elbow: arm.0, hand: arm.1, knee: leg.0, foot: leg.1,
                     elbow2: arm2?.0, hand2: arm2?.1, knee2: leg2?.0, foot2: leg2?.1)
    }

    // MARK: Übungen. Die Figur schaut nach links.

    private static func P(_ x: Double, _ y: Double) -> Pt { Pt(x: x, y: y) }
    private static let floor = Prop.line(P(4, 113), P(116, 113))

    private static func pushUp(_ s: Pt, hand: Pt, foot: Pt) -> Pose {
        Pose(shoulder: s, trunk: .toward(foot), head: P(-11.8, -4), arm: .to(hand, side: -1), leg: .straight)
    }

    private static func stand(head: Pt = Pt(x: -3, y: -12), arm: Pose.Limb, arm2: Pose.Limb? = nil) -> Pose {
        Pose(shoulder: P(61, 36), trunk: .hip(P(62, 65)), head: head, arm: arm, arm2: arm2,
             leg: .to(P(59, 111.5), side: 1), leg2: .to(P(66, 111.5), side: 1))
    }

    static let all: [String: Figure] = {
        var f: [String: Figure] = [:]

        func press(_ y: Double, _ hand: Pt) -> Pose {
            Pose(shoulder: P(38, y), trunk: .hip(P(67, y + 1)), head: P(-12, -1.2), arm: .to(hand, side: 1), leg: .to(P(91, 111.5), side: -1))
        }
        f["bench"] = Figure(a: press(82, P(40, 49.5)), b: press(82, P(47, 72)), gear: .plate(radius: 11),
                            props: [floor, .line(P(18, 88.5), P(74, 88.5)), .line(P(27, 88.5), P(27, 113)), .line(P(65, 88.5), P(65, 113))],
                            parts: [.chest, .upperArm])
        f["floorPress"] = Figure(a: press(106, P(40, 73.5)), b: press(106, P(55, 94)), gear: .plate(radius: 11),
                                 props: [floor], parts: [.chest, .upperArm], stay: 0.5)

        f["pushUp"] = Figure(a: pushUp(P(30, 79), hand: P(31, 111.5), foot: P(101.5, 108)), b: pushUp(P(25, 101), hand: P(31, 111.5), foot: P(101.5, 108)),
                             props: [floor], parts: [.chest, .upperArm])
        f["pushUpClose"] = f["pushUp"].map { var x = $0; x.parts = [.upperArm]; return x }
        f["pushUpFeet"] = Figure(a: pushUp(P(27, 79.5), hand: P(33, 111.5), foot: P(104, 83)), b: pushUp(P(28.5, 100), hand: P(33, 111.5), foot: P(104, 83)),
                                 props: [floor, .box(97, 87, 19, 26)], parts: [.chest, .upperArm])

        f["dips"] = Figure(
            a: Pose(shoulder: P(56, 33), trunk: .hip(P(59, 62)), head: P(-3, -12), arm: .to(P(58, 65.5), side: -1), leg: .to(P(72, 105), side: 1)),
            b: Pose(shoulder: P(50, 50), trunk: .hip(P(62, 76.5)), head: P(-5.5, -11), arm: .to(P(58, 65.5), side: -1), leg: .to(P(89, 103), side: 1)),
            props: [floor, .line(P(30, 67.5), P(92, 67.5)), .line(P(30, 67.5), P(30, 113)), .line(P(92, 67.5), P(92, 113))], parts: [.chest, .upperArm])

        f["triceps"] = Figure(a: stand(head: P(-7, -10.5), arm: .angles(272, 268)), b: stand(head: P(-7, -10.5), arm: .angles(276, 395)),
                              gear: .kettlebell, props: [floor], parts: [.upperArm], go: 1.8, back: 1.1)

        f["pullUp"] = Figure(
            a: Pose(shoulder: P(59, 47.5), trunk: .hip(P(61, 76.5)), head: P(-3.5, -12), arm: .to(P(57, 15), side: -1), leg: .to(P(77, 104), side: 1)),
            b: Pose(shoulder: P(66, 24.5), trunk: .hip(P(65, 53.5)), head: P(-3, -12.2), arm: .to(P(57, 15), side: -1), leg: .to(P(81, 81), side: 1)),
            props: [.bar(P(57, 15))], parts: [.chest, .upperArm], go: 1.0, stay: 0.35, back: 1.7, rest: 0.35)

        f["row"] = Figure(
            a: Pose(shoulder: P(47, 54), trunk: .hip(P(73, 67)), head: P(-11, -6), arm: .to(P(47, 86.5), side: -1), leg: .to(P(66, 111.5), side: 1)),
            b: Pose(shoulder: P(47, 53), trunk: .hip(P(73, 67)), head: P(-11, -6), arm: .to(P(56, 68), side: -1), leg: .to(P(66, 111.5), side: 1)),
            gear: .plate(radius: 11), props: [floor], parts: [.chest, .upperArm], go: 1.0, stay: 0.35, back: 1.6, rest: 0.3)

        f["rowDB"] = Figure(
            a: Pose(shoulder: P(47, 60), trunk: .hip(P(74, 69)), head: P(-11.5, -4.5), arm: .to(P(50, 92), side: -1), arm2: .to(P(30, 87), side: 1), leg: .to(P(76, 111.5), side: 1), leg2: .to(P(93, 111.5), side: 1)),
            b: Pose(shoulder: P(47, 58), trunk: .hip(P(74, 69)), head: P(-11.5, -4.5), arm: .to(P(63, 70), side: -1), arm2: .to(P(30, 87), side: 1), leg: .to(P(76, 111.5), side: 1), leg2: .to(P(93, 111.5), side: 1)),
            gear: .dumbbell(both: false), props: [floor, .box(16, 89, 24, 24)], parts: [.chest, .upperArm], go: 1.0, stay: 0.35, back: 1.6, rest: 0.3)

        let low = Pose.Limb.angles(88, 100), high = Pose.Limb.angles(95, 236)
        f["curl"] = Figure(a: stand(arm: low), b: stand(arm: high), gear: .plate(radius: 9), props: [floor], parts: [.upperArm], go: 0.9, stay: 0.3, back: 2.2, rest: 0.3)
        f["curlDB"] = Figure(a: stand(arm: low), b: stand(arm: high), gear: .plate(radius: 5), props: [floor], parts: [.upperArm], go: 0.9, stay: 0.3, back: 2.2, rest: 0.3)
        f["hammer"] = Figure(a: stand(arm: low, arm2: high), b: stand(arm: high, arm2: low), gear: .dumbbell(both: true), props: [floor],
                             parts: [.upperArm, .forearm], go: 1.3, stay: 0.25, back: 1.3, rest: 0.25)

        func flag(_ deg: Double) -> Pose {
            Pose(shoulder: P(33, 103), trunk: .angle(-deg), head: P(-11.8, -1), arm: .to(P(11, 97), side: 1), leg: .straight)
        }
        f["dragon"] = Figure(a: flag(62), b: flag(7), props: [.line(P(6, 110), P(114, 110)), .line(P(8, 86), P(8, 110))],
                             parts: [.belly], go: 2.6, stay: 0.2, back: 1.3, rest: 0.4)

        func flutter(_ x: Double, _ y: Double) -> Pose {
            Pose(shoulder: P(34, 105), trunk: .hip(P(63, 107)), head: P(-11, -5), arm: .to(P(66, 110), side: -1), leg: .angles(-x, -x), leg2: .angles(-y, -y))
        }
        f["flutter"] = Figure(a: flutter(28, 9), b: flutter(9, 28), props: [floor], parts: [.belly], go: 0.42, stay: 0.02, back: 0.42, rest: 0.02)

        func plank(_ dy: Double) -> Pose {
            Pose(shoulder: P(33, 95 + dy), trunk: .toward(P(109, 108)), head: P(-11.8, -3.6), arm: .to(P(18.5, 111.5), side: -1), leg: .straight)
        }
        f["plank"] = Figure(a: plank(0), b: plank(0.9), props: [floor], parts: [.belly], go: 1.8, stay: 0.2, back: 1.8, rest: 0.2)
        return f
    }()

    static func of(_ id: String) -> Figure { all[id] ?? all["pushUp"]! }
}
