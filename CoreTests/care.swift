import Foundation

/// Pflege: Schritte, Augenserum, Sonne, was wann dran ist
func testCare() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
    func at(_ m: Int, _ d: Int, _ h: Int, _ min: Int = 0, _ y: Int = 2026) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))! }
    func data(_ change: (inout Care) -> Void = { _ in }) -> AppData {
        var d = AppData(startDay: Day(2026, 12, 23))
        var c = Care(from: Day(2026, 12, 25))
        change(&c)
        d.care = c
        return d
    }
    func items(_ m: CareMoment, _ d: AppData, _ now: Date) -> [CareItem] { CarePlan.steps(m, d, now: now, calendar: cal).map(\.item) }
    func due(_ d: AppData, _ now: Date) -> CareMoment? { CarePlan.due(d, now: now, calendar: cal) }
    func tick(_ d: inout AppData, _ m: CareMoment, _ day: Day) { d.checks[day.iso, default: DayChecks()].care = (d.checks[day.iso]?.care ?? []) + [m] }

    // Schritte im Winter, solange das Serum noch unterwegs ist
    let xmas = data()
    check(items(.morning, xmas, at(12, 25, 8)) == [.wash, .cream], "Morgens ohne Serum")
    check(items(.workout, xmas, at(12, 25, 17)) == [.wash, .cream] && items(.evening, xmas, at(12, 25, 21)) == [.wash, .cream], "Nach dem Training und abends")
    check(items(.morning, AppData(startDay: Day(2026, 12, 23)), at(12, 25, 8)) == [.wash, .cream], "Ohne Einrichten gibt es trotzdem eine Anleitung")
    check(items(.workout, data { $0.items = [] }, at(12, 25, 17)) == [.wash], "Wasser geht immer")
    check(items(.morning, data { $0.items = [.wash] }, at(12, 25, 8)) == [.wash], "Keine Creme, kein Schritt")

    // Was das Serum gebracht hat
    let start = Day(2026, 12, 29)
    func shots(_ before: Double, _ after: Double, _ days: Int) -> [FaceEntry] {
        (-6..<days).map { i in FaceEntry(day: start + i, angle: .front, guided: true, file: "f", metrics: FaceMetrics(eyes: i <= 0 ? before : after, skin: 2)) }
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
        check((s.seconds != nil) == (s.item == .wash), "Nur das Waschen hat einen Zähler")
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
    check(CarePlan.serum(drops, on: Day(2026, 12, 28)) == .soon(Day(2026, 12, 29)) && items(.morning, drops, at(12, 28, 8)) == [.wash, .cream], "Einen Tag vorher noch nicht")
    check(CarePlan.serum(drops, on: Day(2026, 12, 29)) == .active(first: true) && items(.morning, drops, at(12, 29, 8)) == [.wash, .serum, .cream], "Erstes Mal")
    let first = CarePlan.steps(.morning, drops, now: at(12, 29, 8), calendar: cal)[1]
    check(first.lines[0].contains("nur ganz wenig") && first.lines[2].contains("Brennt es"), "Beim ersten Mal vorsichtig")
    check(CarePlan.serum(drops, on: Day(2026, 12, 31)) == .active(first: true), "Zwei Tage vergessen: immer noch das erste Mal")
    tick(&drops, .morning, Day(2026, 12, 29))
    check(CarePlan.serum(drops, on: Day(2026, 12, 29)) == .active(first: true) && CarePlan.serum(drops, on: Day(2026, 12, 30)) == .active(first: false), "Danach normal")
    check(items(.evening, drops, at(12, 30, 21)) == [.wash, .cream] && items(.workout, drops, at(12, 30, 17)) == [.wash, .cream], "Serum nur morgens")

    // Sonnencreme nur, wenn der UV-Index 3 erreichen kann
    check((1...12).filter { CarePlan.sunny(Day(2027, $0, 15)) } == [3, 4, 5, 6, 7, 8, 9], "Von März bis September")
    let sun = data { $0.items = [.wash, .cream, .sun]; $0.serumFrom = Day(2026, 12, 29) }
    check(items(.morning, sun, at(2, 28, 8, 0, 2027)) == [.wash, .serum, .cream], "Im Winter keine Sonnencreme")
    check(items(.morning, sun, at(3, 1, 8, 0, 2027)) == [.wash, .serum, .cream, .sun] && items(.evening, sun, at(7, 1, 21, 0, 2027)) == [.wash, .cream], "Ab März morgens, nie abends")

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
    check(due(dawn, at(12, 30, 9, 10)) == .workout && items(.workout, dawn, at(12, 30, 9, 10)) == [.wash, .serum, .cream], "Nach dem Morgentraining gleich mit Serum")
    check(CarePlan.covers(.workout, now: at(12, 30, 9), calendar: cal) == [.workout, .morning] && CarePlan.covers(.workout, now: at(12, 30, 17), calendar: cal) == [.workout], "Zählt morgens doppelt, nachmittags nicht")
    check(CarePlan.covers(.workout, now: at(12, 30, 20), calendar: cal) == [.workout, .evening] && CarePlan.covers(.morning, now: at(12, 30, 9), calendar: cal) == [.morning], "Abends auch")
    var both = dawn
    tick(&both, .morning, Day(2026, 12, 30))
    check(items(.workout, both, at(12, 30, 11)) == [.wash, .cream], "Serum nicht zweimal am Tag")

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
    check(card(sun, at(3, 9, 8, 0, 2027))?.text == "Waschen, Augenserum, eincremen, Sonnencreme", "Karte mit allem")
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
    let wake = CarePlan.wake(xmas.care)
    let spots = ["Foto", "Pflege", "Tagesform"].compactMap { wake.range(of: $0)?.lowerBound }
    check(spots.count == 3 && spots == spots.sorted() && !CarePlan.wake(nil).contains("Pflege"), "Morgens erst das Foto: \(wake)")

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
    check((try? JSONDecoder().decode(Care.self, from: Data(old.utf8))) == Care(from: Day(2026, 12, 24)), "Alte Pflege lesbar")
    let full = data { $0.sweat = at(12, 25, 17); $0.washed = at(12, 25, 18); $0.serumFrom = Day(2026, 12, 29) }
    check((try? JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(full))) == full, "Pflege speichern und laden")

    // Quellen
    let f = Science.skin
    check((5...6).contains(f.count) && Set(f.map(\.id)).count == f.count, "Fünf bis sechs Quellen")
    for x in f {
        check(x.url.hasPrefix("https://") && URL(string: x.url) != nil && x.source.contains(where: \.isNumber), "Quelle \(x.id)")
        check(![x.topic, x.claim, x.meaning].contains { $0.isEmpty || $0.contains("!") || $0.contains("–") || $0.contains(" - ") }, "Text \(x.id)")
    }
}
