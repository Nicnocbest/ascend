import Foundation
import Observation

/// Läuft das Training durch: Satz, Pause, nächster Satz. Kennt keine Oberfläche, damit sich alles testen lässt.
@MainActor
@Observable
final class Workout {
    enum Phase: Equatable {
        case set
        /// Halteübung läuft bis
        case holding(Date)
        case rest(Date, total: Int)
        case finish
    }

    /// Was du zuletzt getan hast, damit sich jeder Schritt zurücknehmen lässt
    private enum Step: Equatable { case set, skip(Int) }

    let day: Day
    let focus: Focus
    let place: Place
    let started: Date
    private(set) var list: [Exercise]
    /// Was heute bei jeder Übung ansteht, nach Tagesform und Woche
    private(set) var doses: [Dose]
    private(set) var states: [String: ExerciseState]
    private(set) var logs: [ExerciseLog]
    /// Was beim letzten richtigen Training ging
    private(set) var last: [String: ExerciseLog]
    /// Übungen, bei denen wegen deiner Haltung Sätze dazugekommen sind
    private(set) var extra: [String: Int]
    private(set) var index = 0
    private(set) var phase: Phase = .set
    private(set) var ended: Date?
    var reps = 0
    var load = 0.0

    /// Eine Pause fängt an: Sekunden und was danach kommt
    @ObservationIgnored var onRest: (Int, String) -> Void = { _, _ in }
    /// Die Pause ist vorbei oder abgebrochen
    @ObservationIgnored var onRestEnd: () -> Void = {}

    private var trail: [Step] = []
    /// Übungen, die der Plan zuletzt vorgesehen hat. Daran merkt man, was getauscht wurde.
    @ObservationIgnored private var planned: [String]
    /// Wie lange das Training ungefähr dauert
    @ObservationIgnored private let usual: Int
    /// Stand vor dem Training, damit ein Rekord nach dem Speichern noch einer ist
    @ObservationIgnored private let known: AppData

    init(_ data: AppData, day: Day, focus: Focus, place: Place, now: Date = Date()) {
        self.day = day
        self.focus = focus
        self.place = place
        let plan = Planner.exercises(data, focus, place)
        let old = data.draft.flatMap { d -> Draft? in
            let fits = d.day == day && d.focus == focus && d.place == place && !d.logs.isEmpty
            return fits && d.logs.allSatisfy { Library.byID[$0.id] != nil } ? d : nil
        }
        // Ein angefangenes Training behält seine Übungen und Sätze, auch wenn du inzwischen etwas umgestellt hast
        let list = old.map { $0.logs.map { Library.get($0.id) } } ?? plan
        let form = Readiness.of(data, on: day).form, block = Block.phase(data, on: day)
        let plain = Dosing.doses(data, list, form: form, phase: block)
        let fresh = Dosing.doses(data, list, form: form, phase: block, rows: Posture.rows(data, on: day))
        let kept = old?.doses.flatMap { $0.count == list.count ? $0 : nil }, doses = kept ?? fresh
        self.list = list
        self.doses = doses
        extra = kept == nil ? Self.more(list, doses, plain) : old?.extra ?? [:]
        planned = plan.map(\.id)
        usual = Planner.minutes(list, data, doses)
        known = data
        states = Dictionary(list.map { ($0.id, data.state($0.id)) }) { a, _ in a }
        last = Dictionary(list.compactMap { e in Self.before(data, e.id, day).map { (e.id, $0) } }) { a, _ in a }
        logs = old?.logs ?? list.map { ExerciseLog(id: $0.id, target: data.state($0.id).target, sets: []) }
        started = old?.started ?? now
        index = old.map { min(max(0, $0.index), list.count - 1) } ?? 0
        // War die Übung schon fertig, geht es dahinter weiter
        while phase == .set, logs[index].sets.count >= doses[index].sets {
            if index + 1 < list.count { index += 1 } else { close(now) }
        }
        fill()
    }

    /// Wo beim Rudern mehr steht, als ohne deine Haltung geplant wäre
    private static func more(_ list: [Exercise], _ doses: [Dose], _ plain: [Dose]) -> [String: Int] {
        var out: [String: Int] = [:]
        for (i, e) in list.enumerated() where Posture.rowing.contains(e.id) && doses[i].sets > plain[i].sets { out[e.id] = doses[i].sets - plain[i].sets }
        return out
    }

    /// Lockere Trainings taugen nicht zum Vergleichen, außer es gibt nichts anderes
    private static func before(_ data: AppData, _ id: String, _ day: Day) -> ExerciseLog? {
        let all = data.sessions.filter { $0.day < day }.sorted { $0.day < $1.day }
            .compactMap { s in s.logs.first { $0.id == id && !$0.sets.isEmpty } }
        return all.last { $0.light != true } ?? all.last
    }

    // MARK: Wo du gerade bist

    var exercise: Exercise { list[index] }
    var dose: Dose { doses[index] }
    var state: ExerciseState { states[exercise.id]! }
    var setNumber: Int { min(dose.sets, logs[index].sets.count + 1) }
    /// Letzter Satz: so viele, wie sauber gehen
    var open: Bool { dose.open && setNumber == dose.sets }
    var draft: Draft { Draft(day: day, focus: focus, place: place, started: started, index: index, logs: logs, doses: doses, extra: extra.isEmpty ? nil : extra) }
    var setsDone: Int { logs.reduce(0) { $0 + $1.sets.count } }
    var hasSets: Bool { logs.contains { !$0.sets.isEmpty } }
    var canUndo: Bool { hasSets || !trail.isEmpty }
    var nextText: String { "\(exercise.name), Satz \(setNumber) von \(dose.sets)" }

    var repsDone: Int {
        var n = 0
        for (l, e) in zip(logs, list) where e.kind != .hold { for s in l.sets { n += s.reps } }
        return n
    }

    /// Vom ersten bis zum letzten Satz. Lag dazwischen eine lange Unterbrechung, zählt die übliche Dauer.
    var minutes: Int {
        let m = Int((ended ?? Date()).timeIntervalSince(started) / 60)
        return max(1, m > 150 ? usual : m)
    }

    func progress(_ i: Int) -> Double { min(1, Double(logs[i].sets.count) / Double(max(1, doses[i].sets))) }

    // MARK: Ablauf

    private func fill() {
        reps = state.target
        load = logs[index].sets.last?.load ?? dose.load
    }

    private func close(_ now: Date = Date()) {
        phase = .finish
        ended = now
    }

    private func rest(_ seconds: Int) {
        phase = .rest(Date().addingTimeInterval(Double(seconds)), total: seconds)
        onRest(seconds, nextText)
    }

    func startHold() {
        guard phase == .set else { return }
        // Bei null Sekunden käme die Uhr nie ans Ende
        reps = max(1, reps)
        phase = .holding(Date().addingTimeInterval(Double(reps)))
    }

    /// Zählt nur, wenn gerade ein Satz läuft. So macht doppeltes Tippen nichts kaputt.
    func completeSet(_ done: Int? = nil) {
        switch phase {
        case .set, .holding: break
        default: return
        }
        logs[index].sets.append(SetLog(reps: max(0, done ?? reps), load: load, level: state.level))
        trail.append(.set)
        if logs[index].sets.count < dose.sets {
            rest(exercise.rest)
        } else if index + 1 < list.count {
            index += 1
            fill()
            rest(90)
        } else {
            close()
        }
    }

    func endRest() {
        guard case .rest = phase else { return }
        phase = .set
        reps = state.target
        onRestEnd()
    }

    func moreRest() {
        guard case let .rest(until, total) = phase else { return }
        let u = max(until, Date()).addingTimeInterval(30)
        phase = .rest(u, total: total + 30)
        onRest(Int(u.timeIntervalSinceNow.rounded()), nextText)
    }

    /// Nur für die Vorschau: Pause ein Stück vorspulen
    func hurry(_ seconds: Double) {
        if case let .rest(until, total) = phase { phase = .rest(until.addingTimeInterval(-seconds), total: total) }
    }

    /// Rest der Übung überspringen
    func skip() {
        guard phase != .finish else { return }
        trail.append(.skip(index))
        if index + 1 < list.count {
            index += 1
            fill()
            phase = .set
        } else {
            close()
        }
        onRestEnd()
    }

    /// Einen Schritt zurück: letzten Satz streichen oder die übersprungene Übung wieder holen
    func undo() {
        let step = trail.popLast()
        if case let .skip(i)? = step {
            index = i
            fill()
        } else {
            // Nach dem Fortsetzen gibt es keine Schritte mehr, dann zählt der letzte Satz, den es gibt
            guard let i = logs.lastIndex(where: { !$0.sets.isEmpty }) else { return }
            index = i
            let l = logs[i].sets.removeLast()
            reps = l.reps
            load = l.load
        }
        phase = .set
        ended = nil
        onRestEnd()
    }

    // MARK: Umstellen mittendrin

    /// Nach einem Blick in die Erklärung: neue Ziele, neues Gewicht und getauschte Übungen übernehmen
    func refresh(_ data: AppData) {
        let plan = Planner.exercises(data, focus, place), ids = plan.map(\.id)
        if ids != planned {
            if ids.count == planned.count {
                for (old, new) in zip(planned, plan) where old != new.id { swap(old, new, data) }
            } else if let gone = planned.first(where: { !ids.contains($0) }) {
                drop(gone)
            }
            planned = ids
        }
        for (i, e) in list.enumerated() {
            let s = data.state(e.id)
            guard let was = states[e.id], was != s else { continue }
            states[e.id] = s
            if logs[i].sets.isEmpty { logs[i].target = s.target }
            if s.load != was.load { doses[i].load = Dosing.doses(data, [e], form: doses[i].light ? .easy : .normal, phase: .init(index: 0))[0].load }
            // Was du am Satz schon selbst verstellt hast, bleibt stehen, solange sich hier nichts geändert hat
            guard i == index else { continue }
            if s.target != was.target { reps = s.target }
            if s.load != was.load { load = doses[i].load }
        }
    }

    /// Angefangene Übungen bleiben, wie sie sind
    private func swap(_ old: String, _ new: Exercise, _ data: AppData) {
        guard let i = list.firstIndex(where: { $0.id == old }), logs[i].sets.isEmpty, !list.contains(new) else { return }
        // Ob es ein lockerer Tag ist, steht seit dem Start fest
        let light = doses.contains(where: \.light), form = Readiness.of(data, on: day).form, block = Block.phase(data, on: day)
        list[i] = new
        states[new.id] = data.state(new.id)
        logs[i] = ExerciseLog(id: new.id, target: data.state(new.id).target, sets: [])
        last[new.id] = Self.before(data, new.id, day)
        func plan(_ rows: Int) -> [Dose] {
            light ? Dosing.doses(data, list, form: .easy, phase: block)
                : Dosing.doses(data, list, form: form == .easy ? .normal : form, phase: block.light ? .init(index: 0) : block, rows: rows)
        }
        extra[old] = nil
        // Was eine andere Ruderübung schon bekommen hat, gibt es nicht nochmal
        let fresh = plan(max(0, Posture.rows(data, on: day) - extra.values.reduce(0, +)))
        doses[i] = fresh[i]
        extra[new.id] = Self.more(list, fresh, plan(0))[new.id]
        if i == index { fill() }
    }

    /// Getauscht gegen etwas, das ohnehin schon dran ist: dann fällt die Übung weg
    private func drop(_ old: String) {
        guard let i = list.firstIndex(where: { $0.id == old }), logs[i].sets.isEmpty, list.count > 1 else { return }
        list.remove(at: i)
        logs.remove(at: i)
        doses.remove(at: i)
        trail.removeAll { $0 != .set }
        if i < index { index -= 1 } else if i == index {
            if index < list.count { fill() } else { index = list.count - 1; close() }
        }
    }

    // MARK: Ergebnis

    var shoulderMoves: [Exercise] { list.enumerated().filter { $0.element.shoulder && !logs[$0.offset].sets.isEmpty }.map(\.element) }

    /// Log mit allem, was zum Bewerten dazugehört
    private func log(_ i: Int, _ pain: Set<String>) -> ExerciseLog {
        var l = logs[i]
        if list[i].shoulder { l.pain = pain.contains(list[i].id) }
        // Lässt du die Extrasätze für die Haltung weg, geht es trotzdem hoch
        let must = doses[i].sets - (extra[list[i].id] ?? 0)
        if must != list[i].sets { l.planned = must }
        if doses[i].light { l.light = true }
        return l
    }

    /// Neue Werte für das nächste Mal. pain: Übungen, bei denen die Schulter gezwickt hat.
    func outcomes(pain: Set<String>) -> [(exercise: Exercise, outcome: Progression.Outcome)] {
        list.indices.map { i in
            let e = list[i]
            var l = log(i, pain), s = states[e.id]!
            // An lockeren Tagen bleibt dein echtes Gewicht stehen
            if e.kind == .weight, !doses[i].light, let used = l.sets.last?.load {
                if used > s.load {
                    // Mehr aufgelegt zählt. Das Ziel richtet sich danach, was damit ging.
                    s.load = used
                    s.target = min(s.target, max(e.lo, l.sets.map(\.reps).min() ?? 0))
                } else if l.sets.allSatisfy({ $0.load == used }) {
                    s.load = used
                } else {
                    // Mittendrin leichter gemacht: Mit dem alten Gewicht waren die Sätze nicht geschafft
                    let real = s.load
                    l.sets = l.sets.map { $0.load < real ? SetLog(reps: min($0.reps, e.lo - 1), load: $0.load, level: $0.level) : $0 }
                }
            }
            return (e, Progression.next(e, s, l))
        }
    }

    /// Die neuen Werte zum Speichern, je Übung
    func next(pain: Set<String>) -> [String: ExerciseState] {
        Dictionary(outcomes(pain: pain).map { ($0.exercise.id, $0.outcome.state) }) { a, _ in a }
    }

    /// Was dieses Training an Rekorden bringt, verglichen mit dem Stand beim Start
    func records(pain: Set<String>) -> [Record] { RecordBook.new(in: session(pain: pain), after: known.sessions) }

    /// Was es an Höhenmetern bringt: "+50 m, noch 120 m bis zum Gipfel"
    func climbed(pain: Set<String>) -> String? {
        guard hasSets else { return nil }
        var d = known
        Self.add(session(pain: pain), next(pain: pain), to: &d)
        return Climb.gained(known, d, today: day)
    }

    func session(pain: Set<String>) -> Session {
        let l = logs.indices.map { log($0, pain) }.filter { !$0.sets.isEmpty }
        return Session(day: day, focus: focus, place: place, minutes: minutes, logs: l, light: doses.contains(where: \.light) ? true : nil)
    }

    // MARK: Speichern

    /// Trägt ein fertiges Training ein. Zweimal dasselbe bleibt ein Eintrag, zum Beispiel nach doppeltem Tippen.
    static func add(_ s: Session, _ next: [String: ExerciseState], to d: inout AppData) {
        d.sessions.removeAll { $0.day == s.day && $0.focus == s.focus && $0.place == s.place && $0.logs.map(\.id) == s.logs.map(\.id) && $0.logs.map(\.sets) == s.logs.map(\.sets) }
        d.sessions.append(s)
        for (k, v) in next { d.states[k] = v }
        d.draft = nil
        // Erst nach Mitternacht fertig: Der Stern gehört zu dem Tag, an dem du angefangen hast
        guard Ascent.full(d, s.day) else { return }
        var c = d.checks[s.day.iso] ?? DayChecks()
        c.star = true
        d.checks[s.day.iso] = c
    }

    /// Ein Training von einem anderen Tag, das nie gespeichert wurde. Ab der Hälfte der Sätze zählt es, sonst kommt es einfach nochmal dran.
    static func leftover(_ data: AppData, today: Day, now: Date = Date()) -> Workout? {
        guard let d = data.draft, d.day < today, !d.runs(on: today, now: now) else { return nil }
        let w = Workout(data, day: d.day, focus: d.focus, place: d.place, now: now)
        return w.hasSets && 2 * w.setsDone >= w.doses.reduce(0) { $0 + $1.sets } ? w : nil
    }
}

extension Draft {
    /// Lässt sich das noch fortsetzen? Spät am Abend angefangen gilt auch kurz nach Mitternacht noch.
    func runs(on today: Day, now: Date = Date()) -> Bool {
        day == today || day == today - 1 && now.timeIntervalSince(started) < 6 * 3600
    }
}

extension Planner {
    /// Wogegen sich eine Übung in diesem Training tauschen lässt. slot ist der Platz im Plan, an dem sie dort steht.
    static func swaps(_ data: AppData, _ id: String, _ focus: Focus, _ place: Place) -> (slot: String, choices: [String]) {
        let slot = Library.base(focus, place).first { s in
            let pick = data.swaps[s] ?? s
            return (Library.available(pick, at: place) ? pick : s) == id
        } ?? id
        return (slot, ([slot] + Library.get(slot).swaps).filter { $0 != id && Library.available($0, at: place) })
    }
}
