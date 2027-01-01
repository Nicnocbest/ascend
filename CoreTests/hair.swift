import Foundation

/// Haarziel: Tage, Zeitleiste, Worte, Friseur, Waschtag, Erinnerungen und die Zeichnung
func testHair() {
    func plan(_ last: Day, _ goal: Day, _ today: Day, _ change: (inout Settings) -> Void = { _ in }) -> ModCut {
        var s = Settings()
        s.lastCut = last; s.hairGoal = goal
        change(&s)
        return ModCut(s, today: today)
    }
    func flat(_ s: String) -> String { s.replacingOccurrences(of: Num.gap, with: " ") }
    let last = Day(2026, 12, 9), start = Day(2026, 12, 27), goal = Day(2027, 3, 31), neck = Day(2027, 1, 24)

    // Name, Beschreibung und Routine, so wie bestellt
    check(ModCut.name == "Mittellanger Stufenschnitt mit Locken, kurzer Nacken" && ModCut.lines.replacingOccurrences(of: "\n", with: " ") == ModCut.name, "Name")
    check(ModCut.look.map { "\($0.0): \(ModCut.plain($0.1))" } == [
        "Oben: Jetzige Länge behalten, stufig, viel Textur, lockere Locken", "Pony: Einzelne Strähnen locker in die Stirn, enden über den Augenbrauen",
        "Seiten: Gleichmäßig bis oben ans Ohr, auch die untere Schicht", "Nacken: Kurz und anliegend, sauberer Haaransatz",
    ] && ModCut.never == "Kein Fade, kein Undercut", "Beschreibung")
    check(ModCut.look.flatMap { $0.1.components(separatedBy: "\n") }.allSatisfy { $0.count <= 25 }, "Neben der Vorlage passt jede Zeile auch auf ein schmales iPhone")
    check(ModCut.wash.map { [$0.what, $0.how].compactMap { $0 }.joined(separator: ", ") } == [
        "Shampoo auf die Kopfhaut, Conditioner in die Längen, nass durchkämmen", "Mit T-Shirt ausdrücken, Nicht rubbeln", "Lockencreme in die nassen Haare, Haselnussgroß von den Spitzen nach oben kneten. Schützt auch beim Föhnen.",
        "Pony und Seiten mit den Fingern nach unten föhnen, Lauwarm und auf kleiner Stufe", "Oben lockig an der Luft trocknen lassen, Nicht anfassen, bis alles trocken ist", "Bei Bedarf erbsengroß matte Paste",
    ] && ModCut.wash.map(\.id) == Array(1...6) && ModCut.wash.allSatisfy { !$0.with.isEmpty } && ModCut.wash.filter(\.maybe).map(\.id) == [6], "Sechs Schritte am Waschtag, jeder mit Bild")

    // Tage und Zentimeter
    let now = ModCut(Settings(), today: start)
    check(now.last == last && now.start == start && now.goal == goal && now.left == 94 && now.span == 112 && now.phase == .growing && !now.guessed, "Vorgabe: noch 94 Tage")
    check(ModCut.least == 94 && now.neckDue == neck && now.look == Day(2027, 2, 28), "Nacken zum ersten Mal am 24. Januar, Seiten Ende Februar")
    check(near(now.grown(start), 0.666, 1e-9) && near(now.grow, 2.3, 1e-9) && now.grown(last - 3) == 0, "Gewachsen")
    check(now.share(last) == 0 && now.share(goal) == 1 && now.share(goal + 9) == 1 && now.share(last - 9) == 0, "Anteil bleibt zwischen 0 und 1")
    for i in 0...now.span { check(now.day(now.share(last + i)) == last + i, "Tag \(i) hin und zurück") }

    // Die Zeitleiste
    check(now.stages.map(\.kind) == [.sides, .front, .neck, .neck, .ears, .neck, .cut], "Sieben Etappen: \(now.stages.map(\.kind))")
    check(now.stages.map(\.day) == [start, start, neck, Day(2027, 2, 21), Day(2027, 2, 28), Day(2027, 3, 21), goal], "Tage der Etappen: \(now.stages.map(\.day))")
    check(now.stages.map(\.label) == ["27. Dezember", "27. Dezember", "24. Januar", "21. Februar", "Ende Februar", "21. März", "bis Ende März"], "So steht es da: \(now.stages.map(\.label))")
    check(Set(now.stages.map { flat([$0.title, $0.note].compactMap { $0 }.joined(separator: ", ")) }) == [
        "Untere Seiten wachsen lassen, Nicht nachrasieren", "Pony, Stufen und Nacken, Friseur, Seiten nicht anfassen", "Nacken und Pony kürzen", "Prüfen, ob die Seiten bis ans Ohr reichen", "Friseur mit Vorlage, Stufen und Textur, kein Fade",
    ], "Texte auf der Zeitleiste")
    check(now.stages.allSatisfy { !$0.done } && now.stages.filter(\.yours).map(\.day) == [start, neck, Day(2027, 2, 28)], "Abhaken lassen sich der erste Besuch, der nächste Nacken und die Seiten")
    check(now.passed(last) == 0 && now.passed(start) == 2 && now.passed(neck) == 3 && now.passed(goal) == 7, "Etappen beim Wischen")
    // Nichts abgehakt: Der Nacken bleibt dran, bis das nächste Mal kommt
    let turns: [(Day, Day)] = [(neck - 1, neck), (neck, neck), (neck + 27, neck), (neck + 28, neck + 28), (neck + 55, neck + 28), (neck + 56, neck + 56), (goal - 1, neck + 56)]
    for (day, open) in turns {
        let p: ModCut = plan(last, goal, day)
        check(p.stages.first { $0.kind == .neck && !$0.done }?.day == open && p.stages.filter { $0.kind == .neck && $0.yours }.map(\.day) == [open], "Am \(day) ist der Nacken vom \(open) dran")
    }
    check(plan(last, goal, goal).stages.filter { !$0.done }.map(\.kind) == [.sides, .cut] && plan(last, goal, goal).phase == .ready, "Am Ziel zählt nur noch der Friseur")

    // Der erste Besuch: jetzt schon Pony über die Augenbrauen, Stufen und Nacken. Er zählt auch als Nackenschnitt.
    var s = Settings()
    let trip = Day(2027, 1, 2)
    check(now.opens && now.job.map(\.0) == ["Pony", "Oben", "Nacken"] && now.job[0].1.contains("über die Augenbrauen") && now.job[1].1.contains("Länge bleibt"), "Karte beim ersten Besuch: \(now.job)")
    check(ModCut.hands.what == "Seiten heute nicht schneiden" && ModCut.hands.why.contains(ModCut.never), "Und was der Friseur lassen soll")
    ModCut.visit(.front, &s, today: trip)
    var went = ModCut(s, today: trip)
    check(went.front == trip && went.necks == [trip] && !went.opens && went.neckDue == trip + 28 && s.neckCut == trip && s.lastCut == last && s.hairGoal == goal, "Zählt mit, und das Ziel bleibt")
    check(went.stages.map(\.kind) == [.sides, .front, .neck, .neck, .ears, .neck, .cut] && went.stages.map(\.day) == [start, trip, trip + 28, trip + 56, Day(2027, 2, 28), trip + 84, goal], "Der Nacken steht nicht doppelt da: \(went.stages.map(\.day))")
    check(went.stages[1].done && went.stages[1].yours && went.stages[1].label == "2.1." && went.stages[2].yours && went.job.map(\.0) == ["Pony", "Nacken"], "Haken lässt sich zurücknehmen, Stufen kommen nur beim ersten Mal rein")
    ModCut.trimmed(&s, on: trip + 28)
    went = ModCut(s, today: trip + 28)
    check(!went.stages[1].yours && went.stages[2].done && went.stages[2].yours, "Danach ist der spätere Haken dran")
    ModCut.untrimmed(&s, today: trip + 28); ModCut.unfronted(&s); ModCut.unfronted(&s)
    check(s == Settings(), "Alles zurückgenommen ist wie vorher")
    check(!plan(last, goal, neck).opens && plan(last, goal, neck - 1).opens && !plan(last, goal, neck).stages.contains { $0.kind == .front }, "Ab dem 24. Januar geht er im Nackenschnitt auf")
    check(!plan(last, goal, trip) { ModCut.trimmed(&$0, on: trip) }.opens && !plan(trip, trip + 112, trip).opens, "Nicht nach einem anderen Besuch und nicht nach einem neuen Schnitt")
    let shortly = plan(last, goal, trip + 40) { ModCut.visit(.front, &$0, today: trip); ModCut.visit(.shorter, &$0, today: trip + 30) }
    check(shortly.front == nil && shortly.necks.isEmpty && !shortly.stages.contains { $0.kind == .front }, "Alles kürzer: Der frühere Besuch zählt nicht mehr")

    // Abgehakt: Das nächste Mal ist vier Wochen später, nicht am alten Termin
    ModCut.trimmed(&s, on: Day(2027, 1, 22))
    var p = ModCut(s, today: Day(2027, 1, 22))
    check(p.neckDue == Day(2027, 2, 19) && p.stages.filter { $0.kind == .neck }.map(\.day) == [Day(2027, 1, 22), Day(2027, 2, 19), Day(2027, 3, 19)], "Vier Wochen nach dem letzten Mal: \(p.stages.map(\.day))")
    check(!p.stages.contains { $0.kind == .front }, "War der Nacken schon dran, steht der erste Besuch nicht mehr da")
    check(p.stages[1].done && p.stages[1].yours && p.stages[1].label == "22.1." && p.stages[2].yours, "Haken mit echtem Tag, lässt sich zurücknehmen")
    check(s.neckCut == Day(2027, 1, 22) && s.neckCuts == [Day(2027, 1, 22)], "Steht in beiden Feldern")
    ModCut.trimmed(&s, on: Day(2027, 1, 22)); ModCut.trimmed(&s, on: Day(2027, 2, 20))
    check(s.neckCuts == [Day(2027, 1, 22), Day(2027, 2, 20)] && ModCut(s, today: Day(2027, 2, 20)).neckDue == Day(2027, 3, 20), "Zweimal am selben Tag zählt einmal")
    ModCut.untrimmed(&s, today: Day(2027, 2, 20))
    check(s.neckCuts == [Day(2027, 1, 22)] && s.neckCut == Day(2027, 1, 22), "Zurückgenommen wird nur der letzte")
    ModCut.untrimmed(&s, today: Day(2027, 2, 20))
    check(s.neckCuts == nil && s.neckCut == nil && ModCut(s, today: start) == now, "Und dann ist alles wie vorher")
    // Was vor dem Zeitplan war, zählt nicht, geht aber auch nicht verloren
    var old = Settings()
    old.neckCut = Day(2026, 12, 20); old.cutBooked = last + 5; old.modDone = last - 40
    check(ModCut(old, today: start) == now, "Haken aus der Zeit davor zählen nicht")
    ModCut.untrimmed(&old, today: start)
    check(old.neckCut == Day(2026, 12, 20), "Und lassen sich nicht aus Versehen löschen")
    ModCut.trimmed(&old, on: start)
    check(old.neckCuts == [Day(2026, 12, 20), start] && ModCut(old, today: start).necks == [start], "Der alte Tag bleibt in der Liste")
    ModCut.untrimmed(&old, today: start)
    check(old.neckCut == Day(2026, 12, 20) && old.neckCuts == [Day(2026, 12, 20)], "Zurück auf den alten Tag")

    let seen = plan(last, goal, Day(2027, 3, 2)) { $0.earsChecked = Day(2027, 3, 1) }
    check(seen.stages.first { $0.kind == .ears }?.label == "1.3." && seen.stages.first { $0.kind == .sides }?.done == true, "Reichen die Seiten, ist auch das Wachsen geschafft")
    // Anderes Ziel, neuer Schnitt: Die Tage dazwischen rücken mit
    check(plan(last, Day(2027, 4, 30), start).look == Day(2027, 3, 20) && plan(last, Day(2027, 4, 30), start).stages.filter { $0.kind == .neck }.count == 4, "Ziel einen Monat später")
    check(plan(last, start - 3, start).stages.map(\.kind) == [.cut] && plan(last, start - 3, start).phase == .ready, "Ziel vor dem Zeitplan: nur noch der Schnitt")
    for from in [last, start + 10] { for span in [1, 2, 3, 10, 20, 28, 30, 45, 63, 94, 112, 150, 400] {
        for k in [0, span / 2, span, span + 30] { for tick in [0, 1, 2] {
            let p = plan(from, from + span, from + k) {
                if tick > 0 { $0.earsChecked = from + k }
                if tick == 1 { ModCut.trimmed(&$0, on: from + k) }
                if tick == 2 { ModCut.visit(.front, &$0, today: from + k) }
            }, s = p.stages
            check(s.filter { $0.kind == .cut }.count == 1 && s.last?.kind == .cut && s.last?.day == p.goal, "Der Friseur steht am Ende, bei \(span) Tagen")
            check(zip(s, s.dropFirst()).allSatisfy { $0.day <= $1.day } && s.allSatisfy { $0.day >= min(p.start, p.goal) && $0.day <= p.goal } && Set(s.map(\.id)).count == s.count, "Reihenfolge bei \(span), \(k)")
            check((1.2...2.3).contains(p.grow) && p.phase == (k >= span ? .ready : .growing), "Zeichnung und Stand bei \(span), \(k)")
            check(s.filter { $0.kind == .neck && $0.yours && !$0.done }.count <= 1 && s.filter { $0.kind == .front }.count <= 1, "Höchstens ein offener Nacken zum Antippen")
        } }
    } }

    // Falsch eingestellt oder ein Tag in der Zukunft
    for wrong in [last, last - 1, last - 300] {
        let p = plan(last, wrong, start)
        check(p.guessed && p.goal == last + 94 && p.left == 76, "Ziel vor dem letzten Schnitt wird gerechnet")
    }
    let soon = plan(start + 3, goal, start)
    check(soon.share(start) == 0 && soon.grown(start) == 0 && soon.phase == .growing && soon.stages[0].day == start + 3, "Letzter Schnitt in der Zukunft")

    // Beim Friseur
    s = Settings()
    ModCut.visit(.tidy, &s, today: Day(2027, 1, 25))
    check(s.neckCut == Day(2027, 1, 25) && s.lastCut == last && s.hairGoal == goal && s.cutGoal == nil, "Nur der Nacken: sonst bleibt alles")
    s.earsChecked = Day(2027, 3, 1)
    ModCut.visit(.shorter, &s, today: Day(2027, 3, 5))
    p = ModCut(s, today: Day(2027, 3, 5))
    check(s.lastCut == Day(2027, 3, 5) && s.hairGoal == Day(2027, 6, 25) && p.necks.isEmpty && p.ears == nil && p.neckDue == Day(2027, 4, 2) && s.neckCuts == [Day(2027, 1, 25)], "Alles kürzer: 112 Tage von vorn, \(s.hairGoal)")
    check(s.modCut == Day(2027, 2, 10), "Das frühere Ziel bleibt gespeichert")
    s.hairGoal = s.lastCut + 150
    ModCut.visit(.shorter, &s, today: Day(2027, 4, 1))
    check(s.hairGoal - s.lastCut == 150, "Wer sich mehr Zeit gegeben hat, behält sie")
    s.hairGoal = s.lastCut - 4
    ModCut.visit(.shorter, &s, today: Day(2027, 4, 2))
    check(s.hairGoal - s.lastCut == 94, "Nach einem falschen Ziel wieder richtig")
    ModCut.visit(.mod, &s, today: s.hairGoal + 2)
    let cut = ModCut(s, today: s.hairGoal + 5)
    check(cut.phase == .cut && cut.stages.allSatisfy(\.done) && cut.stages.allSatisfy { !$0.yours } && cut.neckDue == s.hairGoal + 30, "Geschnitten, und der Nacken zählt ab da neu")
    check(!now.close && plan(last, goal, goal - 21).close && plan(last, goal, goal + 40).close && !cut.close, "Der fertige Schnitt steht erst kurz vorher zur Wahl")

    // Worte: kurz, ohne Ausrufe und Striche, immer mit „etwa“
    var all: [String] = []
    for i in -2...130 {
        for tick in [0, 1, 2] {
            let day = last + i, p = plan(last, goal, day) {
                if tick == 1 { ModCut.trimmed(&$0, on: day); $0.earsChecked = day }
                if tick == 2 { ModCut.visit(.front, &$0, today: day) }
            }
            all.append(p.words)
            for k in stride(from: 0, through: p.span, by: 7) { all.append(p.words(on: last + k)) }
        }
    }
    all += now.stages.flatMap { [$0.title, $0.note ?? $0.title] }
    all += [cut.words, now.words(on: goal), ModCut.hands.what, ModCut.hands.why]
    all += ModCut.look.map { ModCut.plain($0.1) }
    all += ModCut.wash.map(\.what) + now.job.map(\.1)
    check(all.allSatisfy { !$0.isEmpty && $0.count <= 125 && !$0.contains("!") && !$0.contains("–") && !$0.contains("—") && !$0.contains("  ") && !$0.contains("Mod") }, "Texte: \(all.max { $0.count < $1.count } ?? "")")
    check(all.filter { $0.contains("cm") }.allSatisfy { $0.contains("twa ") }, "Zentimeter sind geschätzt")
    check(flat(now.words) == "Die Seiten sind etwa 0,7 cm gewachsen. Geh jetzt schon zum Friseur und zeig die Karte.", "Heute: \(now.words)")
    check(plan(last, goal, trip) { ModCut.visit(.front, &$0, today: trip) }.words.hasSuffix("Stehen sie ab, ist das normal und geht vorbei."), "Nach dem ersten Besuch")
    check(plan(last, goal, neck).words.hasSuffix("Lass jetzt Nacken und Pony kürzen, die Seiten bleiben dran."), "Am 24. Januar")
    check(plan(last, goal, Day(2027, 3, 1)) { ModCut.trimmed(&$0, on: Day(2027, 2, 21)) }.words.hasSuffix("schau auch auf die untere Schicht."), "Ende Februar")
    check(plan(last, goal, goal - 14).words.hasSuffix("spätestens für den 31. März."), "Vor dem Schnitt")
    check(plan(last, goal, last).words.hasPrefix("Frisch geschnitten") && plan(last, goal, goal).words.contains("zeig die Karte"), "Anfang und Ziel")

    washing()
    reminding()
    drawing()
}

/// Waschtag: Haken je Tag, und wie oft es diese Woche war
private func washing() {
    let day = Day(2026, 12, 30) // Mittwoch
    var d = AppData(startDay: day - 9)
    check(ModCut.often(d, day) == "2- bis 3-mal pro Woche" && !ModCut.washed(d, day), "Noch nichts")
    for i in 1...4 { ModCut.tick(&d, i, on: day) }
    check(d.checks[day.iso]?.hair == [1, 2, 3, 4] && !ModCut.washed(d, day), "Einer fehlt noch")
    ModCut.tick(&d, 5, on: day)
    check(ModCut.washed(d, day) && ModCut.often(d, day) == "2- bis 3-mal pro Woche, bisher 1-mal", "Fertig, auch ohne Paste")
    ModCut.tick(&d, 3, on: day)
    check(d.checks[day.iso]?.hair == [1, 2, 4, 5] && !ModCut.washed(d, day), "Haken wieder weg")
    ModCut.tick(&d, 3, on: day)
    for i in 1...6 { ModCut.tick(&d, i, on: day - 2) }
    check(ModCut.often(d, day).hasSuffix("bisher 2-mal") && ModCut.often(d, day + 5) == "2- bis 3-mal pro Woche", "Neue Woche, neu gezählt")
    var one = AppData(startDay: day); one.checks[day.iso] = DayChecks(creatine: true)
    ModCut.tick(&one, 2, on: day); ModCut.tick(&one, 2, on: day)
    check(one.checks[day.iso] == DayChecks(creatine: true), "Andere Haken bleiben, wie sie sind")
}

/// Mitteilungen: Nacken alle vier Wochen, Seiten Ende Februar, Friseurtermin
private func reminding() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
    func at(_ d: Day, _ h: Int) -> Date { cal.date(from: DateComponents(year: d.ymd.y, month: d.ymd.m, day: d.ymd.d, hour: h))! }
    func notes(_ d: AppData, _ now: Date) -> [String: Note] { Dictionary(uniqueKeysWithValues: News.hair(d, now: now, cal).map { ($0.id, $0) }) }
    var d = AppData(startDay: Day(2026, 12, 1))
    let today = Day(2026, 12, 27)
    var n = notes(d, at(today, 12))
    check(n.keys.sorted() == ["hair-book", "hair-cut", "hair-ears", "hair-front", "hair-neck-1", "hair-neck-2", "hair-neck-3"], "Alles eingetragen: \(n.keys.sorted())")
    check(n["hair-neck-1"]?.when == .at(at(Day(2027, 1, 21), 17)) && n["hair-neck-2"]?.when == .at(at(Day(2027, 2, 18), 17)), "Drei Tage vor dem 24. Januar und vier Wochen später")
    check(n["hair-neck-1"]?.body == "Um den 24. Januar sind sie dran. Die Seiten wachsen weiter.", "Text: \(n["hair-neck-1"]?.body ?? "")")
    check(n["hair-ears"]?.when == .at(at(Day(2027, 2, 28), 11)) && n["hair-book"]?.when == .at(at(Day(2027, 3, 17), 17)) && n["hair-cut"]?.when == .at(at(Day(2027, 3, 30), 18)), "Seiten, Termin und der Abend davor")
    check(n["hair-book"]?.body == "Spätestens Ende März: Stufen und Textur, kein Fade. Der Nacken wird gleich mitgemacht.", "Text: \(n["hair-book"]?.body ?? "")")
    // Der erste Besuch: am nächsten Samstag um 10, bis er abgehakt ist oder der Nacken ohnehin dran ist
    check(n["hair-front"]?.when == .at(at(Day(2027, 1, 2), 10)) && n["hair-front"]?.body.contains("Pony über die Augenbrauen") == true, "Samstag, 2. Januar")
    check(notes(d, at(Day(2027, 1, 2), 9))["hair-front"]?.when == .at(at(Day(2027, 1, 2), 10)) && notes(d, at(Day(2027, 1, 2), 11))["hair-front"]?.when == .at(at(Day(2027, 1, 9), 10)), "Danach eine Woche später")
    check(notes(d, at(Day(2027, 1, 16), 11))["hair-front"] == nil, "Und nicht mehr, wenn der Nacken gleich dran ist")
    var been = d; ModCut.visit(.front, &been.settings, today: Day(2026, 12, 30))
    check(notes(been, at(Day(2026, 12, 30), 18))["hair-front"] == nil && notes(been, at(Day(2026, 12, 30), 18))["hair-neck-1"]?.when == .at(at(Day(2027, 1, 24), 17)), "Abgehakt: Es meldet sich nur noch der Nacken, vier Wochen danach")
    // Kurz vor dem ganzen Schnitt kommt keine eigene für den Nacken
    check(n.values.allSatisfy { if case let .at(t) = $0.when { return $0.id.hasPrefix("hair-neck") == false || t < at(Day(2027, 3, 1), 0) || t > at(Day(2027, 4, 1), 0) }; return false }, "Nicht zweimal in einer Woche")
    // Abgehakt: ab da vier Wochen
    ModCut.trimmed(&d.settings, on: Day(2027, 1, 22))
    n = notes(d, at(Day(2027, 1, 22), 18))
    check(n["hair-neck-1"]?.when == .at(at(Day(2027, 2, 16), 17)), "Nach dem Haken neu gerechnet")
    d.settings.earsChecked = Day(2027, 2, 20)
    check(notes(d, at(Day(2027, 2, 20), 18))["hair-ears"] == nil, "Seiten schon geprüft")
    d.settings.modDone = Day(2027, 3, 27); ModCut.trimmed(&d.settings, on: Day(2027, 3, 27))
    n = notes(d, at(Day(2027, 3, 27), 18))
    check(n.keys.sorted() == ["hair-neck-1", "hair-neck-2", "hair-neck-3"] && n["hair-neck-1"]?.when == .at(at(Day(2027, 4, 21), 17)) && n["hair-neck-1"]?.body.hasSuffix("bleiben, wie sie sind.") == true, "Nach dem Schnitt nur noch der Nacken, weiter alle vier Wochen")
    d.settings.hairNews = false
    check(notes(d, at(today, 12)).isEmpty, "Ausgeschaltet")
    for i in 0...140 {
        let e = AppData(startDay: Day(2026, 12, 1)), l = News.hair(e, now: at(today + i, 12), cal)
        check(Set(l.map(\.id)).count == l.count && l.allSatisfy { News.hairIDs.contains($0.id) && $0.title.count <= 40 && $0.body.count <= 120 && !$0.body.contains("!") && !$0.body.contains("–") }, "Form an Tag \(i)")
        check(l.allSatisfy { if case let .at(t) = $0.when { return t > at(today + i, 12) && (8..<21).contains(cal.component(.hour, from: t)) }; return false }, "Nur in der Zukunft und nie nachts, Tag \(i)")
        check(l.contains { $0.id == "hair-neck-1" }, "Der Nacken ist immer eingetragen, Tag \(i)")
    }
    check(Set(News.hairIDs).isDisjoint(with: News.ids), "Eigene Kennungen")
}

/// Die Haare müssen am Ziel den Umriss füllen und dürfen nie wild werden
private func drawing() {
    let hair = Hair.strands
    check(hair.count > 850 && hair.count < 1050, "Strähnen \(hair.count)")
    check(hair.allSatisfy { $0.full >= 0.8 && $0.full < 8.2 && $0.skin.count == 34 && $0.lift.count == 34 }, "Längen")
    for s in hair {
        for g in [1.2, 2.3, 3.6] {
            check(near(s.length(1, grow: g), s.full, 1e-9) && s.length(0, grow: g) >= min(s.full, 0.45) - 1e-9 && s.length(0, grow: g) <= max(0.45, s.full - g * s.gain) + 1e-9 && (0...1).contains(s.gain), "Am Ziel voll, am Anfang kurz")
            check(s.length(0.3, grow: g) <= s.length(0.7, grow: g), "Wächst nur")
        }
    }
    func mean(_ t: Double, _ pick: (Strand) -> Bool) -> Double { let l = hair.filter(pick).map { $0.length(t, grow: 2.3) }; return l.reduce(0, +) / Double(max(1, l.count)) }
    let sides: (Strand) -> Bool = { $0.skin[0].y > -6 && $0.skin[0].x > -3 }, above: (Strand) -> Bool = { $0.skin[0].y < -11 }
    check(mean(0, sides) < 1.5 && mean(0, above) > 3.4, "Frisch geschnitten sind die Seiten kürzer als oben: \(Num.de(mean(0, sides), 1)) und \(Num.de(mean(0, above), 1))")

    // Nacken kurz, und wachsen dürfen nur die Seiten
    let nape = hair.filter { $0.skin[0].y > 1 && $0.skin[0].x < -4 }, top = hair.filter { $0.skin[0].y < -10.5 }
    check(nape.count > 30 && nape.allSatisfy { $0.full < 1.7 && $0.gain < 0.35 }, "Der Nacken ist kurz und bleibt es: \(Num.de(nape.map(\.full).max() ?? 0))")
    check(top.count > 100 && top.allSatisfy { $0.gain < 0.01 }, "Oben bleibt die Länge")
    check(hair.filter(sides).filter { $0.gain > 0.9 }.count > 60, "An den Seiten wächst es")
    // Am Ziel reichen die Seiten bis zur gestrichelten Linie über dem Ohr
    func low(_ t: Double) -> Double { HairView.side.paint(t, grow: 2.3).floors.flatMap { $0.inks.flatMap(\.points) }.filter { $0.x > -2 && $0.x < -0.5 }.map(\.y).max() ?? -99 }
    check(low(1) > -4 && low(1) < -1.8 && low(0) < low(1) - 0.9, "Über dem Ohr: \(Num.de(low(0), 1)) bis \(Num.de(low(1), 1))")
    // Der Pony endet über der Augenbraue, egal wie weit die Seiten sind
    for t in [0, 0.5, 1] {
        let tips = HairView.side.paint(t, grow: 2.3).floors.flatMap { $0.inks.flatMap(\.points) }.filter { $0.x > 7 }.map(\.y).sorted()
        check((tips.last ?? 0) < -4.7 && tips[tips.count * 98 / 100] < -5.6, "Pony über der Braue bei \(t): \(Num.de(tips.last ?? 0, 1))")
    }
    check(Hair.mark.allSatisfy { $0.x > -6 && $0.x < 5 && $0.y > -5 && $0.y < 2 }, "Linie am Ohr")

    // Umriss: in jede Richtung, vom Pony über den Scheitel bis in den Nacken
    func reach(_ t: Double) -> [Int: Double] {
        var out: [Int: Double] = [:]
        for f in HairView.side.paint(t, grow: 2.3).floors {
            for s in f.inks { for p in s.points {
                let d = p - Head.middle, a = Int((atan2(d.y, d.x) * 180 / .pi / 10).rounded())
                out[a] = max(out[a] ?? 0, d.length)
            } }
        }
        return out
    }
    var aim: [Int: [Double]] = [:]
    for p in Head.goal { let d = p - Head.middle; aim[Int((atan2(d.y, d.x) * 180 / .pi / 10).rounded()), default: []].append(d.length) }
    let full = reach(1), short = reach(0)
    for (a, l) in aim where a != 12 { // ganz unten im Nacken endet der Umriss
        let m = l.reduce(0, +) / Double(l.count), f = full[a] ?? 0
        check(f > m * 0.94 && f < m * 1.08, "Am Ziel gefüllt bei \(a * 10)°: \(Num.de(f)) von \(Num.de(m))")
        check((short[a] ?? 0) < f + 0.05, "Am Anfang kleiner bei \(a * 10)°")
    }

    // Jede Länge lässt sich zeichnen
    for t in [0, 0.1, 0.5, 0.9, 1] { for g in [1.2, 2.3, 3.6] {
        let p = HairView.side.paint(t, grow: g), all = p.floors.flatMap { $0.inks + [$0.gap] } + [p.glow, p.mass]
        check(all.allSatisfy { ($0.ends.last ?? 0) == $0.points.count && $0.points.allSatisfy { $0.x.isFinite && $0.y.isFinite && abs($0.x) < 16 && abs($0.y) < 18 } }, "Punkte bei \(t), \(g)")
        check(p.floors.count == HairView.floors && p.floors.allSatisfy { !$0.gap.ends.isEmpty }, "Alle Ebenen bei \(t), \(g)")
    } }
    check(HairView.side.paint(0, grow: 2.3).glow.ends.isEmpty && !HairView.side.paint(0.3, grow: 2.3).glow.ends.isEmpty, "Es leuchtet nur, was gewachsen ist")
    check(HairView.side.paint(1, grow: 2.3, warm: false).glow.ends.isEmpty, "Nach dem Schnitt leuchtet nichts")
    let gray = HairView.color(HairView.grays * (HairView.warms + 1)), warm = HairView.color(HairView.grays * (HairView.warms + 1) + HairView.warms)
    check(gray == (1, 1, 1) && near(warm.r, 254 / 255, 1e-9) && near(warm.g, 195 / 255, 1e-9) && near(warm.b, 148 / 255, 1e-9), "Weiß bis Pfirsich")
    for p in Product.allCases {
        let l = ProductDrawing.lines(p)
        check(!l.isEmpty && !p.label.isEmpty && l.allSatisfy { $0.p.count > 1 && $0.p.allSatisfy { $0.x > 1 && $0.x < 99 && $0.y > 7 && $0.y < 138 } && (0...1).contains($0.fill) && (0...1).contains($0.tone) }, "Zeichnung \(p.rawValue)")
    }
    check(Head.profile.count > 25 && Head.profile.allSatisfy { $0.shape.count > 4 && $0.shape.allSatisfy { $0.x.isFinite && $0.y.isFinite } }, "Linien im Gesicht")
}
