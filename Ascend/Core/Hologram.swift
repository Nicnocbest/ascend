import Foundation

/// Wo die Lichtpunkte sitzen: Reihe für Reihe, in jeder Reihe mit gleichem Abstand entlang der Fläche.
/// Das Muster bleibt fest, nur die Form darunter ändert sich. So verwandelt sich ein Kopf in den anderen, ohne dass Punkte springen.
struct HoloGrid {
    /// Je Punkt Höhe, Sinus und Kosinus des Winkels
    fileprivate var at: [Float] = []
    fileprivate var row: [Int32] = [], col: [Float] = []
    /// mm zwischen zwei Punkten und zwischen zwei Reihen
    let gap: Float, high: Float
    var count: Int { row.count }

    init(_ m: HeadMap, every: Int = 1, gap: Float = 2) {
        self.gap = max(gap, Float(every) * HeadMap.step)
        high = Float(every) * HeadMap.step
        let cols = HeadMap.cols
        for i in stride(from: 2, to: HeadMap.rows - 2, by: every) {
            // Von vorn nach beiden Seiten, dann trifft sich die Naht hinten
            for way in [1, -1] {
                var left: Float = way == 1 ? 0 : gap, now: Float = 0
                for n in 0..<(cols / 2) {
                    let j = (way * n + cols) % cols, e = (way * (n + 1) + cols) % cols, r0 = m.r[i * cols + j], r1 = m.r[i * cols + e]
                    guard r0 > 0, r1 > 0 else { now = 0; left = gap / 2; continue }
                    let d = r1 - r0, w = r0 * HeadMap.turn, len = (w * w + d * d).squareRoot()
                    while left <= now + len {
                        let a = Float(way) * (Float(n) + (left - now) / max(0.0001, len))
                        at += [HeadMap.height(Float(i)), sin(a * HeadMap.turn), cos(a * HeadMap.turn)]
                        row.append(Int32(i))
                        col.append(a < 0 ? a + Float(cols) : a)
                        left += gap
                    }
                    now += len
                }
            }
        }
    }

    /// Eine Form auf diesem Muster. Je Punkt sechs Werte: Abstand von der Achse (0 heißt: hier leuchtet nichts), Richtung der Fläche,
    /// Grundhelligkeit (Mulden dunkler, Kanten heller) und ob er ergänzt statt gemessen ist
    struct Form {
        fileprivate(set) var v: [Float]
        static let size = 6
    }

    func form(_ m: HeadMap) -> Form {
        let cols = HeadMap.cols, mean = m.around(6), sure = m.sure
        var f = Form(v: .init(repeating: 0, count: count * Form.size))
        m.r.withUnsafeBufferPointer { r in
            for k in 0..<count {
                let i = Int(row[k]), j = Int(col[k]) % cols, u = col[k] - Float(Int(col[k])), o = i * cols
                let a = r[o + j], b = r[o + (j + 1) % cols]
                guard a > 0, b > 0 else { continue }
                let h = a + (b - a) * u, s = at[k * 3 + 1], c = at[k * 3 + 2]
                let l = r[o + (j + cols - 2) % cols], q = r[o + (j + 3) % cols], up = r[o - 2 * cols + j], dn = r[o + 2 * cols + j]
                let ra: Float = l > 0 && q > 0 ? (q - l) / (5 * HeadMap.turn) : 0, ry: Float = up > 0 && dn > 0 ? (up - dn) / (4 * HeadMap.step) : 0
                let t = ra / h, x = s - t * c, z = c + t * s, size = (x * x + ry * ry + z * z).squareRoot()
                // Wie tief die Stelle in ihrer Umgebung liegt
                let deep: Float = mean[o + j] > 0 ? (mean[o + j] - h) / size : 0, n = k * Form.size
                f.v[n] = h
                f.v[n + 1] = x / size
                f.v[n + 2] = -ry / size
                f.v[n + 3] = z / size
                f.v[n + 4] = max(0.42, min(1.5, 1 - deep * 0.21))
                f.v[n + 5] = 1 - sure[o + j]
            }
        }
        return f
    }

    /// Was beim Scannen schon da ist, und wann es dazukam
    func live(_ b: HeadBuilder) -> (form: Form, born: [Float]) {
        var m = HeadMap()
        for k in 0..<HeadMap.count where b.w[k] >= HeadBuilder.enough { m.r[k] = b.r[k] }
        return live(m, b.born)
    }

    func live(_ m: HeadMap, _ born: [Float]) -> (form: Form, born: [Float]) {
        var f = form(m)
        for k in 0..<count { f.v[k * Form.size + 5] = 0 }
        return (f, pick(born))
    }

    /// Ein Wert je Stelle der Karte, zum Beispiel die Veränderung, auf diesem Muster
    func pick(_ v: [Float]) -> [Float] { (0..<count).map { v[Int(row[$0]) * HeadMap.cols + Int(col[$0].rounded()) % HeadMap.cols] } }
}

extension HeadMap {
    /// Gemessen oder ergänzt, mit weichem Rand
    var sure: [Float] {
        var s = HeadMap()
        for k in 0..<Self.count { s.r[k] = seen[k] > 0.01 ? 2 : 1 }
        return zip(s.around(7), s.r).map { a, b in b > 1 ? min(1, max(0, (a - 1.35) / 0.6)) : 0 }
    }

    /// Mittelwert der Umgebung, nur aus dem, was da ist
    func around(_ reach: Int) -> [Float] {
        let c = Self.cols
        var v = r, w = r.map { $0 > 0 ? Float(1) : 0 }
        for way in 0..<2 {
            let (a, b) = (v, w)
            for i in 0..<Self.rows {
                if way == 0 {
                    var s: Float = 0, n: Float = 0
                    func add(_ j: Int, _ f: Float) { let k = i * c + (j + c) % c; s += f * a[k] * b[k]; n += f * b[k] }
                    for j in -reach...reach { add(j, 1) }
                    for j in 0..<c {
                        v[i * c + j] = n > 0.5 ? s / n : 0
                        w[i * c + j] = n > 0.5 ? 1 : 0
                        add(j - reach, -1); add(j + reach + 1, 1)
                    }
                } else {
                    let lo = max(0, i - reach), hi = min(Self.rows - 1, i + reach)
                    for j in 0..<c {
                        var s: Float = 0, n: Float = 0
                        for y in stride(from: lo, through: hi, by: 2) { s += a[y * c + j] * b[y * c + j]; n += b[y * c + j] }
                        v[i * c + j] = n > 0.5 ? s / n : 0
                    }
                }
            }
        }
        return v
    }
}

/// Wie der Kopf gerade zu sehen ist
struct HoloView: Equatable {
    /// Zur Seite, nach oben und geneigt, in Grad
    var yaw: Float = 0, pitch: Float = 0, roll: Float = 0
    /// Bildpunkte je mm und wo die Mitte liegt
    var scale: Float = 3, x: Float = 0, y: Float = 0
    /// Größe eines Punkts, Radius in Bildpunkten
    var dot: Float = 1.6
    /// Höhe der Scan-Linie in mm
    var scan: Float? = nil
    /// Ergänztes ist nur über dieser Höhe zu sehen. nil: überall
    var reveal: Float? = nil
    /// So spät ist es, für frisch gescannte Stellen
    var now: Float? = nil
    /// Wie stark Veränderungen leuchten
    var glow: Float = 0
    var bright: Float = 1
    /// Wie im Spiegel, solange du dich selbst beim Drehen siehst
    var mirror = false
}

/// Zeichnet die Punkte in ein Bild. Rechnet selbst statt mit der Grafikkarte, deshalb lässt es sich ohne iPhone genau so ansehen.
final class HoloPaint {
    /// Je Punkt: Ort im Bild, wie weit vorn, ob er zu dir zeigt, Helligkeit, Wärme
    private var spots: [Float] = []
    private static let each = 6
    /// Was in jedem Feld am weitesten vorn liegt
    private var near: [Float] = []

    // Fertige Tupfer: 16 Lagen zwischen den Bildpunkten, je Größe
    private static let sizes = 20, reach = 5, side = 2 * reach + 1
    private static func radius(_ n: Int) -> Float { 0.6 + 0.2 * Float(n) }
    private static let stamps: [UInt16] = {
        var out = [UInt16](repeating: 0, count: sizes * 16 * side * side)
        for n in 0..<sizes {
            for q in 0..<16 {
                let dx = (Float(q & 3) + 0.5) / 4, dy = (Float(q >> 2) + 0.5) / 4
                for v in 0..<side {
                    for u in 0..<side {
                        let x = Float(u - reach) + 0.5 - dx, y = Float(v - reach) + 0.5 - dy, d = (x * x + y * y).squareRoot()
                        out[((n * 16 + q) * side + v) * side + u] = UInt16(max(0, min(1, radius(n) + 0.5 - d)) * 256)
                    }
                }
            }
        }
        return out
    }()

    /// a und b sind zwei Formen, t liegt dazwischen. change: wie stark sich jede Stelle verändert hat, born: wann sie gescannt wurde.
    /// Ins Bild kommt nur Licht, der Rest bleibt durchsichtig.
    func draw(_ g: HoloGrid, _ a: HoloGrid.Form, _ v: HoloView, to b: HoloGrid.Form? = nil, t: Float = 0, change: [Float]? = nil, born: [Float]? = nil, into out: UnsafeMutablePointer<UInt32>, _ W: Int, _ H: Int) {
        let n = g.count
        memset(out, 0, W * H * 4)
        guard n > 0, a.v.count == n * HoloGrid.Form.size, W > 16, H > 16 else { return }
        if spots.count != n * Self.each { spots = .init(repeating: 0, count: n * Self.each) }
        let cell = max(4, Int(g.gap * v.scale * 1.25)), nw = W / cell + 2, nh = H / cell + 2
        near = .init(repeating: -9999, count: nw * nh)
        let B = b ?? a, mix: Float = b == nil ? 0 : max(0, min(1, t)), none: [Float] = [], change = v.glow > 0 && change?.count == n ? change! : none, born = v.now != nil && born?.count == n ? born! : none
        g.at.withUnsafeBufferPointer { at in
            a.v.withUnsafeBufferPointer { a in
                B.v.withUnsafeBufferPointer { b in
                    change.withUnsafeBufferPointer { change in
                        born.withUnsafeBufferPointer { born in
                            spots.withUnsafeMutableBufferPointer { s in
                                near.withUnsafeMutableBufferPointer { near in
                                    place(n, at, a, b, mix, change, born, v, s, near, cell, nw, nh)
                                    dab(n, v, s, near, cell, nw, out, W, H)
                                    line(v, out, W, H)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private typealias In = UnsafeBufferPointer<Float>
    private typealias Out = UnsafeMutableBufferPointer<Float>

    /// Erster Durchgang: wo jeder Punkt liegt, wie hell er ist und was vorn liegt
    private func place(_ n: Int, _ at: In, _ a: In, _ b: In, _ mix: Float, _ change: In, _ born: In, _ v: HoloView, _ s: Out, _ near: Out, _ cell: Int, _ nw: Int, _ nh: Int) {
        let deg = Float.pi / 180
        let cy: Float = cos(v.yaw * deg), sy: Float = sin(v.yaw * deg), cp: Float = cos(v.pitch * deg), sp: Float = sin(v.pitch * deg), cr: Float = cos(v.roll * deg), sr: Float = sin(v.roll * deg)
        let scale = v.scale, away: Float = 1200, X0 = v.x, Y0 = v.y, bright = v.bright, glow = v.glow
        // Licht von links oben, dazu etwas von rechts
        let side: Float = v.mirror ? -1 : 1, lx: Float = -0.46 * side, ly: Float = 0.50, lz: Float = 0.735, kx: Float = 0.86 * side, ky: Float = 0.12, kz: Float = 0.50
        let scan = v.scan ?? -9999, reveal = v.reveal ?? -9999, now = v.now ?? -9999, one: Float = 1
        for k in 0..<n {
            let o = k * Self.each, f = k * HoloGrid.Form.size
            let r1 = a[f], r2 = b[f]
            if r1 <= 0 || r2 <= 0 { s[o + 4] = 0; continue }
            let r = r1 + (r2 - r1) * mix, high = at[k * 3]
            let x = r * at[k * 3 + 1], y = high - 2, z = r * at[k * 3 + 2]
            let nx = a[f + 1] + (b[f + 1] - a[f + 1]) * mix, ny = a[f + 2] + (b[f + 2] - a[f + 2]) * mix, nz = a[f + 3] + (b[f + 3] - a[f + 3]) * mix
            // Erst zur Seite, dann hoch, dann geneigt
            let x1 = x * cy + z * sy, z1 = z * cy - x * sy, y2 = y * cp - z1 * sp, z2 = y * sp + z1 * cp
            let x3 = x1 * cr - y2 * sr, y3 = x1 * sr + y2 * cr
            let mx = nx * cy + nz * sy, mz = nz * cy - nx * sy, my = ny * cp - mz * sp, fz = ny * sp + mz * cp
            let fx = mx * cr - my * sr, fy = mx * sr + my * cr
            let p = away / (away - z2) * scale, px = X0 + side * x3 * p, py = Y0 - y3 * p
            var key = fx * lx + fy * ly + fz * lz, fill = fx * kx + fy * ky + fz * kz
            if key < 0 { key = 0 }
            if fill < 0 { fill = 0 }
            let edge = fz > 0 ? one - fz : 0, thin = min(one, fz * 5)
            var l = 0.06 + 1.24 * key * key.squareRoot()
            l += 0.28 * fill * fill
            l += 0.55 * edge * edge * edge * thin
            l *= a[f + 4] + (b[f + 4] - a[f + 4]) * mix
            // Ergänztes schwächer, und nach unten läuft alles aus
            let guess = a[f + 5] + (b[f + 5] - a[f + 5]) * mix
            if guess > 0 { l *= high > reveal ? one - 0.36 * guess : one - guess }
            let low = (high + 138) / 58
            if low < 1 { l *= low > 0 ? low * low * (3 - 2 * low) : 0 }
            let front = fz > 0 ? fz : 0
            var h: Float = 0
            // Die Linie zieht nach unten, über ihr glimmt es kurz nach
            let d = high - scan
            if d > -4, d < 34 {
                h = d < 0 ? one + d / 4 : d < 3 ? one : (34 - d) / 31
                h *= h
                l = max(l, h * (fz > 0 ? 0.4 + 0.6 * fz : 0.12))
            }
            if change.count > 0 {
                let q = change[k] * glow
                if q > h { h = q }
                l = max(l, q * front * 0.95)
            }
            if born.count > 0 {
                let q = one - (now - born[k]) / 0.9
                if q > 0, q <= 1.01 { h = max(h, q); l = max(l, q * front * 0.9) }
            }
            s[o] = px; s[o + 1] = py; s[o + 2] = z2; s[o + 3] = fz; s[o + 4] = l * bright; s[o + 5] = h
            // Was vorn liegt, verdeckt, was dahinter ist
            guard fz > 0.02, px >= 0, py >= 0 else { continue }
            let iu = Int(px), iv = Int(py), u = iu / cell, w = iv / cell
            guard u < nw - 1, w < nh - 1 else { continue }
            let c = w * nw + u, next = (iu - u * cell) * 2 >= cell ? 1 : -1, up = (iv - w * cell) * 2 >= cell ? nw : -nw, z3 = z2 - 1.5
            if z2 > near[c] { near[c] = z2 }
            if u + next >= 0, z3 > near[c + next] { near[c + next] = z3 }
            if w > 0 || up > 0, z3 > near[c + up] { near[c + up] = z3 }
        }
    }

    /// Die Scan-Linie quer übers Bild, an den Enden läuft sie aus
    private func line(_ v: HoloView, _ out: UnsafeMutablePointer<UInt32>, _ W: Int, _ H: Int) {
        guard let scan = v.scan, scan > -126, scan < 160 else { return }
        let y = v.y - (scan - 2) * v.scale * cos(v.pitch * .pi / 180), wide = 128 * v.scale, soft = max(8, 5 * v.scale)
        // Oben und unten taucht sie weich auf und ab
        let all = min(1, (160 - scan) / 22) * min(1, (scan + 126) / 30)
        for j in max(0, Int(y - soft * 2))...min(H - 1, max(0, Int(y + soft * 2))) {
            let d = abs(Float(j) + 0.5 - y), core = max(0, min(1, 2.4 - d)), glow = exp(-d * d / (soft * soft)) * 0.17
            for i in max(0, Int(v.x - wide))..<min(W, max(0, Int(v.x + wide))) {
                let u = (Float(i) + 0.5 - v.x) / wide, e = 1 - u * u, k = UInt32(min(1, (core * 0.86 + glow) * e * e * all) * 255)
                let green = (k * 196) >> 8, blue = (k * 149) >> 8
                if k > out[j * W + i] >> 24 { out[j * W + i] = k << 24 | k << 16 | green << 8 | blue }
            }
        }
    }

    /// Zweiter Durchgang: die Tupfer ins Bild setzen, das Hellere gewinnt
    private func dab(_ n: Int, _ v: HoloView, _ s: Out, _ near: Out, _ cell: Int, _ nw: Int, _ out: UnsafeMutablePointer<UInt32>, _ W: Int, _ H: Int) {
        let reach = Self.reach, side = Self.side, wide = Float(W - 6), high = Float(H - 6), dot = v.dot
        Self.stamps.withUnsafeBufferPointer { stamps in
            for k in 0..<n {
                let o = k * Self.each
                var l = s[o + 4]
                let px = s[o], py = s[o + 1]
                if l <= 0.004 || px < 6 || py < 6 || px >= wide || py >= high { continue }
                let ix = Int(px), iy = Int(py), behind = near[iy / cell * nw + ix / cell] - s[o + 2]
                if s[o + 3] < 0.02 {
                    // Rückseite: nur ein Hauch, damit man hindurchsieht
                    l = min(l, 1) * 0.10 + 0.012
                } else if behind > 7 {
                    l *= behind > 15 ? 0.05 : 0.05 + 0.95 * (15 - behind) / 8
                }
                if l > 1 { l = 1 }
                let h = min(1, s[o + 5]), big: Float = dot * (0.68 + 0.42 * l + 0.14 * h)
                let size = max(0, min(Self.sizes - 1, Int((big - 0.6) * 5 + 0.5)))
                let qx = Int((px - Float(ix)) * 4), qy = Int((py - Float(iy)) * 4)
                let base = (size * 16 + qy * 4 + qx) * side * side, light = UInt32(l * 255)
                // Weiß bis Pfirsich
                let red = UInt32(256 - h), green = UInt32(256 - 60 * h), blue = UInt32(256 - 107 * h), span = min(reach, Int(Self.radius(size) + 1.6))
                for a in (reach - span)...(reach + span) {
                    let line = (iy + a - reach) * W + ix - reach, stamp = base + a * side
                    for u in (reach - span)...(reach + span) {
                        let m = UInt32(stamps[stamp + u])
                        if m == 0 { continue }
                        let e = (m * light) >> 8
                        if e > out[line + u] >> 24 {
                            let r8 = (red * e) >> 8, g8 = (green * e) >> 8, b8 = (blue * e) >> 8
                            out[line + u] = e << 24 | r8 << 16 | g8 << 8 | b8
                        }
                    }
                }
            }
        }
    }
}

extension HeadMap {
    /// Muster für den Scan. Es reicht etwas über den neutralen Kopf hinaus, damit auch hohe Haare Punkte bekommen.
    var roomy: HeadMap {
        var m = self
        let foot = Int(Self.row(118))
        for i in 0..<foot { for j in 0..<Self.cols { m.r[i * Self.cols + j] = i > 3 ? max(20, r[foot * Self.cols + j] * (0.35 + 0.65 * Float(i) / Float(foot))) : 0 } }
        return m
    }
}
