import Foundation

func testSkill() {
    let day = Day(2026, 12, 31), goal = Day(2027, 8, 2)
    var s = SkillState(start: day)
    // Jede Übung hat eine Figur und einen vollständigen Text
    for t in Track.allCases {
        for m in Skill.moves(t) {
            check(Figure.all[m.id] != nil, "Figur für \(m.id)")
            check(m.steps.count == 3 && !m.setup.isEmpty && !m.mistake.isEmpty && m.sets > 1 && m.goal > 0, "Text für \(m.id)")
        }
        let d = Skill.moves(t).indices.map { Skill.due(s, t, $0, goal: goal) }
        check(zip(d, d.dropFirst()).allSatisfy { $0 < $1 } && d[0] > day && d.last! == goal - 14, "Zeitplan \(t.title): \(d.map(\.iso))")
    }
    check(Set(Track.allCases.flatMap { Skill.moves($0).map(\.id) }).count == 17, "Keine Übung doppelt")

    // Jeden Tag Handstand, Drücken nie am Brusttag und nie zwei Tage hintereinander
    check(Skill.today(s, on: day, focus: .push, light: false).moves.map(\.track) == [.stand, .lever], "Brusttag: Hebel")
    check(Skill.today(s, on: day, focus: .pull, light: false).moves.map(\.track) == [.stand, .press], "Rückentag: Drücken")
    check(Skill.today(s, on: day, focus: nil, light: true).moves.map(\.track) == [.stand, .lever], "Leichte Woche")
    var presses: [Day] = []
    for i in 0..<60 {
        let d = day + i, f: Focus? = i % 7 == 3 ? nil : i % 2 == 0 ? .push : .pull, t = Skill.today(s, on: d, focus: f, light: false)
        check(t.moves.first?.track == .stand && t.moves.count == 2, "Handstand jeden Tag")
        check((6...20).contains(Skill.minutes(t)), "Kurz: \(Skill.minutes(t)) Minuten")
        if t.moves[1].track == .press { presses.append(d); check(f != .push, "Nicht am Brusttag") }
        // Knapp daneben, damit die Stufen bleiben
        _ = Skill.finish(Dictionary(uniqueKeysWithValues: t.moves.map { ($0.move.id, Array(repeating: max(1, $0.move.goal - 1), count: $0.move.sets)) }), on: d, in: &s)
    }
    check(zip(presses, presses.dropFirst()).allSatisfy { $1 - $0 >= 2 } && presses.count > 15, "Drücken mit Pause: \(presses.count)")
    check(Track.allCases.allSatisfy { Skill.level(s, $0) == 0 }, "Unter dem Ziel bleibt die Stufe")
    check(Skill.streak(s, on: day + 59) == 60 && Skill.streak(s, on: day + 60) == 60 && Skill.streak(s, on: day + 61) == 0, "Serie")

    // Zwei Tage geschafft heißt nächste Stufe, zweimal am selben Tag nicht
    s = SkillState(start: day)
    let m = Skill.current(s, .stand), full = [m.id: Array(repeating: m.goal, count: m.sets)]
    check(Skill.finish(full, on: day, in: &s) == [.almost(.stand)], "Erstes Mal")
    check(Skill.finish(full, on: day, in: &s) == [.keep(.stand)] && s.log.count == 1 && s.log[0].sets[m.id]?.count == 2 * m.sets, "Am selben Tag zählt es nicht doppelt")
    check(Skill.finish([m.id: [m.goal]], on: day + 1, in: &s) == [.keep(.stand)], "Ein Satz reicht nicht")
    check(Skill.finish(full, on: day + 2, in: &s) == [.up(.stand, Skill.moves(.stand)[1])] && Skill.level(s, .stand) == 1, "Nächste Stufe")
    check(Skill.finish([:], on: day + 3, in: &s).isEmpty && !Skill.done(s, on: day + 3), "Nichts gemacht, nichts eingetragen")
    check(Skill.best(s, m.id) == m.goal && Skill.best(s, "pike") == nil, "Bestwert")

    // Ganz oben ist Schluss
    Skill.set(.lever, 99, in: &s)
    let last = Skill.current(s, .lever), all = [last.id: Array(repeating: last.goal, count: last.sets)]
    _ = Skill.finish(all, on: day + 4, in: &s)
    check(!Skill.finished(s, .lever) && Skill.finish(all, on: day + 5, in: &s) == [.goal(.lever)] && Skill.finished(s, .lever), "Ziel erreicht")

    // Zwickt: drei Tage Pause, dann leichter
    Skill.set(.press, 2, in: &s)
    Skill.hurt(on: day, in: &s)
    check(Skill.resting(s, day) && Skill.resting(s, day + 2) && !Skill.resting(s, day + 3) && Skill.level(s, .press) == 1, "Pause")
    Skill.set(.press, 0, in: &s); Skill.hurt(on: day, in: &s)
    check(Skill.level(s, .press) == 0, "Nie unter die erste")

    // Speichern, und alte Daten ohne das Feld
    var d = AppData(startDay: day)
    check((try? JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(d)))?.skill == nil, "Alte Daten gehen auf")
    d.skill = s
    check((try? JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(d)))?.skill == s, "Bleibt gespeichert")
}
