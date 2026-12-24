import Foundation

struct DayPlan: Equatable, Identifiable {
    var day: Day
    var kind: DayKind
    var focus: Focus?
    var place: Place
    var done: Bool
    var id: Int { day.index }
}

enum Planner {
    /// Brust und Rücken wechseln sich ab, egal ob ein Tag ausfällt. So kommt jeder Bereich gleich oft dran.
    static func nextFocus(_ data: AppData, before day: Day) -> Focus {
        data.sessions.filter { $0.day < day }.max { $0.day < $1.day }?.focus.other ?? .push
    }

    static func week(_ data: AppData, containing today: Day) -> [DayPlan] {
        let monday = today.weekStart
        return days(data, from: monday, count: 7, today: today)
    }

    static func days(_ data: AppData, from first: Day, count: Int, today: Day) -> [DayPlan] {
        var next = nextFocus(data, before: min(first, today))
        return (0..<count).map { i in
            let day = first + i
            let kind = data.week[day.weekday]
            let place = data.place(on: day)
            if let s = data.session(on: day) {
                next = s.focus.other
                return DayPlan(day: day, kind: kind, focus: s.focus, place: s.place, done: true)
            }
            if day < today { return DayPlan(day: day, kind: kind, focus: nil, place: place, done: false) }
            guard kind.trains else { return DayPlan(day: day, kind: kind, focus: nil, place: place, done: false) }
            let f = next
            next = f.other
            return DayPlan(day: day, kind: kind, focus: f, place: place, done: false)
        }
    }

    static func plan(_ data: AppData, on day: Day, today: Day) -> DayPlan {
        days(data, from: day < today ? day : today, count: max(1, day - min(day, today) + 1), today: today).last!
    }

    /// Die Übungen eines Trainings, mit deinen Tauschwünschen
    static func exercises(_ data: AppData, _ focus: Focus, _ place: Place) -> [Exercise] {
        var seen = Set<String>()
        return Library.base(focus, place).compactMap { id in
            var pick = data.swaps[id] ?? id
            if !Library.available(pick, at: place) { pick = id }
            guard seen.insert(pick).inserted else { return nil }
            return Library.get(pick)
        }
    }

    static func minutes(_ list: [Exercise], _ data: AppData, _ doses: [Dose]? = nil) -> Int {
        let sec = list.enumerated().reduce(0) { sum, x in
            let e = x.element, sets = doses?[x.offset].sets ?? e.sets
            let work = e.kind == .hold ? data.state(e.id).target : 40
            return sum + sets * work + (sets - 1) * e.rest + 60
        }
        return Int((Double(sec) / 60 / 5).rounded()) * 5
    }
}

enum Progression {
    struct Outcome: Equatable {
        var state: ExerciseState
        var message: String
        var better: Bool
    }

    static func unit(_ e: Exercise, _ n: Int) -> String { e.kind == .hold ? "\(n) Sekunden" : "\(n) Wiederholungen" }

    static func loadText(_ e: Exercise, _ load: Double) -> String {
        e.note.isEmpty ? "\(Num.de(load)) kg" : "\(Num.de(load)) kg \(e.note)"
    }

    /// Erst mehr Wiederholungen, dann mehr Gewicht. Hattest du am Ende noch viel Luft, geht es gleich zwei Schritte hoch.
    static func next(_ e: Exercise, _ s: ExerciseState, _ log: ExerciseLog) -> Outcome {
        if log.light == true, log.pain != true, !log.sets.isEmpty {
            return Outcome(state: s, message: "Locker trainiert, nächstes Mal geht es normal weiter", better: false)
        }
        let one = step(e, s, log)
        guard one.better, e.kind != .hold, let last = log.sets.last?.reps, last >= s.target + 3 else { return one }
        var l = log
        l.sets = l.sets.map { SetLog(reps: max($0.reps, one.state.target), load: $0.load, level: $0.level) }
        let two = step(e, one.state, l)
        return two.better ? Outcome(state: two.state, message: two.message + ", zwei Schritte auf einmal", better: true) : one
    }

    private static func step(_ e: Exercise, _ s: ExerciseState, _ log: ExerciseLog) -> Outcome {
        var n = s
        let reps = log.sets.map(\.reps)
        guard !reps.isEmpty else { return Outcome(state: s, message: "Ausgelassen, bleibt gleich", better: false) }

        if log.pain == true {
            if e.kind == .weight {
                n.load = max(e.step, ((s.load * 0.9) / e.step).rounded(.down) * e.step)
            } else {
                n.level = 0
            }
            n.target = e.lo
            n.hold = 2
            n.stall = 0
            let what = e.kind == .weight ? loadText(e, n.load) : "die leichte Variante"
            return Outcome(state: n, message: "Nächstes Mal \(what), bis es zweimal ruhig bleibt", better: false)
        }

        let all = reps.count >= (log.planned ?? e.sets) && reps.allSatisfy { $0 >= s.target }
        if all {
            n.stall = 0
            if s.hold > 0 {
                n.hold = s.hold - 1
                let left = n.hold
                return Outcome(state: n, message: left == 0 ? "Ab dem nächsten Mal wird wieder gesteigert" : "Noch \(left) ruhiges Training, dann wird gesteigert", better: false)
            }
            if s.target < e.hi {
                let up = e.kind == .hold ? Int(e.step) : 1
                n.target = min(e.hi, s.target + up)
                return Outcome(state: n, message: "Nächstes Mal \(unit(e, n.target))", better: true)
            }
            if e.kind == .weight {
                n.load = s.load + e.step
                n.target = e.lo
                return Outcome(state: n, message: "Nächstes Mal \(loadText(e, n.load))", better: true)
            }
            if s.level + 1 < e.levels.count {
                n.level = s.level + 1
                n.target = e.lo
                return Outcome(state: n, message: "Nächste Stufe: \(e.levels[n.level])", better: true)
            }
            return Outcome(state: n, message: "Obergrenze erreicht. Tausch die Übung, dann geht es weiter hoch.", better: false)
        }

        if (reps.min() ?? 0) < e.lo {
            n.stall = s.stall + 1
            if n.stall >= 2 {
                n.stall = 0
                if e.kind == .weight, s.load - e.step >= e.step {
                    n.load = s.load - e.step
                    n.target = e.lo
                    return Outcome(state: n, message: "Eine Stufe leichter: \(loadText(e, n.load))", better: false)
                }
                if s.level > 0 {
                    n.level = s.level - 1
                    n.target = max(e.lo, e.hi - 2)
                    return Outcome(state: n, message: "Eine Stufe leichter: \(e.levels[n.level])", better: false)
                }
                n.target = max(1, reps.reduce(0, +) / reps.count)
                return Outcome(state: n, message: "Neues Ziel: \(unit(e, n.target))", better: false)
            }
        }
        return Outcome(state: n, message: "Gleich nochmal, dann klappt es", better: false)
    }

    /// Welche Scheiben auf eine Seite kommen. Vorrat pro Seite: 10, 5, 5, 2,5, 1,25
    static func plates(_ perSide: Double) -> [Double]? {
        var left = (perSide * 100).rounded() / 100
        var out: [Double] = []
        for p in [10, 5, 5, 2.5, 1.25] as [Double] where left >= p - 0.001 {
            out.append(p)
            left -= p
        }
        return abs(left) < 0.01 ? out : nil
    }
}

enum Strength {
    /// Vergleichszahl für einen Satz. Bei Gewicht: geschätztes Maximum für eine Wiederholung (Epley-Formel).
    static func score(_ e: Exercise, _ s: SetLog) -> Double? {
        guard e.kind != .hold, s.reps > 0 else { return nil }
        let reps = Double(min(s.reps, 30))
        if e.kind == .weight { return s.load * (1 + reps / 30) }
        // Eine Stufe schwerer startet da, wo die alte aufgehört hat
        let jump = (1 + Double(e.hi) / 30) / (1 + Double(e.lo) / 30)
        return (1 + reps / 30) * pow(jump, Double(s.level))
    }

    struct Point: Equatable { var day: Day; var value: Double }

    static func series(_ data: AppData, _ id: String) -> [Point] {
        let e = Library.get(id)
        return data.sessions.sorted { $0.day < $1.day }.compactMap { s in
            // Lockere Tage sind Absicht und kein Rückschritt
            guard let log = s.logs.first(where: { $0.id == id }), log.light != true,
                  let best = log.sets.compactMap({ score(e, $0) }).max() else { return nil }
            return Point(day: s.day, value: best)
        }
    }

    /// Veränderung in Prozent seit dem ersten Training mit dieser Übung
    static func change(_ data: AppData, _ id: String) -> Double? {
        let p = series(data, id)
        guard p.count >= 2, let a = p.first?.value, let b = p.last?.value, a > 0 else { return nil }
        return (b / a - 1) * 100
    }

    static func changes(_ data: AppData) -> [(exercise: Exercise, change: Double)] {
        Library.all.compactMap { e in change(data, e.id).map { (e, $0) } }
    }

    /// Was du beim letzten Mal geschafft hast
    static func last(_ data: AppData, _ id: String, before day: Day) -> ExerciseLog? {
        data.sessions.filter { $0.day < day }.sorted { $0.day < $1.day }
            .compactMap { s in s.logs.first { $0.id == id && !$0.sets.isEmpty } }.last
    }

    /// Zum ersten Mal mit diesem Gewicht oder auf dieser Stufe
    static func milestone(_ data: AppData, _ log: ExerciseLog) -> String? {
        let e = Library.get(log.id), old = data.sessions.flatMap(\.logs).filter { $0.id == log.id }.flatMap(\.sets)
        guard log.light != true, !old.isEmpty else { return nil }
        if e.kind == .weight {
            guard let now = log.sets.filter({ $0.reps >= e.lo }).map(\.load).max(), let top = old.map(\.load).max(), now > top + 0.01 else { return nil }
            return "Zum ersten Mal mit \(Progression.loadText(e, now))"
        }
        guard let now = log.sets.map(\.level).max(), let top = old.map(\.level).max(), now > top, e.levels.indices.contains(now) else { return nil }
        return "Zum ersten Mal: \(e.levels[now])"
    }

    static func overall(_ data: AppData) -> Double? {
        let c = changes(data).map(\.change)
        return c.isEmpty ? nil : c.reduce(0, +) / Double(c.count)
    }
}

/// Die Linie auf dem Startbildschirm: Jeder Haken hebt sie ein Stück.
enum Ascent {
    struct Shape: Equatable {
        /// 0…1 auf der Zeitachse, 0…1 nach oben
        var done: [(x: Double, y: Double)]
        var todayX: Double
        /// Anteil der Haken, die bis heute drin waren
        var share: Double
        var ticks: Int

        static func == (l: Shape, r: Shape) -> Bool {
            l.ticks == r.ticks && l.todayX == r.todayX && l.share == r.share && l.done.count == r.done.count
        }
    }

    static func planned(_ data: AppData, _ day: Day) -> Int {
        2 + (data.week[day.weekday].trains ? 1 : 0) + (cares(data, day) ? 1 : 0)
    }

    /// Gehört die Pflege an diesem Tag schon dazu?
    static func cares(_ data: AppData, _ day: Day) -> Bool { data.care.map { day >= $0.from } ?? false }

    static func cared(_ data: AppData, _ day: Day) -> Bool { !(data.checks[day.iso]?.care ?? []).isEmpty }

    static func ticks(_ data: AppData, _ day: Day) -> Int {
        (data.hasFace(on: day) ? 1 : 0)
            + (data.checks[day.iso]?.creatine == true ? 1 : 0)
            + (data.session(on: day) != nil ? 1 : 0)
            + (cares(data, day) && cared(data, day) ? 1 : 0)
    }

    /// Foto, Kreatin, Pflege und Training, falls eins dran war
    static func full(_ data: AppData, _ day: Day) -> Bool {
        data.hasFace(on: day) && data.checks[day.iso]?.creatine == true && (!cares(data, day) || cared(data, day)) && ticks(data, day) >= planned(data, day)
    }

    /// Jeder volle Tag wird ein Stern über dem Berg
    static func stars(_ data: AppData) -> [Int] {
        data.checks.compactMap { k, v in v.star == true ? Day(iso: k)?.index : nil }.sorted()
    }

    static func shape(_ data: AppData, today: Day) -> Shape {
        let first = data.startDay
        let span = max(1, data.goalDay - first)
        var total = 0
        for i in 0..<span { total += planned(data, first + i) }
        let goal = Double(max(1, total))
        var sum = 0, should = 0
        var line: [(x: Double, y: Double)] = [(0, 0)]
        let end = min(max(today, first), data.goalDay)
        for i in 0...(end - first) {
            let d = first + i
            sum += ticks(data, d)
            if d < today { should += planned(data, d) }
            line.append((Double(i + 1) / Double(span), min(1, Double(sum) / goal)))
        }
        let before = sum - ticks(data, today)
        return Shape(done: line, todayX: Double(end - first) / Double(span),
                     share: should == 0 ? 1 : min(1, Double(before) / Double(should)), ticks: sum)
    }
}

/// Wie viele Sätze pro Woche zusammenkommen
enum Volume {
    struct Week: Equatable, Identifiable {
        var monday: Day
        var sets: Int
        var light: Bool
        var id: Int { monday.index }
    }

    static func weeks(_ data: AppData, until today: Day, count: Int = 8) -> [Week] {
        let here = today.weekStart, first = data.sessions.map(\.day).min()?.weekStart ?? here
        return (0..<count).reversed().compactMap { i in
            let m = here - 7 * i
            guard m >= first else { return nil }
            let s = data.sessions.filter { $0.day >= m && $0.day < m + 7 }
            return Week(monday: m, sets: s.flatMap(\.logs).reduce(0) { $0 + $1.sets.count }, light: !s.isEmpty && s.allSatisfy { $0.light == true })
        }
    }
}
