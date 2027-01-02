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
        /// Gelenk und Ende direkt, vom Ansatz aus. Für alles, was zum Betrachter zeigt und darum kürzer aussieht.
        case flat(Pt, Pt)

        static func mix(_ a: Limb, _ b: Limb, _ t: Double) -> Limb {
            switch (a, b) {
            case let (.to(p, s), .to(q, _)): return .to(p + (q - p) * t, side: s)
            case let (.angles(a1, a2), .angles(b1, b2)): return .angles(a1 + (b1 - a1) * t, a2 + (b2 - a2) * t)
            case let (.flat(a1, a2), .flat(b1, b2)): return .flat(a1 + (b1 - a1) * t, a2 + (b2 - a2) * t)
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
    /// Schulterblatt: So weit sitzt der Rumpf neben dem Armgelenk. Kopf und Hüfte gehen mit, die Arme nicht.
    var blade = Pt(x: 0, y: 0)
    /// Runder Rücken: Wölbung quer zum Rumpf, nach oben positiv
    var bend = 0.0
    /// Von vorn gesehen: halbe Schulterbreite
    var wide = 0.0

    static func mix(_ a: Pose, _ b: Pose, _ t: Double) -> Pose {
        func o(_ x: Limb?, _ y: Limb?) -> Limb? { if let x, let y { return Limb.mix(x, y, t) }; return nil }
        return Pose(shoulder: a.shoulder + (b.shoulder - a.shoulder) * t, trunk: Trunk.mix(a.trunk, b.trunk, t),
                    head: a.head + (b.head - a.head) * t, arm: Limb.mix(a.arm, b.arm, t), arm2: o(a.arm2, b.arm2),
                    leg: Limb.mix(a.leg, b.leg, t), leg2: o(a.leg2, b.leg2),
                    blade: a.blade + (b.blade - a.blade) * t, bend: a.bend + (b.bend - a.bend) * t, wide: a.wide + (b.wide - a.wide) * t)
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
        /// Oberes Ende vom Rumpf. Meist das Armgelenk selbst.
        var spine: Pt, shoulder2: Pt
        var bend: Double, front: Bool

        /// Punkt auf dem Rumpf: 0 oben, 1 Hüfte
        func torso(_ t: Double) -> Pt {
            let d = hip - spine, n = Pt(x: d.y, y: -d.x) * (1 / max(0.001, d.length))
            return spine + d * t + n * (4 * bend * t * (1 - t))
        }
    }

    static func bones(_ p: Pose) -> Bones {
        let toHead = p.head * (1 / max(0.001, p.head.length))
        let mid = p.shoulder, spine = mid + p.blade
        let s = mid - Pt(x: p.wide, y: 0), s2 = mid + Pt(x: p.wide, y: 0)
        let hip: Pt
        switch p.trunk {
        case let .hip(h): hip = h
        case let .angle(d): hip = spine + dir(d) * torso
        case let .toward(f): let d = f - spine; hip = spine + d * (torso / max(0.001, d.length))
        }
        let u = (hip - spine) * (1 / max(0.001, (hip - spine).length))

        func limb(_ l: Pose.Limb, from o: Pt, _ l1: Double, _ l2: Double) -> (Pt, Pt) {
            switch l {
            case let .to(q, side): return (joint(o, q, l1, l2, side), q)
            case let .angles(x, y): let j = o + dir(x) * l1; return (j, j + dir(y) * l2)
            case .straight: return (o + u * l1, o + u * (l1 + l2))
            case let .flat(j, q): return (o + j, o + q)
            }
        }
        let arm = limb(p.arm, from: s, upperArm, forearm), leg = limb(p.leg, from: hip, thigh, shank)
        let arm2 = p.arm2.map { limb($0, from: s2, upperArm, forearm) }, leg2 = p.leg2.map { limb($0, from: hip, thigh, shank) }
        return Bones(head: spine + p.head, neck: spine + p.head - toHead * headRadius, shoulder: s, hip: hip,
                     elbow: arm.0, hand: arm.1, knee: leg.0, foot: leg.1,
                     elbow2: arm2?.0, hand2: arm2?.1, knee2: leg2?.0, foot2: leg2?.1,
                     spine: spine, shoulder2: s2, bend: p.bend, front: p.wide > 0)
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

        // Im Sitzen, der Unterarm liegt auf dem Oberschenkel
        func wrist(_ up: Double) -> Pose {
            Pose(shoulder: P(58, 52), trunk: .hip(P(68, 79.5)), head: P(-6, -10.5), arm: .angles(97, 186 + up), leg: .to(P(45, 111.5), side: 1))
        }
        f["wristCurl"] = Figure(a: wrist(-5), b: wrist(9), gear: .plate(radius: 5), props: [floor, .box(58, 84, 26, 29)], parts: [.forearm], go: 0.9, stay: 0.5, back: 1.5, rest: 0.3)

        func prone(_ up: Double) -> Pose {
            Pose(shoulder: P(44, 106), trunk: .hip(P(73, 107.5)), head: P(-11, 0.5), arm: .angles(176 + up, 176 + up), leg: .straight)
        }
        f["prone"] = Figure(a: prone(0), b: prone(21), props: [floor], parts: [.upperArm, .chest], go: 1.1, stay: 0.9, back: 1.4, rest: 0.4)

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
        for (id, home) in Library.twin { f[id] = f[id == "pressDad" ? "floorPress" : home] }
        warm(&f)
        return f
    }()

    static func of(_ id: String) -> Figure { all[id] ?? all["pushUp"]! }

    // MARK: Aufwärmen

    private static func warm(_ f: inout [String: Figure]) {
        // Die leere Stange sieht man von der Seite nur als kleines Ende
        for id in Warmup.bar {
            f[id + "Bar"] = f[id].map { var x = $0; x.gear = .plate(radius: 3); return x }
        }
        f["rowFree"] = f["rowDB"].map { var x = $0; x.gear = nil; return x }

        // Einmal vorwärts im Kreis und wieder zurück, der hintere Arm läuft etwas versetzt
        func circle(_ turn: Double) -> Pose {
            stand(head: P(-7, -10.5), arm: .angles(90 + turn, 90 + turn), arm2: .angles(116 + turn, 116 + turn))
        }
        f["circles"] = Figure(a: circle(0), b: circle(360), props: [floor], parts: [.upperArm], go: 2.6, stay: 0, back: 2.6, rest: 0)

        func squeeze(_ back: Bool) -> Pose {
            var p = stand(head: P(back ? -2 : -5, back ? -12 : -11), arm: back ? .angles(62, 188) : .angles(178, 180),
                          arm2: back ? .angles(52, 182) : .angles(170, 174))
            // Die Schultern wandern nach hinten, die Brust bleibt vorn
            p.shoulder.x = back ? 66 : 58
            p.blade = P(back ? -4 : 2, 0)
            return p
        }
        f["squeeze"] = Figure(a: squeeze(false), b: squeeze(true), props: [floor], parts: [.chest], go: 1.1, stay: 0.7, back: 1.1, rest: 0.3)

        func scap(_ sink: Double) -> Pose {
            var p = pushUp(P(31, 78.6), hand: P(31, 111.5), foot: P(102, 108))
            p.blade = P(0, sink)
            return p
        }
        f["scapPush"] = Figure(a: scap(-2), b: scap(5.5), props: [floor], parts: [.chest], go: 1.3, stay: 0.4, back: 1.1, rest: 0.4)

        // Von vorn: Ellbogen am Körper, die Unterarme zeigen erst zu dir und drehen dann nach außen
        func turn(_ out: Double) -> Pose {
            Pose(shoulder: P(60, 36), trunk: .hip(P(60, 65)), head: P(0, -12),
                 arm: .flat(P(-1.5, 17), P(-1.5 - 16 * out, 17 + 3 * (1 - out))), arm2: .flat(P(1.5, 17), P(1.5 + 16 * out, 17 + 3 * (1 - out))),
                 leg: .to(P(52, 111.5), side: 1), leg2: .to(P(68, 111.5), side: -1), wide: 9)
        }
        f["rotate"] = Figure(a: turn(0.06), b: turn(0.94), props: [floor], parts: [.upperArm, .forearm], go: 1.5, stay: 0.4, back: 1.5, rest: 0.3)

        func wall(_ upper: Double, _ lower: Double) -> Pose {
            Pose(shoulder: P(56, 36), trunk: .hip(P(60, 65)), head: P(-2, -12), arm: .angles(upper, lower),
                 leg: .to(P(59, 111.5), side: 1), leg2: .to(P(66, 111.5), side: 1))
        }
        f["wall"] = Figure(a: wall(150, 270), b: wall(216, 265), props: [floor, .line(P(39, 6), P(39, 113))], parts: [.upperArm], go: 1.8, stay: 0.4, back: 1.8, rest: 0.3)

        func cat(_ bend: Double, _ head: Pt) -> Pose {
            Pose(shoulder: P(40, 78.6), trunk: .hip(P(67.6, 87.3)), head: head, arm: .to(P(40, 111.5), side: -1),
                 leg: .angles(90, 2), bend: bend)
        }
        f["catCow"] = Figure(a: cat(10, P(-9.5, 7.5)), b: cat(-6, P(-9, -8)), props: [floor], parts: [.chest, .belly], go: 2.0, stay: 0.5, back: 2.0, rest: 0.5)

        // Die Hände bleiben an der Stange, die Arme gestreckt
        let grip = P(57, 15)
        func hang(_ sway: Double, blade: Double) -> Pose {
            var p = Pose(shoulder: grip + dir(90 + sway) * 32.9, trunk: .angle(90 - sway * 0.6), head: P(-7.5, -10),
                         arm: .to(grip, side: -1), leg: .angles(84 + sway, 52 + sway))
            p.blade = P(0, blade)
            return p
        }
        f["hang"] = Figure(a: hang(-4, blade: 2), b: hang(3, blade: 2), props: [.bar(grip)], parts: [.forearm, .upperArm], go: 1.9, stay: 0, back: 1.9, rest: 0)
        f["scapPull"] = Figure(a: hang(-2, blade: 3), b: hang(-2, blade: -4.5), props: [.bar(grip)], parts: [.chest], go: 1.1, stay: 0.6, back: 1.3, rest: 0.4)

        // Auf den Knien: Schulter, Hüfte und Knie bleiben eine Linie, das Knie liegt still
        let knee = P(76, 111)
        func knees(_ y: Double) -> Pose {
            let s = P(knee.x - (53 * 53 - (knee.y - y) * (knee.y - y)).squareRoot(), y)
            let hip = s + (knee - s) * (29.0 / 53)
            let thigh = atan2(knee.y - hip.y, knee.x - hip.x) * 180 / .pi
            return Pose(shoulder: s, trunk: .toward(knee), head: P(-11.8, -4), arm: .to(P(32, 111.5), side: -1), leg: .angles(thigh, -28))
        }
        // MARK: Handstand und Elbow Lever
        let wall = P(73, 4)
        func up(_ y: Double, x: Double = 60, lean: Double = 0) -> Pose {
            Pose(shoulder: P(x, y), trunk: .toward(P(x + lean, y - 77)), head: P(-4, 11), arm: .to(P(60, 112), side: 1), leg: .straight)
        }
        let wallLine = Prop.line(wall, P(73, 113)), pad = Prop.box(44, 109.5, 14, 3.5)
        f["hsWall"] = Figure(a: up(80, x: 59, lean: 11), b: up(79.2, x: 60, lean: 11), props: [floor, wallLine], parts: [.upperArm, .belly], go: 1.6, stay: 0.6, back: 1.6, rest: 0.4)
        f["hsPull"] = Figure(a: up(80, x: 58, lean: 13), b: up(79.2, x: 60, lean: 1), props: [floor, wallLine], parts: [.forearm, .belly], go: 1.0, stay: 1.1, back: 0.9, rest: 0.5)
        f["hsKick"] = Figure(a: up(79.2, x: 60, lean: -3), b: up(79.2, x: 60, lean: 3), props: [floor], parts: [.forearm, .belly], go: 1.3, stay: 0.2, back: 1.3, rest: 0.2)
        f["hsFree"] = f["hsKick"]
        f["hsLong"] = f["hsKick"]
        func pike(_ s: Pt, _ hip: Pt, _ hand: Pt, _ foot: Pt, _ head: Pt) -> Pose { Pose(shoulder: s, trunk: .hip(hip), head: head, arm: .to(hand, side: -1), leg: .to(foot, side: -1)) }
        f["pike"] = Figure(a: pike(P(49, 90), P(68, 68), P(30, 112), P(88, 111.5), P(-10, 6)), b: pike(P(44, 97), P(60, 73), P(30, 112), P(88, 111.5), P(-9, 7.5)),
                           props: [floor], parts: [.upperArm], go: 1.5, stay: 0.2, back: 1.0, rest: 0.4)
        f["pikeBox"] = Figure(a: pike(P(54, 85), P(62, 57), P(42, 112), P(99, 87), P(-6, 10)), b: pike(P(48, 95), P(56, 67), P(42, 112), P(99, 87), P(-7, 9)),
                              props: [floor, .box(93, 90, 20, 23)], parts: [.upperArm], go: 1.6, stay: 0.2, back: 1.0, rest: 0.4)
        f["hsNeg"] = Figure(a: up(80, x: 59, lean: 11), b: up(94, x: 57, lean: 13), props: [floor, wallLine, pad], parts: [.upperArm], go: 3.4, stay: 0.3, back: 0.8, rest: 0.6)
        f["hsHalf"] = Figure(a: up(80, x: 59, lean: 11), b: up(88, x: 58, lean: 12), props: [floor, wallLine, .box(44, 104, 14, 9)], parts: [.upperArm], go: 1.5, stay: 0.2, back: 1.0, rest: 0.4)
        f["hsPush"] = Figure(a: up(80, x: 59, lean: 11), b: up(94, x: 57, lean: 13), props: [floor, wallLine, pad], parts: [.upperArm], go: 1.7, stay: 0.2, back: 1.1, rest: 0.4)
        f["hsPushFree"] = Figure(a: up(79.2), b: up(94, x: 55, lean: 8), props: [floor], parts: [.upperArm], go: 1.8, stay: 0.2, back: 1.2, rest: 0.5)
        // Der Hebel: Hand senkrecht unter dem Ellbogen, der Ellbogen am Bauch
        func bar(_ tilt: Double, _ y: Double = 88, leg: Pose.Limb = .straight) -> Pose {
            Pose(shoulder: P(36, y), trunk: .angle(tilt), head: P(-11.5, -2.5), arm: .to(P(50, 112), side: -1), leg: leg)
        }
        f["elStand"] = Figure(a: bar(15, 88.5), b: bar(13, 90), props: [floor], parts: [.belly, .forearm], go: 1.6, stay: 0.8, back: 1.4, rest: 0.3)
        f["elTuck"] = Figure(a: bar(8, 88, leg: .angles(38, 22)), b: bar(2, 88, leg: .angles(38, -42)), props: [floor], parts: [.belly, .forearm], go: 1.2, stay: 1.2, back: 1.0, rest: 0.4)
        f["elFull"] = Figure(a: bar(13, 89), b: bar(0), props: [floor], parts: [.belly, .forearm], go: 1.4, stay: 1.4, back: 1.1, rest: 0.4)
        let high = Pose(shoulder: P(50, 79.2), trunk: .angle(-90), head: P(-4, 11), arm: .to(P(50, 112), side: -1), leg: .straight)
        f["elDown"] = Figure(a: high, b: bar(0), props: [floor], parts: [.upperArm, .belly], go: 3.0, stay: 0.5, back: 1.4, rest: 0.6)
        f["elKick"] = Figure(a: bar(0), b: high, props: [floor], parts: [.upperArm, .belly], go: 1.0, stay: 0.7, back: 1.8, rest: 0.6)
        f["elPress"] = Figure(a: bar(0), b: high, props: [floor], parts: [.upperArm, .belly], go: 2.2, stay: 0.8, back: 2.0, rest: 0.7)
        // Vierfüßler, Schultern über die Hände hinausschieben
        f["wrist"] = Figure(a: Pose(shoulder: P(42, 80), trunk: .hip(P(70, 87.8)), head: P(-11, 3), arm: .to(P(42, 112), side: -1), leg: .flat(P(2, 23.6), P(26, 23.6))),
                            b: Pose(shoulder: P(33, 81), trunk: .hip(P(61, 88.5)), head: P(-11, 3), arm: .to(P(42, 112), side: -1), leg: .flat(P(11, 21.5), P(35, 23))),
                            props: [floor], parts: [.forearm], go: 1.6, stay: 0.7, back: 1.5, rest: 0.4)

        f["kneePush"] = Figure(a: knees(79.2), b: knees(100), props: [floor], parts: [.chest, .upperArm], go: 1.3, stay: 0.2, back: 1.1, rest: 0.3)
    }
}
