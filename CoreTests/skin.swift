import Foundation

/// Haut von ganz nah: künstliche Gesichter, auf denen feststeht, was gefunden werden muss und was nicht
func testSkin() {
    let k = 0.25, w = Int(Double(SkinMeasure.width) * k), h = Int(Double(SkinMeasure.height) * k), mm = SkinMeasure.mm * k
    func pt(_ x: Double, _ y: Double) -> Pt { Pt(x: x * k, y: y * k) }
    func ring(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ n: Int = 12) -> [Pt] { (0..<n).map { let t = 2 * Double.pi * Double($0) / Double(n); return pt(x + rx * cos(t), y + ry * sin(t)) } }
    let jaw = (0...16).map { i -> Pt in let t = Double.pi * Double(i) / 16; return pt(600 - 520 * cos(t), 560 + 800 * sin(t)) }
    let face = SkinFace(eyes: [ring(352, 500, 90, 34), ring(848, 500, 90, 34)], brows: [ring(340, 370, 130, 26), ring(860, 370, 130, 26)], lips: ring(600, 1060, 170, 60), jaw: jaw)

    /// Haut in linearem Licht. blood und pigment in Hundertstel Zehnerlogarithmus, so wie sie Licht schlucken.
    typealias Blob = (x: Double, y: Double, mm: Double, blood: Double, pigment: Double)
    func paint(_ blobs: [Blob], light: (Double, Double, Double) = (1, 1, 1), tilt: Double = 0, sides: ((Double, Double, Double), (Double, Double, Double))? = nil, bright: Double = 1, seed: UInt64 = 7) -> PixelImage {
        var g = Rng(s: seed), px = [UInt8](repeating: 255, count: w * h * 4)
        for y in 0..<h { for x in 0..<w {
            let X = Double(x) / k, Y = Double(y) / k
            var blood = 0.0, pigment = gauss(&g) * 0.6
            for b in blobs {
                let r = b.mm * SkinMeasure.mm / 2, d = hypot(X - b.x, Y - b.y) / r
                if d < 2.5 { let a = exp(-pow(d, 4) * 0.7); blood += a * b.blood; pigment += a * b.pigment }
            }
            let shade = bright * (1 + tilt * (X - 600) / 600) * (1 + 0.004 * gauss(&g))
            var l = light
            if let (a, b) = sides { let t = min(1, max(0, (X - 500) / 200)); l = (a.0 * (1 - t) + b.0 * t, a.1 * (1 - t) + b.1 * t, a.2 * (1 - t) + b.2 * t) }
            let r = 0.56 * l.0 * shade * pow(10, -(0.12 * blood + 0.62 * pigment) / 100), gr = 0.30 * l.1 * shade * pow(10, -(blood + pigment) / 100), bl = 0.20 * l.2 * shade * pow(10, -(0.85 * blood + 1.4 * pigment) / 100)
            for (c, v) in [r, gr, bl].enumerated() {
                let s = v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055
                px[(y * w + x) * 4 + c] = UInt8(min(255, max(0, s * 255 + 0.5)))
            }
        } }
        // Augen, Brauen und Lippen, damit die Maske etwas zu tun hat
        for (shape, c) in face.eyes.map({ ($0, [40, 30, 25]) }) + face.brows.map({ ($0, [60, 42, 32]) }) + [(face.lips, [170, 80, 80])] {
            let m = SkinMeasure.fill([shape], w, h)
            for i in m.indices where m[i] > 0 { for j in 0..<3 { px[i * 4 + j] = UInt8(c[j]) } }
        }
        return PixelImage(w: w, h: h, px: px)
    }
    func scan(_ img: PixelImage) -> SkinScan { SkinMeasure.scan(img, face) ?? SkinScan(red: -99) }
    func hit(_ s: SkinScan, _ kind: SkinSpot.Kind, _ x: Double, _ y: Double, _ tol: Double) -> Bool { s.spots.contains { $0.kind == kind && hypot($0.x * Double(SkinMeasure.width) - x, $0.y * Double(SkinMeasure.height) - y) < tol } }

    // MARK: Ruhige Haut
    let calm = scan(paint([]))
    check(calm.red >= 0 && calm.red < 2.5 && calm.tone == .calm && calm.spots.isEmpty && calm.flushed == 0 && calm.even, "Glatte Haut: nichts zu melden, \(calm.red) \(calm.spots.count)")
    check(SkinZone.allCases.allSatisfy { calm.zones[$0.rawValue] != nil } && calm.reddest == nil, "Alle fünf Stellen gemessen, keine sticht heraus: \(calm.zones)")

    // MARK: Pickel ja, Leberflecken nein
    let pimples: [Blob] = [(300, 800, 4, 14, 0), (880, 760, 3.5, 16, 0), (460, 1240, 5, 12, 0), (620, 250, 4, 15, 0)]
    let moles: [Blob] = [(230, 700, 3.5, 0, 22), (940, 900, 2.5, 0, 16), (740, 1250, 3, 0, 20), (450, 270, 2, 0, 12)]
    let both = scan(paint(pimples + moles))
    for p in pimples { check(hit(both, .pimple, p.x, p.y, 24), "Pickel bei \(p.x), \(p.y)") }
    for p in moles { check(!hit(both, .pimple, p.x, p.y, 30), "Leberfleck bei \(p.x), \(p.y) zählt nicht") }
    check(both.count(.pimple) == 4 && both.count(.patch) == 0, "Genau vier: \(both.spots)")
    check(both.spots.allSatisfy { $0.r > 0.005 && $0.r < 0.03 && $0.strength > 0.3 }, "Größe passt: \(both.spots.map(\.r))")
    // Gelbe Lampe, dunkler, Licht von einer Seite: dasselbe Ergebnis
    for (n, img) in [("Lampe", paint(pimples + moles, light: (1.25, 0.85, 0.45))), ("Schatten", paint(pimples + moles, bright: 0.5)), ("Bläulich", paint(pimples + moles, light: (0.8, 0.95, 1.2), tilt: 0.25))] {
        let s = scan(img)
        check(s.count(.pimple) == 4 && s.even && abs(s.red - both.red) < 0.8, "\(n): \(s.count(.pimple)) Pickel, Rötung \(s.red) statt \(both.red)")
    }

    // MARK: Rote Wange
    let cheek: [Blob] = [(300, 860, 34, 13, 0)]
    let red = scan(paint(cheek))
    check(hit(red, .patch, 300, 860, 90) && red.count(.pimple) == 0, "Rote Wange ist ein Bereich, kein Pickel: \(red.spots)")
    check((red.zones["right"] ?? 0) > (red.zones["left"] ?? 99) + 4 && red.reddest == .right && red.red > calm.red + 0.5 && red.flushed > 0.03, "Links auf dem Foto ist deine rechte Wange: \(red.zones)")
    let more = scan(paint([(300, 860, 40, 18, 0), (900, 860, 40, 18, 0), (600, 760, 24, 14, 0)]))
    check(more.red > red.red + 1.5 && more.tone > calm.tone && more.even, "Mehr Rot ist mehr Rötung: \(more.red) gegen \(red.red)")

    // MARK: Licht in zwei Farben
    let mixed = scan(paint([], sides: ((1.3, 0.75, 0.35), (0.75, 0.95, 1.3))))
    check(!mixed.even && mixed.count(.patch) == 0, "Sonne links, Himmel rechts: Rötung zählt nicht, \(mixed.zones)")

    // MARK: Was nicht geht
    check(SkinMeasure.scan(paint([], bright: 0.002), face) == nil || scan(paint([], bright: 0.002)).spots.isEmpty, "Stockdunkel erfindet nichts")
    check(SkinMeasure.scan(PixelImage(w: w, h: h, px: [UInt8](repeating: 0, count: w * h * 4)), face)?.spots.isEmpty != false, "Schwarzes Bild")
    check(SkinMeasure.scan(PixelImage(w: 100, h: 100, px: [UInt8](repeating: 0, count: 40000)), face) == nil, "Falsches Format")
    // Ohne Kieferpunkte nimmt die Maske ein Oval
    var bare = face; bare.jaw = []; bare.brows = []
    check(SkinMeasure.scan(paint(pimples), bare)?.count(.pimple) == 4, "Ohne Kiefer geht es auch")

    // MARK: Stellen im Gesicht
    check(SkinMeasure.zone(600, 200) == .forehead && SkinMeasure.zone(600, 750) == .nose && SkinMeasure.zone(250, 850) == .right && SkinMeasure.zone(950, 850) == .left && SkinMeasure.zone(600, 1300) == .chin && SkinMeasure.zone(600, 1090) == nil, "Zonen")
    check(SkinScan.tone(2) == .calm && SkinScan.tone(4) == .slight && SkinScan.tone(6) == .red && SkinScan.tone(9) == .strong, "Worte zur Rötung")
    // Vieleck füllen: Fläche stimmt, auch am Rand des Bildes
    let area = SkinMeasure.fill([[Pt(x: 10, y: 10), Pt(x: 60, y: 10), Pt(x: 60, y: 40), Pt(x: 10, y: 40)]], 80, 50).reduce(0, +)
    check(abs(area - 1500) < 90, "Rechteck 50 mal 30: \(area)")
    check(SkinMeasure.fill([[Pt(x: -50, y: -50), Pt(x: 200, y: -50), Pt(x: 200, y: 200), Pt(x: -50, y: 200)]], 40, 30).reduce(0, +) == 1200, "Größer als das Bild")
    _ = mm
}
