import Foundation

/// Wie die Tiefenkamera sieht: Brennweite und Mitte in Punkten der Tiefenkarte. Sie schaut nach −z, y zeigt nach oben.
struct HeadLens: Equatable {
    var fx: Float, fy: Float, cx: Float, cy: Float
    var width: Int, height: Int

    /// 0: wie sie ist, 1: quer gespiegelt, 2: hoch gespiegelt, 3: beides
    func flipped(_ way: Int) -> HeadLens {
        var l = self
        if way & 1 == 1 { l.fx = -fx; l.cx = Float(width - 1) - cx }
        if way & 2 == 2 { l.fy = -fy; l.cy = Float(height - 1) - cy }
        return l
    }

    /// Richtung, in die ein Bildpunkt schaut, bei einer Tiefe von 1
    func ray(_ u: Float, _ v: Float) -> P3 { P3((u - cx) / fx, (cy - v) / fy, -1) }
    func at(_ u: Float, _ v: Float, _ z: Float) -> P3 { ray(u, v) * z }

    func spot(_ p: P3) -> (u: Float, v: Float)? {
        guard p.z < -20 else { return nil }
        return (cx - fx * p.x / p.z, cy + fy * p.y / p.z)
    }
}

/// Ein Bild der Tiefenkamera und wo ARKit den Kopf darin sieht
struct HeadShot {
    /// Entfernung in Metern, Zeile für Zeile. Was fehlt, ist 0 oder keine Zahl.
    var depth: [Float]
    var lens: HeadLens
    /// Vom Kopf zur Kamera, in mm
    var pose: HeadPose
    /// Punkte des Gesichtsnetzes am Kopf, in mm
    var mesh: [P3]
    /// Sekunden seit dem Anfang
    var time: Float
}

/// Setzt aus vielen Tiefenbildern einen Kopf zusammen
final class HeadBuilder {
    enum Result: Equatable {
        case added
        /// Zu wenig vom Gesicht zu sehen
        case lost
        /// Das Bild lag anders herum als gedacht. Alles bisher war falsch, es geht von vorn los.
        case again
    }

    private(set) var r = [Float](repeating: 0, count: HeadMap.count)
    private(set) var w = [Float](repeating: 0, count: HeadMap.count)
    /// Wann eine Stelle dazukam, in Sekunden. Frisch gescannt leuchtet sie kurz.
    private(set) var born = [Float](repeating: 0, count: HeadMap.count)
    private var other = [Float](repeating: 0, count: HeadMap.count)
    private var doubt = [Float](repeating: 0, count: HeadMap.count)
    private(set) var shots = 0
    /// So liegt das Tiefenbild gegenüber dem Netz, siehe `HeadLens.flipped`
    private(set) var way = 0
    private var sure = false
    private var votes = [Float](repeating: 0, count: 4), ballots = 0
    /// Mittlerer Abstand des letzten Bilds vom Kopf bisher, in mm
    private(set) var error: Float = 0
    /// Entfernung des Gesichts in mm
    private(set) var distance: Float = 0

    /// Ab diesem Gewicht gilt eine Stelle als gesehen
    static let enough: Float = 0.45

    /// way: So lag das Bild beim letzten Scan, dann stimmt es meistens von Anfang an
    init(way: Int = 0) { self.way = (0..<4).contains(way) ? way : 0 }

    private func reset() {
        for k in 0..<HeadMap.count { r[k] = 0; w[k] = 0; born[k] = 0; other[k] = 0; doubt[k] = 0 }
        shots = 0
    }

    // MARK: Ein Bild

    /// Verhältnis aus gemessener Tiefe und der Entfernung, die ARKit annimmt, und wie sehr sich die Punkte darin einig sind.
    /// ARKits Gesicht liegt oft ein paar Zentimeter daneben, aber immer entlang der Blickrichtung.
    static func gauge(_ s: HeadShot, _ lens: HeadLens) -> (ratio: Float, spread: Float, count: Int)? {
        var list: [Float] = []
        list.reserveCapacity(s.mesh.count)
        for p in s.mesh {
            let c = s.pose.out(p)
            // Nur, was zur Kamera zeigt
            let out = s.pose.turned((p - P3(0, p.y * 0.6, HeadMap.axis)).unit)
            guard out.dot((P3(0, 0, 0) - c).unit) > 0.45, let q = lens.spot(c) else { continue }
            let u = Int(q.u.rounded()), v = Int(q.v.rounded())
            guard u >= 0, v >= 0, u < lens.width, v < lens.height else { continue }
            let d = s.depth[v * lens.width + u] * 1000
            if d > 120, d < 1200 { list.append(d / -c.z) }
        }
        guard list.count > 80 else { return nil }
        list.sort()
        let m = list[list.count / 2], off = list.map { abs($0 - m) }.sorted()
        return (m, off[off.count * 7 / 10], list.count)
    }

    func add(_ s: HeadShot) -> Result {
        if !sure, vote(s) { return .again }
        guard let g = Self.gauge(s, s.lens.flipped(way)), g.ratio > 0.6, g.ratio < 1.6 else { return .lost }
        var pose = s.pose
        pose.t = pose.t * g.ratio
        distance = pose.t.size
        var list = cut(s, pose)
        guard list.count > 1500 else { return .lost }
        if shots >= 2 {
            let move = settle(list)
            for i in list.indices { list[i].p = move.out(list[i].p) }
        }
        shots += 1
        for x in list { put(x.p, x.w, s.time) }
        return .added
    }

    /// Liegt das Tiefenbild gespiegelt? Dann passt das Netz schlecht darauf: Es zeigt neben das Gesicht, oder die Nase ist auf der falschen Seite.
    /// true: Es lag anders als gedacht, und alles bisher war falsch.
    private func vote(_ s: HeadShot) -> Bool {
        let all = (0..<4).map { n in Self.gauge(s, s.lens.flipped(n)).map { min(0.2, $0.spread + max(0, abs($0.ratio - 1) - 0.2)) } ?? 0.2 }
        // Genau von vorn und mitten im Bild sieht alles gleich aus, dann sagt es nichts
        guard let low = all.min(), let high = all.max(), low < 0.1, high > low * 1.25 + 0.004 else { return false }
        for n in 0..<4 { votes[n] += all[n] }
        ballots += 1
        let best = votes.indices.min { votes[$0] < votes[$1] } ?? 0, next = votes.enumerated().filter { $0.offset != best }.map(\.element).min() ?? 0
        if ballots >= 5, votes[best] * 1.35 < next { sure = true } else if ballots >= 60 { sure = true }
        // Eindeutig ist manchmal nur, dass es so nicht stimmt
        guard ballots >= 5, best != way, votes[best] * 1.35 < votes[way] else { return false }
        way = best
        reset()
        return true
    }

    private struct Bit { var p: P3, w: Float }

    /// Holt alles, was zum Kopf gehört, aus dem Tiefenbild. Punkte an Kanten fliegen raus, sie hängen zwischen Kopf und Wand.
    private func cut(_ s: HeadShot, _ pose: HeadPose) -> [Bit] {
        let lens = s.lens.flipped(way), W = lens.width, H = lens.height, mid = pose.out(P3(0, 5, HeadMap.axis))
        guard let q = lens.spot(mid) else { return [] }
        let far = -mid.z, rx = abs(lens.fx) * 185 / far, ry = abs(lens.fy) * 185 / far
        let u0 = max(2, Int(q.u - rx)), u1 = min(W - 3, Int(q.u + rx)), v0 = max(2, Int(q.v - ry)), v1 = min(H - 3, Int(q.v + ry))
        guard u0 < u1, v0 < v1 else { return [] }
        // Nah dran gibt es mehr Punkte als Stellen auf der Karte
        let hop = (u1 - u0) * (v1 - v0) > 190_000 ? 2 : 1
        var out: [Bit] = []
        out.reserveCapacity(60_000)
        s.depth.withUnsafeBufferPointer { d in
            for v in stride(from: v0, through: v1, by: hop) {
                for u in stride(from: u0, through: u1, by: hop) {
                    let k = v * W + u, z = d[k] * 1000
                    guard z > 130, z < 1000 else { continue }
                    let l = d[k - 2] * 1000, r = d[k + 2] * 1000, a = d[k - 2 * W] * 1000, b = d[k + 2 * W] * 1000
                    // Zwei Punkte weiter darf es höchstens so viel tiefer sein, wie es eine steile Fläche erklärt
                    let lim = 4.2 * z / 350 * 2
                    guard abs(l - z) < lim, abs(r - z) < lim, abs(a - z) < lim, abs(b - z) < lim else { continue }
                    let kink = lim * 0.7, h1 = l + r - 2 * z, h2 = a + b - 2 * z
                    guard abs(h1) < kink, abs(h2) < kink else { continue }
                    let fu = Float(u), fv = Float(v), ray = lens.ray(fu, fv), c = ray * z
                    let across: P3 = lens.at(fu + 2, fv, r) - lens.at(fu - 2, fv, l)
                    let down: P3 = lens.at(fu, fv + 2, b) - lens.at(fu, fv - 2, a)
                    let n: P3 = across.cross(down).unit, face: Float = abs(n.dot(ray.unit))
                    guard face > 0.24 else { continue }
                    let p = pose.back(c), h = p.z - HeadMap.axis
                    let flat: Float = p.x * p.x + h * h
                    // Schultern und Wand gehören nicht dazu
                    let wide: Float = p.y < -92 ? 13_924 : 25_600
                    guard p.y < HeadMap.top - 2, p.y > -142, flat < wide, flat > 100 else { continue }
                    // Was nah ist, misst sie genauer
                    let good: Float = min(1.4, 122_500 / (z * z))
                    out.append(Bit(p: p, w: face * face * good))
                }
            }
        }
        return out
    }

    /// Schiebt das neue Bild auf das, was schon da ist
    private func settle(_ list: [Bit]) -> HeadPose {
        var pose = HeadPose()
        let hop = max(1, list.count / 3000)
        for n in 0..<8 {
            var s = HeadMap.Solver(turn: 2.5, shift: 25)
            let gate: Float = n < 2 ? 22 : n < 4 ? 9 : 4
            for i in stride(from: n % hop, to: list.count, by: hop) {
                let p = pose.out(list[i].p), at = HeadMap.place(p), y = Int(at.row.rounded()), x = Int(at.col.rounded()) % HeadMap.cols
                guard y >= 2, y < HeadMap.rows - 2 else { continue }
                let k = y * HeadMap.cols + x
                guard w[k] > 0.8, let m = normal(y, x) else { continue }
                // Zwischen den Reihen liegt der Punkt etwas daneben, das gleicht die Neigung der Fläche aus
                let e = (p - HeadMap.point(Float(y), Float(x), r[k])).dot(m)
                if abs(e) < gate { s.add(p, m, e, list[i].w / (1 + e * e / 3)) }
            }
            guard let d = s.solve() else { break }
            pose = d.after(pose)
            error = Float(s.error)
            if d.t.size < 0.01, abs(d.x.y) + abs(d.x.z) + abs(d.y.z) < 0.0002 { break }
        }
        // Mehr als das ist kein Zittern, sondern ein falsches Bild
        return pose.t.size < 60 ? pose : HeadPose()
    }

    private func normal(_ i: Int, _ j: Int) -> P3? {
        let c = HeadMap.cols, k = i * c, a = k + (j + c - 2) % c, b = k + (j + 2) % c, u = (i - 2) * c + j, d = (i + 2) * c + j
        guard w[a] > 0, w[b] > 0, w[u] > 0, w[d] > 0 else { return nil }
        let ra = (r[b] - r[a]) / (4 * HeadMap.turn), ry = (r[u] - r[d]) / (4 * HeadMap.step), o = HeadMap.out(j), q = ra / max(1, r[k + j])
        return P3(o.x - q * o.z, -ry, o.z + q * o.x).unit
    }

    /// Je Stelle gilt, was die meisten Bilder sagen. Einzelne Ausreißer ändern nichts, und liegt der erste daneben, setzt sich die Mehrheit durch.
    private func put(_ p: P3, _ q: Float, _ t: Float) {
        let at = HeadMap.place(p), y = Int(at.row.rounded()), x = Int(at.col.rounded()) % HeadMap.cols
        guard y >= 0, y < HeadMap.rows else { return }
        let k = y * HeadMap.cols + x, v = at.r
        if w[k] == 0 {
            (r[k], w[k]) = (v, q)
        } else if abs(v - r[k]) < 4 {
            r[k] += (v - r[k]) * q / (w[k] + q)
            w[k] = min(50, w[k] + q)
        } else if doubt[k] > 0, abs(v - other[k]) < 4 {
            other[k] += (v - other[k]) * q / (doubt[k] + q)
            doubt[k] += q
            if doubt[k] > w[k] * 1.2 { (r[k], w[k], other[k], doubt[k]) = (other[k], doubt[k], r[k], w[k]) }
        } else {
            doubt[k] -= q
            if doubt[k] <= 0 { (other[k], doubt[k]) = (v, q) }
        }
        if born[k] == 0, w[k] >= Self.enough { born[k] = max(0.001, t) }
    }

    // MARK: Stand

    enum Part { case face, left, right, top, under }

    /// Wie viel von einem Teil schon da ist, 0 bis 1. left ist die Seite mit plus x.
    func share(_ part: Part) -> Float {
        let high: ClosedRange<Float>, side: ClosedRange<Float>
        switch part {
        case .face: (high, side) = (-70...75, -50...50)
        case .left: (high, side) = (-60...60, 58...96)
        case .right: (high, side) = (-60...60, -96...(-58))
        case .top: (high, side) = (80...112, -45...45)
        case .under: (high, side) = (-112...(-84), -35...35)
        }
        var n = 0, all = 0
        for i in stride(from: Int(HeadMap.row(high.upperBound)), through: Int(HeadMap.row(high.lowerBound)), by: 3) {
            for a in stride(from: side.lowerBound, through: side.upperBound, by: 2.25) {
                let j = (Int((a / 360 * Float(HeadMap.cols)).rounded()) + HeadMap.cols) % HeadMap.cols
                all += 1
                if w[i * HeadMap.cols + j] >= Self.enough { n += 1 }
            }
        }
        return all > 0 ? Float(n) / Float(all) : 0
    }

    /// Nur das Gemessene, aufgeräumt: einzelne Krümel weg, kleine Löcher zu, geglättet
    func measured() -> HeadMap {
        let c = HeadMap.cols
        var m = HeadMap()
        for k in 0..<HeadMap.count where w[k] >= 0.8 { m.r[k] = r[k]; m.seen[k] = min(1, 0.4 + w[k] / 12) }
        // Was mit seinen Nachbarn nichts zu tun hat, ist ein Krümel
        let old = m
        for i in 0..<HeadMap.rows {
            for j in 0..<c where old.r[i * c + j] > 0 {
                let k = i * c + j
                var near: [Float] = []
                for a in -2...2 where i + a >= 0 && i + a < HeadMap.rows {
                    for b in -2...2 where a != 0 || b != 0 { let v = old.r[(i + a) * c + (j + b + c) % c]; if v > 0 { near.append(v) } }
                }
                guard near.count >= 6 else { m.r[k] = 0; m.seen[k] = 0; continue }
                near.sort()
                let mid = near[near.count / 2]
                if abs(old.r[k] - mid) > 7 { m.r[k] = mid }
            }
        }
        // Löcher, die fast ganz umringt sind
        for _ in 0..<5 {
            let old = m
            for i in 1..<(HeadMap.rows - 1) {
                for j in 0..<c where old.r[i * c + j] == 0 {
                    var s: Float = 0, n: Float = 0, q: Float = 0
                    for a in -1...1 { for b in -1...1 { let o = (i + a) * c + (j + b + c) % c; if old.r[o] > 0 { s += old.r[o]; n += 1; q += old.seen[o] } } }
                    if n >= 5 { m.r[i * c + j] = s / n; m.seen[i * c + j] = q / n * 0.8 }
                }
            }
        }
        return m.smoothed(2)
    }

    /// Der ganze Kopf: Gemessenes und ringsum ergänzt.
    /// before: ein früherer Scan, auf den er gelegt wird, damit sich beide vergleichen lassen.
    /// mirrored: Die Kamera hat links und rechts vertauscht. Gibt es einen früheren Scan, zählt, was zu dem besser passt, denn kein Gesicht ist auf beiden Seiten gleich.
    func finish(_ neutral: HeadMap, onto before: HeadMap? = nil, mirrored: Bool = false) -> HeadMap {
        let raw = measured()
        func lay(_ m: HeadMap) -> HeadMap { m.moved(m.fit(to: before ?? neutral.rated, HeadMap.bone)) }
        let m = lay(mirrored ? raw.mirrored : raw)
        guard let before, raw.seen.contains(where: { $0 > 0 }) else { return m.filled(neutral) }
        let other = lay(mirrored ? raw : raw.mirrored)
        return (other.apart(from: before) < m.apart(from: before) * 0.75 ? other : m).filled(neutral)
    }
}

extension HeadMap {
    /// Mittlerer Abstand zweier Scans im Gesicht, in mm
    func apart(from o: HeadMap) -> Float {
        var s: Float = 0, n: Float = 0
        for i in stride(from: Int(Self.row(62)), to: Int(Self.row(-66)), by: 2) {
            for a in stride(from: -100, through: 100, by: 2) {
                let k = i * Self.cols + (a + Self.cols) % Self.cols
                if r[k] > 0, o.r[k] > 0, seen[k] > 0.3, o.seen[k] > 0.3 { s += min(6, abs(r[k] - o.r[k])); n += 1 }
            }
        }
        return n > 400 ? s / n : 9
    }

    /// Derselbe Kopf, als wäre alles daran gemessen. Damit lässt sich etwas an ihm ausrichten.
    var rated: HeadMap {
        var m = self
        for k in 0..<Self.count where r[k] > 0 { m.seen[k] = 1 }
        return m
    }
}
