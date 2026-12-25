import Foundation

/// Wann du heute ins Bett solltest. Rechnet nur mit deinen eigenen Nächten und damit, wann du aufstehst.
/// Uhrzeiten sind Stunden ab der Mitternacht vor dem Aufwachen, wie in HealthDay: 22:30 am Abend davor ist −1,5.
enum Bedtime {
    /// So lange sollst du wirklich schlafen. Empfohlen sind in deinem Alter 8 bis 10 Stunden (Paruthi 2016, 10.5664/jcsm.5866).
    static let goal = 9.0
    /// So lange dauert das Einschlafen etwa. Das Band merkt nur, wann du schläfst, nicht, wann du dich hinlegst.
    static let drift = 0.25
    /// So lange ist man nachts etwa wach, bis das Band dich kennt
    static let lie = 0.4
    /// Vorher zählt es noch zur Nacht davor
    static let dawn = 4.0
    /// Ab hier steht auf Home die Schlafenszeit
    static let dusk = 18.0
    /// So viel früher pro Abend, wenn es bis zum Ziel noch weit ist
    static let step = 1.0 / 3
    /// Weniger soll es auch auf dem Weg dahin nicht sein
    static let least = 6.0
    /// So viel früher nach harten Tagen oder kurzen Nächten
    static let bonus = 0.5
    /// Vor 20 Uhr schickt dich hier niemand ins Bett
    private static let earliest = -4.0

    /// Warum es heute eine halbe Stunde früher ist
    enum Early: Equatable {
        case tired
        /// So viele harte Tage am Stück, heute zählt mit
        case hard(days: Int)
    }

    /// Eine Nacht, die noch kommt
    struct Plan: Equatable {
        /// An diesem Tag wachst du auf
        var day: Day
        var bed: Double
        var wake: Double
        /// Da soll es hingehen. Früher als bed, wenn es heute noch zu weit weg ist.
        var aim: Double
        /// So viel schläfst du dann etwa
        var sleep: Double
        /// So lange bist du nachts meist wach. nil heißt: noch nicht gemessen
        var awake: Double?
        var early: Early? = nil
        /// Die Aufstehzeit hast du selbst gewählt
        var chosen = false
        /// Die Ferien sind fast vorbei: An diesem Tag ist wieder Schule, bis dahin geht es jeden Morgen etwas früher raus
        var school: Day? = nil

        /// Es geht jeden Abend ein Stück früher
        var ramp: Bool { early == nil && bed - aim > 0.09 }

        /// "Dann sind es 9 Stunden bis 7:30"
        var then: String { "Dann sind es \(Bedtime.about(sleep)) bis \(Bedtime.text(wake))" }

        /// Die Rechnung dahinter
        var why: String {
            switch early {
            case .tired: return "\(then). Eine halbe Stunde früher, weil die letzten zwei Nächte kurz waren."
            case .hard(days: 1): return "\(then). Eine halbe Stunde früher, weil heute Fußball und Training war."
            case let .hard(days): return "\(then). Eine halbe Stunde früher, weil du \(days == 2 ? "zwei" : "drei") Tage am Stück hart trainiert hast."
            case nil: break
            }
            if let school { return "\(then). \(school.longName) ist wieder Schule, deshalb jeden Tag etwas früher raus." }
            if ramp { return "\(then). Jeden Abend etwas früher, bis \(Bedtime.text(aim))." }
            let lie = Int(((awake ?? Bedtime.lie) * 12).rounded()) * 5
            let rest = lie < 5 ? "" : awake == nil ? " und etwa \(lie) Minuten, die man nachts wach ist" : " und \(lie) Minuten, die du nachts wach bist"
            return "Für \(Bedtime.about(Bedtime.goal)) Schlaf bis \(Bedtime.text(wake)), dazu 15 Minuten zum Einschlafen\(rest)."
        }
    }

    // MARK: Uhrzeiten

    /// −1.5 → "22:30"
    static func text(_ h: Double) -> String {
        let m = ((Int((h * 60).rounded()) % 1440) + 1440) % 1440
        return "\(m / 60):" + String(format: "%02d", m % 60)
    }

    /// Auf fünf Minuten genau
    static func five(_ h: Double) -> Double { (h * 12).rounded() / 12 }

    /// Eine Viertelstunde weiter oder zurück, immer auf volle Viertel und zwischen 4 und 12 Uhr
    static func quarter(_ h: Double, up: Bool) -> Double {
        let q = h * 4, next = up ? (q + 0.01).rounded(.down) + 1 : (q - 0.01).rounded(.up) - 1
        return min(12, max(4, next / 4))
    }

    /// "9 Stunden", "etwa 8½ Stunden"
    static func about(_ h: Double) -> String {
        let half = max(0.5, (h * 2).rounded() / 2), n = Int(half)
        let digits = half == Double(n) ? "\(n)" : n == 0 ? "½" : "\(n)½"
        return (abs(h - half) < 0.09 ? "" : "etwa ") + digits + Num.gap + (half <= 1 ? "Stunde" : "Stunden")
    }

    /// Zeitpunkt zu einer Uhrzeit. Es zählt, was auf der Uhr steht, auch in der Nacht der Zeitumstellung.
    static func date(_ h: Double, _ day: Day, _ cal: Calendar = .current) -> Date {
        let m = Int((h * 60).rounded()), d = m < 0 ? day - 1 : day, n = ((m % 1440) + 1440) % 1440, c = d.ymd
        return cal.date(from: DateComponents(year: c.y, month: c.m, day: c.d, hour: n / 60, minute: n % 60)) ?? d.date
    }

    /// Umgekehrt: Uhrzeit zu einem Zeitpunkt
    static func hour(_ date: Date, _ day: Day, _ cal: Calendar = .current) -> Double {
        let c = cal.dateComponents([.hour, .minute], from: date)
        let h = Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60
        return Day(date, calendar: cal) < day ? h - 24 : h
    }

    // MARK: Deine Gewohnheit

    /// Am Wochenende, in den Ferien und an Feiertagen schläfst du anders als vor der Schule
    static func free(_ day: Day) -> Bool { News.free(day) }

    /// Median, bei dem die neuesten Nächte am meisten zählen, die neueste steht vorn.
    /// Nach zwei Nächten gilt ein neuer Takt. Eine einzelne Ausnahme ändert nichts.
    static func usual(_ v: [Double]) -> Double? {
        let w = v.indices.map { pow(0.7, Double($0)) }, half = w.reduce(0, +) / 2
        var sum = 0.0
        for i in v.indices.sorted(by: { v[$0] < v[$1] }) {
            sum += w[i]
            if sum >= half { return v[i] }
        }
        return nil
    }

    /// Werte der letzten sechs Wochen vor diesem Tag, die neuesten zuerst, nur Schultage oder nur freie Tage
    private static func past(_ data: AppData, before day: Day, _ key: KeyPath<HealthDay, Double?>, _ likely: ClosedRange<Double>) -> [Double] {
        (1...42).map { day - $0 }.filter { free($0) == free(day) }.compactMap { data.health[$0.iso]?[keyPath: key] }.filter(likely.contains)
    }

    /// Wann du an solchen Tagen zuletzt aufgewacht bist
    static func habit(_ data: AppData, on day: Day) -> Double? { usual(past(data, before: day, \.wake, 4...13)).map(five) }

    /// Wann du aufstehst: selbst gewählt, sonst so wie zuletzt an solchen Tagen. Klingelt der Wecker an diesem Tag anders, zählt das.
    static func wake(_ data: AppData, on day: Day) -> (hour: Double, chosen: Bool) {
        if let o = data.settings.wake?.once, o.day == day, let h = o.hour { return (h, true) }
        if let own = free(day) ? data.settings.wakeFree : data.settings.wakeWork { return (own, true) }
        return (habit(data, on: day) ?? (free(day) ? 9 : 6.5), false)
    }

    /// Die letzten vier Tage der Ferien: jeden Morgen eine Dreiviertelstunde näher an den Schulwecker. Mit einem Schlag drei Stunden früher aufstehen klappt nicht.
    private static func back(_ data: AppData, _ day: Day, _ usual: Double) -> (hour: Double, school: Day)? {
        guard let days = (1...4).first(where: { !free(day + $0) }) else { return nil }
        let school = day + days, up = wake(data, on: school).hour, hour = up + 0.75 * Double(days)
        // Ein langes Wochenende ist noch keine Umstellung
        guard (1...6).allSatisfy({ free(school - $0) }), hour < usual else { return nil }
        return (hour, school)
    }

    /// Für welche Tage deine eigene Zeit gilt. Passt sie nicht mehr zu deinen Nächten, steht das dabei.
    static func scope(_ data: AppData, _ p: Plan) -> String {
        let days = free(p.day) ? "Gilt für Wochenende und Ferien." : "Gilt für alle Schultage."
        guard let h = habit(data, on: p.day), abs(h - p.wake) >= 1 else { return days }
        return "\(days) Zuletzt bist du gegen \(text(h)) aufgewacht."
    }

    /// Wann du gerade einschläfst. War es letzte Nacht schon früher als sonst, gilt das, so geht es jeden Abend ein Stück weiter.
    private static func asleep(_ data: AppData, before day: Day) -> Double? {
        let last = [1, 2].compactMap { data.health[(day - $0).iso]?.bed }.first
        return [usual(past(data, before: day, \.bed, -6...6)), last].compactMap { $0 }.min()
    }

    /// Wie lange du nachts meist wach bist. Das Band zählt jedes Umdrehen mit, deshalb höchstens eine Dreiviertelstunde.
    private static func awake(_ data: AppData, before day: Day) -> Double? {
        HealthBaseline.median((1...28).compactMap { data.health[(day - $0).iso]?.awake }).map { min(0.75, $0) }
    }

    // MARK: Etwas früher

    /// Kurz für dich, nicht für andere. Unter sechs Stunden ist es immer zu wenig.
    private static func short(_ data: AppData, _ day: Day) -> Bool {
        guard let h = data.health[day.iso]?.sleep else { return false }
        return h < 6 || h < 7 && h < (Readiness.usual(data, before: day) ?? 8) - 0.75
    }

    /// Fußball und Training zählen je eins, lockeres Training nicht
    private static func strain(_ data: AppData, _ day: Day) -> Int {
        (data.week[day.weekday].plays ? 1 : 0) + (data.session(on: day).map { $0.light != true } == true ? 1 : 0)
    }

    private static func early(_ data: AppData, before day: Day) -> Early? {
        if short(data, day - 1), short(data, day - 2) { return .tired }
        let load = (1...3).map { strain(data, day - $0) }
        if load[0] >= 2 { return .hard(days: 1) }
        guard load[0] > 0, load.reduce(0, +) >= 3, load[1] > 0 else { return nil }
        return .hard(days: load[1] >= 2 ? 2 : 3)
    }

    // MARK: Heute und die nächsten Tage

    /// An welchem Tag du nach der nächsten Nacht aufwachst. Um eins in der Nacht ist das schon heute.
    static func morning(after now: Date, _ cal: Calendar = .current) -> Day {
        let d = Day(now, calendar: cal)
        return hour(now, d, cal) < dawn ? d : d + 1
    }

    static func plan(_ data: AppData, for day: Day, _ cal: Calendar = .current) -> Plan {
        var up = wake(data, on: day), school: Day?
        if !up.chosen, free(day), let b = back(data, day, up.hour) { (up.hour, school) = (b.hour, b.school) }
        let measured = awake(data, before: day), lie = measured ?? Self.lie, rise = date(up.hour, day, cal)
        /// Zurückgerechnet mit echten Stunden, damit auch die Nacht der Zeitumstellung stimmt
        func before(_ hours: Double) -> Double { max(earliest, five(hour(rise.addingTimeInterval(-(hours + drift + lie) * 3600), day, cal))) }
        let aim = before(goal)
        var bed = aim
        // Gut eine halbe Stunde früher als sonst geht einfach so, mehr nur in kleinen Schritten. Zu wenig Schlaf schlägt die App trotzdem nie vor.
        if let now = asleep(data, before: day).map({ $0 - drift }), now - aim > 0.6 { bed = min(five(now - step), before(least)) }
        let why = early(data, before: day)
        if why != nil { bed = max(earliest, bed - bonus) }
        let sleep = rise.timeIntervalSince(date(bed, day, cal)) / 3600 - drift - lie
        return Plan(day: day, bed: bed, wake: up.hour, aim: aim, sleep: sleep, awake: measured, early: why, chosen: up.chosen, school: school)
    }

    /// Heute und die Tage danach, so als hieltest du dich daran
    static func next(_ data: AppData, now: Date, count: Int = 7, _ cal: Calendar = .current) -> [Plan] {
        var d = data
        let first = morning(after: now, cal)
        return (0..<count).map { i in
            let p = plan(d, for: first + i, cal)
            var h = d.health[p.day.iso] ?? HealthDay()
            h.merge(HealthDay(sleep: p.sleep, bed: p.bed + drift, wake: p.wake, awake: p.awake))
            d.health[p.day.iso] = h
            return p
        }
    }

    // MARK: Zeile auf Home

    struct Card: Equatable {
        var title: String
        var text: String
    }

    /// Tagsüber die letzte Nacht, abends die Schlafenszeit
    static func card(_ data: AppData, now: Date, _ cal: Calendar = .current) -> Card {
        let today = Day(now, calendar: cal), h = hour(now, today, cal)
        guard h >= dusk || h < dawn else {
            if let s = data.health[today.iso]?.sleep { return Card(title: "Schlaf", text: "\(Num.hours(s))\(Num.gap)h letzte Nacht") }
            let any = data.health.values.contains { $0.sleep != nil }
            return Card(title: "Schlaf", text: any ? "Letzte Nacht ist noch nicht da" : "Wann du heute ins Bett solltest")
        }
        let p = plan(data, for: morning(after: now, cal), cal)
        if now < date(p.bed, p.day, cal) { return Card(title: "Heute um \(text(p.bed)) ins Bett", text: p.then) }
        let left = date(p.wake, p.day, cal).timeIntervalSince(now) / 3600
        return Card(title: "Jetzt ins Bett", text: left > 0.5 ? "Bis \(text(p.wake)) sind es noch \(about(left))" : "Bald klingelt der Wecker")
    }

    // MARK: Erinnerung

    /// Eine Mitteilung am Abend
    struct Call: Equatable {
        var at: Date
        var title: String
        var text: String
    }

    /// 45 Minuten vorher, aber nie vor 19 Uhr und nie nach Mitternacht. wash: Das Gesicht ist noch dran, dann gibt es dafür keine zweite Mitteilung.
    static func call(_ p: Plan, wash: Bool = false, _ cal: Calendar = .current) -> Call? {
        let at = date(p.bed - 0.75, p.day, cal)
        guard cal.component(.hour, from: at) >= 19 else { return nil }
        return Call(at: at, title: "Langsam runterfahren", text: "\(wash ? "Gesicht waschen und eincremen, um \(text(p.bed))" : "Um \(text(p.bed))") ins Bett. \(p.then).")
    }

    /// Steht an diesem Abend noch die Pflege an?
    static func washes(_ data: AppData, _ evening: Day) -> Bool {
        data.care?.evening == true && data.checks[evening.iso]?.care?.contains(.evening) != true
    }

    /// Die nächsten sieben Abende, jeder mit seiner eigenen Zeit. Der von heute ist auch dabei, wenn er schon vorbei ist.
    static func calls(_ data: AppData, now: Date, _ cal: Calendar = .current) -> [Call] {
        next(data, now: now, cal).compactMap { call($0, wash: washes(data, $0.day - 1), cal) }
    }
}
