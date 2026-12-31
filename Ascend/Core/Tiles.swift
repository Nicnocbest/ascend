import Foundation

/// Ein Kästchen pro Tag, wie bei GitHub: für einen Monat oder ein ganzes Jahr
struct Tiles: Equatable {
    enum Span: Hashable {
        case month(Month), year(Int)

        var first: Day { switch self { case let .month(m): return m.first; case let .year(y): return Day(y, 1, 1) } }
        var last: Day { switch self { case let .month(m): return m.last; case let .year(y): return Day(y, 12, 31) } }
        var title: String { switch self { case let .month(m): return "\(m.name) \(m.year)"; case let .year(y): return String(y) } }
        var isYear: Bool { if case .year = self { return true }; return false }
        func moved(_ by: Int) -> Span { switch self { case let .month(m): return .month(Month(index: m.index + by)); case let .year(y): return .year(y + by) } }
    }

    struct Cell: Equatable, Identifiable {
        var day: Day
        /// 0 nicht trainiert, 1 bis 3: je mehr Sätze, desto kräftiger
        var heat: Int
        /// Noch nicht dran, oder die App gab es noch nicht
        var blank: Bool
        var id: Int { day.index }
    }

    struct Fact: Equatable, Identifiable {
        var value: String
        var label: String
        var id: String { label }
    }

    var span: Span
    var cells: [Cell]
    /// So viele Tage trainiert
    var days: Int
    var facts: [Fact]

    /// Am letzten Tag und in den ersten zehn Tagen danach steht das Jahr vorne, sonst der Monat
    static func start(_ today: Day) -> Span {
        let d = today.ymd
        if d.m == 12, d.d == 31 { return .year(d.y) }
        if d.m == 1, d.d <= 10 { return .year(d.y - 1) }
        return .month(Month(today))
    }

    /// Gibt es davor oder danach noch etwas?
    static func exists(_ s: Span, _ data: AppData, today: Day) -> Bool {
        s.last >= min(data.startDay, data.sessions.map(\.day).min() ?? data.startDay) && s.first <= today
    }

    static func of(_ data: AppData, _ span: Span, today: Day) -> Tiles {
        let inside = data.sessions.filter { $0.day >= span.first && $0.day <= span.last && $0.day <= today }
        var sets: [Int: Int] = [:]
        for s in inside { sets[s.day.index, default: 0] += s.logs.reduce(0) { $0 + $1.sets.count } }
        let begin = min(data.startDay, data.sessions.map(\.day).min() ?? data.startDay)
        let cells = (0...(span.last - span.first)).map { i -> Cell in
            let d = span.first + i, n = sets[d.index]
            return Cell(day: d, heat: n.map { $0 >= 16 ? 3 : $0 >= 9 ? 2 : 1 } ?? 0, blank: d > today || d < begin)
        }
        return Tiles(span: span, cells: cells, days: sets.count, facts: facts(data, inside, span, today: today))
    }

    var word: String { days == 1 ? "Tag trainiert" : "Tage trainiert" }

    // MARK: Fakten

    private static func facts(_ data: AppData, _ inside: [Session], _ span: Span, today: Day) -> [Fact] {
        guard !inside.isEmpty else { return [] }
        var out: [Fact] = []
        let gains = gains(data, span, today: today)
        if !gains.isEmpty {
            let mean = gains.map(\.percent).reduce(0, +) / Double(gains.count)
            out.append(Fact(value: Num.change(mean), label: mean < 0 ? "Kraft im Schnitt" : "stärker im Schnitt"))
            if gains.count > 1, let top = gains.max(by: { $0.percent < $1.percent }), top.percent >= 1 { out.append(Fact(value: Num.change(top.percent), label: top.name)) }
        }
        let sets = inside.flatMap(\.logs).reduce(0) { $0 + $1.sets.count }
        out.append(Fact(value: whole(sets), label: sets == 1 ? "Satz" : "Sätze"))
        let reps = inside.flatMap(\.logs).filter { Library.get($0.id).kind != .hold }.flatMap(\.sets).reduce(0) { $0 + $1.reps }
        if reps > 0 { out.append(Fact(value: whole(reps), label: "Wiederholungen")) }
        let minutes = inside.reduce(0) { $0 + $1.minutes }
        if minutes > 0 { out.append(minutes < 120 ? Fact(value: "\(minutes)", label: "Minuten Training") : Fact(value: Num.de(Double(minutes) / 60, 0), label: "Stunden Training")) }
        if let s = data.skill {
            let n = s.log.filter { $0.day >= span.first && $0.day <= span.last && $0.day <= today }.count
            if n > 0 { out.append(Fact(value: "\(n)", label: n == 1 ? "Tag Handstand" : "Tage Handstand")) }
        }
        return Array(out.prefix(6))
    }

    /// Je Übung: das letzte Mal gegen den Stand davor, sonst gegen das erste Mal in dieser Zeit
    static func gains(_ data: AppData, _ span: Span, today: Day) -> [(name: String, percent: Double)] {
        Library.all.filter { $0.kind != .hold }.compactMap { e in
            let p = Strength.series(data, e.id), inside = p.filter { $0.day >= span.first && $0.day <= span.last && $0.day <= today }
            guard let now = inside.last, let old = p.last(where: { $0.day < span.first }) ?? inside.first, old.day < now.day, old.value > 0 else { return nil }
            return (e.name, (now.value / old.value - 1) * 100)
        }
    }

    /// 1.240
    private static func whole(_ n: Int) -> String {
        n < 1000 ? "\(n)" : "\(n / 1000)." + String(n % 1000 + 1000).dropFirst()
    }

    // MARK: Aufteilen

    /// Spalten von Montag bis Sonntag. nil sind Plätze vor dem ersten und nach dem letzten Tag.
    static func columns(_ cells: [Cell]) -> [[Cell?]] {
        guard let first = cells.first else { return [] }
        var all: [Cell?] = Array(repeating: nil, count: first.day.weekday) + cells.map { $0 }
        while all.count % 7 != 0 { all.append(nil) }
        return stride(from: 0, to: all.count, by: 7).map { Array(all[$0..<$0 + 7]) }
    }

    /// Das Jahr in zwei Hälften, sonst wären die Kästchen am iPhone zu klein
    var halves: [[Cell]] {
        [cells.filter { $0.day.ymd.m <= 6 }, cells.filter { $0.day.ymd.m > 6 }]
    }
}
