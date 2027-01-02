import Foundation

/// Was die Stimme im Training sagt und wann. Kurze Sätze, so wie jemand neben dir. Kennt keinen Ton, damit sich alles testen lässt.
@MainActor
enum Coach {
    /// Ein Satz und in wie vielen Sekunden er kommt
    struct Line: Equatable {
        var after: Double
        var text: String
    }

    /// Ändert sich etwas davon, ist etwas Neues dran
    struct Beat: Equatable {
        /// Welcher Satz bei welcher Übung
        struct Place: Equatable {
            var id: String
            var set: Int
        }

        var phase: Workout.Phase
        var place: Place

        @MainActor init(_ w: Workout) { (phase, place) = (w.phase, Place(id: w.exercise.id, set: w.setNumber)) }
    }

    /// So kurz vor dem Ende der Pause kommt der Hinweis
    static let soon = 10.0

    // MARK: Satz

    /// Vor der Übung alles: "Bankdrücken. 18,75 Kilo pro Seite, 8 Mal." Danach nur noch "Satz 2. 8 Mal."
    static func set(_ w: Workout, short: Bool = false) -> String {
        let e = w.exercise, reps = w.phase == .set ? w.reps : w.state.target
        let many = e.kind == .hold ? "\(reps) Sekunden halten" : "\(reps) Mal" + (e.note.contains("je Arm") ? " pro Arm" : "")
        let last = w.setNumber == w.dose.sets && w.dose.sets > 1
        if w.logs[w.index].sets.isEmpty { return short ? "\(many)." : "\(e.name). \(load(w).map { $0 + ", " } ?? "")\(many)." }
        if w.open { return "\(last ? "Letzter Satz. " : "")So viele, wie sauber gehen." }
        return "\(last ? "Letzter Satz" : "Satz \(w.setNumber)"). \(many)."
    }

    /// "18,75 Kilo pro Seite" oder die Stufe, zum Beispiel "3 Sekunden runter"
    private static func load(_ w: Workout) -> String? {
        let e = w.exercise
        if e.kind == .weight { return spoken(Progression.loadText(e, w.load)) }
        return w.state.level > 0 && e.levels.indices.contains(w.state.level) ? e.levels[w.state.level] : nil
    }

    /// Ganz am Anfang oder wenn du später weitermachst
    static func hello(_ w: Workout) -> String {
        w.hasSets ? "Weiter geht's. \(set(w))" : "Los geht's. \(w.dose.light ? "Heute locker. " : "")\(set(w))"
    }

    // MARK: Pause

    /// fresh: Die Pause hat gerade angefangen. Kommt eine neue Übung, sagt sie das sofort, dann bleibt Zeit zum Umbauen.
    static func rest(_ w: Workout, _ seconds: Double, fresh: Bool) -> [Line] {
        let new = w.logs[w.index].sets.isEmpty
        var out: [Line] = []
        if fresh, new { out.append(Line(after: 1, text: ahead(w))) }
        if seconds >= 2.5 * soon { out.append(Line(after: seconds - soon, text: "Noch zehn Sekunden.")) }
        out.append(Line(after: seconds, text: "Los. \(set(w, short: new))"))
        return out
    }

    /// "Als Nächstes Langhantelrudern, 12,5 Kilo pro Seite. 5 Kilo runter, 1,25 Kilo drauf, je Seite."
    static func ahead(_ w: Workout) -> String {
        let plates = w.change.map { " " + spoken($0) + ($0.hasSuffix(".") ? "" : ".") } ?? ""
        return "Als Nächstes \(w.exercise.name)\(load(w).map { ", " + $0 } ?? "").\(plates)"
    }

    // MARK: Halten

    static func hold(_ seconds: Double) -> [Line] {
        var out: [Line] = []
        if seconds >= 40 { out.append(Line(after: (seconds / 2).rounded(), text: "Halbzeit.")) }
        if seconds >= 20 { out.append(Line(after: seconds - soon, text: "Noch zehn.")) }
        return out + [Line(after: seconds, text: "Geschafft.")]
    }

    // MARK: Nicken

    static let asks = "Geschafft?"
    static let hint = "Nick einfach, wenn du fertig bist."
    static let ready = "Nick, wenn es losgeht."
    static let count = "Drei, zwei, eins, los."
    static let onward = "Weiter?"
    static let okay = "Okay."

    /// Nach dem Kopfschütteln: "Sieben?"
    static func fewer(_ n: Int) -> String { word(n) + "?" }

    /// Nach einem offenen Satz: "Acht. Mehr?"
    static func more(_ n: Int) -> String { word(n) + ". Mehr?" }

    /// "Acht notiert."
    static func noted(_ n: Int) -> String { word(n) + " notiert." }

    /// Gemeint sind Wiederholungen, deshalb „Eine“ und „Keine“
    private static func word(_ n: Int) -> String {
        let small = ["Keine", "Eine", "Zwei", "Drei", "Vier", "Fünf", "Sechs", "Sieben", "Acht", "Neun", "Zehn", "Elf", "Zwölf"]
        return small.indices.contains(n) ? small[n] : "\(n)"
    }

    // MARK: Ende

    static func done(_ w: Workout) -> String {
        guard w.hasSets else { return "" }
        let sets = w.setsDone == 1 ? "Ein Satz" : "\(w.setsDone) Sätze", time = w.minutes == 1 ? "einer Minute" : "\(w.minutes) Minuten"
        let up = w.outcomes(pain: []).filter(\.outcome.better).count, best = w.records(pain: []).map { Library.get($0.exercise).name }
        var t = "Training geschafft. \(sets) in \(time)."
        if let b = best.first {
            t += best.count == 1 ? " Neuer Rekord: \(b)." : " \(best.count) neue Rekorde."
        } else if up > 0 {
            t += up == 1 ? " Bei einer Übung geht es hoch." : " Bei \(up) Übungen geht es hoch."
        }
        return t
    }

    // MARK: Aufwärmen

    /// "Armkreisen. Große, ruhige Kreise, erst vorwärts, dann zurück."
    static func step(_ s: Warmup.Step) -> String {
        s.seconds > 0 ? "\(s.name). \(s.text)" : "\(s.name). \(spoken(s.load)), \(s.reps) Mal. \(s.text)"
    }

    /// Zum Vorlesen: Kilo statt kg, und normale Leerzeichen
    static func spoken(_ t: String) -> String { t.replacingOccurrences(of: Num.gap, with: " ").replacingOccurrences(of: " kg", with: " Kilo") }
}

extension Workout {
    /// kg je Seite, die von der letzten Übung noch auf der Stange liegen. Nur vor dem ersten Satz.
    var loaded: Double? {
        guard logs[index].sets.isEmpty else { return nil }
        for i in (0..<index).reversed() {
            if let s = logs[i].sets.last, list[i].atDad == exercise.atDad, let side = Rack.side(list[i], s.load) { return side }
        }
        return nil
    }

    /// Welche Scheiben dafür runter und drauf müssen
    var change: String? {
        guard exercise.kind == .weight, let old = loaded, let now = Rack.side(exercise, load), let a = Progression.plates(old, Rack.stock(exercise)), let b = Progression.plates(now, Rack.stock(exercise)) else { return nil }
        return Rack.change(from: a, to: b)
    }
}
