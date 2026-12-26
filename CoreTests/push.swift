import Foundation

/// Liegestütze über dem iPhone: spielt nach, was die Kamera vom Boden aus misst
func testPush() {
    /// Zufall, der immer gleich ist
    struct Dice { var s: UInt64 = 7; mutating func next() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 33) / Double(1 << 31) * 2 - 1 } }

    /// path: Abstand in m zu jeder Zeit, nil: niemand da
    func play(_ seconds: Double, fps: Double = 15, noise: Double = 0.006, fill: Double? = nil, flat: (Double) -> Bool = { _ in true }, holes: Double = 0, _ path: (Double) -> Double?) -> PushCounter {
        var c = PushCounter(), dice = Dice(), t = 0.0
        while t < seconds {
            var s = PushSample(t: t, near: nil, fill: 0, sees: 0.9, flat: flat(t))
            if let d = path(t) {
                // Unter 17 cm misst die Kamera nichts mehr
                if d < 0.17 { (s.near, s.fill, s.sees) = (nil, 0.05, 0.08) } else { (s.near, s.fill) = (d + dice.next() * noise, fill ?? min(0.95, 0.24 / d)) }
                if holes > 0, abs(dice.next()) < holes { (s.near, s.sees, s.fill) = (nil, 0.4, 0) }
            }
            _ = c.add(s)
            t += 1 / fps
        }
        return c
    }
    /// n Liegestütze ab Sekunde 2, je `every` Sekunden
    func reps(_ n: Int, every: Double, top: Double, low: Double, _ t: Double) -> Double {
        let u = (t - 2) / every
        guard u > 0, u < Double(n) else { return top }
        return top - (top - low) * (0.5 - 0.5 * cos(u * 2 * .pi))
    }

    for (n, every, top, low) in [(10, 2.0, 0.55, 0.12), (10, 1.1, 0.55, 0.2), (12, 4.0, 0.6, 0.1), (8, 1.8, 0.40, 0.2), (10, 2.2, 0.68, 0.25), (20, 1.4, 0.5, 0.14)] {
        for fps in [10.0, 15, 30] {
            let c = play(2 + Double(n) * every + 2, fps: fps) { reps(n, every: every, top: top, low: low, $0) }
            check(c.count == n, "\(n) Stück, alle \(every) s, \(top) bis \(low) m, \(Int(fps)) Bilder: \(c.count)")
        }
    }
    let rough = play(24, noise: 0.02, holes: 0.12) { reps(10, every: 2, top: 0.52, low: 0.14, $0) }
    check(rough.count == 10, "Mit Rauschen und Löchern: \(rough.count)")
    check(play(24) { t in reps(10, every: 2, top: 0.55, low: 0.47, t) }.count == 0, "Nur wippen zählt nicht")
    // Unten kurz federn ist einer, nicht zwei
    let bounce = play(12) { t in let u = t - 2; return u < 0 || u > 4 ? 0.55 : u < 1 ? 0.55 - 0.38 * u : u < 3 ? 0.17 + 0.05 * abs(sin(u * 5)) : 0.17 + 0.38 * (u - 3) }
    check(bounce.count == 1, "Unten federn: \(bounce.count)")
    // Pause oben und unten
    let slow = play(30) { t in let u = (t - 2).truncatingRemainder(dividingBy: 7); return t < 2 || t > 23 ? 0.5 : u < 1 ? 0.5 - 0.35 * u : u < 4 ? 0.15 : u < 5 ? 0.15 + 0.35 * (u - 4) : 0.5 }
    check(slow.count == 3, "Lange unten halten geht auch: \(slow.count)")
    // Unten anfangen: Das erste Hochkommen ist noch keiner
    let floor = play(16) { t in t < 3 ? 0.14 : reps(5, every: 2, top: 0.55, low: 0.14, t - 2.5) }
    check(floor.count == 5, "Vom Boden aus angefangen: \(floor.count)")
    // Flach unten warten, wo die Kamera noch misst
    let shelf = play(16) { t in let u = (t - 2).truncatingRemainder(dividingBy: 6); return t < 2 || t > 14 ? 0.5 : u < 1 ? 0.5 - 0.28 * u : u < 3 ? 0.22 : u < 4 ? 0.22 + 0.28 * (u - 3) : 0.5 }
    check(shelf.count == 2, "Unten warten: \(shelf.count)")
    // Rutscht zwischendurch auf die Knie
    let knees = play(30) { t in t < 12 ? reps(5, every: 2, top: 0.6, low: 0.15, t) : 0.42 - (t < 14 || t > 24 ? 0 : 0.24 * (0.5 - 0.5 * cos((t - 14) * .pi))) }
    check(knees.count == 10, "Erst gestreckt, dann auf den Knien: \(knees.count)")

    // Was nicht zählen darf
    check(play(20, fill: 0.12) { reps(9, every: 1.5, top: 0.4, low: 0.15, $0) }.count == 0, "Hand auf und ab")
    check(play(20, flat: { _ in false }) { reps(9, every: 1.5, top: 0.55, low: 0.15, $0) }.count == 0, "iPhone in der Hand")
    check(play(20) { _ in nil }.count == 0, "Niemand da")
    check(play(20) { _ in 0.5 }.count == 0, "Nur im Stütz")
    check(play(20) { t in t < 5 ? 0.5 : 0.14 }.count == 0, "Hingelegt und liegen geblieben")
    check(play(20) { t in Int(t) % 4 < 2 ? nil : 0.5 }.count == 0, "Kommt und geht")
    // Weg und wieder da: Der Stand bleibt
    let back = play(34) { t in t < 12 ? reps(4, every: 2, top: 0.55, low: 0.15, t) : t < 18 ? nil : reps(3, every: 2, top: 0.55, low: 0.15, t - 18) }
    check(back.count == 7, "Nach einer Pause geht es weiter: \(back.count)")
    var c = PushCounter(count: 6)
    for k in 0..<20 { _ = c.add(PushSample(t: Double(k) / 15, near: 0.5, fill: 0.5, sees: 1)) }
    check(c.count == 6 && c.phase == .top && c.dip < 0.05, "Macht da weiter, wo du warst")

    // Aus den Tiefenwerten
    var z = [Float](repeating: 0.5, count: 600) + [Float](repeating: 2.4, count: 400)
    var s = PushSample(t: 0, depths: z)
    check(near(s.near ?? 0, 0.5, 0.011) && s.fill == 0.6 && s.sees == 1, "Körper und Decke: \(s)")
    z = [Float](repeating: .nan, count: 950) + [Float](repeating: 0.18, count: 50)
    s = PushSample(t: 0, depths: z)
    check(s.sees == 0.05 && near(s.near ?? 0, 0.18, 0.011), "Fast blind: \(s)")
    s = PushSample(t: 0, depths: [Float](repeating: 0, count: 500) + [Float](repeating: 3, count: 500))
    check(s.near == nil && s.fill == 0 && s.sees == 0.5, "Nur die Decke: \(s)")
    check(PushSample(t: 0, depths: []).near == nil, "Gar nichts")
    // Eine Haarsträhne davor ändert nichts
    s = PushSample(t: 0, depths: [Float](repeating: 0.2, count: 30) + [Float](repeating: 0.55, count: 970))
    check(near(s.near ?? 0, 0.55, 0.011), "Einzelne nahe Punkte: \(s)")
}
