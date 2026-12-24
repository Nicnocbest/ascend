import Foundation

/// Aufwärmen: Folge, Dauer, leichte Sätze, Uhr und die neuen Figuren
func testWarmup() {
    MainActor.assumeIsolated { warmupAll() }
}

@MainActor private func warmupAll() {
    let day = Day(2026, 12, 28)
    func steps(_ d: AppData, _ f: Focus, _ p: Place) -> [Warmup.Step] {
        let w = Workout(d, day: day, focus: f, place: p)
        return Warmup.steps(d, f, list: w.list, doses: w.doses)
    }
    var calm = AppData(startDay: day)
    calm.states["bench"] = ExerciseState(load: 18.75, target: 8)
    let fresh = AppData(startDay: day)
    check(!Warmup.sore(calm) && Warmup.sore(fresh), "Am Anfang gilt die Schulter als gereizt, nach zwei ruhigen Trainings nicht")

    // Nur bei Papa nicht möglich: Stange an der Wand, Bank, Kettlebell
    let atDad = ["circles", "squeeze", "scapPush", "rotate", "wall", "catCow", "hang", "scapPull", "kneePush", "rowFree"]
    for d in [calm, fresh] { for f in Focus.allCases { for p in Place.allCases {
        let s = steps(d, f, p), moves = s.filter { $0.seconds > 0 }, sets = s.filter { $0.seconds == 0 }
        let time = moves.reduce(0) { $0 + $1.seconds }, what = "\(f) \(p) \(Warmup.sore(d) ? "gereizt" : "ruhig")"
        check((4...6).contains(moves.count) && moves.allSatisfy { (30...40).contains($0.seconds) }, "Vier bis sechs Bewegungen: \(what) \(moves.map(\.id))")
        check((150...200).contains(time), "Etwa drei Minuten: \(what) \(time)")
        check(Set(s.map(\.id)).count == s.count && s.allSatisfy { Figure.all[$0.figure] != nil && !$0.name.isEmpty && $0.text.count <= 80 }, "Jede hat eine Figur und einen kurzen Satz: \(what)")
        check(moves.allSatisfy { atDad.contains($0.id) }, "Nur Bewegungen, die überall gehen: \(what)")
        if p == .dad { check(sets.isEmpty && (moves.last?.id == (f == .push ? "kneePush" : "rowFree")), "Bei Papa ohne Stange: \(what)") }
        if p == .home { check(sets.count == 2 && s.suffix(2) == sets[...], "Zuhause zwei leichte Sätze am Ende: \(what)") }
    } } }
    check(steps(calm, .push, .home).filter { $0.seconds > 0 }.map(\.id) == ["circles", "squeeze", "scapPush", "rotate"], "Brusttag")
    check(steps(fresh, .push, .home).contains { $0.id == "wall" } && !steps(calm, .push, .home).contains { $0.id == "wall" }, "Gereizt kommt eine Schulterbewegung dazu")
    var back = calm
    back.states["triceps"] = ExerciseState(load: 0, target: 10, hold: 2)
    check(steps(back, .pull, .home).contains { $0.id == "rotate" } && !steps(calm, .pull, .home).contains { $0.id == "rotate" }, "Auch am Rückentag")

    // Leichte Sätze
    let bench = steps(calm, .push, .home).suffix(2)
    check(bench.map(\.load) == ["Leere Stange", "10\u{00A0}kg pro Seite"] && bench.map(\.reps) == [10, 5], "Bankdrücken mit 18,75: \(bench.map(\.load))")
    check(bench.map(\.figure) == ["benchBar", "bench"] && bench.first?.name == "Bankdrücken", "Figur zum Satz")
    let row = steps(calm, .pull, .home).suffix(2)
    check(row.map(\.load) == ["Leere Stange", "7,5\u{00A0}kg pro Seite"] && row.first?.name == "Langhantelrudern", "Rudern mit 12,5: \(row.map(\.load))")
    let e = [Library.get("bench")]
    func dose(_ kg: Double) -> [Dose] { [Dose(sets: 3, load: kg)] }
    check(Warmup.feeders(e, dose(3.75)).isEmpty && Warmup.feeders(e, dose(7.5)).count == 1 && Warmup.feeders(e, dose(10)).count == 2, "Nur wenn es sich lohnt")
    for kg in stride(from: 10.0, through: 33.75, by: 1.25) {
        let s = Warmup.feeders(e, dose(kg)), half = Double(s[1].load.prefix { $0 != "\u{00A0}" }.replacingOccurrences(of: ",", with: ".")) ?? 0
        check(half > 0 && half <= kg * 0.6 && Progression.plates(half) != nil, "Leichter Satz bei \(kg): \(half)")
    }
    check(Warmup.feeders([Library.get("pushUp"), Library.get("curl")], [Dose(sets: 3, load: 0), Dose(sets: 2, load: 12.5)]).isEmpty, "Ohne schwere Stange nichts")
    var swapped = calm
    swapped.swaps["bench"] = "pushUp"
    check(steps(swapped, .push, .home).last?.id == "kneePush", "Bankdrücken getauscht: leichte Liegestütze")

    // Dreimal übersprungen
    var d = calm
    for i in 1...4 { Warmup.note(&d, done: false); check(Warmup.quiet(d) == (i >= 3), "Übersprungen \(i)") }
    Warmup.note(&d, done: true)
    check(d.settings.warmSkips == nil && !Warmup.quiet(d), "Einmal mitgemacht zählt von vorn")

    // Uhr
    let t = Date(timeIntervalSinceReferenceDate: 1000)
    var c = Countdown(36, now: t)
    check(c.left(t) == 36 && c.passed(t + 10) == 10 && c.left(t + 50) == 0, "Läuft herunter")
    c.pause(t + 10); c.pause(t + 20)
    check(c.paused && c.left(t + 100) == 26, "Angehalten bleibt stehen")
    c.resume(t + 100); c.resume(t + 101)
    check(!c.paused && c.passed(t + 105) == 15, "Weiter an derselben Stelle")

    // Figuren: feste Längen, nichts springt, nichts taucht in den Boden, nichts schwebt
    for id in atDad + ["benchBar", "rowBar", "floorPressBar"] {
        let f = Figure.of(id)
        let flat = id == "rotate"
        var last: Figure.Bones?
        var jump = 0.0, low = 0.0
        for k in 0...600 {
            let b = f.bones(at: f.duration * Double(k) / 600)
            if !flat {
                check(abs((b.elbow - b.shoulder).length - 17) < 0.6 && abs((b.hand - b.elbow).length - 16) < 1.3, "Armlänge \(id) \(k) \((b.hand - b.elbow).length)")
                check(abs((b.knee - b.hip).length - 24) < 0.6 && abs((b.foot - b.knee).length - 24) < 1.6, "Beinlänge \(id) \(k) \((b.foot - b.knee).length)")
            } else {
                check((b.hand - b.elbow).length <= 16.1 && abs((b.elbow - b.shoulder).length - 17) < 0.6, "Verkürzt, aber nie länger \(k)")
            }
            check(abs((b.hip - b.spine).length - Figure.torso) < 4.5, "Rumpflänge \(id) \(k) \((b.hip - b.spine).length)")
            let all = [b.head, b.hand, b.foot, b.elbow, b.knee, b.hip, b.spine] + [b.hand2, b.foot2].compactMap { $0 }
            check(all.allSatisfy { $0.x > -1 && $0.x < 121 && $0.y > -3 && $0.y < 126 }, "Im Bild \(id) \(k)")
            low = max(low, max(b.foot.y, b.knee.y, b.hand.y, b.head.y + Figure.headRadius))
            if let l = last { jump = max(jump, (b.hand - l.hand).length, (b.head - l.head).length, (b.foot - l.foot).length, (b.elbow - l.elbow).length) }
            last = b
        }
        check(jump < 1.6, "Ruckfrei \(id): \(jump)")
        if !f.props.contains(where: { if case .bar = $0 { return true }; return false }) { check(low > 108 && low < 114, "Steht auf dem Boden \(id): \(low)") }
    }
}
