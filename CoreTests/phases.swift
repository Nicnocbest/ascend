import Foundation

/// Schlafphasen, Einschlafen und Aufwachen aus dem, was Google Health schreibt
func testPhases() {
    let google = "com.fitbit.FitbitMobile", phone = "com.apple.health.9F1A"
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
    let today = Day(2026, 12, 24)
    func at(_ d: Day, _ h: Int = 0, _ m: Int = 0, _ c: Calendar? = nil) -> Date { (c ?? cal).date(from: DateComponents(year: d.ymd.y, month: d.ymd.m, day: d.ymd.d, hour: h, minute: m))! }
    func part(_ a: Date, _ b: Date, _ k: SleepPart.Kind = .stage, _ s: String? = nil) -> SleepPart { SleepPart(start: a, end: b, kind: k, source: s ?? google) }
    func night(_ p: [SleepPart], _ d: Day = Day(2026, 12, 24)) -> Night? { SleepMath.nights(p, cal)[d] }
    func is_(_ v: Double?, _ w: Double) -> Bool { near(v, w, 0.001) }

    // Eine normale Nacht: 22:30 eingeschlafen, 6:45 aufgewacht, zwischendurch eine Viertelstunde wach
    let l = [part(at(today - 1, 22, 15), at(today, 7), .bed), part(at(today - 1, 22, 30), at(today, 0)), part(at(today, 0), at(today, 1), .deep), part(at(today, 1), at(today, 2), .rem),
             part(at(today, 2), at(today, 2, 15), .awake), part(at(today, 2, 15), at(today, 5)), part(at(today, 5), at(today, 5, 30), .deep), part(at(today, 5, 30), at(today, 6, 45), .rem)]
    var n = night(l)!
    check(is_(n.hours, 8) && is_(n.bed, -1.5) && is_(n.wake, 6.75) && n.end == at(today, 6, 45), "Zeiten: \(n)")
    check(is_(n.deep, 1.5) && is_(n.rem, 2.25) && is_(n.awake, 0.25), "Phasen: \(n)")
    check(is_((n.wake ?? 0) - (n.bed ?? 0), n.hours + (n.awake ?? 0)), "Geschlafen und wach ergeben die ganze Zeit")
    check(night(l + l) == n && night(l.shuffled()) == n, "Doppelt oder durcheinander ist egal")
    // Überlappt sich etwas, zählt jede Minute einmal, und leicht bleibt nie negativ
    n = night(l + [part(at(today, 0, 30), at(today, 1, 30), .rem), part(at(today, 1, 30), at(today, 2, 5))])!
    check(is_(n.hours, 8 + 5 / 60.0) && is_(n.deep, 1.5) && is_(n.rem, 2.25), "Überlappung: \(n)")
    // Erst nach Mitternacht eingeschlafen
    check(is_(night([part(at(today, 1, 20), at(today, 9), .deep), part(at(today, 9), at(today, 9, 40))])?.bed, 1 + 20 / 60.0), "Nach Mitternacht eingeschlafen")

    // Ohne Phasen: Zeiten ja, Phasen nein
    n = night([part(at(today - 1, 23), at(today, 7), .asleep), part(at(today, 3), at(today, 3, 30), .awake)])!
    check(is_(n.hours, 7.5) && is_(n.bed, -1) && is_(n.wake, 7) && n.deep == nil && n.rem == nil && n.awake == nil, "Nur „schläft“: \(n)")
    n = night([part(at(today - 1, 23), at(today, 7))])!
    check(n.deep == nil && n.rem == nil && n.awake == nil && is_(n.bed, -1), "Eine ganze Nacht nur leicht gibt es nicht")
    check(night([part(at(today - 1, 23), at(today, 7)), part(at(today, 3), at(today, 4), .deep)])?.rem == 0, "Kein Traumschlaf gemessen ist eine Null")
    // Zwei Quellen: Zeiten und Phasen kommen immer mit der Quelle, die zählt
    n = night(l + [part(at(today - 1, 21), at(today, 8, 30), .asleep, phone)])!
    check(n.source == google && is_(n.bed, -1.5) && is_(n.deep, 1.5), "Fitbit vor iPhone: \(n)")

    // Nickerchen verschieben weder Einschlafen noch Aufwachen
    let sofa = part(at(today - 1, 20, 40), at(today - 1, 21, 30))
    n = night([sofa] + l)!
    check(is_(n.bed, -1.5) && is_(n.hours, 8 + 50 / 60.0), "Sofa am Abend, eine Stunde später ins Bett: \(n)")
    n = night([part(at(today - 1, 21, 10), at(today - 1, 21, 50)), part(at(today, 0), at(today, 7))])!
    check(is_(n.bed, 0) && is_(n.wake, 7), "Sofa zwei Stunden vorher: \(n)")
    n = night(l + [part(at(today, 9, 30), at(today, 10, 40))])!
    check(is_(n.wake, 6.75) && is_(n.awake, 0.25), "Vormittags nochmal hingelegt: \(n)")
    n = night([part(at(today - 1, 22), at(today, 2)), part(at(today, 4), at(today, 8), .deep)])!
    check(is_(n.bed, -2) && is_(n.wake, 8) && is_(n.awake, 2) && is_(n.hours, 8), "Zwei Stunden wach in der Nacht: \(n)")
    n = night([part(at(today - 1, 23), at(today, 5), .rem), part(at(today, 7), at(today, 8, 30))])!
    check(is_(n.wake, 8.5) && is_(n.awake, 2), "Früh wach und nochmal eingeschlafen: \(n)")
    n = night([part(at(today - 1, 22, 50), at(today - 1, 23, 20)), part(at(today - 1, 23, 40), at(today, 7), .rem)])!
    check(is_(n.bed, -70 / 60.0), "Kurz nach dem Einschlafen wach: Es bleibt beim ersten Mal")

    // Zeitumstellung: Es gilt die Uhr an der Wand, geschlafen ist geschlafen
    let spring = Day(2027, 3, 28), fall = Day(2026, 10, 25)
    n = night([part(at(spring - 1, 23), at(spring, 7), .rem)], spring)!
    check(is_(n.bed, -1) && is_(n.wake, 7) && is_(n.hours, 7) && is_(n.awake, 0), "Uhr vor: \(n)")
    n = night([part(at(fall - 1, 23), at(fall, 7), .rem)], fall)!
    check(is_(n.bed, -1) && is_(n.wake, 7) && is_(n.hours, 9) && is_(n.awake, 0), "Uhr zurück: \(n)")
    // Im Urlaub zählt die Uhr dort, auch wenn du schon wieder zuhause bist
    var far = Calendar(identifier: .gregorian)
    far.timeZone = TimeZone(identifier: "Asia/Bangkok")!
    let away = l.map { p -> SleepPart in
        let six = 6 * 3600.0
        return SleepPart(start: p.start.addingTimeInterval(-six), end: p.end.addingTimeInterval(-six), kind: p.kind, source: p.source, zone: far.timeZone)
    }
    n = night(away)!
    check(is_(n.bed, -1.5) && is_(n.wake, 6.75) && is_(n.hours, 8), "Auf Reisen: \(n)")

    // In den Daten
    let day = HealthDays.build(nights: SleepMath.nights(l, cal), whole: true, pulse: [HealthSample(start: at(today, 6), end: at(today, 6), value: 56, source: google)], breath: [], hrv: [], first: today - 5, now: at(today, 7), cal)[today]!
    check(is_(day.sleep, 8) && is_(day.bed, -1.5) && is_(day.wake, 6.75) && is_(day.deep, 1.5) && is_(day.rem, 2.25) && is_(day.awake, 0.25) && day.restingHR == 56, "Alles eingetragen: \(day)")
    check(HealthDays.build(nights: SleepMath.nights(l, cal), whole: false, pulse: [], breath: [], hrv: [], first: today - 5, now: at(today, 7), cal)[today] == nil, "Halbe Nacht wartet auch mit Phasen")
    var h = day
    h.merge(HealthDay(steps: 9000)); check(is_(h.deep, 1.5) && h.steps == 9000, "Schritte lassen die Nacht in Ruhe")
    h.merge(HealthDay(sleep: 8, restingHR: 60)); check(is_(h.deep, 1.5) && h.restingHR == 60, "Nur den Puls von Hand geändert")
    h.merge(HealthDay(sleep: 6.5, restingHR: 60)); check(h.sleep == 6.5 && h.bed == nil && h.deep == nil && h.awake == nil && h.steps == 9000, "Schlaf von Hand: Die alten Zeiten passen nicht mehr")
    h = day; h.merge(HealthDay(sleep: 7, bed: -1, wake: 6)); check(h.bed == -1 && h.deep == nil, "Andere Nacht ohne Phasen")

    // Zufällig: Die Stunden sind genau die von vorher, und die neuen Werte passen immer zusammen
    var g = Rng(s: 24)
    for _ in 0..<3000 {
        let p = (0..<Int.random(in: 1...16, using: &g)).map { _ -> SleepPart in
            let a = at(today - 2, 12).addingTimeInterval(Double(Int.random(in: 0...(2 * 1440), using: &g)) * 60)
            return part(a, a.addingTimeInterval(Double(Int.random(in: -10...300, using: &g)) * 60), [.bed, .awake, .asleep, .stage, .stage, .deep, .rem].randomElement(using: &g)!, [google, phone].randomElement(using: &g)!)
        }
        let plain = p.map { q -> SleepPart in var q = q; if q.kind == .deep || q.kind == .rem { q.kind = .stage }; return q }
        let a = SleepMath.nights(p, cal), b = SleepMath.nights(plain, cal)
        if a.mapValues({ [$0.hours, $0.end.timeIntervalSince1970] }) != b.mapValues({ [$0.hours, $0.end.timeIntervalSince1970] }) { check(false, "Phasen ändern die Stunden"); return }
        for (d, n) in a {
            guard let bed = n.bed, let wake = n.wake else { check(false, "Ohne Zeiten \(d.iso)"); return }
            let light = n.hours - (n.deep ?? 0) - (n.rem ?? 0), ok = wake > bed && bed > -12 && wake < 24 && light > -0.001 && (n.awake ?? 0) >= 0 && (n.deep == nil) == (n.rem == nil)
            // Ohne Nickerchen am Rand geht die Rechnung genau auf
            let sum = n.awake.map { wake - bed <= n.hours + $0 + 0.02 } ?? true
            if !ok || !sum { check(false, "Passt nicht zusammen \(d.iso) \(n)"); return }
        }
    }
    check(true, "Zufällige Nächte")
}
