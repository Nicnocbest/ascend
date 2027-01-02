import Foundation

/// Pflege: Schritte, Augenserum, Sonne, was wann dran ist
func testCare() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
    func at(_ m: Int, _ d: Int, _ h: Int, _ min: Int = 0, _ y: Int = 2026) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))! }
    func data(_ change: (inout Care) -> Void = { _ in }) -> AppData {
        var d = AppData(startDay: Day(2026, 12, 23))
        // Ohne die Schonzeit für den Reiniger, die hat unten ihre eigenen Prüfungen
        var c = Care(from: Day(2026, 12, 25), mild: Day(2026, 12, 1))
        change(&c)
        d.care = c
        return d
    }
    func items(_ m: CareMoment, _ d: AppData, _ now: Date) -> [CareItem] { CarePlan.steps(m, d, now: now, calendar: cal).map(\.item) }
    func due(_ d: AppData, _ now: Date) -> CareMoment? { CarePlan.due(d, now: now, calendar: cal) }
    func tick(_ d: inout AppData, _ m: CareMoment, _ day: Day) { d.checks[day.iso, default: DayChecks()].care = (d.checks[day.iso]?.care ?? []) + [m] }

    // Schritte im Winter, solange das Serum noch unterwegs ist
    let xmas = data()
    check(items(.morning, xmas, at(12, 25, 8)) == [.wash, .cool, .cream, .drain], "Morgens ohne Serum")
    check(items(.morning, data { $0.puff = false }, at(12, 25, 8)) == [.wash, .cream] && items(.morning, data { $0.puff = true }, at(12, 25, 8)) == [.wash, .cool, .cream, .drain], "Gegen Schwellungen lässt sich abschalten")
    check(items(.workout, xmas, at(12, 25, 17)) == [.wash, .cream] && items(.evening, xmas, at(12, 25, 21)) == [.wash, .cream], "Nach dem Training und abends")
    check(items(.morning, AppData(startDay: Day(2026, 12, 23)), at(12, 25, 8)) == [.wash, .cool, .cream, .drain], "Ohne Einrichten gibt es trotzdem eine Anleitung")
    check(items(.workout, data { $0.items = [] }, at(12, 25, 17)) == [.wash], "Wasser geht immer")
    check(items(.morning, data { $0.items = [.wash] }, at(12, 25, 8)) == [.wash, .cool, .drain] && items(.morning, data { $0.items = [.wash]; $0.puff = false }, at(12, 25, 8)) == [.wash], "Keine Creme, kein Schritt")

    // Was das Serum gebracht hat
    let start = Day(2026, 12, 29)
    func shots(_ before: Double, _ after: Double, _ days: Int) -> [FaceEntry] {
        (-6..<days).map { i in FaceEntry(day: start + i, angle: .front, guided: true, file: "f", metrics: FaceMetrics(eyes: i <= 0 ? before : after, skin: 2, light: 0.2)) }
    }
    check(FaceTrend.around(start, .eyes, faces: shots(10, 8, 7)) == nil, "In der ersten Woche noch kein Urteil")
    check(FaceTrend.around(start, .eyes, faces: shots(10, 8, 12)).map { $0.sure && abs($0.value - 20) < 0.01 } == true, "Augenringe heller")
    check(FaceTrend.around(start, .eyes, faces: shots(10, 9.8, 12))?.sure == false, "Kaum etwas ist kein Unterschied")
    check(FaceTrend.around(start, .hair, faces: shots(10, 8, 12)) == nil && FaceTrend.around(start, .eyes, faces: []) == nil, "Nur Haut und Augen, nur mit Fotos")

    // Alle Texte: ein bis drei Sätze, keine Ausrufe, keine Striche
    var seen: [CareStep] = []
    for on in [false, true] { for first in [false, true] { for list in [[CareItem.wash, .cream, .sun], [.cream], []] {
        var d = data { $0.items = list; if on { $0.serumFrom = Day(2027, 5, 3) } }
        if !first { tick(&d, .morning, Day(2027, 5, 4)) }
        for m in CareMoment.allCases { for h in [8, 17, 21] { seen += CarePlan.steps(m, d, now: at(5, 6, h, 0, 2027), calendar: cal) } }
        d.care?.washed = at(5, 6, 20, 0, 2027)
        seen += CarePlan.steps(.evening, d, now: at(5, 6, 21, 0, 2027), calendar: cal)
        // Salicylsäure: Test, zum ersten Mal und danach
        for used in [[], [1, 2], [1, 2, 3], [-9, -8, -7, 3]] {
            d.care?.acid = .init(from: Day(2027, 5, 1), used: used.map { Day(2027, 5, 1) + $0 - 1 })
            d.care?.washed = nil
            seen += CarePlan.steps(.evening, d, now: at(5, 6, 21, 0, 2027), calendar: cal)
            d.care?.acid?.wide = true
            seen += CarePlan.steps(.evening, d, now: at(5, 6, 21, 0, 2027), calendar: cal)
        }
    } } }
    for (teeth, rinse) in [(true, true), (false, true), (true, false)] {
        let d = data { ($0.teeth, $0.rinse, $0.floss, $0.balm) = (teeth, rinse, teeth, .init(from: Day(2026, 12, 20))) }
        for m in CareMoment.allCases { seen += CarePlan.steps(m, d, now: at(12, 26, m == .morning ? 8 : 21), calendar: cal) }
    }
    check(Set(seen.map(\.item)) == Set(CareItem.allCases), "Alle Schritte kommen vor")
    for s in seen {
        check((1...3).contains(s.lines.count) && s.zones.isEmpty == (s.mouth || s.title == "Am Unterarm testen") && !s.title.isEmpty, "Form \(s.title)")
        check((s.picture == nil) == (s.item == .drain), "Zu jedem Schritt ein Bild, nur bei der Massage braucht man nichts: \(s.title)")
        for t in s.lines + [s.title, s.then ?? "ok"] {
            check(!t.contains("!") && !t.contains("–") && !t.contains(" - ") && !t.contains("ß ß") && t.count < 100, "Text: \(t)")
        }
        check((s.seconds == nil) == (s.then == nil), "Zähler und Überschrift danach gehören zusammen")
        check(s.seconds == (s.title == "Mit Wasser waschen" ? 15 : [.floss: 90, .rinse: 30, .teeth: 120, .wash: 30, .cool: 30, .drain: 78][s.item]), "Einen Zähler haben nur Spülen, Putzen, Waschen, Kühlen und Massieren: \(s.item)")
    }
    check(seen.filter { $0.title == "Gesicht waschen" }.allSatisfy { s in s.lines.contains { $0.contains("lauwarm") } && s.lines.contains { $0.contains("ohne zu schrubben") } }, "Lauwarm und ohne Schrubben")
    check(seen.filter { $0.item == .serum }.allSatisfy { s in s.lines.joined().contains("Alkohol") && s.lines.joined().contains("Wimpernrand") }, "Serum bleibt weg vom Auge")

    // Der Zähler wandert einmal durchs Gesicht
    let wash = CarePlan.steps(.morning, xmas, now: at(12, 25, 8), calendar: cal)[0]
    let way = stride(from: 0.0, through: 31, by: 0.25).compactMap { wash.zone(after: $0) }
    var order: [CareZone] = []
    for z in way where order.last != z { order.append(z) }
    check(wash.seconds == 30 && order == [.forehead, .nose, .cheeks, .chin], "Reihenfolge beim Waschen: \(order)")
    check(way.filter { $0 == .cheeks }.count > way.filter { $0 == .nose }.count, "Wangen länger als die Nase")
    check(seen.first { $0.item == .cream }?.zone(after: 3) == nil, "Ohne Zähler keine einzelne Stelle")
    for t in stride(from: 0.0, through: 30, by: 0.1) {
        let l = CareZone.allCases.map { wash.light($0, after: t) }
        check(l.allSatisfy { $0 >= 0 && $0 <= 1 } && abs(l.reduce(0, +) - 1) < 0.01, "Das Licht wandert ohne Loch: \(t) \(l)")
    }
    check(wash.light(.forehead, after: 0) == 1 && wash.light(.chin, after: 30) == 1 && wash.light(.eyes, after: 10) == 0, "Fängt an der Stirn an und hört am Kinn auf")

    // Kühlen liegt still, die Massage fängt am Schlüsselbein an und hört am Hals auf
    let plan = CarePlan.steps(.morning, xmas, now: at(12, 25, 8), calendar: cal), cool = plan[1], drain = plan[3]
    check(stride(from: 0.0, through: 31, by: 0.5).allSatisfy { cool.zone(after: $0) == nil && cool.name(after: $0) == "Kühlen" && cool.light(.eyes, after: $0) == 1 && cool.light(.cheeks, after: $0) == 1 && cool.light(.chin, after: $0) == 0 }, "Der Waschlappen bleibt auf Augen und Wangen liegen")
    check(cool.lines.joined().contains("kühlem Wasser") && cool.lines.joined().contains("Eis") && !cool.lines.joined().contains("eiskalt"), "Kühl, nie Eis: \(cool.lines)")
    var names: [String] = []
    for t in stride(from: 0.0, through: 79, by: 0.25) where names.last != drain.name(after: t) { names.append(drain.name(after: t)) }
    check(names == drain.parts && drain.parts.count == drain.route.count && Set(drain.route) == Set(drain.zones), "Massage: \(names)")
    check([12.9, 13.1, 38.9, 39.1, 64.9, 65.1].map { drain.zone(after: $0) } == [.collar, .neck, .chin, .cheeks, .eyes, .neck] && drain.light(.neck, after: 20) == 1 && drain.light(.neck, after: 45) == 0 && drain.light(.neck, after: 78) == 1, "Am Ende nochmal den Hals hinunter")
    check(abs(Double(drain.seconds ?? 0) / Double(drain.parts.count) / CareDrawing.stroke - 5) < 0.001 && drain.lines.joined().contains("fünfmal") && drain.lines.joined().contains("Kehlkopf"), "Fünf Striche je Stelle, nie am Kehlkopf")
    for t in stride(from: 0.0, through: 78, by: 0.1) { check(abs(CareZone.allCases.reduce(0) { $0 + drain.light($1, after: t) } - 1) < 0.01, "Auch hier wandert das Licht ohne Loch: \(t)") }
    check(drain.lines.joined().contains("nicht über Pickel") && drain.lines[2].contains("nur kurz") && drain.lines[2].contains("von allein"), "Ehrlich, wie lange es hält")
    check(CareItem.allCases.filter { !CareItem.owned.contains($0) } == [.floss, .rinse, .teeth, .cool, .acid, .drain, .balm] && Care(from: .today).items.allSatisfy(CareItem.owned.contains), "Ältere Versionen kennen nur vier Schritte")

    // Nasensalbe
    do {
        let on = Care.Balm(from: Day(2026, 12, 20))
        func last(_ m: CareMoment, _ day: Int, _ hour: Int, _ change: (inout Care) -> Void = { _ in }) -> CareStep? {
            CarePlan.steps(m, data { $0.balm = on; change(&$0) }, now: at(12, day, hour), calendar: cal).last
        }
        check(last(.morning, 26, 8)?.item == .balm && last(.evening, 26, 21)?.item == .balm, "Morgens und abends ganz zum Schluss")
        check(last(.workout, 26, 18)?.item != .balm && last(.evening, 26, 21, { $0.balm = nil })?.item != .balm && last(.evening, 26, 21, { $0.balm?.off = true })?.item != .balm, "Nur wenn du sie nimmst")
        check(last(.evening, 26, 21)?.lines.last?.contains("Arzt") == false && last(.evening, 31, 21, { $0.balm?.from = Day(2026, 12, 17) })?.lines.last?.contains("Arzt") == true, "Nach zwei Wochen zum Arzt oder in die Apotheke")
        check(last(.evening, 26, 21)?.product == "tetesept Nasen Heilsalbe" && last(.evening, 26, 21)?.zones == [.nose], "Auf die Nase")
        check(Product.allCases.contains(.balm) && !CareItem.owned.contains(.balm), "Steht nicht in der Liste, die alte Versionen lesen")
    }

    // Die Zeichnung bleibt im Bild, ist links und rechts gleich und springt nie
    func inside(_ l: [Pt]) -> Bool { l.allSatisfy { $0.x > 14 && $0.x < 186 && $0.y > 60 && $0.y < 240 } }
    func paired(_ l: [Pt]) -> Bool { l.allSatisfy { p in l.contains { abs($0.x - (200 - p.x)) < 0.01 && abs($0.y - p.y) < 0.01 } } }
    var before = CareDrawing.cloth(at: 0)
    for t in stride(from: 0.0, through: 3 * CareDrawing.layTime, by: 1.0 / 60) {
        let c = CareDrawing.cloth(at: t)
        check(inside(c.edge + c.hem + c.loop) && paired(c.edge) && c.alpha >= 0 && c.alpha <= 1, "Waschlappen im Bild: \(t)")
        check(abs(c.alpha - before.alpha) < 0.06 && (min(c.alpha, before.alpha) < 0.02 || abs(c.edge[0].y - before.edge[0].y) < 0.8), "Waschlappen springt nicht: \(t)")
        before = c
    }
    check(CareDrawing.cloth(at: nil) == CareDrawing.cloth(at: 3) && CareDrawing.cloth(at: 0).alpha == 0 && stride(from: 2.0, through: 40, by: 0.5).allSatisfy { CareDrawing.cloth(at: $0, held: true) == CareDrawing.cloth(at: nil) }, "Beim Zählen bleibt er liegen")
    var last: [CareDrawing.Glide] = []
    for t in stride(from: 0.0, through: 30, by: 1.0 / 60) {
        let g = CareDrawing.glides(at: t)
        check(inside(g.flatMap(\.trail)) && paired(g.map(\.tip)) && g.allSatisfy { $0.alpha > 0 && $0.alpha <= 1 }, "Finger im Bild: \(t)")
        if g.count == last.count { check(zip(g, last).allSatisfy { ($0.tip - $1.tip).length < 3 }, "Finger gleiten ruhig: \(t)") }
        last = g
    }
    let ears = CareDrawing.glides(at: 1.9, [.cheeks: 1, .neck: 0]), neck = CareDrawing.glides(at: 1.9, [.cheeks: 0, .neck: 1])
    check(ears.count == 6 && neck.count == 4 && ears.allSatisfy { $0.tip.y < 150 } && neck.allSatisfy { $0.tip.y > 205 } && CareDrawing.glides(at: nil).count == 10, "Beim Zählen nur die Stelle, die dran ist")

    // Deutlich röter als sonst: nur Wasser und Creme, und es steht da, was wegfällt
    let sunny = data { $0.serumFrom = Day(2026, 12, 29) }
    func skin(_ d: AppData, _ today: Day, _ red: Double) -> AppData {
        var d = d
        tick(&d, .morning, Day(2026, 12, 29))
        d.skin = (0...6).map { i in SkinEntry(day: today - i, file: "s\(i)", scan: SkinScan(red: i == 0 ? red : 3 + 0.2 * Double(i % 3))) }
        return d
    }
    let calm = skin(sunny, Day(2027, 1, 9), 3.4), hot = skin(sunny, Day(2027, 1, 9), 7), nine = at(1, 9, 8, 0, 2027)
    check(items(.morning, calm, nine) == [.wash, .cool, .serum, .cream, .drain] && items(.morning, hot, nine) == [.wash, .cool, .cream], "Zu rot: ohne Serum und ohne Ausstreichen")
    let shy = CarePlan.steps(.morning, hot, now: nine, calendar: cal)
    check(shy[0].title == "Mit Wasser waschen" && shy[0].product == nil && shy[2].lines[2] == "Augenserum und Massage fallen heute weg, deine Haut ist röter als sonst.", "Und es steht da: \(shy[2].lines[2])")
    var bare = hot; bare.care?.items = [.wash]; bare.care?.serumFrom = nil; bare.care?.serumDue = nil
    let short = CarePlan.steps(.morning, bare, now: nine, calendar: cal)
    check(short.map(\.item) == [.wash, .cool] && short[1].lines[2].hasPrefix("Die Massage fällt heute weg") && short[1].lines[1].contains("Eis kommt nie"), "Ohne Creme steht es beim Kühlen: \(short.last?.lines ?? [])")
    bare.care?.puff = false; bare.care?.items = [.wash, .cream]
    check(CarePlan.steps(.morning, bare, now: nine, calendar: cal).last?.lines.last == "Die Augen lässt du frei.", "Was abgeschaltet ist, fällt auch nicht weg")
    check(items(.evening, hot, at(1, 9, 21, 0, 2027)) == [.wash, .cream] && CarePlan.steps(.evening, hot, now: at(1, 9, 21, 0, 2027), calendar: cal)[1].lines.allSatisfy { !$0.contains("fällt") }, "Abends steht davon nichts")
    var firstHot = hot; firstHot.care?.serumFrom = Day(2027, 1, 9)
    tick(&firstHot, .morning, Day(2027, 1, 9))
    check(CarePlan.serum(firstHot, on: Day(2027, 1, 10)) == .active(first: true), "Blieb das Serum wegen der Rötung weg, kommt das erste Mal erst noch")
    seen += shy + short + CarePlan.steps(.morning, calm, now: nine, calendar: cal)
    for t in (shy + short).flatMap(\.lines) { check(t.count < 100 && !t.contains("  ") && !t.contains("–") && !t.contains("!"), "Text: \(t)") }

    // Das Serum mit Salicylsäure: kommt am 29. Dezember, drei Abende Test, dann jeden dritten Abend
    var peel = data { $0.mild = nil }
    let come = Day(2026, 12, 29)
    check(CarePlan.acid(peel, on: come - 1) == .ordered(come) && CarePlan.acid(peel, on: come) == .ask && CarePlan.acid(AppData(startDay: come), on: come) == .none, "Dienstag fragt die App")
    check(CarePlan.serum(peel, on: come - 1) == .ordered(come) && CarePlan.serum(peel, on: come) == .ask, "Nach dem Augenserum auch")
    peel.care?.serumDue = Day(2026, 12, 28)
    check(CarePlan.serum(peel, on: come - 1) == .ordered(come) && CarePlan.serum(peel, on: come) == .ask, "Auch wenn noch der alte Tag gespeichert ist")
    peel.care?.acid = .init(due: come + 1)
    check(CarePlan.acid(peel, on: come) == .ordered(come + 1), "Noch nicht da: morgen nochmal fragen")
    peel.care?.acid = .init(from: come)
    func night(_ d: Day) -> CarePlan.Night { CarePlan.acid(peel, on: d) }
    func use(_ d: Day) { let l = (peel.care?.acid?.used ?? []) + [d]; peel.care?.acid?.used = l }
    func evening(_ d: Day) -> [CareStep] { CarePlan.steps(.evening, peel, now: at(d.ymd.m, d.ymd.d, 21, 0, d.ymd.y), calendar: cal) }
    check(night(come) == .test(1) && evening(come).map(\.item) == [.wash, .acid, .cream] && evening(come)[0].product == Care.names[.wash], "Beim Test wäschst du normal")
    check(evening(come)[1].title == "Am Unterarm testen" && evening(come)[1].zones.isEmpty && evening(come)[1].lines[1].contains("Abend 1 von 3"), "Erst am Unterarm")
    check(!CarePlan.steps(.morning, peel, now: at(12, 30, 8), calendar: cal).contains { $0.item == .acid } && !CarePlan.steps(.workout, peel, now: at(12, 30, 20), calendar: cal).contains { $0.item == .acid }, "Nie morgens und nicht gleich nach dem Training")
    use(come)
    check(night(come) == .pause(come + 1) && night(come + 1) == .test(2) && !evening(come).contains { $0.item == .acid }, "Einmal pro Abend")
    use(come + 1); use(come + 3)
    check(night(come + 3) == .pause(come + 4) && night(come + 4) == .tonight(first: true), "Nach drei Abenden ins Gesicht")
    let firstTime = evening(come + 4)
    check(firstTime.map(\.item) == [.wash, .acid, .cream] && firstTime[0].title == "Mit Wasser waschen" && firstTime[0].lines[0].contains("In deinem Reiniger steckt auch Salicylsäure") && firstTime[1].zones == [.nose] && firstTime[1].lines[0] == "Fang klein an: ein Tropfen, dünn auf der Nase verteilt.", "Davor nur Wasser, und erst mal nur die Nase: \(firstTime[0].lines)")
    peel.care?.acid?.wide = true
    check(evening(come + 4)[1].zones == [.forehead, .nose, .chin] && evening(come + 4)[1].lines[0].hasPrefix("Der Test war gut."), "Auf Wunsch auch Stirn und Kinn")
    peel.care?.acid?.wide = nil
    check(firstTime[2].lines[0] == "Warte kurz, bis das Serum eingezogen ist." && firstTime[2].lines.count == 3, "Creme erst danach")
    use(come + 4)
    check((5...6).allSatisfy { night(come + $0) == .pause(come + 7) } && night(come + 7) == .tonight(first: false) && night(come + 9) == .tonight(first: false), "Dann jeden dritten Abend, und was ausfällt, bleibt dran")
    check(CarePlan.peels(peel, on: come + 4) && CarePlan.peels(peel, on: come + 11) && !CarePlan.peels(peel, on: come + 12), "Sonnencreme bis eine Woche danach")
    // Schonzeit bis 8. Januar: Der Reiniger war nach dem Training schon dran, dann erst morgen
    let seven = come + 7
    tick(&peel, .workout, seven)
    check(night(seven) == .pause(seven + 1) && seven == Day(2027, 1, 5), "Nur einmal am Tag Salicylsäure, solange die Haut geschont wird")
    peel.care?.mild = come
    check(night(seven) == .tonight(first: false), "Danach geht beides am selben Tag")
    // Sonne: mit Salicylsäure auch im Winter
    peel.care?.items = [.wash, .cream, .sun]
    check(CarePlan.steps(.morning, peel, now: at(1, 6, 8, 0, 2027), calendar: cal).contains { $0.item == .sun } && !CarePlan.steps(.morning, data { $0.items = [.wash, .cream, .sun] }, now: at(1, 6, 8, 0, 2027), calendar: cal).contains { $0.item == .sun }, "Sonnencreme gehört dann dazu")
    // Zu rot
    var sore = peel
    sore.checks = [:]
    sore.skin = (0...6).map { i in SkinEntry(day: seven - i, file: "s\(i)", scan: SkinScan(red: i == 0 ? 7 : 3 + 0.2 * Double(i % 3))) }
    let calmNight = CarePlan.steps(.evening, sore, now: at(1, 5, 21, 0, 2027), calendar: cal)
    check(!calmNight.contains { $0.item == .acid } && calmNight.last?.lines.last == "Die Salicylsäure fällt heute weg, deine Haut ist gerade zu rot." && CarePlan.acidCall(sore, on: seven) == nil, "Auf rote Haut kommt keine Säure: \(calmNight.last?.lines ?? [])")
    // Startseite und Mitteilung
    check(CarePlan.due(peel, now: at(1, 5, 21, 0, 2027), calendar: cal) == .evening && CarePlan.due(data(), now: at(12, 26, 21), calendar: cal) == nil, "An so einem Abend ist die Pflege dran, auch ohne Erinnerung am Abend")
    check(CarePlan.text(.evening, peel, now: at(1, 5, 21, 0, 2027), calendar: cal) == "Vor dem Schlafen: Gesicht und Salicylsäure", "Zeile auf Home")
    check(CarePlan.acidCall(peel, on: seven) == "Heute mit Salicylsäure. Vorher nur mit Wasser waschen." && CarePlan.acidCall(peel, on: come + 5) == nil, "Text am Abend")
    peel.care?.acid?.off = true
    check(night(seven) == .none && evening(seven).map(\.item) == [.wash, .cream], "Weggelassen")

    // Schon probiert und vertragen: ohne Test weiter, und was gerade erst war, zählt
    var brave = data()
    func ask(_ d: Day) -> Bool { CarePlan.asksAcid(brave, on: d) }
    check(!ask(come), "Erst muss es da sein")
    brave.care?.acid = .init(from: come)
    check(!ask(come - 1) && ask(come) && ask(come + 30), "Dann fragt die App einmal")
    brave.care?.acid?.used = [come]
    check(ask(come + 1) && brave.care?.acid?.lately(come + 2) == true && brave.care?.acid?.lately(come + 3) == false, "Auch nach dem ersten Testabend noch")
    var going = brave; going.care?.acid?.tests = CarePlan.tests
    check(!CarePlan.asksAcid(going, on: come + 1) && CarePlan.acid(going, on: come + 1) == .test(2), "Lieber testen: Die Frage ist weg, der Test geht weiter")
    going.care?.acid?.off = true; going.care?.acid?.tests = nil
    check(!CarePlan.asksAcid(going, on: come + 1), "Weggelassen heißt: keine Frage")
    var arm = brave
    arm.care?.acid?.fine(come + 1, face: false)
    check(arm.care?.acid?.tests == 1 && CarePlan.acid(arm, on: come) == .pause(come + 1) && CarePlan.acid(arm, on: come + 1) == .tonight(first: true) && !CarePlan.peels(arm, on: come + 1), "Gestern nur am Arm: heute Abend auf die Nase")
    brave.care?.acid?.fine(come + 1, face: true)
    check(!ask(come + 1) && CarePlan.acid(brave, on: come + 1) == .pause(come + 3) && CarePlan.acid(brave, on: come + 3) == .tonight(first: false) && come + 3 == Day(2027, 1, 1), "Dienstag benutzt, Freitag wieder")
    check(CarePlan.peels(brave, on: come + 7) && !CarePlan.peels(brave, on: come + 8), "Sonnencreme zählt ab da mit")
    var fresh = data { $0.acid = .init(from: come) }
    fresh.care?.acid?.fine(come + 1, face: true)
    check(fresh.care?.acid?.used == [come] && CarePlan.acid(fresh, on: come + 1) == .pause(come + 3), "Benutzt, aber nicht abgehakt: zählt als gestern")
    var late = data { $0.acid = .init(from: come, used: [come]) }
    late.care?.acid?.fine(come + 6, face: false)
    check(late.care?.acid?.tests == 1 && CarePlan.acid(late, on: come + 6) == .tonight(first: true), "Der Test ist länger her: Heute ist das erste Mal im Gesicht")
    var never = data { $0.acid = .init(from: come) }
    never.care?.acid?.fine(come, face: false)
    check(CarePlan.acid(never, on: come) == .tonight(first: true) && !CarePlan.peels(never, on: come + 1), "Noch nie im Gesicht: heute Abend")
    // Sonnencreme fehlt, das steht am Morgen danach dabei. Ist die Haut zu rot, geht das vor.
    let sunless = CarePlan.steps(.morning, brave, now: at(12, 30, 8), calendar: cal).first { $0.item == .cream }
    check(sunless?.lines.last == "Heute Sonnencreme drüber, das Serum macht die Haut empfindlicher für Sonne.", "Hinweis auf Sonnencreme: \(sunless?.lines ?? [])")
    check(CarePlan.steps(.morning, data(), now: at(12, 30, 8), calendar: cal).allSatisfy { s in s.lines.allSatisfy { !$0.contains("Sonnencreme") } }, "Ohne das Serum steht davon nichts da")
    let covered = CarePlan.steps(.morning, data { $0.items = [.wash, .cream, .sun]; $0.acid = brave.care?.acid }, now: at(12, 30, 8), calendar: cal)
    check(covered.last?.item == .sun && covered.first { $0.item == .cream }?.lines.last == "Die Augen lässt du frei.", "Mit Sonnencreme ist es ein eigener Schritt")

    // Zähne und Mundspülung: morgens und abends, vor dem Gesicht, erst spülen und dann putzen
    let clean = data { ($0.teeth, $0.rinse) = (true, true) }
    check(items(.morning, clean, at(12, 26, 8)) == [.rinse, .teeth, .wash, .cool, .cream, .drain] && items(.evening, clean, at(12, 26, 21)) == [.rinse, .teeth, .wash, .cream], "Erst der Mund, dann das Gesicht")
    check(items(.workout, clean, at(12, 26, 17)) == [.wash, .cream] && items(.workout, clean, at(12, 26, 9)).prefix(3) == [.rinse, .teeth, .wash], "Nach dem Training nur, wenn es die Pflege vom Morgen ersetzt")
    check(items(.morning, data { $0.teeth = true }, at(12, 26, 8)).first == .teeth && items(.morning, data { $0.rinse = true }, at(12, 26, 8)).prefix(2) == [.rinse, .wash] && items(.morning, data { ($0.teeth, $0.rinse) = (false, false) }, at(12, 26, 8)).first == .wash, "Beides lässt sich einzeln abschalten")
    let mouth = Array(CarePlan.steps(.evening, clean, now: at(12, 26, 21), calendar: cal).prefix(2))
    check(mouth.allSatisfy { $0.mouth && $0.then == "Jetzt ausspucken" } && mouth.map(\.picture) == [.mouthwash, .toothpaste], "Beide zeigen Zähne statt Gesicht")
    check(mouth[0].lines[1].contains("vor dem Putzen") && mouth[0].lines[2].contains("Spuck alles aus") && mouth[1].lines[2].contains("spül nicht nach"), "Fluorid bleibt drauf")
    check(CarePlan.steps(.evening, data { $0.rinse = true }, now: at(12, 26, 21), calendar: cal)[0].lines[1].contains("halbe Stunde"), "Ohne Putzen danach: eine halbe Stunde nichts essen")
    // Zahnseide nur abends und vor allem anderen, die weiße Zahnpasta nur abends
    let silk = data { ($0.teeth, $0.rinse, $0.floss) = (true, true, true) }
    check(items(.evening, silk, at(12, 26, 21)).prefix(3) == [.floss, .rinse, .teeth] && !items(.morning, silk, at(12, 26, 8)).contains(.floss), "Zahnseide abends zuerst")
    let am = CarePlan.steps(.morning, silk, now: at(12, 26, 8), calendar: cal).first { $0.item == .teeth }!
    check(am.product == nil && am.picture == .brush && mouth[1].product == "Dontodent Brillant Weiß", "Morgens normale Zahnpasta, abends die weiße")
    let elmex = CarePlan.steps(.morning, data { $0.teeth = true; $0.rename(.teeth, "Elmex") }, now: at(12, 26, 8), calendar: cal).first { $0.item == .teeth }!
    check(elmex.product == "Elmex" && elmex.picture == .toothpaste, "Eigene Zahnpasta morgens und abends")
    var quarters: [String] = []
    for t in stride(from: 0.0, through: 121, by: 0.5) where quarters.last != mouth[1].name(after: t) { quarters.append(mouth[1].name(after: t)) }
    check(quarters == ["Oben rechts", "Oben links", "Unten links", "Unten rechts"] && [0, 29.9, 30, 60, 90, 120].map { mouth[1].part(after: $0) } == [0, 0, 1, 2, 3, 3] && mouth[0].part(after: 3) == nil && mouth[0].name(after: 3) == "Mundspülung", "Jedes Viertel eine halbe Minute: \(quarters)")
    check(CarePlan.text(.evening, clean, now: at(12, 26, 21), calendar: cal) == "Vor dem Schlafen: Zähne, waschen, eincremen" && CarePlan.text(.morning, clean, now: at(12, 26, 8), calendar: cal) == "Zähne, waschen, eincremen", "Zeile auf Home")
    let sour = data { ($0.teeth, $0.rinse) = (true, true); $0.acid = .init(from: come, used: [come - 5], tests: 0) }
    check(CarePlan.text(.evening, sour, now: at(12, 29, 21), calendar: cal) == "Vor dem Schlafen: Zähne, Gesicht, Salicylsäure", "Mit Salicylsäure kürzer: \(CarePlan.text(.evening, sour, now: at(12, 29, 21), calendar: cal))")
    // Alle Zeilen, die auf Home stehen können: Sie müssen in eine Zeile passen
    for teeth in [true, false] { for list in [[CareItem.wash, .cream, .sun], [.wash, .cream], [.cream], []] { for used in [nil, [], [come]] as [[Day]?] {
        let d = data { ($0.teeth, $0.items, $0.serumFrom) = (teeth, list, come); $0.acid = used.map { .init(from: come, used: $0, tests: 1) } }
        for (m, h) in [(CareMoment.morning, 8), (.workout, 17), (.evening, 21)] {
            let t = CarePlan.text(m, d, now: at(7, 3, h, 0, 2027), calendar: cal)
            check(t.count <= 46 && !t.hasSuffix(": "), "Zeile auf Home: \(t)")
        }
    } } }
    check(due(clean, at(12, 26, 21)) == .evening && due(clean, at(12, 26, 18)) == nil && due(data { $0.rinse = true }, at(12, 26, 21)) == nil, "Mit Zähneputzen ist jeder Abend dran")
    var fed = clean
    fed.care?.washed = at(12, 26, 19)
    check(items(.evening, fed, at(12, 26, 21)) == [.rinse, .teeth, .cream], "Schon gewaschen: Die Zähne bleiben")
    let plain = try! JSONEncoder().encode(Care(from: come))
    check(!String(decoding: plain, as: UTF8.self).contains("teeth") && (try? JSONDecoder().decode(Care.self, from: plain)) == Care(from: come), "In alten Daten steht dazu nichts, und sie lassen sich weiter lesen")
    check((try? JSONDecoder().decode(Care.self, from: JSONEncoder().encode(brave.care))) == brave.care && (try? JSONDecoder().decode(Care.self, from: JSONEncoder().encode(clean.care))) == clean.care, "Alles bleibt gespeichert")

    // Die Zähne: 28, jedes Viertel sieben, links wie rechts, nichts überlappt, und die Bürste springt nur zwischen oben und unten
    let teeth = MouthDrawing.teeth, w = MouthDrawing.width, h = MouthDrawing.height
    check(teeth.count == 28 && teeth.allSatisfy { $0.p.allSatisfy { $0.x > 1 && $0.x < w - 1 && $0.y > 1 && $0.y < h - 1 } }, "Alle Zähne im Bild")
    check((0..<28).allSatisfy { n in let m = teeth[n].mid; return (m.x > w / 2) == (n / 7 == 0 || n / 7 == 3) && (m.y < h / 2) == (n < 14) }, "Oben rechts, oben links, unten links, unten rechts")
    check((0..<14).allSatisfy { n in abs(teeth[n].mid.x + teeth[13 - n].mid.x - w) < 0.001 && abs(teeth[n].mid.y - teeth[13 - n].mid.y) < 0.001 }, "Links wie rechts")
    for n in 0..<27 where n != 13 {
        let gap = teeth[n].p.flatMap { a in teeth[n + 1].p.map { (a - $0).length } }.min() ?? 0
        check(gap > 0.7 && gap < 4, "Lücke zwischen Zahn \(n) und \(n + 1): \(gap)")
    }
    var spot = MouthDrawing.brush(0, 0)
    for k in 1...3600 {
        let t = Double(k) / 3600, q = MouthDrawing.brush(t, t * 120), n = min(27, Int(t * 28))
        check((q - spot).length < 1.4 || (13...14).contains(n), "Die Bürste gleitet: \(t)")
        check(q.x > 0 && q.x < w && q.y > 0 && q.y < h, "Die Bürste bleibt im Bild: \(t)")
        spot = q
    }
    check((0..<28).allSatisfy { MouthDrawing.clean($0, 0) == 0 && MouthDrawing.clean($0, 1) == 1 } && MouthDrawing.clean(6, 0.25) == 1 && MouthDrawing.clean(7, 0.25) == 0, "Nach jeder halben Minute ist ein Viertel sauber")
    check(stride(from: 0.0, through: 6, by: 0.05).allSatisfy { c in (0..<28).allSatisfy { (0...1).contains(MouthDrawing.swish($0, c)) } && (0..<28).map { MouthDrawing.swish($0, c) }.max()! > 0.5 }, "Beim Spülen ist immer irgendwo Licht")

    // Die ersten zwei Wochen: morgens nur Wasser, der Reiniger höchstens einmal am Tag
    func first(_ m: CareMoment, _ d: AppData, _ now: Date) -> CareStep { CarePlan.steps(m, d, now: now, calendar: cal)[0] }
    var soft = data { $0.mild = nil; $0.evening = true }
    let dawnWash = first(.morning, soft, at(12, 28, 8))
    check(dawnWash.title == "Mit Wasser waschen" && dawnWash.lines[0] == "Nur lauwarmes Wasser, kein Reiniger. Den nimmst du abends." && dawnWash.product == nil && dawnWash.seconds == 15 && dawnWash.then == "Jetzt abtupfen", "Morgens nur Wasser: \(dawnWash)")
    check(items(.morning, soft, at(12, 28, 8)) == [.wash, .cool, .cream, .drain], "Der Rest bleibt")
    check(first(.evening, soft, at(12, 28, 21)).product == "CeraVe Porentiefe Reinigung" && first(.workout, soft, at(12, 28, 17)).title == "Gesicht waschen" && first(.workout, soft, at(12, 28, 9)).product != nil, "Abends und nach dem Training mit Reiniger")
    tick(&soft, .workout, Day(2026, 12, 28))
    check(first(.evening, soft, at(12, 28, 22)).lines[0] == "Nur lauwarmes Wasser. Der Reiniger war heute schon dran." && first(.evening, soft, at(12, 29, 1)).title == "Mit Wasser waschen", "Nach dem Training schon benutzt: abends reicht Wasser, auch nach Mitternacht")
    check(first(.workout, soft, at(12, 28, 19)).title == "Mit Wasser waschen" && first(.evening, soft, at(12, 29, 21)).title == "Gesicht waschen", "Zweites Training am selben Tag auch, morgen wieder mit Reiniger")
    check(first(.morning, soft, at(1, 8, 8, 0, 2027)).seconds == 15 && first(.morning, soft, at(1, 9, 8, 0, 2027)).title == "Gesicht waschen" && first(.morning, soft, at(1, 9, 8, 0, 2027)).seconds == 30, "Bis einschließlich 8. Januar, danach wie vorher")
    var both2 = soft; both2.checks = [:]; tick(&both2, .workout, Day(2027, 1, 9))
    check(first(.evening, both2, at(1, 9, 22, 0, 2027)).title == "Gesicht waschen", "Danach darf er auch zweimal dran sein")
    check(first(.morning, data { $0.mild = nil; $0.items = [.cream] }, at(12, 28, 8)).title == "Gesicht waschen", "Ohne Reiniger gibt es nichts wegzulassen")
    var set = Care(from: Day(2026, 12, 25))
    check(set.isMild(Day(2027, 1, 8)) && !set.isMild(Day(2027, 1, 9)), "Vorgabe")
    set.setMild(false, today: Day(2026, 12, 26)); check(!set.isMild(Day(2026, 12, 26)) && set.mild == Day(2026, 12, 25), "Ausgeschaltet gilt sofort")
    set.setMild(true, today: Day(2026, 12, 27)); check(set.mild == nil, "Wieder an: wie vorgegeben")
    set.setMild(true, today: Day(2027, 3, 1)); check(set.isMild(Day(2027, 3, 14)) && !set.isMild(Day(2027, 3, 15)), "Später nochmal: zwei Wochen")

    // Produkte beim Namen, so wie sie auf der Flasche stehen
    let named = CarePlan.steps(.morning, data { $0.items = [.wash, .cream, .sun]; $0.serumFrom = Day(2027, 5, 3) }, now: at(5, 6, 8, 0, 2027), calendar: cal)
    check(named.map(\.product) == ["CeraVe Porentiefe Reinigung", nil, "alverde Eye Caffeine Shot", "CeraVe Feuchtigkeitslotion", nil, nil], "Vorgegebene Namen: \(named.map(\.product))")
    var own = Care(from: Day(2026, 12, 25))
    own.rename(.cream, " Andere Creme "); own.rename(.sun, "LSF 50"); own.rename(.serum, "")
    check(own.product(.cream) == "Andere Creme" && own.product(.sun) == "LSF 50" && own.product(.serum) == nil && own.product(.wash) == Care.names[.wash], "Eigene Namen, leer heißt ohne")
    check((try? JSONDecoder().decode(Care.self, from: JSONEncoder().encode(own))) == own, "Namen bleiben gespeichert")
    own.rename(.cream, Care.names[.cream]!); own.rename(.sun, ""); own.rename(.serum, Care.names[.serum]!)
    check(own == Care(from: Day(2026, 12, 25)), "Wie vorgegeben heißt: nichts gespeichert")

    // Augenserum: bestellt, nachfragen, da
    check(CarePlan.serum(AppData(startDay: Day(2026, 12, 23)), on: Day(2026, 12, 28)) == .none, "Nicht eingerichtet")
    check(CarePlan.serum(xmas, on: Day(2026, 12, 28)) == .ordered(Day(2026, 12, 29)), "Kommt am 29.")
    check(CarePlan.serum(xmas, on: Day(2026, 12, 29)) == .ask && CarePlan.serum(xmas, on: Day(2027, 1, 9)) == .ask, "Ab dem 29. fragt die App")
    check(CarePlan.serum(data { $0.serumDue = nil }, on: Day(2026, 12, 28)) == .none, "Abgewählt")
    check(CarePlan.serumStart(xmas, now: at(12, 28, 8), calendar: cal) == Day(2026, 12, 28), "Morgens da, dann gleich dabei")
    check(CarePlan.serumStart(xmas, now: at(12, 28, 18), calendar: cal) == Day(2026, 12, 29), "Abends da, dann ab morgen")
    var early = xmas
    tick(&early, .morning, Day(2026, 12, 28))
    check(CarePlan.serumStart(early, now: at(12, 28, 9), calendar: cal) == Day(2026, 12, 29), "Morgen schon gemacht, dann ab morgen")
    var drops = data { $0.serumFrom = Day(2026, 12, 29) }
    check(CarePlan.serum(drops, on: Day(2026, 12, 28)) == .soon(Day(2026, 12, 29)) && items(.morning, drops, at(12, 28, 8)) == [.wash, .cool, .cream, .drain], "Einen Tag vorher noch nicht")
    check(CarePlan.serum(drops, on: Day(2026, 12, 29)) == .active(first: true) && items(.morning, drops, at(12, 29, 8)) == [.wash, .cool, .serum, .cream, .drain], "Erstes Mal")
    let first = CarePlan.steps(.morning, drops, now: at(12, 29, 8), calendar: cal)[2]
    check(first.lines[0].contains("nur ganz wenig") && first.lines[2].contains("Brennt es"), "Beim ersten Mal vorsichtig")
    check(CarePlan.serum(drops, on: Day(2026, 12, 31)) == .active(first: true), "Zwei Tage vergessen: immer noch das erste Mal")
    tick(&drops, .morning, Day(2026, 12, 29))
    check(CarePlan.serum(drops, on: Day(2026, 12, 29)) == .active(first: true) && CarePlan.serum(drops, on: Day(2026, 12, 30)) == .active(first: false), "Danach normal")
    check(items(.evening, drops, at(12, 30, 21)) == [.wash, .cream] && items(.workout, drops, at(12, 30, 17)) == [.wash, .cream], "Serum nur morgens")

    // Sonnencreme nur, wenn der UV-Index 3 erreichen kann
    check((1...12).filter { CarePlan.sunny(Day(2027, $0, 15)) } == [3, 4, 5, 6, 7, 8, 9], "Von März bis September")
    let sun = data { $0.items = [.wash, .cream, .sun]; $0.serumFrom = Day(2026, 12, 29) }
    check(items(.morning, sun, at(2, 28, 8, 0, 2027)) == [.wash, .cool, .serum, .cream, .drain], "Im Winter keine Sonnencreme")
    check(items(.morning, sun, at(3, 1, 8, 0, 2027)) == [.wash, .cool, .serum, .cream, .drain, .sun] && items(.evening, sun, at(7, 1, 21, 0, 2027)) == [.wash, .cream], "Ab März morgens, nie abends")

    // Was gerade dran ist
    check(due(AppData(startDay: Day(2026, 12, 23)), at(12, 25, 8)) == nil, "Nicht eingerichtet, nichts dran")
    check(due(xmas, at(12, 25, 8)) == .morning && due(xmas, at(12, 25, 16, 59)) == .morning && due(xmas, at(12, 25, 17)) == nil, "Morgen bis 17 Uhr")
    check(due(xmas, at(12, 25, 3, 30)) == nil && due(xmas, at(12, 25, 4)) == .morning, "Nachts ist noch nicht Morgen")
    check(due(xmas, at(12, 25, 21)) == nil, "Abends nur, wenn du es willst")
    let night = data { $0.evening = true }
    check(due(night, at(12, 25, 19, 29)) == nil && due(night, at(12, 25, 19, 30)) == .evening && due(night, at(12, 26, 1)) == .evening, "Abend ab 19:30 bis nach Mitternacht")
    var slept = night
    tick(&slept, .evening, Day(2026, 12, 25))
    check(due(slept, at(12, 25, 22)) == nil && due(slept, at(12, 26, 1)) == nil && due(slept, at(12, 26, 21)) == .evening, "Abend erledigt gilt bis vier Uhr nachts")
    check(CarePlan.day(.evening, now: at(12, 26, 1), calendar: cal) == Day(2026, 12, 25) && CarePlan.day(.morning, now: at(12, 26, 1), calendar: cal) == Day(2026, 12, 26), "Nach Mitternacht zählt der Abend noch zu gestern")

    // Nach dem Training
    var gym = data { $0.sweat = at(12, 25, 17); $0.evening = true }
    check(due(gym, at(12, 25, 17, 1)) == .workout && due(gym, at(12, 25, 19, 59)) == .workout && due(gym, at(12, 25, 20)) == .evening, "Drei Stunden lang nach dem Training")
    gym.care?.washed = at(12, 25, 17, 20)
    tick(&gym, .workout, Day(2026, 12, 25))
    check(due(gym, at(12, 25, 17, 30)) == nil, "Gewaschen, nichts mehr dran")
    check(items(.evening, gym, at(12, 25, 21)) == [.cream], "Abends nicht nochmal waschen")
    check(CarePlan.steps(.evening, gym, now: at(12, 25, 21), calendar: cal)[0].lines[0].contains("schon"), "Und es steht da, warum")
    check(items(.evening, gym, at(12, 25, 21, 30)) == [.wash, .cream], "Nach vier Stunden wieder waschen")
    gym.care?.sweat = at(12, 25, 20, 30)
    check(due(gym, at(12, 25, 20, 40)) == .workout && items(.evening, gym, at(12, 25, 21)) == [.wash, .cream], "Nochmal trainiert, nochmal waschen")
    var only = data { $0.items = [.wash]; $0.evening = true; $0.washed = at(12, 25, 18); $0.sweat = at(12, 25, 17, 40) }
    check(due(only, at(12, 25, 20)) == nil, "Schon gewaschen und keine Creme: nichts zu tun")
    only.care?.washed = nil
    tick(&only, .workout, Day(2026, 12, 25))
    check(!CarePlan.steps(.evening, only, now: at(12, 25, 20), calendar: cal).isEmpty && due(only, at(12, 25, 18)) == nil, "Haken ohne Uhrzeit zählt auch")

    // Morgens oder abends trainiert: einmal waschen reicht für beides
    let dawn = data { $0.sweat = at(12, 30, 9); $0.serumFrom = Day(2026, 12, 29); $0.items = [.wash, .cream, .sun] }
    check(due(dawn, at(12, 30, 9, 10)) == .workout && items(.workout, dawn, at(12, 30, 9, 10)) == [.wash, .cool, .serum, .cream, .drain], "Nach dem Morgentraining gleich alles vom Morgen")
    check(CarePlan.covers(.workout, now: at(12, 30, 9), calendar: cal) == [.workout, .morning] && CarePlan.covers(.workout, now: at(12, 30, 17), calendar: cal) == [.workout], "Zählt morgens doppelt, nachmittags nicht")
    check(CarePlan.covers(.workout, now: at(12, 30, 20), calendar: cal) == [.workout, .evening] && CarePlan.covers(.morning, now: at(12, 30, 9), calendar: cal) == [.morning], "Abends auch")
    var both = dawn
    tick(&both, .morning, Day(2026, 12, 30))
    check(items(.workout, both, at(12, 30, 11)) == [.wash, .cream], "Serum, Kühlen und Ausstreichen nicht zweimal am Tag")

    // Spät trainiert: Zähne und Serum gehören dazu, und der Abend gilt erst als geschafft, wenn sie dran waren
    var owl = data { ($0.teeth, $0.rinse, $0.floss) = (true, true, true); $0.sweat = at(1, 2, 0, 30, 2027) }
    let owlNow = at(1, 2, 0, 56, 2027)
    check(due(owl, owlNow) == .evening && items(.evening, owl, owlNow) == [.floss, .rinse, .teeth, .wash, .cream], "Nach Mitternacht trainiert: die ganze Pflege vom Abend")
    check(CarePlan.card(owl, now: owlNow, calendar: cal)?.text == "Vor dem Schlafen: Zähne, waschen, eincremen", "So steht es auf Home: \(CarePlan.card(owl, now: owlNow, calendar: cal)?.text ?? "")")
    owl.care?.washed = owlNow
    tick(&owl, .evening, Day(2027, 1, 1))
    check(due(owl, owlNow) == nil && CarePlan.card(owl, now: owlNow, calendar: cal)?.text == "Geschafft", "Danach ist Ruhe")
    // Bis vier Uhr läuft der alte Tag, ein Training zählt bis sieben Uhr dazu
    let newYear = Day(2027, 1, 1), hours = [(0, 0), (3, 59), (4, 0), (6, 59), (7, 0), (23, 59)].map { at(1, 2, $0.0, $0.1, 2027) }
    check(hours.map { Day.lived($0, calendar: cal) - newYear } == [0, 0, 1, 1, 1, 1] && hours.map { Day.trained($0, calendar: cal) - newYear } == [0, 0, 0, 0, 1, 1], "Tageswechsel")
    owl.care?.sweat = at(1, 2, 1, 10, 2027)
    check(due(owl, at(1, 2, 1, 20, 2027)) == .workout, "Nach den Zähnen nochmal trainiert: nur waschen")
    var eve = data { $0.teeth = true; $0.sweat = at(12, 25, 20) }
    check(due(eve, at(12, 25, 20, 10)) == .workout && CarePlan.ticks(.workout, eve, now: at(12, 25, 20, 10), calendar: cal) == [.workout], "Früher am Abend erst waschen, der Abend bleibt offen")
    eve.care?.washed = at(12, 25, 20, 15)
    tick(&eve, .workout, Day(2026, 12, 25))
    check(due(eve, at(12, 25, 22)) == .evening && items(.evening, eve, at(12, 25, 22)) == [.teeth, .cream], "Die Zähne kommen vor dem Schlafen noch")
    check(CarePlan.ticks(.workout, data { $0.evening = true }, now: at(12, 30, 20), calendar: cal) == [.workout, .evening], "Ohne Zähne und Serum zählt es für beides")

    // Nachts nach dem Training gewaschen und der Haken liegt auf heute: Der Morgen ist trotzdem noch offen
    var mid = data { ($0.teeth, $0.rinse, $0.floss) = (true, true, true) }
    tick(&mid, .workout, Day(2027, 1, 2))
    let lunch = CarePlan.card(mid, now: at(1, 2, 13, 44, 2027), calendar: cal)
    check(lunch?.moment == .morning && lunch?.done == false && lunch?.now == true, "Mittags steht noch der Morgen da: \(lunch?.text ?? "")")
    check(items(.morning, mid, at(1, 2, 13, 44, 2027)).first == .rinse, "Und der fängt nicht mit Zahnseide an")
    check(CarePlan.card(mid, now: at(1, 2, 18, 0, 2027), calendar: cal)?.done == false, "Nur nach dem Training gewaschen reicht nicht, solange abends die Zähne kommen")
    tick(&mid, .morning, Day(2027, 1, 2))
    check(CarePlan.card(mid, now: at(1, 2, 18, 0, 2027), calendar: cal)?.text == "Geschafft", "Morgen geschafft, bis zum Abend ist Ruhe")

    do {
        // Bei Papa kommt nur, was es dort gibt
        var papa = data { ($0.teeth, $0.rinse, $0.floss) = (true, true, true); $0.serumFrom = Day(2026, 12, 29); $0.mild = Day(2026, 12, 30); $0.acid = Care.Acid(from: Day(2026, 12, 29), tests: 0) }
        let (am, pm) = (at(1, 2, 8, 0, 2027), at(1, 2, 21, 0, 2027))
        let athome = items(.morning, papa, am)
        check(athome.contains(.serum) && items(.evening, papa, pm).contains(.acid), "Zu Hause alles")
        papa.placeFor[Day(2027, 1, 2).iso] = .dad
        check(items(.morning, papa, am) == athome.filter { $0 != .serum }, "Ohne Nachfrage fehlt nur das Augenserum")
        for i in [CareItem.floss, .rinse, .cream, .acid, .wash] { papa.care?.miss(i, true) }
        check(items(.evening, papa, pm) == [.teeth, .wash] && CarePlan.acidCall(papa, on: Day(2027, 1, 2)) == nil, "Nichts da: Zähne putzen und mit Wasser waschen")
        let plain = CarePlan.steps(.evening, papa, now: pm, calendar: cal)[1]
        check(plain.product == nil && plain.picture == .water && plain.lines[0].contains("zu Hause") && !CarePlan.optional(plain), "Waschen mit Wasser")
        papa.care?.miss(.serum, false); papa.care?.miss(.cream, false)
        check(items(.morning, papa, am).contains(.serum) && items(.evening, papa, pm) == [.teeth, .wash, .cream], "Gekauft, also wieder dabei")
        check(items(.evening, papa, at(1, 3, 21, 0, 2027)).contains(.floss), "Am nächsten Tag zu Hause wieder alles")
    }

    // Krafttraining erkennen
    func session(_ sets: Int, _ minutes: Int) -> Session {
        Session(day: Day(2026, 12, 25), focus: .push, place: .home, minutes: minutes, logs: [ExerciseLog(id: "bench", target: 8, sets: (0..<sets).map { _ in SetLog(reps: 8, load: 20, level: 0) })])
    }
    check(CarePlan.counts(session(6, 3)) && CarePlan.counts(session(1, 15)) && !CarePlan.counts(session(5, 14)), "Sechs Sätze oder 15 Minuten")
    check(!CarePlan.same(nil, at(12, 25, 17)) && CarePlan.same(at(12, 25, 17), at(12, 25, 17, 44)) && !CarePlan.same(at(12, 25, 17), at(12, 25, 17, 45)), "Dasselbe Training zählt einmal")
    check(CarePlan.same(at(12, 25, 17), at(12, 25, 16, 50)), "Die Fitbit meldet sich später mit einem früheren Ende")
    check(CarePlan.remind(at(12, 25, 17), now: at(12, 25, 17)) == at(12, 25, 17, 10), "Zehn Minuten danach")
    check(CarePlan.remind(at(12, 25, 17), now: at(12, 25, 17, 40)) == at(12, 25, 17, 40).addingTimeInterval(5) && CarePlan.remind(at(12, 25, 14), now: at(12, 25, 17)) == nil, "Spät erfahren: gleich, nach drei Stunden gar nicht")

    // Karte auf der Startseite
    func card(_ d: AppData, _ now: Date) -> CarePlan.Card? { CarePlan.card(d, now: now, calendar: cal) }
    check(card(AppData(startDay: Day(2026, 12, 23)), at(12, 25, 8)) == nil, "Erst einrichten")
    check(card(xmas, at(12, 25, 8)) == CarePlan.Card(moment: .morning, text: "Waschen und eincremen", done: false, now: true), "Karte morgens")
    check(card(sun, at(3, 9, 8, 0, 2027))?.text == "Waschen, Augenserum, eincremen, Sonnencreme", "Karte mit allem, ohne Kühlen und Ausstreichen")
    check(card(xmas, at(12, 25, 18)) == CarePlan.Card(moment: .evening, text: "Vor dem Schlafen: waschen und eincremen", done: false, now: false), "Nachmittags geht der Haken noch")
    check(card(data { $0.sweat = at(12, 25, 17) }, at(12, 25, 17, 5)) == CarePlan.Card(moment: .workout, text: "Nach dem Training: waschen und eincremen", done: false, now: true), "Karte nach dem Training")
    check(card(gym, at(12, 25, 18))?.done == false, "Nach dem Training gewaschen, der Abend fehlt noch")
    var all = gym
    tick(&all, .morning, Day(2026, 12, 25))
    check(card(all, at(12, 25, 18))?.done == true && card(all, at(12, 25, 18))?.text == "Geschafft", "Karte nach dem Haken")

    // Einrichten
    check(CarePlan.start(xmas, today: Day(2026, 12, 24)) == Day(2026, 12, 24), "Zählt ab heute")
    var star = AppData(startDay: Day(2026, 12, 23))
    let thursday = Day(2026, 12, 24)
    star.week = Array(repeating: .rest, count: 7)
    star.faces = [FaceEntry(day: thursday, angle: .front, guided: true, file: "x")]
    star.checks[thursday.iso] = DayChecks(creatine: true)
    check(Ascent.full(star, thursday) && CarePlan.start(star, today: thursday) == thursday + 1, "Heute schon alles geschafft: ab morgen")
    star.care = Care(from: CarePlan.start(star, today: thursday))
    check(Ascent.full(star, thursday) && !Ascent.full(star, thursday + 1), "Der Stern von heute bleibt")

    // Mitteilungen führen zur richtigen Anleitung
    check(CareRouter.moment("care-workout") == .workout && CareRouter.moment("care-evening-3") == .evening && CareRouter.moment("morning-5") == .morning, "Kennungen")
    check(CareRouter.moment("rest") == nil && CareRouter.moment("expiry") == nil && CareRouter.moment("sunday") == nil, "Andere Mitteilungen öffnen nichts")
    MainActor.assumeIsolated {
        let r = CareRouter()
        r.tapped("care-workout", AppData(startDay: thursday)); check(r.open == nil, "Ohne Pflege geht nichts auf")
        r.tapped("care-workout", xmas); check(r.open == .workout, "Nach dem Training")
        var d = xmas
        d.checks[Day(Date()).iso] = DayChecks(care: [.morning])
        r.open = nil
        r.tapped("morning-2", d); check(r.open == nil, "Morgens schon fertig: nur die Startseite")
        r.tapped("morning-2", xmas); check(r.open == .morning, "Morgens")
        r.keep(.init(moment: .morning, step: 2)); check(r.resume(.morning)?.step == 2 && r.resume(.evening) == nil, "Macht da weiter, wo du warst")
        check(r.resume(.morning, now: Date().addingTimeInterval(1000)) == nil, "Nach einer Viertelstunde von vorn")
    }

    // Ältere Dateien ohne das neue Feld bleiben lesbar
    let old = #"{"from":"2026-12-24","items":["wash","cream"],"serumDue":"2026-12-28","afterWorkout":true,"evening":false}"#
    check((try? JSONDecoder().decode(Care.self, from: Data(old.utf8))) == Care(from: Day(2026, 12, 24), serumDue: Day(2026, 12, 28)), "Alte Pflege lesbar, mit Schonzeit und Namen aus der Vorgabe")
    let off = try? JSONEncoder().encode(Care(from: Day(2026, 12, 24), puff: false))
    check(off.flatMap { try? JSONDecoder().decode(Care.self, from: $0) }?.puff == false && (try? JSONEncoder().encode(Care(from: Day(2026, 12, 24)))).map { !String(decoding: $0, as: UTF8.self).contains("puff") } == true, "Der Schalter bleibt aus, und an schreibt er nichts Neues")
    let full = data { $0.sweat = at(12, 25, 17); $0.washed = at(12, 25, 18); $0.serumFrom = Day(2026, 12, 29) }
    check((try? JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(full))) == full, "Pflege speichern und laden")

    // Quellen
    let f = Science.skin
    check(f.count == 14 && Set(f.map(\.id)).count == f.count, "Vierzehn Quellen, jede nur einmal")
    for x in f {
        check(x.url.hasPrefix("https://") && URL(string: x.url) != nil && x.source.contains(where: \.isNumber) && x.claim.count <= 380 && x.meaning.count <= 330, "Quelle \(x.id): \(x.claim.count) und \(x.meaning.count) Zeichen")
        check(![x.topic, x.claim, x.meaning].contains { $0.isEmpty || $0.contains("!") || $0.contains("–") || $0.contains(" - ") }, "Text \(x.id)")
    }
}
