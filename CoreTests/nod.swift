import Foundation

/// Spielt einen Kopf vor, so wie ihn die AirPods sehen
struct HeadPlay {
    typealias Way = (Double) -> Double

    var hz = 25.0
    /// Neigung vom ganzen Körper nach vorn: 0 steht, 85 im Stütz, -88 auf dem Rücken
    var body: Way = { _ in 0 }
    /// Kopf gegen den Körper, in Grad: nach vorn, nach links gedreht, zur Schulter
    var pitch: Way = { _ in 0 }
    var yaw: Way = { _ in 0 }
    var roll: Way = { _ in 0 }
    var jolt: Way = { _ in 0.015 }
    /// So schief sitzen die AirPods: um die Ohrachse, um die Längsachse, um die Nase
    var seat = (0.0, 0.0, 0.0)
    var noise = 1.0
    /// Nur Schwerkraft und Blick, ohne Drehrate
    var blind = false
    /// Zeiten, in denen nichts ankommt
    var gaps: [ClosedRange<Double>] = []
    var seed: UInt64 = 7

    private struct M {
        var a: Vec, b: Vec, c: Vec
        static func * (m: M, v: Vec) -> Vec { Vec(x: m.a * v, y: m.b * v, z: m.c * v) }
        var t: M { M(a: Vec(x: a.x, y: b.x, z: c.x), b: Vec(x: a.y, y: b.y, z: c.y), c: Vec(x: a.z, y: b.z, z: c.z)) }
        static func * (m: M, n: M) -> M { let k = n.t; return M(a: Vec(x: m.a * k.a, y: m.a * k.b, z: m.a * k.c), b: Vec(x: m.b * k.a, y: m.b * k.b, z: m.b * k.c), c: Vec(x: m.c * k.a, y: m.c * k.b, z: m.c * k.c)) }
        static func x(_ d: Double) -> M { let w = d * .pi / 180; return M(a: Vec(x: 1), b: Vec(y: cos(w), z: -sin(w)), c: Vec(y: sin(w), z: cos(w))) }
        static func y(_ d: Double) -> M { let w = d * .pi / 180; return M(a: Vec(x: cos(w), z: sin(w)), b: Vec(y: 1), c: Vec(x: -sin(w), z: cos(w))) }
        static func z(_ d: Double) -> M { let w = d * .pi / 180; return M(a: Vec(x: cos(w), y: -sin(w)), b: Vec(x: sin(w), y: cos(w)), c: Vec(z: 1)) }
    }

    private func turn(_ t: Double) -> M { M.x(-body(t)) * M.z(yaw(t)) * M.x(-pitch(t)) * M.y(roll(t)) }
    private var sit: M { M.x(seat.0) * M.z(seat.1) * M.y(seat.2) }

    /// Eingemessen, so wie die AirPods gerade sitzen
    var fit: PostureFit {
        let s = sit.t
        return PostureFit(straight: s * Vec(z: -1), bent: s * (M.x(28) * Vec(z: -1)))
    }

    func samples(_ seconds: Double) -> [HeadSample] {
        var g = Rng(s: seed), out: [HeadSample] = []
        let s = sit.t, h = 0.002
        for i in 0..<Int(seconds * hz) {
            let t = Double(i) / hz
            if gaps.contains(where: { $0.contains(t) }) { continue }
            let r = turn(t), d = r.t * turn(t + h)
            // Aus der kleinen Drehung wird die Drehrate
            let w = Vec(x: (d.c.y - d.b.z) / 2 / h, y: (d.a.z - d.c.x) / 2 / h, z: (d.b.x - d.a.y) / 2 / h)
            func e(_ k: Double) -> Vec { Vec(x: gauss(&g) * k * noise, y: gauss(&g) * k * noise, z: gauss(&g) * k * noise) }
            let look = r * Vec(y: 1)
            out.append(HeadSample(t: 1000 + t, gravity: (s * (r.t * Vec(z: -1)) + e(0.003)).unit, yaw: atan2(-look.x, look.y) + gauss(&g) * 0.003 * noise,
                                  spin: blind ? Vec() : s * w + e(0.013), jolt: max(0, jolt(t) + gauss(&g) * 0.004 * noise)))
        }
        return out
    }

    /// Was der Leser daraus macht, mit der Zeit seit dem Anfang
    func read(_ seconds: Double, _ f: PostureFit? = PostureFit()) -> [(t: Double, move: NodReader.Move)] {
        var r = NodReader(f), out: [(Double, NodReader.Move)] = []
        for x in samples(seconds) { for m in r.add(x) { out.append((x.t - 1000, m)) } }
        return out
    }

    // MARK: Bewegungen

    /// Ein Hin und Zurück ab `at`, weich an beiden Enden. lean: So viel schneller geht es hin als zurück.
    static func dip(_ t: Double, _ at: Double, _ deg: Double, _ long: Double, lean: Double = 0.5, stay: Double = 0) -> Double {
        let u = t - at, down = long * lean, up = long - down
        func soft(_ x: Double) -> Double { let c = max(0, min(1, x)); return c * c * (3 - 2 * c) }
        if u <= 0 || u >= long + stay { return 0 }
        return u < down ? deg * soft(u / down) : u < down + stay ? deg : deg * (1 - soft((u - down - stay) / up))
    }

    /// Kopfschütteln: links, rechts und so weiter
    static func wag(_ t: Double, _ at: Double, _ deg: Double, _ beat: Double, _ n: Double = 1.5) -> Double {
        let u = (t - at) / beat
        guard u > 0, u < n else { return 0 }
        // Am Anfang und am Ende kleiner
        let edge = min(1, min(u, n - u) * 3 + 0.35)
        return deg * edge * sin(2 * .pi * u)
    }

    static func ramp(_ t: Double, _ a: Double, _ b: Double, _ from: Double, _ to: Double) -> Double {
        let x = max(0, min(1, (t - a) / (b - a)))
        return from + (to - from) * x * x * (3 - 2 * x)
    }
}

extension HeadPlay {
    /// Zehn Minuten wie im echten Training: Liegestütze, Klimmzüge, Curls, Pausen mit Blick aufs iPhone, Trinken, Handtuch, Reden, Gehen, Musik
    static func gym(_ seed: UInt64) -> HeadPlay {
        struct Bit { var a: Double, b: Double, body: Way = { _ in 0 }, pitch: Way = { _ in 0 }, yaw: Way = { _ in 0 }, roll: Way = { _ in 0 }, jolt: Way = { _ in 0.02 } }
        var g = Rng(s: seed &* 7919), bits: [Bit] = [], t = 0.0
        func n(_ r: ClosedRange<Double>) -> Double { Double.random(in: r, using: &g) }
        while t < 600 {
            let from = t + n(0.4...1.5)
            var b = Bit(a: from, b: from + n(6...16))
            let f = n(0.35...0.6), q = n(0...6), size = n(0.7...1.3)
            switch Int.random(in: 0..<13, using: &g) {
            case 0: // Liegestütze, hin und wieder hoch
                b.b = from + n(22...36)
                let e = b.b
                b.body = { u in ramp(u, from, from + 1.8, 0, 82) - ramp(u, e - 2, e, 0, 82) + (u > from + 2 && u < e - 2 ? 4 * size * sin(2 * .pi * f * u) : 0) }
                b.pitch = { u in u > from + 2 && u < e - 2 ? 5 * size * sin(2 * .pi * f * u + q) : dip(u, from + 0.2, -20 * size, 1.5) + dip(u, e - 1.6, -22 * size, 1.5) }
                b.jolt = { u in 0.06 + 0.15 * abs(sin(2 * .pi * f * u)) }
            case 1: // Bankdrücken: auf den Rücken und zurück
                b.b = from + n(25...40)
                let e = b.b
                b.body = { u in ramp(u, from, from + 2.2, 0, -86) - ramp(u, e - 2.2, e, 0, -86) }
                b.pitch = { u in 3 * size * sin(2 * .pi * 0.3 * u) + dip(u, from + 0.5, 22 * size, 1.7) + dip(u, e - 2, 26 * size, 1.6) }
                b.yaw = { u in dip(u, from + 3, 12 * size, 1.6) }
            case 2: b.pitch = { u in -11 * size + 11 * size * cos(2 * .pi * f * u) }; b.body = { u in 6 * sin(2 * .pi * f * u) }; b.jolt = { u in 0.1 + 0.22 * abs(sin(2 * .pi * f * u)) } // Klimmzüge
            case 3: b.pitch = { u in 7 * size * sin(2 * .pi * 0.31 * u + q) }; b.body = { u in 5 * sin(2 * .pi * 0.31 * u) } // Curls
            case 4: b.body = { u in ramp(u, from, from + 1, 0, 48) - ramp(u, from + 9, from + 10, 0, 48) }; b.pitch = { u in 4 * size * sin(2 * .pi * 0.35 * u) }; b.b = from + 10 // Rudern
            case 5: // aufs iPhone schauen, mehrmals
                b.pitch = { u in dip(u, from, 32 * size, 0.7, stay: 1.8) + dip(u, from + 4, 24 * size, 0.6, stay: 0.6) }
            case 6: b.pitch = { u in dip(u, from, -36 * size, 1.3, stay: 2) } // trinken
            case 7: b.yaw = { u in dip(u, from, 45 * size, 0.9, stay: 0.6) - dip(u, from + 2.6, 38 * size, 0.8, stay: 0.4) } // umschauen
            case 8: // Handtuch
                b.pitch = { u in 11 * size * sin(u * 18) + 5 * sin(u * 12.3) }; b.yaw = { u in 10 * size * sin(u * 16 + 1) }; b.roll = { u in 8 * sin(u * 20 + 2) }; b.jolt = { _ in 0.42 }
                b.b = from + n(3...6)
            case 9: // gehen
                b.pitch = { u in 2.6 * size * sin(2 * .pi * 1.9 * u) }; b.yaw = { u in 4 * size * sin(2 * .pi * 0.95 * u) + dip(u, from + 2, 20, 1.6) }; b.roll = { u in 2 * sin(2 * .pi * 0.95 * u + 1) }
                b.jolt = { u in 0.15 + 0.13 * abs(sin(2 * .pi * 1.9 * u)) }
            case 10: b.pitch = { u in 6.5 * size * sin(2 * .pi * 1.75 * u) } // zur Musik
            case 11: b.pitch = { u in 2.6 * size * sin(u * 3.1) + 1.7 * sin(u * 7.3) }; b.yaw = { u in 5 * size * sin(u * 1.7) + 2 * sin(u * 5.9) } // reden
            default: b.pitch = { u in dip(u, from, 20 * size, 1.6, stay: 3) }; b.roll = { u in dip(u, from + 1, 14 * size, 1.8, stay: 1) } // Hanteln umbauen
            }
            bits.append(b)
            t = b.b
        }
        // Am Rand weich ein- und ausblenden
        func pick(_ u: Double, _ k: (Bit) -> Way, _ rest: Double = 0) -> Double {
            guard let b = bits.first(where: { $0.a <= u && u < $0.b }) else { return rest }
            return k(b)(u) * min(1, (u - b.a) / 0.35, (b.b - u) / 0.35)
        }
        return HeadPlay(body: { pick($0) { $0.body } }, pitch: { pick($0) { $0.pitch } }, yaw: { pick($0) { $0.yaw } }, roll: { pick($0) { $0.roll } }, jolt: { max(0.015, pick($0) { $0.jolt }) }, seed: seed)
    }
}

extension Array where Element == (t: Double, move: NodReader.Move) {
    var nods: Int { filter { if case .nod = $0.move { return true }; return false }.count }
    var shakes: Int { filter { if case .shake = $0.move { return true }; return false }.count }
    /// So oft wurde zweimal oder dreimal hintereinander genickt
    var doubles: Int { filter { if case let .nodded(n) = $0.move { return n == 2 || n == 3 }; return false }.count }
    var words: String { map { "\(String(format: "%.1f", $0.t)) \($0.move)" }.joined(separator: ", ") }
}

func testNod() {
    typealias P = HeadPlay

    // Die Achsen stimmen: nach vorn heißt für die Haltung und fürs Nicken dasselbe
    let bow = P(pitch: { P.ramp($0, 0.5, 1, 0, 30) }, noise: 0).samples(2)
    check(abs(PostureFit().angle(bow.last!.gravity).front - 30) < 0.1, "Kinn runter ist vorn: \(PostureFit().angle(bow.last!.gravity))")
    var r = NodReader()
    for x in bow { _ = r.add(x) }
    check(abs(r.tilt - 30) < 0.5 && !r.flat, "Neigung \(r.tilt)")

    // Ehrliches Nicken in allen Größen, Tempos und Lagen
    var miss: [String] = [], twice: [String] = [], n = 0
    for hz in [25.0, 50] {
        for (name, body) in [("sitzend", 0.0), ("vorgebeugt", 40), ("Stütz", 85), ("Rücken", -88)] {
            for deg in [9.5, 12, 18, 26, 38] {
                for long in [0.36, 0.5, 0.7, 0.95, 1.15] where deg / long < 75 {
                    for lean in [0.35, 0.5, 0.62] {
                        for sign in [1.0, -1] {
                            n += 1
                            let p = P(hz: hz, body: { _ in body }, pitch: { P.dip($0, 1.5, deg * sign, long, lean: lean) }, seed: UInt64(n))
                            let m = p.read(4)
                            if m.nods == 0 { miss.append("\(name) \(deg)° in \(long) s, \(lean), \(sign), \(hz) Hz") }
                            if m.nods > 1 || m.shakes > 0 { twice.append("\(name) \(deg)° in \(long) s: \(m.words)") }
                        }
                    }
                }
            }
        }
    }
    check(miss.isEmpty, "Nicken übersehen: \(miss.count) von \(n), \(miss.prefix(8))")
    check(twice.isEmpty, "Einmal genickt, mehr gezählt: \(twice.count), \(twice.prefix(6))")

    // Zweimal und dreimal hintereinander
    var pairs: [String] = []
    for hz in [25.0, 50] { for deg in [10.0, 16, 26] { for long in [0.38, 0.5, 0.7] { for pause in [0.0, 0.12, 0.28] { for k in [2, 3] { for lift in [0.0, 0.3] {
        let step = long + pause
        // Viele federn dazwischen ein Stück über die Mitte zurück
        let p = P(hz: hz, pitch: { t in (0..<k).reduce(0) { $0 + P.dip(t, 1.5 + Double($1) * step, deg * (1 + lift), long) } - (t > 1.5 + long * 0.5 && t < 1.5 + Double(k) * step - long * 0.5 ? deg * lift : 0) * 1 }, seed: UInt64(pairs.count + 3))
        let m = lift == 0 ? p.read(5) : P(hz: hz, pitch: { t in (0..<k).reduce(0) { $0 + P.dip(t, 1.5 + Double($1) * step, deg, long) } }, seed: 5).read(5)
        if m.doubles != 1 || m.nods != k { pairs.append("\(k) mal \(deg)° in \(long)+\(pause) s, \(hz) Hz: \(m.words)") }
    } } } } } }
    check(pairs.isEmpty, "Doppelt genickt: \(pairs.count) falsch, \(pairs.prefix(5))")

    // Kopfschütteln
    var no: [String] = [], k = 0
    for hz in [25.0, 50] { for body in [0.0, 85, -88] { for deg in [11.0, 16, 25, 35] { for beat in [0.42, 0.55, 0.75, 0.95] where deg / beat < 62 { for cycles in [1.0, 1.5, 2.5] {
        k += 1
        let m = P(hz: hz, body: { _ in body }, yaw: { P.wag($0, 1.5, deg, beat, cycles) }, seed: UInt64(k)).read(5)
        if m.shakes < 1 || m.nods > 0 { no.append("\(deg)° alle \(beat) s, \(cycles) mal, \(body)°, \(hz) Hz: \(m.words)") }
    } } } } }
    check(no.isEmpty, "Kopfschütteln: \(no.count) von \(k) falsch, \(no.prefix(6))")

    // Was nichts heißt
    func none(_ what: String, _ seconds: Double, _ p: P, line: Int = #line) {
        for s in [1, 2, 3] as [UInt64] { var q = p; q.seed = s; let m = q.read(seconds); check(m.nods + m.shakes == 0, "\(what): \(m.words)", line: line) }
    }
    func calm(_ what: String, _ seconds: Double, _ p: P, line: Int = #line) {
        for s in [1, 2, 3] as [UInt64] { var q = p; q.seed = s; let m = q.read(seconds); check(m.doubles == 0, "\(what): \(m.words)", line: line) }
    }
    none("Still sitzen", 60, P())
    none("Starkes Rauschen", 60, P(noise: 3))
    none("Aufs iPhone schauen und lesen", 8, P(pitch: { P.dip($0, 1.5, 35, 0.8, stay: 3) }))
    none("Kurzer Blick aufs iPhone", 5, P(pitch: { P.dip($0, 1.5, 30, 0.6, stay: 0.5) }))
    none("Trinken", 8, P(pitch: { P.dip($0, 1.5, -38, 1.4, stay: 2) }))
    none("Zur Decke schauen", 8, P(pitch: { P.dip($0, 1.5, -45, 1.2, stay: 0.8) }))
    none("Blick zur Seite", 6, P(yaw: { P.dip($0, 1.5, 50, 0.9, stay: 0.7) }))
    none("Schneller Blick zur Seite", 6, P(yaw: { P.dip($0, 1.5, 40, 0.8) }))
    none("Links und rechts schauen", 8, P(yaw: { P.dip($0, 1.5, 45, 0.9, stay: 0.4) - P.dip($0, 2.9, 45, 0.9, stay: 0.4) }))
    none("Gehen", 60, P(pitch: { 2.6 * sin(2 * .pi * 1.9 * $0) }, yaw: { 4 * sin(2 * .pi * 0.95 * $0) }, roll: { 2 * sin(2 * .pi * 0.95 * $0 + 1) }, jolt: { 0.16 + 0.12 * abs(sin(2 * .pi * 1.9 * $0)) }))
    none("Reden", 40, P(pitch: { 2.4 * sin($0 * 3.1) + 1.5 * sin($0 * 7.3) }, yaw: { 4 * sin($0 * 1.7) + 1.5 * sin($0 * 5.9) }, roll: { 2 * sin($0 * 2.3) }))
    none("Kopf zur Schulter dehnen", 8, P(roll: { P.dip($0, 1.5, 35, 1.6, stay: 1.5) }))
    none("Curls mit mitwippendem Kopf", 40, P(body: { 4 * sin(2 * .pi * 0.3 * $0) }, pitch: { 6 * sin(2 * .pi * 0.3 * $0 + 0.6) }, jolt: { 0.03 + 0.03 * abs(sin($0 * 1.9)) }))
    none("Klimmzüge", 40, P(body: { 6 * sin(2 * .pi * 0.4 * $0) }, pitch: { -11 + 11 * cos(2 * .pi * 0.4 * $0) }, jolt: { 0.12 + 0.2 * abs(sin(2 * .pi * 0.4 * $0)) }))
    none("Liegestütze", 40, P(body: { 80 + 4 * sin(2 * .pi * 0.5 * $0) }, pitch: { 5 * sin(2 * .pi * 0.5 * $0 + 1) }, jolt: { 0.08 + 0.12 * abs(sin(2 * .pi * 0.5 * $0)) }))
    calm("Zur Musik wippen", 40, P(pitch: { P.ramp($0, 2, 4, 0, 1) * 7 * sin(2 * .pi * 1.8 * $0) }))
    calm("Kräftig zur Musik wippen", 40, P(pitch: { t in t < 2 ? 0 : 13 * (1 - cos(2 * .pi * 1.6 * (t - 2))) / 2 }))
    calm("Schnelle Liegestütze", 30, P(body: { 82 + 5 * sin(2 * .pi * 0.95 * $0) }, pitch: { 6 * sin(2 * .pi * 0.95 * $0) }, jolt: { 0.1 + 0.2 * abs(sin(2 * .pi * 0.95 * $0)) }))
    calm("Vom Boden aufstehen", 8, P(body: { P.ramp($0, 2, 4.2, 85, 0) }, pitch: { P.dip($0, 1.8, -25, 1.6) + P.dip($0, 3.6, 18, 0.9) }, yaw: { P.dip($0, 2.4, 25, 1.4) }, jolt: { $0 > 2 && $0 < 4.4 ? 0.22 : 0.02 }))
    calm("Haare trocken rubbeln", 12, P(pitch: { t in t > 2 && t < 9 ? 12 * sin(t * 19) + 6 * sin(t * 13) : 0 }, yaw: { t in t > 2 && t < 9 ? 10 * sin(t * 17 + 1) : 0 }, roll: { t in t > 2 && t < 9 ? 9 * sin(t * 21 + 2) : 0 }, jolt: { $0 > 2 && $0 < 9 ? 0.45 : 0.02 }))
    calm("Niesen", 6, P(pitch: { P.dip($0, 2, 24, 0.4, lean: 0.3) }, jolt: { $0 > 2 && $0 < 2.4 ? 0.9 : 0.02 }))

    // Die AirPods sitzen bei jedem anders im Ohr
    var skew: [String] = [], tries = 0
    for seat in [(20.0, 0.0, 0.0), (-20, 0, 0), (0, 20, 0), (0, -20, 0), (0, 0, 20), (0, 0, -20), (15, -12, 12), (-18, 14, -10)] {
        for body in [0.0, 85, -88] { for own in [true, false] { for deg in [12.0, 22] {
            tries += 1
            let a = P(body: { _ in body }, pitch: { P.dip($0, 1.5, deg, 0.6) }, seat: seat, seed: UInt64(tries)), b = P(body: { _ in body }, yaw: { P.wag($0, 1.5, deg + 4, 0.6) }, seat: seat, seed: UInt64(tries))
            let m = a.read(4, own ? a.fit : nil), s = b.read(5, own ? b.fit : nil)
            if m.nods != 1 || m.shakes > 0 { skew.append("Nicken \(deg)° bei \(seat), \(body)°, \(own ? "eingemessen" : "nicht eingemessen"): \(m.words)") }
            if s.shakes < 1 || s.nods > 0 { skew.append("Schütteln \(deg + 4)° bei \(seat), \(body)°, \(own ? "eingemessen" : "nicht eingemessen"): \(s.words)") }
        } } }
    }
    check(skew.isEmpty, "Schief im Ohr: \(skew.count) von \(2 * tries), \(skew.prefix(6))")

    // Ohne Drehrate hilft die Schwerkraft, im Sitzen
    let dim = P(pitch: { P.dip($0, 1.5, 16, 0.6) }, blind: true).read(4), wag = P(yaw: { P.wag($0, 1.5, 20, 0.6) }, blind: true).read(5)
    check(dim.nods == 1 && dim.shakes == 0 && wag.shakes >= 1 && wag.nods == 0, "Nur mit Schwerkraft: \(dim.words) und \(wag.words)")

    // Aussetzer: davor und danach geht es weiter, mittendrin zählt es nicht halb
    check(P(pitch: { P.dip($0, 1.5, 18, 0.6) + P.dip($0, 5, 18, 0.6) }, gaps: [3...4.2]).read(7).nods == 2, "Nach einem Aussetzer geht es weiter")
    check(P(pitch: { P.dip($0, 1.5, 18, 0.6) }, gaps: [1.7...2.9]).read(5).nods == 0, "Halbes Nicken zählt nicht")
    check(P(pitch: { P.dip($0, 1.5, 18, 0.7) }, gaps: [1.7...1.8]).read(5).nods == 1, "Ein, zwei fehlende Werte stören nicht")
    var back = NodReader()
    let one = P(pitch: { P.dip($0, 1.5, 18, 0.6) }).samples(4)
    for x in one { _ = back.add(x) }
    check(one.map { var y = $0; y.t -= 900; return y }.flatMap { back.add($0) }.contains { if case .nod = $0 { return true }; return false }, "Springt die Uhr zurück, fängt es neu an")

    // Liegen, stehen, wieder aufstehen
    var up = NodReader()
    var seen: [String] = []
    for x in P(body: { P.ramp($0, 2, 3.5, 0, 84) + P.ramp($0, 20, 22, 0, -84) }, noise: 1).samples(30) {
        _ = up.add(x)
        let t = x.t - 1000, now = up.flat ? "liegt" : "steht"
        if seen.last != now { seen.append(now) }
        if t > 10, t < 19 { check(up.flat && up.lying(x.t) > 5, "Im Stütz seit \(up.lying(x.t))") }
        if t > 26 { check(!up.flat && up.upright(x.t) > 3 && up.still(x.t) > 1, "Wieder aufrecht seit \(up.upright(x.t)), ruhig seit \(up.still(x.t))") }
    }
    check(seen == ["steht", "liegt", "steht"], "Lage: \(seen)")

    // Zehn Minuten Training, ohne ein einziges gemeintes Nicken
    var wrong = 0, single = 0, minutes = 0.0
    for seed in 1...6 as ClosedRange<UInt64> {
        let m = P.gym(seed).read(600)
        minutes += 10
        wrong += m.doubles
        single += m.nods + m.shakes
    }
    check(Double(wrong) <= minutes / 20, "Falsches doppeltes Nicken: \(wrong) in \(Int(minutes)) Minuten, einzeln \(single)")
    print("    Nicken: in \(Int(minutes)) Minuten Training \(wrong) mal falsch doppelt, \(single) einzelne Bewegungen")
}
