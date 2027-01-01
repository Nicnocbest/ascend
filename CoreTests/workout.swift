import Foundation

/// Spielt den Trainingsablauf durch, ohne Oberfläche
@MainActor
func testWorkout() {
    let day = Day(2026, 12, 23) // Mittwoch, frei gewählt, der Fokus kommt von hier und nicht aus dem Plan
    func fresh(_ change: (inout AppData) -> Void = { _ in }) -> AppData {
        var d = AppData(startDay: day - 30)
        d.states["bench"] = ExerciseState(load: 20, target: 8)
        change(&d)
        return d
    }
    func resting(_ w: Workout) -> Bool { if case .rest = w.phase { return true } else { return false } }
    func total(_ w: Workout) -> Int { if case let .rest(_, t) = w.phase { return t } else { return -1 } }
    func left(_ w: Workout) -> Double { if case let .rest(u, _) = w.phase { return u.timeIntervalSinceNow } else { return -1 } }
    func finishAll(_ w: Workout, _ reps: (Exercise, Int) -> Int? = { _, _ in nil }) {
        var guardrail = 0
        while w.phase != .finish, guardrail < 200 {
            guardrail += 1
            if w.exercise.kind == .hold { w.startHold() }
            w.completeSet(reps(w.exercise, w.setNumber))
            w.endRest()
        }
        check(guardrail < 200, "Training kommt ans Ende")
    }
    func outcome(_ w: Workout, _ id: String, _ pain: Set<String> = []) -> Progression.Outcome { w.outcomes(pain: pain).first { $0.exercise.id == id }!.outcome }

    // Kompletter Durchlauf an jedem Ort, für jeden Fokus und jede Tagesform
    for focus in Focus.allCases {
        for place in Place.allCases {
            for form in Form.allCases {
                let d = fresh { $0.formFor = [day.iso: form] }
                let w = Workout(d, day: day, focus: focus, place: place)
                var calls: [(Int, String)] = [], ends = 0
                w.onRest = { calls.append(($0, $1)) }
                w.onRestEnd = { ends += 1 }
                let want = w.doses.reduce(0) { $0 + $1.sets }
                check(w.phase == .set && w.setNumber == 1 && w.index == 0 && !w.canUndo, "Start \(focus) \(place) \(form)")
                check(w.reps == w.state.target && w.load == w.dose.load, "Vorgaben stehen")
                finishAll(w)
                check(w.setsDone == want, "Alle Sätze gezählt: \(w.setsDone) statt \(want)")
                check(calls.count == want - 1 && ends == want - 1, "Nach jedem Satz außer dem letzten eine Pause")
                check(w.list.indices.allSatisfy { w.progress($0) == 1 }, "Balken voll")
                check(calls[0].0 == w.list[0].rest && calls[0].1 == "\(w.list[0].name), Satz 2 von \(w.doses[0].sets)", "Mitteilung: \(calls[0])")
                let s = w.session(pain: [])
                check(s.logs.count == w.list.count && (s.light == true) == (form == .easy), "Gespeichert, locker nur an lockeren Tagen")
                check(s.logs.allSatisfy { l in l.sets.count == (l.planned ?? Library.get(l.id).sets) }, "Geplante Sätze passen")
                let out = w.outcomes(pain: [])
                if form == .easy {
                    check(out.allSatisfy { !$0.outcome.better && $0.outcome.state == d.state($0.exercise.id) }, "Locker ändert nichts an deinen Werten")
                } else {
                    check(out.allSatisfy(\.outcome.better), "Alles geschafft, alles geht hoch: \(out.filter { !$0.outcome.better }.map(\.exercise.id))")
                }
            }
        }
    }

    // Übergang zur nächsten Übung
    do {
        let w = Workout(fresh(), day: day, focus: .push, place: .home)
        for i in 1...3 {
            check(w.exercise.id == "bench" && w.setNumber == i, "Bankdrücken Satz \(i)")
            w.completeSet()
            check(resting(w) && total(w) == (i < 3 ? 120 : 90), "Pause \(total(w))")
            if i == 1 {
                // Doppelt getippt zählt nur einmal
                w.completeSet(); w.completeSet(3)
                check(w.logs[0].sets.count == 1 && w.reps == 8, "Doppeltes Tippen macht nichts")
                w.moreRest()
                check(total(w) == 150 && abs(left(w) - 150) < 1, "30 Sekunden mehr: \(left(w))")
                w.hurry(200); w.moreRest()
                check(abs(left(w) - 30) < 1, "Nach Ablauf zählen die 30 Sekunden ab jetzt")
            }
            w.endRest()
            // Ein verspätetes Ende der alten Pause darf nichts verstellen
            w.reps = 5; w.endRest(); check(w.reps == 5, "Zweites Pausenende ohne Wirkung"); w.reps = w.state.target
        }
        check(w.exercise.id == "pushUpFeet" && w.setNumber == 1 && w.reps == 12, "Weiter mit Liegestützen")

        // Zurück über die Grenze zwischen zwei Übungen
        w.undo()
        check(w.exercise.id == "bench" && w.logs[0].sets.count == 2 && w.setNumber == 3 && w.phase == .set && w.load == 20, "Zurück zum letzten Satz Bankdrücken")
        w.reps = 6; w.completeSet(); w.endRest(); w.completeSet(); w.undo()
        check(w.exercise.id == "pushUpFeet" && w.logs[1].sets.isEmpty && w.logs[0].sets.map(\.reps) == [8, 8, 6], "Rückgängig nimmt nur den letzten Satz: \(w.logs[0].sets.map(\.reps))")
    }

    // Überspringen und wieder holen
    do {
        let w = Workout(fresh(), day: day, focus: .push, place: .home)
        w.completeSet(); w.endRest()
        w.skip(); w.skip(); w.skip()
        check(w.exercise.id == "triceps" && w.phase == .set, "Drei übersprungen")
        w.undo(); check(w.exercise.id == "dips" && w.logs[0].sets.count == 1, "Übersprungenes wiederholt, ohne einen Satz zu verlieren")
        w.undo(); w.undo(); check(w.exercise.id == "bench" && w.setNumber == 2 && w.reps == 8, "Bis zum Bankdrücken zurück")
        w.undo(); check(w.setNumber == 1 && !w.hasSets && !w.canUndo, "Alles zurückgenommen")
        w.undo(); check(w.index == 0 && w.phase == .set, "Noch ein Tippen schadet nicht")
        // Fortgesetzt ohne gemerkte Schritte: letzter Satz über leere Übungen hinweg
        w.completeSet(7); w.endRest(); w.skip(); w.skip()
        var d = fresh(); d.draft = w.draft
        let v = Workout(d, day: day, focus: .push, place: .home)
        check(v.index == 2 && v.setNumber == 1, "Fortgesetzt bei den Dips")
        v.undo(); check(v.index == 0 && !v.hasSets && v.reps == 7 && v.load == 20, "Rückgängig springt über übersprungene Übungen: \(v.index) \(v.reps)")
    }

    // Alles übersprungen
    do {
        let d = fresh(), w = Workout(d, day: day, focus: .pull, place: .home)
        for _ in 0..<7 { w.skip() }
        check(w.phase == .finish && w.setsDone == 0 && !w.hasSets && w.session(pain: []).logs.isEmpty, "Alles übersprungen, nichts zu speichern")
        check(w.outcomes(pain: []).allSatisfy { !$0.outcome.better && $0.outcome.state == d.state($0.exercise.id) }, "Nichts verstellt")
        w.skip(); check(w.phase == .finish, "Am Ende geht Überspringen ins Leere")
        w.undo(); check(w.phase == .set && w.exercise.id == "wristCurl", "Vom Ende zurück zur letzten Übung")
    }

    // Halten
    do {
        let w = Workout(fresh(), day: day, focus: .pull, place: .home)
        while w.exercise.id != "plank" { w.skip() }
        check(w.reps == 45, "Plank 45 Sekunden")
        w.startHold()
        if case let .holding(u) = w.phase { check(abs(u.timeIntervalSinceNow - 45) < 1, "Uhr läuft") } else { check(false, "Halten läuft") }
        w.completeSet(20); check(w.logs[4].sets.last!.reps == 20 && resting(w), "Vorher gestoppt zählt 20 Sekunden")
        w.startHold(); check(resting(w), "In der Pause startet kein Halten")
        w.endRest(); w.startHold(); w.completeSet(-3); check(w.logs[4].sets.last!.reps == 0, "Nie weniger als null")
        check(w.repsDone == 0 && w.setsDone == 2, "Sekunden sind keine Wiederholungen")
        w.endRest(); w.startHold(); w.completeSet(); w.skip(); w.skip(); check(w.phase == .finish, "Danach ist das Training fertig")
        w.undo(); w.undo(); w.undo(); check(w.phase == .set && w.ended == nil && w.exercise.id == "plank" && w.setNumber == 3, "Vom Ende zurück")
        let o = outcome(w, "plank"); check(!o.better && o.state.target == 45, "Zu kurz gehalten steigert nicht")
    }

    // Entwurf: speichern, Tagesform ändern, fortsetzen
    do {
        var d = fresh { $0.formFor = [day.iso: .strong] }
        let w = Workout(d, day: day, focus: .pull, place: .home, now: Date().addingTimeInterval(-1200))
        let pulls = w.doses[0].sets
        check(pulls > w.list[0].sets && w.doses[0].open, "Volle Form: bei Klimmzügen mehr Sätze und offen")
        for _ in 0...pulls { w.completeSet(); w.endRest() }
        d.draft = try! JSONDecoder().decode(Draft.self, from: JSONEncoder().encode(w.draft))
        d.formFor = [day.iso: .easy]
        let v = Workout(d, day: day, focus: .pull, place: .home)
        check(v.exercise.id == "row" && v.setNumber == 2 && v.doses == w.doses && v.logs == w.logs, "Fortgesetzt, wie es war")
        check(!v.dose.light && v.load == 12.5 && v.minutes == 20, "Tagesform gilt ab dem Start, Zeit läuft weiter: \(v.minutes)")
        // Anderer Ort oder anderer Fokus: eigenes Training
        check(!Workout(d, day: day, focus: .pull, place: .dad).hasSets && !Workout(d, day: day, focus: .push, place: .home).hasSets, "Entwurf gilt nur für seinen Ort und Fokus")
        check(!Workout(d, day: day + 1, focus: .pull, place: .home).hasSets, "Gestern Angefangenes gilt heute nicht mehr")
        // Inzwischen getauscht: Die gemachten Sätze bleiben
        d.swaps["pullUp"] = "rowDB"
        let x = Workout(d, day: day, focus: .pull, place: .home)
        check(x.list[0].id == "pullUp" && x.setsDone == pulls + 1, "Tauschen löscht kein angefangenes Training")
        // Entwurf aus Version 1.2 ohne Dosis
        d.draft!.doses = nil; d.formFor = nil
        let y = Workout(d, day: day, focus: .pull, place: .home)
        check(y.doses.count == 7 && y.setsDone == pulls + 1 && y.phase == .set, "Alter Entwurf ohne Dosis")
        d.draft!.logs[0].id = "gibtesnicht"
        check(!Workout(d, day: day, focus: .pull, place: .home).hasSets, "Unbekannte Übung im Entwurf: neu anfangen")
    }

    // Entwurf am Ende: Letzte Übung fertig, davor etwas ausgelassen
    do {
        var d = fresh()
        let w = Workout(d, day: day, focus: .pull, place: .home)
        w.completeSet(); w.endRest(); w.skip(); w.skip(); w.skip(); w.skip()
        for _ in 0..<3 { w.startHold(); w.completeSet(); w.endRest() }
        while w.phase != .finish { w.completeSet(); w.endRest() }
        check(w.phase == .finish, "Fertig trotz Lücken")
        d.draft = w.draft
        let v = Workout(d, day: day, focus: .pull, place: .home)
        check(v.phase == .finish && v.setsDone == w.setsDone && v.setsDone == 9, "Fortgesetzt am Ende, kein Satz zu viel")
        // Entwurf steht auf einer fertigen Übung
        d.draft!.index = 0; d.draft!.logs[0].sets = Array(repeating: SetLog(reps: 6, load: 0, level: 0), count: 4)
        let x = Workout(d, day: day, focus: .pull, place: .home)
        check(x.index == 1 && x.phase == .set, "Fertige Übung wird nicht nochmal verlangt")
    }

    // Lockerer Tag überschreibt das echte Gewicht nicht, auch nicht mit Schulter
    do {
        let d = fresh { $0.formFor = [day.iso: .easy] }
        let w = Workout(d, day: day, focus: .push, place: .home)
        check(w.dose.light && w.load < 20 && w.dose.sets < w.exercise.sets, "Locker: \(w.load) kg, \(w.dose.sets) Sätze")
        finishAll(w)
        check(outcome(w, "bench").state == ExerciseState(load: 20, target: 8), "20 kg bleiben stehen")
        let o = outcome(w, "bench", ["bench"])
        check(o.state.load == 17.5 && o.state.hold == 2 && !o.better, "Gezwickt am lockeren Tag: von 20 auf 17,5 und schonen (\(o.state))")
        let s = w.session(pain: ["bench"])
        check(s.light == true && s.logs[0].pain == true && s.logs[2].pain == false && s.logs[1].pain == nil && s.logs[0].planned == w.doses[0].sets, "Schulter steht im Log")
        // Locker und trotzdem mehr aufgelegt: echtes Gewicht bleibt
        let v = Workout(d, day: day, focus: .push, place: .home); v.load = 25; finishAll(v)
        check(outcome(v, "bench").state.load == 20, "Lockerer Tag verstellt das Gewicht nie")
    }

    // Leichte Woche: vier Wochen mit je drei Trainings davor
    do {
        let d = fresh { d in for k in 0..<4 { for i in 0..<3 { d.sessions.append(Session(day: day.weekStart - 7 * (k + 1) + 2 * i, focus: .push, place: .home, minutes: 40, logs: [])) } }; d.formFor = [day.iso: .strong] }
        let w = Workout(d, day: day, focus: .push, place: .home)
        check(w.doses.allSatisfy { $0.light && !$0.open }, "Leichte Woche schlägt volle Form")
    }

    // Mehr oder weniger Gewicht aufgelegt
    do {
        let d = fresh { $0.states["row"] = ExerciseState(load: 15, target: 10) }
        func row(_ sets: [(Int, Double)]) -> Progression.Outcome {
            let w = Workout(d, day: day, focus: .pull, place: .home)
            w.skip()
            for (r, l) in sets { w.load = l; w.reps = r; w.completeSet(); w.endRest() }
            return outcome(w, "row")
        }
        var o = row([(10, 15), (10, 15), (10, 15)]); check(o.better && o.state.load == 15 && o.state.target == 11, "Wie geplant \(o.state)")
        o = row([(10, 16.25), (10, 16.25), (10, 16.25)]); check(o.better && o.state.load == 16.25 && o.state.target == 11, "Mehr aufgelegt und geschafft \(o.state)")
        o = row([(10, 15), (9, 17.5), (8, 17.5)]); check(o.state.load == 17.5 && o.state.target == 9 && o.better, "Mittendrin mehr: neues Gewicht ab 8 Wiederholungen \(o.state)")
        o = row([(6, 20), (5, 20), (4, 20)]); check(!o.better && o.state.load == 20 && o.state.target == 8 && o.state.stall == 2, "Zu viel aufgelegt: noch ein Versuch \(o.state)")
        o = row([(10, 15), (10, 12.5), (10, 12.5)]); check(!o.better && o.state.load == 15 && o.state.stall == 2, "Mittendrin leichter gemacht steigert nicht \(o.state)")
        o = row([(10, 12.5), (10, 12.5), (10, 12.5)]); check(o.better && o.state.load == 12.5 && o.state.target == 11, "Ganz mit weniger trainiert: das zählt ab jetzt \(o.state)")
        o = row([(10, 15), (10, 15)]); check(!o.better && o.state == ExerciseState(load: 15, target: 10), "Nur zwei von drei Sätzen: bleibt gleich \(o.state)")
    }

    // Offener letzter Satz
    do {
        let d = fresh { $0.formFor = [day.iso: .strong]; $0.states["curl"] = ExerciseState(load: 12.5, target: 9) }
        let w = Workout(d, day: day, focus: .pull, place: .home)
        w.skip(); w.skip()
        check(w.exercise.id == "curl" && !w.open, "Erster Satz ist nicht offen")
        w.completeSet(); w.endRest()
        check(w.open && w.setNumber == 2 && w.reps == 9, "Letzter Satz ist offen, das Ziel steht als Anfang da")
        w.completeSet(12)
        let o = outcome(w, "curl"); check(o.state.target == 11, "Drei mehr geschafft: zwei Schritte \(o)")
        let n = Workout(fresh(), day: day, focus: .push, place: .home); finishAll(n)
        check(!n.doses.contains(where: \.open), "Normale Form hat keinen offenen Satz")
    }

    // Letztes Mal: lockere Tage taugen nicht zum Vergleich
    do {
        func ses(_ back: Int, _ reps: [Int], _ light: Bool?) -> Session { Session(day: day - back, focus: .pull, place: .home, minutes: 40, logs: [ExerciseLog(id: "pullUp", target: 6, sets: reps.map { SetLog(reps: $0, load: 0, level: 0) }, light: light)], light: light) }
        let a = fresh { $0.sessions = [ses(6, [7, 7, 6, 6], nil), ses(3, [6, 6, 6], true)] }
        check(Workout(a, day: day, focus: .pull, place: .home).last["pullUp"]?.sets.count == 4, "Vergleicht mit dem letzten richtigen Training")
        let b = fresh { $0.sessions = [ses(3, [6, 6, 6], true)] }
        check(Workout(b, day: day, focus: .pull, place: .home).last["pullUp"]?.sets.count == 3, "Oder mit dem lockeren, wenn es nur das gibt")
    }

    // Rekorde am Ende
    do {
        var d = fresh()
        d.sessions = [Session(day: day - 3, focus: .push, place: .home, minutes: 40, logs: [ExerciseLog(id: "bench", target: 8, sets: Array(repeating: SetLog(reps: 8, load: 18.75, level: 0), count: 4))])]
        let w = Workout(d, day: day, focus: .push, place: .home); finishAll(w)
        check(w.records(pain: []).map(\.exercise) == ["bench"] && w.records(pain: []).first?.new.load == 20, "Neuer Rekord mit 20 kg: \(w.records(pain: []))")
        check(w.records(pain: ["bench"]).isEmpty, "Mit Schmerz kein Rekord")
        d.formFor = [day.iso: .easy]
        let v = Workout(d, day: day, focus: .push, place: .home); v.load = 25; finishAll(v)
        check(v.records(pain: []).isEmpty, "Am lockeren Tag gibt es keine Rekorde")
        check(Workout(d, day: day, focus: .push, place: .home).records(pain: []).isEmpty, "Ohne Sätze auch nicht")
    }

    // Schulter
    do {
        let w = Workout(fresh(), day: day, focus: .push, place: .home)
        w.completeSet(); w.endRest(); w.skip(); w.skip(); w.completeSet()
        check(w.shoulderMoves.map(\.id) == ["bench", "dips"], "Nur gefragt, was du auch gemacht hast: \(w.shoulderMoves.map(\.id))")
        let o = outcome(w, "bench", ["bench"]); check(o.state.load == 17.5 && o.state.hold == 2, "Schulter senkt sofort")
    }

    // Umstellen über die Erklärung
    do {
        var d = fresh()
        let w = Workout(d, day: day, focus: .push, place: .home)
        w.reps = 9; w.load = 21.25; w.refresh(d); check(w.reps == 9 && w.load == 21.25, "Nur nachgeschaut: nichts verstellt")
        d.states["bench"]!.load = 22.5; d.states["bench"]!.target = 10; w.refresh(d)
        check(w.reps == 10 && w.load == 22.5 && w.dose.load == 22.5 && w.logs[0].target == 10, "Neues Ziel und Gewicht gelten sofort")
        w.completeSet(); w.endRest()
        // Angefangene Übung lässt sich nicht mehr tauschen, spätere schon
        d.swaps["bench"] = "floorPress"; d.swaps["dips"] = "pushUpClose"; w.refresh(d)
        check(w.list.map(\.id) == ["bench", "pushUpFeet", "pushUpClose", "triceps", "dragon", "flutter", "prone"], "Getauscht wird, was noch offen ist: \(w.list.map(\.id))")
        check(w.logs[2].id == "pushUpClose" && w.states["pushUpClose"] != nil && w.doses.count == 7, "Alles passt zusammen")
        for _ in 0..<2 { w.completeSet(); w.endRest() }
        check(w.exercise.id == "pushUpFeet", "Weiter geht es")
        // Tausch gegen etwas, das schon dran ist: fällt weg
        d.swaps["triceps"] = "pushUpClose"; w.refresh(d)
        check(w.list.map(\.id) == ["bench", "pushUpFeet", "pushUpClose", "dragon", "flutter", "prone"] && w.logs.count == 6 && w.doses.count == 6, "Doppeltes fällt weg: \(w.list.map(\.id))")
        d.swaps["pushUpFeet"] = "pushUp"; w.refresh(d)
        check(w.exercise.id == "pushUp" && w.reps == 15 && w.setNumber == 1, "Die aktuelle Übung wechselt mit ihrem eigenen Ziel")
        finishAll(w); check(w.phase == .finish && w.outcomes(pain: []).count == 6, "Läuft bis zum Ende")

        // Am lockeren Tag bleibt es locker, auch wenn du das Gewicht änderst
        var e = fresh { $0.formFor = [day.iso: .easy] }
        let v = Workout(e, day: day, focus: .push, place: .home)
        let soft = v.load; e.states["bench"]!.load = 25; v.refresh(e); check(v.load > soft && v.load < 25 && v.dose.light, "Lockeres Gewicht folgt: \(soft) nach \(v.load)")
        e.swaps["pushUpFeet"] = "pushUp"; e.formFor = nil; v.refresh(e)
        check(v.doses[1].light && v.doses[1].sets < v.list[1].sets, "Getauschte Übung ist auch locker")
        // Normal angefangen, danach Tagesform auf locker: bleibt normal, echtes Gewicht geht nicht verloren
        var f = fresh()
        let u = Workout(f, day: day, focus: .push, place: .home)
        f.formFor = [day.iso: .easy]; f.states["bench"]!.load = 21.25; u.refresh(f)
        check(u.load == 21.25 && !u.dose.light, "Kein lockeres Gewicht an einem normalen Tag: \(u.load)")
    }

    // Dauer
    do {
        let w = Workout(fresh(), day: day, focus: .push, place: .home, now: Date().addingTimeInterval(-6 * 3600))
        check((20...60).contains(w.minutes), "Nach langer Unterbrechung zählt die übliche Dauer: \(w.minutes)")
        check(Workout(fresh(), day: day, focus: .push, place: .home, now: Date().addingTimeInterval(600)).minutes == 1, "Nie weniger als eine Minute")
    }

    // Zufällig herumtippen darf nie etwas kaputt machen
    var g = Rng(s: 99)
    for round in 0..<400 {
        var d = fresh { $0.formFor = [day.iso: Form.allCases[round % 3]] }
        let focus: Focus = round % 2 == 0 ? .push : .pull, place: Place = round % 5 < 3 ? .home : .dad
        var w = Workout(d, day: day, focus: focus, place: place)
        for _ in 0..<60 {
            switch Int.random(in: 0..<14, using: &g) {
            case 0...4: w.completeSet(Bool.random(using: &g) ? nil : Int.random(in: 0...20, using: &g))
            case 5...7: w.endRest()
            case 8: w.undo()
            case 9: w.skip()
            case 10: w.startHold()
            case 11: w.moreRest()
            case 12:
                let slot = Library.base(focus, place).randomElement(using: &g)!
                d.swaps[slot] = Library.get(slot).swaps.randomElement(using: &g)
                w.refresh(d)
            default:
                d.draft = try! JSONDecoder().decode(Draft.self, from: JSONEncoder().encode(w.draft))
                w = Workout(d, day: day, focus: focus, place: place)
            }
            let ok = w.list.count == w.logs.count && w.list.count == w.doses.count && w.list.indices.contains(w.index)
                && w.list.map(\.id) == w.logs.map(\.id) && w.list.allSatisfy { w.states[$0.id] != nil }
                && zip(w.logs, w.doses).allSatisfy { $0.sets.count <= $1.sets } && Set(w.list.map(\.id)).count == w.list.count
            if !ok { check(false, "Ablauf kaputt in Runde \(round): \(w.list.map(\.id)) \(w.logs.map(\.sets.count)) \(w.doses.map(\.sets)) Index \(w.index)"); break }
        }
        _ = w.outcomes(pain: ["bench", "dips"]); _ = w.session(pain: [])
    }
    check(true, "Zufallslauf überstanden")
}
