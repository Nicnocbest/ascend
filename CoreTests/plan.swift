import Foundation

/// Prüft den Plan selbst: Sätze je Muskel, Steigerung über Monate, Schlaf, Pausen und Sonderfälle
func testPlan() {
    planVolume()
    planSteps()
    planShoulder()
    planNights()
    planCalendar()
    planGoal()
    planDad()
    planSeasons()
    planChaos()
    planWords()
}

private let monday = Day(2026, 12, 28)
private let atHome: [(Focus, Place)] = [(.push, .home), (.pull, .home), (.push, .home), (.pull, .home)]
private let atDad: [(Focus, Place)] = [(.push, .dad), (.pull, .dad), (.push, .dad), (.pull, .dad)]
private let mixed: [(Focus, Place)] = [(.push, .home), (.pull, .home), (.push, .dad), (.pull, .dad)]

private func fresh(_ change: (inout AppData) -> Void = { _ in }) -> AppData {
    var d = AppData(startDay: monday)
    d.states["bench"] = ExerciseState(load: 18.75, target: 8)
    change(&d)
    return d
}

private func log(_ e: Exercise, _ reps: [Int], _ s: ExerciseState, pain: Bool? = nil, planned: Int? = nil, light: Bool? = nil) -> ExerciseLog {
    ExerciseLog(id: e.id, target: s.target, sets: reps.map { SetLog(reps: $0, load: s.load, level: s.level) }, pain: pain, planned: planned, light: light)
}

private func session(_ day: Day, _ focus: Focus, _ place: Place = .home, light: Bool? = nil, _ logs: [ExerciseLog] = []) -> Session {
    Session(day: day, focus: focus, place: place, minutes: 40, logs: logs, light: light)
}

/// Lässt sich das mit den eigenen Scheiben auflegen?
private func loadable(_ e: Exercise, _ load: Double) -> Bool { e.kind != .weight || e.atDad && Rack.dad.isEmpty || Progression.plates(e.note == "pro Seite" ? load : load / 2, Rack.stock(e)) != nil }

// MARK: Sätze pro Woche

private func planVolume() {
    for e in Library.all { check(Library.work[e.id] != nil, "Muskeln für \(e.id)") }
    for (name, days) in [("Zuhause", atHome), ("Papa", atDad), ("Gemischt", mixed)] {
        for form in [Form.normal, .strong] {
            var before = 0
            for w in 0..<Block.length {
                let d = fresh()
                var sum: [Muscle: Double] = [:], all = 0, press = 0.0, longest = 0
                for (f, p) in days {
                    let l = Planner.exercises(d, f, p), q = Dosing.doses(d, l, form: form, phase: .init(index: w)), m = Volume.muscles(l, q)
                    for (k, v) in m { sum[k, default: 0] += v }
                    all += q.reduce(0) { $0 + $1.sets }
                    longest = max(longest, Planner.minutes(l, d, q))
                    press = max(press, m[.chest] ?? 0)
                    check(q.allSatisfy { (1...Dosing.most).contains($0.sets) }, "Eins bis fünf Sätze \(name) \(q.map(\.sets))")
                }
                let main: [Muscle] = [.chest, .triceps, .back, .biceps, .abs], v = main.map { sum[$0] ?? 0 }, tag = "\(name) \(form.label) Woche \(w + 1)"
                print("  \(tag): " + Muscle.allCases.map { "\($0.label) \(Num.de(sum[$0] ?? 0, 1))" }.joined(separator: ", ") + ", zusammen \(all), höchstens \(longest) Minuten")
                if w < Block.length - 1 {
                    check(v.allSatisfy { (12...20).contains($0) }, "\(tag): 12 bis 20 Sätze je Muskel \(v)")
                    check(all >= before, "\(tag): Es wird von Woche zu Woche mehr")
                    check(sum[.chest]! >= sum[.back]! && sum[.back]! >= 0.8 * sum[.chest]!, "\(tag): Brust vorn, Rücken hält mit")
                    check(press <= 11, "\(tag): höchstens elf Sätze Brust an einem Tag")
                    before = all
                } else {
                    check(v.allSatisfy { (8...10).contains($0) }, "\(tag): Leichte Woche etwa halb so viel \(v)")
                }
                check(longest <= 60, "\(tag): höchstens eine Stunde")
            }
        }
    }
    // Locker heißt genau ein Satz weniger als geplant und leichter, in jeder Woche
    for (f, p) in atHome + atDad {
        for w in 0..<Block.length - 1 {
            let d = fresh(), l = Planner.exercises(d, f, p), a = Dosing.doses(d, l, form: .easy, phase: .init(index: w)), b = Dosing.doses(d, l, form: .normal, phase: .init(index: w))
            check(zip(a, b).allSatisfy { $0.sets == $1.sets - 1 }, "Überall ein Satz weniger, Woche \(w + 1)")
            check(zip(l, zip(a, b)).allSatisfy { $0.kind != .weight || $1.0.load < $1.1.load && loadable($0, $1.0.load) }, "Leichter und auflegbar")
        }
    }
    // Oft trainieren heißt nicht mehr Sätze pro Woche
    for n in 2...7 {
        let d = fresh { for i in 0..<7 { $0.week[i] = i < n ? .training : .rest } }
        var top = 0.0
        for w in 0..<4 {
            let sum = Focus.allCases.map { f -> Double in
                let l = Planner.exercises(d, f, .home)
                return Volume.muscles(l, Dosing.doses(d, l, form: .strong, phase: .init(index: w)))[f == .push ? .chest : .back]! * Double(n) / 2
            }
            top = max(top, sum.max()!)
        }
        check(top <= 20 && top >= 10, "\(n) Trainings pro Woche: höchstens \(top) Sätze")
    }
    check(Block.phase(fresh { $0.week = Array(repeating: .both, count: 7) }, on: monday).text.contains("oft"), "Bei vielen Trainings steht da, warum nichts dazukommt")

    // Tauschen ändert die Woche nicht
    var d = fresh { $0.swaps = ["bench": "pushUp", "dips": "pushUpClose"] }
    check(Planner.exercises(d, .push, .home).map(\.sets) == [3, 3, 2, 3, 3, 2, 2], "Sätze gehören zum Platz im Plan")
    d.swaps = ["pullUp": "rowDB"]
    check(Planner.exercises(d, .pull, .dad).map(\.id) == ["rowDB", "curlDB", "hammer", "plank", "prone", "wristCurl"] && Planner.exercises(d, .pull, .dad)[0].sets == 5, "Doppelt geplant: einmal mit mehr Sätzen")
    // Alles zusammen getauscht, was geht: Es bleibt ein ganzes Training
    var g = Rng(s: 5)
    for _ in 0..<300 {
        d.swaps = [:]
        for f in Focus.allCases { for p in Place.allCases { for id in Library.base(f, p) where Bool.random(using: &g) { d.swaps[id] = Library.get(id).swaps.randomElement(using: &g) } } }
        for (f, p) in atHome + atDad {
            let l = Planner.exercises(d, f, p), q = Dosing.doses(d, l, form: .strong, phase: .init(index: 3))
            check(Set(l.map(\.id)).count == l.count && l.count >= 3 && l.allSatisfy { Library.available($0.id, at: p) }, "Getauscht: \(l.map(\.id))")
            check(q.allSatisfy { (1...Dosing.most).contains($0.sets) } && l.reduce(0) { $0 + $1.sets } >= 11, "Getauscht: \(q.map(\.sets))")
        }
    }
}

// MARK: Steigerung

private func planSteps() {
    let bench = Library.get("bench"), curl = Library.get("curl"), push = Library.get("pushUp"), pull = Library.get("pullUp"), plank = Library.get("plank")
    // Mehr Gewicht nur, solange es Scheiben gibt
    var s = ExerciseState(load: 33.75, target: 12), o = Progression.next(bench, s, log(bench, [12, 12, 12], s))
    check(o.better && o.state.load == 33.75 && o.state.target == 13 && o.message.contains("Scheiben"), "Alle Scheiben drauf: mehr Wiederholungen \(o)")
    s = ExerciseState(load: 33.75, target: 20); o = Progression.next(bench, s, log(bench, [20, 20, 20], s))
    check(!o.better && o.state == s, "Irgendwann ist Schluss \(o)")
    s = ExerciseState(load: 36.25, target: 12); o = Progression.next(bench, s, log(bench, [12, 12, 12], s))
    check(o.state.load == 37.5, "Wer mehr aufgelegt hat, hat auch mehr Scheiben \(o)")
    s = ExerciseState(load: 18.75, target: 12); o = Progression.next(bench, s, log(bench, [12, 12, 12], s))
    check(o.state.load == 20, "Neue Scheiben heißen nicht größere Sprünge \(o)")
    s = ExerciseState(load: 20, target: 9); o = Progression.next(bench, s, log(bench, [9, 9, 13], s))
    check(o.better && o.state.load == 21.25 && o.state.target == 8, "Viel zu leicht: gleich das nächste Gewicht \(o)")
    o = Progression.next(bench, s, log(bench, [9, 9, 12], s))
    check(o.better && o.state.load == 20 && o.state.target == 11, "Etwas Luft: zwei Schritte \(o)")
    s = ExerciseState(load: 12.5, target: 12); o = Progression.next(curl, s, log(curl, [12, 12], s))
    check(o.state.load == 15 && loadable(curl, 15) && !loadable(curl, 13.75), "Curls steigen so, dass es auf beiden Seiten passt \(o)")
    let odd = fresh { $0.states["curl"] = ExerciseState(load: 13.75, target: 9) }
    check(Dosing.doses(odd, [curl], form: .normal, phase: .init(index: 0))[0].load == 12.5, "Altes krummes Gewicht wird auflegbar")
    for e in Library.all where e.kind == .weight { check(loadable(e, e.load) && loadable(e, Progression.lighter(e, e.load)), "Startgewicht \(e.id)") }
    let empty = fresh { $0.states["bench"] = ExerciseState(load: 0, target: 8) }
    check(Dosing.doses(empty, [bench], form: .easy, phase: .init(index: 0))[0].load == 0, "Leere Stange wird am lockeren Tag nicht schwerer")
    check(Progression.lighter(bench, 0) == 0 && Progression.heavier(bench, than: 0) == 1.25, "Von der leeren Stange aus")

    // Oben angekommen
    s = ExerciseState(load: 0, target: 25, level: 2); o = Progression.next(push, s, log(push, [25, 25, 25], s))
    check(o.better && o.state.target == 26 && o.state.level == 2, "Schwerste Stufe: weiter mit Wiederholungen \(o)")
    s.target = 30; o = Progression.next(push, s, log(push, [30, 30, 30], s)); check(!o.better && o.state == s && o.message.contains("Tausch"), "Dann hilft Tauschen \(o)")
    s = ExerciseState(load: 0, target: 90, level: 2); o = Progression.next(plank, s, log(plank, [90, 90, 90], s)); check(o.better && o.state.target == 95, "Plank länger \(o)")

    // Schnell besser werden
    s = ExerciseState(load: 20, target: 8); o = Progression.next(bench, s, log(bench, [12, 12, 12], s))
    check(o.better && o.state.load == 21.25 && o.state.target == 8, "Überall zwölf statt acht: gleich mehr Gewicht \(o)")
    o = Progression.next(bench, s, log(bench, [10, 11, 10], s)); check(o.state.load == 20 && o.state.target == 11, "Überall zehn statt acht: weiter bei elf \(o)")
    o = Progression.next(bench, s, log(bench, [15, 15, 15], s)); check(o.state.load == 21.25 && o.state.target == 9, "Nie mehr als ein Gewicht auf einmal \(o)")
    o = Progression.next(bench, s, log(bench, [15], s)); check(!o.better && o.state == s, "Nur ein Satz gemacht: bleibt gleich \(o)")
    s = ExerciseState(load: 0, target: 45); o = Progression.next(plank, s, log(plank, [62, 63, 61], s)); check(o.state.target == 65, "Sekunden bleiben glatt \(o)")

    // Der Zusatzsatz aus dem Block darf müde sein
    s = ExerciseState(load: 0, target: 6)
    o = Progression.next(pull, s, log(pull, [6, 6, 6, 6, 4], s, planned: 5)); check(o.better && o.state.target == 7, "Zugabe entscheidet nicht \(o)")
    o = Progression.next(pull, s, log(pull, [6, 6, 6, 6], s, planned: 5)); check(!o.better && o.state == s, "Fehlt er ganz, bleibt es \(o)")

    // Auf der Stelle: nach vier Versuchen ein Ziel, das geht
    s = ExerciseState(load: 20, target: 11)
    for i in 1...3 { o = Progression.next(bench, s, log(bench, [10, 10, 9], s)); check(o.state.target == 11 && o.state.stall == i, "Versuch \(i)"); s = o.state }
    o = Progression.next(bench, s, log(bench, [10, 10, 9], s)); check(o.state == ExerciseState(load: 20, target: 9), "Neues Ziel statt ewig scheitern \(o)")
    o = Progression.next(bench, o.state, log(bench, [9, 9, 9], o.state)); check(o.better && o.state.target == 10, "Von da geht es wieder hoch")
    // Weit daneben: zwei Stufen leichter, aber nur bei kleinen Stufen
    s = ExerciseState(load: 20, target: 8, stall: 2); o = Progression.next(bench, s, log(bench, [5, 4, 4], s)); check(o.state.load == 17.5, "Viel zu schwer \(o)")
    s = ExerciseState(load: 15, target: 8, stall: 2); o = Progression.next(curl, s, log(curl, [4, 4], s)); check(o.state.load == 12.5, "Curls nur eine Stufe \(o)")
    s = ExerciseState(load: 0, target: 5, stall: 2); o = Progression.next(pull, s, log(pull, [4, 3, 3, 2], s)); check(o.state.target == 3 && o.state.level == 0, "Noch keine fünf Klimmzüge \(o)")

    // Zufällig: Nichts Unmögliches, egal was im Log steht
    var g = Rng(s: 31)
    for i in 0..<60_000 {
        var e = Library.all.randomElement(using: &g)!
        e.sets = Int.random(in: 1...5, using: &g)
        let per = e.kind == .weight ? Double(Int.random(in: 0...19, using: &g)) * 1.25 * (e.note == "pro Seite" ? 1 : 2) : 0
        let st = ExerciseState(load: per, target: Int.random(in: 1...(Progression.roof(e) + 3), using: &g), level: Int.random(in: 0..<e.levels.count, using: &g), hold: Int.random(in: 0...3, using: &g), stall: Int.random(in: 0...3, using: &g))
        let n = Int.random(in: 0...6, using: &g), wild = Int.random(in: 0...3, using: &g) == 0
        let reps = (0..<n).map { _ in wild ? Int.random(in: 0...200, using: &g) : max(0, st.target + Int.random(in: -4...4, using: &g)) }
        let pain: Bool? = e.shoulder ? Int.random(in: 0...3, using: &g) == 0 : nil, light: Bool? = Int.random(in: 0...4, using: &g) == 0 ? true : nil
        let l = log(e, reps, st, pain: pain, planned: Bool.random(using: &g) ? Int.random(in: 1...6, using: &g) : nil, light: light)
        let r = Progression.next(e, st, l), a = r.state, up = a.load > st.load || a.level > st.level || (a.load == st.load && a.level == st.level && a.target > st.target)
        var bad = ""
        if a.target < 1 || a.target > max(st.target, Progression.roof(e)) || !e.levels.indices.contains(a.level) || !(0...3).contains(a.hold) || !(0...3).contains(a.stall) { bad = "ungültig" }
        if a.load < 0 || !loadable(e, a.load) { bad = "nicht auflegbar" }
        if r.better && !up { bad = "besser, aber nicht schwerer" }
        if !r.better && (a.load > st.load || a.level > st.level) { bad = "schwerer ohne Erfolg" }
        if a.load - st.load > e.step + 0.01 || a.level - st.level > 1 { bad = "zu großer Sprung" }
        if light == true && pain != true && n > 0 && a != st { bad = "locker verändert etwas" }
        if n == 0 && a != st { bad = "ausgelassen verändert etwas" }
        if n > 0 && pain == true && (r.better || a.load > st.load || a.level != 0 || a.target != e.lo || a.hold < 2) { bad = "Schulter wird nicht geschont" }
        if st.hold > 0 && r.better { bad = "gesteigert trotz Schonung" }
        if !bad.isEmpty { check(false, "Runde \(i) \(e.id) \(bad): \(st) mit \(reps) wird \(r)"); break }
    }
    check(true, "Zufällige Steigerung")
}

// MARK: Schulter

private func planShoulder() {
    var d = AppData(startDay: monday), day = monday
    func chest(_ pain: Bool) -> [String] {
        let l = Planner.exercises(d, .push, .home), q = Dosing.doses(d, l, form: .normal, phase: .init(index: 0))
        var logs: [ExerciseLog] = []
        for (e, x) in zip(l, q) {
            let s = d.state(e.id)
            var with = s; with.load = x.load
            let one = log(e, Array(repeating: s.target, count: x.sets), with, pain: e.shoulder ? pain && e.id == "bench" : nil, planned: x.sets)
            d.states[e.id] = Progression.next(e, s, one).state
            logs.append(one)
        }
        d.sessions.append(session(day, .push, .home, logs))
        day = day + 3
        return l.map(\.id)
    }
    // Am Anfang ist die Schulter schon gereizt. Zwickt es dann wirklich, springt gleich Bodendrücken ein.
    let b = Library.get("bench"), s = d.state("bench"), o = Progression.next(b, s, log(b, [8, 8, 8], s, pain: true))
    check(o.message.contains("Bodendrücken statt Bankdrücken") && o.message.contains("bis es zweimal ruhig bleibt") && o.message.contains("anschauen"), "Hinweis: \(o.message)")
    check(chest(true)[0] == "bench" && d.state("bench").load == 16.25, "Erstes Zwicken")
    check(Dosing.doses(d, Planner.exercises(d, .push, .home), form: .normal, phase: .init(index: 0))[0].load == 16.25, "Bodendrücken nicht schwerer als zuletzt die Bank")
    check(Planner.exercises(d, .push, .home)[0].sets == 3 && Planner.exercises(d, .push, .dad)[0].id == "pushUp", "Gleich viele Sätze, bei Papa bleibt alles")
    for i in 1...6 { check(chest(false)[0] == "floorPress", "Schonzeit \(i)") }
    check(chest(false)[0] == "bench" && d.state("bench") == ExerciseState(load: 16.25, target: 8, hold: 1), "Danach zurück auf die Bank: \(d.state("bench"))")
    check(chest(false)[0] == "bench" && d.state("bench").hold == 0, "Zweimal ruhig")
    check(chest(false)[0] == "bench" && d.state("bench").target == 9, "Dann geht es hoch")
    // Ein einzelnes Zwicken danach: nur leichter
    let one = Progression.next(b, d.state("bench"), log(b, [9, 9, 9], d.state("bench"), pain: true))
    check(one.message.hasPrefix("Nächstes Mal 13,75") && one.state.hold == 2, "Erst leichter: \(one.message)")
    // Zehnmal hintereinander: Das Gewicht fällt nicht ins Bodenlose, weil die Bank dann gar nicht dran ist
    for _ in 0..<20 { _ = chest(true) }
    check(d.state("bench").load >= 8.75 && d.sessions.filter { $0.logs.contains { $0.id == "bench" } }.count < 10, "Immer wieder Schmerzen: \(d.state("bench"))")
    // Eigener Tausch gewinnt
    d.swaps["floorPress"] = "bench"; check(Planner.exercises(d, .push, .home)[0].id == "bench", "Zurück zur Bank, wenn du willst")
    d.swaps["floorPress"] = "pushUp"; check(Planner.exercises(d, .push, .home)[0].id == "pushUp", "Oder Liegestütze")
    d.swaps = ["bench": "pushUp"]; check(Planner.exercises(d, .push, .home)[0].id == "pushUp", "Tausch bleibt Tausch")
    d.swaps = [:]
    // Dips und Trizeps zwicken beide: einmal enge Liegestütze mit allen Sätzen
    for id in ["dips", "triceps"] { d.states[id] = ExerciseState(load: 0, target: 8, hold: 3) }
    let l = Planner.exercises(d, .push, .home)
    check(l.filter { $0.id == "pushUpClose" }.count == 1 && l.first { $0.id == "pushUpClose" }!.sets == 5 && !l.contains { $0.shoulder }, "Alles schonend: \(l.map(\.id))")

    // Fehlt eine Wiederholung, zählt es trotzdem als ruhig
    var calm = ExerciseState(load: 17.5, target: 8, hold: 2)
    calm = Progression.next(b, calm, log(b, [8, 8, 7], calm, pain: false)).state
    calm = Progression.next(b, calm, log(b, [8, 7, 7], calm, pain: false)).state
    check(calm == ExerciseState(load: 17.5, target: 8), "Zweimal ruhig reicht: \(calm)")
    // Gereizt: Extrasätze gehen dahin, wo nichts wehtut
    let sore = fresh { $0.states["bench"]!.hold = 2 }, list = Planner.exercises(sore, .push, .home)
    for form in [Form.normal, .strong] {
        let q = Dosing.doses(sore, list, form: form, phase: .init(index: 3))
        check(zip(list, q).allSatisfy { !$0.shoulder || $1.sets == $0.sets && !$1.open } && q.reduce(0) { $0 + $1.sets } == list.reduce(0) { $0 + $1.sets } + 3, "Schulter bekommt nichts dazu: \(q.map(\.sets))")
    }
}

// MARK: Nächte

private func planNights() {
    let day = Day(2027, 3, 3) // Mittwoch, gestern Training
    /// nights: die letzten Nächte, heute zuletzt. Davor war alles normal.
    func form(_ nights: [Double], usual: Double? = 7.6, pulse: Double? = 58, trained: Bool = true, on day: Day = day) -> DayForm {
        var d = AppData(startDay: day - 60)
        for i in 0..<50 { d.health[(day - i).iso] = HealthDay(sleep: i < nights.count ? nights[nights.count - 1 - i] : usual.map { $0 + Double(i % 5 - 2) * 0.2 }, restingHR: pulse.map { i == 0 ? $0 : 58 + Double(i % 3 - 1) }) }
        if trained { d.sessions = [session(day - 1, .push)] }
        return Readiness.of(d, on: day)
    }
    for i in 0..<7 {
        check(form([5.5], on: day + i).form == .normal, "Eine kurze Nacht ändert wenig: \(form([5.5], on: day + i).score!)")
        check(form([9], pulse: nil, on: day + i).form == .strong, "Neun Stunden: voll, an jedem Wochentag")
        check(form([8.1], on: day + i).form == .strong, "Ab acht Stunden kommt etwas dazu: \(form([8.1], on: day + i).score!)")
        check(form([4], on: day + i).form == .easy, "Fast nicht geschlafen: locker \(form([4], on: day + i).score!)")
        check(form([5.7, 5.7, 5.7], on: day + i).form == .easy, "Drei kurze Nächte: locker \(form([5.7, 5.7, 5.7], on: day + i).score!)")
        check(form([5, 5, 9], on: day + i).form == .strong, "Einmal ausgeschlafen zählt sofort")
    }
    check(form([5.8], pulse: 60).form == .easy && form([5.8]).form == .normal, "Kurze Nacht und höherer Puls: locker")
    check(form([], usual: nil, pulse: 55).form == .normal, "Nur ein ruhiger Puls ist kein Grund für mehr")
    check(form([7.3], usual: 5.5).form == .normal, "Mehr als sonst, aber noch nicht genug")
    check(form([7.5]).parts.first?.value == "7:30\u{00A0}h", "Geschütztes Leerzeichen im Schlaf")
    let two = form([6.6]).score!, one = form([7.6]).score!
    check(one - two <= 12, "Eine Stunde weniger kostet wenig: \(one) nach \(two)")

    // Wochenlang kurze Nächte: Es geht trotzdem weiter
    for (hours, warm, pulse) in [(5.9, 40, 0.0), (5.0, 40, 0.0), (4.5, 40, 2.0), (5.5, 0, 0.0), (4.5, 0, 0.0)] {
        var d = AppData(startDay: monday), g = Rng(s: 3), forms: [Form] = [], chest: [Form] = [], back: [Form] = [], late = 0
        d.states["bench"] = ExerciseState(load: 18.75, target: 8)
        for i in 0..<warm { d.health[(monday - 1 - i).iso] = HealthDay(sleep: 7.8 + gauss(&g) * 0.4, restingHR: (58 + gauss(&g)).rounded()) }
        for i in 0..<70 {
            let t = monday + i
            d.health[t.iso] = HealthDay(sleep: max(3, hours + gauss(&g) * 0.4), restingHR: warm > 0 ? (58 + pulse + gauss(&g)).rounded() : nil)
            guard let f = Planner.plan(d, on: t, today: t).focus else { continue }
            let r = Readiness.of(d, on: t), l = Planner.exercises(d, f, .home), p = Block.phase(d, on: t), q = Dosing.doses(d, l, form: r.form, phase: p)
            check((r.score! >= Readiness.strong) == (r.advice == .strong) && (r.score! < Readiness.easy) == (r.advice == .easy), "Zahl und Vorschlag passen zusammen \(r.score!)")
            var logs: [ExerciseLog] = []
            for (e, x) in zip(l, q) {
                let s = d.state(e.id), one = log(e, Array(repeating: s.target, count: x.sets), s, planned: x.sets, light: x.light ? true : nil)
                d.states[e.id] = Progression.next(e, s, one).state
                logs.append(one)
            }
            d.sessions.append(session(t, f, light: q.contains(where: \.light) ? true : nil, logs))
            if p.light { continue }
            forms.append(r.form)
            if f == .push { chest.append(r.form) } else { back.append(r.form) }
            if r.form == .easy, i > 42 { late += 1 }
        }
        let tag = "\(Num.de(hours)) Stunden\(warm == 0 ? " von Anfang an" : ""), Puls +\(Num.de(pulse))"
        let share = Double(forms.filter { $0 == .easy }.count) / Double(forms.count)
        print("  \(tag): " + forms.map { $0 == .easy ? "l" : $0 == .strong ? "V" : "n" }.joined() + ", Bank \(Num.de(d.state("bench").load)) kg")
        check(share <= 0.36, "\(tag): höchstens jedes dritte Training locker, \(share)")
        for v in [chest, back] { check(v.filter { $0 == .easy }.count * 2 <= v.count + 1, "\(tag): Brust und Rücken kommen beide voran \(v)") }
        for i in forms.indices.dropFirst(2) { check(forms[(i - 2)...i].filter { $0 == .easy }.count <= 1, "\(tag): zwischen zwei lockeren liegen zwei normale") }
        check(d.state("bench").load >= 21.25 && d.state("row").load >= 15, "\(tag): Es wird trotzdem schwerer")
        // Mit Puls gewöhnt sich die App an kurze Nächte. Nur eine besonders kurze darf dann noch bremsen.
        if hours > 5.4, warm > 0 { check(late <= 1, "\(tag): Nach sechs Wochen bremst es kaum noch, \(late)") }
    }
    // Krank geht vor, auch wenn das letzte Training schon locker war
    var ill = AppData(startDay: monday)
    for i in 0..<50 { ill.health[(monday - i + 1).iso] = HealthDay(sleep: 7.6, restingHR: i == 0 ? 70 : 58 + Double(i % 3 - 1)) }
    ill.sessions = [session(monday - 1, .push, light: true)]
    check(Readiness.of(ill, on: monday + 1).form == .easy && Readiness.of(ill, on: monday + 1).sick, "Kranker Puls bleibt locker")
}

// MARK: Kalender

private func planCalendar() {
    // Zwei Trainings an einem Tag: Das spätere bestimmt, was als Nächstes kommt
    var d = fresh { $0.sessions = [session(monday, .push), session(monday, .pull)] }
    check(Planner.nextFocus(d, before: monday + 1) == .push && Planner.plan(d, on: monday + 1, today: monday + 1).focus == .push, "Nach Brust und Rücken kommt wieder Brust")
    // Ungeplant am freien Tag
    d = fresh { $0.sessions = [session(monday + 1, .push), session(monday + 2, .pull), session(monday + 3, .push)] }
    check(Planner.week(d, containing: monday + 3).map(\.focus) == [nil, .push, .pull, .push, .pull, .push, nil], "Zusätzliches Training verschiebt nur die Reihenfolge")
    // Wochenmuster mittendrin geändert
    d.sessions.removeLast(); d.week = [.training, .rest, .rest, .rest, .rest, .rest, .training]
    let w = Planner.week(d, containing: monday + 3)
    check(w.map(\.done) == [false, true, true, false, false, false, false] && w[6].focus == .push && w.compactMap(\.focus).count == 3, "Geschafftes bleibt, der Rest folgt dem neuen Muster")

    // Leichte Woche mit nur einem Training zählt trotzdem
    d = fresh()
    for k in 0..<4 { for i in 0..<3 { d.sessions.append(session(monday + 7 * k + 2 * i, i % 2 == 0 ? .push : .pull)) } }
    check(Block.phase(d, on: monday + 28).light, "Fünfte Woche ist leicht")
    d.sessions.append(session(monday + 29, .pull, light: true))
    check(Block.phase(d, on: monday + 35).index == 0, "Nicht zweimal hintereinander leicht")

    // Lange Pause
    func after(_ gap: Int, _ done: Int) -> Block.Phase {
        let a = fresh { x in
            for i in 0..<6 { x.sessions.append(session(monday + 2 * i, .push)) }
            for i in 0..<done { x.sessions.append(session(monday + 10 + gap + 2 * i, .pull)) }
        }
        return Block.phase(a, on: monday + 10 + gap + 2 * done)
    }
    check(!after(21, 0).back && after(21, 0).index == 0, "Drei Wochen Pause: von vorn, aber mit vollem Gewicht")
    check(after(25, 0).back && after(25, 1).back && !after(25, 2).back, "Länger: zwei leichtere Trainings")
    check(after(70, 3).back && !after(70, 4).back, "Nach zehn Wochen vier")
    let q = Dosing.doses(fresh(), Planner.exercises(fresh(), .push, .home), form: .strong, phase: after(25, 0))
    check(q.allSatisfy(\.light) && after(25, 0).text.contains("Willkommen"), "Zurück heißt leichter, auch an guten Tagen")
    check(!Block.phase(fresh(), on: monday).back, "Am ersten Tag gibt es keine Pause")
}

// MARK: Zieltag

private func planGoal() {
    for (start, goal, today) in [(0, -30, 0), (0, -1, 0), (0, 0, 0), (0, 1, 0), (0, 30, 40), (0, 30, 30), (10, 5, 0), (0, -400, 200), (0, 200, -20), (5, 5, 90)] {
        var d = AppData(startDay: monday + start)
        d.goalDay = monday + goal
        for i in 0..<60 { d.checks[(monday + i).iso] = DayChecks(creatine: true) }
        if today > 20 { for i in 0..<5 { d.sessions.append(session(monday + 3 * i, .push)) } }
        let s = Ascent.shape(d, today: monday + today), b = Block.outlook(d, today: monday + today), tag = "Start \(start), Ziel \(goal), heute \(today)"
        check(s.done.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) } && (0...1).contains(s.todayX) && (0...1).contains(s.share), "\(tag): Linie bleibt im Bild \(s)")
        check(zip(s.done, s.done.dropFirst()).allSatisfy { $0.x <= $1.x && $0.y <= $1.y }, "\(tag): Linie läuft vorwärts")
        check(b.filter(\.now).count == 1 && b.allSatisfy { $0.height > 0 && $0.height <= 1.0001 } && b.map(\.id) == Array(b.indices), "\(tag): Ausblick \(b.count)")
        check(b.count >= 1 && (goal >= today || b.last!.now), "\(tag): Nach dem Zieltag endet der Ausblick heute")
    }
    // Zieltag erreicht und alles gemacht
    var d = AppData(startDay: monday)
    d.goalDay = monday + 9; d.week = Array(repeating: .rest, count: 7)
    for i in 0...9 { d.checks[(monday + i).iso] = DayChecks(creatine: true); d.faces.append(FaceEntry(day: monday + i, angle: .front, guided: true, file: "a")) }
    for t in [9, 10, 50] { check(Ascent.shape(d, today: monday + t).share == 1 && Ascent.shape(d, today: monday + t).done.last!.y == 1, "Oben angekommen, auch \(t - 9) Tage danach") }
}

// MARK: Langhantel bei Papa

private func planDad() {
    defer { Rack.dad = [] }
    let d = fresh { $0.states["row"] = ExerciseState(load: 15, target: 10); $0.states["curl"] = ExerciseState(load: 15, target: 9) }
    func ids(_ f: Focus, _ p: Place = .dad) -> [String] { Planner.exercises(d, f, p).map(\.id) }
    func dad(_ have: [String: Int]) { Rack.dad = Rack.half(have) }

    dad([:])
    check(ids(.push).first == "pushUp" && Array(ids(.pull).prefix(3)) == ["pullUp", "rowDB", "curlDB"], "Ohne Scheiben bleibt der Plan bei Papa, wie er war")
    check(!Library.twin.keys.contains { Library.available($0, at: .dad) || Library.available($0, at: .home) }, "Dann gibt es sie auch nicht zum Tauschen")
    dad(["10": 1])
    check(Rack.dad.isEmpty && ids(.pull)[1] == "rowDB", "Eine einzelne Scheibe zählt nicht")
    dad(["5": 2, "2.5": 2])
    check(ids(.push).first == "pushUp" && Array(ids(.pull).prefix(3)) == ["pullUp", "rowDad", "curlDad"], "Zu leicht zum Drücken, aber gut zum Rudern")
    dad(["10": 2, "5": 2, "2.5": 2])
    check(Array(ids(.push).prefix(3)) == ["pressDad", "pushUpFeet", "pushUpClose"] && Array(ids(.pull).prefix(3)) == ["pullUp", "rowDad", "curlDad"], "Mit genug Scheiben alles mit der Stange")
    check(ids(.push, .home) == Planner.exercises(d, .push, .home).map(\.id) && !(ids(.push, .home) + ids(.pull, .home)).contains { Library.twin[$0] != nil }, "Zuhause ändert sich nichts")
    check(Planner.swaps(d, "pressDad", .push, .dad).choices == ["pushUp"] && Planner.swaps(d, "rowDad", .pull, .dad).choices == ["rowDB"] && Planner.swaps(d, "curlDad", .pull, .dad).choices == ["curlDB"], "Ohne Stange geht es auch weiter")
    check(!Dosing.mayOpen(Library.get("pressDad")) && !Library.get("pressDad").shoulder && Posture.rowing.contains("rowDad"), "Unter der Stange nie bis ans Limit")

    // Das erste Gewicht kommt von zuhause, mit den Scheiben von dort
    check(d.state("rowDad").load == 15 && d.state("rowDad").target == 8 && d.state("curlDad").load == 15 && d.state("pressDad").load == 15, "Gewicht von zuhause: \(d.state("rowDad")) \(d.state("pressDad"))")
    dad(["20": 2])
    check(d.state("rowDad").load == 20 && d.state("curlDad").load == 40, "Gibt es nichts Leichteres, steht das da, was geht")
    dad(["5": 2])
    check(d.state("rowDad").load == 5 && d.state("rowDad").target == 12, "Zu leicht: gleich mit mehr Wiederholungen")

    // Große Sprünge erst, wenn genug Wiederholungen gehen
    dad(["10": 2, "5": 2])
    let row = Library.get("rowDad")
    var s = ExerciseState(load: 10, target: 12), o = Progression.next(row, s, log(row, [12, 12, 12], s))
    check(o.better && o.state.load == 10 && o.state.target == 13, "Noch nicht schwerer \(o)")
    s.target = Progression.ready(row, 10, for: 15); o = Progression.next(row, s, log(row, [20, 20, 20], s))
    check((13...20).contains(s.target) && o.state.load == 15 && o.state.target == 8, "Jetzt schwerer, ab \(s.target) \(o)")
    s = ExerciseState(load: 15, target: 20); o = Progression.next(row, s, log(row, [20, 20, 20], s))
    check(!o.better && o.state == s, "Irgendwann ist auch bei Papa Schluss \(o)")
    s = ExerciseState(load: 15, target: 8, stall: 3); o = Progression.next(row, s, log(row, [5, 5, 4], s))
    check(o.state.load == 10 && o.state.target == 12, "Zu schwer: das nächste leichtere Gewicht \(o)")
    s = ExerciseState(load: 5, target: 8, stall: 3); o = Progression.next(row, s, log(row, [5, 5, 4], s))
    check(o.state.load == 5 && o.state.target < 8, "Leichter geht nicht: weniger Wiederholungen \(o)")
    check([5.0, 10, 15].map { Progression.nudge(row, $0, up: true) } == [10, 15, 16.25] && [15.0, 10, 5].map { Progression.nudge(row, $0, up: false) } == [10, 5, 5], "Plus und Minus springen zum nächsten Gewicht")
    check(Rack.problem(row, 12.5)?.contains("15") == true || Rack.problem(row, 12.5)?.contains("10") == true, "Was nicht aufgeht, steht da: \(Rack.problem(row, 12.5) ?? "nichts")")
    check(Rack.problem(row, 40)?.contains("bei Papa") == true && Rack.problem(row, 15) == nil, "Zu viel bei Papa: \(Rack.problem(row, 40) ?? "nichts")")
    let bench = Library.get("bench")
    check(Progression.plates(18.75) != nil && Rack.problem(bench, 18.75) == nil && Progression.nudge(bench, 18.75, up: true) == 20, "Zuhause zählen weiter die Scheiben von zuhause")

    // Der Ort wird gespeichert, alte Sicherungen kennen ihn nicht
    var old = AppData(startDay: monday)
    check(old.settings.dadPlates == nil, "Anfangs nichts eingetragen")
    old.settings.dadPlates = ["10": 2]
    check((try? JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(old)))?.settings.dadPlates == ["10": 2], "Gespeichert")
}

// MARK: Ganze Zeit bis zum Ziel

/// So jemand trainiert von Dezember bis August mit der App
private struct Athlete {
    var name: String
    /// Wie viel stärker er höchstens wird und nach wie vielen Trainings zwei Drittel davon da sind
    var gain = 0.3, pace = 30.0
    var sleep = 7.6, skip = 0.1, idle = 0.0, dad = 0.0, swap = 0.0
    /// Scheiben bei Papa
    var plates: [String: Int] = [:]
    var week: [DayKind]? = nil

    /// Was ein Satz hergibt
    func reps(_ e: Exercise, _ s: ExerciseState, _ set: Int, _ power: Double) -> Int {
        let jump = (1 + Double(e.hi) / 30) / (1 + Double(e.lo) / 30)
        switch e.kind {
        case .weight: return max(0, Int(30 * (e.load * (1 + Double(e.start + 2) / 30) * power / max(1, s.load) - 1)) - set / 2)
        case .hold: return max(5, Int(Double(e.start + 8) * power * power / pow(1.5, Double(s.level))) - 2 * set)
        case .reps: return max(0, Int(30 * ((1 + Double(e.start + 2) / 30) * power / pow(jump, Double(s.level)) - 1)) - set / 2)
        }
    }
}

private func season(_ a: Athlete, seed: UInt64) -> (data: AppData, power: [String: Double], misses: Int, tries: Int, streak: Int) {
    var g = Rng(s: seed), d = AppData(startDay: Day(2026, 12, 23)), day = d.startDay, count: [String: Double] = [:], bad: [String: Int] = [:]
    var misses = 0, tries = 0, streak = 0, off = false
    d.states["bench"] = ExerciseState(load: 18.75, target: 8)
    if let w = a.week { d.week = w }
    func power(_ id: String) -> Double { 1 + a.gain * (1 - exp(-(count[id] ?? 0) / a.pace)) }
    while day < d.goalDay {
        if day.weekday == 0 { off = Double.random(in: 0..<1, using: &g) < a.idle }
        let night = gauss(&g)
        d.health[day.iso] = HealthDay(sleep: max(3, a.sleep + night * 0.8), restingHR: (58 - night * 0.8 + gauss(&g) * 1.4).rounded())
        if Double.random(in: 0..<1, using: &g) < a.dad { d.placeFor[day.iso] = .dad }
        if Double.random(in: 0..<1, using: &g) < a.swap { let id = Library.all.randomElement(using: &g)!.id; d.swaps[id] = Bool.random(using: &g) ? Library.get(id).swaps.randomElement(using: &g) : nil }
        if let f = Planner.plan(d, on: day, today: day).focus, !off, Double.random(in: 0..<1, using: &g) >= a.skip {
            let place = d.place(on: day), l = Planner.exercises(d, f, place), q = Dosing.doses(d, l, form: Readiness.of(d, on: day).form, phase: Block.phase(d, on: day))
            check(Planner.minutes(l, d, q) <= 60, "\(a.name): höchstens eine Stunde, \(Planner.minutes(l, d, q))")
            check(zip(l, q).allSatisfy { loadable($0, $1.load) && (1...Dosing.most).contains($1.sets) }, "\(a.name): alles machbar")
            var logs: [ExerciseLog] = []
            for (e, x) in zip(l, q) {
                let s = d.state(e.id), today = power(e.id) * (1 + gauss(&g) * 0.015)
                var with = s; with.load = x.load
                let r = (0..<x.sets).map { k in x.open && k == x.sets - 1 ? a.reps(e, with, k, today) : min(s.target, a.reps(e, with, k, today)) }
                let one = log(e, r, with, planned: x.sets, light: x.light ? true : nil), next = Progression.next(e, s, one)
                if !x.light, s.hold == 0 {
                    tries += 1
                    if next.better || next.message.hasPrefix("Obergrenze") { bad[e.id] = 0 } else { misses += 1; bad[e.id, default: 0] += 1; streak = max(streak, next.state.target == s.target && next.state.load == s.load && next.state.level == s.level ? bad[e.id]! : 0) }
                    if next.state.stall == 0 { bad[e.id] = 0 }
                }
                d.states[e.id] = next.state
                count[e.id, default: 0] += 1
                logs.append(one)
            }
            d.sessions.append(session(day, f, place, light: q.contains(where: \.light) ? true : nil, logs))
        }
        day = day + 1
    }
    return (d, Dictionary(Library.all.map { ($0.id, power($0.id)) }) { x, _ in x }, misses, tries, streak)
}

/// Wochensätze eines Muskels, so wie wirklich trainiert wurde
private func weekly(_ d: AppData, _ m: Muscle) -> [Double] {
    var out: [Int: Double] = [:]
    for s in d.sessions { for l in s.logs { if let w = Library.work[l.id] { out[s.day.weekStart.index, default: 0] += Double(l.sets.count) * (w.main == m ? 1 : w.help.contains(m) ? 0.5 : 0) } } }
    return Array(out.values)
}

private func planSeasons() {
    let people = [
        Athlete(name: "Normal"),
        Athlete(name: "Schnell", gain: 1.1, pace: 35),
        Athlete(name: "Auf der Stelle", gain: 0.06, pace: 4),
        Athlete(name: "Halb bei Papa", dad: 0.5),
        Athlete(name: "Mit Stange bei Papa", dad: 0.5, plates: ["10": 2, "5": 2, "2.5": 2, "1.25": 2]),
        Athlete(name: "Nur große Scheiben bei Papa", dad: 0.5, plates: ["15": 2, "10": 2]),
        Athlete(name: "Immer bei Papa", dad: 1, swap: 0.05, plates: ["10": 4, "5": 2, "2.5": 2]),
        Athlete(name: "Ganze Wochen aus", idle: 0.3),
        Athlete(name: "Viel Fußball", week: [.football, .both, .both, .football, .both, .both, .football]),
        Athlete(name: "Wenig Schlaf", sleep: 5.8),
        Athlete(name: "Tauscht dauernd", swap: 0.15),
        Athlete(name: "Sieben Tage", week: Array(repeating: .both, count: 7)),
    ]
    defer { Rack.dad = [] }
    for (i, a) in people.enumerated() {
        Rack.dad = Rack.half(a.plates)
        let r = season(a, seed: UInt64(40 + i)), d = r.data, n = Double(d.sessions.count)
        let light = Double(d.sessions.filter { $0.light == true }.count) / n, chest = weekly(d, .chest), state = ["bench", "row", "curl", "pushUpFeet", "pullUp"].map { id -> String in
            let s = d.state(id), e = Library.get(id); return e.kind == .weight ? "\(e.name) \(Num.de(s.load)) × \(s.target)" : "\(e.name) \(s.target) (\(e.levels[s.level]))"
        }
        print("  \(a.name): \(Int(n)) Trainings, \(Int(light * 100)) % leicht, Brust bis \(Num.de(chest.max()!, 1)) Sätze, nicht geschafft \(100 * r.misses / max(1, r.tries)) %, \(state.joined(separator: ", "))")
        check(r.streak <= 3, "\(a.name): nach vier Fehlversuchen ändert sich etwas, \(r.streak)")
        // Mit vier Trainings pro Woche nie über 20 Sätze, mit mehr nur in der Woche mit einem Brusttag mehr.
        // Wer den Trizeps gegen enge Liegestütze tauscht, hat selbst mehr Brust gewählt.
        check(chest.max()! <= (a.swap > 0 ? 24 : a.week.map { $0.filter(\.trains).count } ?? 4 > 4 ? 21 : 20), "\(a.name): Brust \(chest.max()!) Sätze in einer Woche")
        for f in Focus.allCases { check(abs(n / 2 - Double(d.sessions.filter { $0.focus == f }.count)) <= 1, "\(a.name): Brust und Rücken gleich oft") }
        for e in Library.all { let s = d.state(e.id); check(loadable(e, s.load) && s.target >= 1 && s.target <= Progression.roof(e) && e.levels.indices.contains(s.level), "\(a.name): \(e.id) \(s)") }
        // Wie nah der Plan an dem ist, was wirklich geht
        let trained = Library.all.filter { e in e.kind != .hold && d.sessions.filter { $0.logs.contains { $0.id == e.id } }.count > 25 }
        for e in trained {
            let s = d.state(e.id), can = a.reps(e, s, 0, r.power[e.id]!), top = s.target >= Progression.roof(e)
            // Unter der freien Stange gibt es keinen offenen Satz, da zieht der Plan bei einem sehr schnellen Zuwachs absichtlich langsamer nach.
            // Mit zwei Stangen hat jede ihr eigenes Gewicht, und jede kommt nur halb so oft dran.
            check(top || can - s.target <= (e.id == "bench" ? 9 : a.plates.isEmpty ? 6 : 8), "\(a.name): \(e.name) bleibt nicht unter deinen Möglichkeiten, Ziel \(s.target), möglich \(can)")
            check(s.target - can <= 5, "\(a.name): \(e.name) verlangt nichts Unmögliches, Ziel \(s.target), möglich \(can)")
        }
    }
    let quick = season(people[1], seed: 77).data
    check(quick.state("bench").load >= 28.75, "Schnell: Der Plan zieht mit \(quick.state("bench"))")
    check(quick.state("pushUpFeet").level == 2, "Schnell: schwerste Stufe \(quick.state("pushUpFeet"))")
    let flat = season(people[2], seed: 78).data
    check(flat.state("bench").load >= 17.5 && flat.state("row").load >= 11.25, "Auf der Stelle: rutscht nicht ab \(flat.state("bench"))")
    // Volumen pro Block: Die vierte Woche ist die härteste, die fünfte die leichteste
    let calm = season(Athlete(name: "Immer da", skip: 0), seed: 9).data, weeks = Volume.weeks(calm, until: Day(2027, 7, 25), count: 40).dropFirst()
    for w in weeks {
        let p = Block.phase(calm, on: w.monday).index
        check(p == 4 ? w.sets <= 48 && w.light : (60...90).contains(w.sets), "Woche \(p + 1): \(w.sets) Sätze")
    }
}

// MARK: Alles durcheinander

private func planChaos() {
    defer { Rack.dad = [] }
    for seed in 0..<40 {
        Rack.dad = Rack.half([[:], ["10": 2, "5": 2, "1.25": 2], ["20": 2], ["5": 4, "2.5": 2]][seed % 4])
        var g = Rng(s: UInt64(900 + seed)), d = AppData(startDay: monday), day = monday
        func p(_ x: Double) -> Bool { Double.random(in: 0..<1, using: &g) < x }
        for _ in 0..<110 {
            if p(0.03) { day = day + Int.random(in: 5...80, using: &g) }
            if p(0.08) { d.week[Int.random(in: 0..<7, using: &g)] = DayKind.allCases.randomElement(using: &g)! }
            if p(0.2) { d.placeFor[day.iso] = Place.allCases.randomElement(using: &g) }
            if p(0.1) { let id = Library.all.randomElement(using: &g)!.id; d.swaps[id] = p(0.4) ? nil : Library.get(id).swaps.randomElement(using: &g) }
            if p(0.02) { d.goalDay = day + Int.random(in: -300...300, using: &g) }
            if p(0.8) { d.health[day.iso] = HealthDay(sleep: p(0.9) ? Double.random(in: 0...12, using: &g) : nil, restingHR: p(0.8) ? Double.random(in: 50...70, using: &g).rounded() : nil, hrv: p(0.3) ? Double.random(in: 20...120, using: &g) : nil) }
            if p(0.1) { d.formFor = [day.iso: Form.allCases.randomElement(using: &g)!] }
            let r = Readiness.of(d, on: day), phase = Block.phase(d, on: day)
            check(r.score.map { (0...100).contains($0) } ?? true && (0..<Block.length).contains(phase.index), "Durcheinander \(seed): Tagesform \(String(describing: r.score))")
            // Geplant, trotzdem oder zweimal am selben Tag
            for _ in 0..<(p(0.55) ? (p(0.1) ? 2 : 1) : 0) {
                let f = Planner.plan(d, on: day, today: day).focus.flatMap { d.session(on: day) == nil ? $0 : nil } ?? Planner.nextFocus(d, before: day + 1)
                if let last = d.sessions.last { check(f == last.focus.other, "Durcheinander \(seed): immer abwechselnd") }
                let l = Planner.exercises(d, f, d.place(on: day)), q = Dosing.doses(d, l, form: r.form, phase: phase)
                check(zip(l, q).allSatisfy { loadable($0, $1.load) && (1...Dosing.most).contains($1.sets) && !($1.light && $1.open) } && Planner.minutes(l, d, q) <= 60, "Durcheinander \(seed): \(q)")
                var logs: [ExerciseLog] = []
                for (e, x) in zip(l, q) where p(0.93) {
                    let s = d.state(e.id)
                    var with = s; with.load = x.load
                    let one = log(e, (0..<(p(0.9) ? x.sets : 1)).map { _ in max(0, s.target + Int.random(in: -5...4, using: &g)) }, with, pain: e.shoulder ? p(0.15) : nil, planned: x.sets, light: x.light ? true : nil)
                    d.states[e.id] = Progression.next(e, s, one).state
                    logs.append(one)
                }
                d.sessions.append(session(day, f, d.place(on: day), light: q.contains(where: \.light) ? true : nil, logs))
            }
            let shape = Ascent.shape(d, today: day), bars = Block.outlook(d, today: day)
            check((0...1).contains(shape.share) && bars.filter(\.now).count == 1, "Durcheinander \(seed): Linie und Ausblick")
            _ = Report.week(d, monday: day.weekStart, today: day); _ = Report.load(d, shown: day, today: day)
            day = day + 1
        }
        for e in Library.all { let s = d.state(e.id); check(loadable(e, s.load) && s.target >= 1 && e.levels.indices.contains(s.level) && (0...3).contains(s.hold) && (0...3).contains(s.stall), "Durcheinander \(seed): \(e.id) \(s)") }
    }
}

// MARK: Texte und Studien

private func planWords() {
    let gap = "\u{00A0}"
    check(Num.with(20, "kg") == "20\(gap)kg" && Num.with(4, "g") == "4\(gap)g" && Num.with(61.6, "ms", 0) == "62\(gap)ms", "Zahl und Einheit bleiben zusammen")
    check(Num.change(1.2, digits: 1, unit: "cm") == "+1,2\(gap)cm" && Num.change(-3) == "−3\(gap)%" && Num.change(0.4, digits: 1, unit: "") == "+0,4", "Veränderung mit Einheit")
    check(Progression.loadText(Library.get("bench"), 18.75) == "18,75\(gap)kg pro Seite" && Progression.loadText(Library.get("curl"), 12.5) == "12,5\(gap)kg plus Stange", "Gewicht")

    check((6...8).contains(Science.training.count) && Set(Science.training.map(\.id)).count == Science.training.count && Set(Science.training.map(\.url)).count == Science.training.count, "Sechs bis acht Studien, keine doppelt")
    // Alles, was im Training auf dem Bildschirm landet
    var texts = Science.training.flatMap { [$0.topic, $0.claim, $0.meaning, $0.source] }
    for e in Library.all { texts += [e.note, e.setup, e.mistake, e.tip ?? ""] + e.steps + e.levels }
    for i in 0..<Block.length { texts += [Block.Phase(index: i).text, Block.Phase(index: i, back: true).text, Block.Phase(index: i, busy: true).text] }
    for t in texts {
        check(t.range(of: #"[0-9] (%|kg|g|h|cm|ms)\b"#, options: .regularExpression) == nil && t.range(of: "[0-9] %", options: .regularExpression) == nil, "Zahl und Einheit können auseinanderrutschen: \(t)")
        check(!t.contains("  ") && !t.contains(" – ") && t.range(of: #"\b(Sie|Ihr|Ihre|Ihnen)\b"#, options: .regularExpression) == nil, "Du und einfache Zeichen: \(t)")
    }
    for f in Science.training {
        check(f.url.hasPrefix("https://doi.org/10.") && f.claim.count <= 380 && f.meaning.count <= 330 && !f.source.isEmpty, "\(f.id): \(f.claim.count) und \(f.meaning.count) Zeichen")
    }
    // Was dort über Pausen steht, stimmt mit den Übungen überein
    for e in Library.all {
        let ok = e.abs ? (60...90).contains(e.rest) : [.triceps, .biceps, .forearm, .rear].contains(Library.work[e.id]!.main) ? e.rest == 75 : (90...120).contains(e.rest)
        check(ok, "Pause \(e.id): \(e.rest)")
    }
}
