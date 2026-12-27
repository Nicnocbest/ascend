import Foundation

/// Höhenmeter, Berge, Serien, Kraft, Abzeichen und was gefeiert wird
@MainActor
func testLevel() {
    let start = Day(2026, 12, 23), goal = Day(2027, 8, 2)

    /// Spielt die Tage durch, so wie die App plant und steigert. rate: so viel klappt, genau so viel, nur die Reihenfolge ist Zufall.
    /// whole: An schlechten Tagen klappt gar nichts, sonst fehlt mal dies und mal das.
    func play(_ count: Int, rate: Double, whole: Bool = false, seed: UInt64 = 1, dad: Bool = true, each: (AppData, Day) -> Void = { _, _ in }) -> AppData {
        var g = Rng(s: seed), d = AppData(startDay: start), decks: [Int: [Bool]] = [:]
        d.care = Care(from: start)
        /// Zieht aus einem Stapel, in dem genau der richtige Anteil steckt
        func draw(_ k: Int) -> Bool {
            if decks[k, default: []].isEmpty { decks[k] = (0..<20).map { Double($0) < rate * 20 }.shuffled(using: &g) }
            return decks[k]!.removeLast()
        }
        for i in 0..<count {
            let day = start + i, good = draw(0)
            var kind = 0
            func hit() -> Bool { kind += 1; return whole ? good : draw(kind) }
            // Jedes zweite Wochenende bei Papa, mit anderen Übungen
            if dad, [4, 5].contains(day.weekday), day.index / 7 % 2 == 0 { d.placeFor[day.iso] = .dad }
            d.health[day.iso] = HealthDay(sleep: hit() ? 8.3 : 6.9)
            if hit() { d.faces.append(FaceEntry(day: day, angle: .front, guided: true, file: "")) }
            var c = DayChecks(creatine: hit())
            if hit() { c.care = [.morning] }
            d.checks[day.iso] = c
            if hit() { Posture.add(PostureDay(good: 1700, bent: 200), on: day, to: &d) }
            let p = Planner.plan(d, on: day, today: day)
            kind = 9
            if let f = p.focus, hit() {
                let list = Planner.exercises(d, f, p.place), doses = Dosing.doses(d, list, form: .normal, phase: Block.phase(d, on: day))
                var logs: [ExerciseLog] = []
                for (e, q) in zip(list, doses) {
                    let s = d.state(e.id), ok = Double.random(in: 0..<1, using: &g) < 0.8
                    var l = ExerciseLog(id: e.id, target: s.target, sets: (0..<q.sets).map { SetLog(reps: ok ? s.target : max(e.lo, s.target - $0), load: q.load, level: s.level) })
                    if q.light { l.light = true }
                    if q.sets != e.sets { l.planned = q.sets }
                    logs.append(l)
                    d.states[e.id] = Progression.next(e, s, l).state
                }
                d.sessions.append(Session(day: day, focus: f, place: p.place, minutes: 40, logs: logs, light: doses.contains(where: \.light) ? true : nil))
            }
            if Ascent.full(d, day) { d.checks[day.iso]?.star = true }
            each(d, day)
        }
        return d
    }

    // MARK: Berge
    check(Peak.all.map(\.height) == [321, 841, 1141, 1493, 2713, 2962, 3798, 4478, 4810, 5642, 5895, 6190, 6961, 8611, 8849], "Die Höhen sind geprüft")
    check(zip(Peak.all, Peak.all.dropFirst()).allSatisfy { $0.height < $1.height } && Peak.top == 8849, "Jeder Berg ist höher als der davor")
    check((1...200).allSatisfy { n in let l = Leg(n), m = Leg(n + 1); return l.number == n && l.to == m.from && l.to > l.from && Leg(at: l.from).number == n && Leg(at: l.to - 1).number == n }, "Ein Stück schließt an das andere an")
    check(Set((1...60).map { Leg($0).id }).count == 60, "Jede Kennung nur einmal")
    check(Leg(at: 0).name == "Drachenfels" && Leg(at: 321).name == "Kahler Asten" && Leg(at: 8848).name == "Mount Everest", "Genau auf dem Gipfel geht es weiter")
    check(Leg(at: 8849).name == "Drachenfels, zum 2. Mal" && Leg(at: 8849).number == 16 && Leg(at: 2 * 8849 - 1).name == "Mount Everest, zum 2. Mal" && Leg(at: 8849 + 100).toward == "zum Drachenfels, zum 2. Mal", "Über dem Everest geht es weiter")
    check(Leg(at: -50).number == 1 && Leg(0).number == 1 && Leg(at: 5_000_000).round == 566, "Kein Überlauf")
    check(Leg(2).toward == "zum Kahlen Asten" && Leg(6).toward == "zur Zugspitze" && Leg(8).toward == "zum Matterhorn", "Mit dem richtigen Artikel")

    // MARK: Höhenmeter
    let none = AppData(startDay: start), zero = Climb(none, today: start)
    check(zero.meters == 0 && zero.days == [0] && zero.summits.isEmpty && zero.share == 0 && zero.left == 321 && zero.line == "Level 1, noch 321\u{00A0}m", "Am ersten Tag ist noch nichts da: \(zero.line)")
    check(Climb(none, today: start - 5).meters == 0 && Climb(none, today: start - 5).days.isEmpty, "Uhr zurückgestellt")
    check(zero.hint(none, today: start) == "Ein Training bringt dich 40\u{00A0}m höher.", "Sagt, wie es losgeht: \(zero.hint(none, today: start))")

    func log(_ id: String, _ load: Double, _ reps: Int, light: Bool? = nil) -> ExerciseLog { ExerciseLog(id: id, target: 8, sets: [SetLog(reps: reps, load: load, level: 0)], light: light) }
    func ses(_ day: Day, _ logs: [ExerciseLog]) -> Session { Session(day: day, focus: .push, place: .home, minutes: 40, logs: logs) }
    var d = none
    d.sessions = [ses(start, [log("bench", 15, 8)])]
    check(Climb(d, today: start).meters == 40, "Das erste Training bringt 40 m")
    let before = d
    d.sessions.append(ses(start, [log("pushUp", 0, 15)]))
    check(Climb(d, today: start).meters == 40 && Climb.gained(before, d, today: start) == nil, "Ein zweites Training am selben Tag bringt nichts dazu")
    d.sessions.append(ses(start + 2, [log("bench", 15, 9), log("pushUp", 0, 16)]))
    check(Climb(d, today: start + 2).days == [40, 0, 50], "Rekorde zählen einmal je Training: \(Climb(d, today: start + 2).days)")
    let extra = ses(start + 4, [log("bench", 15, 8, light: true)])
    d.sessions.append(extra)
    check(Climb(d, today: start + 4).meters == 130, "Ein lockeres Training zählt voll")
    d.remove(session: extra.id)
    check(Climb(d, today: start + 4).meters == 90, "Gelöscht ist gelöscht")
    d.remove(session: d.sessions[0].id)
    check(Climb(d, today: start + 4).meters == 90 && RecordBook(d.sessions).all.map(\.exercise) == ["pushUp"], "Ohne das erste Mal bleibt ein Rekord übrig")

    var one = none
    one.care = Care(from: start)
    one.faces = [FaceEntry(day: start, angle: .front, guided: true, file: ""), FaceEntry(day: start, angle: .left, guided: true, file: ""), FaceEntry(day: Day(2025, 3, 9), angle: .front, guided: false, file: "")]
    one.checks[start.iso] = DayChecks(creatine: true, star: true, care: [.morning, .evening])
    one.health[start.iso] = HealthDay(sleep: 7.96)
    one.health[(start - 3).iso] = HealthDay(sleep: 9)
    Posture.add(PostureDay(good: 450, bent: 150), on: start, to: &one)
    check(Climb(one, today: start).meters == 5 * 4 + 8, "Foto, Kreatin, Pflege, Nacht und Haltung je 4, voller Tag 8. Nächte von vor dem Start zählen nicht: \(Climb(one, today: start).meters)")
    Posture.add(PostureDay(good: 0, bent: 60), on: start, to: &one)
    one.health[start.iso]?.sleep = 7.9
    check(Climb(one, today: start).meters == 3 * 4 + 8, "Zu krumm und zu kurz zählt nicht")
    check(Climb(one, today: start + 6).week(start.weekStart) == 20 && Climb(one, today: start + 6).week(start.weekStart + 7) == 0, "Je Woche")

    // MARK: Bis zum Zieltag. Mit drei Vierteln von allem ist er genau dann auf dem Everest.
    var runs: [Int] = [], first: [Int] = []
    for whole in [false, true] { for seed in 1...4 as ClosedRange<UInt64> {
        let end = goal - start + 60, c = Climb(play(end, rate: 0.75, whole: whole, seed: seed), today: start + end - 1)
        let top = c.summits.first { $0.leg.number == Peak.all.count }?.day ?? start + end
        runs.append(top - goal)
        first.append((c.summits.first?.day ?? top) - start + 1)
        check(abs(top - goal) <= 14, "Everest um den Zieltag, Unterschied \(top - goal) Tage")
    } }
    let mean = Double(runs.reduce(0, +)) / Double(runs.count)
    print("  Everest gegen Zieltag: \(runs) Tage, im Schnitt \(Num.de(mean, 1)). Drachenfels nach \(first) Tagen")
    check(abs(mean) <= 4, "Im Schnitt genau am Zieltag: \(mean)")
    check(first.allSatisfy { (5...11).contains($0) }, "Der Drachenfels in etwa einer Woche: \(first)")

    // MARK: Tage am Stück. S: alles drin, Punkt: etwas gefehlt, K: krank. Das letzte Zeichen ist heute.
    func days(_ line: String, still: Bool = false) -> (s: Streak, today: Day) {
        var d = AppData(startDay: start), ill: [Ill] = []
        for (i, c) in line.enumerated() {
            if c == "S" { d.checks[(start + i).iso] = DayChecks(star: true) }
            if c == "K" { if let l = ill.last, l.until == start + i { ill[ill.count - 1].until = start + i + 1 } else { ill.append(Ill(from: start + i, until: start + i + 1)) } }
        }
        if still { ill[ill.count - 1].until = nil }
        d.ill = ill.isEmpty ? nil : ill
        return (Streak.days(d, today: start + line.count - 1), start + line.count - 1)
    }
    func run(_ line: String, _ now: Int, _ best: Int, _ note: String = "") { let s = days(line).s; check(s.now == now && s.best == best, "Serie \(line) \(note): \(s.now), beste \(s.best)") }
    run(".", 0, 0); run("S", 1, 1); run("SSS.", 3, 3, "heute darf offen sein"); run("SS.S", 3, 3, "einer darf fehlen"); run("SS..", 2, 2, "gestern gefehlt, heute offen")
    run("SS...", 0, 2, "zwei fehlen"); run("SS..S", 1, 2, "neu angefangen"); run("SSS.SS.S", 1, 5, "zwei in einer Woche"); run("S.SSSSSS.S", 8, 8, "nach sieben Tagen wieder einer")
    run("..S", 1, 1, "vor der ersten Serie gibt es nichts zu überbrücken"); run("SSKKKKKKKKS", 3, 3, "krank"); run("SS.KKK.S", 1, 2, "krank gibt keinen neuen freien Tag"); run("SSKSKS", 4, 4, "Stern trotz krank zählt")
    run(String(repeating: "SSSSSS.", count: 9) + "S", 55, 55, "jeden Sonntag frei"); run(String(repeating: "S", count: 400), 400, 400, "400 Tage")
    var s = days("SS.S")
    check(s.s.marks == [.done, .done, .spared, .done, .open, .open, .open] && s.s.spare == start + 9 && s.s.full, "Die erste Woche fängt links an: \(s.s.marks)")
    check(s.s.dayText(today: s.today) == "Ein Tag hat gefehlt, das ist okay. Ab Freitag darf wieder einer fehlen.", "Ab wann wieder: \(s.s.dayText(today: s.today))")
    s = days("SSSSSSSS.")
    check(s.s.marks == [.done, .done, .done, .done, .done, .done, .open] && s.s.spare == nil && !s.s.full && s.s.reached[7] == start + 6 && s.s.reached[8] == start + 7, "Danach die letzten sieben")
    s = days("SS...")
    check(s.s.dayText(today: s.today) == "Neue Serie, heute ist Tag 1. Deine beste ging 2 Tage." && s.s.record == "beste Serie 2", "Kein Vorwurf: \(s.s.dayText(today: s.today))")
    s = days("SSS...S")
    check(s.s.dayText(today: s.today) == "Neue Serie, heute ist Tag 1." && s.s.reached[3] == start + 2, "Und heute ist schon drin")
    s = days("SSS...S.")
    check(s.s.now == 1 && s.s.dayText(today: s.today) == "Ein Tag pro Woche darf fehlen.", "Am zweiten Tag steht nicht mehr Tag 1 da")
    s = days("SSSKK", still: true)
    check(s.s.now == 3 && s.s.sick && s.s.marks.prefix(5) == [.done, .done, .done, .spared, .spared] && s.s.dayText(today: s.today).contains("wartet"), "Noch krank: Die Serie wartet")
    s = days("S..S.S...SSSSSSSSSSS.S")
    check(s.s.best == 12 && s.s.now == 12 && s.s.reached[12] == start + 21, "Wann sie zum ersten Mal so lang war")
    check(Streak.days(none, today: start - 3).marks.count == 7, "Uhr zurückgestellt")

    // MARK: Wochen am Stück. Geplant sind Dienstag, Mittwoch, Freitag und Samstag, los ging es an einem Mittwoch.
    let mon = start.weekStart + 7
    /// Tage ab dem Montag der ersten Woche, an denen trainiert wurde
    func weeks(_ done: [Int], today: Day, ill: [Ill]? = nil, _ change: (inout AppData) -> Void = { _ in }) -> Streak {
        var d = AppData(startDay: start)
        d.sessions = done.map { ses(start.weekStart + $0, []) }
        d.ill = ill
        change(&d)
        return Streak.weeks(d, today: today)
    }
    var w = weeks([2, 4], today: mon - 2)
    check(w.now == 0 && w.missing == 1 && w.marks == [.done, .done, .open] && w.weekText == "Noch ein Training, dann zählt diese Woche.", "Erste Woche: Dienstag war vor dem Start: \(w)")
    w = weeks([2, 4, 5], today: mon - 1)
    check(w.now == 1 && w.full && w.reached[1] == mon - 2 && w.weekText == "Diese Woche zählt schon.", "Voll, sobald alle drin sind")
    w = weeks([2, 4, 5, 8, 9], today: mon + 2)
    check(w.now == 1 && !w.full && w.missing == 1 && w.marks == [.done, .done, .open, .open], "Von vieren darf eins fehlen")
    w = weeks([2, 4, 5, 7, 9, 12], today: mon + 6)
    check(w.now == 2 && w.reached[2] == mon + 5 && w.missing == 0, "Auch an anderen Tagen als geplant")
    w = weeks([2, 4, 5, 8, 9, 11, 15, 16], today: mon + 14)
    check(w.now == 0 && w.best == 2 && w.missing == 3 && w.record == "beste Serie 2" && w.weekText == "Noch drei Trainings, dann zählt diese Woche.", "Zwei von vier reichen nicht: \(w)")
    w = weeks([2, 4, 5, 8], today: mon + 6)
    check(w.missing == 2 && w.weekText == "Am Montag geht es mit einer neuen Woche weiter.", "Verspricht nichts, was nicht mehr geht: \(w.weekText)")
    w = weeks([2, 4, 5, 8, 22, 23, 25], today: mon + 20, ill: [Ill(from: mon + 2, until: mon + 12)])
    check(w.now == 2, "Kranke Wochen zählen nicht und machen nichts kaputt: \(w)")
    w = weeks([2, 4, 5], today: mon + 16, ill: [Ill(from: mon)])
    check(w.now == 1 && w.sick && w.marks == Array(repeating: .spared, count: 4) && w.weekText.contains("wartet"), "Seit über zwei Wochen krank: \(w)")
    w = weeks([2, 4, 5, 8, 9], today: mon + 6, ill: [Ill(from: mon + 3, until: mon + 6)])
    check(w.now == 1 && w.sick, "Halb krank: zählt nicht und reißt nicht")
    w = weeks([2, 4, 5, 8, 9, 13], today: mon + 6, ill: [Ill(from: mon + 3, until: mon + 6)])
    check(w.now == 2 && w.full && w.weekText == "Diese Woche zählt schon.", "Trotz krank alles gemacht: zählt")
    w = weeks([], today: mon + 30) { $0.week = Array(repeating: .rest, count: 7) }
    check(w.now == 0 && w.best == 0 && w.marks.isEmpty && w.weekText == "Diese Woche ist kein Training geplant.", "Ganz ohne Plan")

    // Zeitumstellung: Der 28. März 2027 hat nur 23 Stunden, der 31. Oktober 25
    var berlin = Calendar(identifier: .gregorian)
    berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
    for (y, m, n) in [(2027, 3, 25), (2027, 10, 28)] {
        var d = AppData(startDay: Day(y, m, n)), t = berlin.date(from: DateComponents(year: y, month: m, day: n, hour: 0, minute: 30))!, seen: [Day] = []
        while seen.count < 7 {
            let day = Day(t, calendar: berlin)
            if seen.last != day { seen.append(day) }
            d.checks[day.iso] = DayChecks(creatine: true, star: true)
            t = t.addingTimeInterval(3600)
        }
        check(Streak.days(d, today: seen[6]).now == 7 && Climb(d, today: seen[6]).days == Array(repeating: 12, count: 7), "Zeitumstellung im Monat \(m)")
    }

    // MARK: Kraft
    check(Power(none).gain == 0 && Power(none).rank == .start && Power(none).jumps.isEmpty && Power(none).share == 0, "Ohne Training: Start")
    func power(_ v: [(String, Double, Double)]) -> Power {
        var d = AppData(startDay: start)
        d.sessions = [ses(start, v.map { log($0.0, $0.1, 8) }), ses(start + 3, v.map { log($0.0, $0.2, 8) })]
        return Power(d)
    }
    var p = power([("bench", 10, 15), ("row", 10, 12), ("curl", 10, 9)])
    check(near(p.gain, 14, 0.001) && p.rank == .bronze && p.jumps.map(\.name) == ["Bankdrücken", "Langhantelrudern"] && near(p.share, 0.4, 0.001), "Fünf zählen, fehlende als null, schwächer wird nicht abgezogen: \(p)")
    check(p.marks.low == "10\u{00A0}%" && p.marks.high == "Silber ab 20\u{00A0}%", "Unter dem Maßband: \(p.marks)")
    p = power([("bench", 10, 12.49)])
    check(near(p.gain, 4.98, 0.001) && p.rank == .iron, "Steht 5 % da, gilt auch der Rang")
    p = power([("bench", 10, 100)])
    check(p.rank == .titan && p.share == 1 && p.rank.next == nil && p.marks.high == "höchster Rang", "Über Titan geht nichts")
    check(Power.Rank.allCases.map(\.from) == [0, 5, 10, 20, 35, 50, 75, 100] && Power.Rank.allCases.map(\.label).joined(separator: " ") == "Start Eisen Bronze Silber Gold Platin Diamant Titan", "Stufen")
    var high = 0.0, falls = 0, ranks: [Int: Int] = [:]
    _ = play(150, rate: 0.85, seed: 7) { d, day in
        let p = Power(d)
        if p.gain < high - 1e-9 { falls += 1 }
        high = p.gain
        if ranks[p.rank.rawValue] == nil { ranks[p.rank.rawValue] = day - start }
    }
    check(falls == 0, "Der Rang fällt nie, auch wenn bei Papa neue Übungen dazukommen")
    print("  Ränge nach Tagen: \(ranks.sorted { $0.key < $1.key }.map { "\(Power.Rank(rawValue: $0.key)!.label) \($0.value)" })")

    // MARK: Abzeichen
    let empty = Level(none, today: start)
    check(empty.medals.count == 28 && Set(empty.medals.map(\.id)).count == 28 && empty.won == 0, "28 Abzeichen: \(empty.medals.count)")
    check(empty.medals.allSatisfy { !$0.title.isEmpty && !$0.text.isEmpty && !$0.open.isEmpty && !$0.state.isEmpty && $0.share == 0 && $0.face.count <= 4 }, "Jedes hat Worte")
    check(empty.medals.allSatisfy { m in ["–", "—", "!", "→"].allSatisfy { !(m.title + m.text + m.open + m.state).contains($0) } }, "Keine Gedankenstriche, keine Ausrufezeichen")
    func medal(_ d: AppData, _ id: String, _ today: Day) -> Medal { Level(d, today: today).medals.first { $0.id == id }! }
    check(medal(none, "training-1", start).open == "Noch ein Training." && medal(none, "days-3", start).open == "Noch 3 Tage, an denen alles drin ist.", "Sagt, was fehlt")
    var ten = none
    ten.sessions = (0..<10).map { ses(start + 19 - $0, [log("bench", 15, 8)]) }
    var m = medal(ten, "training-10", start + 20)
    check(m.done && m.day == start + 19 && m.state == "10 von 10" && m.share == 1, "Mit dem Tag, an dem es geschafft war, auch wenn durcheinander gespeichert ist")
    ten.remove(session: ten.sessions[3].id)
    m = medal(ten, "training-10", start + 20)
    check(!m.done && m.state == "9 von 10" && m.open == "Noch ein Training." && near(m.share, 0.9, 0.001), "Gelöscht: wieder offen")
    m = medal(ten, "neujahr", start)
    check(!m.done && m.open == "Am 1. Januar trainieren. Das ist in 9 Tagen.", "Neujahr: \(m.open)")
    check(medal(none, "neujahr", Day(2027, 1, 1)).open == "Heute trainieren, dann hast du sie." && medal(none, "neujahr", Day(2026, 12, 31)).open.hasSuffix("Das ist morgen.") && medal(none, "neujahr", Day(2027, 3, 1)).open == "Am 1. Januar trainieren.", "Neujahr: heute, morgen, weit weg")
    ten.sessions.append(ses(Day(2027, 1, 1), []))
    check(medal(ten, "neujahr", start + 20).day == Day(2027, 1, 1), "Am 1. Januar trainiert")
    ten.settings.modDone = Day(2027, 2, 11)
    check(medal(ten, "modcut", start + 60).day == Day(2027, 2, 11) && medal(none, "modcut", start).open == "Kommt nach dem Schnitt, geplant am 31. März." && medal(none, "modcut", start).title == ModCut.lines, "Haarziel")
    for i in 0..<8 { Posture.add(PostureDay(good: 5000), on: start + i, to: &ten) }
    check(medal(ten, "gerade-10", start + 20).day == start + 7 && medal(none, "gerade-10", start).open == "Noch 10\u{00A0}Stunden gerade sitzen, mit den AirPods gemessen.", "Zehn Stunden gerade: \(medal(none, "gerade-10", start).open)")
    let torn = days("SSSSSSSS....SS")
    var gone = AppData(startDay: start)
    for i in [0, 1, 2, 3, 4, 5, 6, 7, 12, 13] { gone.checks[(start + i).iso] = DayChecks(star: true) }
    check(torn.s.now == 2 && medal(gone, "days-7", torn.today).day == start + 6 && medal(gone, "days-14", torn.today).state == "2 von 14", "Eine gerissene Serie nimmt keine Münze weg")

    // MARK: Feiern
    check(Feast(none, empty) == nil, "Am Anfang gibt es nichts zu feiern")
    var f = none
    Feast.seen(nil, in: &f)
    check(f.feats == [], "Nachgesehen, da war nichts")
    f.sessions = [ses(start, [log("bench", 15, 8)])]
    var feast = Feast(f, Level(f, today: start))
    check(feast?.ids == ["training-1"] && feast?.early == false && feast?.medal?.id == "training-1" && feast?.rest.isEmpty == true, "Das erste Training: \(feast?.ids ?? [])")
    check(feast?.when == "Geschafft am 23. Dezember" && feast?.ahead == "Als Nächstes: 10 Trainings.", "Worte dazu: \(feast?.when ?? ""), \(feast?.ahead ?? "")")
    Feast.seen(feast, in: &f)
    check(Feast(f, Level(f, today: start)) == nil, "Nur einmal")
    let kept = f.sessions[0]
    f.remove(session: kept.id)
    f.sessions = [kept]
    check(Feast(f, Level(f, today: start)) == nil, "Auch nicht nach Löschen und neu Eintragen")
    var update = play(48, rate: 1)
    feast = Feast(update, Level(update, today: start + 47))
    check(feast?.early == true && (feast?.summits.count ?? 0) >= 4 && (feast?.medals.count ?? 0) >= 6, "Nach dem Update alles von früher zusammen: \(feast?.ids ?? [])")
    check(feast?.summit?.leg.name == "Feldberg" && feast?.medal == nil && feast?.when == "Das hast du schon geschafft" && feast?.below == "Davor Drachenfels, Kahler Asten und Brocken." && feast?.ahead.hasSuffix("bis zum Watzmann.") == true, "Der höchste steht vorn: \(feast?.below ?? "")")
    var last = update
    last.feats = feast?.ids.filter { $0 != "berg-1493" }
    feast = Feast(last, Level(last, today: start + 47))
    check(feast?.ids == ["berg-1493"] && feast?.below == "" && feast?.when.hasPrefix("Geschafft am ") == true, "Nur der neue Berg: \(feast?.when ?? "")")
    feast = Feast(update, Level(update, today: start + 47))
    Feast.seen(feast, in: &update)
    check(Feast(update, Level(update, today: start + 47)) == nil && Set(update.feats ?? []).count == update.feats?.count, "Und danach Ruhe")
    check((try? JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(update)))?.feats == update.feats, "Wird gespeichert")

    // MARK: Sätze
    var talk = play(6, rate: 1)
    let six = Climb(talk, today: start + 5)
    check(six.goal == "Noch \(six.left)\u{00A0}m bis zum Drachenfels" && six.left < 60, "Kurz vor dem ersten Gipfel: \(six.goal)")
    check(Climb(talk, today: start + 6).hint(talk, today: start + 6) == "Machst du heute alles, bist du oben.", "Heute reicht es")
    check(Climb.open(talk, today: start + 6) == 40 + 3 * 4 + 8 && Climb.open(talk, today: start + 5) == 0 && Climb.open(none, today: start + 1) == 4 + 4 + 8, "Was heute noch zu holen ist")
    talk = play(30, rate: 1)
    check(Climb(talk, today: start + 29).hint(talk, today: start + 29).hasPrefix("Wenn du so weitermachst, bist du in etwa "), "Sonst, wie lange noch: \(Climb(talk, today: start + 29).hint(talk, today: start + 29))")
    talk.ill = [Ill(from: start + 29)]
    check(Climb(talk, today: start + 29).hint(talk, today: start + 29).contains("gesund"), "Krank: kein Druck")
    let rest = ses(start + 6, [log("bench", 40, 8)])
    talk = play(6, rate: 1)
    var after = talk
    Workout.add(rest, [:], to: &after)
    check(Climb.gained(talk, after, today: start + 6)?.hasSuffix("m, Drachenfels geschafft") ?? false == (six.left <= 50), "Nach dem Training: \(Climb.gained(talk, after, today: start + 6) ?? "")")
    check(Climb.gained(before, d, today: start + 4) == "+50\u{00A0}m, noch 231\u{00A0}m bis zum Gipfel", "Oder wie weit es noch ist: \(Climb.gained(before, d, today: start + 4) ?? "")")
    // Am Ende vom Training, gerechnet mit dem Stand beim Start
    let w0 = Workout(none, day: start, focus: .pull, place: .home)
    check(w0.climbed(pain: []) == nil, "Ohne einen Satz gibt es nichts")
    while w0.phase != .finish { w0.completeSet(); w0.endRest() }
    check(w0.climbed(pain: []) == "+40\u{00A0}m, noch 281\u{00A0}m bis zum Gipfel", "Das erste Training: \(w0.climbed(pain: []) ?? "")")
    var saved = none
    Workout.add(w0.session(pain: []), w0.next(pain: []), to: &saved)
    check(Climb(saved, today: start).left == 281 && w0.climbed(pain: [])?.hasPrefix("+40") == true, "Stimmt mit Home überein und bleibt beim Speichern stehen")
    check(Climb.text(999) == "999\u{00A0}m" && Climb.text(8849) == "8849\u{00A0}m" && Climb.text(12345) == "12\u{202F}345\u{00A0}m" && Climb.text(0) == "0\u{00A0}m", "Zahlen")
    check(Level.rules.count == 3 && Level.rules[0] == "Training 40\u{00A0}m, mit einem neuen Rekord 50\u{00A0}m.", "Wofür es Höhenmeter gibt")

    // MARK: Zeichnung
    check(Outline.all.count == Peak.all.count, "Jeder Berg hat einen Umriss")
    for width in [375.0, 393, 440] { for n in 1...17 {
        let p = Panorama(level: n, width: width, height: 392, top: 168), dots = (0...50).map { p.dot(Double($0) / 50) }
        check(abs(dots[0].y - p.base) < 1 && abs(dots[0].x - width * 0.165) < 1 && (dots[50] - p.summit).length < 0.01, "Level \(n) bei \(width): vom Fuß bis zum Gipfel")
        check(zip(dots, dots.dropFirst()).allSatisfy { $1.x > $0.x }, "Level \(n): Der Punkt läuft nie zurück")
        check(abs(p.summit.y - 168) < 0.01 && dots.allSatisfy { $0.y >= p.summit.y - 0.5 && $0.y <= p.base + 1 }, "Level \(n): Nichts ist höher als der Gipfel")
        check(p.roof <= p.summit.y - 6 && p.roof > p.summit.y - 50, "Level \(n): Platz für den Namen: \(p.roof)")
        var bad = 0, wide = 0.0
        for share in [0, 0.001, 0.5, 1] { for s in p.drawing(share, flare: 1).steps {
            switch s {
            case let .area(l, _), let .line(l, _, _): bad += l.count < 2 || l.contains { !$0.x.isFinite || !$0.y.isFinite } ? 1 : 0; wide = max(wide, l.map(\.x).max() ?? 0)
            case let .ball(c, r, _), let .ring(c, r, _, _), let .light(c, r, _, _, _, _): bad += c.x.isFinite && c.y.isFinite && r > 0 ? 0 : 1
            }
        } }
        check(bad == 0 && wide >= width, "Level \(n): lauter echte Punkte, bis zum rechten Rand")
        let one = Panorama(level: n, width: width, height: 330, top: 110, alone: true)
        check(abs(one.summit.x - width / 2) < 0.01 && (one.dot(1) - one.summit).length < 0.01, "Level \(n): allein in der Mitte")
    } }
    for width in [0.0, 1, 199, 1024, 3000] { for n in 1...15 { for alone in [false, true] {
        let p = Panorama(level: n, width: width, height: 392, top: 168, alone: alone)
        check([-1, 0, 0.37, 1, 2].allSatisfy { p.dot($0).x.isFinite && !p.drawing($0).steps.isEmpty }, "Level \(n) hält auch \(width) Punkte Breite aus")
    } } }
    check(Outline.all.indices.allSatisfy { i in let l = Outline.small(i, width: 64, height: 35); return l.count > 20 && l.allSatisfy { $0.y > 0.5 && $0.y < 40 } } && Outline.small(0, width: 0, height: 0).count < 200, "Klein für die Liste")
    check(Panorama(level: 1, width: 393, height: 392, top: 168).drawing(0.3).steps.count < Panorama(level: 3, width: 393, height: 392, top: 168).drawing(0.3).steps.count, "Geschaffte Berge stehen dahinter")
    let frame = Panorama(level: 8, width: 393, height: 392, top: 168), since = Date()
    for i in 0..<60 { _ = frame.drawing(Double(i) / 60) }
    check(Date().timeIntervalSince(since) < 1, "Eine Sekunde Bewegung ist schnell gerechnet: \(Date().timeIntervalSince(since)) s")

    // MARK: 400 Tage, alles geschafft
    let long = play(400, rate: 1, seed: 3), t = Date(), all = Level(long, today: start + 399), took = Date().timeIntervalSince(t)
    print("  400 Tage: \(all.climb.meters) m, Level \(all.climb.leg.number), \(all.won) Abzeichen, \(Num.de(took * 1000, 0)) ms")
    check(all.climb.leg.round == 3 && all.climb.summits.count == all.climb.leg.number - 1 && all.climb.share >= 0 && all.climb.share < 1 && all.climb.left > 0, "Zum dritten Mal unterwegs: \(all.climb.leg)")
    check(zip(all.climb.summits, all.climb.summits.dropFirst()).allSatisfy { $0.day <= $1.day } && all.climb.days.reduce(0, +) == all.climb.meters, "Berge der Reihe nach")
    check(all.days.now == 400 && all.weeks.now >= 56 && all.medals.filter { $0.kind != .once }.allSatisfy(\.done), "Alles geschafft: \(all.medals.filter { !$0.done }.map(\.id))")
    check(all.medals.allSatisfy { $0.day.map { $0 >= start && $0 <= start + 399 } ?? true }, "Tage stimmen")
    check(took < 1, "Schnell genug, auch ohne Optimierung: \(took) s")
}
