import Foundation

/// Das Hologramm: ein ausgedachter Kopf vor einer ausgedachten Tiefenkamera, vom ersten Bild bis zum Vergleich
func testHead() {
    guard let raw = FileManager.default.contents(atPath: "Ascend/Kopf.bin"), let neutral = HeadMap(raw) else { check(false, "Kopf.bin fehlt"); return }
    check(neutral.r.filter { $0 > 0 }.count > 85_000 && neutral.seen.allSatisfy { $0 == 0 }, "Neutraler Kopf ist da und gilt als nicht gemessen")

    // Drehen und zurück
    let pose = HeadPose(yaw: 33, pitch: -12, roll: 7, t: P3(4, -20, -350)), p = P3(12, 40, 55)
    check((pose.back(pose.out(p)) - p).size < 0.001 && (pose.inverse.out(pose.out(p)) - p).size < 0.001, "Lage hin und zurück")
    let both = pose.after(HeadPose(turn: P3(0.1, 0.2, -0.1), t: P3(1, 2, 3)))
    check((both.out(p) - pose.out(HeadPose(turn: P3(0.1, 0.2, -0.1), t: P3(1, 2, 3)).out(p))).size < 0.001, "Zwei Lagen hintereinander")
    check(HeadPose(yaw: 30).z.x > 0.49 && HeadPose(yaw: 0, pitch: 20).z.y < -0.33, "Plus dreht zu x und nach unten")
    let at = HeadMap.place(HeadMap.point(50.5, 77.25, 91))
    check(abs(at.row - 50.5) < 0.01 && abs(at.col - 77.25) < 0.01 && abs(at.r - 91) < 0.01, "Karte hin und zurück")

    // Datei
    let who = HeadPlay.person(neutral)
    guard let again = HeadMap(who.file()) else { check(false, "Datei lesbar"); return }
    check(zip(again.r, who.r).allSatisfy { abs($0 - $1) < 0.01 } && again.seen == who.seen, "Speichern und laden")
    check(who.file().count == 10 + 3 * HeadMap.count && HeadMap(neutral.file(plain: true)) == neutral, "Größe der Datei")
    check(HeadMap(Data()) == nil && HeadMap(Data("quatsch".utf8)) == nil && HeadMap(who.file().dropLast()) == nil && HeadMap(Data(repeating: 7, count: 300_000)) == nil, "Kaputte Dateien fallen auf")
    var newer = who.file()
    newer[4] = 9
    check(HeadMap(newer) == nil, "Eine spätere Fassung auch")

    // Verschieben und wieder draufpassen
    let shove = HeadPose(turn: P3(0.05, -0.07, 0.04), t: P3(6, -9, 5)), moved = who.moved(shove), home = moved.fit(to: who, rounds: 20, HeadMap.bone).after(shove)
    check(home.t.size < 1.2 && abs(home.x.y) + abs(home.x.z) + abs(home.y.z) < 0.02, "Findet zurück: \(home.t.size) mm")

    // Scannen, klein und mit wenigen Bildern, damit es schnell geht
    func scan(_ m: HeadMap, _ f: HeadPlay.Fault, onto: HeadMap? = nil, seed: UInt64 = 3) -> (HeadMap, HeadBuilder) {
        let b = HeadBuilder(), lens = HeadPlay.lens(320), q = HeadPose(yaw: 0, roll: 90)
        for (n, t) in stride(from: Float(0), to: 18.5, by: 0.72).enumerated() {
            let v = HeadPlay.turn(t), up = HeadPose(yaw: v.yaw, pitch: v.pitch, t: P3(5 * sin(t), 4 * cos(t), -330)), s = HeadPose(x: q.turned(up.x), y: q.turned(up.y), z: q.turned(up.z), t: q.turned(up.t))
            _ = b.add(HeadPlay.shot(m, s, lens, f, seed: seed &+ UInt64(n) &* 31, time: t, hop: 3))
        }
        return (b.finish(neutral, onto: onto), b)
    }
    /// Mittlerer Abstand von der echten Form, quer zur Fläche, nur wo gemessen wurde
    func off(_ m: HeadMap, _ real: HeadMap, _ part: (Float, Float) -> Bool) -> Float {
        let on = m.moved(m.fit(to: real, rounds: 20) { y, s in y > -80 && y < 90 && abs(s) < 95 })
        var s: Float = 0, n: Float = 0
        for i in stride(from: 0, to: HeadMap.rows, by: 2) {
            for j in stride(from: 0, to: HeadMap.cols, by: 3) {
                let k = i * HeadMap.cols + j, side = Float(j <= HeadMap.cols / 2 ? j : j - HeadMap.cols) * 360 / Float(HeadMap.cols)
                guard on.r[k] > 0, on.seen[k] > 0.3, real.r[k] > 0, part(HeadMap.height(Float(i)), side), let u = real.normal(i, j) else { continue }
                s += abs(on.r[k] - real.r[k]) * u.dot(HeadMap.out(j))
                n += 1
            }
        }
        return n > 500 ? s / n : 99
    }
    let hard = HeadPlay.Fault(noise: 0.9, holes: 0.05, wild: 0.03, off: 0.085, turn: 0.7, shift: 2)
    let (first, builder) = scan(who, hard)
    let face = off(first, who) { y, s in y > -75 && y < 70 && abs(s) < 60 }, sides = off(first, who) { y, s in y > -60 && y < 60 && abs(s) >= 60 && abs(s) < 98 }
    check(face < 0.6, "Gesicht auf \(face) mm genau, trotz Rauschen, Löchern und 3 cm Versatz")
    check(sides < 1, "Seiten auf \(sides) mm genau")
    check(builder.share(.face) > 0.95 && builder.share(.left) > 0.6 && builder.share(.right) > 0.6 && builder.share(.under) > 0.4, "Alles gesehen: \(builder.share(.left)) \(builder.share(.right)) \(builder.share(.under))")
    check(zip(first.r, neutral.r).filter { $1 > 0 && $0 <= 0 }.count < 900, "Der Rest ist ergänzt")
    let share = Float(first.seen.filter { $0 > 0.3 }.count) / Float(HeadMap.count)
    check(share > 0.33 && share < 0.65, "Gemessen und ergänzt bleibt getrennt: \(share)")

    // Ergänzt wird mit Haaren, nicht mit einer Glatze. Und was gemessen ist, bleibt dabei unberührt.
    func hind(_ m: HeadMap) -> Float {
        var s: Float = 0, n: Float = 0
        for i in stride(from: Int(HeadMap.row(80)), to: Int(HeadMap.row(10)), by: 4) { for j in stride(from: 180, to: 300, by: 6) { s += m.r[i * HeadMap.cols + j]; n += 1 } }
        return s / n
    }
    let bald = hind(neutral), hairy = hind(first), real = hind(who)
    check(hairy > bald + 5 && abs(hairy - real) < 8, "Hinten sind Haare: \(hairy), ohne \(bald), echt \(real)")
    let redone = first.refilled(neutral)
    let stirred = zip(zip(redone.r, first.r), first.seen).filter { $1 > 0.03 && abs($0.0 - $0.1) > 1 }.count, known = first.seen.filter { $0 > 0.03 }.count
    check(stirred * 60 < known && zip(redone.seen, first.seen).allSatisfy { abs($0 - $1) < 0.02 }, "Neu ergänzen lässt Gemessenes in Ruhe, nur am Rand wird es weich: \(stirred) von \(known)")
    check(neutral.refilled(neutral) == neutral && first.behind < 0.2, "Ohne Messung bleibt es, wie es ist: \(first.behind)")
    check(HeadMap.hair(-70, 170) == 0 && HeadMap.hair(20, 0) == 0 && HeadMap.hair(100, 20) > 15 && HeadMap.hair(60, 180) > HeadMap.hair(-20, 180), "Haare wachsen da, wo welche hingehören")

    // Danach steht das iPhone, und der Mensch dreht sich einmal im Kreis. Von der Seite und von hinten gibt es kein Gesicht, nur Tiefe.
    let lens2 = HeadPlay.lens(320), wide = HeadPlay.lens(640), base = { () -> HeadPose in let q = HeadPose(yaw: 0, roll: 90), up = HeadPose(yaw: 0, t: P3(0, 0, -330)); return HeadPose(x: q.turned(up.x), y: q.turned(up.y), z: q.turned(up.z), t: q.turned(up.t)) }()
    // Hochkant hingestellt und leicht nach hinten gelehnt
    let cam = HeadPose(yaw: 0, pitch: 12).after(HeadPose(yaw: 0, roll: -90))
    func spun(_ head: HeadMap, fuzz: Float, sway: Float, other: Bool = false, cut: Float = 99) -> (map: HeadMap, good: Bool, b: HeadBuilder) {
        let b = HeadBuilder()
        for (n, t) in stride(from: Float(0), to: 18.5, by: 0.95).enumerated() {
            let v = HeadPlay.turn(t)
            var s = HeadPlay.shot(head, cam.inverse.after(HeadPose(yaw: v.yaw, pitch: v.pitch, t: P3(0, 0, -330))), lens2, hard, seed: 5 &+ UInt64(n), time: t, hop: 3)
            s.turn = cam
            _ = b.add(s)
        }
        var f = HeadPlay.Fault(noise: 2, holes: 0.3, wild: 0.05), on = false
        f.fuzz = fuzz
        for (n, t) in stride(from: Float(0), to: min(cut, 18.6), by: 0.22).enumerated() {
            var p = HeadPlay.spin(t, sway: sway)
            if other { let q = p; p = HeadPose(x: P3(q.x.x, -q.x.y, -q.x.z), y: P3(-q.y.x, q.y.y, q.y.z), z: P3(-q.z.x, q.z.y, q.z.z), t: P3(-q.t.x, q.t.y, q.t.z)) }
            let face = abs(remainder(HeadPlay.circle(t), 360)) < SpinGuide.away
            var s = HeadPlay.shot(head, cam.inverse.after(p), face ? lens2 : wide, face ? hard : f, seed: 300 &+ UInt64(n), time: 30 + t, hop: 3)
            s.turn = cam
            if !face { _ = b.turnBlind(HeadBlind(depth: s.depth, lens: wide, turn: cam, time: 30 + t)) } else if on { _ = b.turnSeen(s) } else { _ = b.add(s); on = b.beginTurn() }
        }
        let good = b.closeTurn()
        return (b.finish(neutral), good, b)
    }
    let mop = HeadPlay.mop(neutral)
    /// Mittlerer Abstand am Hinterkopf, auch da, wo nicht genau genug für einen Vergleich gemessen wurde
    func rear(_ m: HeadMap) -> Float {
        let on = m.moved(m.fit(to: mop, rounds: 20) { y, s in y > -70 && y < 30 && abs(s) < 60 })
        var s: Float = 0, n: Float = 0
        for i in stride(from: Int(HeadMap.row(110)), to: Int(HeadMap.row(-40)), by: 3) { for j in stride(from: 134, to: 346, by: 4) { let k = i * HeadMap.cols + j; if on.r[k] > 0, mop.r[k] > 0 { s += abs(on.r[k] - mop.r[k]); n += 1 } } }
        return n > 300 ? s / n : 99
    }
    let left = spun(mop, fuzz: 6, sway: 1), right = spun(mop, fuzz: 0, sway: 0.5, other: true)
    for (name, s) in [("linksrum", left), ("rechtsrum", right)] {
        let face = off(s.map, mop) { y, s in y > -75 && y < 30 && abs(s) < 60 }
        check(s.good && s.b.agreed > 0.8 && s.map.behind > 0.85, "\(name): Der Lockenkopf passt zusammen, einig \(s.b.agreed), hinten \(s.map.behind)")
        // Mit der alten Runde um den Kopf waren es 20 bis 30 mm
        check(rear(s.map) < 9, "\(name): Hinterkopf auf \(rear(s.map)) mm genau")
        check(face < 0.8, "\(name): Das Gesicht bleibt so genau: \(face) mm")
        check(s.map.seen.enumerated().allSatisfy { k, v in abs(HeadMap.degrees(k % HeadMap.cols)) < 150 || v <= 0.3 }, "Am Hinterkopf wird keine Veränderung gemessen, dafür ist er zu ungenau")
    }
    // Oben ist Platz für Locken, und der Kopf läuft rund zu
    let curly = right.map, rowsUp = (0..<HeadMap.rows).map { i in curly.r[(i * HeadMap.cols)..<((i + 1) * HeadMap.cols)].max() ?? 0 }
    let peak = rowsUp.firstIndex { $0 > 0 } ?? 0
    check(HeadMap.height(Float(peak)) > 170 && HeadMap.height(Float(peak)) < 195 && rowsUp[peak] < 26, "Kein flacher Deckel: oben bei \(HeadMap.height(Float(peak))) mm, dort \(rowsUp[peak]) mm breit")
    // Nur halb herum oder ohne Bilder von hinten: Es bleibt beim Scan von vorn, und der hat Haare statt Fetzen
    let half = spun(mop, fuzz: 6, sway: 1, cut: 9)
    check(!half.good && half.map.behind < 0.35 && hind(half.map) > bald + 5, "Abgebrochen: \(half.map.behind)")
    let early = HeadBuilder()
    check(!early.beginTurn() && !early.closeTurn() && !early.turnBlind(HeadBlind(depth: [], lens: lens2, turn: HeadPose(), time: 0)), "Ohne Gesicht zuerst geht es nicht")
    // Alte Scans fangen weiter unten an und bleiben lesbar
    if let old = HeadMap(raw) { check(old.r[(24 * HeadMap.cols)...].contains { $0 > 0 } && old.r[..<(24 * HeadMap.cols)].allSatisfy { $0 == 0 } && HeadMap(old.file())?.r.count == HeadMap.count, "Früheres Format") }
    check(HeadMap(raw.dropLast(3)) == nil, "Abgeschnittene Datei")
    // Das große Bild wird erst halb so groß und dafür ruhig
    var rough = HeadPlay.shot(who, base, HeadPlay.lens(640), HeadPlay.Fault(noise: 4, holes: 0.5, wild: 0.1), seed: 9, hop: 3)
    let calm = HeadBlind(depth: rough.depth, lens: rough.lens, turn: HeadPose(), time: 0).calm, plain = HeadPlay.shot(who, base, HeadPlay.lens(640), hop: 3)
    var wrong2 = 0, there2 = 0
    for y in stride(from: 40, to: 200, by: 3) { for x in stride(from: 40, to: 280, by: 3) { let z: Float = plain.depth[2 * y * 640 + 2 * x], c: Float = calm.depth[y * 320 + x], e: Float = c - z; if z < 0.5 { there2 += 1; if c == 0 || max(e, -e) > 0.006 { wrong2 += 1 } } } }
    check(calm.lens.width == 320 && there2 > 300 && Float(wrong2) / Float(there2) < 0.09, "Ruhiges Tiefenbild: \(wrong2) von \(there2) daneben")
    rough.depth = []

    // Liegt das Bild gespiegelt, merkt er es selbst
    var turned = hard
    turned.way = 2
    let (flipped, other) = scan(who, turned, seed: 8)
    let e = off(flipped, who) { y, s in y > -75 && y < 70 && abs(s) < 60 }
    check(other.way == 2 && e < 0.7, "Gespiegeltes Bild: \(other.way), \(e) mm")

    // Steht das Bild auf dem Kopf und das Gesicht nicht in der Mitte, fällt es sofort auf, auch ohne zu drehen
    for way in 0..<4 {
        var f = hard
        f.way = way
        let b = HeadBuilder(way: way == 1 ? 0 : 1), lens = HeadPlay.lens(320), q = HeadPose(yaw: 0, roll: 90)
        for n in 0..<14 {
            let up = HeadPose(yaw: Float(n) - 6, pitch: 3, t: P3(24, 38, -330)), s = HeadPose(x: q.turned(up.x), y: q.turned(up.y), z: q.turned(up.z), t: q.turned(up.t))
            _ = b.add(HeadPlay.shot(who, s, lens, f, seed: 90 &+ UInt64(n), time: Float(n) / 15, hop: 3))
        }
        check(b.way == way && b.shots >= 6, "Bild liegt wie \(way), erkannt \(b.way) nach \(b.shots)")
    }

    // Ohne Gesicht, ohne Tiefe
    let b = HeadBuilder(), lens = HeadPlay.lens(160)
    check(b.add(HeadShot(depth: .init(repeating: 0, count: 160 * 120), lens: lens, pose: pose, mesh: [], time: 0)) == .lost && b.shots == 0, "Nichts zu sehen")
    check(b.finish(neutral).r.filter { $0 > 0 }.count > 80_000, "Ohne ein einziges Bild bleibt es der neutrale Kopf")

    // Ein Monat später: eine Beule von 4 mm auf der Wange, sonst nichts
    var bump = who
    for i in 0..<HeadMap.rows {
        for j in 0..<HeadMap.cols {
            let y = HeadMap.height(Float(i)), s = Float(j) * 0.75, d = ((y + 25) * (y + 25) + (s - 38) * (s - 38) * 2.2).squareRoot()
            if d < 26 { bump.r[i * HeadMap.cols + j] += 4.6 * (d < 16 ? 1 : (26 - d) / 10) }
        }
    }
    let (second, later) = scan(bump, hard, onto: first, seed: 40), change = HeadMap.change(first, second)
    var there: Float = 0, best = (y: Float(0), s: Float(0)), noise = 0, all = 0
    for i in 0..<HeadMap.rows {
        for j in 0..<HeadMap.cols {
            let y = HeadMap.height(Float(i)), s = Float(j <= HeadMap.cols / 2 ? j : j - HeadMap.cols) * 0.75, d = ((y + 25) * (y + 25) + (s - 38) * (s - 38) * 2.2).squareRoot(), v = change[i * HeadMap.cols + j]
            if y > -70, y < 68, abs(s) < 60 {
                if v > there { (there, best) = (v, (y, s)) }
                if d > 36 { all += 1; if HeadMap.glow(v) > 0.05 { noise += 1 } }
            }
        }
    }
    check(there > 2.6 && there < 5, "Beule gefunden: \(there) mm")
    check(abs(best.y + 25) < 16 && abs(best.s - 38) < 12, "Und zwar da, wo sie ist: \(best)")
    check(Float(noise) / Float(max(1, all)) < 0.01, "Sonst meldet er nichts: \(noise) von \(all)")
    // Hat er sich beim ersten Mal in die falsche Richtung gedreht, gilt der frühere Scan
    let wrong = later.finish(neutral, onto: second, mirrored: true), asked = later.finish(neutral, onto: second.mirrored, mirrored: false)
    check(wrong.apart(from: second) < 0.25 && wrong.mirrored.apart(from: second) > 0.3, "Bleibt richtig herum: \(wrong.apart(from: second)) gegen \(wrong.mirrored.apart(from: second))")
    check(asked.apart(from: second.mirrored) < 0.25, "Und auch anders herum: \(asked.apart(from: second.mirrored))")
    let alone = builder.finish(neutral, mirrored: true)
    check(alone.mirrored.apart(from: first) < 0.5, "Ohne früheren Scan entscheidet die erste Drehung")
    check(HeadMap.glow(1.9) == 0 && HeadMap.glow(-3.7) == 1 && HeadMap.change(who, who).allSatisfy { $0 == 0 }, "Unter zwei Millimetern bleibt es dunkel")

    // Zeichnen: Muster bleibt gleich, das Licht liegt da, wo der Kopf ist
    let grid = HoloGrid(first, every: 2, gap: 3), a = grid.form(first), z = grid.form(second), W = 240, H = 320
    check(grid.count > 12_000 && a.v.count == z.v.count, "Punkte: \(grid.count)")
    let paint = HoloPaint(), out = UnsafeMutablePointer<UInt32>.allocate(capacity: W * H)
    defer { out.deallocate() }
    func light(_ v: HoloView, _ t: Float = 0) -> (sum: Int, left: Int, warm: Int) {
        paint.draw(grid, a, v, to: z, t: t, change: grid.pick(change.map(HeadMap.glow)), into: out, W, H)
        var s = 0, l = 0, w = 0
        for y in 0..<H { for x in 0..<W { let p = out[y * W + x], r = Int(p >> 16 & 255), b = Int(p & 255); s += r; if x < W / 2 { l += r }; if r > b + 25 { w += 1 } } }
        return (s, l, w)
    }
    let view = HoloView(scale: 0.95, x: 120, y: 160, dot: 0.8), front = light(view)
    check(front.sum > 200_000 && abs(front.left * 2 - front.sum) < front.sum / 3 && front.warm == 0, "Von vorn etwa gleich hell: \(front)")
    var lit = view
    lit.scan = 20
    check(light(lit).warm > 60, "Die Scan-Linie ist warm")
    lit.scan = nil
    lit.glow = 1
    check(light(lit, 1).warm > 25, "Veränderungen leuchten")
    lit = HoloView(scale: 40, x: -5000, y: 9000, dot: 9)
    check(light(lit).sum >= 0, "Auch weit außerhalb geht nichts kaputt")

    // Beim Scannen: Es leuchtet nur, was schon da ist, und die Linie bleibt im Bild
    let room = HoloGrid(neutral.roomy, every: 2, gap: 3), live = room.live(builder)
    check(live.born.count == room.count && live.born.contains { $0 > 0 }, "Punkte vom Scan")
    check(room.live(HeadMap(), .init(repeating: 0, count: HeadMap.count)).form.v.allSatisfy { $0 == 0 }, "Am Anfang ist es dunkel")
    for y in stride(from: Float(-160), through: 180, by: 20) {
        var v = HoloView(pitch: 4, scale: 0.95, x: 120, y: 160, dot: 0.8)
        (v.scan, v.reveal, v.now) = (y, y, 5)
        paint.draw(room, live.form, v, born: live.born, into: out, W, H)
        check((0..<(W * H)).allSatisfy { let p = out[$0], a = p >> 24; return p >> 16 & 255 <= a && p >> 8 & 255 <= a && p & 255 <= a }, "Farben passen zur Deckkraft bei \(y)")
    }

    // Wie er von der Kamera aus steht: egal, wo sie ist und wie sie gehalten wird
    for (yaw, pitch) in [(Float(30), Float(0)), (-25, 0), (0, 20), (12, -15)] {
        let h = HeadPose(yaw: yaw, pitch: -pitch, t: P3(0, 0, 0)), f = HeadPose.facing(h, from: P3(0, 0, 350))
        check(abs(f.yaw - yaw) < 1.5 && abs(f.pitch - pitch) < 1.5 && abs(f.roll) < 1.5, "Blick \(yaw)/\(pitch): \(f)")
        // Dasselbe an einer anderen Stelle im Raum
        let q = HeadPose(yaw: 70, t: P3(900, -300, 200)), g = HeadPose.facing(q.after(h), from: q.out(P3(0, 0, 350)))
        check(abs(g.yaw - f.yaw) < 0.1 && abs(g.pitch - f.pitch) < 0.1 && abs(g.roll - f.roll) < 0.1, "Überall gleich")
    }
    check(abs(HeadPose.facing(HeadPose(yaw: 0, roll: 12), from: P3(0, 0, 350)).roll - 12) < 0.5, "Neigung")
    // Und so sieht das Hologramm dann auch aus: Die Nase zeigt dahin, wo der Kopf hinschaut
    check(HeadPose(yaw: 30).turned(P3(0, 0, 1)).x > 0 && HeadPose(yaw: 0, pitch: 20).turned(P3(0, 0, 1)).y < 0, "Gleiche Vorzeichen wie HoloView")

    // Ring: links leuchtet links
    let ring = ScanTick.all([1, 0, 0, 0], .second)
    check(ring.count == ScanTick.count && ring.filter { $0.light > 0.99 }.allSatisfy { sin($0.angle) < -0.6 } && ring.filter { $0.light > 0.99 }.count > 18, "Links gefüllt")
    check(ScanTick.all([1, 1, 1, 1], .done).allSatisfy { $0.light > 0.99 } && ScanTick.all([0, 0, 0, 0], .look).allSatisfy { $0.light < 0.21 } && ScanTick.all([], .look).isEmpty, "Voll und leer")

    // Wann der nächste dran ist
    check(HeadPlan.next(Day(2027, 1, 31)) == Day(2027, 2, 28) && HeadPlan.next(Day(2026, 12, 26)) == Day(2027, 1, 26) && HeadPlan.next(Day(2026, 12, 31)) == Day(2027, 1, 31), "Einen Monat später")

    // Führung durch den Scan
    var g = HeadGuide(), steps: [HeadGuide.Step] = [], t: Double = 0
    while t < 30, g.step != .done {
        let v = HeadPlay.turn(Float(t))
        if g.add(yaw: v.yaw, pitch: -v.pitch, t) { steps.append(g.step) }
        t += 0.05
    }
    check(steps == [.first, .second, .down, .up, .done], "Schritte: \(steps)")
    check(g.sign == 1 && g.share > 0.99 && t < 19, "Fertig nach \(t) s")
    // Und danach einmal im Kreis: hinstellen, drehen, wieder vorn
    func lead(_ way: (Float) -> Float, shake: (Float) -> Float = { _ in 0 }) -> (news: [SpinGuide.News], t: Float, g: SpinGuide, shares: [Float]) {
        var g = SpinGuide(), news: [SpinGuide.News] = [], shares: [Float] = [], t: Float = 0
        while t < 60, g.step != .done {
            let a = remainder(way(t), 360), n = g.add(yaw: abs(a) < 58 ? a : nil, shake: shake(t), Double(t))
            if n != .none { news.append(n) }
            shares.append(g.share)
            t += 0.05
        }
        return (news, t, g, shares)
    }
    let whole2 = lead { HeadPlay.circle($0 - 1.3) }, back2 = lead { -HeadPlay.circle($0 - 1.3) }
    check(whole2.news == [.start, .half, .done] && whole2.t > 14 && whole2.t < 21 && back2.news == whole2.news, "Einmal herum, egal wie herum: \(whole2.news) nach \(whole2.t) s")
    check(zip(whole2.shares, whole2.shares.dropFirst()).allSatisfy { $1 >= $0 - 0.03 } && whole2.g.share == 1, "Der Ring füllt sich")
    let shaky = lead({ _ in 0 }, shake: { $0 < 5 ? 20 : 0 })
    check(shaky.news == [.start] && shaky.g.step == .turn, "Erst wenn das iPhone steht, geht es los")
    let return2 = lead { t in 130 * sin(max(0, t - 2) * 0.35) }
    check(return2.news.prefix(3).contains(.wrong), "Hin und zurück ist keine Runde: \(return2.news)")
    let ghost = lead { t in t < 2 ? 0 : t < 3 ? (t - 2) * 60 : t < 5 ? 180 : t < 5.2 ? 5 : 180 }
    check(!ghost.news.contains(.done), "Ein eingebildetes Gesicht am Hinterkopf beendet nichts: \(ghost.news)")
    let glance = lead { t in 30 * sin(t) }
    check(!glance.news.contains(.done) && !glance.news.contains(.wrong), "Nur umschauen zählt nicht: \(glance.news)")
    check(ScanTick.spin(0).allSatisfy { $0.light < 0.25 || $0.angle < 0.3 } && ScanTick.spin(1).allSatisfy { $0.light > 0.99 } && ScanTick.spin(0.5).filter { $0.light > 0.9 }.count > 40 && ScanTick.spin(0.5).filter { $0.light > 0.9 }.count < 56, "Ring beim Drehen")
    var stiff = HeadGuide()
    t = 0
    while t < 60, stiff.step != .done { _ = stiff.add(yaw: -28 * Float(sin(t)), pitch: 11 * Float(sin(t * 0.7)), t); t += 0.05 }
    check(stiff.step == .done && t < 45, "Auch mit steifem Hals geht es weiter: \(t) s")
}
