import Foundation

/// Eine Zeile im Report: links, worum es geht, rechts der Wert
struct ReportLine: Identifiable, Equatable {
    enum Tone: Equatable { case better, neutral, attention }
    var tone: Tone
    var text: String
    /// Kleine Erklärung darunter
    var note = ""
    /// Zahl rechts, leer wenn es keine gibt
    var value = ""
    var id: String { text }
}

/// Zeilen, die zusammengehören
struct ReportGroup: Identifiable, Equatable {
    var title: String
    var lines: [ReportLine]
    /// So viele gibt es noch, stehen aber nicht da
    var more = 0
    var id: String { title }
}

/// Sätze einer Woche: geschafft und geplant
struct WeekLoad: Identifiable, Equatable {
    var monday: Day
    var done: Int
    /// Geschafft plus das, was noch kommt. In vergangenen Wochen gleich done.
    var planned: Int
    var light: Bool
    var id: Int { monday.index }
}

struct WeekReport: Equatable {
    var monday: Day
    var lead: String
    /// Was sich getan hat, nach Themen
    var changed: [ReportGroup]
    /// Schlaf und Puls dieser Woche, verglichen mit den vier Wochen davor
    var sleep: ReportLine?
    var pulse: ReportLine?
    var posture: ReportLine?
    /// Die sieben Tage nach heute
    var ahead: [DayPlan]
    var next: [ReportLine]
}

enum Report {
    private static func values(_ data: AppData, _ days: Range<Int>, from monday: Day, _ key: KeyPath<HealthDay, Double?>) -> [Double] {
        days.compactMap { data.health[(monday + $0).iso]?[keyPath: key] }
    }

    private static func mean(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }

    /// Mittelwert, sobald drei Werte da sind
    static func average(_ data: AppData, _ days: Range<Int>, from monday: Day, _ key: KeyPath<HealthDay, Double?>) -> Double? {
        let v = values(data, days, from: monday, key)
        return v.count >= 3 ? mean(v) : nil
    }

    /// shown ist der letzte gezeigte Tag: heute oder der Sonntag einer vergangenen Woche
    static func week(_ data: AppData, monday: Day, today: Day) -> WeekReport {
        WeekReport(monday: monday, lead: lead(data, monday, today), changed: changed(data, monday), sleep: sleep(data, monday), pulse: pulse(data, monday), posture: posture(data, monday),
                   ahead: Array(Planner.days(data, from: today, count: 8, today: today).dropFirst()), next: next(data, today))
    }

    // MARK: Der Satz ganz oben

    private static func lead(_ data: AppData, _ monday: Day, _ today: Day) -> String {
        let done = data.sessions.filter { $0.day >= monday && $0.day < monday + 7 }.count
        // In der ersten Woche zählen nur die Tage ab dem Start. Kranke Tage zählen nie.
        let ill = (0..<7).filter { Sick.on(data, monday + $0, today: today) }
        let days = (0..<7).filter { monday + $0 >= data.startDay && data.week[$0].trains && !ill.contains($0) }.count
        let want = max(done, days), over = today - monday >= 6
        if done == 0 {
            if !ill.isEmpty { return over ? "Diese Woche warst du krank." : "Diese Woche ruhst du dich aus." }
            if data.startDay >= monday, !over { return "Deine erste Woche läuft." }
            if want == 0 { return over ? "Diese Woche war kein Training geplant." : "Diese Woche ist kein Training geplant." }
            return over ? "Diese Woche war kein Training drin." : "Diese Woche ist noch kein Training drin."
        }
        if done == want { return done == 1 ? "Dein Training ist geschafft." : "Alle \(done) Trainings geschafft." }
        return "\(done) von \(want) Trainings geschafft."
    }

    // MARK: Nächte

    private static func sleep(_ data: AppData, _ monday: Day) -> ReportLine? {
        guard let s = mean(values(data, 0..<7, from: monday, \.sleep)) else { return nil }
        var line = ReportLine(tone: .neutral, text: "Schlaf", note: "im Schnitt pro Nacht", value: Num.hours(s))
        if average(data, 0..<7, from: monday, \.sleep) != nil, let b = average(data, 0..<28, from: monday - 28, \.sleep) {
            let gap = Int((abs(s - b) * 60).rounded())
            if gap < 10 {
                line.note = "im Schnitt, so viel wie sonst"
            } else {
                line.tone = s > b ? .better : .attention
                let much = gap < 60 ? "\(gap) Minuten" : "\(Num.hours(Double(gap) / 60)) Stunden"
                line.note = "im Schnitt, \(much) \(s > b ? "mehr" : "weniger") als sonst"
            }
        }
        return line
    }

    private static func pulse(_ data: AppData, _ monday: Day) -> ReportLine? {
        let v = values(data, 0..<7, from: monday, \.restingHR)
        guard let now = v.last, let r = mean(v), let day = (0..<7).last(where: { data.health[(monday + $0).iso]?.restingHR != nil }) else { return nil }
        var line = ReportLine(tone: .neutral, text: "Ruhepuls", note: "am \((monday + day).longName)", value: Num.de(now, 0))
        if v.count >= 3, let b = average(data, 0..<28, from: monday - 28, \.restingHR) {
            if abs(r - b) < 1.5 {
                line.note = "diese Woche wie sonst"
            } else {
                line.tone = r < b ? .better : .attention
                line.note = "diese Woche im Schnitt \(Num.de(r, 0)), sonst \(Num.de(b, 0))"
            }
        }
        return line
    }

    // MARK: Haltung

    /// Wie viel du in dieser Woche gerade warst und wie es davor war
    private static func posture(_ data: AppData, _ monday: Day) -> ReportLine? {
        let w = Posture.week(data, until: monday + 6), b = Posture.week(data, until: monday - 1)
        guard w.sum.total >= 60 else { return nil }
        var line = ReportLine(tone: .neutral, text: "Haltung", note: "So viel der Zeit warst du gerade, gemessen in \(Posture.time(w.sum.total)).", value: "\(w.sum.percent)\(Num.gap)%")
        guard w.enough, b.enough else { return line }
        let gap = w.sum.percent - b.sum.percent
        if abs(gap) < 3 {
            line.note = "So viel der Zeit warst du gerade, etwa wie in der Woche davor."
        } else {
            line.tone = gap > 0 ? .better : .attention
            line.note = "So viel der Zeit warst du gerade, \(gap > 0 ? "mehr" : "weniger") als in der Woche davor mit \(b.sum.percent)\(Num.gap)%."
        }
        return line
    }

    // MARK: Das hat sich getan

    private static func changed(_ data: AppData, _ monday: Day) -> [ReportGroup] {
        [strength(data, monday), face(data), body(data)].compactMap { $0 }
    }

    /// Diese Woche gegen das Mal davor. Die drei besten Übungen, der Rest als Zahl.
    private static func strength(_ data: AppData, _ monday: Day) -> ReportGroup? {
        var up: [(name: String, change: Double)] = []
        for e in Library.all where e.kind != .hold {
            let p = Strength.series(data, e.id)
            guard let now = p.last(where: { $0.day >= monday && $0.day < monday + 7 }), let old = p.last(where: { $0.day < monday }), old.value > 0 else { continue }
            let c = (now.value / old.value - 1) * 100
            if c >= 1.5 { up.append((e.name, c)) }
        }
        guard !up.isEmpty else { return nil }
        up.sort { $0.change > $1.change }
        let best = up.prefix(3).map { ReportLine(tone: .better, text: $0.name, value: Num.change($0.change)) }
        return ReportGroup(title: "Stärker als letztes Mal", lines: best, more: max(0, up.count - 3))
    }

    private static func face(_ data: AppData) -> ReportGroup? {
        let front = data.faces(.front)
        let lines = FaceTrend.Kind.allCases.compactMap { k -> ReportLine? in
            guard let c = FaceTrend.change(k, faces: front), c.sure else { return nil }
            return ReportLine(tone: c.value > 0 ? .better : .attention, text: k.title, note: c.value > 0 ? "" : c.words, value: c.text)
        }
        return lines.isEmpty ? nil : ReportGroup(title: "Seit deinen ersten App-Fotos", lines: lines)
    }

    private static func body(_ data: AppData) -> ReportGroup? {
        let b = data.bodiesSorted
        guard b.count >= 2, let first = b.first, let last = b.last else { return nil }
        let parts: [(String, KeyPath<BodyMetrics, Double?>)] = [("Schultern", \.shoulders), ("Brust, breit", \.chest), ("Brust, tief", \.chestDepth), ("Oberarm", \.arm)]
        let lines = parts.compactMap { name, key -> ReportLine? in
            guard let c = BodyMeasure.change(first, last, key), c.sure else { return nil }
            return ReportLine(tone: c.cm > 0 ? .better : .neutral, text: name, value: Num.change(c.cm, digits: 1, unit: "cm"))
        }
        return lines.isEmpty ? nil : ReportGroup(title: "Seit deinem ersten Körper-Scan", lines: lines)
    }

    // MARK: Was ansteht

    private static func next(_ data: AppData, _ today: Day) -> [ReportLine] {
        var out: [ReportLine] = []
        let scan = data.nextBodyScan(from: today)
        if scan - today <= 7 {
            out.append(ReportLine(tone: .neutral, text: "Körper-Scan", note: scan == today ? "Dauert zwei Minuten" : "Am \(scan.longName), dauert zwei Minuten", value: scan == today ? "heute" : scan.short))
        }
        // Übungen, bei denen beim nächsten Mal das Gewicht steigt
        let soon = Library.all.filter { e in
            let s = data.state(e.id)
            let full = e.atDad ? Progression.heavier(e, than: s.load).map { s.target >= Progression.ready(e, s.load, for: $0) } ?? false : s.target == e.hi
            return e.kind == .weight && full && s.hold == 0 && data.sessions.contains { $0.logs.contains { $0.id == e.id } }
        }
        for e in soon.prefix(3) {
            out.append(ReportLine(tone: .better, text: e.name, note: "Noch einmal \(data.state(e.id).target) in jedem Satz, dann geht es hoch", value: "\(Num.de(Progression.heavier(e, than: data.state(e.id).load) ?? data.state(e.id).load + e.step)) kg"))
        }
        if let h = data.heightDay, today - h >= 28 {
            out.append(ReportLine(tone: .attention, text: "Miss dich kurz neu", note: "Du wächst noch, und deine Größe ist der Maßstab für den Körper-Scan."))
        }
        return out
    }

    // MARK: Sätze pro Woche

    /// Was war, was diese Woche noch kommt und wie es weitergeht. Am Anfang füllen die nächsten Wochen das Bild.
    static func load(_ data: AppData, shown: Day, today: Day, count: Int = 7) -> [WeekLoad] {
        let here = today.weekStart, current = shown.weekStart == here
        var out = Volume.weeks(data, until: shown, count: current ? count - 2 : count).map { WeekLoad(monday: $0.monday, done: $0.sets, planned: $0.sets, light: $0.light) }
        guard current, let now = out.last, now.monday == here, out.count < count else { return out }
        let phase = Block.phase(data, on: today)
        out[out.count - 1].planned = now.done + ahead(data, from: today, until: here + 7, today: today, phase: phase)
        out[out.count - 1].light = phase.light
        for i in 1...(count - out.count) {
            let monday = here + 7 * i, p = Block.Phase(index: (phase.index + i) % Block.length)
            out.append(WeekLoad(monday: monday, done: 0, planned: ahead(data, from: monday, until: monday + 7, today: monday, phase: p), light: p.light))
        }
        return out
    }

    /// Geplante Sätze in einem Zeitraum. Für heute zählt die Tagesform, sonst der normale Plan.
    private static func ahead(_ data: AppData, from first: Day, until end: Day, today: Day, phase: Block.Phase) -> Int {
        guard end > first else { return 0 }
        let rows = Posture.rows(data, on: today)
        var sum = 0
        for p in Planner.days(data, from: first, count: end - first, today: today) where !p.done {
            guard let f = p.focus else { continue }
            let form = p.day == today ? Readiness.of(data, on: today).form : .normal
            for d in Dosing.doses(data, Planner.exercises(data, f, p.place), form: form, phase: phase, rows: rows) { sum += d.sets }
        }
        return sum
    }
}
