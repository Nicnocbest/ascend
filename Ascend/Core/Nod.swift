import Foundation

/// Eine Messung der AirPods: Zeit in Sekunden, wohin die Schwerkraft zieht und wohin du schaust
struct HeadSample {
    var t: Double
    var gravity: Vec
    var yaw: Double
    /// Wie schnell sich der Kopf um die drei Achsen dreht, im Bogenmaß pro Sekunde
    var spin = Vec()
    /// Wie stark es gerade ruckelt, in g
    var jolt = 0.0
}

/// Liest aus der Bewegung der AirPods, ob du nickst oder den Kopf schüttelst.
/// Gerechnet wird mit der Drehrate, nicht mit der Schwerkraft. So klappt es auch im Liegen und im Stütz.
struct NodReader {
    enum Move: Equatable {
        /// Das wievielte Nicken am Stück, und wie lange der Anfang davon her ist
        case nod(Int, ago: Double)
        /// Nach dem Nicken ist wieder Ruhe. So oft war es insgesamt, und so lange ist der Anfang vom ersten her.
        case nodded(Int, ago: Double)
        case shake(ago: Double)
    }

    /// Kleiner ist kein Nicken, sondern Atmen und Reden. Größer ist Bücken.
    static let small = 8.0, big = 58.0
    /// So lange dauert ein Nicken, runter und wieder hoch
    static let quick = 0.2, slow = 1.3
    /// So lange muss es davor ruhig gewesen sein. Wer zur Musik wippt, hört dazwischen nicht auf.
    static let calm = 0.24
    /// So lange danach gehört das nächste Nicken noch dazu
    static let gap = 0.64
    /// So lange still, dann kommt kein Nicken mehr
    static let pause = 0.46
    /// Kopfschütteln: hin, her und zurück in dieser Zeit
    static let wag = 1.7

    /// Um welche Achsen sich der Kopf dreht: von Ohr zu Ohr, von oben nach unten und die Nase
    private var ear: Vec, spine: Vec, nose: Vec
    private var straight: Vec

    /// Aufgelaufene Winkel in Grad
    private struct Point {
        var t: Double, pitch: Double, yaw: Double, roll: Double, jolt: Double
        func axis(_ a: Axis) -> Double { a == .pitch ? pitch : a == .yaw ? yaw : roll }
    }

    private enum Axis { case pitch, yaw, roll }

    /// Die letzten zweieinhalb Sekunden
    private var line: [Point] = []
    private var turn = Trail(step: 4), wave = Trail(step: 5)
    /// Nicken am Stück: wie oft, in welche Richtung, wann zuletzt, seit wann
    private var burst: (n: Int, down: Bool, at: Double, from: Double)?
    /// So lange zählt nichts, bis wieder Ruhe war
    private var noisy = false
    private var quietSince: Double?
    /// Der Umkehrpunkt, der schon gezählt hat
    private var used = -Double.infinity
    /// Der letzte beim Kopfschütteln. Geht es gleich weiter, ist es noch dasselbe.
    private var wagged = -Double.infinity

    // Haltung
    /// Winkel zwischen Kopf und senkrecht, in Grad
    private(set) var tilt = 0.0
    /// Du liegst oder bist im Stütz
    private(set) var flat = false
    /// Seit wann du liegst oder stehst
    private(set) var flatSince: Double?, upSince: Double?
    /// Wie viel sich gerade tut, geglättet: Ruckeln in g und Drehen in Grad pro Sekunde
    private(set) var stir = (jolt: 0.0, rate: 0.0)
    private(set) var stillSince: Double?
    private var last: HeadSample?

    init(_ fit: PostureFit? = nil) {
        let f = fit ?? PostureFit()
        ear = f.axis.unit
        straight = f.zero.unit
        spine = f.zero.unit.times(-1)
        nose = f.axis.cross(f.zero).unit
    }

    /// Steht oder sitzt seit so vielen Sekunden
    func upright(_ t: Double) -> Double { upSince.map { t - $0 } ?? 0 }
    func lying(_ t: Double) -> Double { flatSince.map { t - $0 } ?? 0 }
    func still(_ t: Double) -> Double { stillSince.map { t - $0 } ?? 0 }
    /// So lange hält der Kopf ganz still
    func hush(_ t: Double) -> Double { quietSince.map { t - $0 } ?? 0 }

    // MARK: Messung für Messung

    mutating func add(_ s: HeadSample) -> [Move] {
        guard let l = last, s.t > l.t else {
            // Zurückgesprungen oder die allererste
            if last == nil || (last.map { s.t < $0.t - 1 } ?? false) { restart(s) }
            return []
        }
        let dt = s.t - l.t
        last = s
        // Nach einem Aussetzer weiß niemand, was dazwischen war
        guard dt < 0.35 else { restart(s); return [] }
        let d = 180 / Double.pi, r = rate(s, l, dt)
        let p = line.last ?? Point(t: l.t, pitch: 0, yaw: 0, roll: 0, jolt: 0)
        let now = Point(t: s.t, pitch: p.pitch + r.pitch * dt * d, yaw: p.yaw + r.yaw * dt * d, roll: p.roll + r.roll * dt * d, jolt: s.jolt)
        line.append(now)
        while let f = line.first, now.t - f.t > 2.6 { line.removeFirst() }
        pose(s, (r.pitch * r.pitch + r.yaw * r.yaw + r.roll * r.roll).squareRoot() * d, dt)
        turn.add(now.t, now.pitch)
        wave.add(now.t, now.yaw)
        return moves(now)
    }

    private mutating func restart(_ s: HeadSample) {
        last = s
        line = [Point(t: s.t, pitch: 0, yaw: 0, roll: 0, jolt: s.jolt)]
        turn = Trail(step: 4)
        wave = Trail(step: 5)
        burst = nil
        noisy = false
        quietSince = nil
        used = -.infinity
        wagged = -.infinity
        stillSince = nil
    }

    /// Bogenmaß pro Sekunde um die eigenen Achsen. Kommt keine Drehrate an, hilft die Schwerkraft weiter.
    private func rate(_ s: HeadSample, _ l: HeadSample, _ dt: Double) -> (pitch: Double, yaw: Double, roll: Double) {
        if s.spin != Vec() { return (-(s.spin * ear), s.spin * spine, s.spin * nose) }
        let a = l.gravity.unit, b = s.gravity.unit, w = a.cross(b).times(1 / dt), y = atan2(sin(s.yaw - l.yaw), cos(s.yaw - l.yaw)) / dt
        // Die Drehung um die Schwerkraft selbst sieht sie nicht, die kommt aus der Blickrichtung
        return (w * ear, -(w * spine) - y * (b * spine), -(w * nose) - y * (b * nose))
    }

    private mutating func pose(_ s: HeadSample, _ rate: Double, _ dt: Double) {
        tilt = acos(max(-1, min(1, s.gravity.unit * straight))) * 180 / .pi
        let was = flat
        flat = tilt > (flat ? 50 : 60)
        if flat != was || (flatSince == nil && upSince == nil) {
            flatSince = flat ? s.t : nil
            upSince = flat ? nil : s.t
        }
        let k = 1 - exp(-dt / 0.6)
        stir.jolt += (s.jolt - stir.jolt) * k
        stir.rate += (rate - stir.rate) * k
        if stir.jolt < 0.09, stir.rate < 28 { if stillSince == nil { stillSince = s.t } } else { stillSince = nil }
    }

    // MARK: Erkennen

    private mutating func moves(_ now: Point) -> [Move] {
        var out: [Move] = []
        // Bewegt sich gar nichts, ist der nächste Anfang wieder frei
        let hush = span(from: now.t - Self.calm, .pitch) < 3.2 && span(from: now.t - Self.calm, .yaw) < 6 && span(from: now.t - Self.calm, .roll) < 6
        if hush { if quietSince == nil { quietSince = now.t - Self.calm } } else { quietSince = nil }
        if noisy, let q = quietSince, now.t - q > 0.5 { noisy = false }

        if let s = shake(now) {
            burst = nil
            noisy = false
            out.append(.shake(ago: s))
        } else if let n = nod(now) {
            if let b = burst, n.from - b.at < Self.gap {
                // Der Weg dazwischen wieder hoch ist kein eigenes Nicken
                if b.down == n.down {
                    burst = (b.n + 1, b.down, now.t, b.from)
                    if !noisy { out.append(.nod(b.n + 1, ago: now.t - n.from)) }
                }
            } else {
                let fresh = rested(before: n.from, n.way, max(Self.calm, (now.t - n.from) * 0.5))
                if !fresh { noisy = true }
                burst = (1, n.down, now.t, n.from)
                if !noisy { out.append(.nod(1, ago: now.t - n.from)) }
            }
        }
        if let b = burst, now.t - b.at > Self.gap, let q = quietSince, now.t - q > Self.pause {
            burst = nil
            if noisy { noisy = false } else { out.append(.nodded(b.n, ago: now.t - b.from)) }
        } else if let b = burst, now.t - b.at > 1.6 {
            // Danach ging es gleich anders weiter, das war keine Antwort
            burst = nil
            noisy = true
        }
        return out
    }

    /// Wie weit sich der Kopf um diese Achse bewegt hat
    private func span(from a: Double, to b: Double = .infinity, _ x: Axis) -> Double {
        var lo = Double.infinity, hi = -Double.infinity
        for p in line.reversed() {
            if p.t > b { continue }
            if p.t < a { break }
            let v = p.axis(x)
            lo = min(lo, v)
            hi = max(hi, v)
        }
        return hi >= lo ? hi - lo : 0
    }

    /// War der Kopf direkt davor so lange ruhig? Ohne genug Vergangenheit zählt es nicht als Ruhe.
    private func rested(before t: Double, _ way: Double, _ long: Double) -> Bool {
        guard let f = line.first, f.t <= t - long else { return false }
        return span(from: t - long, to: t, .pitch) < max(4.5, way * 0.24) && span(from: t - long, to: t, .yaw) < 7 && span(from: t - long, to: t, .roll) < 7
    }

    private func jolted(from a: Double) -> Bool {
        var top = 0.0, sum = 0.0, n = 0.0
        for p in line.reversed() where p.t >= a { top = max(top, p.jolt); sum += p.jolt; n += 1 }
        return top > 1.1 || n > 0 && sum / n > 0.5
    }

    /// Runter und wieder zurück, oder umgekehrt. Fertig ist es, sobald gut die Hälfte vom Rückweg geschafft ist.
    private mutating func nod(_ now: Point) -> (from: Double, down: Bool, way: Double)? {
        guard let e = turn.edges.last, e.t > used, now.t - e.t < Self.slow else { return nil }
        let down = e.high, back = abs(now.pitch - e.v)
        // Von wo es losging: der Umkehrpunkt davor, oder der Anfang der Bewegung
        let from = turn.edges.dropLast().last.flatMap { now.t - $0.t < 2.4 ? $0.v : nil } ?? base(e, down)
        let way = abs(e.v - from)
        guard way >= Self.small, way <= Self.big, back >= max(5, way * 0.58) else { return nil }
        // Losgegangen ist es, als der Kopf zuletzt noch fast am Anfang war
        let start = line.last { $0.t < e.t && abs($0.pitch - from) <= way * 0.18 }?.t ?? line.first?.t ?? e.t
        let all = now.t - start
        guard all >= Self.quick else { return nil }
        used = e.t
        guard all <= Self.slow else { return nil }
        // Unten bleiben heißt lesen, nicht nicken
        let stay = line.reduce(into: 0) { n, p in if p.t >= start, abs(p.pitch - e.v) < way * 0.2 { n += 1 } }
        let each = line.count > 1 ? (now.t - (line.first?.t ?? now.t)) / Double(line.count - 1) : 0.04
        guard Double(stay) * each <= 0.44 else { return nil }
        guard span(from: start, .yaw) <= max(6, way * 0.62), span(from: start, .roll) <= max(6, way * 0.72), !jolted(from: start) else { return nil }
        return (start, down, way)
    }

    /// Wo der Kopf vor der Bewegung war, wenn es davor keinen Umkehrpunkt gab
    private func base(_ e: Trail.Edge, _ high: Bool) -> Double {
        var v = e.v
        for p in line where p.t < e.t && p.t > e.t - Self.slow { v = high ? min(v, p.pitch) : max(v, p.pitch) }
        return v
    }

    /// Hin, her und wieder zurück, ohne Halt an der Seite
    private mutating func shake(_ now: Point) -> Double? {
        let e = wave.edges
        guard e.count >= 2, let b = e.last, b.t > used, now.t - b.t < 0.7, abs(now.yaw - b.v) >= 5.5 else { return nil }
        let a = e[e.count - 2]
        guard b.t - a.t < 0.95 else { return nil }
        let from = e.count > 2 && now.t - e[e.count - 3].t < 2.2 ? e[e.count - 3].v : wide(a)
        let first = abs(a.v - from), second = abs(b.v - a.v)
        guard first >= 6.5, second >= 11, second <= 130 else { return nil }
        let start = line.last { $0.t < a.t && abs($0.yaw - from) <= first * 0.2 }?.t ?? line.first?.t ?? a.t
        guard now.t - start <= Self.wag, now.t - start >= 0.3 else { return nil }
        let range = max(first, second)
        guard span(from: start, .pitch) <= max(5, range * 0.5), span(from: start, .roll) <= max(6, range * 0.65), !jolted(from: start) else { return nil }
        // An der Seite stehen bleiben heißt schauen
        let each = line.count > 1 ? (now.t - (line.first?.t ?? now.t)) / Double(line.count - 1) : 0.04
        for (x, way) in [(a, first), (b, second)] {
            let stay = line.reduce(into: 0) { n, p in if p.t >= start, abs(p.yaw - x.v) < min(way, 40) * 0.15 { n += 1 } }
            if Double(stay) * each > 0.42 { return nil }
        }
        used = b.t
        defer { wagged = b.t }
        return b.t - wagged < 0.95 ? nil : now.t - start
    }

    private func wide(_ e: Trail.Edge) -> Double {
        var v = e.v
        for p in line where p.t < e.t && p.t > e.t - Self.wag { v = e.high ? min(v, p.yaw) : max(v, p.yaw) }
        return v
    }

    /// Findet Umkehrpunkte: Erst wenn es ein Stück zurückgeht, war der letzte äußerste Punkt wirklich einer
    private struct Trail {
        struct Edge { var t: Double, v: Double, high: Bool }

        let step: Double
        private(set) var edges: [Edge] = []
        private var low: (t: Double, v: Double)?, top: (t: Double, v: Double)?
        /// true: Gerade geht es hoch
        private var rising: Bool?

        init(step: Double) { self.step = step }

        mutating func add(_ t: Double, _ v: Double) {
            guard let l = low, let h = top else { low = (t, v); top = (t, v); return }
            if v <= l.v { low = (t, v) }
            if v >= h.v { top = (t, v) }
            switch rising {
            case nil:
                if v - l.v >= step { rising = true; top = (t, v) } else if h.v - v >= step { rising = false; low = (t, v) }
                // Langsam mitwandern, sonst zählt irgendwann das Atmen als Weg
                if rising == nil, t - min(l.t, h.t) > 1.2 { low = (t, v); top = (t, v) }
            case true?:
                if h.v - v >= step, let e = top { edges.append(Edge(t: e.t, v: e.v, high: true)); rising = false; low = (t, v) }
            case false?:
                if v - l.v >= step, let e = low { edges.append(Edge(t: e.t, v: e.v, high: false)); rising = true; top = (t, v) }
            }
            while let f = edges.first, t - f.t > 2.6 || edges.count > 8 { _ = f; edges.removeFirst() }
        }
    }
}
