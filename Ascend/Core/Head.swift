import Foundation

/// Ein Scan vom Kopf. Die Form selbst liegt als eigene Datei daneben.
struct HeadScan: Codable, Identifiable, Equatable {
    var id = UUID()
    var day: Day
    var file: String
    /// Auch von hinten gescannt. nil heißt nein: Die ersten Scans gingen nur von vorn.
    var back: Bool? = nil
}

/// Punkt oder Richtung in mm. x zu einer Seite, y nach oben, z aus dem Gesicht heraus. Der Nullpunkt liegt wie bei ARKit hinter der Nasenwurzel.
typealias P3 = SIMD3<Float>

extension SIMD3 where Scalar == Float {
    func dot(_ b: P3) -> Float { x * b.x + y * b.y + z * b.z }
    func cross(_ b: P3) -> P3 { P3(y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x) }
    var size: Float { dot(self).squareRoot() }
    var unit: P3 { let l = size; return l > 1e-9 ? self / l : P3(0, 0, 1) }
}

/// Lage des Kopfs vor der Kamera: drehen, dann schieben
struct HeadPose: Equatable {
    var x = P3(1, 0, 0), y = P3(0, 1, 0), z = P3(0, 0, 1), t = P3(0, 0, 0)

    init() {}
    init(x: P3, y: P3, z: P3, t: P3) { (self.x, self.y, self.z, self.t) = (x, y, z, t) }

    /// Drehung um y (zur Seite), x (hoch und runter) und z (Neigung), in Grad
    init(yaw: Float, pitch: Float = 0, roll: Float = 0, t: P3 = P3(0, 0, 0)) {
        let k = Float.pi / 180, (a, b, c) = (yaw * k, pitch * k, roll * k)
        func go(_ p: P3) -> P3 {
            var q = P3(p.x * cos(c) - p.y * sin(c), p.x * sin(c) + p.y * cos(c), p.z)
            q = P3(q.x, q.y * cos(b) - q.z * sin(b), q.y * sin(b) + q.z * cos(b))
            return P3(q.x * cos(a) + q.z * sin(a), q.y, q.z * cos(a) - q.x * sin(a))
        }
        self.init(x: go(P3(1, 0, 0)), y: go(P3(0, 1, 0)), z: go(P3(0, 0, 1)), t: t)
    }

    /// Kleine Drehung (Bogenmaß) und Verschiebung
    init(turn w: P3, t: P3) {
        let a = w.size
        guard a > 1e-7 else { self.init(); self.t = t; return }
        let u = w / a, s = sin(a), c = cos(a)
        func go(_ p: P3) -> P3 { p * c + u.cross(p) * s + u * (u.dot(p) * (1 - c)) }
        self.init(x: go(P3(1, 0, 0)), y: go(P3(0, 1, 0)), z: go(P3(0, 0, 1)), t: t)
    }

    /// Vom Kopf zur Kamera
    func out(_ p: P3) -> P3 { x * p.x + y * p.y + z * p.z + t }
    /// Von der Kamera zum Kopf
    func back(_ p: P3) -> P3 { let d = p - t; return P3(d.dot(x), d.dot(y), d.dot(z)) }
    func turned(_ p: P3) -> P3 { x * p.x + y * p.y + z * p.z }

    /// Erst b, dann diese hier
    func after(_ b: HeadPose) -> HeadPose { HeadPose(x: turned(b.x), y: turned(b.y), z: turned(b.z), t: out(b.t)) }

    /// Eine kleine Drehung als Achse mal Winkel im Bogenmaß
    var small: P3 { P3(y.z - z.y, z.x - x.z, x.y - y.x) * 0.5 }

    var inverse: HeadPose {
        let i = HeadPose(x: P3(x.x, y.x, z.x), y: P3(x.y, y.y, z.y), z: P3(x.z, y.z, z.z), t: P3(0, 0, 0))
        return HeadPose(x: i.x, y: i.y, z: i.z, t: P3(0, 0, 0) - i.turned(t))
    }
}

/// Der Kopf, rundherum aufgeschnitten wie das Etikett einer Dose: für jede Höhe und jeden Winkel der Abstand von einer senkrechten Achse in seiner Mitte.
/// So ergeben sich die Punktreihen von allein, und zwei Scans lassen sich Stelle für Stelle vergleichen.
struct HeadMap: Equatable {
    static let rows = 232, cols = 480
    /// Bis Version 1.9 gab es oben so viele Reihen weniger. Mit Locken war der Kopf dann flach abgeschnitten.
    private static let added = 24
    static let count = rows * cols
    /// mm von Reihe zu Reihe
    static let step: Float = 1.5
    /// Höhe der obersten Reihe und Lage der Achse
    static let top: Float = 201, axis: Float = -55
    static let turn = 2 * Float.pi / Float(cols)

    private static let sines = (0..<cols).map { sin(Float($0) * turn) }
    private static let cosines = (0..<cols).map { cos(Float($0) * turn) }

    /// Abstand von der Achse in mm. 0 heißt: hier ist nichts
    var r = [Float](repeating: 0, count: count)
    /// Wie gut die Stelle gemessen ist, 0 bis 1. 0 heißt: vom neutralen Kopf ergänzt
    var seen = [Float](repeating: 0, count: count)

    static func height(_ row: Float) -> Float { top - row * step }
    static func row(_ y: Float) -> Float { (top - y) / step }

    /// Richtung von der Achse weg. Spalte 0 zeigt nach vorn.
    static func out(_ col: Int) -> P3 { P3(sines[col], 0, cosines[col]) }
    /// Winkel einer Spalte, 0 ist vorn, ±180 hinten
    static func degrees(_ col: Int) -> Float { Float(col <= cols / 2 ? col : col - cols) * 360 / Float(cols) }

    static func point(_ row: Float, _ col: Float, _ r: Float) -> P3 {
        let a = col * turn
        return P3(r * sin(a), height(row), axis + r * cos(a))
    }

    /// Wo ein Punkt auf der Karte liegt
    static func place(_ p: P3) -> (row: Float, col: Float, r: Float) {
        let z = p.z - axis
        var c = atan2(p.x, z) / turn
        if c < 0 { c += Float(cols) }
        return (row(p.y), c, (p.x * p.x + z * z).squareRoot())
    }

    /// Weich zwischen vier Stellen. nil, wenn eine davon fehlt
    func radius(_ row: Float, _ col: Float) -> Float? {
        guard row >= 0, row <= Float(Self.rows - 1) else { return nil }
        let i = min(Self.rows - 2, Int(row)), v = row - Float(i), j0 = Int(col), u = col - Float(j0)
        let a = (j0 % Self.cols + Self.cols) % Self.cols, b = (a + 1) % Self.cols
        let k = i * Self.cols, r1 = r[k + a], r2 = r[k + b], r3 = r[k + Self.cols + a], r4 = r[k + Self.cols + b]
        guard r1 > 0, r2 > 0, r3 > 0, r4 > 0 else { return nil }
        return (r1 * (1 - u) + r2 * u) * (1 - v) + (r3 * (1 - u) + r4 * u) * v
    }

    /// Wohin die Fläche zeigt, aus den Nachbarn. nil, wo etwas fehlt
    func normal(_ i: Int, _ j: Int, reach: Int = 2) -> P3? {
        let c = Self.cols, k = i * c, here = r[k + j]
        guard here > 0, i >= reach, i < Self.rows - reach else { return nil }
        let a = r[k + (j + c - reach) % c], b = r[k + (j + reach) % c], u = r[(i - reach) * c + j], d = r[(i + reach) * c + j]
        guard a > 0, b > 0, u > 0, d > 0 else { return nil }
        // Entlang des Winkels und nach oben
        let ra = (b - a) / (2 * Float(reach) * Self.turn), ry = (u - d) / (2 * Float(reach) * Self.step)
        let s = Self.sines[j], w = Self.cosines[j], q = ra / here
        return P3(s - q * w, -ry, w + q * s).unit
    }

    /// Links und rechts vertauscht
    var mirrored: HeadMap {
        var m = self
        for i in 0..<Self.rows {
            for j in 0..<Self.cols {
                let a = i * Self.cols + j, b = i * Self.cols + (Self.cols - j) % Self.cols
                (m.r[a], m.seen[a]) = (r[b], seen[b])
            }
        }
        return m
    }

    // MARK: Datei

    private static let mark = Data("ASKO".utf8)
    private static let head = 10

    /// Kennung, Fassung, ob Messgüte dabei ist, Größe, dann alle Abstände in 1/64 mm
    func file(plain: Bool = false) -> Data {
        var d = Self.mark
        d.reserveCapacity(Self.head + Self.count * 3)
        d.append(contentsOf: [1, plain ? 0 : 1])
        func add(_ v: UInt16) { d.append(UInt8(v & 255)); d.append(UInt8(v >> 8)) }
        add(UInt16(Self.rows)); add(UInt16(Self.cols))
        for v in r { add(UInt16(max(0, min(65535, (v * 64).rounded())))) }
        if !plain { d.append(contentsOf: seen.map { UInt8(max(0, min(255, ($0 * 255).rounded()))) }) }
        return d
    }

    /// nil, wenn es kein Scan ist oder etwas fehlt
    init?(_ d: Data) {
        let b = [UInt8](d)
        func two(_ i: Int) -> Int { Int(b[i]) | Int(b[i + 1]) << 8 }
        guard b.count >= Self.head, Data(b[0..<4]) == Self.mark, b[4] == 1, two(8) == Self.cols else { return nil }
        // Ältere Scans fangen weiter unten an
        let miss = Self.rows - two(6), rated = b[5] == 1
        guard miss == 0 || miss == Self.added else { return nil }
        let skip = miss * Self.cols, n = Self.count - skip
        guard b.count == Self.head + n * (rated ? 3 : 2) else { return nil }
        for i in 0..<n { r[skip + i] = Float(two(Self.head + 2 * i)) / 64 }
        if rated { for i in 0..<n { seen[skip + i] = Float(b[Self.head + 2 * n + i]) / 255 } }
    }

    init() {}
}

// MARK: Verschieben und einpassen

extension HeadMap {
    /// Dieselbe Form, anders hingelegt. Je Stelle wird der Abstand gesucht, bei dem der zurückgelegte Punkt genau auf der alten Fläche liegt.
    func moved(_ by: HeadPose, scale: Float = 1) -> HeadMap {
        var out = HeadMap()
        let back = by.inverse, k = 1 / scale
        for i in 0..<Self.rows {
            for j in 0..<Self.cols {
                let o = i * Self.cols + j
                var g = r[o] > 0 ? r[o] : 70, ok = false, at = (row: Float(0), col: Float(0), r: Float(0))
                for _ in 0..<6 {
                    at = Self.place(back.out(Self.point(Float(i), Float(j), g)) * k)
                    guard let w = radius(at.row, at.col), at.r > 1 else { ok = false; break }
                    g = max(2, g * w / at.r)
                    ok = true
                }
                guard ok else { continue }
                out.r[o] = g
                out.seen[o] = seen[min(Self.rows - 1, Int(at.row.rounded())) * Self.cols + Int(at.col.rounded()) % Self.cols]
            }
        }
        return out
    }

    /// Schiebt und dreht so, dass die Flächen aufeinander liegen, nur mit den Stellen aus `fixed`. Antwort: wie weit diese Form dafür bewegt werden muss.
    func fit(to o: HeadMap, rounds: Int = 12, _ fixed: (_ y: Float, _ side: Float) -> Bool) -> HeadPose {
        var pose = HeadPose()
        var list: [P3] = []
        for i in stride(from: 0, to: Self.rows, by: 2) {
            for j in stride(from: 0, to: Self.cols, by: 2) where seen[i * Self.cols + j] > 0.3 && r[i * Self.cols + j] > 0 {
                if fixed(Self.height(Float(i)), Self.degrees(j)) { list.append(Self.point(Float(i), Float(j), r[i * Self.cols + j])) }
            }
        }
        guard list.count > 200 else { return pose }
        for n in 0..<rounds {
            var s = Solver(turn: 6, shift: 40)
            let gate: Float = n < 3 ? 15 : n < 6 ? 7 : 3.5
            for p in list {
                let q = pose.out(p), at = Self.place(q)
                guard let w = o.radius(at.row, at.col), let m = o.normal(min(Self.rows - 1, Int(at.row.rounded())), Int(at.col.rounded()) % Self.cols) else { continue }
                let i = min(Self.rows - 1, Int(at.row.rounded())) * Self.cols + Int(at.col.rounded()) % Self.cols
                guard o.seen[i] > 0.3 else { continue }
                let a = at.col * Self.turn, e = (at.r - w) * (m.x * sin(a) + m.z * cos(a))
                if abs(e) < gate { s.add(q, m, e, 1 / (1 + e * e / 4)) }
            }
            guard let d = s.solve() else { break }
            pose = d.after(pose)
            if d.t.size < 0.005, abs(d.x.y) + abs(d.x.z) + abs(d.y.z) < 0.0001 { break }
        }
        return pose
    }

    /// Sammelt Abstände von einer Fläche und löst danach auf, wie weit zu schieben und zu drehen ist
    struct Solver {
        private var m = [Double](repeating: 0, count: 36), v = [Double](repeating: 0, count: 6), n = 0.0
        /// So weit darf es üblicherweise gehen: Grad und mm. Hält die Lösung ruhig, wo die Fläche nichts hergibt.
        private let turn: Double, shift: Double

        init(turn: Double, shift: Double) { (self.turn, self.shift) = (turn * .pi / 180, shift) }

        /// p: Punkt, u: Richtung der Fläche dort, e: so weit steht er davor
        mutating func add(_ p: P3, _ u: P3, _ e: Float, _ w: Float) {
            let c = (p - P3(0, 0, HeadMap.axis)).cross(u)
            let j = [Double(c.x), Double(c.y), Double(c.z), Double(u.x), Double(u.y), Double(u.z)], k = Double(w), f = Double(e)
            for a in 0..<6 {
                for b in a..<6 { m[a * 6 + b] += k * j[a] * j[b] }
                v[a] -= k * j[a] * f
            }
            n += k
        }

        /// off: so weit ist schon gedreht. Dann bremst es nicht nur diesen Schritt, sondern alles zusammen.
        func solve(off: P3 = P3(0, 0, 0), gone: P3 = P3(0, 0, 0)) -> HeadPose? {
            guard n > 60 else { return nil }
            var a = m, x = v
            for (i, o) in [gone.x, gone.y, gone.z].enumerated() { x[i + 3] -= n / (shift * shift) * Double(o) }
            for (i, o) in [off.x, off.y, off.z].enumerated() { x[i] -= n / (turn * turn) * Double(o) }
            for i in 0..<6 {
                a[i * 7] += n / (i < 3 ? turn * turn : shift * shift)
                for j in 0..<i { a[i * 6 + j] = a[j * 6 + i] }
            }
            // Cholesky
            for i in 0..<6 {
                for j in 0...i {
                    var s = a[i * 6 + j]
                    for k in 0..<j { s -= a[i * 6 + k] * a[j * 6 + k] }
                    if i == j {
                        guard s > 1e-9 else { return nil }
                        a[i * 7] = s.squareRoot()
                    } else {
                        a[i * 6 + j] = s / a[j * 7]
                    }
                }
            }
            for i in 0..<6 { for k in 0..<i { x[i] -= a[i * 6 + k] * x[k] }; x[i] /= a[i * 7] }
            for i in (0..<6).reversed() { for k in (i + 1)..<6 where i < 5 { x[i] -= a[k * 6 + i] * x[k] }; x[i] /= a[i * 7] }
            // Gedreht wird um die Mitte der Achse
            let w = P3(Float(x[0]), Float(x[1]), Float(x[2])), mid = P3(0, 0, HeadMap.axis), q = HeadPose(turn: w, t: P3(0, 0, 0))
            return HeadPose(x: q.x, y: q.y, z: q.z, t: mid - q.turned(mid) + P3(Float(x[3]), Float(x[4]), Float(x[5])))
        }
    }

    /// Stirn, Schläfen und Nasenrücken. Da ist fast nur Knochen unter der Haut, und keine Miene bewegt sie.
    static func bone(_ y: Float, _ side: Float) -> Bool { y > 2 && y < 66 && abs(side) < (y < 22 ? 16 : 66) }

    // MARK: Ergänzen

    /// Glättet, ohne Kanten zu verwaschen
    func smoothed(_ rounds: Int = 1, edge: Float = 3) -> HeadMap {
        var out = self
        let c = Self.cols
        for _ in 0..<rounds {
            let old = out.r
            for i in 0..<Self.rows {
                for j in 0..<c {
                    let k = i * c + j, h = old[k]
                    guard h > 0 else { continue }
                    var s = h * 4, w: Float = 4
                    func mix(_ o: Int, _ f: Float) {
                        let v = old[o]
                        guard v > 0 else { return }
                        let d = (v - h) / edge, g = f / (1 + d * d * d * d)
                        s += v * g
                        w += g
                    }
                    let l = i * c + (j + c - 1) % c, e = i * c + (j + 1) % c
                    mix(l, 2); mix(e, 2)
                    if i > 0 { mix(k - c, 2); mix(l - c, 1); mix(e - c, 1) }
                    if i < Self.rows - 1 { mix(k + c, 2); mix(l + c, 1); mix(e + c, 1) }
                    out.r[k] = s / w
                }
            }
        }
        return out
    }

    /// Wie dick Haare üblicherweise aufliegen, in mm: oben viel, über den Ohren weniger, im Nacken kurz. 0: Da wachsen keine.
    static func hair(_ y: Float, _ side: Float) -> Float {
        func soft(_ x: Float) -> Float { let t = max(0, min(1, x)); return t * t * (3 - 2 * t) }
        let b = abs(side)
        // Haaransatz: vorn hoch, an der Schläfe runter, über das Ohr und dahinter bis in den Nacken
        let line: Float = b < 34 ? 74 : b < 62 ? 74 - (b - 34) * 0.9 : b < 82 ? 49 - (b - 62) * 0.35 : b < 100 ? 42 : 42 - soft((b - 100) / 30) * 86
        return soft((y - line) / 18) * (6 + 17 * soft((y + 20) / 100))
    }

    /// Kleine Wellen für ergänzte Haare, etwa −1 bis 1. Glatt wie eine Glatze sähe es sonst aus.
    private static func curl(_ y: Float, _ a: Float) -> Float {
        let u = y + 7 * sin(a * 9) + 4 * sin(a * 23 + 1), v = a * 100 + 6 * sin(y * 0.09) + 3 * sin(y * 0.23 + 2)
        return 0.6 * sin(v * 0.33 + 1.6 * sin(u * 0.13)) * cos(u * 0.17 + 1.2 * sin(v * 0.11)) + 0.4 * sin(v * 0.71 - u * 0.21)
    }

    /// Wo nichts gemessen ist, kommt der neutrale Kopf hin, auf deine Größe gebracht. Wo Haare wachsen, kommen welche dazu, so dick wie da, wo die Kamera sie gesehen hat.
    /// Der Übergang ist weich.
    func filled(_ neutral: HeadMap) -> HeadMap {
        let c = Self.cols, fits = neutral.matched(to: self), base = fits.raised(lift(over: fits))
        var thick = [Float](repeating: 0, count: Self.count), sizes: [Float] = []
        for i in 0..<Self.rows {
            for j in 0..<c {
                let k = i * c + j
                guard base.r[k] > 0 else { continue }
                thick[k] = Self.hair(Self.height(Float(i)), Self.degrees(j))
                if r[k] > 0, thick[k] > 8 { sizes.append((r[k] - base.r[k]) / thick[k]) }
            }
        }
        sizes.sort()
        let size: Float = sizes.count > 300 ? max(0.45, min(1.7, sizes[sizes.count / 2])) : 1
        var coat = base.r, q = [Float](repeating: 0, count: Self.count), w = q
        for k in 0..<Self.count where coat[k] > 0 {
            coat[k] += thick[k] * size
            if r[k] > 0 { q[k] = max(0.6, min(1.6, r[k] / coat[k])); w[k] = 1 }
        }
        q = Self.spread(q, w)
        let away = distance
        var out = HeadMap()
        for i in 0..<Self.rows {
            for j in 0..<c {
                let k = i * c + j
                if r[k] > 0 {
                    (out.r[k], out.seen[k]) = (r[k], max(0.02, seen[k]))
                } else if coat[k] > 0 {
                    // Unter Haaren gilt bald nur noch, was dort üblich ist. Sonst zöge ein schmales Stück am Rand den ganzen Hinterkopf mit.
                    let hairy = min(1, thick[k] / 6), near = exp(-away[k] / 26), f = q[k] * (1 - hairy) + (1 + (q[k] - 1) * near) * hairy
                    out.r[k] = coat[k] * f + 3.4 * hairy * min(1, away[k] / 12) * min(1, coat[k] / 60) * Self.curl(Self.height(Float(i)), Float(j) * Self.turn)
                }
            }
        }
        // Die Naht einmal weich ziehen
        let soft = out.smoothed(3, edge: 40)
        for i in 1..<(Self.rows - 1) {
            for j in 0..<c {
                let k = i * c + j
                guard out.r[k] > 0, soft.r[k] > 0 else { continue }
                let a = [k - c, k + c, i * c + (j + 1) % c, i * c + (j + c - 1) % c].contains { (r[$0] > 0) != (r[k] > 0) }
                if a || r[k] == 0 { out.r[k] = soft.r[k] }
            }
        }
        return out.domed
    }

    /// Von oben sieht die Kamera den Kopf kaum. Hört er dort flach auf, kommt eine Rundung drauf.
    private var domed: HeadMap {
        let c = Self.cols
        func mean(_ i: Int) -> (r: Float, n: Int) { let l = r[(i * c)..<((i + 1) * c)].filter { $0 > 0 }; return (l.isEmpty ? 0 : l.reduce(0, +) / Float(l.count), l.count) }
        guard let t = (0..<(Self.rows - 40)).first(where: { mean($0).n > c * 7 / 10 }), t > 1 else { return self }
        // Die oberste volle Reihe ist oft ausgefranst, darunter ist sie ruhig
        let from = t + 2, wide = mean(from).r
        guard wide > 14 else { return self }
        var m = self
        // Rundherum ruhig, sonst zögen sich einzelne Locken als Rippen bis zur Mitte
        var rim = (0..<c).map { r[from * c + $0] > 0 ? r[from * c + $0] : wide }
        for _ in 0..<40 { let o = rim; for j in 0..<c { rim[j] = (o[(j + c - 1) % c] + 2 * o[j] + o[(j + 1) % c]) / 4 } }
        // So schräg, wie es darunter schon zuläuft, geht es weiter. Sonst säße da ein Deckel.
        let steep = max(0.9, min(7, (mean(from + 7).r - wide) / (7 * Self.step))), high = max(2, min(Float(from) * Self.step, wide / (2 * steep)))
        for i in 0..<from {
            let u = Float(from - i) * Self.step / high, f = u < 1 ? (1 - u).squareRoot() : 0
            for j in 0..<c {
                let k = i * c + j
                // Gemessenes oben drüber bleibt, wenn es weiter außen liegt
                if f > 0, r[k] < rim[j] * f || seen[k] < 0.02 { m.r[k] = max(2, rim[j] * f) } else if f == 0 { m.r[k] = 0; m.seen[k] = 0 }
            }
        }
        return m
    }

    /// So hoch reicht der Kopf mit Haaren, in mm über der Mitte vom Gesicht
    var peak: Float {
        let c = Self.cols
        return (0..<Self.rows).first { i in r[(i * c)..<((i + 1) * c)].contains { $0 > 0 } }.map { Self.height(Float($0)) } ?? 0
    }

    /// Wie viel vom Hinterkopf wirklich gemessen ist, 0 bis 1
    var behind: Float {
        var got = 0, all = 0
        for i in stride(from: Int(Self.row(92)), through: Int(Self.row(-36)), by: 3) {
            for j in stride(from: 140, through: 340, by: 4) { all += 1; if seen[i * Self.cols + j] > 0.15 { got += 1 } }
        }
        return Float(got) / Float(all)
    }

    /// Ein früherer Scan, neu ergänzt. Gemessenes bleibt, wie es ist.
    func refilled(_ neutral: HeadMap) -> HeadMap {
        var m = self
        for k in 0..<Self.count where seen[k] < 0.015 { (m.r[k], m.seen[k]) = (0, 0) }
        return m.r.contains { $0 > 0 } ? m.filled(neutral) : self
    }

    /// Wie weit es von jeder Stelle bis zum nächsten Gemessenen ist, ungefähr in mm
    private var distance: [Float] {
        let c = Self.cols, across: Float = 1.3, up = Self.step, both: Float = 2
        var d = r.map { $0 > 0 ? Float(0) : 999 }
        for _ in 0..<2 {
            for way in [1, -1] {
                for n in 0..<Self.rows {
                    let i = way == 1 ? n : Self.rows - 1 - n
                    for m in 0..<c {
                        let j = way == 1 ? m : c - 1 - m, k = i * c + j, l = (j - way + c) % c, e = (j + way + c) % c
                        var v = min(d[k], d[i * c + l] + across)
                        if n > 0 { let o = (i - way) * c; v = min(v, d[o + j] + up, d[o + l] + both, d[o + e] + both) }
                        d[k] = v
                    }
                }
            }
        }
        return d
    }

    /// So viele mm stehen die Haare über den neutralen Kopf hinaus. Hat die Kamera oben zu wenig gesehen, gilt ein üblicher Wert.
    private func lift(over o: HeadMap) -> Float {
        func top(_ m: HeadMap) -> Int? { (0..<Self.rows).first { i in m.r[(i * Self.cols)..<((i + 1) * Self.cols)].reduce(0) { $0 + ($1 > 0 ? 1 : 0) } > 14 } }
        guard let mine = top(self), let bare = top(o) else { return 18 }
        return max(18, min(48, Float(bare - mine) * Self.step + 2))
    }

    /// Oberhalb der Stirn so weit gestreckt, denn Haare machen den Kopf auch höher
    private func raised(_ by: Float) -> HeadMap {
        let c = Self.cols, brow = Int(Self.row(55))
        guard let mine = (0..<Self.rows).first(where: { i in r[(i * c)..<((i + 1) * c)].contains { $0 > 0 } }), mine + 12 < brow else { return self }
        let top = max(3, mine - Int((by / Self.step).rounded())), k = Float(brow - mine) / Float(brow - top)
        var m = self
        for i in 0..<brow { for j in 0..<c { m.r[i * c + j] = i < top ? 0 : radius(Float(brow) - Float(brow - i) * k, Float(j)) ?? 0 } }
        return m
    }

    /// Der neutrale Kopf in passender Größe und Höhe
    private func matched(to o: HeadMap) -> HeadMap {
        var list: [(P3, Bool)] = []
        for i in stride(from: 0, to: Self.rows, by: 4) {
            for j in stride(from: 0, to: Self.cols, by: 6) where r[i * Self.cols + j] > 0 {
                // Haare sagen nichts über die Größe, auch nicht ein Pony vor der Stirn
                let y = Self.height(Float(i)), side = Self.degrees(j)
                if Self.hair(y, side) == 0, y < 22 || abs(side) > 60 { list.append((Self.point(Float(i), Float(j), r[i * Self.cols + j]), true)) }
            }
        }
        /// v: Größe, hoch, vor
        func cost(_ v: [Float]) -> Float {
            var s: Float = 0, n: Float = 0
            for (p, _) in list {
                let q = P3(p.x * v[0], p.y * v[0] + v[1], (p.z - Self.axis) * v[0] + Self.axis + v[2]), at = Self.place(q)
                let i = Int(at.row.rounded()), j = Int(at.col.rounded()) % Self.cols
                guard i >= 0, i < Self.rows else { continue }
                let k = i * Self.cols + j
                guard o.r[k] > 0 else { continue }
                s += min(18, abs(at.r - o.r[k]))
                n += 1
            }
            return n > 150 ? s / n : 99
        }
        var best: [Float] = [1, 0, 0], low = cost(best), hop: [Float] = [0.06, 10, 8]
        while hop[1] > 0.6 {
            var better = false
            for a in 0..<3 {
                for s in [hop[a], -hop[a]] {
                    var v = best
                    v[a] += s
                    guard v[0] > 0.8, v[0] < 1.25, abs(v[1]) < 45, abs(v[2]) < 40 else { continue }
                    let e = cost(v)
                    if e < low - 0.001 { (low, best, better) = (e, v, true) }
                }
            }
            if !better { hop = hop.map { $0 / 2 } }
        }
        guard low < 90 else { return self }
        return moved(HeadPose(x: P3(1, 0, 0), y: P3(0, 1, 0), z: P3(0, 0, 1), t: P3(0, best[1], Self.axis * (1 - best[0]) + best[2])), scale: best[0])
    }

    /// Breitet bekannte Werte weich in die Lücken aus: erst grob in immer größeren Feldern, dann glatt gezogen. Rundherum hängt es zusammen.
    static func spread(_ v: [Float], _ w: [Float], rounds: Int = 80) -> [Float] {
        struct Level { var h: Int, b: Int, v: [Float], w: [Float] }
        var l = [Level(h: rows, b: cols, v: v, w: w)]
        while let p = l.last, p.h > 3, p.b > 5 {
            let h = (p.h + 1) / 2, b = p.b / 2
            var n = Level(h: h, b: b, v: .init(repeating: 0, count: h * b), w: .init(repeating: 0, count: h * b))
            for i in 0..<h {
                for j in 0..<b {
                    var s: Float = 0, g: Float = 0
                    for y in [2 * i, 2 * i + 1] where y < p.h {
                        for x in [2 * j, (2 * j + 1) % p.b] { let k = y * p.b + x; s += p.v[k] * p.w[k]; g += p.w[k] }
                    }
                    if g > 0 { n.v[i * b + j] = s / g; n.w[i * b + j] = min(1, g) }
                }
            }
            l.append(n)
        }
        if var t = l.last {
            let known = zip(t.v, t.w).filter { $0.1 > 0 }.map(\.0), mean = known.isEmpty ? 1 : known.reduce(0, +) / Float(known.count)
            for k in t.v.indices where t.w[k] == 0 { t.v[k] = mean }
            l[l.count - 1] = t
        }
        for n in (0..<(l.count - 1)).reversed() {
            let up = l[n + 1]
            for i in 0..<l[n].h {
                for j in 0..<l[n].b where l[n].w[i * l[n].b + j] == 0 {
                    let y = max(0, min(Float(up.h - 1), (Float(i) - 0.5) / 2)), x = (Float(j) - 0.5) / 2, i0 = Int(y), i1 = min(up.h - 1, i0 + 1), fy = y - Float(i0)
                    let xf = floor(x), j0 = (Int(xf) + up.b) % up.b, j1 = (j0 + 1) % up.b, fx = x - xf
                    let a = up.v[i0 * up.b + j0] * (1 - fx) + up.v[i0 * up.b + j1] * fx, b = up.v[i1 * up.b + j0] * (1 - fx) + up.v[i1 * up.b + j1] * fx
                    l[n].v[i * l[n].b + j] = a * (1 - fy) + b * fy
                }
            }
        }
        var out = l[0].v
        let free = w.indices.filter { w[$0] == 0 }
        for _ in 0..<rounds {
            for k in free {
                let i = k / cols, j = k - i * cols
                let a = out[i > 0 ? k - cols : k], b = out[i < rows - 1 ? k + cols : k], c = out[i * cols + (j + 1) % cols], d = out[i * cols + (j + cols - 1) % cols]
                out[k] += 1.7 * ((a + b + c + d) / 4 - out[k])
            }
        }
        return out
    }

    // MARK: Vergleichen

    /// Unter diesem Unterschied ist es Messrauschen, in mm
    static let noise: Float = 2

    /// Wie weit jede Stelle heute weiter außen (plus) oder innen (minus) liegt, in mm. 0, wo nicht beide gemessen haben.
    static func change(_ a: HeadMap, _ b: HeadMap) -> [Float] {
        var d = [Float](repeating: 0, count: count), w = d
        for i in 2..<(rows - 2) {
            for j in 0..<cols {
                let k = i * cols + j
                guard a.seen[k] > 0.3, b.seen[k] > 0.3, a.r[k] > 0, b.r[k] > 0, let n = b.normal(i, j), let m = a.normal(i, j) else { continue }
                let o = out(j), slope = min(n.dot(o), m.dot(o))
                // Wo die Fläche fast entlang der Sicht läuft, sagt der Abstand wenig, und am Rand des Gescannten auch
                guard slope > 0.35 else { continue }
                d[k] = (b.r[k] - a.r[k]) * slope * min(1, (slope - 0.35) * 5) * min(1, (min(a.seen[k], b.seen[k]) - 0.3) * 4)
                w[k] = 1
            }
        }
        // Über gut einen halben Zentimeter gemittelt, in beide Richtungen
        for axis in 0..<2 {
            let (d0, w0) = (d, w)
            for i in 0..<rows {
                for j in 0..<cols where w0[i * cols + j] > 0 {
                    var s: Float = 0, g: Float = 0
                    for t in -5...5 {
                        let y = axis == 0 ? i + t : i, x = axis == 0 ? j : (j + t + cols) % cols
                        guard y >= 0, y < rows else { continue }
                        let k = y * cols + x, f = exp(-Float(t * t) / 14) * min(1, w0[k])
                        s += d0[k] * f
                        g += f
                    }
                    d[i * cols + j] = g > 1.6 ? s / g : 0
                    w[i * cols + j] = g > 1.6 ? 1 : 0
                }
            }
        }
        return d
    }

    /// 0: nichts, 1: deutlich. Darunter bleibt es dunkel.
    static func glow(_ mm: Float) -> Float { max(0, min(1, (abs(mm) - noise) / 1.6)) }
}
