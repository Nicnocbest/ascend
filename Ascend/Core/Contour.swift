import Foundation

/// Was über Wochen für ein definierteres Gesicht sorgt und wo du gerade stehst. Keine Note, nur deine eigenen Werte.
enum Contour {
    /// Ein Strich je Tag, der letzte ist heute
    enum Mark: Equatable {
        /// So wie es sein soll
        case good
        /// War da, aber anders
        case less
        /// Nichts bekannt oder nichts geplant
        case none
    }

    struct Row: Equatable, Identifiable {
        enum Kind: String, CaseIterable { case sleep, posture, training, morning, evening }
        var kind: Kind
        var title: String
        /// Große Ziffern, leer solange nichts bekannt ist
        var value = ""
        /// Klein daneben
        var unit = ""
        var text: String
        var marks: [Mark] = []
        /// Sagt VoiceOver zu den Ziffern
        var spoken = ""
        var id: String { kind.rawValue }
    }

    static let lead = "Das meiste machen Wachstum und Gene."
    static let rest = "Das hier ist der Teil, den du selbst in der Hand hast."
    static let legend = "Helle Striche: Da hat es gepasst."
    static let myth = "Mewing, Kiefertrainer und hartes Kaugummi. Dafür gibt es keinen Beleg, und deinem Kiefergelenk können sie schaden."

    static func rows(_ d: AppData, _ today: Day) -> [Row] { [sleep(d, today), posture(d, today), training(d, today), morning(d, today), evening(d, today)] }

    private static func week(_ today: Day) -> [Day] { (0..<7).reversed().map { today - $0 } }

    // MARK: Schlaf

    private static func sleep(_ d: AppData, _ today: Day) -> Row {
        let marks = week(today).map { day -> Mark in d.health[day.iso]?.sleep.map { Nights.full($0) ? .good : .less } ?? .none }
        let why = "Nach kurzen Nächten ist das Gesicht oft geschwollen."
        guard let h = Nights.trend(d, until: today)?.average else {
            let n = 3 - marks.filter { $0 != .none }.count
            return Row(kind: .sleep, title: "Genug Schlaf", text: "\(why) Noch \(n == 1 ? "eine Nacht" : "\(Num.words(n).lowercased()) Nächte") mit der Fitbit, dann steht hier dein Schnitt.", marks: marks)
        }
        let miss = Nights.much(max(1, Int(((Nights.enough - h) * 60).rounded()))), one = miss.contains("eine ") || miss.hasPrefix("1 ")
        return Row(kind: .sleep, title: "Genug Schlaf", value: Num.hours(h), unit: "Stunden im Schnitt",
                   text: Nights.full(h) ? "\(why) Mit über 8 Stunden passt es bei dir." : "\(why) Bis 8 Stunden \(one ? "fehlt" : "fehlen") dir \(miss).",
                   marks: marks, spoken: "Im Schnitt \(Nights.spoken(h))")
    }

    // MARK: Haltung

    private static func posture(_ d: AppData, _ today: Day) -> Row {
        let w = Posture.week(d, until: today).sum, why = "Ein vorgeschobener Kopf lässt die Kinnlinie weich wirken."
        guard w.total >= Posture.counts else {
            return Row(kind: .posture, title: "Kopf gerade", text: "\(why) Miss auf Home unter Haltung, wie gerade du sitzt.")
        }
        let marks = week(today).map { day -> Mark in
            let x = Posture.day(d, day)
            return x.total < Posture.counts ? .none : x.share >= Posture.fine ? .good : .less
        }
        return Row(kind: .posture, title: "Kopf gerade", value: "\(w.percent)\(Num.gap)%", unit: "der Zeit gerade", text: why, marks: marks, spoken: "\(w.percent) Prozent der Zeit gerade")
    }

    // MARK: Training

    private static func training(_ d: AppData, _ today: Day) -> Row {
        let plan = Planner.week(d, containing: today), why = "Breitere Schultern und ein stärkerer Rücken lassen Hals und Gesicht definierter wirken."
        let done = plan.filter(\.done).count, goal = max(done, Planner.often(d))
        if Sick.on(d, today, today: today) { return Row(kind: .training, title: "Rücken und Schultern", text: "\(why) Jetzt werd erst mal gesund.") }
        // Eine Woche hat nur so viele Striche, wie Trainings drin sind
        let marks = (0..<goal).map { $0 < done ? Mark.good : .less }
        return Row(kind: .training, title: "Rücken und Schultern", value: "\(done)", unit: "von \(goal) Trainings diese Woche", text: why, marks: marks, spoken: "\(done) von \(goal) Trainings diese Woche")
    }

    // MARK: Morgens

    private static func morning(_ d: AppData, _ today: Day) -> Row {
        let title = "Morgens kühlen", why = "Kühlen und Ausstreichen nehmen Schwellungen für ein paar Stunden."
        guard let c = d.care else { return Row(kind: .morning, title: title, text: "\(why) Richte auf Home die Pflege ein, dann ist es jeden Morgen dabei.") }
        guard c.puff != false else { return Row(kind: .morning, title: title, text: "\(why) Bei dir ist es aus. An geht es in den Einstellungen unter Pflege.") }
        let marks = week(today).map { day -> Mark in
            if d.checks[day.iso]?.care?.contains(.morning) == true { return .good }
            // Heute kann noch kommen, und vor dem Einrichten zählt nichts
            return day >= today || day < c.from ? .none : .less
        }
        let n = marks.filter { $0 == .good }.count
        return Row(kind: .morning, title: title, value: "\(n)", unit: "von 7 Tagen", text: why, marks: marks, spoken: "\(n) von 7 Tagen")
    }

    // MARK: Abends

    /// Nur was du angetippt hast. Kein Verbot, und getrunken wird nie weniger.
    private static func evening(_ d: AppData, _ today: Day) -> Row {
        let title = "Abends leichter", why = "Spät und salzig macht das Gesicht morgens oft dicker. Weniger trinken hilft dagegen nicht."
        let first = d.checks.compactMap { k, v in v.habits == nil ? nil : Day(iso: k) }.min()
        // Gestern ist der letzte Abend, zu dem du etwas sagen konntest
        let marks = week(today - 1).map { day -> Mark in
            guard let first, day >= first else { return .none }
            return d.checks[day.iso]?.habits?.contains(.salty) == true ? .less : .good
        }
        guard marks.contains(where: { $0 != .none }) else {
            return Row(kind: .evening, title: title, text: "\(why) Tipp bei deiner Haut an, was gestern war, dann zählt es hier mit.")
        }
        let n = marks.filter { $0 == .less }.count, all = marks.filter { $0 != .none }.count
        return Row(kind: .evening, title: title, value: "\(n)", unit: "von \(all) \(all == 1 ? "Abend" : "Abenden") spät und salzig", text: why, marks: marks, spoken: "\(n) von \(all) Abenden spät und salzig")
    }
}
