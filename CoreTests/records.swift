import Foundation

@MainActor
func testRecords() {
    let day = Day(2026, 12, 23)
    let bench = Library.get("bench"), push = Library.get("pushUp"), plank = Library.get("plank"), curl = Library.get("curl")
    func log(_ id: String, _ load: Double, _ reps: [Int], level: Int = 0, light: Bool? = nil, pain: Bool? = nil) -> ExerciseLog {
        ExerciseLog(id: id, target: 8, sets: reps.map { SetLog(reps: $0, load: load, level: level) }, pain: pain, light: light)
    }
    func ses(_ back: Int, _ logs: [ExerciseLog]) -> Session { Session(day: day - back, focus: .push, place: .home, minutes: 40, logs: logs) }

    // Null und ein Training
    check(RecordBook([]).best.isEmpty && RecordBook([]).all.isEmpty && RecordBook.months([]).isEmpty, "Ohne Trainings nichts")
    check(RecordBook.line([], "bench").isEmpty && RecordBook.recent([], "bench").isEmpty, "Keine Linie ohne Training")
    let one = RecordBook([ses(0, [log("bench", 15, [9, 11, 10])])])
    check(one.all.isEmpty && one.best["bench"]?.reps == 11 && one.best["bench"]?.load == 15, "Das erste Mal ist kein Rekord")

    // Mehr Gewicht vor mehr Wiederholungen
    let a = ses(9, [log("bench", 15, [9, 9])]), b = ses(6, [log("bench", 15, [11])]), c = ses(3, [log("bench", 16.25, [8])]), d = ses(0, [log("bench", 15, [20])])
    let book = RecordBook([d, c, a, b])
    check(book.all.map(\.new.reps) == [11, 8] && book.all.map(\.old.reps) == [9, 11], "Rekorde in Reihenfolge der Tage: \(book.all)")
    check(book.best["bench"]?.load == 16.25 && book.bySession[c.id]?.count == 1 && book.bySession[d.id] == nil, "Mehr Gewicht zählt vor mehr Wiederholungen")
    check(!book.all[0].heavier && book.all[1].heavier, "Schwerer ist mehr als eine Wiederholung")
    check(RecordBook([a, a]).all.isEmpty, "Gleich viel ist kein Rekord")
    check(RecordBook.new(in: ses(0, [log("bench", 20, [3])]), after: [a]).isEmpty, "Drei schwere Versuche sind kein Rekord")
    check(RecordBook.new(in: ses(0, [log("bench", 17.5, [8])]), after: [a, ses(3, [log("bench", 20, [3])])]).count == 1, "Ein Versuch steht keinem richtigen Satz im Weg")

    // Lockere Tage und Schmerz zählen nicht
    let soft = [a, ses(6, [log("bench", 25, [12], light: true)]), ses(3, [log("bench", 25, [12], pain: true)])]
    check(RecordBook(soft).best["bench"]?.load == 15 && RecordBook(soft).all.isEmpty, "Locker und Schmerz zählen nicht")
    check(RecordBook.line(soft, "bench").count == 1 && RecordBook.recent(soft, "bench").count == 3, "In der Liste stehen sie trotzdem")
    check(RecordBook.new(in: ses(0, [log("bench", 16.25, [8])]), after: soft).count == 1, "Danach zählt der echte Stand")

    // Stufen und Halten
    let lv = [ses(3, [log("pushUp", 0, [25]), log("plank", 0, [90])]), ses(0, [log("pushUp", 0, [12], level: 1), log("plank", 0, [45], level: 1)])]
    check(RecordBook(lv).all.count == 2 && RecordBook(lv).best["pushUp"]?.level == 1, "Schwerere Stufe vor leichter")
    check(RecordBook.new(in: ses(0, [log("plank", 0, [50, 55])]), after: [ses(3, [log("plank", 0, [45])])]).first?.new.reps == 55, "Halten nach Sekunden")
    let steps = RecordBook.line(lv, "plank")
    check(steps.count == 2 && steps.allSatisfy { $0.value > 0 }, "Linie auch fürs Halten")

    // Texte
    let r = RecordBook.new(in: ses(0, [log("bench", 15, [11])]), after: [a])[0]
    check(r.new.big(bench) == "15\u{00A0}kg\u{00A0}×\u{00A0}11" && r.old.before(bench, r.new) == "bisher 15\u{00A0}kg\u{00A0}×\u{00A0}9", "Alt neben neu")
    let m = Mark(load: 0, reps: 5, level: 1, day: day), n = Mark(load: 0, reps: 12, level: 0, day: day)
    check(m.text(push) == "5 Wiederholungen (3 Sekunden runter)" && n.before(push, m) == "neue Stufe" && n.before(push, n) == "bisher 12", "Stufe steht dabei: \(m.text(push))")
    check(Mark(load: 0, reps: 45, level: 0, day: day).big(plank) == "45\u{00A0}s", "Sekunden")
    check(RecordBook.sets(log("bench", 12.5, [11, 11, 10])) == "12,5\u{00A0}kg, 11, 11, 10", "Zeile")
    var mixed = log("bench", 12.5, [11]); mixed.sets.append(SetLog(reps: 10, load: 10, level: 0))
    check(RecordBook.sets(mixed) == "12,5\u{00A0}kg, 11; 10\u{00A0}kg, 10", "Zwei Gewichte")

    // Löschen, mit 200 Trainings
    var data = AppData(startDay: day - 500)
    for i in 0..<200 {
        let f: Focus = i % 2 == 0 ? .push : .pull
        data.sessions.append(Session(day: day - 400 + i * 2, focus: f, place: .home, minutes: 40,
                                     logs: Library.base(f, .home).map { log($0, Library.get($0).load + Double(i / 20) * 1.25, [8 + i % 5, 8, 8]) }))
    }
    let start = Date()
    let big = RecordBook(data.sessions)
    check(Date().timeIntervalSince(start) < 0.5, "200 Trainings gehen schnell")
    check(!big.all.isEmpty && RecordBook.recent(data.sessions, "bench").count == 5 && RecordBook.line(data.sessions, "bench").count == 100, "200 Trainings")
    check(RecordBook.months(data.sessions).reduce(0) { $0 + $1.sessions.count } == 200 && RecordBook.months(data.sessions)[0].sessions[0].day == day - 2, "Nach Monaten, neueste oben")
    let states = data.states
    while let s = data.sessions.randomElement() {
        data.remove(session: s.id)
        if data.sessions.count % 40 == 0 {
            _ = Planner.nextFocus(data, before: day + 1); _ = Ascent.shape(data, today: day); _ = Block.phase(data, on: day)
            _ = Block.outlook(data, today: day); _ = Strength.overall(data); _ = Planner.week(data, containing: day); _ = RecordBook(data.sessions)
        }
    }
    check(data.sessions.isEmpty && data.states == states, "Alles löschbar, die Ziele bleiben")
    check(Planner.nextFocus(data, before: day) == .push, "Danach wieder von vorn")

    // Der Stern geht mit dem Training
    var sky = AppData(startDay: day - 30)
    sky.week = Array(repeating: .training, count: 7)
    sky.faces.append(FaceEntry(day: day, angle: .front, guided: true, file: "a"))
    sky.checks[day.iso] = DayChecks(creatine: true)
    Workout.add(ses(0, [log("bench", 15, [8])]), [:], to: &sky)
    check(sky.checks[day.iso]?.star == true, "Stern da")
    sky.remove(session: sky.sessions[0].id)
    check(sky.checks[day.iso]?.star == nil && sky.checks[day.iso]?.creatine == true, "Stern weg, Haken bleiben")
    sky.remove(session: UUID())

    // Scheiben
    check(Rack.side(bench, 20) == 20 && Rack.side(curl, 12.5) == 6.25 && Rack.side(push, 0) == nil, "Je Seite")
    check(Rack.problem(bench, 18.75) == nil && Rack.problem(curl, 15) == nil, "Geht auf")
    check(Rack.problem(bench, 13) == "13\u{00A0}kg geht mit deinen Scheiben nicht auf. Am nächsten ist 12,5\u{00A0}kg.", "Geht nicht auf: \(Rack.problem(bench, 13) ?? "")")
    check(Rack.problem(curl, 13.75)?.hasSuffix("Am nächsten ist 12,5\u{00A0}kg.") == true, "Plus Stange in Zweierschritten: \(Rack.problem(curl, 13.75) ?? "")")
    check(Rack.problem(bench, 40) == "So viele Scheiben hast du nicht. Voll sind es 33,75\u{00A0}kg.", "Zu viel")
    for k in 1...27 { let w = Double(k) * 1.25; check(Progression.plates(w)?.reduce(0, +) == w, "Scheiben für \(w)") }
    check(Rack.change(from: [10, 5], to: [10, 2.5]) == "5\u{00A0}kg runter, 2,5\u{00A0}kg drauf, je Seite", "Wechsel: \(Rack.change(from: [10, 5], to: [10, 2.5]))")
    check(Rack.change(from: [10, 5, 5], to: [5]) == "10 und 5\u{00A0}kg runter, je Seite" && Rack.change(from: [5], to: [5]) == "Die Scheiben bleiben drauf.", "Nur runter oder nichts")
    func fits(_ p: [Double], _ why: String) {
        let l = Rack.layout(p)
        check(l.map(\.kg) == p.sorted(by: >) && Set(l.map(\.id)).count == p.count, "Größte innen, \(why)")
        check((l.last.map { $0.x + $0.width + Rack.gap + 7 } ?? 0) <= Rack.width && Rack.width <= 232 && zip(l, l.dropFirst()).allSatisfy { $0.x + $0.width < $1.x }, "Alle Scheiben passen ins Bild, \(why) \(Rack.width)")
    }
    fits([5, 10, 5, 2.5, 1.25], "ein Teil"); fits(Progression.stock, "alle")

    // Eigener Bestand
    let normal = Progression.stock
    check(Rack.half(["10": 3, "5": 1, "1.25": 4]) == [10, 1.25, 1.25] && Rack.half([:]).isEmpty && Rack.half(nil) == normal, "Nur Paare zählen")
    Progression.stock = Rack.half(["15": 2, "10": 4])
    check(Progression.plates(20)! == [10, 10] && Progression.plates(25)! == [15, 10] && Progression.plates(5) == nil, "Sucht auch ohne die größte weiter")
    check(Progression.heavier(bench, than: 10) == 15 && Progression.heavier(bench, than: 20) == 25 && Progression.heavier(bench, than: 35) == nil, "Nur Gewichte, die aufgehen")
    check(Progression.lighter(bench, 25) == 20 && Rack.nearest(18) == 20, "Leichter und am nächsten")
    Progression.stock = Rack.half(["20": 8, "15": 8, "10": 8, "5": 8, "2.5": 8, "1.25": 8])
    fits(Progression.stock, "sehr viele")
    Progression.stock = []
    check(Rack.full == 0 && Progression.plates(5) == nil && Rack.nearest(5) == 0 && Progression.heavier(bench, than: 5) == 6.25, "Ohne Scheiben stürzt nichts ab")
    Progression.stock = normal
}
