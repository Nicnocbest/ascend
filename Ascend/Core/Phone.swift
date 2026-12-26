import Foundation

/// Handyzeit. Jeder Tag hat ein Konto, und bevor eine gesperrte App aufgeht, zahlst du Minuten daraus.
/// Aufhalten tut dich ein Kurzbefehl: Er fragt Ascend jedes Mal, wenn so eine App aufgeht. Apples eigene Sperre gibt es nur mit bezahltem Entwicklerkonto.
struct Phone: Codable, Equatable {
    /// Eine App, die erst nach dem Zahlen aufgeht
    struct App: Codable, Hashable, Identifiable {
        var name: String
        /// Damit macht Ascend sie nach dem Zahlen auf. nil heißt: Du gehst selbst wieder rein
        var link: String? = nil
        var id: String { name }
    }

    /// Was du vor dem Zahlen machen musst
    enum Toll: String, Codable, CaseIterable, Hashable {
        case push, math
        var counts: [Int] { self == .push ? [5, 10, 20] : [2, 4, 6] }
        /// So viel Mühe macht es, in Sekunden. Danach richtet sich, was strenger ist.
        func weight(_ n: Int) -> Int { n * (self == .push ? 3 : 10) }
    }

    struct Rules: Codable, Equatable {
        var apps: [App] = []
        /// Minuten am Tag
        var daily = 90
        /// Kommen dazu, sobald du trainiert hast
        var bonus = 60
        /// nil heißt: Face ID reicht
        var toll: Toll? = nil
        var count = 10

        var weight: Int { toll?.weight(count) ?? 0 }
        /// Gleich, auch wenn die Apps anders sortiert sind
        func same(_ o: Rules) -> Bool {
            Set(apps) == Set(o.apps) && daily == o.daily && bonus == o.bonus && toll == o.toll && (toll == nil || count == o.count)
        }
    }

    struct Paid: Codable, Equatable {
        var at: Date
        var minutes: Int
        var app: String? = nil
    }

    /// Etwas wird lockerer. Das gilt erst nach einem Tag, bis dahin hast du es dir vielleicht anders überlegt.
    struct Change: Codable, Equatable {
        /// nil heißt: ganz ausschalten
        var rules: Rules?
        var from: Date
    }

    var rules: Rules
    /// Eingerichtet
    var since: Date
    var paid: [Paid] = []
    var change: Change? = nil
    /// Wann iOS das letzte Mal gefragt hat, ob eine App aufgehen darf. nil heißt: Der Kurzbefehl fehlt noch
    var asked: Date? = nil
    /// Beim letzten Mal ging die App auf, ohne dass iOS gefragt hat
    var broken: Bool? = nil
    /// Kurzbefehle ist in der Bildschirmzeit von iOS zu, mit einem Code, den du nicht kennst
    var bolted: Bool? = nil

    // MARK: Zeiten

    /// Direkt nach dem Einrichten lässt sich noch alles ändern
    static let trial = 30.0 * 60
    /// So lange dauert es, bis etwas Lockeres gilt
    static let wait = 24.0 * 3600
    /// Danach hast du so lange Zeit, es wirklich auszuschalten. Sonst geht es von vorn los.
    static let window = 3.0 * 3600
    /// Und so viele Liegestütze kostet es
    static let exit = 50

    /// Ein Handytag geht bis 4 Uhr. Sonst gäbe es um Mitternacht neue Minuten, genau dann, wenn du schlafen solltest.
    static func day(_ now: Date, _ c: Calendar = .current) -> Day {
        let d = Day(now, calendar: c)
        return c.component(.hour, from: now) < 4 ? d - 1 : d
    }

    /// Wann es wieder ein volles Konto gibt
    static func fresh(_ now: Date, _ c: Calendar = .current) -> Date { Bedtime.date(4, day(now, c) + 1, c) }

    // MARK: Konto

    struct Balance: Equatable {
        var total: Int
        var used: Int
        /// Heute trainiert
        var trained: Bool
        var left: Int { max(0, total - used) }
    }

    /// Nur aufmachen und gleich wieder beenden zählt nicht als Training
    static func trained(_ d: AppData, _ day: Day) -> Bool {
        d.sessions.contains { $0.day == day && $0.logs.reduce(0) { $0 + $1.sets.count } >= 6 }
    }

    func balance(_ d: AppData, on day: Day, _ c: Calendar = .current) -> Balance {
        let t = Self.trained(d, day)
        return Balance(total: rules.daily + (t ? rules.bonus : 0), used: paid.filter { Self.day($0.at, c) == day }.reduce(0) { $0 + $1.minutes }, trained: t)
    }

    /// Bis wann gerade offen ist. Wer nachzahlt, hängt hinten dran.
    func open(_ now: Date) -> Date? {
        var end = Date.distantPast
        for p in paid.sorted(by: { $0.at < $1.at }) where p.at <= now { end = max(end, p.at).addingTimeInterval(Double(p.minutes) * 60) }
        return end > now ? end : nil
    }

    /// true: gezahlt, ab jetzt läuft die Zeit
    @discardableResult
    mutating func pay(_ minutes: Int, _ app: String?, _ d: AppData, now: Date, _ c: Calendar = .current) -> Bool {
        guard minutes > 0, minutes <= balance(d, on: Self.day(now, c), c).left else { return false }
        paid.removeAll { now.timeIntervalSince($0.at) > 21 * 86_400 }
        paid.append(Paid(at: now, minutes: minutes, app: app))
        return true
    }

    /// Die letzten sieben Tage, der älteste zuerst
    func week(_ d: AppData, _ today: Day, _ c: Calendar = .current) -> [(day: Day, balance: Balance)] {
        (0..<7).reversed().map { (today - $0, balance(d, on: today - $0, c)) }
    }

    // MARK: Regeln

    /// Gerade erst eingerichtet, da darf man sich noch vertippen
    func fresh(_ now: Date) -> Bool { (0..<Self.trial).contains(now.timeIntervalSince(since)) }

    /// Was davon sofort gilt, weil es strenger ist, und was erst später, weil es lockert
    static func split(_ old: Rules, _ new: Rules) -> (now: Rules, later: Rules?) {
        var t = new
        t.apps = new.apps + old.apps.filter { o in !new.apps.contains { $0.name == o.name } }
        t.daily = min(old.daily, new.daily)
        t.bonus = min(old.bonus, new.bonus)
        if new.weight < old.weight { (t.toll, t.count) = (old.toll, old.count) }
        return (t, t.same(new) ? nil : new)
    }

    /// Was du eingestellt hast, auch wenn ein Teil davon noch nicht gilt
    var wish: Rules { change?.rules ?? rules }

    mutating func set(_ new: Rules, now: Date) {
        if fresh(now) { (rules, change) = (new, nil); return }
        let s = Self.split(rules, new)
        rules = s.now
        guard let l = s.later else {
            // Wieder wie vorher: Dann gibt es nichts mehr zu warten. Ein angemeldetes Ausschalten bleibt.
            if change?.rules != nil { change = nil }
            return
        }
        // Jede neue Lockerung fängt von vorn an zu warten
        if change?.rules?.same(l) != true { change = Change(rules: l, from: now.addingTimeInterval(Self.wait)) }
    }

    /// Ausschalten anmelden. Im ersten Moment geht es sofort.
    mutating func leave(now: Date) { change = Change(rules: nil, from: now.addingTimeInterval(fresh(now) ? 0 : Self.wait)) }

    /// Jetzt kannst du es ausschalten, wenn du die Liegestütze schaffst
    func ready(_ now: Date) -> Bool {
        guard let c = change, c.rules == nil else { return false }
        return (0..<Self.window).contains(now.timeIntervalSince(c.from))
    }

    /// Was fällig ist, gilt. Ein verpasstes Ausschalten verfällt.
    mutating func settle(_ now: Date) {
        guard let c = change, now >= c.from else { return }
        if let r = c.rules { (rules, change) = (r, nil) } else if now.timeIntervalSince(c.from) >= Self.window { change = nil }
    }
}

// MARK: Eingabe

/// Der Betrag auf dem Ziffernfeld, wie an einer Kasse
struct PhoneAmount: Equatable {
    private(set) var typed = ""
    var minutes: Int { Int(typed) ?? 0 }

    init(_ n: Int = 0) { typed = n > 0 ? "\(n)" : "" }

    /// Höchstens drei Ziffern, vorne keine Null
    mutating func press(_ n: Int) {
        guard (0...9).contains(n), typed.count < 3, !(typed.isEmpty && n == 0) else { return }
        typed += "\(n)"
    }

    mutating func back() { _ = typed.popLast() }
}

// MARK: Worte

extension Phone {
    /// Zur Auswahl. Die Adressen sind die, mit denen sich diese Apps selbst öffnen lassen.
    static let known = [
        App(name: "TikTok", link: "tiktok://"), App(name: "Instagram", link: "instagram://"), App(name: "YouTube", link: "youtube://"), App(name: "Snapchat", link: "snapchat://"),
        App(name: "Reddit", link: "reddit://"), App(name: "X", link: "twitter://"), App(name: "Twitch", link: "twitch://"), App(name: "Discord", link: "discord://"),
        App(name: "Netflix", link: "nflx://"), App(name: "Pinterest", link: "pinterest://"), App(name: "Facebook", link: "fb://"),
    ]

    /// „TikTok“, „TikTok und YouTube“, „TikTok, YouTube und 2 weitere“
    static func names(_ a: [App]) -> String {
        switch a.count {
        case 0: return "Keine App"
        case 1: return a[0].name
        case 2: return "\(a[0].name) und \(a[1].name)"
        case 3: return "\(a[0].name), \(a[1].name) und \(a[2].name)"
        default: return "\(a[0].name), \(a[1].name) und \(a.count - 2) weitere"
        }
    }

    /// Minuten zum Lesen: 45 Min., 1 Std., 1 Std. 30 Min.
    static func text(_ m: Int) -> String {
        let h = m / 60, r = m % 60
        return h == 0 ? "\(m) Min." : r == 0 ? "\(h) Std." : "\(h) Std. \(r) Min."
    }

    /// Ausgeschrieben, für ganze Sätze: 45 Minuten, 1 Stunde, 1 Stunde und 30 Minuten
    static func words(_ m: Int) -> String {
        let h = m / 60, r = m % 60, a = h == 1 ? "1 Stunde" : "\(h) Stunden", b = r == 1 ? "1 Minute" : "\(r) Minuten"
        return h == 0 ? b : r == 0 ? a : "\(a) und \(b)"
    }

    /// Restzeit, die herunterzählt: 12:31 oder 1:05:00
    static func left(_ s: TimeInterval) -> String {
        let t = max(0, Int(s.rounded(.up))), h = t / 3600, m = t / 60 % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, t % 60) : String(format: "%d:%02d", m, t % 60)
    }

    static func toll(_ t: Toll?, _ n: Int) -> String {
        switch t {
        case nil: return "Face ID"
        case .push: return "\(n) Liegestütze"
        case .math: return "\(n) Aufgaben"
        }
    }

    /// „heute, 17:05 Uhr“ oder „morgen, 17:05 Uhr“
    static func when(_ at: Date, now: Date, _ c: Calendar = .current) -> String {
        let d = Day(at, calendar: c) - Day(now, calendar: c), t = Bedtime.text(Double(c.component(.hour, from: at)) + Double(c.component(.minute, from: at)) / 60)
        return (d == 0 ? "heute" : d == 1 ? "morgen" : Day(at, calendar: c).longName) + ", \(t) Uhr"
    }
}
