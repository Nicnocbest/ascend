import Foundation

/// Schlafenszeit, Erinnerung am Abend und das Bild der letzten Nächte
func testBedtime() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
    // Mitten im Schuljahr, damit sechs Wochen davor und danach genug Schultage liegen
    let wed = Day(2027, 1, 20)
    func at(_ d: Day, _ h: Int, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: d.ymd.y, month: d.ymd.m, day: d.ymd.d, hour: h, minute: m))! }
    /// Nächte rückwärts ab last: jeweils eingeschlafen, aufgewacht und dazwischen wach
    func data(_ last: Day = wed, _ nights: [(bed: Double, wake: Double, awake: Double)]) -> AppData {
        var d = AppData(startDay: last)
        for (i, n) in nights.enumerated() { d.health[(last - i).iso] = HealthDay(sleep: n.wake - n.bed - n.awake, bed: n.bed, wake: n.wake, awake: n.awake) }
        return d
    }
    func plan(_ d: AppData, _ day: Day) -> Bedtime.Plan { Bedtime.plan(d, for: day, cal) }
    func same(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.001 }
    /// Trägt ein richtiges Training ein
    func train(_ d: inout AppData, _ day: Day, light: Bool? = nil) { d.sessions.append(Session(day: day, focus: .push, place: .home, minutes: 45, logs: [], light: light)) }

    // Uhrzeiten hin und zurück
    check(Bedtime.text(-1.5) == "22:30" && Bedtime.text(0.25) == "0:15" && Bedtime.text(6.5) == "6:30" && Bedtime.text(-0.004) == "0:00", "Uhrzeiten als Text")
    check(Bedtime.about(9.04) == "9\u{00A0}Stunden" && Bedtime.about(7.6) == "etwa 7½\u{00A0}Stunden" && Bedtime.about(1) == "1\u{00A0}Stunde", "Stunden als Text")
    for h in stride(from: -5.0, through: 12, by: 0.25) { if !same(Bedtime.hour(Bedtime.date(h, wed, cal), wed, cal), h) { check(false, "Rundreise \(h)") } }
    check(Bedtime.date(-1.5, wed, cal) == at(wed - 1, 22, 30) && Bedtime.date(0.75, wed, cal) == at(wed, 0, 45), "22:30 gehört zum Abend davor")

    check(Bedtime.quarter(6.5, up: true) == 6.75 && Bedtime.quarter(6.5, up: false) == 6.25 && Bedtime.quarter(6 + 55.0 / 60, up: true) == 7 && Bedtime.quarter(6 + 55.0 / 60, up: false) == 6.75, "In Viertelstunden")
    check(Bedtime.quarter(4, up: false) == 4 && Bedtime.quarter(12, up: true) == 12, "Nicht vor 4 und nicht nach 12 Uhr")

    // Neueste Nächte zählen mehr: Eine Ausnahme ändert nichts, zwei Nächte schon
    check(Bedtime.usual([]) == nil && Bedtime.usual([7]) == 7, "Wenige Werte")
    check(Bedtime.usual([6.5] + Array(repeating: 9.5, count: 20)) == 9.5 && Bedtime.usual([11] + Array(repeating: 7, count: 20)) == 7, "Eine Ausnahme")
    check(Bedtime.usual([6.5, 6.5] + Array(repeating: 9.5, count: 40)) == 6.5 && Bedtime.usual([9.5, 9.5] + Array(repeating: 6.5, count: 40)) == 9.5, "Zwei Nächte im neuen Takt")

    // Aufstehen: ohne Werte 6:30 und 9 Uhr, Schultage und freie Tage getrennt, selbst gewählt gewinnt
    let blank = AppData(startDay: wed)
    check(Bedtime.wake(blank, on: wed + 1).hour == 6.5 && Bedtime.wake(blank, on: wed + 3).hour == 9, "Ohne Werte")
    let split = data((wed).self, (0..<21).map { i in Bedtime.free(wed - i) ? (0.5, 9.75, 0.5) : (-1, 6.6, 0.5) })
    check(Bedtime.wake(split, on: wed + 1).hour == Bedtime.five(6.6) && Bedtime.wake(split, on: wed + 3).hour == 9.75, "Werktag \(Bedtime.wake(split, on: wed + 1)), Samstag \(Bedtime.wake(split, on: wed + 3))")
    var own = split
    own.settings.wakeWork = 6.25
    check(Bedtime.wake(own, on: wed + 1) == (6.25, true) && Bedtime.wake(own, on: wed + 3) == (9.75, false) && plan(own, wed + 1).chosen, "Selbst gewählt gilt nur für Schultage")
    check(Bedtime.scope(own, plan(own, wed + 1)) == "Gilt für alle Schultage.", Bedtime.scope(own, plan(own, wed + 1)))
    own.settings.wakeFree = 7
    check(Bedtime.scope(own, plan(own, wed + 3)) == "Gilt für Wochenende und Ferien. Zuletzt bist du gegen 9:45 aufgewacht.", Bedtime.scope(own, plan(own, wed + 3)))
    // Ferien bis 6. Januar: Am ersten Schultag gilt wieder der Schulwecker, auch wenn du bis dahin immer um zehn aufgestanden bist
    let school = Day(2027, 1, 7)
    let term = data(school - 5, (0..<40).map { i in Bedtime.free(school - 5 - i) ? (1, 10, 0.4) : (-0.75, 6.5, 0.4) })
    check(Bedtime.wake(term, on: school).hour == 6.5 && Bedtime.wake(term, on: school + 2).hour == 10 && Bedtime.wake(term, on: school - 5).hour == 10, "Schule und Ferien getrennt")
    // Die letzten vier Ferientage geht es jeden Morgen ein Stück früher raus
    let ease = Bedtime.next(term, now: at(school - 5, 17), count: 6, cal)
    check(ease.map { Bedtime.text($0.wake) } == ["9:30", "8:45", "8:00", "7:15", "6:30", "6:30"] && ease.prefix(4).allSatisfy { $0.school == school } && ease[4].school == nil, "Letzte Ferientage: \(ease.map { Bedtime.text($0.wake) })")
    check(ease[0].why.hasSuffix("bis 9:30. Donnerstag ist wieder Schule, deshalb jeden Tag etwas früher raus."), ease[0].why)
    check(zip(ease, ease.dropFirst()).allSatisfy { $0.bed >= $1.bed - 0.001 } && ease.allSatisfy { $0.sleep >= 5.99 }, "Und abends früher ins Bett: \(ease.map { Bedtime.text($0.bed) })")
    var mine = term
    mine.settings.wakeFree = 11
    check(plan(mine, school - 2).wake == 11 && plan(mine, school - 2).school == nil, "Selbst gewählt gewinnt")
    check(plan(term, school - 6).school == nil && (1...4).allSatisfy { plan(term, Day(2027, 5, 14) + $0).school == nil } && plan(term, wed + 4).school == nil, "Weit weg, Pfingsten oder ein normales Wochenende: keine Umstellung")
    check(Bedtime.wake(data(wed, [(2, 14.5, 0)]), on: wed + 1).hour == 6.5, "Unmögliche Aufwachzeiten zählen nicht")

    // Neun Stunden plus Wachzeit und Einschlafen
    let calm = data(wed, Array(repeating: (-1.75, 7.75, 0.5), count: 14))
    let p = plan(calm, wed + 1)
    check(same(p.bed, -2) && same(p.wake, 7.75) && same(p.sleep, 9) && !p.ramp && p.early == nil, "Ganz normal: \(p)")
    check(p.then == "Dann sind es 9\u{00A0}Stunden bis 7:45" && p.why == "Für 9\u{00A0}Stunden Schlaf bis 7:45, dazu 15 Minuten zum Einschlafen und 30 Minuten, die du nachts wach bist.", p.why)
    check(plan(data(wed, [(-1.75, 7.75, 2.5)]), wed + 1).awake == 0.75, "Unruhige Nächte zählen höchstens mit einer Dreiviertelstunde")

    check(plan(blank, wed + 1).why == "Für 9\u{00A0}Stunden Schlaf bis 6:30, dazu 15 Minuten zum Einschlafen und etwa 25 Minuten, die man nachts wach ist.", "Noch nicht gemessen: \(plan(blank, wed + 1).why)")

    // Weit weg vom Ziel: jeden Abend ein Stück früher, bis es passt
    let late = data(wed, Array(repeating: (0.0, 6.5, 0.5), count: 20))
    let steps = Bedtime.next(late, now: at(wed, 17), count: 40, cal)
    check(steps[0].ramp && same(steps[0].bed, Bedtime.five(-0.25 - 1.0 / 3)) && same(steps[0].aim, -3.25), "Erster Abend: \(steps[0])")
    check(steps[0].why == "Dann sind es etwa 6½\u{00A0}Stunden bis 6:30. Jeden Abend etwas früher, bis 20:45.", steps[0].why)
    for (a, b) in zip(steps, steps.dropFirst()) where !Bedtime.free(a.day) && !Bedtime.free(b.day) && a.ramp {
        let d = a.bed - b.bed
        if !(d > 0.2 && d < 0.7) { check(false, "Schritt von \(Bedtime.text(a.bed)) auf \(Bedtime.text(b.bed))") }
    }
    check(steps.allSatisfy { $0.bed >= $0.aim - 0.001 } && same(steps.last { !Bedtime.free($0.day) }!.bed, -3.25), "Nie früher als das Ziel, und irgendwann ist es erreicht")
    // Schule nach den Ferien: Auch auf dem Weg dahin sind es nie weniger als sechs Stunden
    var back = data(wed, Array(repeating: (1.5, 10.5, 0.5), count: 20))
    back.settings.wakeWork = 6.5
    check(Bedtime.text(plan(back, wed + 1).bed) == "23:45" && plan(back, wed + 1).ramp && same(plan(back, wed + 1).sleep, 6), "Erster Schultag: \(plan(back, wed + 1))")
    // Letzte Nacht war schon früher: Es geht von da weiter
    var ahead = late
    ahead.health[wed.iso]?.bed = -0.5
    check(same(plan(ahead, wed + 1).bed, Bedtime.five(-0.75 - 1.0 / 3)), "Weiter ab letzter Nacht")
    // Knapp daneben: gleich das Ziel
    check(!plan(data(wed, Array(repeating: (-1.25, 7.75, 0.5), count: 14)), wed + 1).ramp, "Eine halbe Stunde früher geht einfach so")

    // Zwei kurze Nächte: eine halbe Stunde früher
    var tired = calm
    for i in 0...1 { tired.health[(wed - i).iso]?.sleep = 5.5 }
    let t = plan(tired, wed + 1)
    check(t.early == .tired && same(t.bed, -2.5) && same(t.sleep, 9.5) && !t.ramp && t.why.hasSuffix("weil die letzten zwei Nächte kurz waren."), "Müde: \(t)")
    tired.health[(wed - 1).iso]?.sleep = 8.5
    check(plan(tired, wed + 1).early == nil, "Eine kurze Nacht allein ändert nichts")
    // Wer immer sieben Stunden schläft, ist nicht jeden Tag ein Notfall
    check(plan(data(wed, Array(repeating: (-0.5, 6.7, 0.4), count: 30)), wed + 1).early == nil, "Knapp geschlafen wie immer")
    check(plan(data(wed, Array(repeating: (1.0, 6.7, 0.4), count: 30)), wed + 1).early == .tired, "Unter sechs Stunden ist immer zu wenig")

    // Harte Tage: Fußball und Training am selben Tag oder drei am Stück. Montags ist Fußball.
    let mon = Day(2027, 1, 18)
    var hard = calm
    train(&hard, mon)
    check(plan(hard, mon + 1).early == .hard(days: 1) && plan(hard, mon + 2).early == nil, "Fußball und Training am Montag")
    var three = calm
    train(&three, mon + 1); train(&three, mon + 2)
    check(plan(three, mon + 2).early == nil && plan(three, mon + 3).early == .hard(days: 3), "Montag bis Mittwoch: \(String(describing: plan(three, mon + 3).early))")
    var easy = calm
    train(&easy, mon + 1, light: true); train(&easy, mon + 2)
    check(plan(easy, mon + 3).early == nil, "Lockeres Training zählt nicht")
    train(&hard, mon + 1)
    check(plan(hard, mon + 2).early == .hard(days: 2), "Zwei harte Tage")

    // Nach Mitternacht: Um eins ist die nächste Nacht schon heute
    check(Bedtime.morning(after: at(wed, 23), cal) == wed + 1 && Bedtime.morning(after: at(wed, 1), cal) == wed && Bedtime.morning(after: at(wed, 4), cal) == wed + 1, "Welche Nacht kommt")
    var owl = blank
    owl.settings.wakeWork = 10.5
    let o = plan(owl, wed + 1)
    check(Bedtime.text(o.bed) == "0:50" && Bedtime.date(o.bed, o.day, cal) == at(wed + 1, 0, 50) && same(o.sleep, 9.0167) || abs(o.sleep - 9) < 0.05, "Schlafenszeit nach Mitternacht: \(o)")
    check(Bedtime.card(owl, now: at(wed, 23, 50), cal).title == "Heute um 0:50 ins Bett" && Bedtime.card(owl, now: at(wed + 1, 1), cal) == Bedtime.Card(title: "Jetzt ins Bett", text: "Bis 10:30 sind es noch 9½\u{00A0}Stunden"), "\(Bedtime.card(owl, now: at(wed + 1, 1), cal))")

    // Zeitumstellung: Es bleiben neun echte Stunden
    var clock = blank
    clock.settings.wakeFree = 9
    let spring = plan(clock, Day(2027, 3, 28)), fall = plan(clock, Day(2027, 10, 31)), usual = plan(clock, Day(2027, 5, 9))
    check(same(spring.bed, usual.bed - 1) && same(fall.bed, usual.bed + 1), "Uhr vor \(Bedtime.text(spring.bed)), zurück \(Bedtime.text(fall.bed)), sonst \(Bedtime.text(usual.bed))")
    check(abs(spring.sleep - 9) < 0.05 && abs(fall.sleep - 9) < 0.05, "Neun Stunden auch dann: \(spring.sleep) \(fall.sleep)")
    check(at(Day(2027, 3, 28), 9).timeIntervalSince(Bedtime.date(spring.bed, spring.day, cal)) / 3600 > 9.5, "Mit echten Stunden gerechnet")

    // Zeile auf Home
    check(Bedtime.card(calm, now: at(wed, 8), cal) == Bedtime.Card(title: "Schlaf", text: "9:00\u{00A0}h letzte Nacht"), "\(Bedtime.card(calm, now: at(wed, 8), cal))")
    check(Bedtime.card(calm, now: at(wed, 17, 59), cal).title == "Schlaf" && Bedtime.card(calm, now: at(wed, 18), cal) == Bedtime.Card(title: "Heute um 22:00 ins Bett", text: "Dann sind es 9\u{00A0}Stunden bis 7:45"), "Ab 18 Uhr steht die Schlafenszeit da")
    check(Bedtime.card(calm, now: at(wed, 22, 15), cal) == Bedtime.Card(title: "Jetzt ins Bett", text: "Bis 7:45 sind es noch 9½\u{00A0}Stunden"), "Schon zu spät")
    check(Bedtime.card(calm, now: at(wed + 1, 9), cal).text == "Letzte Nacht ist noch nicht da" && Bedtime.card(blank, now: at(wed, 9), cal).text == "Wann du heute ins Bett solltest", "Ohne Nacht")

    // Erinnerung: höchstens sieben, 45 Minuten vorher, nie vor 19 Uhr und nie nach Mitternacht
    let calls = Bedtime.calls(late, now: at(wed, 17), cal)
    check(calls.count == 7 && calls[0].at == Bedtime.date(steps[0].bed - 0.75, wed + 1, cal) && Set(calls.map { Day($0.at, calendar: cal) }).count == 7, "Sieben Abende")
    check(calls[0].title == "Langsam runterfahren" && calls[0].text == "Um 23:25 ins Bett. Dann sind es etwa 6½\u{00A0}Stunden bis 6:30.", calls[0].text)
    var remind = late
    remind.settings.bedtime = true
    check([at(wed, 23), at(wed + 1, 1)].allSatisfy { News.plan(remind, now: $0, cal).count == 6 }, "Was vorbei ist, kommt nicht mehr")
    check(Bedtime.calls(owl, now: at(wed, 17), cal).count == 2, "Nach Mitternacht nie, am Wochenende schon: \(Bedtime.calls(owl, now: at(wed, 17), cal).map(\.at))")
    var lark = blank
    lark.settings.wakeWork = 4; lark.settings.wakeFree = 4
    check(Bedtime.calls(lark, now: at(wed, 12), cal).allSatisfy { cal.component(.hour, from: $0.at) >= 19 } && plan(lark, wed + 1).bed == -4, "Nie vor 19 Uhr, ins Bett nie vor 20 Uhr")

    // Für iOS: jeder Abend einzeln, und das Waschen steht gleich mit drin
    var both = late
    both.care = Care(from: wed - 10)
    both.care?.evening = true
    both.settings.bedtime = true
    var notes = News.plan(both, now: at(wed, 17), cal)
    check(notes.count == 7 && Set(notes.map(\.id)).count == 7 && notes.allSatisfy { $0.id.hasPrefix("bedtime-") && News.ids.contains($0.id) } && notes[0].id == "bedtime-4", "Eine Mitteilung pro Abend: \(notes.map(\.id))")
    check(notes[0].body == "Gesicht waschen und eincremen, um 23:25 ins Bett. Dann sind es etwa 6½\u{00A0}Stunden bis 6:30." && notes[0].when == .at(at(wed, 22, 40)), notes[0].body)
    both.checks[wed.iso] = DayChecks(care: [.evening])
    notes = News.plan(both, now: at(wed, 17), cal)
    check(notes[0].body.hasPrefix("Um 23:25 ins Bett.") && notes[1].body.hasPrefix("Gesicht waschen"), "Schon gewaschen: \(notes[0].body)")
    both.settings.bedtime = nil
    check(News.plan(both, now: at(wed, 17), cal).map(\.id) == ["care-evening-5", "care-evening-6", "care-evening-7", "care-evening-1", "care-evening-2", "care-evening-3"], "Ohne Schlafenszeit wie bisher um 21 Uhr")
    // Wer früh ins Bett geht, bekommt die Mitteilung schon vor 21 Uhr. Kommen danach noch Werte an, geht es um neun nicht nochmal ums Waschen.
    var soon = data(wed, Array(repeating: (-3, 6.5, 0.4), count: 20))
    soon.care = Care(from: wed - 10)
    soon.care?.evening = true
    soon.settings.bedtime = true
    check(News.plan(soon, now: at(wed, 18), cal).first?.when == .at(at(wed, 20, 5)) && News.plan(soon, now: at(wed, 20, 30), cal).allSatisfy { !$0.id.hasPrefix("care-evening") && $0.id != "bedtime-4" }, "\(News.plan(soon, now: at(wed, 20, 30), cal).map(\.id))")
    owl.care = both.care
    owl.settings.bedtime = true
    check(News.plan(owl, now: at(wed, 17), cal).filter { $0.id.hasPrefix("care-evening") }.count == 5, "Geht es erst nach Mitternacht ins Bett, bleibt es bei 21 Uhr")
    let lying = [News.Card(id: "bedtime-4", day: wed)]
    check(News.update(both, now: at(wed, 23), open: false, cards: lying, cal).drop.isEmpty && News.update(both, now: at(wed + 1, 7), open: false, cards: lying, cal).drop == ["bedtime-4"] && News.update(both, now: at(wed, 23), open: true, cards: lying, cal).drop == ["bedtime-4"], "Liegt da, bis du die App öffnest oder ein neuer Tag anfängt")

    // An freien Tagen meldet sich der Morgen eine Viertelstunde, nachdem du meist aufwachst
    check(News.time(term, free: true, today: school - 5) == (10, 15) && News.time(blank, free: true, today: wed) == (9, 30) && News.time(term, free: false, today: wed) == (7, 0), "\(News.time(term, free: true, today: school - 5))")
    var fresh = term
    fresh.health[(school - 5).iso]?.wake = 12.5
    check(News.time(fresh, free: true, today: school - 5) == (10, 15), "Die neue Nacht verschiebt den Morgen nicht mehr, sonst käme er zweimal")
    // Auch von einem freien Tag zum nächsten: Was abends für morgen eingetragen ist, gilt morgens noch. Sonst kommt es zweimal oder gar nicht.
    var drift = blank
    drift.settings.morningReminder = true
    let xmas = Day(2026, 12, 24)
    for (i, w) in [9, 9.25, 10.75, 10.5, 9.5, 11, 8.75, 10].enumerated() {
        let day = xmas + i, id = "morning-\((day.weekday + 1) % 7 + 1)"
        func note(_ now: Date) -> Note.When? { News.plan(drift, now: now, cal).first { $0.id == id }?.when }
        let t = News.time(drift, free: true, today: day)
        let eve = note(at(day - 1, 22))
        check(eve == .at(at(day, t.hour, t.minute)) || eve == .weekly((day.weekday + 1) % 7 + 1, hour: t.hour, minute: t.minute), "Abends schon die Zeit von morgen: \(String(describing: eve))")
        drift.health[day.iso] = HealthDay(sleep: 8, bed: w - 9, wake: w, awake: 0.4)
        // Kam sie schon, darf heute keine zweite mehr stehen, auch keine wöchentliche mit späterer Uhrzeit
        for h in t.hour + 1..<14 {
            switch note(at(day, h)) {
            case let .at(x)?: check(Day(x, calendar: cal) > day, "Zweimal am \(day)")
            case let .weekly(_, hour, minute)?: check(at(day, hour, minute) <= at(day, h), "Wöchentlich nochmal am \(day)")
            default: check(false, "Fehlt am \(day)")
            }
        }
    }
    fresh.settings.weekendHour = 11
    check(News.time(fresh, free: true, today: school - 5) == (11, 0), "Selbst eingestellt gewinnt")

    // Neue Felder fehlen in alten Daten
    do {
        var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(own)) as! [String: Any]
        var s = old["settings"] as! [String: Any]
        s["wakeWork"] = nil; s["wakeFree"] = nil; s["bedtime"] = nil
        old["settings"] = s
        let back = try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: old))
        check(back.settings.wakeWork == nil && back.settings.bedtime == nil && back.health == own.health, "Alte Daten bleiben lesbar")
        check(try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(own)) == own, "Eigene Aufstehzeit wird gespeichert")
    } catch { check(false, "Laden: \(error)") }

    testNights()

    // Zufällige Daten: nie eine unmögliche Zeit, nie ein kaputter Satz
    var g = Rng(s: 5)
    for _ in 0..<1500 {
        var d = AppData(startDay: wed)
        for i in 0..<Int.random(in: 0...40, using: &g) where Double.random(in: 0..<1, using: &g) < 0.8 {
            let bed = Double.random(in: -4...5, using: &g), wake = bed + Double.random(in: 3...12, using: &g)
            var h = HealthDay(sleep: wake - bed - 0.3)
            if Bool.random(using: &g) { h.bed = bed; h.wake = wake; h.awake = Double.random(in: 0...2, using: &g) }
            d.health[(wed - i).iso] = h
            if Double.random(in: 0..<1, using: &g) < 0.4 { train(&d, wed - i) }
        }
        if Bool.random(using: &g) { d.settings.wakeWork = Double(Int.random(in: 16...48, using: &g)) / 4 }
        let now = at(wed, Int.random(in: 0...23, using: &g), Int.random(in: 0...59, using: &g)), l = Bedtime.next(d, now: now, cal)
        let ok = l.allSatisfy { $0.bed >= -4 && $0.bed < $0.wake - 3 && $0.sleep > 5.9 && $0.sleep < 10.1 && same($0.bed * 12, ($0.bed * 12).rounded()) }
        let c = NightChart(d, plans: l, count: Bool.random(using: &g) ? 14 : 30, width: 393, height: 300)
        let fits = c.bars.count >= NightChart.least || !c.timed
        let inside = c.bars.allSatisfy { $0.top >= 0 && $0.bottom <= 300 - NightChart.foot + 0.001 && $0.top <= $0.bottom && $0.x - c.thick / 2 >= c.left - 0.001 && $0.x + c.thick / 2 <= 369.001 }
        let words = l.map(\.why) + [Nights.rhythm(d, until: wed), Bedtime.card(d, now: now, cal).text] + (Nights.latest(d, until: wed).map { [Nights.verdict(d, $0)] } ?? [])
        if !ok || !fits || !inside || Bedtime.calls(d, now: now, cal).count > 7 || words.contains(where: { $0.contains("nan") || $0.contains("–") || $0.contains("!") || $0.contains("Optional") }) {
            check(false, "Zufall: \(ok) \(fits) \(inside) \(l.first.map { "\($0)" } ?? "")")
            return
        }
    }
    check(true, "Zufällige Nächte")
}

/// Sätze und Bild zu den Nächten, die schon waren
private func testNights() {
    let wed = Day(2026, 12, 23)
    func data(_ nights: [(bed: Double, sleep: Double)]) -> AppData {
        var d = AppData(startDay: wed)
        for (i, n) in nights.enumerated() { d.health[(wed - i).iso] = HealthDay(sleep: n.sleep, bed: n.bed, wake: n.bed + n.sleep + 0.5, deep: 1.25, rem: 1.75, awake: 0.5) }
        return d
    }
    func verdict(_ last: Double, _ before: Double?) -> String {
        let d = data([(-1, last)] + (before.map { b in Array(repeating: (-1, b), count: 20) } ?? []))
        return Nights.verdict(d, Nights.latest(d, until: wed)!)
    }
    check([-1.5, -0.1, 0.4, 1, -2, 12.5].map(Nights.word) == ["halb elf", "zwölf", "halb eins", "eins", "zehn", "halb eins"], "Uhrzeiten in Worten")
    check([1, 44, 57, 90, 115, 130, 400].map(Nights.much) == ["1 Minute", "44 Minuten", "eine Stunde", "anderthalb Stunden", "zwei Stunden", "etwa zwei Stunden", "über vier Stunden"], "Unterschiede in Worten: \([1, 44, 57, 90, 115, 130, 400].map(Nights.much))")
    // Ein Satz zur Nacht
    check(verdict(7.25, 7.3) == "So viel wie sonst, aber bis 8 Stunden fehlen 45 Minuten.", verdict(7.25, 7.3))
    check(verdict(8.4, 7.4) == "Eine Stunde mehr als sonst, und das ist genug.", verdict(8.4, 7.4))
    check(verdict(6, 7.5) == "Anderthalb Stunden weniger als sonst, geh heute rechtzeitig ins Bett.", verdict(6, 7.5))
    check(verdict(8.1, 8.6) == "30 Minuten weniger als sonst, aber immer noch genug.", verdict(8.1, 8.6))
    check(verdict(7.7, nil) == "Empfohlen sind in deinem Alter 8 bis 10 Stunden, es fehlen also 18 Minuten." && verdict(8, nil).hasPrefix("Genug."), verdict(7.7, nil))
    check(Nights.spoken(7.2667) == "7 Stunden 16 Minuten" && Nights.spoken(8) == "8 Stunden", "Zum Vorlesen")
    check(Science.sleep.map(\.id) == ["food-sleep", "sleep", "skin-sleep", "sleep-band"], "Studien zum Schlaf")
    check(verdict(7.9, 7.4) == "30 Minuten mehr als sonst, fast 8 Stunden." && verdict(7.9, 7.9) == "So viel wie sonst, fast 8 Stunden." && verdict(7.9, 8.5).hasSuffix("aber immer noch fast 8 Stunden.") && verdict(7.9, nil).hasPrefix("Fast genug."), verdict(7.9, 7.4))
    // Aufteilung
    let parts = Nights.parts(HealthDay(sleep: 7.5, deep: 1.25, rem: 1.75, awake: 0.5))
    check(parts.map(\.id) == ["Tief", "Traum", "Leicht", "Wach"] && parts.map(\.hours) == [1.25, 1.75, 4.5, 0.5], "Aufteilung")
    check(Nights.parts(HealthDay(sleep: 7.5)).isEmpty && Nights.parts(HealthDay(sleep: 7.5, deep: 5, rem: 4)).isEmpty && Nights.parts(HealthDay(sleep: 7.5, deep: 1, rem: 1)).count == 3, "Fehlende und unmögliche Phasen")
    // Letzte Nacht
    var gap = data([(-1, 8), (-1, 7)])
    gap.health[wed.iso] = nil
    check(Nights.latest(gap, until: wed)?.day == wed - 1 && Nights.latest(gap, until: wed + 5) == nil && Nights.latest(data([(-1, 8)]), until: wed)?.span == "23:00 bis 7:30", "Neueste Nacht, höchstens drei Tage alt")
    // Schnitt und Vergleich
    let more = Nights.trend(data((0..<35).map { (-1, $0 < 7 ? 8.0 : 7.5) }), until: wed)
    check(more?.average == 8 && more?.change == 30 && more?.grown == true && more?.text == "30 Minuten mehr als im Monat davor", "Mehr: \(String(describing: more))")
    let less = Nights.trend(data((0..<35).map { (-1, $0 < 7 ? 6.5 : 7.5) }), until: wed)
    check(less?.grown == false && less?.text == "Eine Stunde weniger als im Monat davor", "Weniger: \(less?.text ?? "")")
    check(Nights.trend(data((0..<35).map { _ in (-1, 7.5) }), until: wed)?.text == "So viel wie im Monat davor", "Gleich")
    check(Nights.trend(data([(-1, 8), (-1, 8)]), until: wed) == nil && Nights.trend(data(Array(repeating: (-1, 8), count: 5)), until: wed)?.change == nil, "Zu wenig Nächte")
    // Regelmäßig?
    func rhythm(_ beds: [Double]) -> String { Nights.rhythm(data(beds.map { ($0, 7) }), until: wed) }
    check(rhythm([-1]) == "Noch vier Nächte, dann steht hier, wie regelmäßig du schläfst." && rhythm([-1, -1, -1, -1]).hasPrefix("Noch eine Nacht,"), rhythm([-1]))
    check(rhythm(Array(repeating: -1.5, count: 14)) == "Du schläfst jeden Abend etwa um die gleiche Zeit ein, gegen halb elf.", "Regelmäßig")
    check(rhythm((0..<14).map { Bedtime.free(wed - $0) ? 0.5 : -1 }) == "Vor der Schule schläfst du gegen elf ein, sonst gegen halb eins.", "Wochenende später")
    check(rhythm((0..<14).map { $0 % 2 == 0 ? -2 : 1 }) == "Du schläfst mal um zehn, mal um eins ein.", rhythm((0..<14).map { $0 % 2 == 0 ? -2 : 1 }))
    check(rhythm((0..<14).map { $0 % 3 == 0 ? -1.5 : -0.5 }) == "Du schläfst meist zwischen halb elf und halb zwölf ein.", rhythm((0..<14).map { $0 % 3 == 0 ? -1.5 : -0.5 }))

    // Bild: Am Anfang füllen die nächsten Abende die Spalten, später die Nächte
    func chart(_ d: AppData, _ count: Int = 14) -> NightChart { NightChart(d, plans: Bedtime.next(d, now: Bedtime.date(8, wed)), count: count, width: 393, height: 300) }
    let none = chart(AppData(startDay: wed)), one = chart(data([(0.5, 7.5)])), many = chart(data(Array(repeating: (-1, 8.5), count: 60))), month = chart(data(Array(repeating: (-1, 7), count: 60)), 30)
    check(none.bars.map(\.look) == Array(repeating: .planned, count: 7) && none.bars[0].day == wed + 1 && none.timed, "Noch keine Nacht")
    check(one.bars.map(\.look) == [.short] + Array(repeating: .planned, count: 6) && one.bars[0].day == wed, "Erste Nacht")
    check(many.bars.count == 14 && many.bars.last?.day == wed && many.bars.allSatisfy { $0.look == .full && $0.name.count == 2 }, "Zwei Wochen")
    check(month.bars.count == 30 && month.bars.filter { !$0.name.isEmpty }.map(\.name) == ["30.11.", "7.12.", "14.12.", "21.12."] && month.thick < many.thick, "Dreißig Nächte: \(month.bars.map(\.name))")
    check(chart(data(Array(repeating: (-1, 7), count: 9)), 30).bars.count == 9, "Neun Nächte brauchen neun Spalten")
    // Früher einschlafen heißt weiter oben, länger schlafen heißt länger
    let two = chart(data([(-2, 9), (1, 6)] + Array(repeating: (-1, 7), count: 12))), a = two.bars[13], b = two.bars[12]
    check(a.top < b.top && a.bottom - a.top > b.bottom - b.top && two.bed.y < two.wake.y, "Oben ist Abend, unten ist Morgen")
    check(two.day(at: a.x + 3) == wed && two.day(at: 0) == wed - 13, "Antippen")
    // Eine Nacht ohne Uhrzeit steht blass auf dem Boden, eine fehlende bleibt leer
    var odd = data(Array(repeating: (-1, 7), count: 14))
    odd.health[(wed - 3).iso] = HealthDay(sleep: 7)
    odd.health[(wed - 5).iso] = nil
    let c = chart(odd)
    check(c.bars[10].look == .loose && c.bars[10].bottom == 300 - NightChart.foot && c.bars[8].look == .none, "Ohne Uhrzeit")
    // Gar keine Uhrzeiten: Dann zählt nur die Länge, von unten nach oben
    var typed = AppData(startDay: wed)
    for i in 0..<9 { typed.health[(wed - i).iso] = HealthDay(sleep: 7 + Double(i % 3)) }
    let k = chart(typed)
    check(!k.timed && k.bars.count == 9 && k.bars.allSatisfy { $0.bottom == 300 - NightChart.foot } && k.bars[8].look == .short && k.bars[7].look == .full && k.bed.text == "9\u{00A0}h", "Nur Dauern")
}
