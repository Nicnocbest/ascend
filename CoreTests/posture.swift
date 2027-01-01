import Foundation

/// Haltung: Messlogik der AirPods, Tageswerte, Rudern extra und was der Report dazu sagt
@MainActor
func testPosture() {
    // MARK: Neigung
    /// Schwerkraft in den Achsen des Ohrhörers, wenn der Kopf so weit nach vorn und zur Seite kippt
    func g(_ front: Double, _ side: Double = 0) -> Vec {
        let p = front * .pi / 180, r = side * .pi / 180
        return Vec(x: sin(r) * cos(p), y: sin(p), z: -cos(p) * cos(r))
    }
    /// Dreht die Messung so, als säßen die Ohrhörer schief im Ohr
    func crooked(_ v: Vec) -> Vec {
        let a = 0.5, b = -0.7, u = Vec(x: v.x, y: v.y * cos(a) - v.z * sin(a), z: v.y * sin(a) + v.z * cos(a))
        return Vec(x: u.x * cos(b) - u.y * sin(b), y: u.x * sin(b) + u.y * cos(b), z: u.z)
    }
    let usual = PostureFit()
    check(near(usual.angle(g(20)).front, 20, 0.01) && usual.angle(g(-15)).front < -14 && near(usual.angle(g(0, 12)).side, 12, 0.01), "Vorn und rechts sind positiv")
    let fit = PostureFit(straight: crooked(g(4)), bent: crooked(g(30)))
    check(fit.own && near(fit.bent, 26, 0.01) && near(fit.angle(crooked(g(4))).front, 0, 0.01) && near(fit.angle(crooked(g(24))).front, 20, 0.01), "Stimmt auch bei schief sitzenden AirPods: \(fit.bent)")
    check(near(fit.angle(crooked(g(24))).side, 0, 0.01), "Kein falscher Seitwinkel")
    let weak = PostureFit(straight: g(3), bent: g(5))
    check(!weak.own && weak.bent == 26 && near(weak.angle(g(23)).front, 20, 0.01), "Zu wenig Unterschied: übliche Richtung statt Unsinn")
    check(fit.limit(.easy) > fit.limit(.normal) && fit.limit(.normal) > fit.limit(.strict) && near(fit.limit(.normal), 14.3, 0.01), "Strenge wirkt")
    check(PostureFit(straight: g(0), bent: g(80)).limit(.easy) <= 30 && PostureFit(straight: g(0), bent: g(8)).limit(.strict) == 7, "Grenze zwischen 7 und 30 Grad")
    check(PostureFit(straight: Vec(), bent: Vec()).angle(g(10)).front.isFinite, "Leere Messung")

    // MARK: Warnen
    func run(_ w: inout PostureGuard, _ from: Double, _ to: Double, _ angle: (Double) -> Double) -> [(Double, PostureGuard.Event)] {
        var out: [(Double, PostureGuard.Event)] = [], t = from
        while t < to { if let e = w.add(t, angle(t)).event { out.append((t, e)) }; t += 0.04 }
        return out
    }
    var w = PostureGuard(limit: 14, delay: 5)
    var r = run(&w, 0, 20) { $0 < 5 ? 2 : $0 < 8 ? 25 : 2 }
    check(r.isEmpty, "Drei Sekunden nach unten schauen warnt nicht")
    r = run(&w, 20, 40) { $0 < 25 ? 2 : $0 < 35 ? 25 : 1 }
    check(r.map(\.1) == [.warn, .back] && near(r.first?.0, 30.25, 0.3), "Warnung nach fünf Sekunden, dann wieder gerade: \(r)")
    w.reset(); r = run(&w, 0, 1200) { _ in 25 }
    let gaps = zip(r, r.dropFirst()).map { ($1.0 - $0.0).rounded() }
    check(r.first?.1 == .warn && r.dropFirst().allSatisfy { $0.1 == .again } && gaps == [30, 60, 120, 240, 300, 300], "Bleibst du krumm, erinnert es immer seltener: \(gaps)")
    w.reset(); r = run(&w, 0, 200) { $0 < 100 ? 25 : $0 < 110 ? 2 : 25 }
    check(r.map(\.1) == [.warn, .again, .again, .back, .warn, .again, .again] || r.map(\.1) == [.warn, .again, .again, .back, .warn, .again], "Nach dem Aufrichten geht es von vorn los: \(r)")
    w.reset(); r = run(&w, 0, 30) { 14 + 1.5 * sin($0 * 9) }
    check(r.count <= 1, "Zittern an der Grenze bringt keine Flut")
    w.reset(); _ = run(&w, 0, 4) { _ in 25 }
    check(w.state == .bent && w.left > 0 && w.left < 2, "Gleich kommt die Warnung: \(w.left)")
    let hole = w.add(500, 25)
    check(hole.event == nil && hole.seconds == 0, "Aussetzer zählen nicht und warnen nicht")

    // Liegen: auf dem Rücken, auf der Seite, auf dem Bauch
    for (front, side) in [(-70.0, 0.0), (15, 80), (15, -80), (88, 0)] {
        w.reset(); var seconds = 0.0, events = 0
        for i in 0..<1000 { let x = w.add(Double(i) * 0.04, front, side); seconds += x.seconds; events += x.event == nil ? 0 : 1 }
        check(w.flat && seconds == 0 && events == 0 && w.state == .good && w.angle == 0, "Im Liegen zählt nichts: \(front) \(side)")
    }
    for front in [-30.0, 0, 30, 60] {
        w.reset(); var seconds = 0.0
        for i in 0..<100 { seconds += w.add(Double(i) * 0.04, front, 20).seconds }
        check(!w.flat && near(seconds, 3.96, 0.001), "Zurückgelehnt oder tief gebeugt sitzt du noch: \(front)")
    }
    w.reset(); var turns = 0, was = false
    for i in 0..<2000 { _ = w.add(Double(i) * 0.04, -40 + 2 * sin(Double(i) * 0.7)); if w.flat != was { was.toggle(); turns += 1 } }
    check(turns == 1, "An der Grenze springt es nicht hin und her: \(turns)")
    w.reset(); _ = run(&w, 0, 8) { _ in 25 }
    let down = w.add(8.04, -70)
    check(down.event == nil && w.state == .good && w.flat && w.add(8.08, 2).seconds == 0 && !w.flat && w.add(8.12, 2).seconds > 0, "Hinlegen beendet die Warnung, Aufsetzen fängt frisch an")

    // MARK: Tage
    let today = Day(2027, 1, 13), wed = today
    /// Tage rückwärts ab heute: Minuten gerade, Minuten krumm
    func data(_ days: [(Double, Double)], _ change: (inout AppData) -> Void = { _ in }) -> AppData {
        var d = AppData(startDay: today - 40)
        // Die Bank ist am Anfang in Schonzeit, hier ist die Schulter ruhig
        d.states["bench"] = ExerciseState(load: 20, target: 8)
        for (i, x) in days.enumerated() where x.0 + x.1 > 0 { Posture.add(PostureDay(good: x.0 * 60, bent: x.1 * 60, warnings: 2, best: x.0 * 30), on: today - i, to: &d) }
        change(&d)
        return d
    }
    var two = data([(30, 10)])
    Posture.add(PostureDay(good: 600, bent: 300, warnings: 1, best: 2000), on: today, to: &two)
    let x = Posture.day(two, today)
    check(x.good == 2400 && x.bent == 900 && x.warnings == 3 && x.best == 2000 && x.percent == 72 && x.drill == nil, "Zusammengezählt: \(x)")
    Posture.add(PostureDay(drill: true), on: today, to: &two)
    check(Posture.day(two, today).drill == true && Posture.day(two, today).good == 2400, "Übungen gemacht")
    Posture.add(PostureDay(), on: today - 3, to: &two)
    check(two.posture?.count == 1 && Posture.day(two, today - 3).total == 0 && Posture.day(two, today - 3).percent == 0, "Nichts gemessen legt nichts an")
    let seven = data([(40, 0), (9, 0), (0, 0), (0, 0), (0, 0), (0, 0), (20, 20), (500, 500)])
    check(Posture.week(seven, until: today).sum.total == 89 * 60 && Posture.week(seven, until: today).days == 2, "Sieben Tage, kurze zählen nicht als Tag")

    // MARK: Wie viel Rudern dazukommt
    func rows(_ days: [(Double, Double)], _ change: (inout AppData) -> Void = { _ in }) -> Int { Posture.rows(data(days, change), on: today) }
    check(rows([(45, 15), (45, 15)]) == 0 && rows([(449, 151), (450, 150)]) == 1, "Ab 75 % bleibt der Plan")
    check(rows([(36, 24), (36, 24)]) == 1 && rows([(35, 25), (36, 24)]) == 2, "Unter 60 % zwei Sätze")
    check(rows([(10, 90)]) == 0 && rows([(10, 90), (0, 9)]) == 0 && rows([(10, 90), (0, 10)]) == 2, "Erst ab zwei Tagen")
    check(rows([(10, 15), (10, 15)]) == 0 && rows([(10, 20), (10, 20)]) == 2, "Erst ab einer Stunde")
    check(rows([(0, 0), (0, 0), (0, 0), (0, 0), (0, 0), (0, 0), (0, 0), (0, 200), (0, 200)]) == 0, "Älter als sieben Tage zählt nicht")
    let bad: [(Double, Double)] = [(20, 60), (20, 60)]
    check(rows(bad) == 2 && rows(bad) { $0.week = [.both, .training, .training, .rest, .training, .training, .rest] } == 1, "Bei fünf Trainings höchstens einer")
    check(rows(bad) { $0.states["bench"]?.hold = 1 } == 0 && rows(bad) { $0.states["dips"] = ExerciseState(load: 0, target: 6, hold: 2) } == 0, "Zwickt etwas, kommt nichts dazu")
    check(rows(bad) { $0.states["bench"] = nil } == 0 && rows(bad) { $0.states["bench"] = nil; $0.swaps["bench"] = "floorPress" } == 2, "Eine weggetauschte Übung hält das Rudern nicht für immer auf")
    check(rows(bad) { $0.states["dips"] = ExerciseState(load: 0, target: 6, hold: 3); $0.swaps["dips"] = "pushUpClose" } == 2 && rows(bad) { $0.states["triceps"] = ExerciseState(load: 0, target: 6, hold: 3) } == 0, "Dasselbe bei Dips, und ohne Tausch zählt es")
    check(rows(bad) { $0.states["floorPress"] = ExerciseState(load: 20, target: 8, hold: 2); $0.swaps["pushUpFeet"] = "bench"; $0.states["bench"]?.hold = 1 } == 0, "Hineingetauscht zählt es")
    check(rows(bad) { Sick.start(&$0, from: today) } == 0 && rows(bad) { $0.ill = [Ill(from: today - 5, until: today - 1)] } == 0, "Krank und gleich danach auch nicht")
    let alarm = data(bad) { d in
        for i in 1...40 { d.health[(today - i).iso] = HealthDay(sleep: 7.7, restingHR: 57 + Double(i % 3) - 1, respiration: 15) }
        d.health[today.iso] = HealthDay(sleep: 7.7, restingHR: 72, respiration: 17)
    }
    check(HealthBaseline.level(alarm, on: today) == .alert && Posture.rows(alarm, on: today) == 0, "Vor dem Krankwerden auch nicht")

    // MARK: Im Plan
    func sets(_ d: AppData, _ focus: Focus = .pull, _ place: Place = .home, form: Form = .normal, week: Int = 0) -> [String: Int] {
        let l = Planner.exercises(d, focus, place)
        return Dictionary(uniqueKeysWithValues: zip(l.map(\.id), Dosing.doses(d, l, form: form, phase: .init(index: week), rows: Posture.rows(d, on: today)).map(\.sets)))
    }
    let good = data([(80, 5), (80, 5)]), some = data([(65, 35), (65, 35)]), much = data(bad)
    check(sets(good)["row"] == 3 && sets(some)["row"] == 4 && sets(much)["row"] == 5, "Rudern: 3, 4 und 5 Sätze")
    check(sets(much).filter { $0.key != "row" } == sets(good).filter { $0.key != "row" } && sets(much, .push) == sets(good, .push), "Alles andere bleibt gleich")
    check(sets(some, .pull, .dad)["rowDB"] == 4 && sets(much, .pull, .dad)["rowDB"] == 5, "Bei Papa das Rudern mit einem Arm")
    for form in Form.allCases { for week in 0..<Block.length { for place in Place.allCases {
        let a = sets(good, .pull, place, form: form, week: week), b = sets(much, .pull, place, form: form, week: week)
        check(b.values.allSatisfy { $0 <= Dosing.most }, "Nie mehr als fünf Sätze")
        if form == .easy || week == Block.length - 1 { check(a == b, "Locker und leichte Woche: nichts extra") } else { check(b.values.reduce(0, +) - a.values.reduce(0, +) >= 1, "Sonst mindestens ein Satz: \(form) \(week)") }
        // Zwei Rückentage pro Woche
        let l = Planner.exercises(much, .pull, place), q = Dosing.doses(much, l, form: form, phase: .init(index: week), rows: 2)
        check((Volume.muscles(l, q)[.back] ?? 0) * 2 <= 20, "Rücken höchstens 20 Sätze: \((Volume.muscles(l, q)[.back] ?? 0) * 2) \(form) \(week) \(place)")
    } } }
    let bars = data(bad) { $0.swaps = ["row": "rowDB"] }, both = data(bad) { $0.swaps = ["pullUp": "rowDB"] }, none = data(bad) { $0.swaps = ["row": "rowDB", "rowDB": "pullUp"] }
    check(sets(bars)["rowDB"] == 5 && sets(both)["row"]! + sets(both)["rowDB"]! == 9 && sets(both).values.max()! <= 5, "Getauscht: \(sets(both))")
    check(Planner.exercises(none, .pull, .dad).allSatisfy { !Posture.rowing.contains($0.id) } == (sets(none, .pull, .dad) == sets(data([(80, 5), (80, 5)]) { $0.swaps = none.swaps }, .pull, .dad)), "Ohne Rudern im Plan kommt auch nichts dazu")
    check(Dosing.doses(much, Planner.exercises(much, .pull, .home), form: .normal, phase: .init(index: 0)).map(\.sets) == [4, 3, 2, 2, 3, 2, 3], "Ohne Angabe wie immer")

    // MARK: Im Training
    check(Posture.why(1) == "Wegen deiner Haltung: 1 Satz Rudern extra" && Posture.why(2) == "Wegen deiner Haltung: 2 Sätze Rudern extra", "Der Satz im Training")
    let t = Workout(much, day: today, focus: .pull, place: .home)
    check(t.extra == ["row": 2] && t.doses[1].sets == 5 && Workout(good, day: today, focus: .pull, place: .home).extra.isEmpty && Workout(much, day: today, focus: .push, place: .home).extra.isEmpty, "Steht beim Rudern: \(t.extra)")
    while t.phase != .finish { t.completeSet(); t.endRest() }
    let s = t.session(pain: [])
    check(s.logs[1].sets.count == 5 && s.logs[1].planned == nil && t.next(pain: [])["row"]!.target == much.state("row").target + 1, "Extrasätze werden gespeichert und bremsen nicht")
    // Nur die üblichen drei Sätze gemacht: Es geht trotzdem hoch, mit zweien nicht
    for (made, up) in [(3, 1), (4, 1), (2, 0)] {
        let u = Workout(much, day: today, focus: .pull, place: .home)
        while u.phase != .finish {
            if u.exercise.id == "row", u.logs[u.index].sets.count == made { u.skip() } else { u.completeSet(); u.endRest() }
        }
        check(u.session(pain: []).logs[1].sets.count == made && u.next(pain: [])["row"]!.target == much.state("row").target + up, "\(made) Sätze Rudern: \(u.next(pain: [])["row"]!.target)")
    }
    // Angefangen, App zu, weiter: Es bleibt bei den Sätzen von vorhin
    var later = much
    let begun = Workout(much, day: today, focus: .pull, place: .home)
    begun.completeSet(); later.draft = begun.draft
    Posture.add(PostureDay(good: 90_000), on: today, to: &later)
    check(Posture.rows(later, on: today) == 0 && Workout(later, day: today, focus: .pull, place: .home).doses[1].sets == 5 && Workout(later, day: today, focus: .pull, place: .home).extra == ["row": 2], "Mittendrin ändert sich nichts")
    // Ohne eine einzige Messung angefangen, dann getauscht oder locker gemacht: kein Wort über die Haltung
    var never = data([]) { $0.swaps = ["pullUp": "rowDB"] }
    let calm = Workout(never, day: today, focus: .pull, place: .home)
    calm.completeSet(); never.draft = calm.draft; never.formFor = [today.iso: .easy]; never.swaps = [:]
    check(calm.extra.isEmpty && calm.draft.extra == nil && Workout(never, day: today, focus: .pull, place: .home).extra.isEmpty, "Fortgesetzt ohne falschen Hinweis: \(Workout(never, day: today, focus: .pull, place: .home).extra)")
    // Ein angefangenes Training aus Version 1.4 kennt das Feld nicht
    if let raw = try? JSONEncoder().encode(begun.draft), var j = try? JSONSerialization.jsonObject(with: raw) as? [String: Any] {
        j["extra"] = nil
        let old = (try? JSONSerialization.data(withJSONObject: j)).flatMap { try? JSONDecoder().decode(Draft.self, from: $0) }
        check(old != nil && old?.extra == nil && old?.logs == begun.draft.logs, "Altes angefangenes Training lädt")
    } else { check(false, "Angefangenes Training") }
    // Mitten im Training Klimmzüge gegen Rudern getauscht: Insgesamt bleibt es bei zwei Extrasätzen
    let twice = Workout(much, day: today, focus: .pull, place: .home)
    var second = much; second.swaps["pullUp"] = "rowDB"
    twice.refresh(second)
    check(twice.extra.values.reduce(0, +) == 2 && twice.doses.allSatisfy { $0.sets <= 5 }, "Nicht doppelt: \(twice.extra)")
    let swapped = Workout(much, day: today, focus: .pull, place: .home)
    var other = much; other.swaps["row"] = "rowDB"
    swapped.refresh(other)
    check(swapped.extra == ["rowDB": 2] && swapped.doses[1].sets == 5, "Nach dem Tauschen: \(swapped.extra)")

    // MARK: Drei Minuten
    check(Posture.drill.map(\.id) == ["catCow", "wall", "squeeze", "rotate"] && Posture.drill.reduce(0) { $0 + $1.seconds } == 180 && Posture.drill.allSatisfy { Figure.all[$0.figure] != nil && $0.load.isEmpty }, "Vier Bewegungen, drei Minuten, ohne Geräte")
    check(Posture.advised(PostureDay(good: 1200, bent: 1200)) && !Posture.advised(PostureDay(good: 1200, bent: 1200, drill: true)) && !Posture.advised(PostureDay(good: 600, bent: 1100)) && !Posture.advised(PostureDay(good: 9000, bent: 1300)), "Vorschlag nur, wenn du viel krumm warst")

    // MARK: Worte
    check(Posture.time(59) == "0\u{00A0}Minuten" && Posture.time(1, up: true) == "1\u{00A0}Minute" && Posture.time(3600) == "1\u{00A0}Stunde" && Posture.time(6630) == "1\u{00A0}h 50\u{00A0}min" && Posture.time(7200) == "2\u{00A0}Stunden" && Posture.short(6630) == "1:50", "Zeiten")
    func effect(_ days: [(Double, Double)], _ change: (inout AppData) -> Void = { _ in }) -> String { Posture.effect(data(days, change), on: today) }
    check(effect([]).hasPrefix("Ab einer Stunde") && effect([(10, 10)]) == "Noch 40\u{00A0}Minuten messen, an mindestens zwei Tagen, dann richtet sich dein Rückentraining danach.", effect([(10, 10)]))
    check(effect([(10, 80)]).hasPrefix("Miss noch an einem anderen Tag") && effect([(80, 5), (80, 5)]) == "Ab 75\u{00A0}% bleibt dein Trainingsplan, wie er ist.", effect([(10, 80)]))
    check(effect([(65, 35), (65, 35)]).contains("ein Satz Rudern") && effect(bad).contains("bis zu zwei Sätze") && effect(bad) { $0.states["bench"]?.hold = 2 }.contains("Schulter") && effect(bad) { Sick.start(&$0, from: today) }.contains("fit"), effect(bad))

    // MARK: Report
    let monday = today.weekStart
    func line(_ d: AppData) -> ReportLine? { Report.week(d, monday: monday, today: today).posture }
    check(line(data([])) == nil && line(data([(30, 10)]))?.value == "75\u{00A0}%" && line(data([(30, 10)]))?.note == "So viel der Zeit warst du gerade, gemessen in 40\u{00A0}Minuten.", "Wenig gemessen: \(String(describing: line(data([(30, 10)]))))")
    let better = data([(80, 20), (80, 20), (0, 0), (0, 0), (0, 0), (60, 40), (60, 40), (60, 40)])
    check(line(better)?.tone == .better && line(better)?.note == "So viel der Zeit warst du gerade, mehr als in der Woche davor mit 60\u{00A0}%.", "Besser: \(String(describing: line(better)))")
    let same = data([(61, 39), (61, 39), (0, 0), (0, 0), (0, 0), (60, 40), (60, 40), (60, 40)])
    check(line(same)?.tone == .neutral && line(same)?.note == "So viel der Zeit warst du gerade, etwa wie in der Woche davor.", "Gleich: \(String(describing: line(same)))")
    let thu = wed + 1, plannedMore = Report.load(much, shown: thu, today: thu).last { $0.monday == thu.weekStart }, plannedSame = Report.load(good, shown: thu, today: thu).last { $0.monday == thu.weekStart }
    check((plannedMore?.planned ?? 0) > (plannedSame?.planned ?? 0), "Die geplanten Sätze der Woche zählen mit")

    // MARK: Speichern
    do {
        var full = much
        full.fit = fit
        full.settings.posture = PostureRules(strict: .strict, delay: 10, sound: false)
        check(try Storage.decode(Storage.encode(full)) == full, "Haltung wird gespeichert")
        let p = PropertyListEncoder(); p.outputFormat = .binary
        check(try PropertyListDecoder().decode(AppData.self, from: p.encode(full)) == full, "Auch in der Sicherung")
        var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(full)) as! [String: Any], set = old["settings"] as! [String: Any]
        old["posture"] = nil; old["fit"] = nil; set["posture"] = nil; old["settings"] = set
        let back = try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: old))
        check(back.posture == nil && back.fit == nil && back.settings.posture == nil && back.states == full.states, "Alte Daten ohne Haltung bleiben lesbar")
    } catch { check(false, "Speichern: \(error)") }

    // Studien: kurz genug für den Bildschirm, du, geschützte Einheiten
    for f in Science.posture {
        check(f.url.hasPrefix("https://doi.org/10.") && f.claim.count <= 380 && f.meaning.count <= 330 && !f.source.isEmpty, "\(f.id): \(f.claim.count) und \(f.meaning.count) Zeichen")
        for t in [f.topic, f.claim, f.meaning, f.source] {
            check(!t.contains("  ") && !t.contains(" – ") && t.range(of: #"\b(Sie|Ihr|Ihre|Ihnen)\b"#, options: .regularExpression) == nil && t.range(of: "[0-9] %", options: .regularExpression) == nil, "Du und einfache Zeichen: \(t)")
        }
    }
    check(Set((Science.posture + Science.training + Science.food + Science.skin + Science.health).map(\.id)).count == Science.posture.count + Science.training.count + Science.food.count + Science.skin.count + Science.health.count, "Keine Studie hat dieselbe Kennung")

    // Zufällig: nie zu viele Sätze, nie ein kaputter Satz
    var rng = Rng(s: 9)
    for _ in 0..<1500 {
        var d = AppData(startDay: today - Int.random(in: 0...90, using: &rng))
        for i in 0..<Int.random(in: 0...20, using: &rng) where Bool.random(using: &rng) {
            Posture.add(PostureDay(good: Double.random(in: 0...20_000, using: &rng), bent: Double.random(in: 0...20_000, using: &rng), warnings: Int.random(in: 0...60, using: &rng), best: Double.random(in: 0...9000, using: &rng)), on: today - i, to: &d)
        }
        if Bool.random(using: &rng) { d.states["bench"] = ExerciseState(load: 20, target: 8) }
        d.week = (0..<7).map { _ in DayKind.allCases.randomElement(using: &rng)! }
        let n = Posture.rows(d, on: today), w = Posture.week(d, until: today)
        check((0...2).contains(n) && (n == 0 || w.enough && w.sum.share < Posture.fine) && (!Block.busy(d) || n <= 1), "Zufall \(n)")
        for place in Place.allCases { for form in Form.allCases {
            let l = Planner.exercises(d, .pull, place), a = Dosing.doses(d, l, form: form, phase: .init(index: Int.random(in: 0...4, using: &rng)), rows: n)
            check(a.allSatisfy { $0.sets >= 1 && $0.sets <= Dosing.most }, "Sätze")
        } }
        let words = [Posture.effect(d, on: today), Report.week(d, monday: monday, today: today).posture?.note ?? "ok", Posture.time(w.sum.total)]
        check(words.allSatisfy { !$0.isEmpty && !$0.contains("nan") && !$0.contains("inf") && !$0.contains("Optional") && !$0.contains("  ") }, "Worte: \(words)")
    }
}
