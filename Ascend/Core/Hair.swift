import Foundation

/// Punkt oder Richtung im Raum, in cm: x nach vorn, y nach unten, z zur Seite
struct Pt3: Equatable {
    var x: Double, y: Double, z: Double
    static func + (l: Pt3, r: Pt3) -> Pt3 { Pt3(x: l.x + r.x, y: l.y + r.y, z: l.z + r.z) }
    static func - (l: Pt3, r: Pt3) -> Pt3 { Pt3(x: l.x - r.x, y: l.y - r.y, z: l.z - r.z) }
    static func * (l: Pt3, r: Double) -> Pt3 { Pt3(x: l.x * r, y: l.y * r, z: l.z * r) }
    func dot(_ o: Pt3) -> Double { x * o.x + y * o.y + z * o.z }
    func cross(_ o: Pt3) -> Pt3 { Pt3(x: y * o.z - z * o.y, y: z * o.x - x * o.z, z: x * o.y - y * o.x) }
    var unit: Pt3 { self * (1 / max(1e-9, dot(self).squareRoot())) }
}

// MARK: Kopf

/// Der gezeichnete Kopf. Alles in echten Zentimetern, damit auch das Wachstum im richtigen Maßstab steht.
/// Der Ursprung liegt am Gehörgang.
enum Head {
    /// Kurve aus Zahlen: Anfang, dann je Stück zwei Griffe und das Ende
    static func curve(_ v: [Double], _ n: Int = 18) -> [Pt] {
        var p = Pt(x: v[0], y: v[1]), out = [p]
        for i in stride(from: 2, to: v.count - 5, by: 6) {
            let a = Pt(x: v[i], y: v[i + 1]), b = Pt(x: v[i + 2], y: v[i + 3]), e = Pt(x: v[i + 4], y: v[i + 5])
            for k in 1...n {
                let t = Double(k) / Double(n), u = 1 - t
                let start = p * (u * u * u) + a * (3 * u * u * t)
                out.append(start + b * (3 * u * t * t) + e * (t * t * t))
            }
            p = e
        }
        return out
    }

    // MARK: Linien im Profil

    /// Welche Linie unter den Haaren verschwindet, je länger sie werden
    enum Under { case nothing, fringe, nape, ear }

    /// Eine Linie als Fläche, so kann sie dünner und dicker werden
    struct Line {
        var shape: [Pt]
        /// 0 schwarz, 1 weiß
        var tone: Double
        var under = Under.nothing
    }

    /// Grundstärke der Linien
    private static let pen = 0.132

    /// Unten herum ist die Linie kräftiger, wie mit der Feder gezogen
    private static func outline(_ p: [Pt], _ under: Under) -> Line {
        let n = normals(p)
        return Line(shape: band(p, n, p.indices.map { pen * (0.86 + 0.42 * max(0, -n[$0].y)) }), tone: 1, under: under)
    }

    /// Dünner zu den Enden. from und to: Breite am Anfang und am Ende
    private static func fine(_ p: [Pt], _ width: Double, _ tone: Double, from: Double = 0.35, to: Double = 0.35, _ under: Under = .nothing) -> Line {
        let last = Double(max(1, p.count - 1))
        let w = p.indices.map { i -> Double in
            let u = Double(i) / last, a = min(1, from + (1 - from) * u / 0.3), b = min(1, to + (1 - to) * (1 - u) / 0.3)
            return pen * width * min(a, b)
        }
        return Line(shape: band(p, normals(p), w), tone: tone, under: under)
    }

    /// Stirn, Nase, Mund, Kinn, Hals
    private static let face: [Double] = [
        6.3, -11.5, 8.4, -10.15, 9.8, -7.6, 10.02, -5.3, 10.1, -4.45, 9.72, -3.8, 9.66, -3.1, 9.6, -2.35, 10.65, -0.9, 11.35, 0.2,
        11.66, 0.7, 11.98, 0.94, 11.98, 1.28, 11.98, 1.7, 11.46, 1.8, 10.98, 1.94, 10.55, 2.07, 10.54, 2.5, 10.64, 2.92,
        10.72, 3.26, 11.14, 3.42, 11.15, 3.8, 11.15, 4.1, 10.82, 4.14, 10.52, 4.28, 10.86, 4.42, 11.0, 4.64, 10.96, 4.96,
        10.9, 5.4, 10.24, 5.5, 10.2, 6.1, 10.17, 6.55, 10.44, 6.8, 10.4, 7.36, 10.35, 8.1, 9.75, 8.78, 8.85, 8.88,
        7.6, 9.0, 6.2, 8.95, 5.3, 9.75, 4.35, 10.6, 4.5, 12.2, 4.35, 13.4, 4.2, 14.8, 3.7, 15.8, 2.9, 17.2,
    ]
    private static let back: [Double] = [-8.4, 0.2, -7.2, 2.0, -6.3, 4.2, -6.15, 6.8, -6.0, 9.6, -6.7, 12.0, -7.7, 13.8, -8.5, 15.2, -9.6, 16.2, -11, 17.2]
    private static let ear: [Double] = [
        0.2, -0.55, 0.25, -1.5, -0.05, -2.6, -0.85, -3.0, -1.8, -3.45, -3.15, -2.9, -3.3, -1.7, -3.45, -0.5, -2.75, 0.4, -2.3, 1.15,
        -1.95, 1.75, -1.7, 2.6, -0.85, 2.68, -0.15, 2.72, 0.1, 2.2, 0.12, 1.6,
    ]
    private static let earIn: [[Double]] = [
        [-0.45, -0.75, -0.5, -1.6, -0.75, -2.25, -1.45, -2.35, -2.25, -2.42, -2.7, -1.8, -2.55, -1.1, -2.45, -0.65, -2.2, -0.3, -2.0, 0.1],
        [-1.15, -1.75, -1.75, -1.55, -2.05, -0.95, -1.85, -0.2, -1.7, 0.4, -1.5, 0.95, -1.05, 1.1, -0.75, 1.18, -0.5, 1.0, -0.42, 0.72],
        [0.16, -0.4, -0.2, -0.28, -0.48, 0.08, -0.36, 0.42, -0.25, 0.68, 0.0, 0.72, 0.12, 0.9],
    ]
    private static let ball: [Double] = [8.5, -2.52, 8.54, -2.15, 8.46, -1.8, 8.24, -1.52]
    private static let brow: [Double] = [9.42, -3.98, 8.6, -4.5, 7.4, -4.62, 6.2, -3.98]

    static let profile: [Line] = {
        var out = [outline(curve(face), .fringe), outline(curve(back), .nape)]
        out.append(fine(curve([0.75, 3.5, 1.05, 4.9, 1.6, 5.9, 3.0, 6.65, 4.9, 7.65, 6.6, 8.45, 8.2, 8.8]), 0.62, 0.4, to: 0.05)) // Unterkiefer
        out.append(fine(curve([-2.3, 4.4, -1.2, 7.6, 0.4, 11.2, 2.3, 14.6]), 0.55, 0.26, from: 0)) // Halsmuskel
        out.append(fine(curve(ear), 0.9, 0.95, from: 0.8, to: 0.7, .ear))
        for (k, v) in earIn.enumerated() { out.append(fine(curve(v), 0.62, k == 2 ? 0.65 : 0.5, .ear)) }
        // Auge: Lid, Augapfel, Iris, Unterlid und Lidfalte
        out.append(fine(curve([8.86, -2.42, 8.5, -2.74, 7.72, -2.62, 6.98, -1.86]), 1.12, 1, from: 0.25, to: 0.3))
        out.append(fine(curve(ball), 0.6, 0.6))
        let iris = curve([8.3, -2.56, 7.98, -2.32, 7.95, -1.84, 8.18, -1.5])
        out.append(Line(shape: iris + curve(ball).reversed().map { $0 + Pt(x: -0.07, y: 0) }, tone: 0.82))
        out.append(fine(curve([8.3, -1.46, 7.95, -1.36, 7.5, -1.5, 7.2, -1.76]), 0.55, 0.5))
        out.append(fine(curve([8.5, -3.02, 8.0, -3.18, 7.4, -2.92, 6.95, -2.45]), 0.5, 0.38))
        // Nasenflügel, Nasenloch, Mund, Falte unter der Lippe
        out.append(fine(curve([10.3, 0.72, 9.72, 0.82, 9.5, 1.62, 10.05, 1.95]), 0.65, 0.6))
        out.append(fine(curve([11.2, 1.62, 10.95, 1.36, 10.62, 1.42, 10.42, 1.74]), 0.6, 0.5))
        out.append(fine(curve([10.52, 4.28, 10.05, 4.22, 9.55, 4.36, 9.2, 4.55]), 0.75, 0.75, from: 1, to: 0.4))
        out.append(fine(curve([10.2, 5.75, 9.95, 5.62, 9.7, 5.62, 9.5, 5.7]), 0.5, 0.3))
        return out + hairs(of: curve(brow, 40), 17, seed: 3)
    }()

    /// Eine Braue aus einzelnen Härchen
    private static func hairs(of p: [Pt], _ n: Int, seed: UInt64) -> [Line] {
        var r = Dice(seed)
        return (0..<n).map { i in
            let u = Double(i) / Double(n - 1), k = Int(u * Double(p.count - 3)), d = p[k + 1] - p[k], way = d * (1 / max(1e-6, d.length))
            let long = 0.75 + 0.35 * (1 - abs(u - 0.4)), rise = 0.42 * pow(1 - u, 0.7) + 0.02
            let a = p[k] + Pt(x: 0.10 * r.sym(), y: 0.20 * (1 - u) + 0.05 * r.sym())
            let e = a + way * long - Pt(x: 0, y: rise * 0.55)
            return fine([a, (a + e) * 0.5 - Pt(x: 0, y: 0.05), e], 0.75, 0.55 + 0.3 * r.next(), from: 1, to: 0.2)
        }
    }

    // MARK: Flächen aus Linien

    static func normals(_ p: [Pt]) -> [Pt] {
        p.indices.map { i in
            let d = p[min(p.count - 1, i + 1)] - p[max(0, i - 1)], l = max(1e-9, d.length)
            return Pt(x: -d.y / l, y: d.x / l)
        }
    }

    static func band(_ p: [Pt], _ n: [Pt], _ width: [Double]) -> [Pt] {
        p.indices.map { p[$0] + n[$0] * (width[$0] / 2) } + p.indices.reversed().map { p[$0] - n[$0] * (width[$0] / 2) }
    }

    // MARK: Kopfhaut und Zielumriss

    /// Mitte des Schädels
    static let middle = Pt(x: 0.35, y: -4.6)
    /// Der fertige Schnitt von der Seite, vom Pony über den Scheitel in den Nacken
    static let goal = curve([
        11.32, -6.5, 11.5, -7.9, 11.4, -9.4, 10.7, -10.9, 9.4, -13.6, 5.3, -15.8, 0.0, -15.9, -5.6, -16.0, -10.9, -12.3, -11.1, -6.6,
        -11.2, -4.4, -10.2, -2.4, -8.9, -0.6, -7.9, 0.8, -7.0, 2.0, -6.5, 3.6,
    ], 24)
    private static let skull = curve([
        10.05, -5.15, 9.85, -7.5, 8.5, -10.1, 6.3, -11.5, 4.4, -12.75, 1.9, -13.4, -0.6, -13.4, -4.7, -13.4, -9.35, -10.4, -9.45, -5.4,
        -9.5, -2.9, -8.9, -0.8, -8.0, 0.8, -7.1, 2.3, -6.35, 4.4, -6.15, 6.8, -6.1, 8, -6.2, 10, -6.7, 12,
    ], 60)
    /// Unter dem Nacken geht der Zielumriss am Hals weiter, dort endet kein Haar mehr
    private static let around = goal + curve([-6.5, 3.6, -6.35, 4.6, -6.35, 6.0, -6.35, 7.2, -6.35, 8.6, -6.5, 10, -7.0, 12], 24).dropFirst()

    /// Abstand von der Mitte für jeden Winkel, in halben Grad von vorn über oben nach hinten
    struct Rim {
        private var r: [Double] = []
        private static let steps = 540, first = 0.6, span = 5.0

        init(_ line: [Pt]) {
            var polar: [(a: Double, r: Double)] = []
            for p in line {
                let d = p - Head.middle
                var a = atan2(d.y, d.x)
                if let l = polar.last { while a - l.a > .pi { a -= 2 * .pi }; while a - l.a < -.pi { a += 2 * .pi } }
                polar.append((a, d.length))
            }
            var k = 0
            for i in 0...Self.steps {
                let a = Self.first - Self.span * Double(i) / Double(Self.steps)
                while k < polar.count - 2, polar[k + 1].a > a { k += 1 }
                let l = polar[k], n = polar[k + 1]
                r.append(l.r + (n.r - l.r) * min(1, max(0, (l.a - a) / max(1e-9, l.a - n.a))))
            }
        }

        func at(_ angle: Double) -> Double {
            let a = angle > Self.first ? angle - 2 * .pi : angle
            let x = min(Double(Self.steps) - 0.001, max(0, (Self.first - a) / Self.span * Double(Self.steps))), i = Int(x)
            return r[i] + (r[i + 1] - r[i]) * (x - Double(i))
        }
    }

    private static let skin = Rim(skull), aim = Rim(around)

    /// Halbe Breite des Kopfs, und wie dick die Haare an der Seite am Ende liegen
    private static let half = 7.35, thick = 1.5

    /// Abstand von der Mitte bis zur Kopfhaut und bis zum fertigen Schnitt, in Richtung w
    static func depth(_ w: Pt3) -> (skin: Double, goal: Double) {
        let a = atan2(w.y, w.x), m = (w.x * w.x + w.y * w.y).squareRoot(), p = 2.2
        func reach(_ r: Double, _ side: Double) -> Double { pow(pow(m / r, p) + pow(abs(w.z) / side, p), -1 / p) }
        return (reach(skin.at(a), half), reach(aim.at(a), half + thick))
    }
}

/// Zufall, der immer gleich ausfällt. Sonst sähe der Kopf jedes Mal anders aus.
struct Dice {
    private var s: UInt64
    init(_ seed: UInt64) { s = seed }
    /// 0…1
    mutating func next() -> Double {
        s = s &+ 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
    }
    /// −1…1
    mutating func sym() -> Double { 2 * next() - 1 }
}

// MARK: Haare

/// Eine Strähne: Sie wurzelt am Kopf, läuft vom Wirbel weg und fällt mit der Schwerkraft
struct Strand {
    /// Alle Hair.step cm ein Punkt auf der Kopfhaut und dazu, wie weit das Haar dort absteht
    var skin: [Pt3]
    var lift: [Pt3]
    /// Richtung von der Kopfmitte aus, für Licht und Sichtbarkeit
    var out: [Pt3]
    /// So lang ist sie im fertigen Schnitt, in cm
    var full: Double
    /// 0…1, wie viel davon bis dahin noch wächst. Oben und im Nacken bleibt die Länge, wie sie ist.
    var gain: Double
    /// 0 liegt unten, 1 obenauf
    var layer: Double
    /// 0…1, macht jede Strähne etwas anders
    var mood: Double
    /// Zur wievielten Strähne ihres Büschels sie gehört
    var turn: Int

    /// Länge in cm. t: 0 frisch geschnitten, 1 am Ziel. grow: so viel wächst dazwischen.
    func length(_ t: Double, grow: Double) -> Double { let s = short(grow); return s + (full - s) * t }
    func short(_ grow: Double) -> Double { max(min(full, 0.45), full - grow * gain) }
}

enum Hair {
    static let step = 0.3
    /// Oben, an den Seiten und hinten, in cm, wenn der Schnitt fertig ist
    static let top = 7.0, side = 3.8, back = 4.8, nape = 1.0

    static func smooth(_ v: Double) -> Double { let x = min(1, max(0, v)); return x * x * (3 - 2 * x) }

    /// Haaransatz von der Seite
    private static let edge: [Pt] = pairs([
        8.55, -9.55, 7.6, -9.6, 6.6, -9.1, 6.1, -7.8, 6.15, -6.3, 4.9, -5.0, 3.4, -3.4, 2.9, -1.2, 2.7, 1.1, 1.1, 1.1, 0.8, -1.2, 0.2, -2.9,
        -1.0, -3.4, -2.4, -3.0, -3.1, -1.2, -3.2, 0.6, -3.9, 1.9, -5.0, 2.9, -6.5, 3.4, -9, 3.5, -14, 0, -14, -18, 9.5, -18,
    ])
    /// Hier hört das Haar im fertigen Schnitt auf: Nacken, hinter dem Ohr, über dem Ohr, Kotelette, Schläfe, Pony
    private static let cut: [Pt] = pairs([
        -9, 3.7, -7, 3.7, -6, 3.4, -5, 2.5, -4.2, 0.9, -3.6, -1.6, -2.6, -3.1, -1.2, -3.4, 0.1, -3.0, 0.7, -1.0, 1.3, 0.4, 2.0, -0.1, 2.6, -1.2,
        3.2, -2.3, 4.1, -3.7, 5.3, -5.0, 6.7, -5.9, 8, -6.3, 11, -6.5,
    ])
    /// Zusätzliche Büschel an den Kanten, damit Kotelette, Nacken und Pony dicht sind
    private static let dense: [Double] = [
        1.7, -2.2, 7.3, 2.3, -1.4, 7.3, 1.5, -0.8, 7.3, 2.1, -0.2, 7.3, 1.7, 0.5, 7.3, 2.9, -2.9, 7.2, -0.4, -4.2, 7.4, -1.6, -4.2, 7.4,
        0.9, -4.0, 7.4, -2.8, -3.6, 7.2, -3.7, -0.8, 6.6, -3.9, 0.5, 6.2, -4.6, 1.6, 5.4, -5.2, 2.3, 4.4, -5.9, 2.5, 3.2, -6.4, 2.2, 1.8,
        -6.6, 2.7, 0.6, -5.6, 1.5, 4.6, 8.1, -9.6, 0.3, 7.9, -9.8, 1.1, 8.0, -9.6, 2.0, 7.8, -9.6, 2.9, 7.4, -9.5, 3.8, 7.0, -9.1, 4.8,
    ]

    /// Bis hier sollen die Seiten reichen: hinter dem Ohr hoch, oben am Ohr entlang und vorn zur Schläfe
    static let mark: [Pt] = Head.curve([-4.7, 0.9, -4.3, -0.6, -3.9, -2.4, -2.7, -3.35, -1.9, -4.0, -0.7, -3.95, 0.2, -3.2, 1.0, -2.4, 0.9, -0.2, 1.5, 0.4, 2.3, 0.45, 2.6, -1.5, 4.0, -3.3], 16)

    private static func pairs(_ v: [Double]) -> [Pt] { stride(from: 0, to: v.count - 1, by: 2).map { Pt(x: v[$0], y: v[$0 + 1]) } }

    private static func inside(_ p: Pt) -> Bool {
        var r = false, j = edge.count - 1
        for i in edge.indices {
            let a = edge[i], b = edge[j]
            if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { r.toggle() }
            j = i
        }
        return r
    }

    /// Höhe der Schnittkante an der Stelle x
    static func line(at x: Double) -> Double {
        guard x > cut[0].x else { return cut[0].y }
        for (a, b) in zip(cut, cut.dropFirst()) where x <= b.x { return a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x) }
        return cut[cut.count - 1].y
    }

    /// 0 oben und an der Seite, 1 ganz unten im Nacken. Dort ist es kurz und liegt an.
    private static func neck(_ p: Pt3) -> Double { smooth((p.y + 4.2) / 5.4) * smooth((-p.x - 2.6) / 2.2) }

    /// 1 an den Seiten bis zum Ohr, dort soll es wachsen. Oben und im Nacken bleibt die Länge.
    private static func grows(_ p: Pt3) -> Double { smooth((p.y + 9.4) / 3) * (1 - neck(p)) * smooth((p.x + 6.5) / 3) }

    /// So lang wird das Haar höchstens, je nach Stelle
    private static func limit(_ p: Pt3) -> Double {
        let high = smooth((-p.y - 7.2) / 4.2), rear = smooth((-p.x - 3) / 4)
        let long = side + (back - side) * rear * (1 - high) + (top - side) * high
        return long + (nape - long) * neck(p)
    }

    /// Punkt auf dem Scheitel, von dem die Haare weglaufen, in Grad
    private static func whorl(_ degrees: Double) -> Pt3 { Pt3(x: cos(degrees * .pi / 180), y: sin(degrees * .pi / 180), z: 0) }

    /// Oben lockig, an den Seiten und vorn nach unten geföhnt
    private static func curl(_ p: Pt3) -> Double { 0.24 + 0.76 * smooth((-p.y - 7.4 + 4.2 * smooth((-p.x - 1) / 4)) / 3.4) * (1 - 0.4 * smooth((p.x - 7.2) / 2.4)) }

    private struct Way { var skin: [Pt3] = [], lift: [Pt3] = [], out: [Pt3] = []; var cut: Double? }

    private static func walk(_ start: Pt3, from pole: Pt3, _ bend: (turn: Double, wave: Double, phase: Double), layer: Double) -> Way {
        var w = start, way = Way()
        let mid = Pt3(x: Head.middle.x, y: Head.middle.y, z: 0)
        for i in 0..<34 {
            let s = Double(i) * step, d = Head.depth(w), q = mid + w * d.skin
            way.skin.append(q)
            way.lift.append(w * (1.3 * layer * (1 - exp(-s / 2.4)) * (d.goal - d.skin)))
            way.out.append(w)
            if way.cut == nil, s > 0.5, q.y > line(at: q.x) { way.cut = s }
            // Vom Wirbel weg, und wo der Kopf steil ist, nach unten
            let flow = (w * w.dot(pole) - pole).unit
            let pull = 0.7 + 1.4 * smooth((q.y + 5.5) / 5)
            let fall = (Pt3(x: 0, y: 1, z: 0) - w * w.y) * pull
            let ahead = (flow + fall).unit, a = bend.turn + bend.wave * curl(q) * smooth(s / 1.4) * sin(s * 1.34 + bend.phase)
            w = (w * d.skin + (ahead * cos(a) + w.cross(ahead) * sin(a)) * step).unit
        }
        return way
    }

    /// Alle Strähnen des Kopfs. Wird einmal gerechnet.
    static let strands: [Strand] = grow()

    private static func grow() -> [Strand] {
        var r = Dice(5), seeds: [(at: Pt3, pole: Double?)] = [], out: [Strand] = []
        let n = 420, golden = Double.pi * (3 - 5.0.squareRoot())
        for i in 0..<n {
            let y = 1 - 2 * (Double(i) + 0.5) / Double(n), rad = (1 - y * y).squareRoot(), a = golden * Double(i)
            let dx = 0.05 * r.sym(), dy = 0.05 * r.sym(), dz = 0.05 * r.sym()
            seeds.append((Pt3(x: rad * cos(a) + dx, y: y + dy, z: rad * sin(a) + dz).unit, nil))
        }
        for i in stride(from: 0, to: dense.count, by: 3) {
            for sign in [1.0, -1.0] {
                let dx = 0.2 * r.sym(), dy = 0.2 * r.sym()
                seeds.append((Pt3(x: dense[i] - Head.middle.x + dx, y: dense[i + 1] - Head.middle.y + dy, z: sign * dense[i + 2]).unit, nil))
            }
        }
        // Am Wirbel laufen Haare von hinten nach vorn und von vorn nach hinten übereinander, sonst klafft dort eine Lücke
        for (from, pole) in [([-152.0, -144, -136, -128, -120], -168.0), ([-86, -93, -100, -107, -114], -62)] {
            for degrees in from {
                for z in [-0.7, 0.1, 0.8] {
                    let a = (degrees + 4 * r.sym()) * .pi / 180
                    seeds.append((Pt3(x: cos(a), y: sin(a), z: (z + 0.3 * r.sym()) / 9).unit, pole))
                }
            }
        }
        for (c, own) in seeds {
            var turn = 0.10 * r.sym()
            // Gewellt: Büschel, die nebeneinander liegen, schwingen im Gleichtakt
            let wave = 0.98 + 0.16 * r.sym(), phase = 2.4 * atan2(c.z, -c.y) + 1.8 * c.x + 0.45 * r.sym()
            var layer = 0.36 + 0.64 * r.next()
            let size = r.sym()
            if own != nil { layer = 0.72 + 0.28 * r.next(); turn *= 0.35 }
            var angle = atan2(c.y, c.x) * 180 / .pi
            if angle > 40 { angle -= 360 }
            _ = r.sym()
            let pole = whorl(own ?? (-140 + 26 * smooth((-angle - 100) / 60)))
            let lead = walk(c, from: pole, (turn, wave, phase), layer: layer)
            for k in 0..<3 {
                let dx = 0.07 * r.sym(), dy = 0.07 * r.sym(), dz = 0.07 * r.sym()
                let w = Pt3(x: c.x + dx, y: c.y + dy, z: c.z + dz).unit
                let e1 = r.sym(), e2 = r.sym(), e3 = r.sym(), mood = r.next()
                let root = Pt3(x: Head.middle.x, y: Head.middle.y, z: 0) + w * Head.depth(w).skin
                guard inside(Pt(x: root.x, y: root.y)) else { continue }
                let l = min(1, max(0.12, layer + 0.14 * e1))
                let way = walk(w, from: pole, (turn + 0.05 * e2, wave, phase), layer: l)
                var full = limit(root) * (1 + 0.10 * size + 0.05 * e3)
                if let c = way.cut {
                    // Der Pony fällt in lockeren Strähnen: Die meisten Büschel enden auf der Stirn, ein paar hängen tiefer
                    let tip = way.skin[min(way.skin.count - 1, Int(c / step))], front = smooth((tip.x - 4.6) / 2.6), u = (size + 1) / 2
                    full = min(full, c * (1 + 0.05 * e3 + 0.03 * size * (1 - front) + front * (0.25 * u * u - 0.18)))
                }
                guard full >= 0.8 else { continue }
                // Zur Spitze hin läuft das Büschel zusammen
                func lay(_ full: Double) -> Strand {
                    var s = Strand(skin: [], lift: [], out: way.out, full: full, gain: grows(root), layer: l, mood: mood, turn: k)
                    for i in way.skin.indices {
                        let f = 0.84 * smooth(Double(i) * step / full)
                        s.skin.append(way.skin[i] + (lead.skin[i] - way.skin[i]) * f)
                        s.lift.append(way.lift[i] + (lead.lift[i] - way.lift[i]) * f)
                    }
                    return s
                }
                var s = lay(full)
                // Vorn hängt nichts über die Augenbraue
                while s.full > 1.5 {
                    let e = min(s.skin.count - 1, Int(s.full / step) + 1), tip = s.skin[e] + s.lift[e]
                    guard tip.x > 5.8, tip.y > -5.4 else { break }
                    s = lay(s.full - step)
                }
                out.append(s)
            }
        }
        return out
    }
}

// MARK: Zeichnen

/// Viele Vielecke, die in einem Zug gefüllt werden
struct Shapes {
    var points: [Pt] = []
    /// Wo jedes Vieleck endet
    var ends: [Int] = []
    mutating func close() { ends.append(points.count) }
}

/// Die Haare aus einer Richtung, fertig zum Zeichnen. Alles in cm.
struct HairView {
    private struct Line {
        var skin: [Pt]
        var lift: [Pt]
        var tone: [Double]
        var strand: Strand
        var width: Double
        /// Davor liegt sie hinter dem Kopf
        var first: Int
        var order: Double
    }

    /// Wie viele Ebenen übereinander liegen. Jede deckt die darunter mit einem schmalen dunklen Rand ab.
    static let floors = 8
    /// Stufen von dunkel bis weiß und von weiß bis Pfirsich
    static let grays = 8, warms = 4

    private var floors: [[Line]]

    static let side = HairView()

    private init() {
        let light = Pt3(x: 0.45, y: -0.75, z: 0.5).unit
        var all: [Line] = []
        for s in Hair.strands {
            let k = min(s.skin.count - 1, Int(s.full * 0.7 / Hair.step)), deep = s.skin[k].z + s.lift[k].z
            guard deep > -0.9, let first = s.out.firstIndex(where: { $0.z * 9.5 > -0.9 }), first < 6 else { continue }
            // Enge Schlaufen am Rand sehen nach Drahtbürste aus
            let end = min(s.skin.count - 1, Int(s.full / Hair.step)), a = s.skin[first] + s.lift[first], b = s.skin[end] + s.lift[end]
            guard Pt(x: b.x - a.x, y: b.y - a.y).length > 0.62 * Double(end - first) * Hair.step else { continue }
            let tone = s.out.enumerated().map { i, w -> Double in
                let shine = 0.42 + 0.62 * pow(max(0, w.dot(light)), 1.4)
                // Am Ansatz und hinter dem Kopf dunkel, unten liegende Haare auch
                let root = Hair.smooth((Double(i) + 0.4) * Hair.step + 0.12), seen = Hair.smooth((w.z * 9.5 + 0.9) / 1.3)
                return min(1, shine * (0.5 + 0.5 * s.layer + 0.16 * (s.mood - 0.5))) * root * seen
            }
            all.append(Line(skin: s.skin.map { Pt(x: $0.x, y: $0.y) }, lift: s.lift.map { Pt(x: $0.x, y: $0.y) }, tone: tone, strand: s,
                            width: 0.105 * (0.72 + 0.75 * s.mood * s.mood), first: first, order: deep * 0.5 + 2.4 * s.layer))
        }
        all.sort { $0.order < $1.order }
        floors = Array(repeating: [], count: Self.floors)
        for (i, l) in all.enumerated() {
            // Die drei Strähnen eines Büschels liegen auf verschiedenen Ebenen, damit man jede einzeln sieht
            let f = i * Self.floors / all.count + l.strand.turn - 1
            floors[min(Self.floors - 1, max(0, f))].append(l)
        }
    }

    var count: Int { floors.reduce(0) { $0 + $1.count } }

    struct Floor {
        /// Dunkler Rand um jede Strähne
        var gap = Shapes()
        /// Je Farbe die Strähnen: Helligkeit mal warms + 1, dazu wie viel Pfirsich
        var inks = Array(repeating: Shapes(), count: (HairView.grays + 1) * (HairView.warms + 1))
    }

    struct Paint {
        var floors: [Floor] = []
        /// Mittellinien aller Strähnen, breit gezogen die dunkle Masse darunter
        var mass = Shapes()
        /// Was gewachsen ist, für das Leuchten
        var glow = Shapes()
    }

    /// Farbe zu einem Platz in inks, Rot, Grün, Blau. Das warme Ende ist Ink.gain.
    static func color(_ i: Int) -> (r: Double, g: Double, b: Double) {
        let g = Double(i / (warms + 1)) / Double(grays), m = Double(i % (warms + 1)) / Double(warms), q = 0.82 + 0.18 * g
        func mix(_ v: Double) -> Double { g + (v * q - g) * m }
        return (mix(254 / 255), mix(195 / 255), mix(148 / 255))
    }

    /// t: 0 frisch geschnitten, 1 am Ziel. grow: so viele cm wachsen dazwischen. warm: false, wenn nichts mehr leuchten soll.
    func paint(_ t: Double, grow: Double, warm: Bool = true) -> Paint {
        var out = Paint()
        var p: [Pt] = [], w: [Double] = [], tones: [Int] = []
        for lines in floors {
            var floor = Floor()
            for l in lines {
                let short = l.strand.short(grow), long = l.strand.length(t, grow: grow)
                let whole = min(l.skin.count - 2, Int(long / Hair.step)), rest = long / Hair.step - Double(whole)
                guard whole - l.first >= 1 else { continue }
                let up = 1 - 0.38 * (1 - t) * l.strand.gain
                p.removeAll(keepingCapacity: true); w.removeAll(keepingCapacity: true); tones.removeAll(keepingCapacity: true)
                for i in l.first...whole { p.append(l.skin[i] + l.lift[i] * up) }
                if rest > 0.08 {
                    let e = l.skin[whole + 1] + l.lift[whole + 1] * up
                    p.append(p[p.count - 1] + (e - p[p.count - 1]) * rest)
                }
                let new = max(0.6, long - short)
                for i in p.indices {
                    let s = min(long, Double(l.first + i) * Hair.step), u = s / long, x = min(1, (1 - u) / 0.55)
                    w.append(l.width * min(1, 0.2 + s / 0.75) * (0.22 + 0.78 * x * (1.22 - 0.22 * x)))
                    guard i < p.count - 1 else { break }
                    let m = min(1, max(0, (s + Hair.step / 2 - short) / new))
                    // Ohne das warme Licht darf das Haar hinten heller sein, sonst verschwindet der Nacken
                    let g = warm ? l.tone[l.first + i] : l.tone[l.first + i].squareRoot()
                    let a = Int((g * Double(Self.grays)).rounded()), b = warm ? Int((m * (0.75 + 0.25 * m) * Double(Self.warms)).rounded()) : 0
                    tones.append(a * (Self.warms + 1) + b)
                }
                let n = Head.normals(p)
                Self.add(p, n, w, 0...(p.count - 1), extra: 0.07, lap: 0, to: &floor.gap)
                var from = 0
                for i in 1...tones.count where i == tones.count || tones[i] != tones[from] {
                    if tones[from] > 0 { Self.add(p, n, w, from...i, extra: 0, lap: 0.012, to: &floor.inks[tones[from]]) }
                    if warm, tones[from] % (Self.warms + 1) > 1 { Self.add(p, n, w, from...i, extra: 0.045, lap: 0.012, to: &out.glow) }
                    from = i
                }
                out.mass.points += p.prefix(max(2, p.count * 4 / 5 + 1))
                out.mass.close()
            }
            out.floors.append(floor)
        }
        return out
    }

    /// Ein Stück Strähne als Fläche. lap: etwas über die Enden hinaus, damit zwischen zwei Farben keine Naht bleibt.
    private static func add(_ p: [Pt], _ n: [Pt], _ w: [Double], _ range: ClosedRange<Int>, extra: Double, lap: Double, to s: inout Shapes) {
        func spot(_ i: Int) -> Pt {
            guard lap > 0, i == range.lowerBound || i == range.upperBound else { return p[i] }
            let k = i == range.upperBound ? lap : -lap
            return Pt(x: p[i].x + n[i].y * k, y: p[i].y - n[i].x * k)
        }
        for i in range { s.points.append(spot(i) + n[i] * (w[i] / 2 + extra)) }
        for i in range.reversed() { s.points.append(spot(i) - n[i] * (w[i] / 2 + extra)) }
        s.close()
    }
}
