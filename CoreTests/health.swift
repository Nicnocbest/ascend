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
}
