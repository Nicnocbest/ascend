import Foundation

/// Mitteilungen: was drinsteht, wann sie kommen und dass es morgens bei einer bleibt
func testNews() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
    func at(_ d: Day, _ h: Int, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: d.ymd.y, month: d.ymd.m, day: d.ymd.d, hour: h, minute: m))! }
    // Dienstag mit Schule und Training: Brust und Rücken wechseln, Montag war Fußball
    let tue = Day(2027, 1, 12)
    func data(_ change: (inout AppData) -> Void = { _ in }) -> AppData {
        var d = AppData(startDay: tue - 60)
        d.care = Care(from: tue - 50)
        d.settings.morningReminder = true
        for i in 1...40 { d.health[(tue - i).iso] = HealthDay(sleep: 7.7, restingHR: 57 + Double(i % 3) - 1, respiration: 15) }
        change(&d)
        return d
    }
    func slept(_ h: Double, _ hr: Double = 57) -> HealthDay { HealthDay(sleep: h, restingHR: hr, respiration: 15) }
    let gap = Num.gap

    // MARK: Texte
    var m = News.morning(data(), on: tue)
    check(m?.title == "Guten Morgen" && m?.body == "Erst das Foto, dann Gesicht, Kreatin und Parfüm." && m?.buttons == [.perfume, .creatine, .photo], "Ohne Nacht: \(String(describing: m))")
    check(News.morning(data(), on: tue + 5)?.body == "Erst die Fotos, dann Gesicht, Kreatin und Parfüm.", "Sonntags alle Seiten")
    check(News.morning(data { $0.care = nil; $0.settings.perfume = false }, on: tue)?.body == "Erst das Foto, dann Kreatin.", "Ohne Pflege und Parfüm")
    check(News.morning(data { $0.care?.from = tue + 1 }, on: tue)?.body.contains("Gesicht") == false, "Pflege zählt erst ab ihrem ersten Tag")
    let night = data { $0.health[tue.iso] = slept(7.7) }
    m = News.morning(night, on: tue)
    let score = Readiness.of(night, on: tue).score ?? 0
    check(m?.title == "7:42\(gap)h geschlafen" && m?.body == "Tagesform \(score), heute normal trainieren. Foto, Gesicht, Kreatin und Parfüm.", "Mit Nacht: \(String(describing: m))")
    var part = night
    News.tick(&part, .creatine, on: tue)
    m = News.morning(part, on: tue)
    check(m?.body.hasSuffix("trainieren. Noch Foto, Gesicht und Parfüm.") == true && m?.buttons == [.perfume, .photo], "Nur was noch offen ist: \(String(describing: m))")
    part.health[tue.iso] = nil
    check(News.morning(part, on: tue)?.title == "Noch offen" && News.morning(part, on: tue)?.body == "Foto, Gesicht und Parfüm.", "Ohne Nacht, schon angefangen")
    check(News.morning(night, on: tue)?.title != News.morning({ var d = night; d.settings.nightNews = false; return d }(), on: tue)?.title, "Schalter für die Nacht aus")
    News.tick(&part, .creatine, on: tue)
    check(part.checks[tue.iso]?.creatine == true, "Zweimal getippt bleibt abgehakt")
    part.faces = [FaceEntry(day: tue, angle: .front, guided: true, file: "a")]
    part.checks[tue.iso]?.care = [.morning]
    check(News.morning(part, on: tue)?.body == "Parfüm." , "Nur noch Parfüm: \(String(describing: News.morning(part, on: tue)))")
    News.tick(&part, .perfume, on: tue)
    check(News.morning(part, on: tue) == nil, "Alles erledigt, keine Mitteilung")
    check(part.checks[tue.iso]?.star != true, "Ohne Training noch kein Stern")
    part.sessions = [Session(day: tue, focus: .push, place: .home, minutes: 40, logs: [])]
    part.checks[tue.iso]?.creatine = false
    News.tick(&part, .creatine, on: tue)
    check(part.checks[tue.iso]?.star == true, "Der letzte Haken aus der Mitteilung bringt den Stern")

    /// Was die Nacht für den Tag heißt
    func says(_ h: Double, _ hr: Double = 57, _ day: Day = Day(2027, 1, 12), _ change: (inout AppData) -> Void = { _ in }) -> String {
        var d = data(change)
        for i in 1...40 where d.health[(day - i).iso] == nil { d.health[(day - i).iso] = slept(7.7) }
        d.health[day.iso] = slept(h, hr)
        return News.night(d, on: day)?.body ?? ""
    }
    check(says(4) == "Kurze Nacht, heute wird es lockerer.", "Kurze Nacht: \(says(4))")
    check(says(9.2, 55).hasSuffix("heute ist viel drin."), "Gute Nacht: \(says(9.2, 55))")
    check(says(7.7, 57, tue + 2).hasSuffix("heute ist Pause.") && says(7.7, 57, tue + 6).hasSuffix("heute ist Fußball."), "Ruhetag und Fußball")
    check(says(7.7, 70).hasSuffix("heute lieber Pause."), "Auffälliger Puls: \(says(7.7, 70))")
    check(says(7.7, 57, tue) { $0.sessions = [Session(day: tue, focus: .push, place: .home, minutes: 40, logs: [])] }.hasSuffix("dein Training ist schon geschafft."), "Schon trainiert")
    for h in stride(from: 3.0, through: 11, by: 0.5) { for hr in [50.0, 57, 61, 72] { let t = says(h, hr); check(t.hasSuffix(".") && !t.contains("  ") && t.count < 60, "Satz: \(t)") } }

    check(News.words(data(), tue) == "Foto, Gesicht, Kreatin und Parfüm" && News.words(data(), tue + 4) == News.words(data(), tue) && News.words(data { $0.care?.from = tue + 1 }, tue).contains("Gesicht"), "In den Einstellungen steht, was dabei ist")

    // MARK: Wann
    func plan(_ d: AppData, _ now: Date) -> [String: Note] { Dictionary(uniqueKeysWithValues: News.plan(d, now: now, cal).map { ($0.id, $0) }) }
    var p = plan(data(), at(tue - 1, 20))
    check(p["morning-3"]?.when == .weekly(3, hour: 7, minute: 0) && p["perfume-3"]?.when == .weekly(3, hour: 7, minute: 25), "Dienstag um 7, Parfüm um 7:25: \(String(describing: p["morning-3"]))")
    check(p["morning-7"]?.when == .weekly(7, hour: 9, minute: 30) && p["morning-1"]?.when == .weekly(1, hour: 9, minute: 30) && p["perfume-7"]?.when == .weekly(7, hour: 9, minute: 55), "Am Wochenende um halb zehn")
    check(p.count == 14 && Set(p.keys).isSubset(of: News.ids), "Sieben Morgen, siebenmal Parfüm: \(p.keys.sorted())")
    check(p["morning-1"]?.body.hasPrefix("Erst die Fotos") == true && p["morning-3"]?.buttons == [.perfume, .creatine, .photo] && p["perfume-3"]?.buttons == [.perfume], "Sonntag und Knöpfe")
    // Morgens schon etwas erledigt: heute mit eigenem Text und nur einmal
    var some = data(); News.tick(&some, .perfume, on: tue)
    p = plan(some, at(tue, 6, 30))
    check(p["morning-3"]?.when == .at(at(tue, 7)) && p["morning-3"]?.body == "Foto, Gesicht und Kreatin." && p["perfume-3"] == nil && p["perfume-4"] != nil, "Parfüm ist schon drauf: \(String(describing: p["morning-3"]))")
    p = plan(some, at(tue, 7, 5))
    check(p["morning-3"]?.when == .weekly(3, hour: 7, minute: 0) && p["morning-3"]?.title == "Guten Morgen" && p["perfume-3"] == nil, "Danach gilt wieder der normale Text")
    p = plan(some, at(tue, 7, 26))
    check(p["perfume-3"]?.when == .weekly(3, hour: 7, minute: 25), "Parfüm nächste Woche wieder")
    // Die Nacht kommt vor der Erinnerung: gleiche Uhrzeit, besserer Text
    p = plan(night, at(tue, 6, 40))
    check(p["morning-3"]?.when == .at(at(tue, 7)) && p["morning-3"]?.title == "7:42\(gap)h geschlafen" && p["morning-4"]?.title == "Guten Morgen" && p["perfume-3"]?.when == .weekly(3, hour: 7, minute: 25), "Nacht in der Erinnerung von heute")
    // Ferien und Feiertage
    let xmas = Day(2026, 12, 25)
    let blank = data { $0.health = [:] }
    p = plan(blank, at(xmas - 1, 20))
    check(p["morning-6"]?.when == .at(at(xmas, 9, 30)) && p["perfume-6"]?.when == .at(at(xmas, 9, 55)) && p["morning-5"]?.when == .at(at(xmas + 6, 9, 30)) && p["morning-7"]?.when == .weekly(7, hour: 9, minute: 30), "Weihnachten darfst du ausschlafen: \(String(describing: p["morning-6"]))")
    p = plan(blank, at(Day(2027, 1, 6), 20))
    check(p["morning-5"]?.when == .weekly(5, hour: 7, minute: 0) && News.free(Day(2027, 1, 6)) && !News.free(Day(2027, 1, 7)), "Nach den Ferien wieder um 7")
    check(News.free(Day(2027, 5, 6)) && !News.free(Day(2027, 5, 7)) && News.free(Day(2027, 8, 2)) && !News.free(Day(2027, 9, 1)), "Feiertag und Sommerferien")
    // Eigene Zeiten, auch ganz spät
    p = plan(data { $0.settings.reminderHour = 6; $0.settings.reminderMinute = 40; $0.settings.weekendHour = 10; $0.settings.weekendMinute = 15 }, at(tue, 20))
    check(p["perfume-2"]?.when == .weekly(2, hour: 7, minute: 5) && p["morning-7"]?.when == .weekly(7, hour: 10, minute: 15), "Eigene Zeiten")
    p = plan(data { $0.settings.reminderHour = 23; $0.settings.reminderMinute = 50 }, at(tue, 8))
    check(p["perfume-3"]?.when == .weekly(3, hour: 23, minute: 59), "Parfüm rutscht nie in den nächsten Tag")
    // Schalter und der Rest der Woche
    check(plan(data { $0.settings.morningReminder = false }, at(tue, 6)).isEmpty, "Morgens aus: auch kein Parfüm")
    check(plan(data { $0.settings.perfume = false }, at(tue, 6)).count == 7, "Nur Parfüm aus")
    p = plan(data { $0.care?.evening = true; $0.settings.sundayReminder = true; $0.checks[tue.iso] = DayChecks(care: [.evening]) }, at(tue, 20))
    check(p["care-evening-3"] == nil && p["care-evening-4"]?.when == .weekly(4, hour: 21, minute: 0) && p["sunday"]?.when == .weekly(1, hour: 11, minute: 0), "Abends und sonntags wie bisher")
    check(plan(data { $0.care?.evening = true; $0.checks[tue.iso] = DayChecks(care: [.evening]) }, at(tue, 21, 5))["care-evening-3"] != nil, "Abends danach wieder für nächste Woche")

    // MARK: Neue Werte
    func upd(_ d: AppData, _ now: Date, open: Bool = false, _ cards: [News.Card] = []) -> News.Update { News.update(d, now: now, open: open, cards: cards, cal) }
    func card(_ id: String, _ d: AppData, _ day: Day = Day(2027, 1, 12)) -> News.Card { let m = News.morning(d, on: day)!; return News.Card(id: id, day: day, title: m.title, body: m.body) }
    // Vor der Erinnerung: nichts zustellen, sie bekommt den Text
    var u = upd(night, at(tue, 6, 40))
    check(u == News.Update(told: true), "Vor sieben weckt nichts: \(u)")
    // Danach, die Erinnerung liegt noch da: leise ersetzen
    u = upd(night, at(tue, 7, 20), [card("morning-3", data())])
    check(u.told && u.drop == ["morning-3"] && u.post.count == 1 && u.post[0].id == "morning" && u.post[0].quiet && u.post[0].title == "7:42\(gap)h geschlafen" && u.post[0].when == .now, "Leise ersetzt: \(u)")
    // Danach, die Erinnerung ist schon weg: leise, nur die Nacht
    u = upd(night, at(tue, 7, 20))
    check(u.post.map(\.id) == ["night"] && u.post[0].quiet && u.post[0].buttons.isEmpty && u.told, "Nur die Nacht, leise: \(u)")
    // Ohne Erinnerung: mit Ton, aber nicht vor deiner Morgenzeit
    var solo = night; solo.settings.morningReminder = false
    check(upd(solo, at(tue, 7, 20)).post.first?.quiet == false && upd(solo, at(tue, 6, 20)).post.first?.quiet == true && upd(solo, at(tue, 5, 20)).post.count == 1, "Allein: Ton erst ab sieben")
    check(upd(solo, at(tue, 4, 50)) == News.Update() && upd(solo, at(tue, 13, 5)) == News.Update(), "Nur zwischen 5 und 13 Uhr")
    // Zweite Lieferung am selben Tag
    var told = night; told.told = tue
    check(upd(told, at(tue, 8)) == News.Update(), "Nur einmal am Tag")
    let shown = News.Card(id: "night", day: tue, title: "6:10\(gap)h geschlafen", body: News.night(told, on: tue)!.body)
    u = upd(told, at(tue, 8), [shown])
    check(u.post.map(\.id) == ["night"] && u.post[0].quiet && u.drop.isEmpty, "Berichtigte Nacht: leise ersetzt: \(u)")
    check(upd(told, at(tue, 8), [News.Card(id: "night", day: tue, title: "7:42\(gap)h geschlafen", body: News.night(told, on: tue)!.body)]) == News.Update(), "Gleicher Text: nichts tun")
    var fine = told; fine.health[tue.iso] = slept(7.75, 58)
    check(News.night(fine, on: tue)!.body != News.night(told, on: tue)!.body && upd(fine, at(tue, 9), [card("morning", told)]) == News.Update(), "Ein Punkt mehr oder weniger ist keine Meldung wert")
    // Noch keine Nacht, Schalter aus, App offen
    check(upd(data(), at(tue, 8)) == News.Update(), "Ohne Nacht nichts")
    check(upd({ var d = solo; d.settings.nightNews = false; return d }(), at(tue, 8)) == News.Update(), "Schalter aus")
    u = upd(night, at(tue, 7, 30), open: true, [card("morning-3", data()), News.Card(id: "perfume-3", day: tue), News.Card(id: "sick", day: tue - 1), News.Card(id: "care-workout", day: tue)])
    check(u.post.isEmpty && u.told && Set(u.drop) == ["morning-3", "sick"], "Offen siehst du alles selbst, Parfüm bleibt bis zum Haken: \(u)")
    // Alles abgehakt, dann erst kommt die Nacht
    var full = night
    full.faces = [FaceEntry(day: tue, angle: .front, guided: true, file: "a")]
    full.checks[tue.iso] = DayChecks(creatine: true, care: [.morning], perfume: true)
    check(upd(full, at(tue, 6, 50)).post.map(\.id) == ["night"] && plan(full, at(tue, 6, 50))["morning-3"] == nil, "Ohne Erinnerung heute kommt die Nacht allein")
    // Von gestern liegt noch etwas da
    u = upd(data(), at(tue, 6, 50), [News.Card(id: "morning-2", day: tue - 1), News.Card(id: "perfume-2", day: tue - 1), News.Card(id: "sick", day: tue - 1), News.Card(id: "expiry", day: tue - 1)])
    check(Set(u.drop) == ["morning-2", "perfume-2"] && u.post.isEmpty, "Altes verschwindet: \(u)")

    // Haken aus der Mitteilung: Der Rest bleibt leise liegen, zum Schluss ist sie weg
    var ticked = night; let first = card("morning-3", ticked)
    ticked.told = tue
    News.tick(&ticked, .perfume, on: tue)
    u = upd(ticked, at(tue, 7, 5), [first, News.Card(id: "perfume-3", day: tue)])
    check(u.post.count == 1 && u.post[0].body.hasSuffix("Noch Foto, Gesicht und Kreatin.") && u.post[0].quiet && u.post[0].buttons == [.creatine, .photo] && Set(u.drop) == ["morning-3", "perfume-3"], "Parfüm abgehakt: \(u)")
    ticked.faces = full.faces; ticked.checks = full.checks
    u = upd(ticked, at(tue, 7, 10), [News.Card(id: "morning", day: tue, title: "a", body: "b")])
    check(u.post.isEmpty && u.drop == ["morning"], "Alles fertig: weg damit: \(u)")

    // MARK: Krank
    var ill = data { $0.health[tue.iso] = slept(7.7, 70) }
    check(HealthBaseline.level(ill, on: tue) == .alert, "Auffällige Nacht")
    u = upd(ill, at(tue, 7, 20), [card("morning-3", data())])
    check(u.warned && u.told && u.post.map(\.id) == ["morning", "sick"] && !u.post[1].quiet && u.post[1].title == HealthBaseline.reading(ill, today: tue).title && !u.post[1].body.isEmpty, "Gewarnt, und die Erinnerung sagt Pause: \(u)")
    check(upd(ill, at(tue, 7, 20)).post.map(\.id) == ["sick"], "Die Warnung reicht, keine zweite für die Nacht")
    check(upd(ill, at(tue, 6, 20)).post.first?.quiet == true && upd(ill, at(tue, 23)).post.first?.quiet == true && upd(ill, at(tue, 15)).post.first?.quiet == false, "Nachts und vor sieben ohne Ton")
    u = upd(ill, at(tue, 15), open: true)
    check(u.post.isEmpty && u.warned, "Offen: gesehen, keine Mitteilung")
    ill.settings.sickNews = false
    check(!upd(ill, at(tue, 15)).warned, "Schalter aus: weder gewarnt noch vermerkt")
    ill.settings.sickNews = nil; ill.warned = tue
    check(!upd(ill, at(tue, 16)).warned, "Einmal am Tag")
    // Dieselbe Krankheit: auch nach einem ruhigen Tag keine zweite Warnung
    func after(_ days: [Double]) -> Bool {
        var d = ill
        for (i, hr) in days.enumerated() { d.health[(tue + 1 + i).iso] = slept(7.7, hr) }
        let day = tue + days.count
        return upd(d, at(day, 15)).warned
    }
    check(!after([70]) && !after([70, 71, 70]) && !after([57, 70]) && !after([70, 57, 70]), "Eine Krankheit, eine Warnung")
    check(after([57, 57, 57, 70]), "Danach gesund und wieder auffällig: neue Warnung")
    check(!after([57]) && !after([57, 57]), "Ruhig heißt keine Warnung")
    check(!upd(data(), at(tue, 15)).warned, "Ohne Werte von heute keine Warnung")

    // Stand auf der Fitbit-Seite
    check(News.when(at(tue, 7, 12), now: at(tue, 20), cal) == "Heute, 7:12" && News.when(at(tue - 1, 23, 5), now: at(tue, 0, 5), cal) == "Gestern, 23:05" && News.when(at(tue - 3, 8), now: at(tue, 8), cal) == "9. Januar, 8:00", "Wann zuletzt etwas kam")

    // Zufällig: jede Kennung einmal, nie zu viele, nie in der Vergangenheit, höchstens ein Ton
    var g = Rng(s: 7)
    for _ in 0..<400 {
        let day = Day(2026, 12, 20) + Int.random(in: 0...260, using: &g), now = at(day, Int.random(in: 0...23, using: &g), Int.random(in: 0...59, using: &g))
        var d = data { $0.care = Bool.random(using: &g) ? $0.care : nil }
        d.settings.morningReminder = Int.random(in: 0...3, using: &g) > 0
        d.settings.perfume = [nil, true, false].randomElement(using: &g)!
        if Bool.random(using: &g) { d.health[day.iso] = slept(Double.random(in: 3...11, using: &g), Double.random(in: 50...75, using: &g)) }
        for t in [News.Todo.creatine, .perfume] where Bool.random(using: &g) { News.tick(&d, t, on: day) }
        if Bool.random(using: &g) { d.told = day }
        let l = News.plan(d, now: now, cal), ids = l.map(\.id)
        check(Set(ids).count == ids.count && ids.count <= 22 && Set(ids).isSubset(of: News.ids), "Kennungen")
        for n in l { if case let .at(t) = n.when, t <= now || t > now.addingTimeInterval(8 * 86_400) { check(false, "Termin \(n.id) \(t) bei \(now)") }; if n.title.isEmpty || n.body.isEmpty { check(false, "Leerer Text \(n)") } }
        let cards = Bool.random(using: &g) ? [News.Card(id: "morning-\((day.weekday + 1) % 7 + 1)", day: day, title: "Guten Morgen", body: "alt")] : []
        let u = News.update(d, now: now, open: false, cards: cards, cal)
        check(u.post.filter { !$0.quiet }.count <= 1 && Set(u.post.map(\.id)).isDisjoint(with: u.drop), "Höchstens ein Ton: \(u)")
        // Gleich danach nochmal: nichts mehr zu tun
        if u.told { d.told = day }
        if u.warned { d.warned = day }
        let left = cards.filter { !u.drop.contains($0.id) } + u.post.map { News.Card(id: $0.id, day: day, title: $0.title, body: $0.body) }
        let again = News.update(d, now: now, open: false, cards: left, cal)
        check(again == News.Update(), "Zweimal hintereinander ändert nichts: \(again)")
    }
}
