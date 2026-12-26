import Foundation

/// Der Plan gegen Mitesser: wann er anfängt, womit er vergleicht und was er sagt
func testSkinPlan() {
    let t = Day(2027, 1, 14)
    /// So viele auf Stirn, Nase und Kinn
    func scan(_ forehead: Int, _ nose: Int = 0, _ chin: Int = 0, pimples: Int = 0, sharp: Bool = true, free: Double = 0.8, version: Int? = SkinScan.current) -> SkinScan {
        var s = SkinScan(red: 3, sharp: sharp, forehead: free, version: version)
        func at(_ n: Int, _ x: Double, _ y: Double, _ k: SkinSpot.Kind) { for i in 0..<n { s.spots.append(SkinSpot(kind: k, x: (x + Double(i % 12) * 9) / 1200, y: (y + Double(i / 12) * 9) / 1520, r: 0.004, strength: 0.4)) } }
        at(forehead / 2, 520, 120, .bump); at(forehead - forehead / 2, 620, 200, .pore); at(nose, 560, 760, .pore); at(chin, 560, 1300, .pore)
        s.spots += (0..<pimples).map { SkinSpot(kind: .pimple, x: 0.2 + 0.05 * Double($0), y: 0.6, r: 0.01, strength: 0.6) }
        return s
    }
    func data(_ shots: [(Int, SkinScan)], _ more: (inout AppData) -> Void = { _ in }) -> AppData {
        var d = AppData(startDay: t - 90)
        d.care = Care(from: t - 60, mild: t - 30)
        d.skin = shots.map { SkinEntry(day: t - $0.0, file: "f\($0.0)", scan: $0.1) }
        more(&d)
        return d
    }
    let one = scan(45, 19, 6)
    check(one.clogged == 70 && one.clogged(.forehead) == 45 && one.clogged(.nose) == 19 && one.clogged(.chin) == 6, "Zählt nach Stellen: \(one.clogged(.forehead)), \(one.clogged(.nose)), \(one.clogged(.chin))")
    check(SkinPage.places(one) == "Stirn 45, Nase 19, Kinn 6" && SkinPage.places(scan(3)) == nil, "Wo sie sitzen: \(SkinPage.places(one) ?? "")")
    check(SkinPage.summary(scan(45, 19, 6, pimples: 4)) == "Etwa 70 Mitesser, 4 Pickel" && SkinPage.summary(one) == "Etwa 70 Mitesser, keine Pickel" && SkinPage.summary(scan(4, pimples: 4)).hasPrefix("4 Pickel"), "Zeile auf Home: \(SkinPage.summary(one))")

    // Anfang
    check(SkinPlan(data([(0, scan(8, 4))]), t) == nil && SkinPlan(data([]), t) == nil, "Ein paar hat fast jeder")
    check(SkinPlan(data([(0, scan(40, sharp: false))]), t) == nil && SkinPlan(data([(0, scan(40, version: nil))]), t) == nil && SkinPlan(data([(0, scan(40, free: 0.3))]), t) == nil, "Unscharf, alte Messung oder Haare davor: zählt nicht")
    guard let p = SkinPlan(data([(0, one)]), t) else { check(false, "Fängt an"); return }
    check(p.week == 1 && p.start == 70 && p.now == 70 && p.zone == .forehead && p.when == "Woche 1 von 12", "Erste Woche: \(p.when)")
    check(p.status == "Etwa 70 sind es gerade, die meisten auf der Stirn. Das sind verstopfte Poren. Sie sind harmlos, brauchen aber Wochen, bis sie weggehen.", p.status)
    check(p.steps.map(\.id) == ["wash", "hair", "pillow", "sweet", "hands", "doctor"], "Schritte: \(p.steps.map(\.id))")
    check(p.steps[0].title == "Morgens und abends waschen" && p.steps[0].text.contains("auf Stirn, Nase und Kinn ein") && p.steps[0].text.contains("löst"), p.steps[0].text)

    // Passt zu dir
    check(SkinPlan(data([(0, one)]) { $0.care?.mild = t + 5 }, t)?.steps[0].title == "Abends eine Minute waschen", "Solange die Haut geschont wird, nur abends")
    check(SkinPlan(data([(0, one)]) { $0.care?.products = ["wash": "Mein Waschgel"] }, t)?.steps[0].text.contains("Am besten hilft einer mit Salicylsäure") == true, "Anderer Reiniger")
    check(SkinPlan(data([(0, one)]) { $0.care = nil }, t)?.steps[0].text.contains("einen Reiniger mit Salicylsäure") == true, "Ohne Pflege")
    let nosy = SkinPlan(data([(0, scan(3, 24))]), t)
    check(nosy?.steps.map(\.id) == ["wash", "sweet", "hands", "doctor"] && nosy?.zone == .nose, "Nur auf der Nase: nichts mit Haaren")
    let sweet = SkinPlan(data([(0, one)]) { d in for i in [1, 2, 5] { d.checks[(t - i).iso] = DayChecks(habits: [.sweet]) } }, t)
    check(sweet?.steps.first { $0.id == "sweet" }?.text.hasPrefix("An 3 der letzten 7 Tage") == true, "Süßes aus deinen Tagen")

    // Verlauf
    func run(_ days: Int, _ f: (Int) -> Int) -> SkinPlan? { SkinPlan(data(stride(from: days, through: 0, by: -1).map { ($0, scan(f(days - $0))) }), t) }
    check(run(20) { _ in 60 }?.status.hasPrefix("Noch etwa so viele wie am Anfang. In den ersten sechs Wochen") == true, "Nach drei Wochen gleich")
    check(run(50) { _ in 60 }?.status.contains("Tut sich bis Woche 12 nichts") == true, "Nach sieben Wochen gleich")
    let good = run(40) { 60 - $0 / 2 }
    check(good?.start == 60 && good?.now == 41 && good?.status == "Von etwa 60 auf 41, das sind 32 % weniger. Es wirkt, bleib dran.", good?.status ?? "")
    check(run(60) { max(20, 60 - $0) }?.status.contains("mehr als halbiert") == true, "Halbiert")
    check(run(30) { 40 + $0 }?.status.contains("schwankt mit dem Licht") == true, "Mehr geworden")
    let end = run(84) { _ in 60 }
    check(end?.done == true && end?.when == "12 Wochen geschafft" && end?.status.contains("Hautarzt") == true, "Zwölf Wochen ohne Wirkung: \(end?.status ?? "")")
    check(run(88) { max(24, 60 - $0) }?.status == "Von etwa 59 auf 24. Bleib bei dem, was du machst.", "Zwölf Wochen mit Wirkung")
    check(run(88) { max(5, 60 - $0) } == nil, "Weg und vorbei: kein Plan mehr")
    var gap = data([(20, scan(60)), (19, scan(58)), (18, scan(62)), (1, scan(10, free: 0.2)), (0, scan(50))])
    check(SkinPlan(gap, t)?.now == 50, "Mit Haaren im Gesicht zählt nicht mit")
    gap.skin?.append(SkinEntry(day: t + 1, file: "x", scan: scan(5)))
    check(SkinPlan(gap, t)?.now == 50, "Was erst morgen kommt, auch nicht")

    // Heute: höchstens zwei, und nichts doppelt
    let tips = SkinTips.today(data([(0, scan(45, 19, 6, pimples: 6))]) { d in d.checks[(t - 1).iso] = DayChecks(habits: [.sweet, .new]); d.health[t.iso] = HealthDay(sleep: 5) }, t)
    check(tips.count <= 2 && !tips.contains { ["pimples", "calm", "sweet"].contains($0.id) }, "Neben dem Plan: \(tips.map(\.id))")

    // Stark rot: Plan, Tipp und Pflege sagen dasselbe
    var hot = one
    hot.red = 9
    let sore = data([(0, hot)])
    check(SkinPlan(sore, t)?.steps[0].title == "Abends eine Minute waschen" && SkinTips.today(sore, t).first?.title == "Reiniger nur abends", "Bei stark roter Haut nur abends")
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
    func first(_ d: AppData, _ m: CareMoment, _ hour: Int) -> CareStep? { CarePlan.steps(m, d, now: cal.date(from: DateComponents(year: t.ymd.y, month: t.ymd.m, day: t.ymd.d, hour: hour))!, calendar: cal).first }
    check(first(sore, .morning, 7)?.title == "Mit Wasser waschen" && first(sore, .evening, 21)?.seconds == 60, "Morgens dann nur Wasser, abends eine Minute mit Reiniger")
    check(first(data([(0, one)]), .morning, 7)?.seconds == 60, "Sonst auch morgens eine Minute")
    check(first(data([(0, scan(3))]), .morning, 7)?.seconds == 30, "Ohne Plan eine halbe Minute")

    // Kissenbezug auf Home
    check(SkinPlan.pillow(data([(0, one)]), t) == false && SkinPlan.pillow(data([(0, scan(3, 24))]), t) == nil && SkinPlan.pillow(data([]), t) == nil, "Nur, wenn viele auf der Stirn sitzen")
    func changed(_ ago: Int) -> Bool? { SkinPlan.pillow(data([(9, one), (0, one)]) { $0.checks[(t - ago).iso] = DayChecks(pillow: true) }, t) }
    check(changed(0) == true && changed(1) == nil && changed(6) == nil && changed(7) == false && changed(12) == false, "Einmal pro Woche, und bleibt stehen, bis er gewechselt ist")

    // Säulen
    let d = data([(4, scan(60)), (3, scan(62)), (2, scan(58)), (1, scan(9, free: 0.2)), (0, scan(40))])
    check(SkinPage.bars(d, t, .clogged).suffix(5).map(\.count) == [60, 62, 58, nil, 40] && SkinPage.bars(d, t, .pimple).suffix(5).map(\.count) == [0, 0, 0, 0, 0], "Säulen für beides")
    check(SkinPage.usual(d, t, .clogged) == "Weniger als in den Tagen davor, da waren es etwa 60." && SkinPage.usual(d, t - 1, .clogged).hasPrefix("Hier verdecken Haare"), SkinPage.usual(d, t, .clogged))

    // Texte
    var g = Rng(s: 77)
    let known = Set(Science.skin.map(\.id))
    for _ in 0..<600 {
        let days = Int.random(in: 0...100, using: &g), a = Int.random(in: 10...90, using: &g), b = Int.random(in: 0...90, using: &g)
        let shots = (0...days).filter { _ in Int.random(in: 0...3, using: &g) > 0 }.map { (days - $0, scan(a + (b - a) * $0 / max(1, days), Int.random(in: 0...20, using: &g), Int.random(in: 0...8, using: &g))) }
        guard let p = SkinPlan(data(shots) { d in if Bool.random(using: &g) { d.care?.mild = t + 1 }; for i in 1...7 where Bool.random(using: &g) { d.checks[(t - i).iso] = DayChecks(habits: [.sweet]) } }, t) else { continue }
        check((1...13).contains(p.week) && p.status.count <= 150 && p.status.hasSuffix(".") && !p.status.contains("  "), "Stand (\(p.status.count)): \(p.status)")
        for s in p.steps { check(s.title.count <= 32 && s.text.count <= 185 && s.text.hasSuffix(".") && known.contains(s.finding) && !["  ", "–", " - ", "!", "Kalorien", "verboten"].contains(where: s.text.contains), "Schritt (\(s.text.count)): \(s.text)") }
    }
    // Alte Fotos ohne die neuen Felder
    let old = #"{"red":3,"zones":{},"flushed":0,"spots":[],"sharp":true,"even":true}"#
    let back = try? JSONDecoder().decode(SkinScan.self, from: Data(old.utf8))
    check(back != nil && back?.version == nil && back?.covered == false && back.map(SkinPlan.fits) == false, "Alte Messung lässt sich lesen, zählt aber nicht")
}

/// Mitesser auf gemalter Haut: helle Huckel, dunkle Punkte, dazu ein Leberfleck, Haare und Rauschen
func testClogged() {
    let w = 940, h = 320, mm = SkinMeasure.mm
    var g = Rng(s: 5)
    /// Lichtmenge je Farbe, erst am Ende wird daraus ein Bild
    func skin(_ noise: Double) -> [Double] {
        let base: [Double] = [0.52, 0.29, 0.21]
        var out = [Double](repeating: 0, count: w * h * 3)
        for y in 0..<h {
            for x in 0..<w {
                let u = Double(x) / Double(w), t = Double(y) / Double(h), light: Double = 0.75 + 0.5 * u - 0.15 * t
                for c in 0..<3 { out[(y * w + x) * 3 + c] = base[c] * light * (1 + noise * gauss(&g)) }
            }
        }
        return out
    }
    func image(_ v: [Double]) -> PixelImage {
        var px = [UInt8](repeating: 255, count: w * h * 4)
        for i in 0..<w * h { for c in 0..<3 { let l = max(0, min(1, v[i * 3 + c])); px[i * 4 + c] = UInt8((255 * (l <= 0.0031308 ? 12.92 * l : 1.055 * pow(l, 1 / 2.4) - 0.055)).rounded()) } }
        return PixelImage(w: w, h: h, px: px)
    }
    /// by: so viel heller oder dunkler in der Mitte, r in mm
    func dab(_ v: inout [Double], _ x: Double, _ y: Double, _ r: Double, _ by: Double) {
        let s = r * mm
        for b in max(0, Int(y - 3 * s))...min(h - 1, Int(y + 3 * s)) { for a in max(0, Int(x - 3 * s))...min(w - 1, Int(x + 3 * s)) {
            let e = hypot(Double(a) - x, Double(b) - y) / s, k = 1 + by * exp(-e * e)
            for c in 0..<3 { v[(b * w + a) * 3 + c] *= k }
        } }
    }
    func look(_ v: [Double]) -> (open: [SkinMeasure.Mark], closed: [SkinMeasure.Mark], forehead: Double) { SkinMeasure.clogged(SkinMeasure.maps(image(v), [Float](repeating: 1, count: w * h)), mm: mm) }

    let plain = look(skin(0.02))
    check(plain.open.count + plain.closed.count <= 3 && plain.forehead > 0.95, "Glatte Haut: \(plain.open.count) dunkle, \(plain.closed.count) helle, Stirn \(plain.forehead)")

    // Abwechselnd helle Huckel und dunkle Punkte im Abstand von sechs Millimetern
    var v = skin(0.02), light: [(Double, Double)] = [], dark: [(Double, Double)] = []
    for n in 0..<44 {
        let x: Double = 330 + 48 * Double(n % 11) + Double.random(in: -6...6, using: &g)
        let y: Double = 60 + 48 * Double(n / 11) + Double.random(in: -6...6, using: &g)
        if n % 2 == 0 {
            light.append((x, y))
            dab(&v, x, y, 0.6, Double.random(in: 0.24...0.4, using: &g))
            dab(&v, x + 5, y + 5, 0.45, -0.12)
        } else {
            dark.append((x, y))
            dab(&v, x, y, 0.45, -Double.random(in: 0.3...0.45, using: &g))
        }
    }
    dab(&v, 900, 160, 1.3, -0.6)
    let r = look(v)
    func hits(_ a: [(Double, Double)], _ l: [SkinMeasure.Mark]) -> Int {
        var n = 0
        for p in a where l.contains(where: { m in hypot(m.x - p.0, m.y - p.1) < 8 }) { n += 1 }
        return n
    }
    check(hits(light, r.closed) >= light.count - 2 && r.closed.count <= light.count + 3, "Helle Huckel: \(hits(light, r.closed)) von \(light.count), gezählt \(r.closed.count)")
    check(hits(dark, r.open) >= dark.count - 2 && r.open.count <= dark.count + 3, "Dunkle Punkte: \(hits(dark, r.open)) von \(dark.count), gezählt \(r.open.count)")
    check(!r.open.contains { hypot($0.x - 900, $0.y - 160) < 12 }, "Der Leberfleck zählt nicht")

    // Haare über die linke Hälfte der Stirn
    var hairy = v
    for _ in 0..<420 {
        let x = Double.random(in: 243...560, using: &g), tilt = Double.random(in: -0.35...0.35, using: &g), by = Double.random(in: 0.35...1.7, using: &g)
        for y in 0..<h { let a = Int(x + tilt * Double(y)); if a > 0, a < 570 { for c in 0..<3 { hairy[(y * w + a) * 3 + c] *= by } } }
    }
    let q = look(hairy), inside = (q.open + q.closed).filter { $0.x > 260 && $0.x < 550 }.count
    check(inside <= 3 && q.forehead < 0.72 && q.forehead > 0.35, "Haare sind keine Mitesser: \(inside) darin, Stirn frei \(q.forehead)")
}
