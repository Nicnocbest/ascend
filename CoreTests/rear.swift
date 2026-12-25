import Foundation

/// Rückkamera: Führt die Stimme das iPhone wirklich in die Mitte, und redet sie nicht zu viel?
func testRear() {
    // Du schaust nach +z. In einem rechtshändigen Raum mit y nach oben ist dann links von dir +x.
    // Die Kamera steht bei (links, hoch, Abstand) und schaut zu dir zurück, nach −z.
    let eye = 1.502, aspect = 0.75
    func cross(_ a: [Double], _ b: [Double]) -> [Double] { [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]] }
    let yourLeft = cross([0, 1, 0], [0, 0, 1]), cameraRight = cross([0, 0, -1], [0, 1, 0])
    check(yourLeft == [1, 0, 0] && cameraRight == [1, 0, 0], "Rechts im Bild ist deine linke Seite")
    /// Wo dein Gesicht im Bild landet, 0…1 von links und von unten. Das Bild ist 1 hoch.
    func seen(_ left: Double, _ up: Double, _ far: Double) -> (x: Double, y: Double) {
        let to = [-left, -up, -far]
        let right = to[0] * cameraRight[0], high = to[1]
        return (0.5 + right / far * eye / aspect, 0.5 + high / far * eye)
    }
    let near = Rear.slack(wide: 60 * aspect / eye, high: 60 / eye)
    check(Rear.shift(x: 0.9, y: 0.48, slack: near) == .left && Rear.shift(x: 0.1, y: 0.48, slack: near) == .right, "Gesicht im Bild rechts: iPhone nach links")
    check(Rear.shift(x: 0.5, y: 0.9, slack: near) == .higher && Rear.shift(x: 0.5, y: 0.1, slack: near) == .lower, "Gesicht im Bild oben: iPhone höher")
    // Von überall her folgen, immer 2 cm in die gesagte Richtung, bis nichts mehr kommt
    for far in [50.0, 62, 85, 105] {
        let s = Rear.slack(wide: far * aspect / eye, high: far / eye)
        for start in [(18.0, 12.0), (-18, 12), (18, -12), (-18, -12), (0, 15), (-20, 0)] {
            var left = start.0, up = start.1, calls = 0
            while calls < 60 {
                let p = seen(left, up, far)
                guard let c = Rear.shift(x: p.x, y: p.y, slack: s) else { break }
                calls += 1
                switch c {
                case .left: left += 2
                case .right: left -= 2
                case .higher: up += 2
                case .lower: up -= 2
                default: check(false, "Nur Richtungen")
                }
            }
            // Danach passt der ganze Kopf aufs Bild
            check(calls < 30 && abs(left) + 9.8 <= far * aspect / eye / 2 + 0.6 && abs(up) + 13 <= far / eye / 2 + 1.5, "Aus \(far) cm von \(start) in die Mitte: \(calls) Ansagen, \(left) \(up)")
        }
    }
    check(near.x > 0.1 && Rear.slack(wide: 24, high: 32).x < 0.1 && Rear.slack(wide: 10, high: 10) == (0.05, 0.05), "Je näher, desto genauer")

    // MARK: Reihenfolge
    typealias L = CloseUp.Look
    func call(_ l: L, held: Bool = false, waited: Double = 0) -> Rear.Call { Rear.check(l, wide: l.distance / 2, high: l.distance / 1.5, held: held, waited: waited) }
    check(call(L(distance: 62, light: 120)) == .hold, "Passt")
    check(call(L(distance: 40, x: 0.9)) == .farther && call(L(distance: 130)) == .closer, "Erst der Abstand")
    check(call(L(distance: 46)) == .farther && call(L(distance: 46), held: true) == .hold, "An der Grenze ruhig")
    check(call(L(distance: 62, yaw: 20)) == .look && call(L(distance: 62, roll: 20)) == .level && call(L(distance: 62, roll: 10)) == .hold, "Kopf")
    check(call(L(distance: 62, light: 50)) == .light && call(L(distance: 62, light: 120, tilt: 0.5)) == .light && call(L(distance: 62, light: 240)) == .glare, "Licht")
    check(call(L(distance: 62, light: 50), waited: 12) == .hold && call(L(distance: 62, light: 30), waited: 12) == .light, "Auf besseres Licht wartet es nicht ewig")
    check(Rear.profile(gap: 0.4) == nil && Rear.profile(gap: 0.6) == .farther && Rear.profile(gap: 0.1) == .closer, "Abstand im Profil")
    check(Rear.Call.turn(.left).text.contains("nach rechts") && Rear.Call.turn(.right).text.contains("nach links"), "Linke Seite: Kopf nach rechts")

    // MARK: Stimme
    func talk(_ seconds: Double, _ what: (Double) -> Rear.Call) -> [(Double, Rear.Call)] {
        var s = Rear.Speaker(), out: [(Double, Rear.Call)] = [], t = 0.0
        while t < seconds { let c = what(t); if s.hear(c, at: t) { out.append((t, c)) }; t += 0.09 }
        return out
    }
    var r = talk(14) { _ in .left }
    check(r.count == 3 && zip(r, r.dropFirst()).allSatisfy { $1.0 - $0.0 >= 5 }, "Dasselbe erst nach fünf Sekunden nochmal: \(r)")
    r = talk(12) { Int($0 * 2) % 2 == 0 ? .left : .higher }
    check(r.count >= 4 && zip(r, r.dropFirst()).allSatisfy { $1.0 - $0.0 >= 2.5 }, "Höchstens alle zweieinhalb Sekunden: \(r)")
    r = talk(6) { Int($0 * 11) % 2 == 0 ? .left : .right }
    check(r.isEmpty, "Zittern sagt nichts")
    r = talk(3) { $0 < 1 ? .closer : .hold }
    check(r.map(\.1) == [.closer, .hold] && r[1].0 < 1.1, "Stillhalten kommt sofort")
    r = talk(8) { _ in .seek }
    check(r.count == 1 && r[0].0 >= 4, "Zeit zum Umdrehen")
}
