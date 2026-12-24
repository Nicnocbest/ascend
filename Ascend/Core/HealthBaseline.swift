import Foundation

/// Vergleicht die letzte Nacht mit deinen eigenen Normalwerten.
enum HealthBaseline {
    struct Range: Equatable {
        var mid: Double
        var spread: Double
        /// Erst wenige Nächte. Der Bereich ist noch geschätzt und deshalb breiter.
        var early = false
        var low: Double { mid - 2 * spread }
        var high: Double { mid + 2 * spread }
    }

    enum Level: Int, Equatable { case learning, calm, watch, alert }

    struct Reading: Equatable {
        var level: Level
        /// Überschrift und Text für die Karte auf Home und für die Mitteilung
        var title: String
        var detail: String
        /// Kurze Antwort auf „Werde ich krank?“
        var answer: String
        /// Die Zahlen dazu und woran es liegen kann, ohne Ratschlag
        var facts = ""
        /// So viele Nächte fehlen noch: bis zur ersten Einschätzung, danach bis der Normalbereich genau ist
        var missing = 0
        /// So viele Nächte mit Ruhepuls kennt die App
        var nights = 0
        /// Erste Einschätzung aus wenigen Nächten
        var early = false
        /// Von diesem Tag sind die Werte
        var day: Day? = nil
    }

    static let window = 42
    /// So viele Nächte braucht der Normalbereich, um genau zu sein
    static let needed = 14
    /// So viele braucht die erste Einschätzung
    static let first = 5
    /// Mit den Nächten, die gerade verglichen werden: Die 6. bringt die erste Einschätzung, ab der 16. ist alles genau
    static let marks = (first: first + 1, sure: needed + 2)

    static func median(_ v: [Double]) -> Double? {
        guard !v.isEmpty else { return nil }
        let s = v.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    // MARK: Gründe

    /// Was den Ruhepuls auch ohne Krankheit hochtreibt
    enum Cause: Equatable {
        case football, training, sleep
        /// So viele Schläge mehr sind danach normal. Nach Fußball am Abend waren es in einer Studie drei bis vier. Training steckt zum Teil schon im Normalwert.
        var beats: Double {
            switch self {
            case .football: return 3.5
            case .training: return 1
            case .sleep: return 2
            }
        }
    }

    /// "vom Fußball und Training gestern und von der kurzen Nacht"
    static func words(_ c: [Cause]) -> String {
        let sport = [c.contains(.football) ? "Fußball" : nil, c.contains(.training) ? "Training" : nil].compactMap { $0 }
        return [sport.isEmpty ? nil : "vom \(sport.joined(separator: " und ")) gestern", c.contains(.sleep) ? "von der kurzen Nacht" : nil]
            .compactMap { $0 }.joined(separator: " und ")
    }

    // MARK: Nächte

    /// Deine Nächte bis zu einem Tag, einmal herausgesucht. So muss nicht jede Frage wieder alles durchsuchen.
    struct Book {
        private let data: AppData
        private var nights: [Int: HealthDay] = [:]

        /// back: So viele Tage vor last sollen sich noch bewerten lassen
        init(_ data: AppData, to last: Day, back: Int = 1) {
            self.data = data
            for i in (last.index - back - window - 2)...last.index { nights[i] = data.health[Day(index: i).iso] }
        }

        subscript(_ day: Day) -> HealthDay? { nights[day.index] }

        func has(_ day: Day) -> Bool { nights[day.index]?.restingHR != nil }

        /// Gibt es überhaupt schon Werte?
        var empty: Bool { nights.values.allSatisfy { $0.restingHR == nil } }

        /// Werte der Wochen davor. Kranke Nächte bleiben draußen, sonst gälte ein hoher Puls bald als normal.
        private func values(_ key: KeyPath<HealthDay, Double?>, _ gap: Int, before day: Day) -> [Double] {
            (gap...(window + 1)).compactMap { i in Sick.odd(data, day - i) ? nil : nights[day.index - i]?[keyPath: key] }
        }

        /// Mitte und typische Schwankung, unempfindlich gegen einzelne Ausreißer. nil: noch zu wenige Nächte
        private func range(_ key: KeyPath<HealthDay, Double?>, floor: Double, before day: Day) -> Range? {
            // Die letzten zwei Tage zählen nicht mit, sonst verschiebt eine beginnende Erkältung den Normalwert
            var v = values(key, 2, before: day)
            // Nur ganz am Anfang zählt auch die letzte, damit die erste Einschätzung nicht noch später kommt
            if v.count < first { v = values(key, 1, before: day) }
            guard v.count >= first, let m = median(v), let mad = median(v.map { abs($0 - m) }) else { return nil }
            // Je weniger Nächte, desto breiter: bei fünf um 60 Prozent, ab vierzehn gar nicht mehr
            let few = Double(max(0, needed - v.count)) / Double(needed - first)
            return Range(mid: m, spread: max(floor, mad * 1.4826) * (1 + 0.6 * few), early: v.count < needed)
        }

        func pulse(before day: Day) -> Range? { range(\.restingHR, floor: 1.5, before: day) }
        func breath(before day: Day) -> Range? { range(\.respiration, floor: 0.4, before: day) }
        func hrv(before day: Day) -> Range? { range(\.hrv, floor: 5, before: day) }
        func sleep(before day: Day) -> Range? { range(\.sleep, floor: 0.5, before: day) }

        /// Wie viele Nächte mit Ruhepuls es bis zu diesem Tag gibt, höchstens aus den letzten Wochen
        func count(_ day: Day) -> Int { values(\.restingHR, 0, before: day).count }

        /// Wie stark ein Tag abweicht, in typischen Schwankungen. Positiv heißt: der Körper arbeitet mehr als sonst.
        func strain(_ day: Day) -> (pulse: Double?, breath: Double?, hrv: Double?) {
            guard let h = self[day] else { return (nil, nil, nil) }
            func z(_ v: Double?, _ r: @autoclosure () -> Range?) -> Double? {
                guard let v, let r = r() else { return nil }
                return (v - r.mid) / r.spread
            }
            return (z(h.restingHR, pulse(before: day)), z(h.respiration, breath(before: day)), z(h.hrv, hrv(before: day)).map { -$0 })
        }

        /// Woran ein höherer Ruhepuls an diesem Tag auch liegen kann
        func causes(_ day: Day) -> [Cause] {
            var out: [Cause] = []
            let eve = day - 1
            if data.week[eve.weekday].plays, !Sick.on(data, eve, today: day) { out.append(.football) }
            if data.sessions.contains(where: { $0.day == eve && $0.light != true }) { out.append(.training) }
            if let s = self[day]?.sleep, let r = sleep(before: day), s < r.mid - 1.5 { out.append(.sleep) }
            return out
        }

        func level(_ day: Day) -> Level {
            let t = strain(day)
            guard let p = t.pulse, let r = pulse(before: day) else { return .learning }
            // Krank gemeldet: Du weißt es schon
            if Sick.on(data, day, today: day) { return .calm }
            /// Was über Fußball, Training und eine kurze Nacht hinausgeht
            func clear(_ z: Double, _ r: Range, _ day: Day) -> Double { z - min(5, causes(day).reduce(0) { $0 + $1.beats }) / r.spread }
            let q = clear(p, r, day), b = t.breath ?? 0, v = t.hrv ?? 0
            var y = 0.0
            if q >= 2.5, let z = strain(day - 1).pulse, let r = pulse(before: day - 1) { y = clear(z, r, day - 1) }
            // Geht auch der Atem hoch, spricht das eher für krank als für Sport. Deshalb zählt der Puls dann ohne Abzug.
            let alarm = q >= 3.5 || (q >= 2.5 && (v >= 2 || y >= 2.5)) || (p >= 2.5 && b >= 2) || (p >= 1.5 && b >= 3)
            // Nach einer Krankheit braucht der Puls ein paar Tage, das ist keine neue Warnung wert
            if alarm { return Sick.back(data, day) ? .watch : .alert }
            return q >= 2.5 || b >= 3 ? .watch : .calm
        }
    }

    // MARK: Kurze Wege

    static func restingRange(_ data: AppData, before day: Day) -> Range? { Book(data, to: day).pulse(before: day) }
    static func sleepRange(_ data: AppData, before day: Day) -> Range? { Book(data, to: day).sleep(before: day) }
    static func strain(_ data: AppData, on day: Day) -> (pulse: Double?, breath: Double?, hrv: Double?) { Book(data, to: day).strain(day) }
    static func level(_ data: AppData, on day: Day) -> Level { Book(data, to: day).level(day) }

    // MARK: In Worten

    static func reading(_ data: AppData, today: Day) -> Reading {
        let book = Book(data, to: today, back: 2), have = book.count(today)
        // Fehlt die Nacht von heute noch, gilt eine Warnung von gestern weiter
        let stale = !book.has(today) && book.level(today - 1).rawValue >= Level.watch.rawValue
        let day = stale ? today - 1 : today
        if let i = Sick.now(data) { return resting(book, i, today, have) }
        guard let h = book[day], let hr = h.restingHR, let r = book.pulse(before: day) else {
            if book.empty {
                return Reading(level: .learning, title: "Noch keine Werte", detail: "Verbinde deine Fitbit, dann lernt Ascend, was für dich normal ist.",
                               answer: "Noch keine Werte", missing: marks.first)
            }
            // Mit der Nacht von heute wäre schon genug da
            if have >= first, !book.has(today) {
                return Reading(level: .learning, title: "Heute noch keine Werte", detail: "Öffne kurz Google Health, dann kommt deine Nacht hier an.",
                               answer: "Heute noch keine Werte", nights: have)
            }
            let n = max(1, marks.first - have), left = "Noch \(n) \(n == 1 ? "Nacht" : "Nächte")"
            return Reading(level: .learning, title: "Ascend lernt dich noch kennen", detail: "\(left), dann kommt die erste Einschätzung.", answer: left, missing: n, nights: have, day: day)
        }
        let t = book.strain(day), p = t.pulse ?? 0, b = t.breath ?? 0, why = p >= 1.5 ? book.causes(day) : []
        let level = book.level(day), loud = level == .watch || level == .alert
        // Die Zahlen, dann die Atmung, dann der wahrscheinliche Grund
        let same = Num.de(hr, 0) == Num.de(r.mid, 0)
        var facts = [(day == today ? "" : "Gestern: ") + "Ruhepuls \(Num.de(hr, 0)), \(same ? "genau wie sonst" : "sonst \(Num.de(r.mid, 0))")."]
        if b >= 2 { facts.append(p >= 1.5 ? "Du atmest auch schneller." : "Du atmest etwas schneller als sonst.") }
        if !why.isEmpty { facts.append(loud ? "Das kann auch \(words(why)) kommen." : "Das kommt wahrscheinlich \(words(why)).") }
        var out = Reading(level: level, title: "", detail: "", answer: "", facts: facts.joined(separator: " "),
                          missing: r.early ? max(1, marks.sure - have) : 0, nights: have, early: r.early, day: day)
        // Bei wenigen Nächten steht dabei, wie wenig die App noch weiß
        let young = r.early ? " Ascend kennt erst \(have) Nächte von dir, das ist eine erste Einschätzung." : ""
        switch level {
        case .alert:
            out.title = "Du könntest krank werden"
            out.answer = "Könnte sein"
            out.detail = out.facts + young + " Mach heute locker oder Pause, trink viel und geh früh schlafen."
        case .watch where Sick.back(data, day):
            out.title = "Noch nicht ganz wie sonst"
            out.answer = "Du erholst dich noch"
            out.detail = out.facts + " Nach einer Krankheit dauert das oft ein paar Tage."
        case .watch:
            out.title = "Etwas ist anders als sonst"
            out.answer = "Vielleicht"
            out.detail = out.facts + young + " Mach heute lieber locker und schau morgen nochmal."
        default:
            out.title = "Alles wie immer"
            out.answer = r.early ? "Bisher nicht" : "Sieht nicht danach aus"
            out.detail = out.facts
        }
        return out
    }

    /// Krank gemeldet: keine Warnung mehr, nur wie weit der Puls noch weg ist
    private static func resting(_ book: Book, _ i: Ill, _ today: Day, _ have: Int) -> Reading {
        var facts = ""
        if let hr = book[today]?.restingHR, let r = book.pulse(before: today) {
            let more = Int((hr - r.mid).rounded())
            facts = more >= 2 ? "Ruhepuls \(Num.de(hr, 0)), das sind \(more) mehr als sonst." : "Ruhepuls \(Num.de(hr, 0)), wieder wie sonst."
        }
        let detail = [Sick.since(i, today) + ".", facts, "Dein Training wartet, bis du wieder fit bist."].filter { !$0.isEmpty }.joined(separator: " ")
        return Reading(level: .calm, title: "Ruh dich aus", detail: detail, answer: "Krank gemeldet", facts: facts, nights: have, day: today)
    }

    // MARK: Frühere Warnungen

    struct Episode: Equatable, Identifiable {
        var first: Day
        var last: Day
        /// Höchster Ruhepuls und was sonst üblich war
        var peak: Double
        var usual: Double
        /// So viele Tage nach der ersten Warnung hast du dich krank gemeldet
        var ill: Int? = nil
        var id: Int { first.index }
    }

    /// Warnungen der letzten Monate, die neueste zuerst. Was gerade noch gilt, steht ohnehin oben.
    static func history(_ data: AppData, today: Day, days: Int = 180) -> [Episode] {
        let book = Book(data, to: today, back: days)
        var out: [Episode] = []
        for i in stride(from: days, through: 0, by: -1) {
            let d = today - i
            guard book.level(d) == .alert, let hr = book[d]?.restingHR, let r = book.pulse(before: d) else { continue }
            // Ein ruhiger Tag dazwischen trennt keine zwei Warnungen
            if let l = out.last, d - l.last <= 2 {
                out[out.count - 1].last = d
                out[out.count - 1].peak = max(l.peak, hr)
            } else {
                out.append(Episode(first: d, last: d, peak: hr, usual: r.mid))
            }
        }
        for k in out.indices {
            let e = out[k]
            out[k].ill = (data.ill ?? []).first { $0.from >= e.first - 1 && $0.from <= e.last + 4 }.map { max(0, $0.from - e.first) }
        }
        let now = book.level(book.has(today) ? today : today - 1)
        return out.filter { now != .alert || $0.last < today - 1 }.reversed()
    }
}
