import Foundation

/// Ein ausgedachter Mensch vor einer ausgedachten Tiefenkamera. Damit lässt sich der ganze Scan prüfen und im Simulator zeigen, ohne dass jemand davorsitzt.
enum HeadPlay {
    private struct Dice {
        var s: UInt64
        mutating func next() -> Float {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            let x = (s ^ (s >> 33)) &* 0xff51afd7ed558ccd
            return Float((x ^ (x >> 29)) >> 40) / Float(1 << 24)
        }
        /// Etwa normalverteilt, Streuung 1
        mutating func bell() -> Float { (next() + next() + next() + next() + next() + next() - 3) * 1.414 }
    }

    /// Der neutrale Kopf mit eigener Nase, eigenem Kiefer und Haaren. later: ein paar Monate später sind die Haare länger
    static func person(_ neutral: HeadMap, later: Float = 0) -> HeadMap {
        var m = neutral
        let cols = HeadMap.cols
        func soft(_ x: Float) -> Float { let t = max(0, min(1, x)); return t * t * (3 - 2 * t) }
        for i in 0..<HeadMap.rows {
            let y = HeadMap.height(Float(i))
            for j in 0..<cols {
                let k = i * cols + j, a = Float(j <= cols / 2 ? j : j - cols) * 360 / Float(cols), b = abs(a)
                // Haare machen den Kopf auch höher: Oben wird die Form ein Stück gestreckt
                var r = y > 60 ? neutral.radius(HeadMap.row(60 + (y - 60) * 0.845), Float(j)) ?? 0 : m.r[k]
                guard r > 0 else { m.r[k] = 0; continue }
                r += 3.5 * exp(-(a * a) / 26 - (y + 14) * (y + 14) / 160)
                r += 2.6 * exp(-(b - 46) * (b - 46) / 420 - (y + 62) * (y + 62) / 500)
                r -= 1.8 * exp(-(b - 34) * (b - 34) / 160 - (y + 34) * (y + 34) / 420)
                // Haaransatz: vorn hoch, an der Schläfe runter, hinter dem Ohr bis in den Nacken
                let line: Float = b < 34 ? 74 : b < 62 ? 74 - (b - 34) * 0.9 : b < 82 ? 49 - (b - 62) * 1.6 : b < 104 ? 46 : 46 - min(1, (b - 104) / 22) * 92
                let hair = soft((y - line) / 14)
                if hair > 0 {
                    let w = a * .pi / 180, strand = 1.5 * sin(w * 31 + y * 0.16 + 2 * sin(y * 0.05 + w)) + 0.9 * sin(w * 67 - y * 0.23)
                    let thick = 8 + 6 * soft((y - 60) / 60) + 2 * cos(w * 2 + 0.6) + later * (2.6 + 3.4 * soft((b - 40) / 40))
                    r += hair * (thick + strand)
                }
                m.r[k] = r
            }
        }
        return m.rated
    }

    /// Oben ein dichter Lockenkopf, der über Stirn und Schläfen steht, im Nacken kurz. Damit fiel der erste Scan von hinten durch.
    static func mop(_ neutral: HeadMap, high: Float = 44) -> HeadMap {
        var m = person(neutral)
        func soft(_ x: Float) -> Float { let t = max(0, min(1, x)); return t * t * (3 - 2 * t) }
        let from: Float = 40, crown: Float = 136
        for i in 0..<HeadMap.rows {
            let y = HeadMap.height(Float(i))
            for j in 0..<HeadMap.cols {
                let k = i * HeadMap.cols + j, a = HeadMap.degrees(j), b = abs(a), w = a * .pi / 180
                var r = y > from ? neutral.radius(HeadMap.row(from + (y - from) * (crown - from) / (crown + high - from)), Float(j)) ?? 0 : m.r[k]
                guard r > 0 else { m.r[k] = 0; continue }
                // Vorn hängt der Pony bis über die Augenbrauen, an der Seite hört das Lange über dem Ohr auf
                let edge: Float = b < 40 ? 38 : b < 75 ? 38 - (b - 40) * 0.2 : 31 - soft((b - 95) / 50) * 24
                let long = soft((y - edge) / 14), curl = 5 * sin(w * 19 + 2.2 * sin(y * 0.11) + 0.7) * sin(y * 0.19 + 1.6 * sin(w * 7)) + 3 * sin(w * 37 - y * 0.27 + 1.3 * sin(w * 11))
                r += long * (b < 40 ? 30 : 24 + 5 * cos(w * 3)) * (1 - 0.45 * soft((y - 90) / 60)) + long * curl
                // Darunter kurz bis in den Nacken
                r += (1 - long) * soft((y + 46) / 40) * soft((b - 92) / 14) * 5
                m.r[k] = r
            }
        }
        return m.rated
    }

    /// Wie nach einem echten Scan: Der Hinterkopf und alles ganz oben und unten hat die Kamera nicht gesehen
    static func partly(_ m: HeadMap) -> HeadMap {
        var m = m
        for i in 0..<HeadMap.rows {
            let y = HeadMap.height(Float(i))
            for j in 0..<HeadMap.cols {
                let s = min((108 - abs(HeadMap.degrees(j))) / 26, (126 - y) / 18, (y + 116) / 10)
                m.seen[i * HeadMap.cols + j] = s > 0.12 ? min(1, s) : 0
            }
        }
        return m
    }

    /// Wie der Kopf nach so vielen Sekunden steht: erst geradeaus, dann links, rechts, runter und hoch. In Grad
    static func turn(_ t: Float) -> (yaw: Float, pitch: Float) {
        let way: [(Float, Float, Float)] = [(0, 0, 0), (1.6, 0, 0), (4.4, 47, 2), (5.0, 48, 2), (9.2, -47, 1), (9.8, -48, 1), (11.8, 0, 0), (13.6, 1, 25), (14.2, 1, 25), (16.8, 0, -24), (17.4, 0, -24), (19, 0, 0)]
        guard let n = way.firstIndex(where: { $0.0 > t }), n > 0 else { return (0, 0) }
        let a = way[n - 1], b = way[n], u = (t - a.0) / (b.0 - a.0), s = u * u * (3 - 2 * u)
        return (a.1 + (b.1 - a.1) * s, a.2 + (b.2 - a.2) * s)
    }

    /// Einmal im Kreis vor dem iPhone, das still steht: wie weit nach so vielen Sekunden, in Grad. Erst zögernd, mal schneller, mal langsamer, zum Schluss wieder langsam.
    static func circle(_ t: Float, long: Float = 16, uneven: Float = 1) -> Float {
        let u = max(0, min(1, (t - 1.2) / long)), s = u * u * (3 - 2 * u) * 0.5 + u * 0.5
        return 360 * (s + uneven * (0.035 * sin(u * 4 * .pi) + 0.012 * sin(u * 14 * .pi)))
    }

    /// Wo der Kopf dabei vor der Kamera ist. arm: So weit sitzt er vor der Achse, um die sich der Körper dreht. Beim Trippeln wandert er, und ganz gerade hält ihn auch niemand.
    static func spin(_ t: Float, away: Float = 430, long: Float = 16, arm: Float = 60, sway: Float = 1, uneven: Float = 1) -> HeadPose {
        let k = Float.pi / 180, a = circle(t, long: long, uneven: uneven) * k, mid = P3(0, 5, HeadMap.axis)
        let nod: Float = 0.05 * sin(t * 0.7) - 0.06, lean: Float = 0.04 * sin(t * 0.9 + 1)
        let tilt = HeadPose(turn: P3(nod * sway, 0, lean * sway), t: P3(0, 0, 0))
        var p = HeadPose(turn: P3(0, a, 0), t: P3(0, 0, 0)).after(tilt)
        let dx: Float = 22 * sin(t * 0.5) + 6 * sin(t * 2.3), dy: Float = 5 * sin(t * 2.6), dz: Float = 18 * sin(t * 0.4 + 1) - 15, much: Float = sway * min(1, t / 3)
        p.t = P3(arm * sin(a) + dx * much, 20 + dy * much, arm * (cos(a) - 1) - away + dz * much) - p.turned(mid)
        return p
    }

    /// Die Tiefenkamera vom iPhone, bei Bedarf kleiner
    static func lens(_ width: Int = 640) -> HeadLens {
        let k = Float(width) / 640
        return HeadLens(fx: 592 * k, fy: 592 * k, cx: 319.5 * k, cy: 239.5 * k, width: width, height: width * 3 / 4)
    }

    struct Fault {
        /// Rauschen in mm, Anteil fehlender und falscher Punkte
        var noise: Float = 0, holes: Float = 0, wild: Float = 0
        /// Haare: Mal bleibt das Licht an den Spitzen hängen, mal geht es tiefer. In jedem Bild anders, fleckig und so viele mm
        var fuzz: Float = 0
        /// So viel weiter weg glaubt ARKit das Gesicht, als Anteil
        var off: Float = 0
        /// Wackeln der Lage: Grad und mm
        var turn: Float = 0, shift: Float = 0
        /// So liegt das Bild gegenüber dem Netz, siehe `HeadLens.flipped`
        var way = 0
    }

    /// Ein Tiefenbild von diesem Kopf in dieser Lage
    static func shot(_ m: HeadMap, _ pose: HeadPose, _ lens: HeadLens, _ f: Fault = Fault(), seed: UInt64 = 1, time: Float = 0, hop: Int = 2) -> HeadShot {
        let W = lens.width, H = lens.height, cols = HeadMap.cols / hop, rows = HeadMap.rows / hop
        var d = [Float](repeating: 1.35, count: W * H), px = [Float](repeating: 0, count: rows * cols), py = px, pz = px
        for i in 0..<rows {
            for j in 0..<cols {
                let r = m.r[i * hop * HeadMap.cols + j * hop], k = i * cols + j
                guard r > 0 else { continue }
                let p = pose.out(HeadMap.point(Float(i * hop), Float(j * hop), r))
                pz[k] = -p.z
                px[k] = lens.cx + lens.fx * p.x / -p.z
                py[k] = lens.cy - lens.fy * p.y / -p.z
            }
        }
        d.withUnsafeMutableBufferPointer { d in
            func fill(_ a: Int, _ b: Int, _ c: Int) {
                let ax = px[a], ay = py[a], bx = px[b], by = py[b], cx = px[c], cy = py[c], area = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
                // Von hinten sieht die Kamera nichts
                guard area < -0.0001 else { return }
                let x0 = max(0, Int(min(ax, bx, cx).rounded(.up))), x1 = min(W - 1, Int(max(ax, bx, cx))), y0 = max(0, Int(min(ay, by, cy).rounded(.up))), y1 = min(H - 1, Int(max(ay, by, cy)))
                guard x0 <= x1, y0 <= y1 else { return }
                let ia = 1 / pz[a], ib = 1 / pz[b], ic = 1 / pz[c]
                for y in y0...y1 {
                    for x in x0...x1 {
                        let fx = Float(x), fy = Float(y)
                        let u = ((bx - fx) * (cy - fy) - (by - fy) * (cx - fx)) / area, v = ((cx - fx) * (ay - fy) - (cy - fy) * (ax - fx)) / area, w = 1 - u - v
                        guard u >= -0.0001, v >= -0.0001, w >= -0.0001 else { continue }
                        let z = 0.001 / (u * ia + v * ib + w * ic), o = y * W + x
                        if z < d[o] { d[o] = z }
                    }
                }
            }
            for i in 0..<(rows - 1) {
                for j in 0..<cols {
                    let e = (j + 1) % cols, a = i * cols + j, b = i * cols + e, c = a + cols, g = b + cols
                    guard pz[a] > 0, pz[b] > 0, pz[c] > 0, pz[g] > 0 else { continue }
                    fill(a, c, b)
                    fill(b, c, g)
                }
            }
        }
        var dice = Dice(s: seed)
        if f.noise > 0 || f.holes > 0 || f.wild > 0 {
            let clean = d, a1 = dice.next() * 6, a2 = dice.next() * 6, a3 = dice.next() * 6, q1 = 40 / Float(W)
            for y in 1..<(H - 1) {
                for x in 1..<(W - 1) {
                    let k = y * W + x, z = clean[k]
                    if z > 1.3 { continue }
                    // An Kanten hängen Punkte zwischen Kopf und Wand
                    if clean[k + 1] - z > 0.03 || clean[k - 1] - z > 0.03 { if dice.next() < 0.6 { d[k] = z + 0.25 * dice.next(); continue } }
                    let q = dice.next()
                    if q < f.holes { d[k] = q < f.holes / 2 ? 0 : .nan } else if q < f.holes + f.wild { d[k] = z + 0.08 * (dice.next() - 0.5) } else { d[k] = z + 0.001 * f.noise * (z / 0.35) * (z / 0.35) * dice.bell() }
                    if f.fuzz > 0, d[k] > 0 {
                        let u = Float(x) * q1, v = Float(y) * q1, patch = sin(u * 1.3 + a1 + 1.5 * sin(v * 0.7 + a2)) * sin(v * 1.6 + a3 + 1.2 * sin(u * 0.9 + a1))
                        if patch > 0.78 { d[k] = 0 } else { d[k] += 0.001 * f.fuzz * patch }
                    }
                }
            }
        }
        if f.way != 0 {
            let old = d
            for y in 0..<H { for x in 0..<W { d[y * W + x] = old[(f.way & 2 == 2 ? H - 1 - y : y) * W + (f.way & 1 == 1 ? W - 1 - x : x)] } }
        }
        var mesh: [P3] = []
        for i in stride(from: Int(HeadMap.row(72)), to: Int(HeadMap.row(-74)), by: 4) {
            for j in stride(from: -72, through: 72, by: 6) {
                let c = (j + HeadMap.cols) % HeadMap.cols, r = m.r[i * HeadMap.cols + c]
                if r > 0 { mesh.append(HeadMap.point(Float(i), Float(c), r)) }
            }
        }
        // ARKit liegt etwas daneben: weiter weg und leicht verdreht
        let k = Float.pi / 180 * f.turn
        var seen = pose.after(HeadPose(turn: P3(dice.bell() * k, dice.bell() * k, dice.bell() * k), t: P3(dice.bell() * f.shift, dice.bell() * f.shift, dice.bell() * f.shift)))
        seen.t = seen.t * (1 + f.off)
        return HeadShot(depth: d, lens: lens, pose: seen, mesh: mesh, time: time)
    }
}
