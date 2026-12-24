import Foundation

@MainActor func testRecap() {
    let dec = Month(Day(2026, 12, 24))
    check(dec.name == "Dezember" && dec.first == Day(2026, 12, 1) && dec.last == Day(2026, 12, 31), "Monatsgrenzen")
    check(dec.previous.name == "November" && Month(Day(2027, 1, 5)).previous == dec && Month(Day(2027, 2, 3)).last == Day(2027, 2, 28), "Nachbarmonate")

    // Einstieg
    let start = Day(2026, 12, 23)
    var e = RecapEntry.on(Day(2026, 12, 24), start: start)
    check(e.month == dec && !e.open && e.left == 7 && e.earlier.isEmpty, "Läuft noch")
    e = RecapEntry.on(Day(2026, 12, 31), start: start)
    check(e.month == dec && e.open && e.left == 0, "Offen am letzten Tag")
    e = RecapEntry.on(Day(2027, 1, 10), start: start)
    check(e.month == dec && e.open && e.earlier.isEmpty, "Bis zum zehnten vorne")
    e = RecapEntry.on(Day(2027, 1, 11), start: start)
    check(e.month.name == "Januar" && !e.open && e.earlier == [dec], "Danach in der Liste")
    e = RecapEntry.on(Day(2027, 3, 2), start: start)
    check(e.month.name == "Februar" && e.earlier == [Month(Day(2027, 1, 1)), dec], "Neuester zuerst")
    e = RecapEntry.on(Day(2027, 1, 3), start: Day(2027, 1, 2))
    check(e.month.name == "Januar" && !e.open && e.earlier.isEmpty, "Vor dem Start gibt es keinen Rückblick")

    // Ganz am Anfang
    var d = AppData(startDay: start)
    var r = Recap.of(d, dec, today: Day(2026, 12, 31))
    check(r.pages == [.cover, .stars] && r.stars.isEmpty && r.days == 8, "Ohne Daten nur Anfang und Schluss: \(r.pages) \(r.days)")
    check(r.starLine.hasPrefix("Noch kein Stern"), "Ehrlicher Satz ohne Stern")
    check(r.span(start: start) == "Dein erster Monat, ab dem 23. Dezember.", "Erster Monat")
    check(Recap.of(d, dec, today: Day(2027, 1, 2)).starLine.hasPrefix("In diesem Monat"), "Vorbei ohne Stern")

    // Acht Tage mit wenig
    func full(_ day: Day) { d.checks[day.iso] = DayChecks(creatine: true, star: true) }
    for i in [0, 1, 2, 4, 6] { full(start + i) }
    d.checks[Day(2026, 12, 1).iso] = DayChecks(creatine: true, star: true)
    let set = SetLog(reps: 8, load: 20, level: 0)
    d.sessions = [Session(day: start + 1, focus: .push, place: .home, minutes: 40, logs: [ExerciseLog(id: "bench", target: 8, sets: [set, set, set])])]
    d.health[(start - 3).iso] = HealthDay(sleep: 11)
    d.health[start.iso] = HealthDay(sleep: 7)
    d.health[(start + 1).iso] = HealthDay(sleep: 8.5)
    r = Recap.of(d, dec, today: Day(2026, 12, 31))
    check(r.trainings == 1 && r.sets == 3 && r.gain == nil, "Ein Training hat noch keine Steigerung")
    check(r.sleep == nil && r.best == nil && !r.pages.contains(.sleep), "Zwei Nächte sind zu wenig")
    check(r.stars.count == 5 && r.days == 8 && r.streak == 3 && r.creatine == 5, "Sterne ab Start: \(r.stars.count) von \(r.days), Reihe \(r.streak)")
    check(r.starLine == "An 5 von 8 Tagen war alles drin.", r.starLine)
    check(r.care == 0 && r.photos == 0 && !r.habits.contains { $0.name.hasSuffix("Pflege") || $0.name.hasSuffix("Foto") }, "Keine Nullen")
    check(r.trainingsBefore == nil && r.sleepBefore == nil, "Kein Vormonat")

    // Heute noch offen zählt nicht als verpasst
    r = Recap.of(d, dec, today: start + 3)
    check(r.days == 3 && r.stars.count == 3 && r.starLine == "An allen 3 Tagen war alles drin.", "Heute offen: \(r.days) \(r.starLine)")

    // Schlaf, Fotos, Steigerung
    d.health[(start + 2).iso] = HealthDay(sleep: 7.5)
    d.faces = [FaceEntry(day: start, angle: .front, guided: true, file: "a")]
    r = Recap.of(d, dec, today: Day(2026, 12, 31))
    check(near(r.sleep, 23.0 / 3, 0.001) && r.best == Recap.Night(day: start + 1, hours: 8.5), "Schlaf nur seit dem Start")
    check(r.faces.isEmpty && r.photos == 1, "Ein Foto ist kein Vergleich")
    d.faces.append(FaceEntry(day: start + 5, angle: .front, guided: true, file: "b"))
    d.faces.append(FaceEntry(day: start + 6, angle: .left, guided: true, file: "c"))
    let more = SetLog(reps: 10, load: 22.5, level: 0)
    d.sessions.append(Session(day: start + 5, focus: .push, place: .home, minutes: 40, logs: [ExerciseLog(id: "bench", target: 8, sets: [more])]))
    r = Recap.of(d, dec, today: Day(2026, 12, 31))
    check(r.faces.map(\.file) == ["a", "b"] && r.pages == [.cover, .training, .face, .sleep, .habits, .stars], "Alle Seiten: \(r.pages)")
    check(r.gain?.name == Library.get("bench").name && near(r.gain?.percent, 18.42, 0.1), "Steigerung \(String(describing: r.gain))")
    for p in r.pages { check(!r.spoken(p, start: start).isEmpty, "Vorlesen \(p)") }

    // Vormonat: nur wenn er ganz dabei war, und nie als Vorwurf
    let jan = Month(Day(2027, 1, 1))
    d.sessions.append(Session(day: Day(2027, 1, 4), focus: .push, place: .home, minutes: 40, logs: [ExerciseLog(id: "bench", target: 8, sets: [set])]))
    r = Recap.of(d, jan, today: Day(2027, 1, 31))
    check(r.trainingsBefore == nil, "Halber Dezember zählt nicht als Vergleich")
    check(r.gain == nil, "Weniger ist keine Steigerung")
    d.startDay = Day(2026, 11, 1)
    r = Recap.of(d, jan, today: Day(2027, 1, 31))
    check(r.trainingsBefore == 2 && r.trainingCompare == nil && near(r.sleepBefore, 8.5, 0.01), "Weniger wird nicht vorgehalten: \(r)")

    // Sternbild: fest, verbunden, ohne Kreuzungen, alte Sterne bleiben liegen
    for m in 0..<14 {
        let month = Month(index: dec.index + m)
        for n in [0, 1, 2, 3, 5, 8, 13, 18, 25, month.last - month.first + 1] {
            let days = (0..<n).map { month.first + $0 }
            let a = Asterism(month, days)
            check(a == Asterism(month, days.reversed()), "Immer gleich \(month.name) \(n)")
            check(a.stars.count == n && a.stars.allSatisfy { $0.x > 0.05 && $0.x < 0.95 && $0.y > 0.05 && $0.y < Asterism.height - 0.05 }, "Im Bild \(month.name) \(n)")
            var reached: Set<Int> = a.lines.first.map { [$0.a] } ?? []
            for (i, l) in a.lines.enumerated() {
                check(reached.contains(l.a), "Jede Linie setzt an \(month.name) \(n)")
                reached.insert(l.b)
                check(!Asterism.crosses(l, Array(a.lines.dropFirst(i + 1)), a.stars), "Keine Kreuzung \(month.name) \(n)")
            }
            if n > 1 { check(reached.count == n && a.lines.count <= n, "Alle verbunden, höchstens eine Schlaufe \(month.name) \(n): \(reached.count) \(a.lines.count)") }
            var near = 1.0
            for i in a.stars.indices { for j in a.stars.indices where j > i { near = min(near, hypot(a.stars[i].x - a.stars[j].x, a.stars[i].y - a.stars[j].y)) } }
            check(near > 0.04, "Nicht aufeinander \(month.name) \(n): \(near)")
            if n > 0 { check(a.stars.contains { $0.rank == 2 }, "Ein heller Stern") }
            if n > 2 {
                let more = Asterism(month, (0..<(n - 1)).map { month.first + $0 })
                check(zip(more.stars, a.stars).allSatisfy { $0.x == $1.x && $0.y == $1.y }, "Alte Sterne bleiben \(month.name) \(n)")
            }
        }
    }
}
