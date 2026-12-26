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

    /// Einmal Klingeln. Art und Zeitpunkt stecken in der Kennung bei iOS, so braucht es daneben keine eigene Liste, die nicht mehr stimmen könnte.
    struct Ring: Hashable {
        enum Kind: Int { case wake = 1, nap, test }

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
        guard let w = d.settings.wake else { return nil }
        if let o = w.once, o.day == day { return o.hour }
        return (Bedtime.free(day) ? w.free : w.work) ? Bedtime.wake(d, on: day).hour : nil
    }

    /// Alles, was ab jetzt bei iOS stehen soll
    static func rings(_ d: AppData, now: Date, _ cal: Calendar = .current) -> [Ring] {
        let today = Day(now, calendar: cal)
        return (0..<ahead).compactMap { i in hour(d, on: today + i).map { Bedtime.date($0, today + i, cal) } }.filter { $0 > now }.map { Ring(.wake, $0) }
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
    static func change(want: [Ring], have: [Ring], ringing: [Ring] = [], on: Bool) -> (drop: [Ring], add: [Ring]) {
        let drop = have.filter { r in
            guard !ringing.contains(r) else { return false }
            switch r.kind {
            case .wake: return !want.contains(r)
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
