import Foundation

struct DayPlan: Equatable, Identifiable {
    var day: Day
    var kind: DayKind
    var focus: Focus?
    var place: Place
    var done: Bool
    /// Krank gemeldet, deshalb Pause
    var ill = false
    var id: Int { day.index }
}

enum Planner {
    /// Brust und Rücken wechseln sich ab, egal ob ein Tag ausfällt. So kommt jeder Bereich gleich oft dran.
    static func nextFocus(_ data: AppData, before day: Day) -> Focus {
        // Zweimal am selben Tag trainiert: Das spätere zählt, es steht weiter hinten
        let past = data.sessions.filter { $0.day < day }, last = past.map(\.day).max()
        return past.last { $0.day == last }?.focus.other ?? .push
    }

    /// So oft pro Woche ist Krafttraining eingeplant
    static func often(_ data: AppData) -> Int { data.week.filter(\.trains).count }

    static func week(_ data: AppData, containing today: Day) -> [DayPlan] {
        let monday = today.weekStart
        return days(data, from: monday, count: 7, today: today)
    }

    static func days(_ data: AppData, from first: Day, count: Int, today: Day) -> [DayPlan] {
        var next = nextFocus(data, before: min(first, today))
        return (0..<count).map { i in
            let day = first + i
            let ill = Sick.on(data, day, today: today), kind = ill ? .rest : data.week[day.weekday]
            let place = data.place(on: day)
            if let s = data.session(on: day) {
                next = s.focus.other
                return DayPlan(day: day, kind: kind, focus: s.focus, place: s.place, done: true)
            }
            // Vergangene, freie und kranke Tage
            guard day >= today, kind.trains else { return DayPlan(day: day, kind: kind, focus: nil, place: place, done: false, ill: ill) }
            let f = next
            next = f.other
            return DayPlan(day: day, kind: kind, focus: f, place: place, done: false)
        }
    }

    static func plan(_ data: AppData, on day: Day, today: Day) -> DayPlan {
        days(data, from: day < today ? day : today, count: max(1, day - min(day, today) + 1), today: today).last!
    }

    /// Die Übungen eines Trainings, mit deinen Tauschwünschen. Die Sätze gehören zum Platz im Plan, damit die Woche auch nach dem Tauschen aufgeht.
    static func exercises(_ data: AppData, _ focus: Focus, _ place: Place) -> [Exercise] {
        let less = often(data) > 5 ? 1 : 0
        var out: [Exercise] = []
        for id in Library.base(focus, place) {
            var pick = data.swaps[id] ?? spare(data, id) ?? id
            if !Library.available(pick, at: place) { pick = id }
            let sets = max(1, Library.get(id).sets - less)
            // Zweimal dieselbe Übung: einmal machen, dafür mit mehr Sätzen
            if let i = out.firstIndex(where: { $0.id == pick }) {
                out[i].sets = min(Dosing.most, out[i].sets + sets)
            } else {
                var e = Library.get(pick)
                e.sets = sets
                out.append(e)
            }
        }
        return out
    }

    /// Hat es an der Schulter gleich wieder gezwickt, springt sechs Brusttage lang eine schonende Übung ein. Tauschst du die, gilt dein Tausch.
    private static func spare(_ data: AppData, _ id: String) -> String? {
        guard data.state(id).hold > 2, let other = Library.gentle(id),
              let last = data.sessions.filter({ s in s.logs.contains { $0.id == id } }).map(\.day).max(),
              data.sessions.filter({ $0.focus == .push && $0.day > last }).count < 6 else { return nil }
        let own = data.swaps[other]
        return own == id || own.map({ !Library.get($0).shoulder }) == true ? own : other
    }

    /// Geschätzte Dauer: fünf Minuten Aufwärmen, Sätze, Pausen und Umbau
    static func minutes(_ list: [Exercise], _ data: AppData, _ doses: [Dose]? = nil) -> Int {
        let sec = list.enumerated().reduce(300) { sum, x in
            let e = x.element, sets = doses?[x.offset].sets ?? e.sets
            let work = e.kind == .hold ? data.state(e.id).target : e.note.contains("je Arm") ? 70 : 40
            return sum + sets * work + (sets - 1) * e.rest + 90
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

    static func loadText(_ e: Exercise, _ load: Double) -> String { Num.with(load, "kg") + (e.note.isEmpty ? "" : " " + e.note) }

    /// Seiten, auf die sich das angezeigte Gewicht verteilt
    private static func sides(_ e: Exercise) -> Double { e.note == "pro Seite" ? 1 : 2 }

    /// Das nächste Gewicht, das sich auflegen lässt. nil, wenn alle deine Scheiben schon drauf sind.
    static func heavier(_ e: Exercise, than load: Double) -> Double? {
        let stock = Rack.stock(e), top = stock.reduce(0, +) * sides(e)
        var next = ((load / e.step).rounded(.down) + 1) * e.step
        while next <= top, plates(next / sides(e), stock) == nil { next += e.step }
        // Hast du schon mehr aufgelegt, gibt es bei dir wohl mehr Scheiben
        return next <= top || load > top ? next : nil
    }

    /// Zehn Prozent weniger, abgerundet auf ein Gewicht, das sich auflegen lässt
    static func lighter(_ e: Exercise, _ load: Double) -> Double { min(load, down(e, load * 0.9)) }

    /// Abgerundet auf das nächste Gewicht, das mit deinen Scheiben aufgeht
    private static func down(_ e: Exercise, _ load: Double) -> Double {
        if e.atDad { return fit(e, load) }
        var x = max(e.step, (load / e.step + 0.001).rounded(.down) * e.step)
        while x > e.step, plates(x / sides(e)) == nil { x -= e.step }
        return x
    }

    /// Bei Papa: das schwerste Gewicht bis hier, das die Scheiben dort hergeben. Liegt nichts so Leichtes da, das leichteste.
    static func fit(_ e: Exercise, _ load: Double) -> Double {
        let all = possible(e)
        return all.last { $0 <= load + 0.001 } ?? all.first ?? load
    }

    /// Alle Gewichte, die sich für diese Übung auflegen lassen, das leichteste zuerst
    private static func possible(_ e: Exercise) -> [Double] {
        var sums: Set<Double> = [0]
        for p in Rack.stock(e) { sums.formUnion(sums.map { $0 + p }) }
        return sums.filter { $0 > 0 }.map { $0 * sides(e) }.sorted()
    }

    /// Plus und Minus von Hand. Bei Papa springt es gleich zum nächsten Gewicht, das dort aufgeht.
    static func nudge(_ e: Exercise, _ load: Double, up: Bool) -> Double {
        if e.atDad, let near = up ? possible(e).first(where: { $0 > load + 0.001 }) : possible(e).last(where: { $0 < load - 0.001 }) { return near }
        return up ? load + e.step : e.atDad ? load : max(e.step, load - e.step)
    }

    /// Bei Papa kann der Sprung zum nächsten Gewicht groß sein. So viele Wiederholungen sollten vorher gehen, damit es danach noch mindestens `lo` werden.
    static func ready(_ e: Exercise, _ load: Double, for next: Double) -> Int {
        guard e.atDad else { return e.hi }
        // Mit etwa 10 kg für die Stange, sonst sähe der Sprung größer aus, als er ist
        let now = load * 2 / sides(e) + 10, then = next * 2 / sides(e) + 10
        let reps = 30 * (then / now * (1 + Double(e.lo) / 30) - 1)
        return min(roof(e), max(e.hi, Int(reps.rounded(.up))))
    }

    /// So weit gehen Wiederholungen oder Sekunden hoch, wenn es nicht mehr schwerer wird
    static func roof(_ e: Exercise) -> Int { e.kind == .hold ? e.hi + 30 : e.kind == .weight ? 20 : 30 }

    /// Erst mehr Wiederholungen, dann mehr Gewicht. Hattest du am Ende noch viel Luft, geht es gleich zwei Schritte hoch.
    static func next(_ e: Exercise, _ state: ExerciseState, _ log: ExerciseLog) -> Outcome {
        if log.light == true, log.pain != true, !log.sets.isEmpty {
            return Outcome(state: state, message: "Locker trainiert, nächstes Mal geht es normal weiter", better: false)
        }
        // In jedem Satz mehr als geplant: Dann zählt, was wirklich ging
        var s = state
        if s.hold == 0, log.pain != true, complete(e, log), let low = weakest(e, log), low > s.target { s.target = min(even(e, low), max(s.target, e.hi)) }
        let one = step(e, s, log)
        guard one.better, e.kind != .hold, let last = log.sets.last?.reps, last >= s.target + 3 else { return one }
        // Der offene Satz ging weit über den Bereich hinaus: Dann ist das Gewicht zu leicht, egal wo das Ziel gerade stand
        if e.kind == .weight, last > e.hi, one.state.load == s.load, let load = heavier(e, than: s.load), last > ready(e, s.load, for: load) || !e.atDad {
            var n = one.state
            n.load = load
            n.target = e.lo
            return Outcome(state: n, message: "Nächstes Mal \(loadText(e, load)), da war noch viel Luft", better: true)
        }
        var l = log
        l.sets = l.sets.map { SetLog(reps: max($0.reps, one.state.target), load: $0.load, level: $0.level) }
        let two = step(e, one.state, l)
        return two.better ? Outcome(state: two.state, message: two.message + ", zwei Schritte auf einmal", better: true) : one
    }

    /// Sekunden bleiben glatte Fünferschritte
    private static func even(_ e: Exercise, _ n: Int) -> Int { e.kind == .hold ? n / Int(e.step) * Int(e.step) : n }

    /// Alle geplanten Sätze gemacht
    private static func complete(_ e: Exercise, _ log: ExerciseLog) -> Bool { log.sets.count >= (log.planned ?? e.sets) }

    /// Der schwächste der üblichen Sätze. Was im Block dazukommt, ist Zugabe und darf müde sein.
    private static func weakest(_ e: Exercise, _ log: ExerciseLog) -> Int? { log.sets.prefix(e.sets).map(\.reps).min() }

    private static func step(_ e: Exercise, _ s: ExerciseState, _ log: ExerciseLog) -> Outcome {
        var n = s
        func out(_ message: String, _ better: Bool = false) -> Outcome { Outcome(state: n, message: message, better: better) }
        guard let low = weakest(e, log) else { return out("Ausgelassen, bleibt gleich") }

        if log.pain == true {
            // Noch nicht beruhigt und schon wieder: Die Übung bekommt eine Weile Pause
            let again = s.hold > 0
            if e.kind == .weight { n.load = lighter(e, s.load) } else { n.level = 0 }
            n.target = e.lo
            n.hold = again ? 3 : 2
            n.stall = 0
            let calm = "\(e.kind == .weight ? loadText(e, n.load) : "die leichte Variante"), bis es zweimal ruhig bleibt"
            guard again, let other = Library.gentle(e.id) else { return out("Nächstes Mal \(calm)") }
            return out("Die nächsten sechs Brusttage \(Library.get(other).name) statt \(e.name). Danach \(calm). Zwickt es weiter, lass die Schulter anschauen.")
        }

        // Erst muss es zweimal ruhig bleiben, auch wenn mal eine Wiederholung fehlt
        if s.hold > 0 {
            if complete(e, log) || log.sets.count > 1 {
                n.hold = min(2, s.hold) - 1
                n.stall = 0
            }
            return out(n.hold == 0 ? "Ab dem nächsten Mal wird wieder gesteigert" : n.hold == 1 ? "Noch ein ruhiges Training, dann wird gesteigert" : "Noch zwei ruhige Trainings, dann wird gesteigert")
        }

        if low >= s.target {
            guard complete(e, log) else { return out("Mach nächstes Mal alle Sätze, dann geht es hoch") }
            n.stall = 0
            let up = e.kind == .hold ? Int(e.step) : 1
            if s.target < e.hi {
                n.target = min(e.hi, s.target + up)
                return out("Nächstes Mal \(unit(e, n.target))", true)
            }
            if e.kind == .weight, let load = heavier(e, than: s.load) {
                if s.target < ready(e, s.load, for: load) {
                    n.target = s.target + 1
                    return out("Nächstes Mal \(unit(e, n.target)), dann kommt mehr drauf", true)
                }
                n.load = load
                n.target = e.lo
                return out("Nächstes Mal \(loadText(e, n.load))", true)
            }
            if s.level + 1 < e.levels.count {
                n.level = s.level + 1
                n.target = e.lo
                return out("Nächste Stufe: \(e.levels[n.level])", true)
            }
            // Schwerer geht es nicht mehr. Dann zählen mehr Wiederholungen.
            if s.target < roof(e) {
                n.target = min(roof(e), s.target + up)
                return out("Nächstes Mal \(unit(e, n.target)), \(e.kind == .weight ? e.atDad ? "mehr Scheiben gibt es bei Papa nicht" : "mehr Scheiben hast du nicht" : "eine schwerere Stufe gibt es nicht")", true)
            }
            return out("Obergrenze erreicht. Tausch die Übung, dann geht es weiter hoch.")
        }

        // Zweimal unter der Untergrenze oder viermal knapp daneben, dann passt sich der Plan an
        n.stall = s.stall + (low < e.lo ? 2 : 1)
        guard n.stall >= 4 else { return out("Gleich nochmal, dann klappt es") }
        n.stall = 0
        if low < e.lo {
            if e.kind == .weight, s.load > e.step {
                // Weit daneben: zwei Stufen, wenn sie klein genug sind
                let two = low < e.lo - 2 && s.load >= 10 * e.step
                let less = down(e, s.load - (two ? 2 : 1) * e.step)
                if less < s.load {
                    n.load = less
                    n.target = e.atDad && less < s.load * 0.8 ? e.hi : e.lo
                    return out(e.atDad ? "Leichter: \(loadText(e, n.load))" : "\(two ? "Zwei Stufen" : "Eine Stufe") leichter: \(loadText(e, n.load))")
                }
            }
            if s.level > 0 {
                n.level = s.level - 1
                n.target = max(e.lo, e.hi - 2)
                return out("Eine Stufe leichter: \(e.levels[n.level])")
            }
            let reps = log.sets.map(\.reps)
            n.target = max(1, min(s.target, reps.reduce(0, +) / reps.count))
        } else {
            // Seit Wochen auf der Stelle: Das Ziel geht dahin, wo du wirklich stehst
            n.target = max(e.lo, even(e, low))
        }
        return out("Neues Ziel: \(unit(e, n.target)), von da geht es wieder hoch")
    }

    /// Deine Scheiben für eine Seite, die größte zuerst. Auf der anderen liegt das Gleiche.
    /// Der Speicher setzt das neu, wenn du unter „Deine Scheiben“ etwas änderst.
    static var stock = Rack.half(nil)

    /// Welche Scheiben auf eine Seite kommen, möglichst große. nil, wenn es nicht aufgeht.
    static func plates(_ perSide: Double, _ have: [Double]? = nil) -> [Double]? {
        let stock = have ?? Self.stock
        func find(_ i: Int, _ left: Int) -> [Double]? {
            if left == 0 { return [] }
            guard i < stock.count, left > 0 else { return nil }
            let p = Int((stock[i] * 100).rounded())
            if p <= left, let rest = find(i + 1, left - p) { return [stock[i]] + rest }
            // Die gleiche Scheibe nicht nochmal probieren
            var next = i + 1
            while next < stock.count, stock[next] == stock[i] { next += 1 }
            return find(next, left)
        }
        return find(0, Int((perSide * 100).rounded()))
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

    /// So viele Haken gehören zu diesem Tag. Bist du krank, wird nichts erwartet.
    static func planned(_ data: AppData, _ day: Day, today: Day? = nil) -> Int {
        if Sick.on(data, day, today: today ?? day) { return 0 }
        return (data.settings.dailyFace == false ? 1 : 2) + (data.week[day.weekday].trains ? 1 : 0) + (cares(data, day) ? 1 : 0)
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

    /// Kreatin, Pflege und Training, falls eins dran war, und das Foto, wenn du es jeden Tag machen willst
    static func full(_ data: AppData, _ day: Day) -> Bool {
        (data.settings.dailyFace == false || data.hasFace(on: day)) && data.checks[day.iso]?.creatine == true && (!cares(data, day) || cared(data, day)) && ticks(data, day) - (data.settings.dailyFace == false && data.hasFace(on: day) ? 1 : 0) >= planned(data, day)
    }

    /// Jeder volle Tag wird ein Stern über dem Berg
    static func stars(_ data: AppData) -> [Int] {
        data.checks.compactMap { k, v in v.star == true ? Day(iso: k)?.index : nil }.sorted()
    }

    static func shape(_ data: AppData, today: Day) -> Shape {
        // Liegt der Zieltag vor dem Start, zählt der erste Tag
        let first = data.startDay, last = max(first + 1, data.goalDay)
        let span = last - first
        var total = 0
        for i in 0..<span { total += planned(data, first + i, today: today) }
        let goal = Double(max(1, total))
        var sum = 0, should = 0
        var line: [(x: Double, y: Double)] = [(0, 0)]
        let end = min(max(today, first), last)
        for i in 0...(end - first) {
            let d = first + i
            sum += ticks(data, d)
            if d < today { should += planned(data, d, today: today) }
            line.append((min(1, Double(i + 1) / Double(span)), min(1, Double(sum) / goal)))
        }
        let before = sum - (end == today ? ticks(data, today) : 0)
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

    /// Harte Sätze je Muskel: Hauptmuskel ganz, Helfer halb
    static func muscles(_ list: [Exercise], _ doses: [Dose]) -> [Muscle: Double] {
        var out: [Muscle: Double] = [:]
        for (e, d) in zip(list, doses) {
            guard let w = Library.work[e.id] else { continue }
            out[w.main, default: 0] += Double(d.sets)
            for m in w.help { out[m, default: 0] += Double(d.sets) / 2 }
        }
        return out
    }
}
