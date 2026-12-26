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
    /// Was du machen musst, bis er Ruhe gibt. nil heißt: Ausmachen reicht
    var job: Job? = nil
    /// So viele Liegestütze oder Rechenaufgaben. nil heißt: so viele wie vorgegeben
    var goal: Int? = nil
    /// Strichcode vom Reiniger im Bad. nil heißt: Der erste, den du scannst, wird es
    var code: String? = nil
    /// Geht die Lampe schon vorher langsam auf? nil heißt: ja
    var dawn: Bool? = nil

    enum Job: String, Codable, CaseIterable, Identifiable {
        /// Raus aus dem Bett: erst die Hose scannen, dann im Bad den Reiniger
        case bed
        case push
        case math
        var id: String { rawValue }
    }

    /// Ein Schritt davon
    enum Step: Equatable {
        /// Eine deiner Lampen muss leuchten
        case light
        case pants
        /// nil heißt: irgendein Strichcode im Bad
        case code(String?)
        case push(Int)
        case math(Int)
    }
}

extension Wake {
    /// So weit im Voraus steht er bei iOS. Mehr braucht es nicht: Alle sieben Tage muss Ascend ohnehin neu aufs iPhone.
    static let ahead = 8
    /// Früher kommt die Mitteilung vom Morgen auch dann nicht, wenn du den Wecker nicht ausmachst
    static let after = 10

    // Schlummern gibt es nicht. Solange noch ein Schritt offen ist, bringt Ausmachen nur kurz Ruhe.
    /// So viele Sekunden nach dem Ausmachen klingelt er wieder
    static let again = 20.0
    /// Bist du dabei, bleibt es so viele Sekunden still. Wer weitermacht, schiebt es immer weiter.
    static let calm = 75.0
    /// So lange bleibt die Aufgabe offen, in Minuten. Danach ist der Morgen auch ohne sie vorbei.
    static let patience = 45

    /// Was schon vorher bei iOS bereitsteht, in Minuten nach dem Wecker. Normal rückt Ascend beim Ausmachen selbst nach, das hier ist nur die Reserve.
    /// heard false: iOS sagt beim Ausmachen nie Bescheid, dann muss alles vorher feststehen. Sonst so wenig wie möglich:
    /// Klingeln mehrere übereinander, weil keiner sie ausmacht, verstummen bei iOS manchmal alle.
    static func spare(_ heard: Bool?) -> [Double] { heard == false ? [2, 4, 6, 8, 10, 13, 16, 20, 25, 30] : [5] }

    /// Eine offene Aufgabe
    struct Duty: Equatable {
        /// real: Er hat geklingelt. early: Du machst sie von selbst schon kurz vorher. drill: nur zum Ausprobieren
        enum Kind { case real, early, drill }

        var steps: [Step]
        /// Seit wann es klingelt
        var since: Date
        var kind = Kind.real

        var ends: Date { since.addingTimeInterval(kind == .drill ? 10 * 60 : Double(Wake.patience) * 60) }
        /// Nur das Licht: Das macht Ascend selbst, dafür musst du nichts tun
        var easy: Bool { steps == [.light] }
    }

    /// Einmal Klingeln. Art und Zeitpunkt stecken in der Kennung bei iOS, so braucht es daneben keine eigene Liste, die nicht mehr stimmen könnte.
    struct Ring: Hashable {
        /// must: Der Wecker mit Aufgabe, er sieht anders aus als der ohne. again: Die Aufgabe ist noch offen.
        enum Kind: Int { case wake = 1, test = 3, again, must }

        var kind: Kind
        var at: Date
        /// Was auf ihm steht, siehe `look`. Wählst du eine andere Aufgabe, ist es ein anderer Wecker, und iOS bekommt ihn neu.
        var look: Int

        init(_ kind: Kind, _ at: Date, look: Int = 0) {
            self.kind = kind
            self.at = Date(timeIntervalSince1970: at.timeIntervalSince1970.rounded())
            self.look = look
        }

        private static let mark = "A5CE4D00-0000-4000-800"

        var id: UUID {
            func hex(_ v: Int, _ wide: Int) -> String { let s = String(max(0, v), radix: 16, uppercase: true); return String(repeating: "0", count: max(0, wide - s.count)) + s }
            return UUID(uuidString: Self.mark + "\(kind.rawValue)-" + hex(look, 4) + hex(Int(at.timeIntervalSince1970), 8)) ?? UUID()
        }

        /// nil heißt: Der Wecker ist nicht von hier
        init?(_ id: UUID) {
            let s = id.uuidString, tail = s.dropFirst(Self.mark.count)
            guard s.hasPrefix(Self.mark), let k = tail.first.flatMap({ Int(String($0)) }).flatMap(Kind.init), let l = Int(tail.dropFirst(2).prefix(4), radix: 16), let n = Int(tail.dropFirst(6), radix: 16) else { return nil }
            self.init(k, Date(timeIntervalSince1970: Double(n)), look: l)
        }
    }

    // MARK: Aufgabe

    /// Was an diesem Tag zu tun ist, bis er Ruhe gibt. Leer heißt: Ausmachen reicht
    static func steps(_ d: AppData, on day: Day) -> [Step] {
        let w = d.settings.wake, home = d.place(on: day) != .dad
        // Die Lampe hängt zuhause. Bei Papa könnte sie nie angehen, und der Reiniger steht vielleicht auch nicht da.
        let light: [Step] = home && d.settings.lamps?.isEmpty == false ? [.light] : []
        switch w?.job {
        case nil: return light
        case .bed: return light + [.pants, .code(home ? w?.code : nil)]
        case .push: return light + [.push(w?.goal ?? Job.push.goals[1])]
        case .math: return light + [.math(w?.goal ?? Job.math.goals[1])]
        }
    }

    // MARK: Wann

    /// Wann er an diesem Tag klingelt, in Stunden. nil heißt: gar nicht
    static func hour(_ d: AppData, on day: Day) -> Double? {
        // Die Aufgabe schon vorher geschafft: Dann bleibt es an diesem Tag still
        guard let w = d.settings.wake, w.job == nil || d.tasked != day else { return nil }
        if let o = w.once, o.day == day { return o.hour }
        return (Bedtime.free(day) ? w.free : w.work) ? Bedtime.wake(d, on: day).hour : nil
    }

    /// Alles, was ab jetzt bei iOS stehen soll. heard: siehe `spare`
    static func rings(_ d: AppData, now: Date, heard: Bool? = nil, _ cal: Calendar = .current) -> [Ring] {
        let today = Day(now, calendar: cal)
        var out: [Ring] = [], more: [Ring] = []
        for day in (0..<ahead).map({ today + $0 }) {
            guard let at = hour(d, on: day).map({ Bedtime.date($0, day, cal) }), at > now else { continue }
            let l = look(steps(d, on: day))
            // Die Reserve steht nur für den nächsten Morgen da
            if l > 0, out.isEmpty { more = spare(heard).map { Ring(.again, at.addingTimeInterval($0 * 60), look: l) } }
            out.append(Ring(l > 0 ? .must : .wake, at, look: l))
        }
        return out + more
    }

    /// Kurzzeichen für das, was auf dem Wecker steht. 0 heißt: nichts zu tun
    private static func look(_ s: [Step]) -> Int {
        switch s.first(where: { $0 != .light }) {
        case nil: return s.isEmpty ? 0 : 1
        case .push: return 3
        case .math: return 4
        default: return 2
        }
    }

    /// Es hat heute geklingelt, und die Aufgabe ist noch nicht geschafft
    static func duty(_ d: AppData, now: Date, _ cal: Calendar = .current) -> Duty? {
        let day = Day(now, calendar: cal), s = steps(d, on: day)
        // Ist nur das Licht dran, ist es mit dem ersten Leuchten erledigt
        guard !s.isEmpty, d.tasked != day, let h = hour(d, on: day) else { return nil }
        let u = Duty(steps: s, since: Bedtime.date(h, day, cal))
        return now >= u.since && now < u.ends ? u : nil
    }

    /// Schon vor dem Wecker wach: So kurz davor kannst du sie gleich erledigen, dann klingelt es heute gar nicht
    static func early(_ d: AppData, now: Date, _ cal: Calendar = .current) -> Duty? {
        let day = Day(now, calendar: cal)
        guard d.settings.wake?.job != nil, let h = hour(d, on: day) else { return nil }
        let left = Bedtime.date(h, day, cal).timeIntervalSince(now)
        return left > 0 && left < 2 * 3600 ? Duty(steps: steps(d, on: day), since: now, kind: .early) : nil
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

    /// Was bei iOS wegmuss und was fehlt. Was gerade klingelt, bleibt.
    /// open: Die Aufgabe ist offen. Dann bleibt alles stehen, was dich noch wecken soll.
    static func change(want: [Ring], have: [Ring], ringing: [Ring] = [], open: Bool = false) -> (drop: [Ring], add: [Ring]) {
        let drop = have.filter { r in
            guard !ringing.contains(r) else { return false }
            switch r.kind {
            case .wake, .must: return !want.contains(r)
            case .again: return !open && !want.contains(r)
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

    /// Was auf dem Wecker steht: Titel, Knopf und sein Zeichen. Der Knopf fehlt, wenn es nichts zu tun gibt.
    static func banner(_ kind: Ring.Kind, _ steps: [Step]) -> (title: String, button: String?, icon: String) {
        let first = steps.first { $0 != .light }
        let (more, button, icon): (String, String?, String)
        switch first {
        case nil: (more, button, icon) = ("Erst Licht, dann Ruhe", steps.isEmpty ? nil : "Licht an", "lightbulb.fill")
        case .push: (more, button, icon) = ("Erst Liegestütze, dann Ruhe", "Liegestütze", "figure.strengthtraining.traditional")
        case .math: (more, button, icon) = ("Erst rechnen, dann Ruhe", "Rechnen", "function")
        default: (more, button, icon) = ("Raus aus dem Bett", "Hose scannen", "viewfinder")
        }
        return (kind == .test && steps.isEmpty ? "So klingelt es" : kind == .again || kind == .test ? more : "Guten Morgen", button, icon)
    }

    /// Die Mitteilung, wenn du ihn nur ausgemacht hast
    static func call(_ steps: [Step]) -> (title: String, body: String) {
        let end = "Sonst klingelt es gleich wieder."
        switch steps.first(where: { $0 != .light }) {
        case nil: return ("Erst Licht, dann Ruhe", "Deine Lampe ist noch aus. Drück auf den Lichtschalter.")
        case let .push(n): return ("\(n) Liegestütze, dann ist Ruhe", "Tipp hier und leg das iPhone auf den Boden. \(end)")
        case let .math(n): return ("\(n) Aufgaben, dann ist Ruhe", "Tipp hier und rechne los. \(end)")
        default: return ("Raus aus dem Bett", "Tipp hier und scann deine Hose. \(end)")
        }
    }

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

extension Wake.Job {
    var title: String {
        switch self {
        case .bed: return "Raus aus dem Bett"
        case .push: return "Liegestütze"
        case .math: return "Rechnen"
        }
    }

    var text: String {
        switch self {
        case .bed: return "Erst deine Hose scannen, dann im Bad den Reiniger"
        case .push: return "Die Kamera zählt mit, auch im Dunkeln"
        case .math: return "Falsch heißt neue Aufgabe"
        }
    }

    /// So viele gibt es zur Auswahl. Leer: Da gibt es nichts zu zählen
    var goals: [Int] { self == .push ? [5, 10, 15, 20] : self == .math ? [2, 3, 5] : [] }
}
