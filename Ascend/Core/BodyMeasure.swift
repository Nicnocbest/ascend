import Foundation

struct Joints {
    var eyes: Pt?
    var shoulderL: Pt?
    var shoulderR: Pt?
    var elbowL: Pt?
    var elbowR: Pt?
    var hipL: Pt?
    var hipR: Pt?
    var ankleL: Pt?
    var ankleR: Pt?

    static func mid(_ a: Pt?, _ b: Pt?) -> Pt? {
        switch (a, b) {
        case let (a?, b?): return Pt(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        case let (a?, nil): return a
        case let (nil, b?): return b
        default: return nil
        }
    }
    var shoulders: Pt? { Joints.mid(shoulderL, shoulderR) }
    var hips: Pt? { Joints.mid(hipL, hipR) }
    var ankles: Pt? { Joints.mid(ankleL, ankleR) }
}

/// Misst Breiten im Umriss. Die Körpergröße ist der Maßstab.
enum BodyMeasure {
    /// Anteil der Körpergröße zwischen Augen und Knöcheln (Drillis und Contini)
    static let eyeToAnkle = 0.897

    /// Pixel pro cm
    static func scale(_ j: Joints, height: Double) -> Double? {
        guard let e = j.eyes, let a = j.ankles, height > 100 else { return nil }
        let px = a.y - e.y
        return px > 80 ? px / (height * eyeToAnkle) : nil
    }

    /// Zusammenhängendes Stück der Zeile, das x enthält
    static func run(_ m: Mask, y: Int, x: Double) -> (Double, Double)? {
        var c = Int(x.rounded())
        guard y >= 0, y < m.h else { return nil }
        if !m.on(c, y) {
            guard let near = (1...max(2, m.w / 60)).lazy.flatMap({ [c - $0, c + $0] }).first(where: { m.on($0, y) }) else { return nil }
            c = near
        }
        var l = c, r = c
        while m.on(l - 1, y) { l -= 1 }
        while m.on(r + 1, y) { r += 1 }
        return (Double(l), Double(r + 1))
    }

    /// Wie weit man von p in Richtung d kommt, bevor der Umriss endet
    static func reach(_ m: Mask, _ p: Pt, _ d: Pt, limit: Double) -> Double? {
        guard m.on(Int(p.x), Int(p.y)) else { return nil }
        var t = 0.0
        while t < limit {
            t += 0.5
            let q = p + d * t
            if !m.on(Int(q.x), Int(q.y)) { return t - 0.25 }
        }
        return nil
    }

    /// Kommt neben dem Rumpf erst eine Lücke und dann ein Arm?
    private static func armBeside(_ m: Mask, _ y: Int, _ x: Int, _ dir: Int, _ s: Double) -> Bool {
        var q = x, gap = 0, arm = 0
        while abs(q - x) < Int(30 * s), q >= 0, q < m.w {
            if m.on(q, y) { arm += 1; if Double(arm) >= 3 * s { return Double(gap) >= 0.4 * s } } else if arm == 0 { gap += 1 } else { return false }
            q += dir
        }
        return false
    }

    static func front(_ m: Mask, _ j: Joints, height: Double) -> BodyMetrics? {
        guard let s = scale(j, height: height), let sh = j.shoulders, let hip = j.hips else { return nil }
        let unit = s * height // Körpergröße in Pixeln
        var out = BodyMetrics()

        // Schultern: Zeilen knapp unter dem Gelenk, ohne den Anteil der abgespreizten Arme
        func lean(_ a: Pt?, _ b: Pt?) -> Double {
            guard let a, let b, b.y - a.y > 4 else { return 0 }
            return min(0.9, abs(b.x - a.x) / (b.y - a.y))
        }
        let spread = lean(j.shoulderL, j.elbowL) + lean(j.shoulderR, j.elbowR)
        var widths: [Double] = []
        for f in stride(from: 0.010, through: 0.030, by: 0.004) {
            let dy = f * unit
            if let r = run(m, y: Int(sh.y + dy), x: sh.x) { widths.append((r.1 - r.0 - dy * spread) / s) }
        }
        if let w = HealthBaseline.median(widths), w > 25, w < 70 { out.shoulders = w }

        // Brust: Rumpf in Achselhöhe. Zählt nur, wo auf beiden Seiten Luft zwischen Arm und Rumpf ist,
        // sonst würde der Arm mitgemessen.
        var chest: [Double] = []
        for f in stride(from: 0.080, through: 0.180, by: 0.004) where chest.count < 6 {
            let y = sh.y + f * unit
            let t = (y - sh.y) / max(1, hip.y - sh.y)
            guard let r = run(m, y: Int(y), x: sh.x + (hip.x - sh.x) * t) else { continue }
            let w = (r.1 - r.0) / s
            if w > 18, w < 50, armBeside(m, Int(y), Int(r.0) - 1, -1, s), armBeside(m, Int(y), Int(r.1), 1, s) { chest.append(w) }
        }
        if chest.count >= 3 { out.chest = HealthBaseline.median(chest) }

        // Oberarm: quer zur Achse Schulter–Ellbogen
        var arms: [Double] = []
        for (a, b) in [(j.shoulderL, j.elbowL), (j.shoulderR, j.elbowR)] {
            guard let a, let b else { continue }
            let d = b - a
            guard d.length > 0.08 * unit else { continue }
            let n = Pt(x: -d.y / d.length, y: d.x / d.length)
            for t in stride(from: 0.50, through: 0.70, by: 0.05) {
                let p = a + d * t
                if let u = reach(m, p, n, limit: 0.06 * unit), let v = reach(m, p, n * -1, limit: 0.06 * unit) { arms.append((u + v) / s) }
            }
        }
        if arms.count >= 3, let a = HealthBaseline.median(arms), a > 4, a < 20 { out.arm = a }
        return out.shoulders == nil && out.arm == nil ? nil : out
    }

    /// Brusttiefe von der Seite
    static func side(_ m: Mask, _ j: Joints, height: Double) -> Double? {
        guard let s = scale(j, height: height), let sh = j.shoulders, let hip = j.hips else { return nil }
        let unit = s * height
        var depth: [Double] = []
        for f in stride(from: 0.080, through: 0.130, by: 0.005) {
            let y = sh.y + f * unit
            let t = (y - sh.y) / max(1, hip.y - sh.y)
            if let r = run(m, y: Int(y), x: sh.x + (hip.x - sh.x) * t) { depth.append((r.1 - r.0) / s) }
        }
        guard let d = HealthBaseline.median(depth), d > 10, d < 45 else { return nil }
        return d
    }

    /// Mehrere Bilder kurz hintereinander: Mittelwert und Streuung
    static func combine(_ v: [BodyMetrics]) -> (BodyMetrics, Double)? {
        guard !v.isEmpty else { return nil }
        func mid(_ k: KeyPath<BodyMetrics, Double?>) -> Double? { HealthBaseline.median(v.compactMap { $0[keyPath: k] }) }
        let m = BodyMetrics(shoulders: mid(\.shoulders), chest: mid(\.chest), chestDepth: mid(\.chestDepth), arm: mid(\.arm))
        let s = v.compactMap(\.shoulders)
        let spread = s.count > 1 ? ((s.max() ?? 0) - (s.min() ?? 0)) / 2 : 0
        return (m, spread)
    }

    /// Unterschied zweier Scans, mit ehrlicher Unsicherheit
    static func change(_ a: BodyEntry, _ b: BodyEntry, _ k: KeyPath<BodyMetrics, Double?>) -> (cm: Double, sure: Bool)? {
        guard let x = a.metrics[keyPath: k], let y = b.metrics[keyPath: k] else { return nil }
        let limit = max(1.0, (a.spread * a.spread + b.spread * b.spread).squareRoot())
        return (y - x, abs(y - x) >= limit)
    }

    // MARK: Umriss

    /// Größtes zusammenhängendes Stück
    static func largest(_ m: Mask) -> Mask {
        var label = [Int32](repeating: 0, count: m.w * m.h)
        var best: Int32 = 0, bestCount = 0, next: Int32 = 0
        var stack: [Int] = []
        for start in 0..<(m.w * m.h) where m.px[start] > 127 && label[start] == 0 {
            next += 1
            var count = 0
            stack.append(start); label[start] = next
            while let i = stack.popLast() {
                count += 1
                let x = i % m.w, y = i / m.w
                for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                    let nx = x + dx, ny = y + dy
                    guard m.on(nx, ny) else { continue }
                    let k = ny * m.w + nx
                    if label[k] == 0 { label[k] = next; stack.append(k) }
                }
            }
            if count > bestCount { bestCount = count; best = next }
        }
        var out = Mask(w: m.w, h: m.h, px: [UInt8](repeating: 0, count: m.w * m.h))
        if best > 0 { for i in label.indices where label[i] == best { out.px[i] = 255 } }
        return out
    }

    /// Randverfolgung im Uhrzeigersinn (Moore)
    static func trace(_ m: Mask) -> [Pt] {
        guard let first = m.px.firstIndex(where: { $0 > 127 }) else { return [] }
        let start = (x: first % m.w, y: first / m.w)
        let ring = [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)]
        var p = start, dir = 6, out: [Pt] = []
        for _ in 0..<(4 * (m.w + m.h) * 4) {
            out.append(Pt(x: Double(p.x) + 0.5, y: Double(p.y) + 0.5))
            var moved = false
            for k in 0..<8 {
                let d = (dir + 6 + k) % 8
                if m.on(p.x + ring[d].0, p.y + ring[d].1) {
                    p = (p.x + ring[d].0, p.y + ring[d].1)
                    dir = d
                    moved = true
                    break
                }
            }
            if !moved || (p.x == start.x && p.y == start.y) { break }
        }
        return out
    }

    /// Gleichmäßig verteilte Punkte, leicht geglättet
    static func resample(_ p: [Pt], _ n: Int) -> [Pt] {
        guard p.count > 8 else { return p }
        var smooth = p
        for i in p.indices {
            var s = Pt(x: 0, y: 0)
            for k in -2...2 { s = s + p[(i + k + p.count) % p.count] }
            smooth[i] = s * 0.2
        }
        var len = [0.0]
        for i in 0..<smooth.count { len.append(len[i] + (smooth[(i + 1) % smooth.count] - smooth[i]).length) }
        let total = len.last!
        var out: [Pt] = [], i = 0
        for k in 0..<n {
            let t = total * Double(k) / Double(n)
            while i < smooth.count - 1 && len[i + 1] < t { i += 1 }
            let seg = max(1e-6, len[i + 1] - len[i]), f = (t - len[i]) / seg
            out.append(smooth[i] + (smooth[(i + 1) % smooth.count] - smooth[i]) * f)
        }
        return out
    }

    /// Umriss in cm: x von der Körpermitte, y von den Füßen nach oben
    static func outline(_ m: Mask, _ j: Joints, height: Double, points: Int = 180) -> [Double] {
        guard let s = scale(j, height: height), let hip = j.hips, let ankle = j.ankles else { return [] }
        let ground = ankle.y + 0.039 * height * s
        var out: [Double] = []
        for p in resample(trace(largest(m)), points) {
            let x: Double = (p.x - hip.x) / s
            let y: Double = (ground - p.y) / s
            out.append((x * 10).rounded() / 10)
            out.append((y * 10).rounded() / 10)
        }
        return out
    }
}
