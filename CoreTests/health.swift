import Foundation

/// Schlaf, Puls und Training aus Apple Health, so wie Google Health, das iPhone und andere Apps es schreiben
func testHealth() {
    let google = "com.fitbit.FitbitMobile", phone = "com.apple.health.9F1A", other = "com.example.sleep"
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
    let today = Day(2026, 12, 24)
    func at(_ d: Day, _ h: Int = 0, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: d.ymd.y, month: d.ymd.m, day: d.ymd.d, hour: h, minute: m))! }
    func part(_ a: Date, _ b: Date, _ k: SleepPart.Kind = .stage, _ s: String? = nil) -> SleepPart { SleepPart(start: a, end: b, kind: k, source: s ?? google) }
    func hours(_ p: [SleepPart], _ d: Day = Day(2026, 12, 24)) -> Double? { SleepMath.nights(p, cal)[d]?.hours }
    func near(_ a: Double?, _ b: Double) -> Bool { a.map { abs($0 - b) < 0.01 } ?? false }

    // Phasen, die sich überlappen, zählen einmal. Im Bett zählt nie.
    let night = [part(at(today - 1, 22, 30), at(today, 6, 45), .bed), part(at(today - 1, 23), at(today, 1)), part(at(today, 0, 59), at(today, 4)), part(at(today, 4), at(today, 6, 30))]
    check(near(hours(night), 7.5), "Eine Nacht aus Phasen: \(hours(night) ?? 0)")
    check(near(hours(night + night), 7.5), "Doppelt geschrieben zählt einmal")
    check(near(hours(night.shuffled()), 7.5), "Reihenfolge ist egal")
    // „Schläft“ über alles, „wach“ obendrauf
    check(near(hours([part(at(today - 1, 23), at(today, 7), .asleep), part(at(today, 3), at(today, 3, 30), .awake)]), 7.5), "Wachzeit geht ab")
    // Zwei Quellen: Google gewinnt, auch wenn das iPhone mehr zählt
    let sleepy = [part(at(today - 1, 22), at(today, 8), .asleep, phone), part(at(today - 1, 22), at(today, 7, 30), .asleep, other)]
    check(near(hours(night + sleepy), 7.5), "Fitbit vor anderen Apps und iPhone")
    check(near(hours(sleepy), 9.5), "Ohne Fitbit zählt die andere App vor dem iPhone")
    // Nickerchen, kurze Reste, lange Pausen
    check(SleepMath.nights([part(at(today, 14), at(today, 17, 30))], cal).isEmpty, "Mittagsschlaf ist keine Nacht")
    check(near(hours(night + [part(at(today, 15), at(today, 16))]), 7.5), "Nickerchen kommt nicht dazu")
    check(hours([part(at(today, 2), at(today, 4))]) == nil, "Zwei Stunden: Band war kaum dran")
    check(near(hours([part(at(today - 1, 22), at(today, 2)), part(at(today, 4), at(today, 8))]), 8), "Zwei Stunden wach in der Nacht: beide Teile zählen")
    check(near(hours([part(at(today, 3), at(today, 11, 30))]), 8.5), "Erst um drei ins Bett")
    check(near(SleepMath.nights([part(at(today - 1, 20, 30), at(today, 0, 30))], cal)[today]?.hours, 4), "Um halb eins aufgewacht: gehört zum neuen Tag")
    // Zeitumstellung: Es zählt die wirklich geschlafene Zeit
    let spring = Day(2027, 3, 28), fall = Day(2026, 10, 25)
    check(near(hours([part(at(spring - 1, 23), at(spring, 7))], spring), 7), "Uhr vor")
    check(near(hours([part(at(fall - 1, 23), at(fall, 7))], fall), 9), "Uhr zurück")

    // Ist die Nacht schon ganz da?
    func whole(_ h: Double, _ end: Date, _ now: Date, known: Double? = nil, _ moves: [Date] = []) -> Bool { SleepMath.whole(Night(hours: h, end: end, source: google), known: known, moves: moves, now: now, cal) }
    check(whole(7.2, at(today, 5), at(today, 5, 5)), "Sieben Stunden reichen immer")
    check(!whole(4, at(today, 3), at(today, 5)), "Um fünf schläfst du vielleicht weiter")
    check(!whole(4, at(today, 3), at(today, 7)), "Lücke seit drei Uhr: Es fehlt noch Schlaf")
    check(whole(6, at(today, 6, 30), at(today, 7)), "Gerade aufgewacht")
    check(whole(5, at(today, 5), at(today, 9), [at(today, 5, 30), at(today, 6, 50), at(today, 8)]), "Früh wach und seitdem auf den Beinen")
    check(whole(4, at(today, 3), at(today, 5), known: 3.5), "Mehr als bisher ist nie ein Rückschritt")
    check(!whole(4, at(today, 3), at(today, 7), known: 6), "Weniger als bisher wartet")

    // Puls: der letzte Wert des Tages. Atmung: Mittel der Nacht, ohne Nickerchen.
    func value(_ v: Double, _ a: Date, _ b: Date? = nil, _ s: String? = nil) -> HealthSample { HealthSample(start: a, end: b ?? a, value: v, source: s ?? google) }
    let pulse = HealthDays.pulse([value(60, at(today, 7)), value(57, at(today, 20)), value(70, at(today, 21), nil, phone), value(55, at(today - 1, 0), at(today - 1, 23, 59))], cal)
    check(pulse == [today: 57, today - 1: 55], "Ruhepuls: \(pulse)")
    let breath = HealthDays.night([value(15, at(today - 1, 23), at(today, 6)), value(16, at(today, 2)), value(20, at(today, 15)), value(14, at(today - 1, 14))], cal)
    check(breath == [today: 15.5, today - 1: 14], "Atmung: \(breath)")

    // Zusammengesetzt: Eine halbe Nacht zieht auch den Puls nicht mit rein
    let n = SleepMath.nights(night, cal), p = [value(56, at(today, 6)), value(58, at(today - 1, 6)), value(99, at(today + 1, 6))]
    let done = HealthDays.build(nights: n, whole: true, pulse: p, breath: [], hrv: [], first: today - 5, now: at(today, 7), cal)
    check(done.keys.sorted() == [today - 1, today] && near(done[today]?.sleep, 7.5) && done[today]?.restingHR == 56, "Ganzer Tag: \(done)")
    check(HealthDays.build(nights: n, whole: false, pulse: p, breath: [], hrv: [], first: today - 5, now: at(today, 7), cal)[today] == nil, "Halbe Nacht wartet")
    check(HealthDays.build(nights: [:], whole: true, pulse: p, breath: [], hrv: [], first: today - 5, now: at(today, 7), cal)[today] == nil, "Puls ohne Nacht wartet bis mittags")
    check(HealthDays.build(nights: [:], whole: true, pulse: p, breath: [], hrv: [], first: today - 5, now: at(today, 13), cal)[today]?.restingHR == 56, "Mittags zählt er trotzdem")

    // Erkanntes Krafttraining
    let now = at(today, 18)
    func strong(_ l: [(Int, Int, Bool, String)]) -> Date? {
        HealthDays.strength(l.map { HealthWorkout(end: now.addingTimeInterval(Double(-$0.0) * 60), minutes: $0.1, strength: $0.2, source: $0.3) }, own: "de.nicnocc.ascend", now: now)?.end
    }
    check(strong([(30, 45, true, google), (5, 20, false, google)]) == now.addingTimeInterval(-1800), "Krafttraining erkannt, der Spaziergang danach stört nicht")
    check(strong([(30, 90, false, google)]) == nil, "Fußball zählt nicht")
    check(strong([(30, 12, true, google)]) == nil && strong([(200, 45, true, google)]) == nil && strong([(30, 45, true, "de.nicnocc.ascend")]) == nil, "Zu kurz, zu alt, von Ascend selbst")

    // Zufällig: nie negative oder unmögliche Nächte, nie mehr als eine pro Tag
    var g = SystemRandomNumberGenerator()
    for _ in 0..<2000 {
        let l = (0..<Int.random(in: 0...14, using: &g)).map { _ -> SleepPart in
            let a = at(today - 3).addingTimeInterval(Double(Int.random(in: 0...(4 * 86400), using: &g)))
            return part(a, a.addingTimeInterval(Double(Int.random(in: -600...(9 * 3600), using: &g))), [.bed, .awake, .asleep, .stage].randomElement(using: &g)!, [google, phone, other].randomElement(using: &g)!)
        }
        for (d, n) in SleepMath.nights(l, cal) where !(3...16).contains(n.hours) || n.end <= at(d - 1) || n.end > at(d + 1, 6) { check(false, "Unmögliche Nacht \(d.iso) \(n)"); return }
    }
    check(true, "Zufällige Nächte")

    warnRates()
    warnCauses()
    warnWords()
    sickPlan()
    sickBlock()
    sickData()
}

// MARK: Werde ich krank?

private let begin = Day(2026, 6, 1) // Montag

/// Nächte von jemandem, der montags Fußball spielt und viermal trainiert. Nach dem Fußball schlägt das Herz nachts drei bis vier Schläge schneller, so wie bei den Spielerinnen in Costa 2019.
private func sporty(_ g: inout Rng, days: Int, football: Double = 3.5) -> AppData {
    var a = AppData(startDay: begin), drift = 0.0
    for i in 0..<days {
        let day = begin + i, eve = day - 1, sleep = 7.6 + gauss(&g) * 0.8
        drift = drift * 0.85 + gauss(&g) * 0.7
        var hr = 58 + drift + gauss(&g) * 1.2 - 0.9 * (sleep - 7.6)
        if i > 0, a.week[eve.weekday].plays { hr += max(0, football + gauss(&g) * 2) }
        if i > 0, a.week[eve.weekday].trains { hr += max(0, 1.2 + gauss(&g)) }
        a.health[day.iso] = HealthDay(sleep: sleep, restingHR: hr.rounded(), respiration: 15.5 + gauss(&g) * 0.5)
        if a.week[day.weekday].trains { a.sessions.append(Session(day: day, focus: i % 2 == 0 ? .push : .pull, place: .home, minutes: 40, logs: [])) }
    }
    return a
}

/// Ein Infekt: Der Puls steigt über vier Nächte, der Atem geht etwas mit
private func infect(_ a: inout AppData, from day: Day, _ rise: [Double]) {
    for (k, up) in rise.enumerated() {
        a.health[(day + k).iso]!.restingHR! += up
        a.health[(day + k).iso]!.respiration! += up * 0.15
    }
}

private func warnRates() {
    var g = Rng(s: 5)
    // Die ersten 16 Nächte: Ab der sechsten gibt es eine Einschätzung, und die soll niemanden umsonst erschrecken
    func early(_ people: Int, _ make: (inout Rng) -> AppData) -> (alert: Double, watch: Double, scared: Double) {
        var alert = 0, watch = 0, scared = 0, nights = 0
        for _ in 0..<people {
            let a = make(&g), book = HealthBaseline.Book(a, to: begin + 15, back: 15), l = (0..<16).map { book.level(begin + $0) }
            check(l.prefix(5).allSatisfy { $0 == .learning } && !l.dropFirst(5).contains(.learning), "Ab der sechsten Nacht gibt es eine Einschätzung")
            nights += 11
            alert += l.filter { $0 == .alert }.count
            watch += l.filter { $0 == .watch }.count
            if l.contains(.alert) { scared += 1 }
        }
        return (Double(alert) / Double(nights), Double(watch) / Double(nights), Double(scared) / Double(people))
    }
    let calm = early(400) { healthy(&$0, days: 16) }, busy = early(400) { sporty(&$0, days: 16) }, hard = early(400) { sporty(&$0, days: 16, football: 5) }
    for (n, r) in [("ohne Sport", calm), ("mit Fußball und Training", busy), ("mit hartem Fußball", hard)] {
        print(String(format: "  Erste 16 Nächte %@: Warnung an %.2f %% der Tage, Vielleicht an %.2f %%, umsonst gewarnt %.1f %% der Leute", n as NSString, 100 * r.alert, 100 * r.watch, 100 * r.scared))
    }
    check(calm.scared < 0.03 && busy.scared < 0.05 && hard.scared < 0.08, "Am Anfang kaum Fehlalarme")
    check(busy.watch < 0.02, "Auch „Vielleicht“ bleibt selten")

    // Ein echter Anstieg fällt trotzdem auf, der starke fast immer
    func found(_ people: Int, days: Int, at: Int, _ rise: [Double]) -> (alert: Double, any: Double) {
        var alert = 0, any = 0
        for _ in 0..<people {
            var a = sporty(&g, days: days)
            infect(&a, from: begin + at, rise)
            let book = HealthBaseline.Book(a, to: begin + at + 3, back: 5), l = (0..<4).map { book.level(begin + at + $0) }
            if l.contains(.alert) { alert += 1 }
            if l.contains(where: { $0.rawValue >= HealthBaseline.Level.watch.rawValue }) { any += 1 }
        }
        return (Double(alert) / Double(people), Double(any) / Double(people))
    }
    for (n, days, at, rise, want) in [("ab Nacht 7", 12, 6, [5.0, 10, 12, 10], 0.8), ("ab Nacht 11", 16, 10, [5.0, 10, 12, 10], 0.85), ("nach zwei Monaten", 70, 64, [5.0, 10, 12, 10], 0.95), ("leichter, nach zwei Monaten", 70, 64, [3.0, 6, 8, 7], 0.7)] {
        let r = found(200, days: days, at: at, rise)
        print(String(format: "  Infekt %@: gewarnt %.0f %%, mindestens Vielleicht %.0f %%", n as NSString, 100 * r.alert, 100 * r.any))
        check(r.alert >= want, "Infekt \(n) wird erkannt: \(r)")
    }

    // Nach Monaten mit Fußball und Training
    var alerts = 0, watches = 0, total = 0
    for _ in 0..<30 {
        let a = sporty(&g, days: 160), book = HealthBaseline.Book(a, to: begin + 159, back: 100)
        for i in 60..<160 {
            let l = book.level(begin + i)
            total += 1
            if l == .alert { alerts += 1 } else if l == .watch { watches += 1 }
        }
    }
    print(String(format: "  Mit Fußball und Training nach zwei Monaten: Warnung an %.2f %% der Tage, Vielleicht an %.2f %%", 100 * Double(alerts) / Double(total), 100 * Double(watches) / Double(total)))
    check(Double(alerts) / Double(total) < 0.01, "Fußball macht keine Fehlwarnungen")
}

/// 60 gleichmäßige Nächte: Puls 57 bis 59, Atmung 15,3 bis 15,7, Schlaf um 7,6 Stunden
private func steady(_ days: Int = 60, week: [DayKind] = Array(repeating: .rest, count: 7)) -> AppData {
    var a = AppData(startDay: begin)
    a.week = week
    for i in 0..<days { a.health[(begin + i).iso] = HealthDay(sleep: 7.6 + Double(i % 5 - 2) * 0.2, restingHR: 58 + Double(i % 3 - 1), respiration: 15.5 + Double(i % 5 - 2) * 0.1) }
    return a
}

// MARK: Gründe

private func warnCauses() {
    let day = begin + 57, eve = day - 1 // Dienstag nach Fußball am Montag
    let play: [DayKind] = [.football, .training, .training, .rest, .training, .training, .rest]
    func read(_ hr: Double, breath: Double = 15.5, sleep: Double = 7.6, week: [DayKind], trained: Bool = false, _ change: (inout AppData) -> Void = { _ in }) -> HealthBaseline.Reading {
        var a = steady(57, week: week)
        a.health[day.iso] = HealthDay(sleep: sleep, restingHR: hr, respiration: breath)
        if trained { a.sessions = [Session(day: eve, focus: .push, place: .home, minutes: 40, logs: [])] }
        change(&a)
        return HealthBaseline.reading(a, today: day)
    }
    let free = Array(repeating: DayKind.rest, count: 7)
    check(day.weekday == 1 && eve.weekday == 0, "Dienstag nach dem Fußball")
    check(read(58, week: free).facts == "Ruhepuls 58, genau wie sonst." && read(57, week: free).facts == "Ruhepuls 57, sonst 58.", "Ruhig: \(read(57, week: free).facts)")
    // Fünf Schläge mehr: ohne Grund auffällig, nach dem Fußball nicht
    check(read(63, week: free).level == .watch, "Fünf mehr ohne Grund: \(read(63, week: free))")
    let ball = read(63, week: play)
    check(ball.level == .calm && ball.facts == "Ruhepuls 63, sonst 58. Das kommt wahrscheinlich vom Fußball gestern.", "Nach dem Fußball: \(ball.facts)")
    // Viel zu hoch ist es auch nach dem Fußball
    let high = read(70, week: play)
    check(high.level == .alert && high.detail.contains("Das kann auch vom Fußball gestern kommen."), "Trotz Fußball: \(high.detail)")
    // Atmest du auch schneller, zählt der Fußball nicht als Ausrede
    check(read(63, breath: 16.6, week: play).level == .alert, "Puls und Atmung zusammen: \(read(63, breath: 16.6, week: play))")
    check(read(58, breath: 17, week: free).level == .watch, "Nur die Atmung ist viel schneller")
    // Kurze Nacht und Training
    let short = read(62.5, sleep: 5.2, week: free, trained: true)
    check(short.level == .calm && short.facts.hasSuffix("wahrscheinlich vom Training gestern und von der kurzen Nacht."), "Zwei Gründe: \(short.facts)")
    // Locker trainiert zählt nicht als Grund, und wer krank war, hat nicht gespielt
    var soft = steady(57, week: play)
    soft.health[day.iso] = HealthDay(sleep: 7.6, restingHR: 63, respiration: 15.5)
    soft.sessions = [Session(day: eve, focus: .push, place: .home, minutes: 40, logs: [], light: true)]
    check(HealthBaseline.Book(soft, to: day).causes(day) == [.football], "Lockeres Training ist kein Grund")
    soft.ill = [Ill(from: eve - 1, until: day - 0)]
    check(HealthBaseline.Book(soft, to: day).causes(day).isEmpty, "Krank war kein Fußball")
    // Zwei Nächte hintereinander zählen mehr als eine
    let two = read(63, week: free) { $0.health[eve.iso]!.restingHR = 63 }
    check(two.level == .alert, "Zweite auffällige Nacht: \(two)")
    check(HealthBaseline.words([.football, .training, .sleep]) == "vom Fußball und Training gestern und von der kurzen Nacht", "Gründe in Worten")
}

// MARK: Anfang und Worte

private func warnWords() {
    // Seine ersten Tage: Jede Nacht zählt sofort mit
    for n in 1...20 {
        let a = steady(n), today = begin + n - 1, r = HealthBaseline.reading(a, today: today)
        check(r.nights == n && r.day == today, "Nacht \(n) zählt mit: \(r.nights)")
        if n < 6 {
            check(r.level == .learning && r.missing == 6 - n && r.answer == "Noch \(6 - n) \(n == 5 ? "Nacht" : "Nächte")", "Nacht \(n): \(r.answer)")
        } else {
            check(r.level == .calm && r.early == (n < 16) && r.missing == max(0, 16 - n), "Nacht \(n): \(r.answer), noch \(r.missing)")
            check(r.answer == (n < 16 ? "Bisher nicht" : "Sieht nicht danach aus"), "Antwort in Nacht \(n): \(r.answer)")
        }
    }
    // Am Anfang ist der Normalbereich deutlich breiter und wird mit jeder Woche enger
    let widths = [6, 8, 10, 13, 16].map { n in HealthBaseline.restingRange(steady(n), before: begin + n - 1)!.spread }
    check(widths == widths.sorted(by: >) && widths[0] > 1.5 * widths[4], "Breit am Anfang: \(widths)")

    // Noch nichts, heute noch nichts, zwei Monate auf einmal
    let empty = HealthBaseline.reading(AppData(startDay: begin), today: begin)
    check(empty.level == .learning && empty.nights == 0 && empty.missing == 6, "Ohne Fitbit: \(empty)")
    let late = HealthBaseline.reading(steady(40), today: begin + 40)
    check(late.level == .learning && late.answer == "Heute noch keine Werte" && late.missing == 0, "Heute noch keine Werte: \(late)")
    check(HealthBaseline.reading(steady(3), today: begin + 3).answer == "Noch 3 Nächte", "Am Anfang zählt der Weg, nicht die fehlende Nacht")
    check(!HealthBaseline.reading(steady(60), today: begin + 59).early, "Mit alten Werten gibt es nichts zu lernen")
    // Eine Warnung von gestern gilt, bis die neue Nacht da ist
    var old = steady(50)
    old.health[(begin + 49).iso]!.restingHR = 70
    let stale = HealthBaseline.reading(old, today: begin + 50)
    check(stale.level == .alert && stale.facts.hasPrefix("Gestern: Ruhepuls 70") && stale.day == begin + 49, "Warnung bleibt stehen: \(stale.facts)")

    // Frühere Warnungen, die neueste zuerst
    var a = steady(120)
    for d in [40, 41, 80] { a.health[(begin + d).iso]!.restingHR = 69 }
    a.health[(begin + 43).iso]!.restingHR = 68
    a.ill = [Ill(from: begin + 42, until: begin + 46)]
    let past = HealthBaseline.history(a, today: begin + 119)
    check(past.map(\.first) == [begin + 80, begin + 40] && past[1].last == begin + 41 && past[1].peak == 69 && past[1].ill == 2 && past[0].ill == nil, "Frühere Warnungen: \(past)")
    a.health[(begin + 119).iso]!.restingHR = 70
    check(HealthBaseline.history(a, today: begin + 119).count == 2 && HealthBaseline.level(a, on: begin + 119) == .alert, "Die von heute steht schon oben")
    check(HealthBaseline.history(AppData(startDay: begin), today: begin).isEmpty, "Ohne Werte keine Geschichte")

    // Geometrie: Lücken bleiben Lücken, Ausreißer liegen außerhalb des Streifens
    let v: [Double?] = [57, 58, nil, 59, 57, 57, 58, 66, nil, nil, 58, 57, 50, 58], p = WarnPlot(v, low: 55, high: 61, width: 345, height: 72)
    check(p.dots.count == 11 && p.runs.map { $0.bends.count + 1 } == [2, 5, 4] && p.columns.count == 14, "Lücken: \(p.runs.map { $0.bends.count + 1 })")
    check(p.dots.filter { $0.out < 0 }.map(\.slot) == [7] && p.dots.filter { $0.out > 0 }.map(\.slot) == [12], "Ausreißer nach oben und unten")
    check(p.dots.allSatisfy { $0.at.y >= 10.9 && $0.at.y <= 61.1 && $0.at.x >= 12 && $0.at.x <= 333 } && p.top! < p.bottom!, "Alles im Bild")
    for i in 0..<14 { check(WarnPlot.slot(p.columns[i] + 5, width: 345, count: 14) == i, "Finger trifft Nacht \(i)") }
    check(WarnPlot.slot(-50, width: 345, count: 14) == 0 && WarnPlot.slot(900, width: 345, count: 14) == 13, "Finger neben dem Bild")
    for l in [[nil, nil], [58, 58], [nil, 58]] as [[Double?]] { check(WarnPlot(l, low: nil, high: nil, width: 345, height: 72).dots.allSatisfy { $0.at.y.isFinite }, "Kaum Werte") }
    var g = Rng(s: 8)
    for _ in 0..<300 {
        let q = WarnPlot((0..<14).map { _ in Double.random(in: 50...70, using: &g) }, low: 55, high: 61, width: 345, height: 72)
        for r in q.runs {
            var from = r.start
            for b in r.bends { let lo = min(from.y, b.to.y) - 0.01, hi = max(from.y, b.to.y) + 0.01; check((lo...hi).contains(b.a.y) && (lo...hi).contains(b.b.y), "Linie schießt nicht über"); from = b.to }
        }
    }

    // Alles, was hier auf dem Bildschirm steht
    var texts = Science.health.flatMap { [$0.topic, $0.claim, $0.meaning, $0.source] }
    for r in [empty, late, stale] + (1...20).map({ HealthBaseline.reading(steady($0), today: begin + $0 - 1) }) { texts += [r.title, r.detail, r.answer, r.facts] }
    for t in texts {
        check(!t.contains("  ") && !t.contains(" – ") && t.range(of: #"\b(Sie|Ihr|Ihre|Ihnen)\b"#, options: .regularExpression) == nil && t.range(of: "[0-9] %", options: .regularExpression) == nil, "Du und einfache Zeichen: \(t)")
    }
    check(Set(Science.health.map(\.id)).count == Science.health.count && Science.health.allSatisfy { $0.url.hasPrefix("https://doi.org/10.") && $0.claim.count <= 380 && $0.meaning.count <= 330 }, "Studien: \(Science.health.map { ($0.claim.count, $0.meaning.count) })")
}

// MARK: Krank gemeldet

private func sickPlan() {
    // Mittwoch krank, Samstag wieder fit
    var d = steady(0, week: [.football, .training, .training, .rest, .training, .training, .rest])
    let mon = begin + 28, wed = mon + 2, sat = mon + 5
    d.sessions = [Session(day: mon + 1, focus: .push, place: .home, minutes: 40, logs: [])]
    let before = Planner.week(d, containing: wed)
    Sick.start(&d, from: wed)
    let now = Planner.week(d, containing: wed)
    check(now.map(\.ill) == [false, false, true, true, true, false, false] && now.map(\.focus) == [nil, .push, nil, nil, nil, .pull, nil], "Am ersten Tag rechnet der Plan mit drei Tagen Pause: \(now.map(\.focus))")
    check(now.filter(\.ill).allSatisfy { $0.kind == .rest } && Sick.now(d) == Ill(from: wed) && Readiness.of(d, on: wed).sick, "Pause steht da")
    check(Planner.plan(d, on: sat, today: sat).ill && Planner.plan(d, on: sat + 1, today: sat).ill && !Planner.plan(d, on: sat + 2, today: sat).ill, "Solange du krank bist, ist auch morgen Pause")
    // Der Plan geht da weiter, wo er war
    Sick.end(&d, today: sat)
    check(d.ill == [Ill(from: wed, until: sat)] && Sick.now(d) == nil && d.ill![0].days(sat + 9) == 3, "Drei Tage krank: \(d.ill!)")
    let after = Planner.week(d, containing: sat)
    check(after[5].focus == .pull && !after[5].ill && after[2].ill && before[2].focus == .pull, "Rücken war dran und ist wieder dran")
    check((0..<5).map { Readiness.of(d, on: sat + $0).form } == [.easy, .easy, .easy, .normal, .normal] && Readiness.of(d, on: sat).back && !Readiness.of(d, on: sat).sick, "Drei Tage locker")
    check(Readiness.of(d, on: sat).title == "Noch locker anfangen", "Titel danach")
    let list = Planner.exercises(d, .pull, .home)
    check(Dosing.doses(d, list, form: Readiness.of(d, on: sat).form, phase: Block.phase(d, on: sat)).allSatisfy(\.light), "Das erste Training ist leichter")
    d.formFor = [sat.iso: .normal]
    check(Readiness.of(d, on: sat).form == .normal, "Deine Wahl gilt auch hier")
    d.formFor = nil
    var one = d
    one.ill = [Ill(from: wed, until: wed + 1)]
    check((1...4).map { Sick.back(one, wed + $0) } == [true, true, false, false], "Ein Tag krank: zwei Tage locker")

    // Berg: Kranke Tage zählen nicht als verpasst
    var a = steady(0, week: d.week)
    a.goalDay = begin + 200
    func full(_ day: Day, _ a: inout AppData) {
        a.faces.append(FaceEntry(day: day, angle: .front, guided: true, file: "x"))
        a.checks[day.iso] = DayChecks(creatine: true)
        if a.week[day.weekday].trains { a.sessions.append(Session(day: day, focus: .push, place: .home, minutes: 40, logs: [])) }
    }
    for i in 0..<30 { full(begin + i, &a) }
    let top = Ascent.shape(a, today: begin + 30)
    check(top.share == 1, "Bis hierher alles gemacht")
    let gap = Ascent.shape(a, today: begin + 34)
    Sick.start(&a, from: begin + 30)
    let kind = Ascent.shape(a, today: begin + 34)
    check(gap.share < 0.95 && kind.share == 1, "Ohne Meldung fehlt etwas, krank fehlt nichts: \(gap.share) und \(kind.share)")
    check(kind.done.last!.y >= top.done.last!.y && kind.done.last!.y < top.done.last!.y + 0.02, "Der Berg springt nicht")
    a.faces.append(FaceEntry(day: begin + 31, angle: .front, guided: true, file: "x"))
    a.checks[(begin + 31).iso] = DayChecks(creatine: true)
    check(Ascent.planned(a, begin + 31) == 0 && Ascent.full(a, begin + 31), "Foto und Kreatin reichen krank für einen Stern")
    Sick.end(&a, today: begin + 34)
    for i in 34..<37 { full(begin + i, &a) }
    check(Ascent.shape(a, today: begin + 37).share == 1, "Danach geht es ohne Lücke weiter: \(Ascent.shape(a, today: begin + 37).share)")

    // Monatsrückblick: Der Stern-Zähler zählt kranke Tage nicht, und die Reihe reißt nicht
    var r = steady(0, week: Array(repeating: .rest, count: 7))
    for i in 0..<12 where !(5..<8).contains(i) {
        full(begin + i, &r)
        r.checks[(begin + i).iso]!.star = true
    }
    let june = Month(begin), torn = Recap.of(r, june, today: begin + 11)
    r.ill = [Ill(from: begin + 5, until: begin + 8)]
    let whole = Recap.of(r, june, today: begin + 11)
    check(torn.days == 12 && torn.streak == 5 && torn.starLine == "An 9 von 12 Tagen war alles drin.", "Ohne Meldung: \(torn.starLine)")
    check(whole.days == 9 && whole.streak == 9 && whole.starLine == "An allen 9 Tagen war alles drin.", "Krank gemeldet: \(whole.starLine) Reihe \(whole.streak)")
    r.ill = [Ill(from: begin + 12)]
    check(Recap.of(r, june, today: begin + 13).days == 12, "Noch krank: Die offenen Tage zählen nicht")

    // Report und Essen
    var w = steady(0, week: d.week)
    w.startDay = begin - 30
    let m = begin + 14
    w.sessions = [Session(day: m + 1, focus: .push, place: .home, minutes: 40, logs: [])]
    w.ill = [Ill(from: m + 2, until: m + 5)]
    check(Report.week(w, monday: m, today: m + 6).lead == "1 von 2 Trainings geschafft.", "Report zählt kranke Tage nicht: \(Report.week(w, monday: m, today: m + 6).lead)")
    w.sessions = []
    check(Report.week(w, monday: m, today: m + 6).lead == "Diese Woche warst du krank.", "Report ohne Training")
    w.ill = [Ill(from: m + 2)]
    check(Report.week(w, monday: m, today: m + 3).lead == "Diese Woche ruhst du dich aus.", "Report, solange du krank bist")
    w.ill = [Ill(from: m)]
    check(FoodPlan.hint(w, on: m) == nil && FoodPlan.after(w, on: m + 1) == nil, "Krank gibt es keinen Hinweis zu Fußball und Training")
}

private func sickBlock() {
    let week: [DayKind] = [.rest, .training, .training, .rest, .training, .training, .rest]
    func data(_ weeks: [Int], _ ill: [Ill]) -> AppData {
        var d = steady(0, week: week)
        for (w, n) in weeks.enumerated() { for i in 0..<n { d.sessions.append(Session(day: begin + 7 * w + [1, 2, 4, 5][i], focus: i % 2 == 0 ? .push : .pull, place: .home, minutes: 40, logs: [])) } }
        d.ill = ill
        return d
    }
    let third = begin + 14, fourth = begin + 21
    check(Block.phase(data([4, 4], []), on: third).index == 2, "Dritte Woche")
    // Nur ein Training, dann krank: Die Woche wird wiederholt
    check(Block.phase(data([4, 4, 1], [Ill(from: third + 2, until: third + 6)]), on: fourth).index == 2, "Halbe Woche krank: der Block wartet")
    // Gar kein Training, aber nur fünf Tage krank: auch dann nicht von vorn
    check(Block.phase(data([4, 4, 0], [Ill(from: third + 1, until: third + 6)]), on: fourth).index == 2, "Fünf Tage krank: weiter, wo du warst")
    check(Block.phase(data([4, 4, 0], []), on: fourth).index == 0, "Ohne Grund ausgesetzt: von vorn")
    check(Block.phase(data([4, 4, 0], [Ill(from: third, until: third + 7)]), on: fourth).index == 0, "Eine ganze Woche krank: leichter Neustart")
    check(Block.phase(data([4, 4, 0], [Ill(from: third + 3)]), on: fourth).index == 2 && Block.phase(data([4, 4, 0, 0], [Ill(from: third + 3)]), on: fourth + 7).index == 0, "Noch krank: erst nach sieben Tagen von vorn")
    check(Block.phase(data([4, 4, 2], [Ill(from: third + 4, until: third + 6)]), on: fourth).index == 3, "Zwei Trainings reichen, dann geht es weiter")
}

private func sickData() {
    // Melden, umentscheiden, zurücknehmen
    var d = steady()
    let today = begin + 50
    Sick.start(&d, from: today)
    Sick.start(&d, from: today - 1)
    check(d.ill == [Ill(from: today - 1)], "Seit gestern statt seit heute: \(d.ill!)")
    Sick.start(&d, from: today)
    Sick.end(&d, today: today)
    check(d.ill == nil, "Vertippt: weg, ohne Spuren")
    Sick.start(&d, from: today); Sick.end(&d, today: today + 3); Sick.start(&d, from: today + 3)
    check(d.ill == [Ill(from: today)], "Doch noch krank: dieselbe Krankheit")
    Sick.end(&d, today: today + 5); Sick.start(&d, from: today + 20); Sick.end(&d, today: today + 22)
    check(d.ill!.count == 2 && Sick.on(d, today + 4, today: today + 30) && !Sick.on(d, today + 5, today: today + 30), "Zwei Krankheiten")
    Sick.end(&d, today: today + 40)
    check(d.ill!.count == 2 && d.ill![1].until == today + 22, "Ohne offene Meldung ändert sich nichts")
    check(Sick.since(Ill(from: today), today) == "Krank seit heute" && Sick.since(Ill(from: today - 1), today) == "Krank seit gestern" && Sick.since(Ill(from: today - 3), today) == "Krank seit \((today - 3).longName)" && Sick.since(Ill(from: today - 9), today).hasPrefix("Krank seit dem "), "Seit wann in Worten")

    // Kranke Nächte verschieben den Normalwert nicht
    var a = steady(80), b = a
    for i in 40..<56 { a.health[(begin + i).iso]!.restingHR = 68; b.health[(begin + i).iso]!.restingHR = 68 }
    b.ill = [Ill(from: begin + 42, until: begin + 54)]
    let raw = HealthBaseline.restingRange(a, before: begin + 60)!, clean = HealthBaseline.restingRange(b, before: begin + 60)!
    check(clean.mid == 58 && clean.spread == 1.5 && raw.spread > clean.spread, "Normalwert bleibt: \(clean) statt \(raw)")
    // Krank gemeldet gibt es keine Warnung mehr, und in den ersten Tagen danach nur einen ruhigen Hinweis
    check(HealthBaseline.level(b, on: begin + 41) == .alert && HealthBaseline.level(b, on: begin + 45) == .calm && HealthBaseline.level(b, on: begin + 54) == .watch, "Gemeldet heißt: keine Warnung")
    b.ill = [Ill(from: begin + 50)]
    let r = HealthBaseline.reading(b, today: begin + 51)
    check(r.answer == "Krank gemeldet" && r.detail == "Krank seit gestern. Dein Training wartet auf dich." && r.facts == "Ruhepuls 68, das sind 10 mehr als sonst.", "Text, solange du krank bist: \(r.detail) \(r.facts)")
    b.health[(begin + 51).iso]!.restingHR = 58
    check(HealthBaseline.reading(b, today: begin + 51).facts == "Ruhepuls 58, wieder wie sonst." && HealthBaseline.reading(b, today: begin + 51).detail.hasSuffix("Dein Puls ist wieder wie sonst."), "Puls ist wieder normal")

    // Alte Daten ohne das Feld bleiben lesbar, neue überstehen das Speichern
    do {
        var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(d)) as! [String: Any]
        old["ill"] = nil
        check(try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: old)).ill == nil, "Ohne Feld heißt: nie krank gemeldet")
        check(try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(d)) == d, "Krank gemeldet wird gespeichert")
    } catch { check(false, "Laden: \(error)") }
}
