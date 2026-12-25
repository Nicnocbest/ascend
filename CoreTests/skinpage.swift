import Foundation

/// Haut: was die Kamera von ganz nah verlangt, das Vergrößern und alles, was auf der Seite steht
func testSkinPage() {
    let today = Day(2027, 1, 20)
    func spots(_ pimples: Int, _ patches: Int = 0, _ pores: Int = 0) -> [SkinSpot] {
        var out: [SkinSpot] = []
        for i in 0..<pimples { out.append(SkinSpot(kind: .pimple, x: 0.2 + 0.1 * Double(i % 6), y: 0.2 + 0.05 * Double(i), r: 0.012, strength: 0.6)) }
        for i in 0..<patches { out.append(SkinSpot(kind: .patch, x: 0.2 + 0.6 * Double(i % 2), y: 0.55, r: 0.11, strength: 0.5)) }
        for i in 0..<pores { out.append(SkinSpot(kind: .pore, x: 0.5, y: 0.5 + 0.005 * Double(i), r: 0.003, strength: 0.4)) }
        return out
    }
    func entry(_ day: Day, _ pimples: Int, red: Double = 5) -> SkinEntry { SkinEntry(day: day, file: day.iso, scan: SkinScan(red: red, spots: spots(pimples))) }
    func data(_ list: [SkinEntry]) -> AppData { var d = AppData(startDay: today - 60); d.skin = list; return d }

    // MARK: Kamera
    typealias L = CloseUp.Look
    check(CloseUp.check(L(distance: 33, light: 130)) == .good, "33 cm, mittig, hell: passt")
    check(CloseUp.check(L(distance: 55)) == .closer && CloseUp.check(L(distance: 24)) == .farther, "Zu weit und zu nah")
    check(CloseUp.check(L(distance: 39)) == .closer && CloseUp.check(L(distance: 39), held: true) == .good && CloseUp.check(L(distance: 40), held: true) == .closer, "An der Grenze springt nichts hin und her")
    check(CloseUp.check(L(distance: 33, x: 0.6)) == .center && CloseUp.check(L(distance: 33, y: 0.35)) == .center, "Gesicht in die Mitte")
    check(CloseUp.check(L(distance: 33, yaw: -12)) == .straight && CloseUp.check(L(distance: 33, roll: 9)) == .level, "Gerade schauen")
    check(CloseUp.check(L(distance: 33, light: 70)) == .dark && CloseUp.check(L(distance: 33, light: 230)) == .bright && CloseUp.check(L(distance: 33, light: 130, tilt: 0.4)) == .uneven, "Licht")
    check(CloseUp.check(L(distance: 33, light: 130, lux: 20)) == .dark && CloseUp.check(L(distance: 33, light: 130, lux: 20), waited: 6) == .good, "Auf mehr Licht wird nur kurz bestanden")
    check(CloseUp.check(L(distance: 33, light: 60, lux: 20), waited: 60) == .dark, "Wirklich dunkel bleibt dunkel")
    check(CloseUp.check(L(distance: 60, x: 0.9, light: 20)) == .closer, "Erst der Abstand, dann der Rest")
    check(CloseUp.reach(nearest: -1) == 28...38 && CloseUp.reach(nearest: 200) == 28...38 && CloseUp.reach(nearest: 310) == 31...41 && CloseUp.reach(nearest: 900) == 34...44, "Kamera, die erst später scharf stellt")
    // iPhone 15: 23 mm bei Kleinbild, Bild 3024 × 4032, aus 25 cm liegen die Augen gut 650 Bildpunkte auseinander
    let f = Perspective.focal(width: 3024, height: 4032, equivalent: 23)
    check(near(CloseUp.distance(eyes: f * FaceMeasure.ipdCm / 25, focal: f), 25, 0.001) && CloseUp.distance(eyes: f * FaceMeasure.ipdCm / 21, focal: f) < 22, "Abstand unter 28 cm wird nicht abgeschnitten")
    check(near(CloseUp.lux(iso: 200, seconds: 1 / 60, aperture: 1.9), 270.75, 0.1) && CloseUp.lux(iso: 0, seconds: 1, aperture: 2) == nil, "Licht aus der Belichtung")

    // MARK: Vergrößern
    let size = CGSize(width: 345, height: 437)
    func same(_ a: CGPoint, _ b: CGPoint) -> Bool { abs(a.x - b.x) < 0.001 && abs(a.y - b.y) < 0.001 }
    let mid = CGPoint(x: 172.5, y: 218.5)
    let two = Loupe().pinched(2, from: mid, to: mid, size)
    check(two.zoom == 2 && same(two.at(0.5, 0.5, size), mid), "Die Mitte bleibt unter den Fingern")
    let p = CGPoint(x: 100, y: 120), q = CGPoint(x: 130, y: 100), moved = two.pinched(1.5, from: p, to: q, size)
    let place = ((100 - two.x) / (2 * 345), (120 - two.y) / (2 * 437))
    check(near(moved.zoom, 3, 0.001) && same(moved.at(place.0, place.1, size), q), "Vergrößern und schieben in einem Zug")
    check(Loupe().pinched(9, from: p, to: p, size).zoom == Loupe.most && two.pinched(0.1, from: p, to: p, size) == Loupe(), "Grenzen")
    for l in [two.pinched(1, from: mid, to: CGPoint(x: 900, y: -900), size), Loupe().pinched(3, from: .zero, to: CGPoint(x: 200, y: 200), size)] {
        let a = l.at(0, 0, size), b = l.at(1, 1, size)
        check(a.x <= 0.001 && a.y <= 0.001 && b.x >= 344.999 && b.y >= 436.999, "Nie ein schwarzer Rand: \(l)")
    }
    let near2 = Loupe().tapped(p, size)
    check(near2.zoom == Loupe.step && near2.open && near2.tapped(q, size) == Loupe(), "Zweimal tippen hin und zurück")

    // MARK: Ablauf
    check(SkinPage.takes([.front], data([]), today) == [.face(.front), .near], "Nach vorne kommt nah")
    check(SkinPage.takes([.front, .left, .right], data([]), today).last == .near && SkinPage.takes([.front, .left, .right], data([]), today).count == 4, "Sonntags nach den Seiten")
    check(SkinPage.takes([.front], data([entry(today, 1)]), today) == [.face(.front)], "Heute schon da: nicht nochmal")
    check(SkinPage.takes([.left], data([]), today) == [.face(.left)], "Nur eine Seite aus Journey bleibt so")
    check(Take.near.label == "Nah" && Take.face(.left).label == "Links", "Namen oben rechts")

    // MARK: Worte
    var s = SkinScan(red: 6.5, zones: ["nose": 9, "left": 6, "chin": 5], spots: spots(3, 2))
    check(SkinPage.summary(s) == "3 Pickel, Nase am rötesten", SkinPage.summary(s))
    s.zones = [:]
    check(SkinPage.summary(s) == "3 Pickel, 2 rote Bereiche", SkinPage.summary(s))
    check(SkinPage.summary(SkinScan(red: 2.4)) == "Keine Pickel, Haut ruhig" && SkinPage.summary(SkinScan(red: 7, spots: spots(1))) == "1 Pickel, Haut gerötet", "Ohne auffällige Stelle")
    check(SkinPage.count(1, .patch) == "1 roter Bereich" && SkinPage.count(0, .patch) == "Keine roten Bereiche", "Einzahl und keine")
    check(SkinPage.line(data([]), today) == "Von ganz nah sieht Ascend Pickel und rote Stellen", "Einladung")
    check(SkinPage.line(data([entry(today, 0, red: 3)]), today) == "Keine Pickel, Haut ruhig", "Heute, erstes Foto")
    let run = (0..<10).map { entry(today - 9 + $0, 9 - $0, red: 8 - 0.3 * Double($0)) }
    check(SkinPage.line(data(run), today) == "Keine Pickel, weniger rot als am Start", SkinPage.line(data(run), today))
    check(SkinPage.line(data(run), today + 1) == "Gestern keine Pickel, weniger rot als am Start", SkinPage.line(data(run), today + 1))
    check(SkinPage.line(data(run), today + 5) == "Am 20. Januar keine Pickel", SkinPage.line(data(run), today + 5))
    check(SkinPage.line(data([entry(today + 1, 5)]), today).hasPrefix("Von ganz nah"), "Fotos aus der Zukunft zählen nicht")

    // MARK: Rötung
    check(SkinPage.mark(3) < SkinPage.mark(6) && SkinPage.mark(6) == 0.5 && SkinPage.mark(40) == 1 && SkinPage.mark(0) > 0, "Maßband")
    check(SkinPage.red(data(run), until: today - 7) == nil && SkinPage.red(data(run), until: today - 6) != nil, "Ab dem vierten Foto")
    check((SkinPage.red(data(run), until: today)?.value ?? 0) < (SkinPage.red(data(run), until: today - 5)?.value ?? 0), "Gilt für den gezeigten Tag")
    s = SkinScan(red: 6.5, zones: ["nose": 9], spots: spots(2, 1))
    check(SkinPage.verdict(s, nil) == "Deine Haut ist gerötet. Am rötesten ist die Nase.", SkinPage.verdict(s, nil))
    check(SkinPage.verdict(s, .init(value: -17, sure: true)) == "Deine Haut ist gerötet, weniger als am Start. Am rötesten ist die Nase.", "Weniger")
    s.zones = ["chin": 9]
    check(SkinPage.verdict(s, .init(value: 4, sure: false)) == "Deine Haut ist gerötet, etwa wie am Start. Am rötesten ist das Kinn.", "Etwa gleich")
    check(SkinPage.verdict(SkinScan(red: 2), .init(value: -30, sure: true)) == "Deine Haut ist ruhig, weniger rot als am Start.", "Ruhig")
    // Licht von zwei Seiten: Pickel ja, Rötung nein
    s.even = false
    check(SkinPage.verdict(s, .init(value: -17, sure: true)).hasPrefix("Das Licht kam von zwei Seiten") && SkinPage.summary(s) == "2 Pickel" && SkinPage.marks(s).map(\.kind) == [.pimple, .pimple], "Ungleiches Licht")
    var odd = data(run)
    odd.skin?[9].scan.even = false
    check(SkinPage.line(odd, today) == "Keine Pickel", SkinPage.line(odd, today))

    // MARK: Säulen
    var bars = SkinPage.bars(data([entry(today, 3)]), today)
    check(bars.count == 14 && bars.last?.count == 3 && bars.dropLast().allSatisfy { $0.count == nil } && bars.first?.day == today - 13 && SkinPage.top(bars) == 5, "Ein Foto")
    bars = SkinPage.bars(data(run), today)
    check(bars.compactMap(\.count) == [9, 8, 7, 6, 5, 4, 3, 2, 1, 0] && SkinPage.top(bars) == 9, "Null Pickel ist nicht dasselbe wie kein Foto")
    check(SkinPage.usual(data([entry(today, 3)]), today) == "Jeden Tag kommt eine Säule dazu.", "Am Anfang")
    check(SkinPage.usual(data(run), today) == "Weniger als in den Tagen davor, da waren es etwa 4.", SkinPage.usual(data(run), today))
    check(SkinPage.usual(data((0..<6).map { entry(today - $0, 2) }), today) == "So viele wie in den Tagen davor.", "Gleich viele")

    // MARK: Gestern
    var d = data([])
    SkinPage.toggle(.sweet, on: today - 1, in: &d)
    SkinPage.toggle(.picked, on: today - 1, in: &d)
    check(d.checks[(today - 1).iso]?.habits == [.sweet, .picked], "Beides an")
    SkinPage.toggle(.sweet, on: today - 1, in: &d)
    SkinPage.toggle(.picked, on: today - 1, in: &d)
    check(d.checks[(today - 1).iso] == nil, "Alles aus hinterlässt nichts")
    d.checks[(today - 1).iso] = DayChecks(creatine: true)
    SkinPage.toggle(.new, on: today - 1, in: &d)
    SkinPage.toggle(.new, on: today - 1, in: &d)
    check(d.checks[(today - 1).iso]?.creatine == true && d.checks[(today - 1).iso]?.habits == nil, "Andere Haken bleiben stehen")
    check(Set(SkinHabit.allCases.map { SkinPage.name($0) }).count == SkinHabit.allCases.count, "Jeder Knopf heißt anders")

    // MARK: Ringe
    let o = SkinPage.marks(SkinScan(red: 4, spots: spots(3, 2, 4))).map(\.kind)
    check(o == [.patch, .patch, .pimple, .pimple, .pimple, .pore, .pore, .pore, .pore], "Reihenfolge")
    for n in [1, 2, 7, 40] {
        check((0..<n).allSatisfy { SkinPage.pop(0, $0, of: n) == 0 && near(SkinPage.pop(1, $0, of: n), 1, 1e-9) }, "Am Ende sind alle \(n) offen")
        check(n < 2 || SkinPage.pop(0.4, 0, of: n) > SkinPage.pop(0.4, n - 1, of: n), "Nacheinander")
    }
    check(SkinPage.time(1) < 0.6 && SkinPage.time(40) <= 1.3, "Bleibt kurz")
}
