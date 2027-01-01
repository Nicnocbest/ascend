import Foundation

func testTiles() {
    let start = Day(2026, 12, 23), today = Day(2027, 3, 14)
    var d = AppData(startDay: start)
    func train(_ day: Day, _ sets: Int, _ load: Double) {
        d.sessions.append(Session(day: day, focus: .push, place: .home, minutes: 40, logs: [ExerciseLog(id: "bench", target: 8, sets: Array(repeating: SetLog(reps: 8, load: load, level: 0), count: sets))]))
    }
    train(Day(2026, 12, 28), 4, 20); train(Day(2027, 1, 4), 10, 20); train(Day(2027, 1, 4), 8, 20); train(Day(2027, 2, 1), 10, 22); train(Day(2027, 3, 1), 4, 25)

    let y = Tiles.of(d, .year(2027), today: today)
    check(y.cells.count == 365 && y.days == 3, "Jahr: \(y.cells.count) Tage, \(y.days) trainiert")
    check(y.cells.filter { $0.heat > 0 }.map(\.heat) == [3, 2, 1], "Zweimal am Tag zählt als ein Tag und kräftiger")
    check(y.cells.last!.blank && !y.cells[0].blank, "Zukunft bleibt leer")
    check(y.facts.first == Tiles.Fact(value: Num.change(25), label: "stärker im Schnitt"), "Gegen den Stand vor dem Jahr: \(y.facts)")
    check(y.halves.map(\.count) == [181, 184], "Hälften")
    for h in y.halves {
        let c = Tiles.columns(h)
        check(c.count <= 27 && c.allSatisfy { $0.count == 7 } && c.flatMap { $0 }.compactMap { $0 }.count == h.count, "Spalten: \(c.count)")
        check(c.allSatisfy { w in w.enumerated().allSatisfy { i, x in x.map { $0.day.weekday == i } ?? true } }, "Montag oben")
    }
    let dec = Tiles.of(d, .month(Month(start)), today: today)
    check(dec.cells.count == 31 && dec.days == 1 && dec.cells[0].blank && !dec.cells[30].blank, "Dezember, vor der App leer")
    check(!dec.facts.contains { $0.label.contains("stärker") }, "Ein Training ist noch kein Vergleich")
    check(Tiles.of(d, .month(Month(Day(2027, 1, 1))), today: today).facts.contains { $0.value == "18" && $0.label == "Sätze" }, "Sätze im Januar")
    check(Tiles.of(AppData(startDay: start), .year(2026), today: start).facts.isEmpty, "Ohne Training keine Fakten")

    check(Tiles.start(Day(2026, 12, 31)) == .year(2026) && Tiles.start(Day(2027, 1, 1)) == .month(Month(Day(2027, 1, 1))), "An Silvester das Jahr, ab Neujahr der neue Monat")
    check(Tiles.start(Day(2027, 1, 11)) == .month(Month(Day(2027, 1, 1))) && Tiles.start(Day(2026, 12, 30)) == .month(Month(start)), "Sonst der Monat")
    check(Tiles.exists(.year(2026), d, today: today) && !Tiles.exists(.year(2025), d, today: today) && !Tiles.exists(.year(2028), d, today: today), "Nur Jahre mit Daten")
    check(!Tiles.exists(Tiles.Span.month(Month(start)).moved(-1), d, today: today), "Nicht vor den Start")
}
