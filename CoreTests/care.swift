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
    } } }
    check(Set(seen.map(\.item)) == Set(CareItem.allCases), "Alle Schritte kommen vor")
    for s in seen {
        check((1...3).contains(s.lines.count) && !s.zones.isEmpty && !s.title.isEmpty, "Form \(s.title)")
        for t in s.lines + [s.title, s.then ?? "ok"] {
            check(!t.contains("!") && !t.contains("–") && !t.contains(" - ") && !t.contains("ß ß") && t.count < 100, "Text: \(t)")
        }
        check((s.seconds == nil) == (s.then == nil), "Zähler und Überschrift danach gehören zusammen")
        check(s.seconds == [.wash: 30, .cool: 30, .drain: 45][s.item], "Einen Zähler haben nur Waschen, Kühlen und Ausstreichen: \(s.item)")
    }
    check(seen.filter { $0.item == .wash }.allSatisfy { s in s.lines.contains { $0.contains("lauwarm") } && s.lines.contains { $0.contains("ohne zu schrubben") } }, "Lauwarm und ohne Schrubben")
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

    // Kühlen liegt still, Ausstreichen geht erst zu den Ohren und dann den Hals hinunter
    let plan = CarePlan.steps(.morning, xmas, now: at(12, 25, 8), calendar: cal), cool = plan[1], drain = plan[3]
    check(stride(from: 0.0, through: 31, by: 0.5).allSatisfy { cool.zone(after: $0) == nil && cool.name(after: $0) == "Kühlen" && cool.light(.eyes, after: $0) == 1 && cool.light(.cheeks, after: $0) == 1 && cool.light(.chin, after: $0) == 0 }, "Der Waschlappen bleibt auf Augen und Wangen liegen")
    check(cool.lines.joined().contains("kühlem Wasser") && cool.lines.joined().contains("Eis") && !cool.lines.joined().contains("eiskalt"), "Kühl, nie Eis: \(cool.lines)")
    var names: [String] = []
    for t in stride(from: 0.0, through: 46, by: 0.25) where names.last != drain.name(after: t) { names.append(drain.name(after: t)) }
    check(names == ["Zu den Ohren", "Den Hals hinunter"] && drain.zone(after: 24.9) == .cheeks && drain.zone(after: 25.1) == .neck, "Ausstreichen: \(names)")
    for t in stride(from: 0.0, through: 45, by: 0.1) { check(abs(CareZone.allCases.reduce(0) { $0 + drain.light($1, after: t) } - 1) < 0.01, "Auch hier wandert das Licht ohne Loch: \(t)") }
    check(drain.lines.joined().contains("nicht über Pickel") && drain.lines[2].contains("nur kurz") && drain.lines[2].contains("von allein"), "Ehrlich, wie lange es hält")
    check(CareItem.allCases.filter { !CareItem.owned.contains($0) } == [.cool, .drain] && Care(from: .today).items.allSatisfy(CareItem.owned.contains), "Ältere Versionen kennen nur vier Schritte")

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
    for t in stride(from: 0.0, through: 12, by: 1.0 / 60) {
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
    check(shy[0].title == "Mit Wasser waschen" && shy[0].product == nil && shy[2].lines[2] == "Augenserum und Ausstreichen fallen heute weg, deine Haut ist röter als sonst.", "Und es steht da: \(shy[2].lines[2])")
    var bare = hot; bare.care?.items = [.wash]; bare.care?.serumFrom = nil; bare.care?.serumDue = nil
    let short = CarePlan.steps(.morning, bare, now: nine, calendar: cal)
    check(short.map(\.item) == [.wash, .cool] && short[1].lines[2].hasPrefix("Ausstreichen fällt heute weg") && short[1].lines[1].contains("Eis kommt nie"), "Ohne Creme steht es beim Kühlen: \(short.last?.lines ?? [])")
    bare.care?.puff = false; bare.care?.items = [.wash, .cream]
    check(CarePlan.steps(.morning, bare, now: nine, calendar: cal).last?.lines.last == "Die Augen lässt du frei.", "Was abgeschaltet ist, fällt auch nicht weg")
    check(items(.evening, hot, at(1, 9, 21, 0, 2027)) == [.wash, .cream] && CarePlan.steps(.evening, hot, now: at(1, 9, 21, 0, 2027), calendar: cal)[1].lines.allSatisfy { !$0.contains("fällt") }, "Abends steht davon nichts")
    var firstHot = hot; firstHot.care?.serumFrom = Day(2027, 1, 9)
    tick(&firstHot, .morning, Day(2027, 1, 9))
    check(CarePlan.serum(firstHot, on: Day(2027, 1, 10)) == .active(first: true), "Blieb das Serum wegen der Rötung weg, kommt das erste Mal erst noch")
    seen += shy + short + CarePlan.steps(.morning, calm, now: nine, calendar: cal)
    for t in (shy + short).flatMap(\.lines) { check(t.count < 100 && !t.contains("  ") && !t.contains("–") && !t.contains("!"), "Text: \(t)") }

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
    check(CarePlan.serum(xmas, on: Day(2026, 12, 27)) == .ordered(Day(2026, 12, 28)), "Kommt frühestens am 28.")
    check(CarePlan.serum(xmas, on: Day(2026, 12, 28)) == .ask && CarePlan.serum(xmas, on: Day(2027, 1, 9)) == .ask, "Ab dem 28. fragt die App")
    check(CarePlan.serum(data { $0.serumDue = nil }, on: Day(2026, 12, 28)) == .none, "Abgewählt")
    check(CarePlan.serumStart(xmas, now: at(12, 28, 8), calendar: cal) == Day(2026, 12, 28), "Morgens da, dann gleich dabei")
    check(CarePlan.serumStart(xmas, now: at(12, 28, 15), calendar: cal) == Day(2026, 12, 29), "Mittags da, dann ab morgen")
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
    check(due(xmas, at(12, 25, 8)) == .morning && due(xmas, at(12, 25, 12, 59)) == .morning && due(xmas, at(12, 25, 13)) == nil, "Morgen bis 13 Uhr")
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
    check(card(xmas, at(12, 25, 15)) == CarePlan.Card(moment: .evening, text: "Vor dem Schlafen: waschen und eincremen", done: false, now: false), "Nachmittags geht der Haken noch")
    check(card(data { $0.sweat = at(12, 25, 17) }, at(12, 25, 17, 5)) == CarePlan.Card(moment: .workout, text: "Nach dem Training: waschen und eincremen", done: false, now: true), "Karte nach dem Training")
    check(card(gym, at(12, 25, 15))?.done == true && card(gym, at(12, 25, 15))?.text == "Geschafft", "Karte nach dem Haken")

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
        d.checks[Day.today.iso] = DayChecks(care: [.morning])
        r.open = nil
        r.tapped("morning-2", d); check(r.open == nil, "Morgens schon fertig: nur die Startseite")
        r.tapped("morning-2", xmas); check(r.open == .morning, "Morgens")
        r.keep(.init(moment: .morning, step: 2)); check(r.resume(.morning)?.step == 2 && r.resume(.evening) == nil, "Macht da weiter, wo du warst")
        check(r.resume(.morning, now: Date().addingTimeInterval(1000)) == nil, "Nach einer Viertelstunde von vorn")
    }

    // Ältere Dateien ohne das neue Feld bleiben lesbar
    let old = #"{"from":"2026-12-24","items":["wash","cream"],"serumDue":"2026-12-28","afterWorkout":true,"evening":false}"#
    check((try? JSONDecoder().decode(Care.self, from: Data(old.utf8))) == Care(from: Day(2026, 12, 24)), "Alte Pflege lesbar, mit Schonzeit und Namen aus der Vorgabe")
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
