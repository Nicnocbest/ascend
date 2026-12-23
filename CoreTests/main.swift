import Foundation

// Läuft ohne Xcode: swiftc Ascend/Core/*.swift CoreTests/main.swift && ./main
var failed = 0, passed = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    if ok { passed += 1 } else { failed += 1; print("FEHLER Zeile \(line): \(what)") }
}
func near(_ a: Double?, _ b: Double, _ tol: Double) -> Bool { a.map { abs($0 - b) <= tol } ?? false }

struct Rng: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; let x = (s ^ (s >> 33)) &* 0xff51afd7ed558ccd; return x ^ (x >> 29) } }
func gauss(_ g: inout Rng) -> Double { let u = Double.random(in: 1e-9..<1, using: &g), v = Double.random(in: 0..<1, using: &g); return (-2 * log(u)).squareRoot() * cos(2 * .pi * v) }

// MARK: Tage
check(Day(1970, 1, 1).index == 0, "Epoche")
check(Day(2026, 12, 23).weekday == 2, "23.12.2026 ist Mittwoch")
check(Day(2027, 8, 2).weekday == 0, "2.8.2027 ist Montag")
check(Day(2027, 8, 2) - Day(2026, 12, 23) == 222, "222 Tage")
check(Day(2027, 8, 2) - Day(2025, 1, 1) == 943, "943 Tage")
check(Day(2026, 12, 31).isoWeek == 53, "KW 53")
check(Day(2027, 1, 4).isoWeek == 1, "KW 1")
for i in stride(from: -40000, to: 40000, by: 37) { let d = Day(index: i), c = d.ymd; if Day(c.y, c.m, c.d) != d { check(false, "Rundreise \(i)") } }
check(Num.de(18.75) == "18,75" && Num.de(20) == "20" && Num.de(-3.10, 1) == "−3,1", "Zahlen")
check(Num.hours(7.7) == "7:42" && Num.clock(95) == "1:35", "Zeit")
check(Num.change(6.4) == "+6 %" && Num.change(-0.2) == "0 %", "Veränderung \(Num.change(-0.2))")

// MARK: Übungen
for f in Focus.allCases { for p in Place.allCases {
    let l = Library.base(f, p)
    check(l.allSatisfy { Library.byID[$0] != nil && Library.available($0, at: p) }, "Übungen \(f) \(p)")
    check(l.contains { Library.get($0).abs }, "Bauch ist jedes Mal dabei")
} }
for e in Library.all {
    check(Figure.all[e.id] != nil, "Figur \(e.id)")
    check(e.lo <= e.start && e.start <= e.hi, "Startwert \(e.id)")
    check(e.swaps.allSatisfy { Library.byID[$0] != nil && $0 != e.id }, "Tausch \(e.id)")
    let f = Figure.of(e.id)
    for k in 0..<40 {
        let b = f.bones(at: f.duration * Double(k) / 40)
        check(abs((b.elbow - b.shoulder).length - 17) < 0.6 && abs((b.hand - b.elbow).length - 16) < 1.2, "Armlänge \(e.id) \(k)")
        check(abs((b.knee - b.hip).length - 24) < 0.6 && abs((b.foot - b.knee).length - 24) < 1.2, "Beinlänge \(e.id) \(k) \((b.foot - b.knee).length)")
        for q in [b.head, b.hand, b.foot, b.elbow, b.knee] { check(q.x > -1 && q.x < 121 && q.y > -3 && q.y < 114, "Im Bild \(e.id) \(k) \(q)") }
    }
}

// MARK: Plan
var d = AppData(startDay: Day(2026, 12, 23))
let mon = Day(2026, 12, 28)
var w = Planner.week(d, containing: mon)
check(w.map(\.kind) == [.football, .training, .training, .rest, .training, .training, .rest], "Woche")
check(w.compactMap(\.focus) == [.push, .pull, .push, .pull], "Jeder Bereich zweimal")
d.placeFor[(mon + 4).iso] = .dad
w = Planner.week(d, containing: mon)
check(w[4].place == .dad && w[4].focus == .push, "Papa-Tag behält Brust")
check(Planner.exercises(d, .push, .dad).allSatisfy { Library.available($0.id, at: .dad) }, "Bei Papa nur, was da ist")
d.placeFor[(mon + 4).iso] = .home
check(Planner.week(d, containing: mon)[4].place == .home, "Einzelner Tag anders")
d.placeFor[(mon + 5).iso] = .dad
check(Planner.week(d, containing: mon)[5].place == .dad && Planner.week(d, containing: mon + 7)[5].place == .home, "Papa-Tag gilt nur in dieser Woche")
d.placeFor = [:]
// Fußball und Training am selben Tag
var both = d
both.week[0] = .both
let bw = Planner.week(both, containing: mon)
check(bw[0].kind.trains && bw[0].kind.plays && bw[0].focus == .push, "An Fußballtagen wird auch trainiert")
check(bw.compactMap(\.focus) == [.push, .pull, .push, .pull, .push], "Reihenfolge bleibt abwechselnd")
check(Ascent.planned(both, mon) == 3 && Ascent.planned(d, mon) == 2, "Beides zählt als Trainingstag")
for t in [true, false] { for p in [true, false] { let k = DayKind.of(trains: t, plays: p); check(k.trains == t && k.plays == p, "Tagesart \(t) \(p)") } }
// Daten aus Version 1.0 laden: alte Papa-Tage stehen noch drin, die neuen Felder fehlen
do {
    var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(d)) as! [String: Any]
    old["dadDays"] = [false, false, true, false, false, false, false]
    old["dadWeek"] = nil
    old["week"] = ["football", "training", "training", "rest", "training", "training", "rest"]
    let back = try JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: old))
    check(back.week == d.week && back.dadWeek == nil && back.place(on: mon + 2) == .home, "Daten aus 1.0 bleiben lesbar")
    var neu = d; neu.week[0] = .both; neu.dadWeek = mon
    check(try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(neu)) == neu, "Neue Felder werden gespeichert")
} catch { check(false, "Laden: \(error)") }
// Dienstag ausgefallen: Mittwoch ist trotzdem Brust dran
let wed = Planner.plan(d, on: mon + 2, today: mon + 2)
check(wed.focus == .push, "Nachgeholt")
d.sessions.append(Session(day: mon + 1, focus: .push, place: .home, minutes: 40, logs: []))
check(Planner.plan(d, on: mon + 2, today: mon + 2).focus == .pull, "Danach Rücken")
check(Planner.week(d, containing: mon + 1)[1].done, "Erledigt")
d.swaps["bench"] = "floorPress"
check(Planner.exercises(d, .push, .home).first?.id == "floorPress", "Tausch greift")
d.swaps["pushUpClose"] = "dips"
check(!Planner.exercises(d, .push, .dad).contains { $0.id == "dips" }, "Tausch nur, wenn es am Ort geht")
for f in Focus.allCases { for p in Place.allCases { let m = Planner.minutes(Planner.exercises(d, f, p), d); check(m >= 25 && m <= 60, "Dauer \(f) \(p): \(m)"); print("  \(f) \(p): \(m) Minuten, \(Planner.exercises(d, f, p).map(\.id))") } }

// MARK: Entzerren
do {
    let nose = Perspective.depth(0, 4.2), cheek = Perspective.depth(5.7, 3), side = Perspective.depth(7, 0), ear = Perspective.depth(9, 0), chin = Perspective.depth(0, 10), brow = Perspective.depth(0, -5)
    print("  Kopfform: Nase \(Num.de(nose, 1)), Wange \(Num.de(cheek, 1)), Schläfe \(Num.de(side, 1)), Ohr \(Num.de(ear, 1)), Kinn \(Num.de(chin, 1)), Stirn \(Num.de(brow, 1)) cm")
    check(nose < -2.4 && nose > -4 && cheek > 0.3 && cheek < 3.2 && side > 2.8 && side < 5.5 && ear > 8 && chin < 0 && abs(brow) < 1.5, "Kopfform")
    for near in [28.0, 35, 45, 55, 70, 100] {
        var worst = 0.0, last = -1.0, fold = false
        // Punkte am Kopf aus der Nähe und aus 1,5 m abbilden. source muss vom einen aufs andere führen.
        for X in stride(from: -9.0, through: 9, by: 0.5) { for Y in stride(from: -9.0, through: 13, by: 0.5) {
            let z = Perspective.depth(X, Y), v = Y - Perspective.aim
            let far = Perspective.target / (Perspective.target + z), close = near / (near + z)
            let s = Perspective.source(X * far, v * far + Perspective.aim, from: near)
            worst = max(worst, hypot(s.x - X * close, s.y - (v * close + Perspective.aim)))
        } }
        for y in [-6.0, 0, 5, 9] { last = -1; for i in 0...180 { let s = Perspective.source(Double(i) * 0.05, y, from: near); if s.x <= last { fold = true }; last = s.x } }
        check(worst < 0.05, "Entzerren aus \(near) cm trifft auf \(worst) cm genau")
        check(!fold, "Kein Punkt doppelt aus \(near) cm")
        let eye = Perspective.source(3.05, 0, from: near)
        check(abs(eye.x - 3.05) < 0.25 && abs(eye.y) < 0.25, "Augen bleiben stehen (\(near) cm: \(eye))")
        let e = Perspective.source(7.5, 2, from: near)
        print("  aus \(Int(near)) cm: Gesichtsrand \(Num.de((7.5 / e.x - 1) * 100, 1)) % breiter, Nase \(Num.de((1 / Perspective.source(1, 4.2, from: near).x - 1) * 100, 1)) %")
    }
    let same = Perspective.source(6, 3, from: 150)
    check(same.x == 6 && same.y == 3, "Aus 1,5 m bleibt alles gleich")
    check(abs(Perspective.distance(eyes: 319, focal: Perspective.focal(width: 3024, height: 4032, equivalent: 23)) - 51) < 3, "Entfernung aus dem Augenabstand")
    // Ein heller Punkt am Gesichtsrand wandert nach außen, ein Bild bleibt sonst heil
    var px = [UInt8](repeating: 60, count: 512 * 680 * 4)
    let z = Perspective.depth(6.5, 3), near = 30.0
    func spot(_ d: Double) -> (Int, Int) { (Int(256 + 6.5 * d / (d + z) * Perspective.px), Int(280 + ((3 - Perspective.aim) * d / (d + z) + Perspective.aim) * Perspective.px)) }
    let a = spot(near), b = spot(150)
    for j in -3...3 { for i in -3...3 { for c in 0..<3 { px[((a.1 + j) * 512 + a.0 + i) * 4 + c] = 240 } } }
    let r = Perspective.straighten(PixelImage(w: 512, h: 680, px: px), from: near)
    check(r.px[(b.1 * 512 + b.0) * 4] > 200 && b.0 - a.0 > 8, "Punkt am Rand landet richtig (\(a) nach \(b))")
    check(r.px[(300 * 512 + 256) * 4] == 60, "Fläche bleibt gleichmäßig")
    let m = Perspective.straighten(Mask(w: 512, h: 680, px: (0..<(512 * 680)).map { $0 % 512 > a.0 ? 255 : 0 }), from: near)
    check(!m.on(b.0 - 6, b.1) && m.on(b.0 + 6, b.1), "Maske wandert mit")
    check(Perspective.half(r).w == 256, "Halbe Größe")
}

// MARK: Steigerung
let bench = Library.get("bench"), push = Library.get("pushUp"), plank = Library.get("plank")
func log(_ e: Exercise, _ reps: [Int], _ s: ExerciseState, pain: Bool? = nil) -> ExerciseLog { ExerciseLog(id: e.id, target: s.target, sets: reps.map { SetLog(reps: $0, load: s.load, level: s.level) }, pain: pain) }
var s = AppData(startDay: .today).state("bench")
check(s.load == 18.75 && s.hold == 2, "Bankdrücken startet mit Schonung")
s = Progression.next(bench, s, log(bench, [8, 8, 8, 8], s, pain: false)).state
s = Progression.next(bench, s, log(bench, [8, 8, 8, 8], s, pain: false)).state
check(s.target == 8 && s.hold == 0, "Zwei ruhige Trainings")
for t in 9...12 { s = Progression.next(bench, s, log(bench, [s.target, s.target, s.target, s.target], s)).state; check(s.target == t, "Wiederholung \(t)") }
s = Progression.next(bench, s, log(bench, [12, 12, 12, 12], s)).state
check(s.load == 20 && s.target == 8, "Dann mehr Gewicht: \(s)")
var x = Progression.next(bench, s, log(bench, [8, 7, 6, 5], s)); check(x.state.load == 20 && x.state.stall == 1, "Einmal schlecht")
x = Progression.next(bench, x.state, log(bench, [8, 7, 6, 5], x.state)); check(x.state.load == 18.75, "Zweimal schlecht: leichter")
x = Progression.next(bench, s, log(bench, [8, 8], s, pain: true)); check(x.state.load == 17.5 && x.state.hold == 2, "Schulter: leichter \(x.state)")
s = ExerciseState(load: 0, target: 25); x = Progression.next(push, s, log(push, [25, 25, 25, 25], s)); check(x.state.level == 1 && x.state.target == 12, "Nächste Stufe")
s = ExerciseState(load: 0, target: 45); x = Progression.next(plank, s, log(plank, [45, 45, 45], s)); check(x.state.target == 50, "Plank länger")
x = Progression.next(plank, s, log(plank, [], s)); check(x.state == s, "Ausgelassen")
check(Progression.plates(18.75)! == [10, 5, 2.5, 1.25] && Progression.plates(20)! == [10, 5, 5] && Progression.plates(22.5)! == [10, 5, 5, 2.5], "Scheiben")
check(Progression.plates(30) == nil, "Mehr als da ist")
let l0 = Strength.score(push, SetLog(reps: 25, load: 0, level: 0))!, l1 = Strength.score(push, SetLog(reps: 12, load: 0, level: 1))!
check(abs(l0 - l1) < 0.001, "Kraftwert fällt beim Stufenwechsel nicht")

// 7 Monate durchspielen: Die Kraft wächst langsam, die App muss mitgehen. 15 % der Trainings fallen aus.
var g = Rng(s: 7), sim = AppData(startDay: Day(2026, 12, 23)), day = Day(2026, 12, 23)
var power: [String: Double] = [:], count: [String: Double] = [:]
func possible(_ e: Exercise, _ st: ExerciseState, _ set: Int, _ form: Double) -> Int {
    let grown = 1 + 0.30 * (1 - exp(-(count[e.id] ?? 0) / 30)) // bis zu 30 % stärker
    switch e.kind {
    case .weight: return max(0, Int(30 * (e.load * (1 + Double(e.start + 2) / 30) * grown * form / st.load - 1)) - set)
    case .hold: return Int(Double(e.start + 8) * grown * grown * form) - 2 * set
    case .reps:
        let jump = (1 + Double(e.hi) / 30) / (1 + Double(e.lo) / 30)
        return max(0, Int(30 * ((1 + Double(e.start + 2) / 30) * grown * form / pow(jump, Double(st.level)) - 1)) - set)
    }
}
while day < sim.goalDay {
    let p = Planner.plan(sim, on: day, today: day)
    if let f = p.focus, Double.random(in: 0..<1, using: &g) < 0.85 {
        let form = 1 + gauss(&g) * 0.02
        var logs: [ExerciseLog] = []
        for e in Planner.exercises(sim, f, p.place) {
            let st = sim.state(e.id)
            let r = (0..<e.sets).map { min(st.target, possible(e, st, $0, form)) }
            let lg = log(e, r, st); logs.append(lg)
            sim.states[e.id] = Progression.next(e, st, lg).state
            count[e.id, default: 0] += 1
        }
        sim.sessions.append(Session(day: day, focus: f, place: p.place, minutes: 40, logs: logs))
    }
    if Double.random(in: 0..<1, using: &g) < 0.9 { sim.checks[day.iso] = DayChecks(creatine: true) }
    day = day + 1
}
let n = Dictionary(grouping: sim.sessions, by: \.focus).mapValues(\.count)
print("  Simulation bis 2.8.: \(sim.sessions.count) Trainings, Brust \(n[.push] ?? 0), Rücken \(n[.pull] ?? 0)")
for id in ["bench", "row", "curl", "pushUpFeet", "dips", "pullUp", "plank"] {
    let e = Library.get(id), st = sim.state(id)
    print("   \(e.name): \(e.kind == .weight ? Num.de(e.load) + " → " + Num.de(st.load) + " kg" : "\(e.start) → \(st.target), \(e.levels[st.level])"), Kraft \(Num.change(Strength.change(sim, id) ?? 0))")
}
check(abs((n[.push] ?? 0) - (n[.pull] ?? 0)) <= 1, "Brust und Rücken gleich oft")
check(sim.state("bench").load >= 21.25 && sim.state("row").load >= 13.75, "Gewicht wächst mit der Kraft")
check((10...40).contains(Strength.overall(sim)!), "Kraft steigt plausibel: \(Strength.overall(sim)!)")

// MARK: Frühwarnung
func healthy(_ g: inout Rng, days: Int) -> AppData {
    var a = AppData(startDay: Day(2026, 6, 1)); a.week = Array(repeating: .rest, count: 7)
    var drift = 0.0
    for i in 0..<days {
        drift = drift * 0.85 + gauss(&g) * 0.7
        a.health[(Day(2026, 6, 1) + i).iso] = HealthDay(sleep: 7.6 + gauss(&g) * 0.8, restingHR: (58 + drift + gauss(&g) * 1.2).rounded(), respiration: 15.5 + gauss(&g) * 0.5, hrv: nil, steps: 8000)
    }
    return a
}
var alerts = 0, watches = 0, total = 0
for _ in 0..<40 {
    let a = healthy(&g, days: 160)
    for i in 60..<160 { let l = HealthBaseline.level(a, on: Day(2026, 6, 1) + i); total += 1; if l == .alert { alerts += 1 } else if l == .watch { watches += 1 } }
}
print(String(format: "  Fehlalarme: Warnung an %.1f %% der Tage, Hinweis an %.1f %%", 100 * Double(alerts) / Double(total), 100 * Double(watches) / Double(total)))
check(Double(alerts) / Double(total) < 0.02, "Höchstens 2 % Fehlwarnungen")
var caught = 0, early = 0, trials = 200
for _ in 0..<trials {
    var a = healthy(&g, days: 90)
    // Infekt: Puls steigt über 4 Tage um 3, 6, 8, 7, dazu etwas schnellere Atmung. Symptome ab Tag 3
    for (k, up) in [3.0, 6, 8, 7].enumerated() { let q = (Day(2026, 6, 1) + 86 + k).iso; a.health[q]!.restingHR! += up; a.health[q]!.respiration! += up * 0.15 }
    let lv = (0..<4).map { HealthBaseline.level(a, on: Day(2026, 6, 1) + 86 + $0) }
    if lv.contains(.alert) { caught += 1 }
    if lv[0] == .alert || lv[1] == .alert { early += 1 }
}
print("  Simulierter Infekt: erkannt \(caught) von \(trials), davon vor den Symptomen \(early)")
check(caught > trials * 9 / 10, "Infekt wird erkannt")
let empty = AppData(startDay: Day(2026, 12, 23))
check(HealthBaseline.reading(empty, today: Day(2026, 12, 23)).level == .learning, "Ohne Daten keine Aussage")
var h = healthy(&g, days: 90); let hd = Day(2026, 6, 1) + 89; h.health[hd.iso] = HealthDay(sleep: 5.5, restingHR: 70, respiration: 18, hrv: nil, steps: nil)
let rd = HealthBaseline.reading(h, today: hd); print("  \(rd.title): \(rd.detail)"); check(rd.level == .alert, "Deutliche Abweichung")

// MARK: Linie
let start = AppData(startDay: Day(2026, 12, 23)); let a0 = Ascent.shape(start, today: Day(2026, 12, 23))
check(a0.ticks == 0 && a0.todayX == 0, "Linie startet unten links")
let aE = Ascent.shape(sim, today: Day(2027, 5, 1)); check(aE.done.last!.y > 0.25 && aE.done.last!.y < 0.5, "Linie steigt mit Haken: \(aE.done.last!)")

// MARK: Report
let rp = Report.week(sim, monday: Day(2027, 3, 1), today: Day(2027, 3, 7)); print("  \(rp.lead)"); rp.changed.forEach { print("   +", $0.text) }; rp.next.forEach { print("   >", $0.text) }
check(!rp.lead.isEmpty, "Report")

// MARK: Körper-Scan an einer gezeichneten Figur mit bekannten Maßen
/// 172 cm groß, Maße in cm. Arme als schräge Balken, Rumpf als Trapez.
func person(shoulder: Double, chest: Double, arm: Double, lean: Double, pxPerCm: Double, dx: Double = 0) -> (Mask, Joints) {
    let H = 172.0, w = Int(110 * pxPerCm), h = Int(200 * pxPerCm), cx = 55 + dx, top = 14.0
    var m = Mask(w: w, h: h, px: [UInt8](repeating: 0, count: w * h))
    func y(_ up: Double) -> Double { top + H - up }
    let sy = y(0.818 * H), hy = y(0.53 * H), ey = y(0.936 * H), ay = y(0.039 * H)
    let jx = shoulder / 2 - arm / 2 / cos(lean) // Gelenk so, dass außen genau die Schulterbreite entsteht
    let el = Pt(x: jx + 0.186 * H * sin(lean), y: sy + 0.186 * H * cos(lean)), wr = Pt(x: jx + 0.33 * H * sin(lean), y: sy + 0.33 * H * cos(lean))
    for py in 0..<h { for px in 0..<w {
        let X = (Double(px) + 0.5) / pxPerCm - cx, Y = (Double(py) + 0.5) / pxPerCm, a = abs(X)
        var on = pow(X / 8, 2) + pow((Y - y(0.94 * H)) / 11, 2) < 1 || (a < 6 && Y > ey && Y < sy + 3) // Kopf, Hals
        if Y >= sy - 1 && Y <= hy + 8 { let t = (Y - sy) / (hy - sy); on = on || a < (t < 0.12 ? shoulder / 2 : chest / 2 - 3 * max(0, t - 0.5)) }
        if Y > hy + 4 && Y < y(0) { on = on || (a > 2 && a < 15 - 8 * (Y - hy) / (y(0) - hy)) }
        let d = Pt(x: sin(lean), y: cos(lean)), q = Pt(x: a - jx, y: Y - sy), along = q.x * d.x + q.y * d.y, off = abs(q.x * d.y - q.y * d.x)
        if along > 0 && along < 0.40 * H && off < arm / 2 { on = true }
        if on { m.px[py * w + px] = 255 }
    } }
    func P(_ x: Double, _ yy: Double) -> Pt { Pt(x: (cx + x) * pxPerCm, y: yy * pxPerCm) }
    return (m, Joints(eyes: P(0, ey), shoulderL: P(-jx, sy), shoulderR: P(jx, sy), elbowL: P(-el.x, el.y), elbowR: P(el.x, el.y), hipL: P(-9, hy), hipR: P(9, hy), ankleL: P(-6, ay), ankleR: P(6, ay)))
}
for (sh, ch, ar, le, px) in [(42.0, 29.0, 8.5, 0.30, 7.0), (42.0, 29.0, 8.5, 0.45, 7.0), (42.0, 29.0, 8.5, 0.30, 5.0), (45.0, 31.0, 9.5, 0.35, 7.0)] {
    let (m, j) = person(shoulder: sh, chest: ch, arm: ar, lean: le, pxPerCm: px)
    let r = BodyMeasure.front(m, j, height: 172)
    print(String(format: "  Scan: Schultern %.1f (echt %.1f), Brust %.1f (%.1f), Oberarm %.1f (%.1f)", r?.shoulders ?? -1, sh, r?.chest ?? -1, ch, r?.arm ?? -1, ar))
    check(near(r?.shoulders, sh, 1.2), "Schultern \(String(describing: r?.shoulders))")
    check(near(r?.chest, ch, 1.0), "Brust \(String(describing: r?.chest))")
    check(near(r?.arm, ar, 0.6), "Oberarm \(String(describing: r?.arm))")
    let o = BodyMeasure.outline(m, j, height: 172)
    let ys = stride(from: 1, to: o.count, by: 2).map { o[$0] }
    check(o.count == 360 && near(ys.max(), 172, 4) && near(ys.min(), 0, 2), "Umriss \(o.count) \(ys.max() ?? 0) \(ys.min() ?? 0)")
}
let far = person(shoulder: 42, chest: 29, arm: 8.5, lean: 0.3, pxPerCm: 7)
var noFeet = far.1; noFeet.ankleL = nil; noFeet.ankleR = nil
check(BodyMeasure.front(far.0, noFeet, height: 172) == nil, "Ohne Füße kein Maßstab, kein Ergebnis")
let e1 = BodyEntry(day: Day(2026, 12, 23), height: 172, metrics: BodyMetrics(shoulders: 42), spread: 0.4, front: [], side: [])
var e2 = e1; e2.metrics.shoulders = 42.6; check(BodyMeasure.change(e1, e2, \.shoulders)!.sure == false, "0,6 cm ist noch Messrauschen")
e2.metrics.shoulders = 44; check(BodyMeasure.change(e1, e2, \.shoulders)!.sure, "2 cm ist echt")

// MARK: Gesicht: Vergleich mit dem Startfoto
func face(_ dd: Int, _ e: Double, _ sk: Double, guided: Bool = true) -> FaceEntry { FaceEntry(day: Day(2026, 12, 23) + dd, angle: .front, guided: guided, file: "x", metrics: FaceMetrics(eyes: e, skin: sk, hair: 3 + Double(dd) * 0.04)) }
let fs = (0..<20).map { face($0, 8 - Double($0) * 0.15, 2.0) }
let ce = FaceTrend.change(.eyes, from: fs[0], faces: fs)!
check(ce.value > 20 && ce.sure && ce.words == "heller als am Start", "Augen besser \(ce)")
check(FaceTrend.change(.skin, from: fs[0], faces: fs)!.sure == false, "Haut unverändert")
check(near(FaceTrend.change(.hair, from: fs[0], faces: fs)!.value, 0.68, 0.1), "Haare in cm")
check(FaceTrend.change(.hair, from: face(-300, 8, 2, guided: false), faces: fs) == nil, "Haare nicht mit alten Fotos vergleichen")

// MARK: Speichern und laden
let enc = JSONEncoder(), dec = JSONDecoder()
let back = try! dec.decode(AppData.self, from: enc.encode(sim)); check(back == sim, "Speichern und laden")

print(failed == 0 ? "\(passed) Prüfungen ok" : "\(failed) von \(failed + passed) fehlgeschlagen")
exit(failed == 0 ? 0 : 1)
