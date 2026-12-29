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
    /// Wie die Kamera im Raum gedreht ist. Damit geht es später auch ohne Gesicht weiter.
    var turn: HeadPose? = nil
}

/// Ein Bild von der Seite oder von hinten. Ein Gesicht ist nicht zu sehen, aber das iPhone weiß, wie es gedreht ist.
struct HeadBlind {
    var depth: [Float]
    var lens: HeadLens
    var turn: HeadPose
    var time: Float

    /// Halb so groß, dafür ruhig: Haare schlucken viel vom Licht der Kamera, deshalb fehlen dort Punkte, und der Rest zittert.
    /// Je Stelle zählt die Mitte der Nachbarn und was in ihrer Nähe liegt.
    var calm: HeadBlind {
        let W = lens.width, w = W / 2, h = lens.height / 2
        guard w > 8, h > 8, depth.count == W * lens.height else { return self }
        var out = [Float](repeating: 0, count: w * h), near = [Float](repeating: 0, count: 18)
        depth.withUnsafeBufferPointer { d in
            for y in 1..<(h - 1) {
                for x in 1..<(w - 1) {
                    var n = 0
                    // Jeder zweite Punkt aus sechs mal sechs
                    for b in -2...3 {
                        let line = (2 * y + b) * W + 2 * x
                        for a in stride(from: b & 1 == 0 ? -2 : -1, through: 3, by: 2) {
                            let z = d[line + a]
                            guard z > 0.13, z < 1 else { continue }
                            var k = n
                            while k > 0, near[k - 1] > z { near[k] = near[k - 1]; k -= 1 }
                            near[k] = z
                            n += 1
                        }
                    }
                    guard n >= 5 else { continue }
                    let mid = near[n / 2]
                    var s: Float = 0, c: Float = 0
                    for k in 0..<n where abs(near[k] - mid) < 0.012 { s += near[k]; c += 1 }
                    out[y * w + x] = s / c
                }
            }
        }
        let l = HeadLens(fx: lens.fx / 2, fy: lens.fy / 2, cx: (lens.cx - 0.5) / 2, cy: (lens.cy - 0.5) / 2, width: w, height: h)
        return HeadBlind(depth: out, lens: l, turn: turn, time: time)
    }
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
    /// Ab diesem Gewicht gilt eine Stelle als gesehen
    static let enough: Float = 0.45

    /// way: So lag das Bild beim letzten Scan, dann stimmt es meistens von Anfang an
    init(way: Int = 0) { self.way = (0..<4).contains(way) ? way : 0 }

    private func reset() {
        for k in 0..<HeadMap.count { r[k] = 0; w[k] = 0; born[k] = 0; other[k] = 0; doubt[k] = 0 }
        (shots, last, lately, home, hind) = (0, nil, nil, nil, nil)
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
        var list = cut(s.depth, s.lens, pose)
        guard list.count > 1500 else { return .lost }
        if shots >= 2 {
            let move = settle(list)
            for i in list.indices { list[i].p = move.out(list[i].p) }
            pose = pose.after(move.inverse)
        }
        (last, lately) = (pose, s.turn)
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
    /// loose: Beim Drehen auf der Stelle wandert der Kopf, deshalb gilt ringsum mehr
    private func cut(_ depth: [Float], _ lens: HeadLens, _ pose: HeadPose, loose: Bool = false) -> [Bit] {
        let lens = lens.flipped(way), W = lens.width, H = lens.height, mid = pose.out(P3(0, 5, HeadMap.axis))
        guard let q = lens.spot(mid) else { return [] }
        let far = -mid.z, room: Float = loose ? 260 : 185, rx = abs(lens.fx) * room / far, ry = abs(lens.fy) * room / far
        let u0 = max(2, Int(q.u - rx)), u1 = min(W - 3, Int(q.u + rx)), v0 = max(2, Int(q.v - ry)), v1 = min(H - 3, Int(q.v + ry))
        guard u0 < u1, v0 < v1 else { return [] }
        // Nah dran gibt es mehr Punkte als Stellen auf der Karte
        let hop = (u1 - u0) * (v1 - v0) > 190_000 ? 2 : 1
        var out: [Bit] = []
        out.reserveCapacity(60_000)
        depth.withUnsafeBufferPointer { d in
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
                    let wide: Float = loose ? 52_900 : p.y < -92 ? 13_924 : 25_600
                    guard p.y < HeadMap.top - 2, p.y > -142, flat < wide, loose || flat > 100 else { continue }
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
            if d.t.size < 0.01, abs(d.x.y) + abs(d.x.z) + abs(d.y.z) < 0.0002 { break }
        }
        // Mehr als das ist kein Zittern, sondern ein falsches Bild
        return pose.t.size < 60 ? pose : HeadPose()
    }

    // MARK: Einmal im Kreis

    /// Ein Bild beim Drehen. Die Punkte liegen so, als hätte sich der Kopf seit dem Anfang nicht bewegt.
    private struct Turned { var list: [Bit], t: Float }
    /// Bilder, auf denen ein Gesicht zu sehen war: So liegt der Kopf gegenüber dem Anfang
    private struct Known { var at: HeadPose, t: Float }
    private var home: (pose: HeadPose, turn: HeadPose, up: P3)?
    private var turned: [Turned] = [], known: [Known] = []
    /// Alles, was von vorn da war, bevor es losging
    private var front: ([Float], [Float])?
    /// Lage vom letzten Bild mit Gesicht, und wie das iPhone dabei stand
    private var last: HeadPose?, lately: HeadPose?

    /// Das iPhone steht, und jetzt dreht sich der ganze Mensch. Los geht es mit dem letzten Bild von vorn.
    @discardableResult func beginTurn() -> Bool {
        guard shots > 2, let pose = last, let turn = lately else { return false }
        sure = true
        home = (pose, turn, pose.inverse.turned(turn.inverse.turned(P3(0, 1, 0))).unit)
        front = (r, w)
        (turned, known) = ([], [])
        return true
    }

    /// Falsch herum oder abgebrochen: noch einmal von vorn
    func dropTurn() { (turned, known, home) = ([], [], nil) }

    /// Wie der Kopf am Anfang lag, in der Kamera von jetzt. Das iPhone darf also ein wenig wackeln.
    private func still(_ turn: HeadPose) -> HeadPose? { home.map { turn.inverse.after($0.turn).after($0.pose) } }

    /// Ein Bild mit Gesicht, während du dich drehst
    func turnSeen(_ s: HeadShot) -> Result {
        let got = add(s)
        if got == .added, let turn = s.turn, let was = still(turn), let now = last { known.append(Known(at: was.inverse.after(now), t: s.time)) }
        return got
    }

    /// Ein Bild von der Seite oder von hinten
    func turnBlind(_ raw: HeadBlind) -> Bool {
        guard let was = still(raw.turn) else { return false }
        let s = raw.lens.width > 400 ? raw.calm : raw
        var list = cut(s.depth, s.lens, was, loose: true)
        guard list.count > 1200 else { return false }
        if list.count > 14_000 { let hop = Float(list.count) / 14_000; list = (0..<14_000).map { list[Int(Float($0) * hop)] } }
        turned.append(Turned(list: list, t: s.time))
        // Wer sich sehr langsam dreht, liefert mehr, als nötig ist
        if turned.count > 150 { turned = turned.enumerated().filter { $0.offset % 2 == 0 }.map(\.element) }
        return true
    }

    /// Wie weit sich ein Kopf in dieser Lage um die Senkrechte gedreht hat, in Bogenmaß
    private static func angle(_ p: HeadPose, _ up: P3) -> Float {
        let s = p.x.cross(P3(1, 0, 0)) + p.y.cross(P3(0, 1, 0)) + p.z.cross(P3(0, 0, 1)), c = p.x.x + p.y.y + p.z.z
        return -2 * atan2(s.dot(up) / 2, 1 + c)
    }

    /// Setzt die Bilder vom Drehen zusammen. false: Es passt nicht sauber zusammen, dann bleibt es bei dem, was von vorn da ist.
    func closeTurn() -> Bool {
        guard let home, let front, turned.count > 14, known.count > 3 else { dropTurn(); return false }
        let up = home.up, mid = P3(0, 5, HeadMap.axis)
        let first = turned[0].t, final = turned[turned.count - 1].t
        let ahead = known.filter { $0.t < first + 0.05 }, after = known.filter { $0.t > final - 0.05 }
        guard let a = ahead.last, let z = after.first else { dropTurn(); return false }
        // In welche Richtung es ging, und wie schnell zuletzt
        let from = Self.angle(a.at, up), to0 = Self.angle(z.at, up), sign: Float = from >= 0 ? 1 : -1
        guard abs(from) > 0.25, to0 * sign < 0.2 else { dropTurn(); return false }
        let to = to0 + sign * 2 * .pi
        func spun(_ phi: Float) -> HeadPose { HeadPose(turn: up * phi, t: P3(0, 0, 0)) }
        /// Drehung und Versatz der Mitte
        func pose(_ phi: Float, _ off: P3, _ tilt: HeadPose) -> HeadPose {
            var p = spun(phi).after(tilt)
            p.t = mid + off - p.turned(mid)
            return p
        }
        func parts(_ p: HeadPose, _ phi: Float) -> (off: P3, tilt: HeadPose) {
            var q = spun(-phi).after(p)
            q.t = P3(0, 0, 0)
            return (p.out(mid) - mid, q)
        }
        // Der Kopf sitzt nicht genau über der Achse, um die du dich drehst. Beim Drehen läuft seine Mitte deshalb auf einem Kreis.
        let e = Self.arm(known.map { (Self.angle($0.at, up), $0.at.out(mid) - mid) }, up)
        func circle(_ phi: Float) -> P3 { spun(phi).turned(e) - e }
        let (offA, tiltA) = parts(a.at, from), (offZ, tiltZ) = parts(z.at, to)

        // 1. Von vorn nach hinten und weiter herum, Bild für Bild
        (r, w) = front
        clean()
        let base = (r, w)
        var phi = [Float](repeating: 0, count: turned.count), off = [P3](repeating: P3(0, 0, 0), count: turned.count)
        let pace = (to - from) / max(1, z.t - a.t)
        var speed: Float = pace, at = from, slip = offA - circle(from), t = a.t
        if ahead.count > 2 { let b = ahead[max(0, ahead.count - 5)]; if a.t - b.t > 0.1 { speed = pace * max(0.4, min(2, (from - Self.angle(b.at, up)) / (a.t - b.t) / pace)) } }
        var tilts = [HeadPose](repeating: tiltA, count: turned.count)
        for k in turned.indices {
            let dt = turned[k].t - t
            // Niemand dreht sich gleichmäßig, aber im Schnitt muss es am Ende aufgehen
            let rest = (to - at) / max(0.3, z.t - t)
            speed += (rest - speed) * min(1, dt * 0.25)
            let guess = at + speed * dt, f = (turned[k].t - a.t) / max(0.1, z.t - a.t), tilt = HeadPose(turn: tiltZ.after(tiltA.inverse).small * f, t: P3(0, 0, 0)).after(tiltA)
            let p = pose(guess, circle(guess) + slip, tilt), fit = lay(turned[k].list, p, turn: 2.6, shift: 9)
            t = turned[k].t
            if fit.good {
                let q = p.after(fit.move.inverse), now = guess + Self.angle(fit.move.inverse, up)
                if dt > 0.02 { speed += ((now - at) / dt - speed) * 0.35 }
                speed = sign * max(abs(pace) * 0.35, min(abs(pace) * 2.4, speed * sign))
                at = now
                let (o, l) = parts(q, at)
                slip = o - circle(at)
                (phi[k], off[k], tilts[k]) = (at, o, l)
                let back = q.inverse
                for b in turned[k].list { put(back.out(b.p), b.w * 0.8, b.w > 0 ? turned[k].t : 0, near: 7) }
            } else {
                at = guess
                (phi[k], off[k], tilts[k]) = (at, circle(at) + slip, tilt)
            }
        }
        // 2. Am Ende bist du wieder vorn, und wo das ist, weiß die Kamera genau. Was dann nicht aufgeht, verteilt sich dahin, wo es am unsichersten war.
        let missed = to - (at + speed * (z.t - t)), shoved = offZ - (circle(to) + slip)
        let loose = phi.map { p -> Float in let d = abs(remainder(p, 2 * .pi)); return d > 1.9 ? 1 : d > 1.4 ? 0.4 : 0.12 }, sum = loose.reduce(0, +)
        var run: Float = 0
        for k in phi.indices {
            run += loose[k]
            phi[k] += missed * run / sum
            off[k] = off[k] + shoved * (run / sum) + circle(phi[k]) - circle(phi[k] - missed * run / sum)
        }
        var poses = phi.indices.map { pose(phi[$0], off[$0], tilts[$0]) }
        // 3. Alles zusammen, und jedes Bild noch ein paarmal auf das Ganze gelegt
        func fuse() {
            (r, w) = base
            clean()
            for k in turned.indices { let back = poses[k].inverse; for b in turned[k].list { put(back.out(b.p), b.w * 0.8, turned[k].t, near: 7, keep: base.1) } }
        }
        fuse()
        for n in 0..<4 {
            let moves = turned.indices.map { k -> HeadPose in let f = lay(turned[k].list, poses[k], turn: n < 2 ? 2.4 : 1.4, shift: n < 2 ? 8 : 4); return f.good ? f.move : HeadPose() }
            for k in turned.indices {
                // Ein einzelnes Bild springt nicht aus der Reihe
                var s = P3(0, 0, 0), m = P3(0, 0, 0), g: Float = 0
                for d in -1...1 where turned.indices.contains(k + d) { let h: Float = d == 0 ? 2 : 1; s += moves[k + d].small * h; m += (moves[k + d].out(mid) - mid) * h; g += h }
                var step = HeadPose(turn: s / g, t: P3(0, 0, 0))
                step.t = mid + m / g - step.turned(mid)
                poses[k] = poses[k].after(step.inverse)
            }
            fuse()
        }
        // 4. Passt es? Sonst lieber ohne.
        var hit = 0, all = 0
        for k in turned.indices {
            let back = poses[k].inverse
            for b in stride(from: 0, to: turned[k].list.count, by: 9) {
                let at = HeadMap.place(back.out(turned[k].list[b].p)), y = Int(at.row.rounded()), x = Int(at.col.rounded()) % HeadMap.cols
                guard y >= 0, y < HeadMap.rows, x > 120, x < 360, at.r < 170 else { continue }
                all += 1
                if abs(at.r - r[y * HeadMap.cols + x]) < 7 { hit += 1 }
            }
        }
        agreed = all > 0 ? Float(hit) / Float(all) : 0
        let seen = round.reduce(0, +) / Float(Self.slices)
        (turned, known) = ([], [])
        self.home = nil
        guard agreed > 0.72, seen > 0.55 else { (r, w) = base; clean(); return false }
        hind = base.1
        return true
    }

    /// Was schon von vorn gut zu sehen war. Der Rest kommt vom Drehen und ist nur auf einen halben Zentimeter genau.
    private var hind: [Float]?

    /// Wie einig sich die Bilder vom Hinterkopf waren, 0 bis 1
    private(set) var agreed: Float = 0

    private func clean() { for k in 0..<HeadMap.count { other[k] = 0; doubt[k] = 0 } }

    /// Von der Drehachse zur Mitte vom Kopf. Meistens sitzt er ein paar Zentimeter davor.
    private static func arm(_ list: [(phi: Float, off: P3)], _ up: P3) -> P3 {
        // Gesucht ist e mit off = (Drehung − 1) · e, waagerecht
        var a = P3(0, 0, 1) - up * up.z
        a = a.unit
        let b = up.cross(a)
        var aa: Float = 0.6, ab: Float = 0, bb: Float = 0.6, ya: Float = 0.6 * 45, yb: Float = 0
        for l in list {
            let q = HeadPose(turn: up * l.phi, t: P3(0, 0, 0)), u = q.turned(a) - a, v = q.turned(b) - b
            aa += u.dot(u); ab += u.dot(v); bb += v.dot(v); ya += u.dot(l.off); yb += v.dot(l.off)
        }
        let det = aa * bb - ab * ab
        guard abs(det) > 1e-4 else { return a * 45 }
        let e = a * ((ya * bb - yb * ab) / det) + b * ((yb * aa - ya * ab) / det)
        return e.size < 220 ? e : e.unit * 220
    }

    private struct Fit {
        var move = HeadPose(), hits = 0, all = 0, rest: Float = 99
        var good: Bool { all >= 260 && hits * 100 >= all * 55 && rest < 4.5 }
    }

    /// Legt ein Bild auf das, was schon da ist. p: So liegt der Kopf vermutlich. move: So weit rücken die Punkte am Kopf noch.
    private func lay(_ list: [Bit], _ p: HeadPose, turn: Double, shift: Double) -> Fit {
        var f = Fit()
        let back = p.inverse, mid = P3(0, 5, HeadMap.axis), hop = max(1, list.count / 3000)
        for n in 0..<14 {
            var s = HeadMap.Solver(turn: turn, shift: shift), e2: Float = 0
            let gate: Float = n < 3 ? 22 : n < 6 ? 14 : 9, soft = gate * gate * 0.16, now = f.move.after(back)
            (f.hits, f.all) = (0, 0)
            for i in stride(from: n % hop, to: list.count, by: hop) {
                let q = now.out(list[i].p), at = HeadMap.place(q), y = Int(at.row.rounded()), x = Int(at.col.rounded()) % HeadMap.cols
                guard y >= 2, y < HeadMap.rows - 2, at.r > 10, at.r < (q.y < -92 ? 118 : 165) else { continue }
                let k = y * HeadMap.cols + x
                guard w[k] > 0.8, let m = normal(y, x) else { continue }
                f.all += 1
                let e = (q - HeadMap.point(Float(y), Float(x), r[k])).dot(m)
                guard abs(e) < gate else { continue }
                s.add(q, m, e, list[i].w / (1 + e * e / soft))
                f.hits += 1
                e2 += abs(e)
            }
            f.rest = f.hits > 0 ? e2 / Float(f.hits) : 99
            guard f.all >= 200, let d = s.solve(off: f.move.small, gone: f.move.out(mid) - mid) else { break }
            f.move = d.after(f.move)
            if n > 7, d.t.size < 0.03, d.small.size < 0.0004 { break }
        }
        return f
    }

    /// Wie viel vom Hinterkopf schon da ist, in Stücken von 6 Grad, von der einen Seite hinten herum zur anderen
    static let slices = 28
    var round: [Float] {
        (0..<Self.slices).map { n in
            var got = 0, all = 0
            for i in stride(from: Int(HeadMap.row(92)), through: Int(HeadMap.row(-36)), by: 3) {
                for j in stride(from: 128 + n * 8, to: 136 + n * 8, by: 2) { all += 1; if w[i * HeadMap.cols + j] >= Self.enough { got += 1 } }
            }
            return Float(got) / Float(all)
        }
    }

    private func normal(_ i: Int, _ j: Int) -> P3? {
        let c = HeadMap.cols, k = i * c, a = k + (j + c - 2) % c, b = k + (j + 2) % c, u = (i - 2) * c + j, d = (i + 2) * c + j
        guard w[a] > 0, w[b] > 0, w[u] > 0, w[d] > 0 else { return nil }
        let ra = (r[b] - r[a]) / (4 * HeadMap.turn), ry = (r[u] - r[d]) / (4 * HeadMap.step), o = HeadMap.out(j), q = ra / max(1, r[k + j])
        return P3(o.x - q * o.z, -ry, o.z + q * o.x).unit
    }

    /// Je Stelle gilt, was die meisten Bilder sagen. Einzelne Ausreißer ändern nichts, und liegt der erste daneben, setzt sich die Mehrheit durch.
    /// near: So weit dürfen zwei Bilder auseinanderliegen und trotzdem dasselbe meinen. Bei Haaren ist das mehr als bei Haut.
    private func put(_ p: P3, _ q: Float, _ t: Float, near: Float = 4, keep: [Float]? = nil) {
        let at = HeadMap.place(p), y = Int(at.row.rounded()), x = Int(at.col.rounded()) % HeadMap.cols
        guard y >= 0, y < HeadMap.rows, at.r < (p.y < -92 ? 118 : 172) else { return }
        let k = y * HeadMap.cols + x, v = at.r
        // Was von vorn schon gut gemessen ist, verwischt ein Bild von der Seite nur
        if let keep, keep[k] >= 3 { return }
        if w[k] == 0 {
            (r[k], w[k]) = (v, q)
        } else if abs(v - r[k]) < near {
            r[k] += (v - r[k]) * q / (w[k] + q)
            w[k] = min(50, w[k] + q)
        } else if doubt[k] > 0, abs(v - other[k]) < near {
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
        // Zu ungenau, um daran Veränderungen zu messen
        if let hind { for k in 0..<HeadMap.count where hind[k] < 0.8 && m.seen[k] > 0 { m.seen[k] = min(0.28, m.seen[k]) } }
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
