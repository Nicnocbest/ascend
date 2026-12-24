import Foundation

/// Schlafenszeit, Erinnerung am Abend und das Bild der letzten Nächte
func testBedtime() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
    let wed = Day(2026, 12, 23)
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

    // Aufstehen: ohne Werte 7 und 9 Uhr, Werktage und Wochenende getrennt, selbst gewählt gewinnt
    let blank = AppData(startDay: wed)
    check(Bedtime.wake(blank, on: wed + 1).hour == 7 && Bedtime.wake(blank, on: wed + 3).hour == 9, "Ohne Werte")
    let split = data((wed).self, (0..<21).map { i in Bedtime.free(wed - i) ? (0.5, 9.75, 0.5) : (-1, 6.6, 0.5) })
    check(Bedtime.wake(split, on: wed + 1).hour == Bedtime.five(6.6) && Bedtime.wake(split, on: wed + 3).hour == 9.75, "Werktag \(Bedtime.wake(split, on: wed + 1)), Samstag \(Bedtime.wake(split, on: wed + 3))")
    var own = split
    own.settings.wakeWork = 6.25
    check(Bedtime.wake(own, on: wed + 1) == (6.25, true) && Bedtime.wake(own, on: wed + 3) == (9.75, false) && plan(own, wed + 1).chosen, "Selbst gewählt gilt nur für Werktage")
    check(Bedtime.scope(own, plan(own, wed + 1)) == "Gilt für alle Werktage.", Bedtime.scope(own, plan(own, wed + 1)))
    own.settings.wakeFree = 7
    check(Bedtime.scope(own, plan(own, wed + 3)) == "Gilt fürs ganze Wochenende. Zuletzt bist du gegen 9:45 aufgewacht.", Bedtime.scope(own, plan(own, wed + 3)))
    // Ferien bis 6. Januar, danach halb sieben: am dritten Schultag stimmt es
    let school = Day(2027, 1, 7)
    func term(_ days: Int) -> AppData {
        let last = school + days - 1
        return data(last, (0..<30).map { i in let d = last - i; return d >= school && !Bedtime.free(d) ? (-0.5, 6.5, 0.4) : (0.75, 9.5, 0.4) })
    }
    check(Bedtime.wake(term(1), on: school + 1).hour == 9.5, "Ein früher Tag könnte Zufall sein")
    check(Bedtime.wake(term(2), on: school + 4).hour == 6.5 && Bedtime.wake(term(4), on: school + 4).hour == 6.5, "Nach zwei Schultagen gilt der neue Takt, auch übers Wochenende")
    check(Bedtime.wake(data(wed, [(2, 14.5, 0)]), on: wed + 1).hour == 7, "Unmögliche Aufwachzeiten zählen nicht")

    // Neun Stunden plus Wachzeit und Einschlafen
    let calm = data(wed, Array(repeating: (-1.75, 7.75, 0.5), count: 14))
    let p = plan(calm, wed + 1)
    check(same(p.bed, -2) && same(p.wake, 7.75) && same(p.sleep, 9) && !p.ramp && p.early == nil, "Ganz normal: \(p)")
    check(p.then == "Dann sind es 9\u{00A0}Stunden bis 7:45" && p.why == "Für 9\u{00A0}Stunden Schlaf bis 7:45, dazu 15 Minuten zum Einschlafen und 30 Minuten, die du nachts wach bist.", p.why)
    check(plan(data(wed, [(-1.75, 7.75, 2.5)]), wed + 1).awake == 0.75, "Unruhige Nächte zählen höchstens mit einer Dreiviertelstunde")

    check(plan(blank, wed + 1).why == "Für 9\u{00A0}Stunden Schlaf bis 7:00, dazu 15 Minuten zum Einschlafen und etwa 25 Minuten, die man nachts wach ist.", "Noch nicht gemessen: \(plan(blank, wed + 1).why)")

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
    let mon = Day(2026, 12, 21)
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
    check(Bedtime.calls(late, now: at(wed, 23), cal).count == 6 && Bedtime.calls(late, now: at(wed + 1, 1), cal).count == 6, "Was vorbei ist, kommt nicht mehr")
    check(Bedtime.calls(owl, now: at(wed, 17), cal).count == 2, "Nach Mitternacht nie, am Wochenende schon: \(Bedtime.calls(owl, now: at(wed, 17), cal).map(\.at))")
    var lark = blank
    lark.settings.wakeWork = 4; lark.settings.wakeFree = 4
    check(Bedtime.calls(lark, now: at(wed, 12), cal).allSatisfy { cal.component(.hour, from: $0.at) >= 19 } && plan(lark, wed + 1).bed == -4, "Nie vor 19 Uhr, ins Bett nie vor 20 Uhr")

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
    check(rhythm((0..<14).map { Bedtime.free(wed - $0) ? 0.5 : -1 }) == "Unter der Woche schläfst du gegen elf ein, am Wochenende gegen halb eins.", "Wochenende später")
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
