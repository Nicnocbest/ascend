import Foundation

/// Mod Cut: Tage, Etappen, Worte, Friseur und die Zeichnung
func testHair() {
    func plan(_ last: Day, _ goal: Day, _ today: Day, _ change: (inout Settings) -> Void = { _ in }) -> ModCut {
        var s = Settings()
        s.lastCut = last; s.modCut = goal
        change(&s)
        return ModCut(s, today: today)
    }
    let last = Day(2026, 12, 9), goal = Day(2027, 2, 10), xmas = Day(2026, 12, 24)

    // Tage und Zentimeter
    let now = ModCut(Settings(), today: xmas)
    check(now.last == last && now.goal == goal && now.left == 48 && now.span == 63 && now.phase == .growing, "Vorgabe: noch 48 Tage")
    check(ModCut.days(ModCut.need) == now.span, "Die Vorgabe passt genau zum Wachstum: \(ModCut.days(ModCut.need))")
    check(near(now.grown(xmas), 0.555, 1e-9) && near(now.grow, 2.331, 1e-9) && now.grown(last - 3) == 0, "Gewachsen")
    check(now.share(last) == 0 && now.share(goal) == 1 && now.share(goal + 9) == 1 && now.share(last - 9) == 0, "Anteil bleibt zwischen 0 und 1")
    for i in 0...now.span { check(now.day(now.share(last + i)) == last + i, "Tag \(i) hin und zurück") }

    // Etappen mit Datum
    check(now.stages.map(\.kind) == [.neck, .ear, .book, .cut], "Vier Etappen: \(now.stages.map(\.kind))")
    check(now.stages.map(\.day) == [Day(2027, 1, 6), Day(2027, 1, 22), Day(2027, 1, 27), goal], "Tage der Etappen: \(now.stages.map(\.day))")
    check(now.next?.kind == .neck && now.stages.allSatisfy { !$0.done }, "Am Anfang ist der Nacken dran")
    check(now.passed(last) == 0 && now.passed(Day(2027, 1, 6)) == 1 && now.passed(goal) == 4, "Etappen beim Wischen")
    let later = plan(last, goal, Day(2027, 1, 25)) { $0.neckCut = Day(2027, 1, 7) }
    check(later.stages.map(\.done) == [true, true, false, false] && later.next?.kind == .book, "Nacken und Ohr erledigt")
    check(plan(last, goal, Day(2027, 1, 25)).next?.kind == .neck, "Was du noch nicht abgehakt hast, bleibt dran")
    let late = plan(last, goal, Day(2027, 1, 28))
    check(late.stages.map(\.kind) == [.ear, .book, .cut] && late.next?.kind == .book, "Ist der Termin dran, ist der Nacken vorbei")
    check(plan(last, goal, goal + 1).stages.map(\.kind) == [.ear, .cut] && plan(last, goal, goal + 1).next?.kind == .cut, "Am Ziel zählt nur noch der Schnitt")
    check(plan(last, goal, goal + 1) { $0.neckCut = last + 30; $0.cutBooked = goal - 9 }.stages.map(\.done) == [true, true, true, false], "Gemachtes bleibt stehen")
    check(later.stages.first?.when == Day(2027, 1, 7) && later.stages.first?.day == Day(2027, 1, 6), "Beim Haken steht der Tag, an dem es wirklich war")
    check(plan(last, goal, xmas) { $0.neckCut = last - 1; $0.cutBooked = last - 20; $0.modDone = last - 40 } == now, "Haken von vor dem letzten Schnitt zählen nicht")
    for span in [1, 2, 10, 20, 30, 45, 63, 90, 150, 400] {
        for k in [0, span / 2, span, span + 30] {
            let p = plan(last, last + span, last + k), s = p.stages
            check(s.last?.kind == .cut && s.last?.day == p.goal && zip(s, s.dropFirst()).allSatisfy { $0.day <= $1.day }, "Reihenfolge bei \(span) Tagen")
            check(s.allSatisfy { $0.day > last && $0.day <= p.goal } && Set(s.map(\.id)).count == s.count && s.count >= (k >= span ? 1 : 2), "Alle zwischen Schnitt und Ziel bei \(span)")
            check((1.2...3.6).contains(p.grow) && p.phase == (k >= span ? .ready : .growing), "Zeichnung und Stand bei \(span), \(k)")
        }
    }

    // Falsch eingestellt oder ein Tag in der Zukunft
    for wrong in [last, last - 1, last - 300] {
        let p = plan(last, wrong, xmas)
        check(p.guessed && p.goal == goal && p.left == 48, "Ziel vor dem letzten Schnitt wird gerechnet")
    }
    let soon = plan(xmas + 3, goal, xmas)
    check(soon.share(xmas) == 0 && soon.grown(xmas) == 0 && soon.phase == .growing, "Letzter Schnitt in der Zukunft")

    // Beim Friseur
    var s = Settings()
    ModCut.visit(.tidy, &s, today: Day(2027, 1, 8))
    check(s.neckCut == Day(2027, 1, 8) && s.lastCut == last && s.modCut == goal, "Nur Nacken: sonst bleibt alles")
    s.cutBooked = Day(2027, 1, 9)
    ModCut.visit(.shorter, &s, today: Day(2027, 1, 10))
    check(s.lastCut == Day(2027, 1, 10) && s.modCut == Day(2027, 3, 14) && s.neckCut == nil && s.cutBooked == nil, "Alles kürzer: 63 Tage von vorn, \(s.modCut)")
    s.modCut = s.lastCut + 90
    ModCut.visit(.shorter, &s, today: Day(2027, 2, 1))
    check(s.modCut - s.lastCut == 90, "Wer sich mehr Zeit gegeben hat, behält sie")
    s.modCut = s.lastCut - 4
    ModCut.visit(.shorter, &s, today: Day(2027, 2, 2))
    check(s.modCut - s.lastCut == 63, "Nach einem falschen Ziel wieder richtig")
    ModCut.visit(.mod, &s, today: s.modCut + 2)
    let cut = ModCut(s, today: s.modCut + 5)
    check(cut.phase == .cut && cut.next == nil && cut.words.contains("Geschnitten am"), "Mod Cut geschnitten")
    check(!now.close && plan(last, goal, goal - 21).close && plan(last, goal, goal + 40).close && !cut.close, "Mod Cut steht erst kurz vorher zur Wahl")

    // Worte: kurz, ohne Ausrufe und Striche, immer mit „etwa“
    var all: [String] = []
    for i in -2...80 {
        for tick in [false, true] {
            let p = plan(last, goal, last + i) { if tick { $0.neckCut = last + max(0, i); $0.cutBooked = last + max(0, i) } }
            all.append(p.words)
            for k in stride(from: 0, through: p.span, by: 7) { all.append(p.words(on: last + k)) }
        }
    }
    all += cut.stages.map(\.title) + [cut.words]
    check(all.allSatisfy { !$0.isEmpty && $0.count <= 125 && !$0.contains("!") && !$0.contains("–") && !$0.contains("—") && !$0.contains("  ") }, "Texte: \(all.max { $0.count < $1.count } ?? "")")
    check(all.filter { $0.contains("cm") }.allSatisfy { $0.contains("twa ") }, "Zentimeter sind geschätzt")
    check(now.words == "Etwa 0,6\u{00A0}cm nachgewachsen. Lass gerade nichts schneiden, auch nicht an den Seiten.", "Heute: \(now.words)")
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
            check(s.length(1, grow: g) == s.full && s.length(0, grow: g) >= 0.45 && s.length(0, grow: g) <= max(0.45, s.full - g) + 1e-9, "Am Ziel voll, am Anfang kurz")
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
