import Foundation

/// Ein Satz als Bestmarke
struct Mark: Equatable {
    var load: Double
    var reps: Int
    var level: Int
    var day: Day

    /// Mehr Gewicht zählt vor mehr Wiederholungen, die schwerere Stufe vor der leichten. Halteübungen zählen in Sekunden.
    /// Aber ein Satz unter der Untergrenze (drei schwere Versuche) schlägt nie einen richtigen.
    func beats(_ o: Mark, _ e: Exercise) -> Bool {
        let full = reps >= e.lo, other = o.reps >= e.lo
        if full != other { return full }
        if abs(load - o.load) > 0.01 { return load > o.load }
        if level != o.level { return level > o.level }
        return reps > o.reps
    }

    /// "15 kg × 11", "12" oder "45 s", für die großen Ziffern
    func big(_ e: Exercise) -> String {
        switch e.kind {
        case .weight: return "\(Num.with(load, "kg"))\(Num.gap)×\(Num.gap)\(reps)"
        case .reps: return "\(reps)"
        case .hold: return Num.with(Double(reps), "s")
        }
    }

    /// Was neben oder unter den Ziffern steht
    func detail(_ e: Exercise) -> String {
        let step = level > 0 && e.levels.indices.contains(level) ? e.levels[level] : ""
        switch e.kind {
        case .weight: return e.note
        case .reps: return step.isEmpty ? "Wiederholungen" : "Wiederholungen, \(step)"
        case .hold: return step
        }
    }

    /// Im Satz: "12 Wiederholungen", "45 Sekunden mit Rucksack"
    func text(_ e: Exercise) -> String {
        if e.kind == .weight { return big(e) }
        let step = level > 0 && e.levels.indices.contains(level) ? " (\(e.levels[level]))" : ""
        return Progression.unit(e, reps) + step
    }

    /// Der alte Wert daneben. Auf einer neuen Stufe fängst du mit weniger Wiederholungen an, da würde die alte Zahl nur verwirren.
    func before(_ e: Exercise, _ now: Mark) -> String {
        if e.kind == .weight { return "bisher \(big(e))" }
        return level == now.level ? "bisher \(reps)" : "neue Stufe"
    }
}

struct Record: Equatable, Identifiable {
    var exercise: String
    var new: Mark
    var old: Mark
    var session: UUID
    var id: String { session.uuidString + exercise }

    /// Mehr Gewicht oder eine neue Stufe, nicht nur eine Wiederholung mehr
    var heavier: Bool { new.load > old.load + 0.01 || new.level > old.level }
}

/// Alles, was sich aus den Trainings an Bestmarken ergibt. Einmal gebaut, dann nur noch nachschlagen.
struct RecordBook {
    private(set) var best: [String: Mark] = [:]
    /// Alle Rekorde, der älteste zuerst
    private(set) var all: [Record] = []
    private(set) var bySession: [UUID: [Record]] = [:]

    init(_ sessions: [Session]) {
        for s in Self.ordered(sessions) {
            let found = add(s)
            if !found.isEmpty { bySession[s.id] = found }
        }
    }

    /// Nach Tag, am selben Tag in der Reihenfolge des Speicherns
    static func ordered(_ sessions: [Session]) -> [Session] {
        sessions.enumerated().sorted { ($0.element.day, $0.offset) < ($1.element.day, $1.offset) }.map(\.element)
    }

    /// Lockere Sätze und Sätze mit Schmerz zählen nicht
    static func counts(_ log: ExerciseLog) -> Bool { log.light != true && log.pain != true }

    static func top(_ log: ExerciseLog, on day: Day) -> Mark? {
        guard counts(log), let e = Library.byID[log.id] else { return nil }
        let marks = log.sets.filter { $0.reps > 0 }.map { Mark(load: e.kind == .weight ? $0.load : 0, reps: $0.reps, level: e.kind == .weight ? 0 : $0.level, day: day) }
        return marks.reduce(nil) { best, m in best.map { m.beats($0, e) ? m : $0 } ?? m }
    }

    /// Das erste Mal einer Übung ist kein Rekord
    private mutating func add(_ s: Session) -> [Record] {
        var found: [Record] = []
        for log in s.logs {
            guard let m = Self.top(log, on: s.day), let e = Library.byID[log.id] else { continue }
            if let old = best[log.id] {
                guard m.beats(old, e) else { continue }
                found.append(Record(exercise: log.id, new: m, old: old, session: s.id))
            }
            best[log.id] = m
        }
        all += found
        return found
    }

    /// Was ein eben beendetes Training an Rekorden bringt. Mehr Gewicht und neue Stufen zuerst.
    static func new(in s: Session, after old: [Session]) -> [Record] {
        var book = RecordBook(old)
        let found = book.add(s)
        return found.filter(\.heavier) + found.filter { !$0.heavier }
    }

    /// Alle Trainings nach Monaten, das neueste oben
    static func months(_ sessions: [Session]) -> [(title: String, sessions: [Session])] {
        var out: [(title: String, sessions: [Session])] = []
        for s in ordered(sessions).reversed() {
            let c = s.day.ymd, title = "\(Day.months[c.m - 1]) \(c.y)"
            if out.last?.title == title { out[out.count - 1].sessions.append(s) } else { out.append((title, [s])) }
        }
        return out
    }

    /// Ein Punkt je Training, für die Verlaufslinie
    static func line(_ sessions: [Session], _ id: String) -> [Strength.Point] {
        let e = Library.get(id)
        // Bei Halteübungen zählt eine Stufe so viel wie der Sprung von der Unter- zur Obergrenze
        let jump = Double(e.hi) / Double(max(1, e.lo))
        return ordered(sessions).compactMap { s in
            guard let log = s.logs.first(where: { $0.id == id }), counts(log) else { return nil }
            let values: [Double] = log.sets.compactMap { x in
                e.kind == .hold ? (x.reps > 0 ? Double(x.reps) * pow(jump, Double(x.level)) : nil) : Strength.score(e, x)
            }
            return values.max().map { Strength.Point(day: s.day, value: $0) }
        }
    }

    /// Die letzten Male, das neueste zuerst
    static func recent(_ sessions: [Session], _ id: String, _ count: Int = 5) -> [(session: UUID, day: Day, log: ExerciseLog)] {
        ordered(sessions).reversed().lazy
            .compactMap { s in s.logs.first { $0.id == id && !$0.sets.isEmpty }.map { (s.id, s.day, $0) } }
            .prefix(count).map { $0 }
    }

    /// "12,5 kg, 11, 11, 10". Wechselt das Gewicht mittendrin, steht es wieder davor.
    static func sets(_ log: ExerciseLog) -> String {
        let e = Library.get(log.id)
        if e.kind != .weight { return log.sets.map { "\($0.reps)" }.joined(separator: ", ") + (e.kind == .hold ? "\(Num.gap)s" : "") }
        var parts: [(load: Double, reps: [String])] = []
        for s in log.sets {
            if let last = parts.last, abs(last.load - s.load) < 0.01 { parts[parts.count - 1].reps.append("\(s.reps)") } else { parts.append((s.load, ["\(s.reps)"])) }
        }
        return parts.map { "\(Num.with($0.load, "kg")), " + $0.reps.joined(separator: ", ") }.joined(separator: "; ")
    }
}

extension AppData {
    /// Ein falsch gespeichertes Training löschen. Der Stern des Tages geht mit, falls er nur daran hing.
    mutating func remove(session id: UUID) {
        guard let s = sessions.first(where: { $0.id == id }) else { return }
        let was = Ascent.full(self, s.day)
        sessions.removeAll { $0.id == id }
        if was, !Ascent.full(self, s.day) { checks[s.day.iso]?.star = nil }
    }
}

/// Die Scheiben auf der Stange: was es gibt, was drauf kommt, was sich ändert und wie es aussieht
enum Rack {
    /// Größen, die du einstellen kannst
    static let sizes = [20, 15, 10, 5, 2.5, 1.25]
    /// Deine Scheiben seit Weihnachten 2026, in Stück
    static let home: [String: Int] = [key(15): 1, key(10): 4, key(5): 4, key(2.5): 2, key(1.25): 2]

    /// Was bei Papa auf eine Seite passt. Leer heißt: noch nichts eingetragen, dann bleibt der Plan dort ohne Langhantel.
    /// Der Speicher setzt das neu, genau wie `Progression.stock`.
    static var dad: [Double] = []

    /// Die Scheiben, die es für diese Übung gibt
    static func stock(_ e: Exercise) -> [Double] { e.atDad ? dad : Progression.stock }

    static func key(_ kg: Double) -> String { kg == kg.rounded() ? "\(Int(kg))" : "\(kg)" }

    /// Was davon auf eine Seite passt. Eine einzelne Scheibe bleibt liegen, beide Seiten müssen gleich schwer sein.
    static func half(_ have: [String: Int]?) -> [Double] {
        sizes.flatMap { kg in Array(repeating: kg, count: max(0, (have ?? home)[key(kg)] ?? 0) / 2) }
    }

    /// kg auf einer Seite. "plus Stange" meint beide Seiten zusammen. nil, wenn die Übung keine Scheiben hat.
    static func side(_ e: Exercise, _ load: Double) -> Double? {
        e.kind == .weight ? (e.note == "pro Seite" ? load : load / 2) : nil
    }

    /// So viel liegt mit allen deinen Scheiben auf einer Seite
    static var full: Double { Progression.stock.reduce(0, +) }

    /// Das nächste Gewicht je Seite, das aufgeht
    static func nearest(_ side: Double, _ stock: [Double]? = nil) -> Double {
        var sums: Set<Double> = [0]
        for p in stock ?? Progression.stock { sums.formUnion(sums.map { $0 + p }) }
        return sums.filter { $0 > 0 }.min { (abs($0 - side), $0) < (abs($1 - side), $1) } ?? 0
    }

    /// Passt nicht: ein ehrlicher Satz, in der Zählweise der Übung. nil, wenn alles aufgeht.
    static func problem(_ e: Exercise, _ load: Double) -> String? {
        let stock = stock(e), full = stock.reduce(0, +)
        guard let side = side(e, load), Progression.plates(side, stock) == nil else { return nil }
        let per = e.note == "pro Seite" ? 1.0 : 2.0
        if side > full { return "So viele Scheiben hast du \(e.atDad ? "bei Papa " : "")nicht. Voll sind es \(Num.with(full * per, "kg"))." }
        return "\(Num.with(load, "kg")) geht mit deinen Scheiben nicht auf. Am nächsten ist \(Num.with(nearest(side, stock) * per, "kg"))."
    }

    /// "5 kg runter, 2,5 kg drauf, je Seite"
    static func change(from old: [Double], to new: [Double]) -> String {
        var off = old, on: [Double] = []
        for p in new { if let i = off.firstIndex(of: p) { off.remove(at: i) } else { on.append(p) } }
        func list(_ a: [Double]) -> String {
            let t: [String] = a.map { Num.de($0) }
            let last: String = t.last ?? ""
            let text: String = t.count > 1 ? t.dropLast().joined(separator: ", ") + " und " + last : last
            return "\(text)\(Num.gap)kg"
        }
        var parts: [String] = []
        if !off.isEmpty { parts.append(list(off) + " runter") }
        if !on.isEmpty { parts.append(list(on) + " drauf") }
        return parts.isEmpty ? "Die Scheiben bleiben drauf." : parts.joined(separator: ", ") + ", je Seite"
    }

    // MARK: Zeichnung (Punkte bei voller Größe, y von oben)

    struct Plate: Equatable, Identifiable {
        /// Gleiche Scheiben bleiben beim Wechsel dieselben, damit nur das rutscht, was sich ändert
        var id: String
        var kg: Double
        var x: Double
        var width: Double
        var height: Double
        /// 1 ist weiß
        var shade: Double
    }

    /// Höhe der größten Scheibe, darunter stehen die Zahlen
    static let height = 84.0
    /// Auf die Stange passt alles, was du hast. Sonst würde sie mitten im Training länger.
    static var width: Double {
        let end = collar.x + collar.width + 1 + most.reduce(0) { $0 + (size($1).width + gap) * squeeze }
        return max(172, end + 16)
    }
    /// Zuhause oder bei Papa, je nachdem, wo mehr Scheiben liegen
    private static var most: [Double] { dad.count > Progression.stock.count ? dad : Progression.stock }
    /// Bei sehr vielen Scheiben werden sie schmaler gezeichnet
    private static var squeeze: Double { min(1, 176 / max(1, most.reduce(0) { $0 + size($1).width + gap })) }
    /// Griffstück bis zum Bund, dann beginnen die Scheiben
    static let collar = (x: 22.0, width: 8.0, height: 30.0)
    static let gap = 3.0

    private static func size(_ kg: Double) -> (width: Double, height: Double, shade: Double) {
        if kg >= 10 { return (25, height, 1) }
        if kg >= 5 { return (21, 68, 0.76) }
        if kg >= 2.5 { return (22, 54, 0.56) }
        return (22, 42, 0.40)
    }

    /// Von innen nach außen, die größte am Bund
    static func layout(_ plates: [Double]) -> [Plate] {
        var x = collar.x + collar.width + 1, seen: [Double: Int] = [:]
        return plates.sorted(by: >).map { kg in
            let s = size(kg), n = seen[kg, default: 0], thin = squeeze
            seen[kg] = n + 1
            defer { x += (s.width + gap) * thin }
            return Plate(id: "\(kg)-\(n)", kg: kg, x: x, width: s.width * thin, height: s.height, shade: s.shade)
        }
    }
}
