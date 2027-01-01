import Foundation

// Läuft ohne Xcode: swiftc Ascend/Core/*.swift CoreTests/*.swift -o t && ./t
var failed = 0, passed = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    if ok { passed += 1 } else { failed += 1; print("FEHLER Zeile \(line): \(what)") }
}
func near(_ a: Double?, _ b: Double, _ tol: Double) -> Bool { a.map { abs($0 - b) <= tol } ?? false }

struct Rng: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; let x = (s ^ (s >> 33)) &* 0xff51afd7ed558ccd; return x ^ (x >> 29) } }
func gauss(_ g: inout Rng) -> Double { let u = Double.random(in: 1e-9..<1, using: &g), v = Double.random(in: 0..<1, using: &g); return (-2 * log(u)).squareRoot() * cos(2 * .pi * v) }

// ./t care prüft nur die Pflege, ohne die langen Simulationen
let parts: [String: @MainActor () -> Void] = [
    "workout": testWorkout, "storage": testStorage, "plan": { testPlan() }, "health": { testHealth() }, "care": { testCare() }, "food": { testFood() }, "story": { testStory(); testProfile() }, "recap": { testRecap() }, "records": testRecords, "warmup": { testWarmup() }, "skill": { testSkill() }, "tiles": { testTiles() }, "poses": { testPoses() }, "eaten": { testEaten() }, "bedtime": { testBedtime() }, "hair": { testHair() }, "news": { testNews() }, "phases": { testPhases() }, "posture": testPosture, "skin": testSkin,
    "lamp": testLamp,
    "skintips": testSkintips, "skinplan": { testSkinPlan() }, "clogged": { testClogged() },
    "wake": { testWake() },
    "push": { testPush() },
    "pants": { testPants() },
    "sums": { testSums() },
    "coach": testCoach,
    "nod": { testNod() },
    "skinpage": { testSkinPage() }, "rear": { testRear() }, "level": testLevel,
]
func run(_ names: [String]) {
    MainActor.assumeIsolated {
        for n in names { if let t = parts[n] { t() } else { check(false, "Teil \(n) gibt es nicht") } }
    }
}
func finish() -> Never {
    print(failed == 0 ? "\(passed) Prüfungen ok" : "\(failed) von \(failed + passed) fehlgeschlagen")
    exit(failed == 0 ? 0 : 1)
}
if CommandLine.arguments.count > 1 {
    run(Array(CommandLine.arguments.dropFirst()))
    finish()
}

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
check(Num.change(6.4) == "+6\u{00A0}%" && Num.change(-0.2) == "0\u{00A0}%", "Veränderung \(Num.change(-0.2))")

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

// MARK: Umgerechnete Fotos aus älteren Versionen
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
        check(worst < 0.05, "Umrechnen aus \(near) cm trifft auf \(worst) cm genau")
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
    let r = Perspective.warp(PixelImage(w: 512, h: 680, px: px)) { Perspective.source($0, $1, from: near) }
    check(r.px[(b.1 * 512 + b.0) * 4] > 200 && b.0 - a.0 > 8, "Punkt am Rand landet richtig (\(a) nach \(b))")
    check(r.px[(300 * 512 + 256) * 4] == 60, "Fläche bleibt gleichmäßig")
    // Und wieder zurück: So werden Fotos aus älteren Versionen wieder wie aus der Kamera
    let back = Perspective.restore(r, from: near)
    check(back.px[(a.1 * 512 + a.0) * 4] > 200 && back.px[(b.1 * 512 + b.0) * 4] < 90, "Zurückgerechnet sitzt der Punkt wieder am alten Platz")
    for d in [31.0, 48, 70] {
        var off = 0.0
        for x in stride(from: -9.0, through: 9, by: 1.5) { for y in stride(from: -8.0, through: 12, by: 2) {
            let t = Perspective.target(x, y, from: d), s = Perspective.source(t.x, t.y, from: d)
            off = max(off, hypot(s.x - x, s.y - y))
        } }
        check(off < 0.02, "Hin und zurück aus \(d) cm trifft auf \(off) cm genau")
    }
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
var x = Progression.next(bench, s, log(bench, [8, 7, 6, 5], s)); check(x.state.load == 20 && x.state.stall == 2, "Einmal schlecht")
x = Progression.next(bench, x.state, log(bench, [8, 7, 6, 5], x.state)); check(x.state.load == 18.75, "Zweimal schlecht: leichter")
x = Progression.next(bench, s, log(bench, [8, 8], s, pain: true)); check(x.state.load == 17.5 && x.state.hold == 2, "Schulter: leichter \(x.state)")
s = ExerciseState(load: 0, target: 25); x = Progression.next(push, s, log(push, [25, 25, 25, 25], s)); check(x.state.level == 1 && x.state.target == 12, "Nächste Stufe")
s = ExerciseState(load: 0, target: 45); x = Progression.next(plank, s, log(plank, [45, 45, 45], s)); check(x.state.target == 50, "Plank länger")
x = Progression.next(plank, s, log(plank, [], s)); check(x.state == s, "Ausgelassen")
check(Progression.stock == [10, 10, 5, 5, 2.5, 1.25] && Rack.full == 33.75, "Scheiben seit Weihnachten, die einzelne 15er bleibt liegen \(Progression.stock)")
check(Progression.plates(18.75)! == [10, 5, 2.5, 1.25] && Progression.plates(20)! == [10, 10] && Progression.plates(27.5)! == [10, 10, 5, 2.5], "Scheiben")
check(Progression.plates(35) == nil && Progression.plates(12) == nil, "Mehr als da ist, oder krumm")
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
var forms: [Form: Int] = [:], phases = Set<Int>(), longest = 0, lightWeeks = Set<Int>()
while day < sim.goalDay {
    // Nächte wie bei dir: im Schnitt 7,6 Stunden, mal besser, mal schlechter
    let night = gauss(&g)
    sim.health[day.iso] = HealthDay(sleep: 7.6 + night * 0.8, restingHR: (58 - night * 0.8 + gauss(&g) * 1.4).rounded(), respiration: 15.5 + gauss(&g) * 0.4, hrv: nil, steps: 9000)
    let p = Planner.plan(sim, on: day, today: day)
    if let f = p.focus, Double.random(in: 0..<1, using: &g) < 0.85 {
        let form = 1 + gauss(&g) * 0.02 + night * 0.01
        let ready = Readiness.of(sim, on: day), phase = Block.phase(sim, on: day)
        let list = Planner.exercises(sim, f, p.place), doses = Dosing.doses(sim, list, form: ready.form, phase: phase)
        forms[ready.form, default: 0] += 1; phases.insert(phase.index); if phase.light { lightWeeks.insert(day.weekStart.index) }
        longest = max(longest, Planner.minutes(list, sim, doses))
        var logs: [ExerciseLog] = []
        for (e, q) in zip(list, doses) {
            let st = sim.state(e.id)
            var with = st; with.load = q.load
            let r = (0..<q.sets).map { k in q.open && k == q.sets - 1 ? max(1, possible(e, with, k, form)) : min(st.target, possible(e, with, k, form)) }
            var lg = ExerciseLog(id: e.id, target: st.target, sets: r.map { SetLog(reps: $0, load: q.load, level: st.level) })
            lg.planned = q.sets; lg.light = q.light ? true : nil
            logs.append(lg)
            sim.states[e.id] = Progression.next(e, st, lg).state
            count[e.id, default: 0] += 1
        }
        sim.sessions.append(Session(day: day, focus: f, place: p.place, minutes: 40, logs: logs, light: doses.contains(where: \.light)))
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
print("  Tagesform an Trainingstagen: voll \(forms[.strong] ?? 0), normal \(forms[.normal] ?? 0), locker \(forms[.easy] ?? 0). Leichte Wochen: \(lightWeeks.count). Längstes Training \(longest) Minuten")
check(phases == Set(0..<5), "Alle Wochen im Block kommen vor")
check((3...7).contains(lightWeeks.count), "Leichte Woche alle fünf Wochen: \(lightWeeks.count)")
check(longest <= 60, "Kein Training über 60 Minuten: \(longest)")
check(abs((n[.push] ?? 0) - (n[.pull] ?? 0)) <= 1, "Brust und Rücken gleich oft")
check(sim.state("bench").load >= 21.25 && sim.state("row").load >= 13.75, "Gewicht wächst mit der Kraft")
check((10...40).contains(Strength.overall(sim)!), "Kraft steigt plausibel: \(Strength.overall(sim)!)")

// MARK: Tagesform
do {
    let t = Day(2026, 12, 23)
    var a = AppData(startDay: Day(2026, 10, 1)); a.week = Array(repeating: .rest, count: 7)
    check(Readiness.of(a, on: t).score == nil && Readiness.of(a, on: t).form == .normal, "Ohne Werte: normal")
    a.health[t.iso] = HealthDay(sleep: 8.8)
    check(Readiness.of(a, on: t).form == .strong, "Ausgeschlafen ohne Normalwerte")
    a.health[t.iso] = HealthDay(sleep: 5.2)
    check(Readiness.of(a, on: t).form == .easy, "Kurze Nacht ohne Normalwerte")
    for i in 1...50 { a.health[(t - i).iso] = HealthDay(sleep: 7.6 + Double(i % 5 - 2) * 0.3, restingHR: 58 + Double(i % 3 - 1), respiration: 15.4) }
    func form(_ s: Double, _ hr: Double) -> DayForm { a.health[t.iso] = HealthDay(sleep: s, restingHR: hr, respiration: 15.4); return Readiness.of(a, on: t) }
    check(form(8.6, 57).form == .strong, "Gute Nacht: voll (\(form(8.6, 57).score!))")
    check(form(7.5, 58).form == .normal, "Normale Nacht: normal (\(form(7.5, 58).score!))")
    check(form(5.8, 60).form == .easy, "Schlechte Nacht: locker (\(form(5.8, 60).score!))")
    let ill = form(7.5, 68)
    check(ill.sick && ill.form == .easy && ill.score! <= 25, "Kranker Puls: Pause")
    a.formFor = [t.iso: .strong]
    check(Readiness.of(a, on: t).form == .strong && !Readiness.of(a, on: t).sick && Readiness.of(a, on: t).chosen, "Deine Wahl gilt")
    a.formFor = nil
    a.week = Array(repeating: .both, count: 7); let tired = form(7.5, 58).score!; a.week = Array(repeating: .rest, count: 7)
    check(tired < form(7.5, 58).score!, "Fußball gestern senkt die Tagesform")

    // Block aus fünf Wochen
    var b = AppData(startDay: mon)
    check(Block.phase(b, on: mon).index == 0, "Start bei Woche 1")
    func train(_ week: Int, _ times: Int) { for i in 0..<times { b.sessions.append(Session(day: mon + week * 7 + i * 2, focus: .push, place: .home, minutes: 40, logs: [])) } }
    for w in 0..<5 { check(Block.phase(b, on: mon + w * 7 + 1).index == w, "Woche \(w + 1)"); train(w, 3) }
    check(Block.phase(b, on: mon + 35).index == 0, "Nach der leichten Woche von vorn")
    train(5, 1)
    check(Block.phase(b, on: mon + 42).index == 0, "Eine Woche mit nur einem Training zählt nicht")
    train(6, 2)
    check(Block.phase(b, on: mon + 49).index == 1 && Block.phase(b, on: mon + 56).index == 0, "Nach einer Woche Pause von vorn")

    // Dosis
    let c = AppData(startDay: mon), list = Planner.exercises(c, .push, .home)
    let base = Dosing.doses(c, list, form: .normal, phase: .init(index: 0)), third = Dosing.doses(c, list, form: .normal, phase: .init(index: 2))
    check(zip(base, list).allSatisfy { $0.0.sets == $0.1.sets && !$0.0.open }, "Woche 1 normal")
    check(third.map(\.sets).reduce(0, +) == base.map(\.sets).reduce(0, +) + 2, "Woche 3 hat mehr Sätze")
    var ready = c; ready.states["bench"] = ExerciseState(load: 20, target: 8)
    let full = Dosing.doses(ready, list, form: .strong, phase: .init(index: 1))
    check(full[0].sets == list[0].sets + 1 && full[1].sets == list[1].sets + 1 && full[1].open && !full[4].open, "Voll: mehr Sätze und offener letzter Satz")
    check(!full[0].open && !full[2].open && !Dosing.mayOpen(Library.get("floorPress")), "Unter der Stange und bei der Schulter nie bis ans Limit")
    let soft = Dosing.doses(ready, list, form: .easy, phase: .init(index: 1))
    check(soft[0].light && soft[0].sets == 2 && soft[0].load == 17.5, "Locker: weniger Sätze und Gewicht (\(soft[0]))")
    check(Dosing.doses(ready, list, form: .strong, phase: .init(index: 4)).allSatisfy(\.light), "In der leichten Woche bleibt es leicht")
    check(!Dosing.doses(c, list, form: .strong, phase: .init(index: 1))[0].open == (c.state("bench").hold > 0), "Gereizte Schulter bekommt nichts dazu")
    print("  \(Dosing.summary(full, list)) | \(Dosing.summary(soft, list)) | \(Dosing.summary(third, list)) | \(Dosing.summary(base, list))")

    // Ausblick bis zum Zieltag
    let bars = Block.outlook(b, today: mon + 49)
    check(bars.filter(\.now).count == 1 && bars[7].now && bars.last!.height > bars.first!.height, "Ausblick zeigt diese Woche")
    check(bars.count == (b.goalDay.weekStart - mon) / 7 + 1, "Ausblick geht bis zum Zieltag: \(bars.count) Wochen")
    check(bars.allSatisfy { $0.height > 0 && $0.height <= 1.0001 }, "Balken passen ins Bild: \(bars.map(\.height).max()!)")
    check(bars[7].light == Block.phase(b, on: mon + 49).light, "Leichte Woche stimmt überein")
    check(Block.outlook(AppData(startDay: mon), today: mon).first!.now, "Ausblick am ersten Tag")

    // Sterne
    var sky = AppData(startDay: mon)
    sky.faces.append(FaceEntry(day: mon, angle: .front, guided: true, file: "a")); sky.checks[mon.iso] = DayChecks(creatine: true)
    check(Ascent.full(sky, mon) == !sky.week[0].trains, "Ohne Training reicht Foto und Kreatin")
    sky.week[0] = .training; check(!Ascent.full(sky, mon), "Am Trainingstag fehlt noch das Training")
    sky.sessions.append(Session(day: mon, focus: .push, place: .home, minutes: 40, logs: [])); check(Ascent.full(sky, mon), "Alles drin")
    sky.checks[mon.iso]!.star = true; check(Ascent.stars(sky) == [mon.index], "Ein Stern")
    sky.care = Care(from: mon); check(Ascent.planned(sky, mon) == 4 && Ascent.planned(sky, mon - 1) < 4 && !Ascent.full(sky, mon), "Mit Pflege fehlt noch ein Haken")
    sky.checks[mon.iso]!.care = [.workout]; check(Ascent.full(sky, mon), "Mit Pflege ist alles drin")
    check((try? JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(sky))) == sky, "Pflege wird gespeichert")

    // Zuletzt und Sätze pro Woche
    var hist = AppData(startDay: mon)
    func bench(_ load: Double, _ reps: [Int], light: Bool? = nil) -> ExerciseLog { ExerciseLog(id: "bench", target: 8, sets: reps.map { SetLog(reps: $0, load: load, level: 0) }, light: light) }
    hist.sessions = [Session(day: mon, focus: .push, place: .home, minutes: 40, logs: [bench(18.75, [8, 8, 7, 6])]), Session(day: mon + 3, focus: .push, place: .home, minutes: 40, logs: [bench(16.25, [8, 8, 8], light: true)], light: true)]
    check(Strength.last(hist, "bench", before: mon + 3)!.sets.map(\.reps) == [8, 8, 7, 6] && Strength.last(hist, "bench", before: mon) == nil, "Letztes Mal")
    check(Volume.weeks(hist, until: mon + 8).map(\.sets) == [7, 0], "Sätze pro Woche")

    // Steigerung mit Tagesform
    let e = Library.get("curl"), st = ExerciseState(load: 12.5, target: 9)
    func lg(_ r: [Int], planned: Int? = nil, light: Bool? = nil) -> ExerciseLog { ExerciseLog(id: "curl", target: 9, sets: r.map { SetLog(reps: $0, load: 12.5, level: 0) }, planned: planned, light: light) }
    check(Progression.next(e, st, lg([9, 9, 9])).state.target == 10, "Ein Schritt")
    check(Progression.next(e, st, lg([9, 9, 12])).state.target == 11, "Viel Luft: zwei Schritte")
    check(Progression.next(e, st, lg([9, 9, 9], planned: 4)).state.target == 9, "Ein geplanter Satz fehlt")
    check(Progression.next(e, st, lg([5, 5], light: true)).state == st, "Locker ist kein Rückschritt")
    let top = ExerciseState(load: 12.5, target: e.hi)
    let jump = Progression.next(e, top, lg(Array(repeating: e.hi + 3, count: 3)))
    check(jump.state.load == 12.5 + e.step && jump.state.target == e.lo + 1, "Zwei Schritte über die Gewichtsgrenze: \(jump.state)")
}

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
let rp = Report.week(sim, monday: Day(2027, 3, 1), today: Day(2027, 3, 7)); print("  \(rp.lead)"); rp.changed.forEach { g in print("   + \(g.title): \(g.lines.map { "\($0.text) \($0.value)" }.joined(separator: ", "))\(g.more > 0 ? ", und \(g.more) weitere" : "")") }; rp.next.forEach { print("   >", $0.text, $0.note, $0.value) }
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

// MARK: Gesicht: Vergleich mit den ersten Fotos
func face(_ dd: Int, _ e: Double, _ sk: Double, guided: Bool = true, light: Double? = 0.2, hair: Double? = nil) -> FaceEntry { FaceEntry(day: Day(2026, 12, 23) + dd, angle: .front, guided: guided, file: "x", metrics: FaceMetrics(eyes: e, skin: sk, hair: hair ?? 3 + Double(dd) * 0.04, light: light)) }
do {
    let fs = (0..<30).map { face($0, 10 - Double($0) * 0.1, 2.0) }
    let ce = FaceTrend.change(.eyes, faces: fs)!
    check(near(ce.value, 27.3, 0.5) && ce.sure && ce.words == "heller als am Anfang", "Augen besser \(ce)")
    check(FaceTrend.change(.skin, faces: fs)!.sure == false, "Haut unverändert")
    check(near(FaceTrend.change(.hair, faces: fs)!.value, 1.0, 0.01) && FaceTrend.change(.hair, faces: fs)!.sure, "Haare in cm")
    // Genau das ging schief: zweiter Tag, Sonne von der Seite, nasse Haare
    let bad = [face(0, 12, 2.4, hair: 4.5), face(1, 9, 2.2, light: 1.1), face(2, 6, 2, light: 4.2, hair: 3)]
    check(FaceTrend.Kind.allCases.allSatisfy { FaceTrend.change($0, faces: bad) == nil }, "Nach drei Tagen keine Zahlen")
    let sun = (0..<30).map { face($0, 10, 2, light: 1.4) }
    check(FaceTrend.Kind.allCases.allSatisfy { FaceTrend.change($0, faces: sun) == nil } && FaceTrend.missing(sun) == 6, "Schiefes Licht zählt nie")
    check(FaceTrend.change(.eyes, faces: (0..<30).map { face($0, 10, 2, light: nil) }) == nil, "Alte Fotos ohne Angabe zum Licht auch nicht")
    check(FaceTrend.change(.eyes, faces: Array(fs.prefix(6))) == nil && FaceTrend.change(.eyes, faces: Array(fs.prefix(7))) != nil && FaceTrend.missing(Array(fs.prefix(4))) == 2 && FaceTrend.missing(fs) == 0, "Ab sechs Fotos und sechs Tagen")
    check(FaceTrend.change(.hair, faces: Array(fs.prefix(20))) == nil, "Haare erst nach drei Wochen")
    check(FaceTrend.change(.hair, faces: (0..<30).map { face($0, 9, 2, hair: 4 - Double($0) * 0.05) }) == nil, "Haare werden nicht kürzer")
    // Ein Ausreißer am Anfang oder Ende ändert nichts
    var odd = fs; odd[0].metrics.eyes = 30; odd[29].metrics.eyes = 0
    check(abs(FaceTrend.change(.eyes, faces: odd)!.value - ce.value) < 3, "Ein schlechtes Foto kippt nichts")
    check(FaceTrend.change(.eyes, faces: fs.shuffled()) == ce, "Reihenfolge egal")
    check(FaceTrend.change(.eyes, faces: [face(-600, 20, 5, guided: false)] + fs) == ce, "Das Foto von 2025 zählt nicht mit")
    // Licht: gleichmäßig, eine Seite dunkler, zwei Farben
    func lit(_ l: (Int, Int, Int), _ r: (Int, Int, Int)) -> PixelImage {
        var px = [UInt8](repeating: 255, count: 512 * 680 * 4)
        for i in 0..<(512 * 680) { let c = i % 512 < 256 ? l : r; px[i * 4] = UInt8(c.0); px[i * 4 + 1] = UInt8(c.1); px[i * 4 + 2] = UInt8(c.2) }
        return PixelImage(w: 512, h: 680, px: px)
    }
    let skin = (205, 160, 135)
    check(FaceMeasure.light(lit(skin, skin))! < 0.01 && FaceMeasure.light(lit(skin, (190, 148, 125)))! < 0.7, "Gleichmäßiges Licht")
    check(FaceMeasure.light(lit(skin, (130, 100, 85)))! > 1.2 && FaceMeasure.light(lit((225, 160, 100), (170, 150, 165)))! > 2, "Schatten und zwei Lichtfarben fallen auf")
}

// MARK: Speichern und laden
let enc = JSONEncoder(), dec = JSONDecoder()
let back = try! dec.decode(AppData.self, from: enc.encode(sim)); check(back == sim, "Speichern und laden")

// MARK: Report im Einzelnen
do {
    let wed = Day(2026, 12, 23)
    // Erster Tag, noch fast nichts da
    var one = AppData(startDay: wed)
    let first = Report.week(one, monday: wed.weekStart, today: wed)
    check(first.lead == "Deine erste Woche läuft." && first.changed.isEmpty && first.sleep == nil && first.pulse == nil, "Report am ersten Tag: \(first.lead)")
    check(first.ahead.count == 7 && first.ahead[0].day == wed + 1, "Die nächsten sieben Tage")
    check(first.next.map(\.value) == ["heute"], "Am ersten Tag steht der Körper-Scan an: \(first.next)")
    let start = Report.load(one, shown: wed, today: wed)
    print("  Sätze ab dem ersten Tag: \(start.map { $0.planned })")
    check(start.count == 7 && start[0].done == 0 && start[0].planned > 30, "Erste Woche hat schon einen Plan: \(start[0])")
    check(start[1].planned > 60 && start[2].planned > start[1].planned && start[3].planned > start[2].planned && start[4].light && start[4].planned < start[1].planned, "Die Wellen sieht man schon")
    // Ein Training geschafft
    one.sessions.append(Session(day: wed, focus: .push, place: .home, minutes: 40, logs: Planner.exercises(one, .push, .home).map { e in ExerciseLog(id: e.id, target: e.start, sets: (0..<e.sets).map { _ in SetLog(reps: e.start, load: e.load, level: 0) }) }))
    let two = Report.load(one, shown: wed, today: wed)
    check(two[0].done == 16 && two[0].planned == start[0].planned, "Geschafft und geplant ergeben zusammen den Plan: \(two[0])")
    check(Report.week(one, monday: wed.weekStart, today: wed).lead == "1 von 3 Trainings geschafft.", "Die erste Woche zählt ab dem Start: \(Report.week(one, monday: wed.weekStart, today: wed).lead)")
    // Vergangene Wochen zeigen nur, was war
    let old = Report.load(sim, shown: Day(2027, 3, 7), today: Day(2027, 5, 5))
    check(old.count == 7 && old.last!.monday == Day(2027, 3, 1) && old.allSatisfy { $0.done == $0.planned }, "Vergangene Wochen")
    let mid = Report.load(sim, shown: Day(2027, 3, 3), today: Day(2027, 3, 3))
    check(mid.count == 7 && mid.filter { $0.monday > Day(2027, 3, 3) }.count == 2, "Zwei Wochen voraus")
    // Die drei besten Übungen, der Rest als Zahl
    if let g = rp.changed.first(where: { $0.title.hasPrefix("Stärker") }) {
        check(g.lines.count <= 3 && g.lines.allSatisfy { $0.tone == .better && $0.value.hasPrefix("+") }, "Höchstens drei Übungen: \(g.lines.count)")
    }
    // Schlaf gegen die Wochen davor
    var z = AppData(startDay: wed - 60)
    for i in 0..<45 { z.health[(wed - i).iso] = HealthDay(sleep: i <= wed.weekday ? 8.5 : 7.5, restingHR: i <= wed.weekday ? 55 : 58) }
    let n = Report.week(z, monday: wed.weekStart, today: wed)
    check(n.sleep?.value == "8:30" && n.sleep?.note == "im Schnitt, 1:00 Stunden mehr als sonst" && n.sleep?.tone == .better, "Mehr Schlaf: \(String(describing: n.sleep))")
    check(n.pulse?.value == "55" && n.pulse?.tone == .better, "Ruhigerer Puls: \(String(describing: n.pulse))")
    // Nur eine Nacht bekannt
    var y = AppData(startDay: wed); y.health[wed.iso] = HealthDay(sleep: 8, restingHR: 60)
    let solo = Report.week(y, monday: wed.weekStart, today: wed)
    check(solo.sleep?.note == "im Schnitt pro Nacht" && solo.pulse?.note == "am Mittwoch", "Eine einzelne Nacht: \(String(describing: solo.pulse))")
}

// MARK: Ablauf der Installation
do {
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
    func at(_ d: Int, _ h: Int, _ m: Int = 0, month: Int = 12) -> Date { cal.date(from: DateComponents(year: 2026, month: month, day: d, hour: h, minute: m))! }
    let list = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0"><dict><key>Name</key><string>iOS Team Provisioning Profile: de.nicnocc.ascend</string><key>CreationDate</key><date>2026-12-23T21:17:05Z</date><key>ExpirationDate</key><date>2026-12-30T21:17:05Z</date><key>TimeToLive</key><integer>7</integer></dict></plist>
    """
    // So sieht die Datei aus: lesbare Liste mitten in der Signatur
    var file = Data([0x30, 0x82, 0x1f, 0xa3, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x07, 0x02, 0xa0, 0xff, 0x00])
    file.append(Data(list.utf8)); file.append(Data([0xa0, 0x82, 0x0d, 0x3f, 0x30, 0x82, 0x00, 0xff, 0x3c, 0x2f]))
    let end = Expiry.date(in: file)
    check(end == at(30, 22, 17).addingTimeInterval(5), "Ablaufdatum gelesen: \(String(describing: end))")
    check(Expiry.date(in: file.dropFirst(4)) == end, "Auch wenn die Daten nicht bei null anfangen")
    check(Expiry.date(in: Data()) == nil && Expiry.date(in: Data("<?xml kaputt".utf8)) == nil && Expiry.date(in: Data("<?xml ?><plist></plist>".utf8)) == nil, "Kaputte Dateien geben nichts")
    if let end {
        check(Expiry.reminder(for: end, now: at(23, 23), calendar: cal) == at(29, 17), "Einen Tag vorher um 17 Uhr")
        check(Expiry.reminder(for: end, now: at(29, 17, 1), calendar: cal) == nil, "Danach keine Mitteilung mehr")
        check(Expiry.text(end, now: at(23, 23), calendar: cal) == "Läuft bis 30. Dezember" && !Expiry.soon(end, now: at(28, 23), calendar: cal), "Text am Anfang")
        check(Expiry.text(end, now: at(29, 0, 5), calendar: cal) == "Läuft morgen ab" && Expiry.soon(end, now: at(29, 0, 5), calendar: cal), "Text am Tag davor")
        check(Expiry.text(end, now: at(30, 8), calendar: cal) == "Läuft heute ab", "Text am letzten Tag")
        // Ans Sichern erinnern: einen Tag vorher, bis es eine frische Sicherung gibt
        func due(_ saved: Date?, _ now: Date) -> Bool { Expiry.due(end, saved: saved, now: now, calendar: cal) }
        check(!due(nil, at(28, 23)) && due(nil, at(29, 0, 5)) && due(nil, at(30, 20)), "Erst am Tag davor, und auch noch am letzten")
        check(due(at(28, 20), at(29, 9)) && !due(at(29, 9), at(29, 10)) && !due(at(29, 9), at(30, 20)), "Eine alte Sicherung zählt nicht, eine von heute schon")
        check(Expiry.due(end.addingTimeInterval(7 * 86_400), saved: at(29, 9), now: at(30, 9).addingTimeInterval(6 * 86_400), calendar: cal) && !Expiry.due(nil, saved: nil, now: at(29, 9), calendar: cal), "Neu aufgespielt: Eine Woche später wieder")
        check(Expiry.note(saved: false).body.contains("speichere deine Sicherung") && !Expiry.note(saved: true).body.contains("Tippe"), "Was in der Mitteilung steht")
    }
}

run(parts.keys.sorted())
finish()
