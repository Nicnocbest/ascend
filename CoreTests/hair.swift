import Foundation

/// Haarziel: Tage, Zeitplan, Worte, Friseur, Waschtag und die Zeichnung
func testHair() {
    func plan(_ last: Day, _ goal: Day, _ today: Day, _ change: (inout Settings) -> Void = { _ in }) -> ModCut {
        var s = Settings()
        s.lastCut = last; s.hairGoal = goal
        change(&s)
        return ModCut(s, today: today)
    }
    let last = Day(2026, 12, 9), start = Day(2026, 12, 27), goal = Day(2027, 3, 31)

    // Name und Beschreibung, so wie bestellt
    check(ModCut.name == "Mittellanger Stufenschnitt, wellig" && ModCut.lines.replacingOccurrences(of: "\n", with: " ") == ModCut.name, "Name")
    check(ModCut.look == "Oben mittellang mit viel Textur, Pony in lockeren Strähnen, Seiten bis oben ans Ohr, Nacken etwas länger, kein Fade.", "Beschreibung")
    check(ModCut.card.map(\.0) == ["Oben", "Pony", "Seiten", "Nacken"], "Karte für den Friseur")
    check(ModCut.often == "2- bis 3-mal pro Woche", "Wie oft")
    check(ModCut.wash.map { [$0.what, $0.how].compactMap { $0 }.joined(separator: ", ").replacingOccurrences(of: Num.gap, with: " ") } == [
        "Conditioner, Nass durchkämmen", "Mit T-Shirt andrücken, Nicht kneten", "Hitzeschutz, 3 bis 5 Sprüher Sea Salt Spray",
        "Strähnen beim Föhnen leicht langziehen", "Pony nach vorne, Seiten nach unten, Ganz trocken föhnen", "Erbsengroß matte Paste",
    ], "Sechs Schritte am Waschtag")

    // Tage und Zentimeter
    let now = ModCut(Settings(), today: start)
    check(now.last == last && now.start == start && now.goal == goal && now.left == 94 && now.span == 112 && now.phase == .growing && !now.guessed, "Vorgabe: noch 94 Tage")
    check(ModCut.least == 94, "So lang ist der Zeitplan")
    check(near(now.grown(start), 0.666, 1e-9) && near(now.grow, 2.3, 1e-9) && now.grown(last - 3) == 0, "Gewachsen")
    check(now.share(last) == 0 && now.share(goal) == 1 && now.share(goal + 9) == 1 && now.share(last - 9) == 0, "Anteil bleibt zwischen 0 und 1")
    for i in 0...now.span { check(now.day(now.share(last + i)) == last + i, "Tag \(i) hin und zurück") }

    // Der Zeitplan
    check(now.stages.map(\.kind) == [.tidy, .flat, .ears, .cut], "Vier Etappen: \(now.stages.map(\.kind))")
    check(now.stages.map(\.day) == [start, Day(2027, 1, 31), Day(2027, 2, 28), goal], "Tage der Etappen: \(now.stages.map(\.day))")
    check(now.stages.map(\.label) == ["27. Dezember", "Ende Januar", "Ende Februar", "Ende März"], "So steht es da: \(now.stages.map(\.label))")
    check(now.stages.map { [$0.title, $0.note].compactMap { $0 }.joined(separator: ", ").replacingOccurrences(of: Num.gap, with: " ") } == [
        "Nur Konturen sauber machen, Seiten und Nacken wachsen lassen", "Seiten flach föhnen, Nichts kürzen", "Prüfen, ob die Seiten ans Ohr reichen", "Friseur, Stufen und Textur rein, kein Fade",
    ], "Texte im Zeitplan")
    check(now.next?.kind == .tidy && now.stages.allSatisfy { !$0.done } && now.stages.map(\.yours) == [true, true, true, false], "Am Anfang sind die Konturen dran, drei hakst du ab")
    check(now.passed(last) == 0 && now.passed(start) == 1 && now.passed(Day(2027, 1, 31)) == 2 && now.passed(goal) == 4, "Etappen beim Wischen")
    // Ist das Nächste dran, hat sich das davor erledigt
    for (day, next, done) in [(Day(2027, 1, 30), ModCut.Stage.Kind.tidy, 0), (Day(2027, 1, 31), .flat, 1), (Day(2027, 2, 27), .flat, 1), (Day(2027, 2, 28), .ears, 2), (goal - 1, .ears, 2), (goal, .cut, 3), (goal + 20, .cut, 3)] {
        let p = plan(last, goal, day)
        check(p.next?.kind == next && p.stages.filter(\.done).count == done && p.stages.filter(\.yours).count == 3 - done, "Am \(day) ist \(next) dran")
    }
    // Haken
    let ticked = plan(last, goal, Day(2027, 1, 12)) { $0.neckCut = Day(2027, 1, 7) }
    check(ticked.next?.kind == .flat && ticked.stages[0].done && ticked.stages[0].yours && ticked.stages[0].label == "7.1." && ticked.stages[0].day == start, "Beim Haken steht der Tag, an dem es wirklich war")
    let all3 = plan(last, goal, Day(2027, 3, 2)) { $0.neckCut = start; $0.sidesFlat = Day(2027, 1, 31); $0.earsChecked = Day(2027, 3, 1) }
    check(all3.next?.kind == .cut && all3.stages.map(\.label) == ["27.12.", "Ende Januar", "1.3.", "Ende März"], "Alles abgehakt: \(all3.stages.map(\.label))")
    check(plan(last, goal, start) { $0.neckCut = start - 1; $0.sidesFlat = last; $0.cutBooked = last + 5; $0.modDone = last - 40 } == now, "Haken aus der Zeit davor zählen nicht")
    // Anderes Ziel, neuer Schnitt: Die Tage dazwischen rücken mit
    check(plan(last, Day(2027, 4, 30), start).stages.map(\.day) == [start, Day(2027, 2, 11), Day(2027, 3, 20), Day(2027, 4, 30)], "Ziel einen Monat später: \(plan(last, Day(2027, 4, 30), start).stages.map(\.day))")
    check(plan(last, start - 3, start).stages.map(\.kind) == [.cut] && plan(last, start - 3, start).phase == .ready, "Ziel vor dem Zeitplan: nur noch der Schnitt")
    for from in [last, start + 10] { for span in [1, 2, 3, 10, 20, 30, 45, 63, 94, 112, 150, 400] {
        for k in [0, span / 2, span, span + 30] {
            let p = plan(from, from + span, from + k), s = p.stages
            check(s.last?.kind == .cut && s.last?.day == p.goal && zip(s, s.dropFirst()).allSatisfy { $0.day <= $1.day }, "Reihenfolge bei \(span) Tagen")
            check(s.allSatisfy { $0.day >= min(p.start, p.goal) && $0.day <= p.goal } && Set(s.map(\.id)).count == s.count && (p.goal <= p.start || s.count >= 2), "Alle im Zeitplan bei \(span)")
            check((1.2...2.3).contains(p.grow) && p.phase == (k >= span ? .ready : .growing), "Zeichnung und Stand bei \(span), \(k)")
            check(s.last?.done == false && zip(s, s.dropFirst()).allSatisfy { $0.done || !$1.done }, "Ohne Haken wird der Reihe nach fertig bei \(span), \(k)")
        }
    } }

    // Falsch eingestellt oder ein Tag in der Zukunft
    for wrong in [last, last - 1, last - 300] {
        let p = plan(last, wrong, start)
        check(p.guessed && p.goal == last + 94 && p.left == 76, "Ziel vor dem letzten Schnitt wird gerechnet")
    }
    let soon = plan(start + 3, goal, start)
    check(soon.share(start) == 0 && soon.grown(start) == 0 && soon.phase == .growing && soon.stages[0].day == start + 3, "Letzter Schnitt in der Zukunft")

    // Beim Friseur
    var s = Settings()
    ModCut.visit(.tidy, &s, today: Day(2027, 1, 8))
    check(s.neckCut == Day(2027, 1, 8) && s.lastCut == last && s.hairGoal == goal && s.cutGoal == nil, "Nur Konturen: sonst bleibt alles")
    (s.sidesFlat, s.earsChecked) = (Day(2027, 2, 1), Day(2027, 3, 1))
    ModCut.visit(.shorter, &s, today: Day(2027, 3, 5))
    check(s.lastCut == Day(2027, 3, 5) && s.hairGoal == Day(2027, 6, 25) && s.neckCut == nil && s.sidesFlat == nil && s.earsChecked == nil, "Alles kürzer: 112 Tage von vorn, \(s.hairGoal)")
    let again = ModCut(s, today: Day(2027, 3, 5))
    check(again.stages.map(\.day) == [Day(2027, 3, 5), Day(2027, 4, 16), Day(2027, 5, 19), Day(2027, 6, 25)] && again.next?.kind == .tidy, "Zeitplan von vorn: \(again.stages.map(\.day))")
    check(s.modCut == Day(2027, 2, 10), "Das frühere Ziel bleibt gespeichert")
    s.hairGoal = s.lastCut + 150
    ModCut.visit(.shorter, &s, today: Day(2027, 4, 1))
    check(s.hairGoal - s.lastCut == 150, "Wer sich mehr Zeit gegeben hat, behält sie")
    s.hairGoal = s.lastCut - 4
    ModCut.visit(.shorter, &s, today: Day(2027, 4, 2))
    check(s.hairGoal - s.lastCut == 94, "Nach einem falschen Ziel wieder richtig")
    ModCut.visit(.mod, &s, today: s.hairGoal + 2)
    let cut = ModCut(s, today: s.hairGoal + 5)
    check(cut.phase == .cut && cut.next == nil && cut.words.contains("Geschnitten am"), "Geschnitten")
    check(!now.close && plan(last, goal, goal - 21).close && plan(last, goal, goal + 40).close && !cut.close, "Der fertige Schnitt steht erst kurz vorher zur Wahl")

    // Worte: kurz, ohne Ausrufe und Striche, immer mit „etwa“
    var all: [String] = []
    for i in -2...130 {
        for tick in [false, true] {
            let day = last + i
            let p = plan(last, goal, day) { if tick { ($0.neckCut, $0.sidesFlat, $0.earsChecked) = (day, day, day) } }
            all.append(p.words)
            for k in stride(from: 0, through: p.span, by: 7) { all.append(p.words(on: last + k)) }
        }
    }
    all += now.stages.flatMap { [$0.title, $0.note ?? $0.title] } + [cut.words, now.words(on: goal)]
    check(all.allSatisfy { !$0.isEmpty && $0.count <= 125 && !$0.contains("!") && !$0.contains("–") && !$0.contains("—") && !$0.contains("  ") && !$0.contains("Mod") }, "Texte: \(all.max { $0.count < $1.count } ?? "")")
    check(all.filter { $0.contains("cm") }.allSatisfy { $0.contains("twa ") }, "Zentimeter sind geschätzt")
    check(now.words == "Etwa 0,7\u{00A0}cm nachgewachsen. Stehen die Seiten ab, ist das normal und geht vorbei.", "Heute: \(now.words)")
    check(plan(last, goal, Day(2027, 2, 3)).words.hasSuffix("hilft Föhnen mehr als Schneiden.") && plan(last, goal, Day(2027, 3, 1)).words.hasSuffix("ob sie bis ans Ohr reichen."), "Ab Ende Januar und Ende Februar")
    check(all3.words.hasSuffix("Bis zum Friseur bleibt jetzt alles dran.") && plan(last, goal, goal - 14).words.hasSuffix("Termin für die Tage ab dem 31. März."), "Vor dem Schnitt")
    check(now.words(on: goal) == "Am 31. März reicht die Länge für den mittellangen, welligen Stufenschnitt.", "Am Ziel: \(now.words(on: goal))")
    check(plan(last, goal, last).words.hasPrefix("Frisch geschnitten") && plan(last, goal, goal).words.contains("zeig die Karte"), "Anfang und Ziel")

    drawing()
}

/// Die Haare müssen am Ziel den Umriss füllen und dürfen nie wild werden
private func drawing() {
    let hair = Hair.strands
    check(hair.count > 900 && hair.count < 1050, "Strähnen \(hair.count)")
    check(hair.allSatisfy { $0.full >= 0.8 && $0.full < 8.2 && $0.skin.count == 34 && $0.lift.count == 34 }, "Längen")
    for s in hair {
        for g in [1.2, 2.3, 3.6] {
            check(near(s.length(1, grow: g), s.full, 1e-9) && s.length(0, grow: g) >= 0.45 && s.length(0, grow: g) <= max(0.45, s.full - g) + 1e-9, "Am Ziel voll, am Anfang kurz")
            check(s.length(0.3, grow: g) <= s.length(0.7, grow: g), "Wächst nur")
        }
    }
    func mean(_ t: Double, _ pick: (Strand) -> Bool) -> Double { let l = hair.filter(pick).map { $0.length(t, grow: 2.3) }; return l.reduce(0, +) / Double(max(1, l.count)) }
    let sides: (Strand) -> Bool = { $0.skin[0].y > -6 && $0.skin[0].x > -3 }, above: (Strand) -> Bool = { $0.skin[0].y < -11 }
    check(mean(0, sides) < 1.5 && mean(0, above) > 3.4, "Frisch geschnitten sind die Seiten kürzer als oben: \(Num.de(mean(0, sides), 1)) und \(Num.de(mean(0, above), 1))")

    // Umriss: in jede Richtung, vom Pony über den Scheitel bis in den Nacken
    func reach(_ t: Double) -> [Int: Double] {
        var out: [Int: Double] = [:]
        for f in HairView.side.paint(t, grow: 2.3).floors {
            for s in f.inks { for p in s.points {
                let d = p - Head.middle, a = Int((atan2(d.y, d.x) * 180 / .pi / 10).rounded())
                out[a] = max(out[a] ?? 0, d.length)
            } }
        }
        return out
    }
    var aim: [Int: [Double]] = [:]
    for p in Head.goal { let d = p - Head.middle; aim[Int((atan2(d.y, d.x) * 180 / .pi / 10).rounded()), default: []].append(d.length) }
    let full = reach(1), short = reach(0)
    for (a, l) in aim where a != 12 { // ganz unten im Nacken endet der Umriss
        let m = l.reduce(0, +) / Double(l.count), f = full[a] ?? 0
        check(f > m * 0.94 && f < m * 1.08, "Am Ziel gefüllt bei \(a * 10)°: \(Num.de(f)) von \(Num.de(m))")
        check((short[a] ?? 0) < f + 0.05, "Am Anfang kleiner bei \(a * 10)°")
    }

    // Jede Länge lässt sich zeichnen
    for t in [0, 0.1, 0.5, 0.9, 1] { for g in [1.2, 2.3, 3.6] {
        let p = HairView.side.paint(t, grow: g), all = p.floors.flatMap { $0.inks + [$0.gap] } + [p.glow, p.mass]
        check(all.allSatisfy { ($0.ends.last ?? 0) == $0.points.count && $0.points.allSatisfy { $0.x.isFinite && $0.y.isFinite && abs($0.x) < 16 && abs($0.y) < 18 } }, "Punkte bei \(t), \(g)")
        check(p.floors.count == HairView.floors && p.floors.allSatisfy { !$0.gap.ends.isEmpty }, "Alle Ebenen bei \(t), \(g)")
    } }
    check(HairView.side.paint(0, grow: 2.3).glow.ends.isEmpty && !HairView.side.paint(0.3, grow: 2.3).glow.ends.isEmpty, "Es leuchtet nur, was gewachsen ist")
    check(HairView.side.paint(1, grow: 2.3, warm: false).glow.ends.isEmpty, "Nach dem Schnitt leuchtet nichts")
    let gray = HairView.color(HairView.grays * (HairView.warms + 1)), warm = HairView.color(HairView.grays * (HairView.warms + 1) + HairView.warms)
    check(gray == (1, 1, 1) && near(warm.r, 254 / 255, 1e-9) && near(warm.g, 195 / 255, 1e-9) && near(warm.b, 148 / 255, 1e-9), "Weiß bis Pfirsich")
    check(Head.profile.count > 25 && Head.profile.allSatisfy { $0.shape.count > 4 && $0.shape.allSatisfy { $0.x.isFinite && $0.y.isFinite } }, "Linien im Gesicht")
}
