import Foundation

/// Tipps für die Haut, der Satz am Morgen, was auffällt, und „Definierteres Gesicht“
func testSkintips() {
    let t = Day(2027, 1, 14)
    func scan(_ pimples: Int = 0, red: Double = 3, pores: Int = 0, sharp: Bool = true, top: SkinZone? = nil) -> SkinScan {
        var s = SkinScan(red: red, sharp: sharp)
        s.spots = (0..<pimples).map { SkinSpot(kind: .pimple, x: 0.1 * Double($0 % 9), y: 0.5, r: 0.01, strength: 0.8) } + (0..<pores).map { SkinSpot(kind: .pore, x: 0.5, y: 0.01 * Double($0), r: 0.004, strength: 0.5) }
        if let top { s.zones = Dictionary(uniqueKeysWithValues: SkinZone.allCases.map { ($0.rawValue, $0 == top ? red + 2 : red) }) }
        return s
    }
    func shot(_ day: Day, _ s: SkinScan) -> SkinEntry { SkinEntry(day: day, file: "s\(day.index)", scan: s) }
    /// Ruhige Haut bis gestern: zwei Pickel, kaum Rötung. Die Schonzeit für den Reiniger ist aus.
    func data(_ now: SkinScan? = nil, past: Int = 9, _ change: (inout AppData) -> Void = { _ in }) -> AppData {
        var d = AppData(startDay: t - 60)
        d.care = Care(from: t - 50, mild: t - 40)
        for i in 1...20 { d.checks[(t - i).iso] = DayChecks(care: [.morning]) }
        d.skin = (0..<past).map { shot(t - 1 - $0, scan(2, red: 3 + 0.2 * Double($0 % 3))) } + (now.map { [shot(t, $0)] } ?? [])
        change(&d)
        return d
    }
    func habit(_ d: inout AppData, _ ago: Int, _ h: SkinHabit...) { d.checks[(t - ago).iso, default: DayChecks()].habits = h }
    func tips(_ d: AppData) -> [SkinTip] { SkinTips.today(d, t) }
    func ids(_ d: AppData) -> [String] { tips(d).map(\.id) }
    func tip(_ d: AppData, _ id: String) -> SkinTip? { tips(d).first { $0.id == id } }

    // MARK: Ohne Foto nichts über die Haut
    check(tips(AppData(startDay: t)).isEmpty && SkinTips.morning(AppData(startDay: t), t) == nil && SkinTips.pattern(AppData(startDay: t), t) == nil, "Ohne Daten kein Tipp")
    let old = data(past: 0) { d in d.skin = [shot(t - 3, scan(9, red: 9))]; d.health[t.iso] = HealthDay(sleep: 5.8) }
    check(ids(old) == ["sleep"], "Foto von vor drei Tagen zählt nicht, der Schlaf schon: \(ids(old))")
    check(tip(old, "sleep")?.text.hasPrefix("Nur 5:48\(Num.gap)h geschlafen") == true && tip(old, "sleep")?.text.contains(Bedtime.text(Bedtime.plan(old, for: t + 1).bed)) == true, "Mit seiner Schlafzahl und Bettzeit: \(tip(old, "sleep")?.text ?? "")")
    check(ids(data(scan(1)) { $0.health[t.iso] = HealthDay(sleep: 7) }) == ["calm"], "Sieben Stunden sind keine kurze Nacht")

    // MARK: Pickel
    check(ids(data(scan(3))) == ["pimples"] && tip(data(scan(3)), "pimples")?.text.hasPrefix("Etwa 3 Pickel auf dem Foto von heute.") == true, "Nicht drücken")
    check(tip(data(scan(4)), "pimples")?.text.contains("mehr als sonst") == true && tip(data(scan(3)), "pimples")?.text.contains("mehr als sonst") == false, "Vier statt zwei ist mehr, drei noch nicht")
    let yesterday = data { d in d.skin = [shot(t - 1, scan(4))] }
    check(tip(yesterday, "pimples")?.text.contains("Foto von gestern") == true, "Foto von gestern heißt auch so")
    let picked = data(scan(5)) { habit(&$0, 1, .picked) }
    check(ids(picked).first == "picked" && !ids(picked).contains("pimples"), "Gestern gedrückt: in Ruhe lassen, und das nur einmal: \(ids(picked))")
    check(!ids(data(scan(5)) { habit(&$0, 2, .picked) }).contains("picked"), "Vorgestern gedrückt zählt nicht mehr")

    // MARK: Rot
    let hot = data(scan(1, red: 7, top: .right))
    check(SkinTips.redder(hot, t) && ids(hot) == ["red", "warm"], "Deutlich röter: \(ids(hot))")
    check(tip(hot, "red")?.title == "Reiniger nur abends" && tip(hot, "red")?.text == "Heute röter als sonst, vor allem die rechte Wange. Morgens nur Wasser, dann Lotion auf leicht feuchte Haut.", "Mit der rötesten Stelle: \(tip(hot, "red")?.text ?? "")")
    check(tip(data(scan(1, red: 7, top: .chin)), "red")?.text.contains("das Kinn") == true, "Das Kinn, nicht die")
    let fresh = data(scan(1, red: 7)) { habit(&$0, 3, .new) }
    check(ids(fresh).prefix(2) == ["new", "red"] && tip(fresh, "new")?.text.contains("am Montag") == true, "Erst das Neue weglassen: \(tip(fresh, "new")?.text ?? "")")
    check(ids(data(scan(1, red: 7)) { habit(&$0, 8, .new) }) == ["red", "warm"], "Nach über einer Woche war es nicht mehr das Neue")
    check(!SkinTips.redder(data(scan(1, red: 4.2)), t) && !SkinTips.redder(data(scan(1, red: 7), past: 2), t) && !SkinTips.redder(data(scan(1, red: 3.4)), t), "Kaum sichtbar oder zu wenige Fotos: kein „röter als sonst“")
    let wild = data(scan(1, red: 7)) { d in d.skin = [shot(t, scan(1, red: 7))] + (1...10).map { shot(t - $0, scan(1, red: $0 % 2 == 0 ? 4 : 7.5)) } }
    check(!SkinTips.redder(wild, t), "Schwankt es immer so stark, ist es nicht röter als sonst")
    let rosy = data { d in d.skin = (0...9).map { shot(t - $0, scan(1, red: 6.5, top: .left)) } }
    check(ids(rosy) == ["red", "warm"] && tip(rosy, "red")?.text.hasPrefix("Heute sichtbar rot, vor allem die linke Wange.") == true, "Immer rot heißt nicht röter: \(tip(rosy, "red")?.text ?? "")")

    // MARK: Alles ruhig
    check(tips(data(scan(0))).map(\.title) == ["Alles ruhig"] && tips(data(scan(0)))[0].text == "Keine Pickel zu sehen und nicht röter als sonst. Mach genau so weiter.", "Alles ruhig")
    check(!tips(data(scan(1), past: 0))[0].text.contains("sonst.") && tips(data(scan(0), past: 0))[0].text.contains("Foto von heute"), "Beim ersten Foto gibt es kein „als sonst“")
    check(ids(data(scan(2)) { $0.health[t.iso] = HealthDay(sleep: 6) }) == ["calm", "sleep"], "Ruhig und trotzdem kurze Nacht")

    // MARK: Waschen
    check(tip(data(scan(1)) { $0.checks[(t - 1).iso] = nil }, "wash")?.text.contains("Gestern fehlt der Haken") == true, "Gestern gar nichts")
    check(!ids(data(scan(1)) { $0.care = nil; $0.checks = [:] }).contains("wash") && !ids(data(scan(1)) { $0.care?.from = t; $0.checks = [:] }).contains("wash"), "Ohne Pflege oder am ersten Tag fehlt nichts")
    let late = data(scan(1)) { $0.care?.evening = true }
    check(tip(late, "wash")?.title == "Heute Abend waschen", "Gestern Abend nicht")
    check(!ids({ var d = late; d.checks[(t - 1).iso]?.care = [.morning, .workout]; return d }()).contains("wash") && !ids({ var d = late; d.checks[t.iso] = DayChecks(care: [.morning]); return d }()).contains("wash"), "Nach dem Training oder heute schon gewaschen reicht")
    let gym = data(scan(1)) { $0.sessions = [Session(day: t - 1, focus: .push, place: .home, minutes: 40, logs: [])] }
    check(tip(gym, "wash")?.text.contains("Gestern hast du trainiert") == true && tip(gym, "wash")?.finding == "skin-sweat", "Nach dem Training nicht gewaschen")
    let sweaty = data(scan(1)) { $0.care?.sweat = t.date; $0.checks[t.iso] = DayChecks(care: [.morning]) }
    check(tip(sweaty, "wash")?.title == "Erst das Gesicht waschen" && !ids({ var d = sweaty; d.care?.washed = t.date.addingTimeInterval(900); return d }()).contains("wash"), "Heute trainiert und noch nicht gewaschen")

    // MARK: Süßes und Salziges
    let sweet = data(scan(5)) { habit(&$0, 1, .sweet) }
    check(tip(sweet, "sweet")?.title == "Heute lieber Wasser statt Cola" && tip(sweet, "sweet")?.text.contains("nur manchen") == true && tip(sweet, "sweet")?.finding == "skin-diet", "Süßes und mehr Pickel")
    check(!ids(data(scan(3)) { habit(&$0, 1, .sweet) }).contains("sweet") && !ids(data(scan(5)) { habit(&$0, 2, .sweet) }).contains("sweet"), "Ohne mehr Pickel oder nicht gestern: nichts")
    let often = data(scan(3)) { d in for i in [1, 2, 4, 6] { habit(&d, i, .sweet) } }
    check(tip(often, "sweet")?.text.hasPrefix("An 4 der letzten 7 Tage") == true, "Oft Süßes: \(tip(often, "sweet")?.text ?? "")")
    let salty = data(scan(1)) { habit(&$0, 1, .salty) }
    check(tip(salty, "salty")?.finding == "puff-massage" && !ids({ var d = salty; d.care?.puff = false; return d }()).contains("salty") && !ids({ var d = salty; d.checks[t.iso] = DayChecks(care: [.morning]); return d }()).contains("salty"), "Salzig: kühlen, solange es dran ist")

    // MARK: Seit Wochen
    func weeks(_ days: Int, every: Int = 1, _ s: (Int) -> SkinScan) -> AppData { data { d in d.skin = stride(from: 0, to: days, by: every).map { shot(t - $0, s($0)) } } }
    check(ids(weeks(14) { _ in scan(6) }).first == "pharmacy" && ids(weeks(13) { _ in scan(6) }).first == "pharmacy" && !ids(weeks(9) { _ in scan(6) }).contains("pharmacy"), "Zwei Wochen, nicht schon neun Tage")
    check(tip(weeks(14) { _ in scan(6) }, "pharmacy")?.text.contains("Benzoylperoxid") == true && tip(weeks(14) { _ in scan(6) }, "pharmacy")?.finding == "skin-guideline", "Apotheke")
    check(ids(weeks(28) { _ in scan(6) }).first == "doctor" && !ids(weeks(28) { _ in scan(6) }).contains("pharmacy") && ids(weeks(28, every: 2) { _ in scan(6) }).first == "doctor", "Vier Wochen: Hautarzt statt Apotheke, auch mit Lücken")
    check(ids(weeks(28) { _ in scan(1, red: 9.5) }).first == "doctor" && tip(weeks(28) { _ in scan(1, red: 9.5) }, "doctor")?.text.contains("stark rot") == true, "Vier Wochen stark rot")
    check(!ids(weeks(28) { $0 < 5 ? scan(1) : scan(8) }).contains { ["doctor", "pharmacy"].contains($0) }, "In den letzten Tagen besser: nichts davon")
    check(!ids(weeks(14) { _ in scan(4) }).contains("pharmacy") && !ids(weeks(14, every: 4) { _ in scan(6) }).contains("pharmacy"), "Vier Pickel oder nur vier Fotos: nein")
    let sore = weeks(14) { $0 == 0 ? scan(6, red: 8) : scan(6) }
    check(!ids(sore).contains("pharmacy") && ids(sore).first == "red", "Bei gereizter Haut nichts Neues aus der Apotheke: \(ids(sore))")
    check(!ids(weeks(14) { _ in scan(6, red: 7) }).contains("pharmacy") && ids(weeks(28) { _ in scan(6, red: 7) }).first == "doctor", "Immer rot: erst beruhigen, nach vier Wochen trotzdem zum Hautarzt")

    // MARK: Rest
    check(ids(data(scan(1, pores: 20))) == ["calm", "pores"] && !ids(data(scan(1, pores: 20, sharp: false))).contains("pores") && !ids(data(scan(1, pores: 6))).contains("pores"), "Mitesser nur auf scharfen Fotos und ab ein paar mehr")
    check(ids(data(scan(1)) { habit(&$0, 1, .new) }) == ["calm", "fresh"], "Etwas Neues ohne Rötung: eins nach dem anderen")
    let may = Day(2027, 5, 20)
    var summer = AppData(startDay: may - 30); summer.care = Care(from: may - 20); summer.checks[(may - 1).iso] = DayChecks(care: [.morning])
    check(SkinTips.today(summer, may).map(\.id) == ["sun"] && SkinTips.today({ var d = summer; d.care?.items = [.wash, .cream, .sun]; return d }(), may).isEmpty && !ids(data(scan(1))).contains("sun"), "Sonnencreme nur von März bis September, solange sie fehlt")
    let all = data { d in
        d.skin = (0...27).map { shot(t - $0, $0 == 0 ? scan(9, red: 8, pores: 30) : scan(6)) }
        d.health[t.iso] = HealthDay(sleep: 5); d.care?.evening = true
        habit(&d, 1, .sweet, .salty, .new, .picked)
    }
    check(ids(all) == ["doctor", "new", "red", "picked"], "Das Wichtigste zuerst, höchstens vier: \(ids(all))")

    // MARK: Zufällig: Texte, Reihenfolge, Mitteilung
    let known: Set = ["skin-few", "skin-wash", "skin-sweat", "skin-sleep", "skin-sun", "skin-caffeine", "skin-diet", "skin-guideline", "puff-massage", "contour-mewing"]
    let order = ["doctor", "new", "red", "pharmacy", "picked", "pimples", "calm", "wash", "sleep", "sweet", "salty", "pores", "warm", "fresh", "sun"]
    func clean(_ s: String, _ most: Int) -> Bool {
        s.count <= most && !s.contains("  ") && !["–", "—", " - ", "!", "?", "Kalorien", "abnehmen", "Körperfett", "verboten", "Sie ", " Ihr"].contains(where: s.contains)
    }
    var g = Rng(s: 21), seen = Set<String>(), longest = 0
    for _ in 0..<1500 {
        let day = Day(2026, 12, 25) + Int.random(in: 0...280, using: &g)
        var d = AppData(startDay: day - 70)
        if Int.random(in: 0...5, using: &g) > 0 { d.care = Care(from: day - Int.random(in: 0...40, using: &g), evening: Bool.random(using: &g), puff: [nil, true, false].randomElement(using: &g)!) }
        d.settings.perfume = [nil, false].randomElement(using: &g)!
        let bad = Int.random(in: 0...12, using: &g), red = Double.random(in: 1...10, using: &g)
        for i in 0...35 where Int.random(in: 0...4, using: &g) > 0 {
            if Int.random(in: 0...9, using: &g) > 0 { d.skin = (d.skin ?? []) + [shot(day - i, scan(max(0, bad + Int.random(in: -3...3, using: &g)), red: max(0.5, red + Double.random(in: -1.5...2.5, using: &g)), pores: Int.random(in: 0...60, using: &g), top: SkinZone.allCases.randomElement(using: &g)))] }
            d.checks[(day - i).iso] = DayChecks(creatine: Bool.random(using: &g), care: CareMoment.allCases.filter { _ in Int.random(in: 0...2, using: &g) == 0 }, habits: SkinHabit.allCases.filter { _ in Int.random(in: 0...3, using: &g) == 0 })
            d.health[(day - i).iso] = HealthDay(sleep: Double.random(in: 3.5...10, using: &g), restingHR: Double.random(in: 52...70, using: &g))
        }
        if Bool.random(using: &g) { d.care?.sweat = (day - Int.random(in: 0...1, using: &g)).date }
        if Bool.random(using: &g) { d.sessions = [Session(day: day - Int.random(in: 0...1, using: &g), focus: .push, place: .home, minutes: 40, logs: [])] }
        let l = SkinTips.today(d, day), places = l.compactMap { order.firstIndex(of: $0.id) }
        check(l.count <= 4 && places.count == l.count && zip(places, places.dropFirst()).allSatisfy(<), "Reihenfolge \(l.map(\.id))")
        for x in l {
            seen.insert(x.id); longest = max(longest, x.text.count)
            check(clean(x.text, 110) && x.text.hasSuffix(".") && clean(x.title, 31) && !x.title.hasSuffix("."), "Text (\(x.text.count)): \(x.title) / \(x.text)")
            check(x.finding.map(known.contains) != false, "Kennung \(x.finding ?? "")")
        }
        if SkinTrend.latest(d, day) == nil { check(l.allSatisfy { !$0.text.contains("Pickel") && !$0.text.contains("rot") && !$0.text.contains("Foto") }, "Ohne neues Foto nichts erfinden: \(l.map(\.text))") }
        if l.contains(where: { $0.id == "calm" }) { check(!l.contains { ["red", "picked", "pimples", "doctor", "pharmacy", "new"].contains($0.id) }, "Ruhig heißt ruhig: \(l.map(\.id))") }
        if let s = SkinTips.morning(d, day) {
            check(s.hasPrefix("Haut: ") && s.count < 60 && clean(s, 60) && s.hasSuffix(".") && !s.contains("Pickel"), "Satz am Morgen: \(s)")
            check(SkinTips.morning(d, day + 2) == nil, "Übermorgen gibt es dazu noch nichts zu sagen")
        }
        if let m = News.morning(d, on: day) {
            let washed = d.checks[day.iso]?.care?.contains(.morning) == true
            check(m.body.count <= 150 && !m.body.contains("  ") && !m.body.contains("Pickel"), "Mitteilung (\(m.body.count)): \(m.body)")
            check(m.body.contains("Haut: ") == (!washed && SkinTips.morning(d, day) != nil), "Der Satz steht dabei, solange die Pflege offen ist: \(m.body)")
        }
    }
    check(seen == Set(order), "Jede Regel kommt vor, es fehlt \(Set(order).subtracting(seen))")
    print("  Tipps: längster Text \(longest) Zeichen")
    check(SkinTips.morning(hot, t) == "Haut: heute früh nur Wasser und Lotion." && SkinTips.morning(fresh, t)?.hasSuffix("ohne das Neue.") == true && SkinTips.morning(picked, t) == "Haut: heute in Ruhe lassen.", "Am Morgen, was heute dran ist")
    check(SkinTips.morning(sweet, t) == "Haut: heute lieber Wasser statt Cola." && SkinTips.morning(salty, t) == "Haut: heute kurz kühlen, gestern war es salzig.", "Süßes und Salziges am Morgen")
    check(SkinTips.morning(rosy, t) == nil && SkinTips.morning(data(scan(2)), t) == nil && SkinTips.morning(weeks(28) { _ in scan(6) }, t) == nil, "So wie immer ist keine Nachricht")

    // MARK: Vertauschungstest
    /// Pickel bleiben mehrere Tage, Süßes kommt gehäuft. drift: Die Haut wird besser, während die Ferien enden
    func diary(_ n: Int, stay: Double, last: Double, drift: Bool = false, more: Double = 0) -> [(day: Day, value: Double, after: Bool)] {
        var x = 0.0, sweet = false
        return (0..<n).map { i in
            x = stay * x + (1 - stay * stay).squareRoot() * gauss(&g) * 1.6
            if Double.random(in: 0..<1, using: &g) >= last { sweet = Double.random(in: 0..<1, using: &g) < (drift ? 0.85 - 0.7 * Double(i) / Double(n) : 0.4) }
            let base = drift ? 9 - 7 * Double(i) / Double(n) : 5
            return (t + i, max(0, (base + x + gauss(&g) * 0.7 + (sweet ? more : 0)).rounded()), sweet)
        }
    }
    func alarms(_ make: () -> [(day: Day, value: Double, after: Bool)], _ runs: Int = 300) -> Double {
        var hits = 0, all = 0
        for _ in 0..<runs { if let r = Shuffle.test(make()) { all += 1; if r.chance <= 0.01, r.more >= 1 { hits += 1 } } }
        return Double(hits) / Double(max(1, all))
    }
    let calm = [30, 60].map { n in alarms { diary(n, stay: 0, last: 0) } }, real = [30, 60].map { n in alarms { diary(n, stay: 0.85, last: 0.6) } }, trend = [30, 60].map { n in alarms { diary(n, stay: 0.8, last: 0.5, drift: true) } }
    print("  Fehlalarme: Zufall \(calm), gehäuft \(real), Haut wird insgesamt besser \(trend)")
    check((calm + real + trend).allSatisfy { $0 < 0.05 }, "Unter 5 % Fehlalarme")
    let found = alarms({ diary(60, stay: 0.6, last: 0.3, more: 3) }, 100)
    check(found > 0.85, "Ein echter Unterschied fällt auf: \(found)")
    let once = diary(50, stay: 0.5, last: 0.3, more: 2)
    check(Shuffle.test(once) == Shuffle.test(once.shuffled(using: &g)), "Immer dasselbe Ergebnis, egal in welcher Reihenfolge")
    func few(_ yes: Int, _ no: Int) -> Shuffle.Result? { Shuffle.test((0..<(yes + no)).map { (t + $0, Double($0 < yes ? 9 : 1), $0 < yes) }) }
    check(few(5, 20) == nil && few(20, 5) == nil && few(6, 6) != nil && Shuffle.test([]) == nil, "Auf beiden Seiten mindestens sechs")

    // Ganz durch mit seinen Daten: Süßes gestern macht heute drei Pickel mehr
    func diary(_ days: Int, _ h: SkinHabit, _ more: Double, red: Double = 0) -> AppData {
        var d = AppData(startDay: t - 200)
        for i in 0..<days {
            let on = Double.random(in: 0..<1, using: &g) < 0.4
            d.checks[(t - i - 1).iso] = DayChecks(habits: on ? [h] : [])
            d.skin = (d.skin ?? []) + [shot(t - i, scan(max(0, Int((4 + gauss(&g) * 1.3 + (on ? more : 0)).rounded())), red: 3 + gauss(&g) * 0.5 + (on ? red : 0)))]
        }
        return d
    }
    let candy = SkinTips.pattern(diary(60, .sweet, 3), t) ?? "", chips = SkinTips.pattern(diary(60, .salty, 3), t) ?? "", soap = SkinTips.pattern(diary(60, .new, 0, red: 3), t) ?? ""
    print("  \(candy)\n  \(chips)\n  \(soap)")
    check(candy.hasPrefix("An Tagen nach viel Süßem hattest du etwa 3 Pickel mehr. Gerechnet aus 60 Tagen") && candy.hasSuffix("es kann trotzdem Zufall sein."), "Süßes: \(candy)")
    check(chips.hasPrefix("Am Tag nach spätem, salzigem Essen") && soap.hasPrefix("Am Tag nach etwas Neuem auf der Haut war sie röter als sonst."), "Salziges und Neues")
    check([candy, chips, soap].allSatisfy { clean($0, 140) }, "Texte")
    check(SkinTips.pattern(diary(11, .sweet, 4), t) == nil, "Elf Tage reichen nie")
    var wrong = 0
    for i in 0..<120 { if SkinTips.pattern(diary(50, SkinHabit.allCases[i % 3], 0), t) != nil { wrong += 1 } }
    check(wrong < 6, "Ohne Zusammenhang fällt fast nie etwas auf: \(wrong) von 120")
    // Tage vor dem ersten Antippen zählen nicht als „nichts war“
    var late2 = diary(60, .sweet, 3)
    late2.checks = late2.checks.filter { (Day(iso: $0.key) ?? t) > t - 9 }
    check(SkinTips.pattern(late2, t) == nil, "Erst seit acht Tagen gefragt")

    testContour(t)
    testOldSkin()
}

/// Daten aus 1.4 und 1.5 kennen weder Haut noch Gewohnheiten, und ältere Versionen müssen die Pflege weiter lesen können
private func testOldSkin() {
    do {
        var now = AppData(startDay: Day(2026, 12, 23))
        now.care = Care(from: Day(2026, 12, 24))
        now.checks["2026-12-24"] = DayChecks(creatine: true, care: [.morning])
        var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(now)) as! [String: Any]
        check(old["skin"] == nil && (old["care"] as? [String: Any])?.keys.sorted() == ["afterWorkout", "evening", "from", "items", "serumDue"], "Ohne Änderung steht nichts Neues in der Datei: \((old["care"] as? [String: Any])?.keys.sorted() ?? [])")
        old["posture"] = nil
        let back = try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: old))
        check(back == now && back.checks["2026-12-24"]?.habits == nil && SkinTips.today(back, Day(2026, 12, 25)).allSatisfy { !$0.text.contains("Pickel") }, "Daten aus 1.5 laden")
        now.checks["2026-12-24"]?.habits = [.sweet, .new]
        now.skin = [SkinEntry(day: Day(2026, 12, 25), file: "a", scan: SkinScan(red: 4, zones: ["nose": 6], flushed: 0.2, spots: [SkinSpot(kind: .pimple, x: 0.4, y: 0.6, r: 0.01, strength: 0.7)]))]
        now.care?.puff = false; now.care?.mild = Day(2027, 1, 20); now.care?.products = ["cream": "Andere"]
        check(try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(now)) == now, "Neue Felder bleiben erhalten")
        // Was in `items` landen kann, kennen auch 1.4 und 1.5
        check(CareItem.owned.map(\.rawValue).sorted() == ["cream", "serum", "sun", "wash"], "Nur die vier alten Namen werden gespeichert")
    } catch { check(false, "Laden: \(error)") }
}

/// „Definierteres Gesicht“: nur eigene Werte, keine Versprechen, auch ohne Daten vollständig
private func testContour(_ t: Day) {
    func row(_ d: AppData, _ k: Contour.Row.Kind, _ day: Day? = nil) -> Contour.Row { Contour.rows(d, day ?? t).first { $0.kind == k }! }
    let empty = Contour.rows(AppData(startDay: t), t)
    check(empty.map(\.kind) == Contour.Row.Kind.allCases && empty.filter { $0.kind != .training }.allSatisfy { $0.value.isEmpty }, "Am ersten Tag fünf Punkte ohne erfundene Zahlen")
    check(empty[0].text.contains("Noch drei Nächte") && empty[1].text.contains("Miss") && empty[3].text.contains("Richte") && empty[4].text.contains("Tipp bei deiner Haut an"), "Und überall steht, was als Nächstes kommt")

    var d = AppData(startDay: t - 60)
    for (i, h) in [7.0, 8.2, 6.5, 8.0, 7.5, 7.0, 7.6].enumerated() { d.health[(t - i).iso] = HealthDay(sleep: h) }
    let s = row(d, .sleep)
    check(s.value == "7:24" && s.text.hasSuffix("Bis 8 Stunden fehlen dir 36 Minuten.") && s.marks == [.less, .less, .less, .good, .less, .good, .less], "Schlaf: \(s)")
    check(row({ var x = d; x.health[(t - 1).iso] = HealthDay(sleep: 4); x.health[(t - 3).iso] = HealthDay(sleep: 9.4); return x }(), .sleep).text.contains("fehlt dir eine Stunde"), "Eine Stunde fehlt, Minuten fehlen")
    for i in 0..<7 { d.health[(t - i).iso] = HealthDay(sleep: 8.4) }
    check(row(d, .sleep).text.contains("über 8 Stunden") && row(d, .sleep).marks == Array(repeating: .good, count: 7), "Genug geschlafen")
    d.health = [t.iso: HealthDay(sleep: 7), (t - 1).iso: HealthDay(sleep: 8)]
    check(row(d, .sleep).value.isEmpty && row(d, .sleep).text.contains("Noch eine Nacht") && row(d, .sleep).marks.suffix(2) == [.good, .less], "Nach zwei Nächten nur die Striche")

    Posture.add(PostureDay(good: 3000, bent: 1000), on: t, to: &d); Posture.add(PostureDay(good: 1000, bent: 1200), on: t - 2, to: &d); Posture.add(PostureDay(good: 60), on: t - 3, to: &d)
    let p = row(d, .posture)
    check(p.value == "64\(Num.gap)%" && p.marks == [.none, .none, .none, .none, .less, .none, .good], "Haltung: \(p)")

    // Donnerstag, zwei von vier Trainings
    d.sessions = [Session(day: t - 2, focus: .push, place: .home, minutes: 40, logs: []), Session(day: t - 1, focus: .pull, place: .home, minutes: 40, logs: [])]
    check(row(d, .training).value == "2" && row(d, .training).unit == "von 4 Trainings diese Woche" && row(d, .training).marks == [.good, .good, .less, .less], "Training: \(row(d, .training))")
    var ill = d; Sick.start(&ill, from: t)
    check(row(ill, .training).value.isEmpty && row(ill, .training).text.contains("gesund"), "Krank zählt nichts")
    var eager = d; eager.sessions = (0...3).map { Session(day: t - $0, focus: .push, place: .home, minutes: 40, logs: []) } + [Session(day: t + 1, focus: .push, place: .home, minutes: 40, logs: [])]
    check(row(eager, .training).marks.allSatisfy { $0 == .good } && row(eager, .training).unit.contains("von 5"), "Mehr als geplant wird nicht komisch: \(row(eager, .training))")

    d.care = Care(from: t - 4)
    for i in [1, 2, 4] { d.checks[(t - i).iso] = DayChecks(care: [.morning]) }
    let m = row(d, .morning)
    check(m.value == "3" && m.marks == [.none, .none, .good, .less, .good, .good, .none], "Morgens: \(m)")
    d.care?.puff = false
    check(row(d, .morning).value.isEmpty && row(d, .morning).text.contains("Einschalten"), "Abgeschaltet")

    d.checks[(t - 1).iso]?.habits = [.salty]; d.checks[(t - 4).iso]?.habits = [.sweet]
    let e = row(d, .evening)
    check(e.value == "1" && e.unit == "von 4 Abenden spät und salzig" && e.marks == [.none, .none, .none, .good, .good, .good, .less], "Abends: \(e)")
    d.checks[t.iso] = DayChecks(habits: [.salty])
    check(row(d, .evening).value == "1", "Der heutige Abend war noch nicht")

    // Texte: kurz, ohne Versprechen und ohne alles, was hier nichts zu suchen hat
    var g = Rng(s: 5)
    var texts = [Contour.lead, Contour.rest, Contour.legend, Contour.myth]
    for _ in 0..<300 {
        var x = AppData(startDay: t - 30)
        for i in 0..<9 where Bool.random(using: &g) {
            x.health[(t - i).iso] = HealthDay(sleep: Double.random(in: 4...10, using: &g))
            x.checks[(t - i).iso] = DayChecks(care: Bool.random(using: &g) ? [.morning] : nil, habits: Bool.random(using: &g) ? [.salty] : nil)
            Posture.add(PostureDay(good: Double.random(in: 0...4000, using: &g), bent: Double.random(in: 0...4000, using: &g)), on: t - i, to: &x)
        }
        if Bool.random(using: &g) { x.care = Care(from: t - 5, puff: [nil, false].randomElement(using: &g)!) }
        let l = Contour.rows(x, t)
        check(l.count == 5 && l.allSatisfy { $0.value.isEmpty == $0.unit.isEmpty && $0.value.isEmpty == $0.spoken.isEmpty && $0.marks.count <= 7 }, "Ziffern, Einheit und Vorlesen gehören zusammen")
        texts += l.flatMap { [$0.title, $0.text, $0.unit] }
    }
    for x in Set(texts) {
        check(x.count <= 130 && !x.contains("  ") && !["–", "!", "?", " - ", "Fett", "Kalorien", "Gewicht", "abnehmen", "Jawline", "Punkte", "attraktiv"].contains(where: x.contains), "Text: \(x)")
    }
}
