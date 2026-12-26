import Foundation

/// Der Wecker. Er klingelt über AlarmKit, also auch bei Stumm und „Nicht stören“. Die Uhrzeiten selbst stehen in `Settings.wakeWork` und `wakeFree`.
struct Wake: Codable, Equatable {
    /// Ein einzelner Morgen, der anders ist
    struct Once: Codable, Equatable {
        var day: Day
        /// Stunden, nil heißt: an diesem Morgen gar nicht
        var hour: Double?
    }

    /// An Schultagen
    var work = true
    /// Am Wochenende und in den Ferien
    var free = false
    var once: Once? = nil
    /// So viele Liegestütze, bis er Ruhe gibt. nil heißt: Ausmachen reicht
    var task: Int? = nil
}

extension Wake {
    /// So weit im Voraus steht er bei iOS. Mehr braucht es nicht: Alle sieben Tage muss Ascend ohnehin neu aufs iPhone.
    static let ahead = 8
    /// So viele Minuten gibt „Noch 9 Minuten“ dazu, wie beim Wecker von Apple
    static let nap = 9.0
    /// Früher kommt die Mitteilung vom Morgen auch dann nicht, wenn du den Wecker nicht ausmachst
    static let after = 10

    // Die Aufgabe: Solange sie offen ist, bringt Ausmachen nur kurz Ruhe
    /// So viele Liegestütze gibt es zur Auswahl
    static let goals = [5, 10, 15, 20]
    /// So viele Minuten nach dem Ausmachen klingelt er wieder
    static let again = 3.0
    /// So lange bleibt sie offen, in Minuten. Danach ist der Morgen auch ohne sie vorbei.
    static let patience = 45

    /// Was schon vorher bei iOS bereitsteht, in Minuten nach dem Wecker. Normal rückt Ascend beim Ausmachen selbst nach, das hier ist nur die Reserve.
    /// heard false: iOS sagt beim Ausmachen nie Bescheid, dann muss alles vorher feststehen. Sonst so wenig wie möglich:
    /// Klingeln mehrere übereinander, weil keiner sie ausmacht, verstummen bei iOS manchmal alle.
    static func spare(_ heard: Bool?) -> [Double] { heard == false ? [5, 10, 15] : [5] }

    /// Eine offene Aufgabe
    struct Duty: Equatable {
        /// real: Er hat geklingelt. early: Du machst sie von selbst schon kurz vorher. drill: nur zum Ausprobieren
        enum Kind { case real, early, drill }

        var goal: Int
        /// Seit wann es klingelt
        var since: Date
        var kind = Kind.real

        var ends: Date { since.addingTimeInterval(kind == .drill ? 10 * 60 : Double(Wake.patience) * 60) }
        /// So viele Minuten nach dem Ausmachen geht es weiter. Beim Ausprobieren willst du nicht lange warten.
        var again: Double { kind == .drill ? 1 : Wake.again }
    }

    /// Einmal Klingeln. Art und Zeitpunkt stecken in der Kennung bei iOS, so braucht es daneben keine eigene Liste, die nicht mehr stimmen könnte.
    struct Ring: Hashable {
        /// must: Der Wecker mit Aufgabe, er sieht anders aus als der ohne. again: Die Aufgabe ist noch offen.
        enum Kind: Int { case wake = 1, nap, test, again, must }

        var kind: Kind
        var at: Date

        init(_ kind: Kind, _ at: Date) {
            self.kind = kind
            self.at = Date(timeIntervalSince1970: at.timeIntervalSince1970.rounded())
        }

        private static let mark = "A5CE4D00-0000-4000-800"

        var id: UUID {
            let n = String(max(0, Int(at.timeIntervalSince1970)), radix: 16, uppercase: true)
            return UUID(uuidString: Self.mark + "\(kind.rawValue)-" + String(repeating: "0", count: max(0, 12 - n.count)) + n) ?? UUID()
        }

        /// nil heißt: Der Wecker ist nicht von hier
        init?(_ id: UUID) {
            let s = id.uuidString, tail = s.dropFirst(Self.mark.count)
            guard s.hasPrefix(Self.mark), let k = tail.first.flatMap({ Int(String($0)) }).flatMap(Kind.init), let n = Int(tail.dropFirst(2), radix: 16) else { return nil }
            self.init(k, Date(timeIntervalSince1970: Double(n)))
        }
    }

    // MARK: Wann

    /// Wann er an diesem Tag klingelt, in Stunden. nil heißt: gar nicht
    static func hour(_ d: AppData, on day: Day) -> Double? {
        // Die Aufgabe schon vorher geschafft: Dann bleibt es an diesem Tag still
        guard let w = d.settings.wake, w.task == nil || d.tasked != day else { return nil }
        if let o = w.once, o.day == day { return o.hour }
        return (Bedtime.free(day) ? w.free : w.work) ? Bedtime.wake(d, on: day).hour : nil
    }

    /// Alles, was ab jetzt bei iOS stehen soll. heard: siehe `spare`
    static func rings(_ d: AppData, now: Date, heard: Bool? = nil, _ cal: Calendar = .current) -> [Ring] {
        let today = Day(now, calendar: cal)
        let all = (0..<ahead).compactMap { i in hour(d, on: today + i).map { Bedtime.date($0, today + i, cal) } }.filter { $0 > now }
        guard d.settings.wake?.task != nil else { return all.map { Ring(.wake, $0) } }
        let more = all.first.map { at in spare(heard).map { Ring(.again, at.addingTimeInterval($0 * 60)) } } ?? []
        return all.map { Ring(.must, $0) } + more
    }

    /// Es hat heute geklingelt, und die Aufgabe ist noch nicht geschafft
    static func duty(_ d: AppData, now: Date, _ cal: Calendar = .current) -> Duty? {
        let day = Day(now, calendar: cal)
        guard let n = d.settings.wake?.task, let h = hour(d, on: day) else { return nil }
        let u = Duty(goal: n, since: Bedtime.date(h, day, cal))
        return now >= u.since && now < u.ends ? u : nil
    }

    /// Schon vor dem Wecker wach: So kurz davor kannst du sie gleich erledigen, dann klingelt es heute gar nicht
    static func early(_ d: AppData, now: Date, _ cal: Calendar = .current) -> Duty? {
        let day = Day(now, calendar: cal)
        guard let n = d.settings.wake?.task, let h = hour(d, on: day) else { return nil }
        let left = Bedtime.date(h, day, cal).timeIntervalSince(now)
        return left > 0 && left < 2 * 3600 ? Duty(goal: n, since: now, kind: .early) : nil
    }

    /// Der nächste Morgen, an dem er klingelt. Auch nach den Ferien, obwohl er da noch nicht bei iOS steht.
    static func next(_ d: AppData, now: Date, _ cal: Calendar = .current) -> (day: Day, hour: Double)? {
        let today = Day(now, calendar: cal)
        for i in 0..<70 {
            if let h = hour(d, on: today + i), Bedtime.date(h, today + i, cal) > now { return (today + i, h) }
        }
        return nil
    }

    /// Der Morgen, für den „nur einmal anders“ gilt: der nächste, der noch nicht vorbei ist
    static func morning(_ d: AppData, now: Date, _ cal: Calendar = .current) -> Day {
        let today = Day(now, calendar: cal)
        return Bedtime.date(hour(d, on: today) ?? Bedtime.wake(d, on: today).hour, today, cal) > now ? today : today + 1
    }

    /// Was bei iOS wegmuss und was fehlt. Was gerade klingelt, bleibt. „Noch 9 Minuten“ fällt nur weg, wenn der Wecker ganz aus ist.
    /// open: Die Aufgabe ist offen. Dann bleibt alles stehen, was dich noch wecken soll.
    static func change(want: [Ring], have: [Ring], ringing: [Ring] = [], on: Bool, open: Bool = false) -> (drop: [Ring], add: [Ring]) {
        let drop = have.filter { r in
            guard !ringing.contains(r) else { return false }
            switch r.kind {
            case .wake, .must: return !want.contains(r)
            case .again: return !open && !want.contains(r)
            case .nap: return !on
            case .test: return false
            }
        }
        return (drop, want.filter { !have.contains($0) })
    }

    // MARK: Einstellen

    /// Schaltet ihn für Schultage oder für freie Tage ein und aus. Ohne eigene Zeit gilt ab jetzt fest die, zu der du sonst aufwachst.
    /// Sonst würde er mit deinen Nächten mitwandern. from: der nächste Morgen
    static func set(_ d: inout AppData, free: Bool, _ on: Bool, from: Day) {
        var w = d.settings.wake ?? Wake(work: false)
        if free { w.free = on } else { w.work = on }
        d.settings.wake = w
        guard on, (free ? d.settings.wakeFree : d.settings.wakeWork) == nil, let day = (0..<60).map({ from + $0 }).first(where: { Bedtime.free($0) == free && w.once?.day != $0 }) else { return }
        let h = Bedtime.wake(d, on: day).hour
        if free { d.settings.wakeFree = h } else { d.settings.wakeWork = h }
    }

    /// Ein Morgen, an dem es anders ist. Was ohnehin gilt, braucht keine Ausnahme.
    static func once(_ d: inout AppData, _ day: Day, _ hour: Double?) {
        d.settings.wake?.once = nil
        if Self.hour(d, on: day) != hour { d.settings.wake?.once = Once(day: day, hour: hour) }
    }

    // MARK: Texte

    /// "Morgen", "Heute", "Donnerstag", "7. Januar"
    static func name(_ day: Day, today: Day) -> String {
        switch day - today {
        case 0: return "Heute"
        case 1: return "Morgen"
        case 2..<7: return day.longName
        default: return day.dayMonth
        }
    }

    /// "in 8 Stunden 20 Minuten", "in 5 Minuten"
    static func left(_ seconds: Double) -> String {
        let m = max(1, Int((seconds / 60).rounded(.up))), h = m / 60, r = m % 60
        let hours = h == 0 ? nil : "\(h)\(Num.gap)\(h == 1 ? "Stunde" : "Stunden")", rest = r == 0 ? nil : "\(r)\(Num.gap)\(r == 1 ? "Minute" : "Minuten")"
        return "in " + [hours, rest].compactMap { $0 }.joined(separator: " ")
    }

    /// Die Zeile unter „Wecker“: "Klingelt morgen um 6:30"
    static func line(_ d: AppData, now: Date, _ cal: Calendar = .current) -> String {
        guard let n = next(d, now: now, cal) else { return "Klingelt auch bei Stumm und „Nicht stören“" }
        let gap = n.day - Day(now, calendar: cal), day = name(n.day, today: Day(now, calendar: cal))
        return "Klingelt \(gap < 2 ? day.lowercased() : "am \(day)") um \(Bedtime.text(n.hour))"
    }
}
