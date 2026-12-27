import Foundation

/// Der Weg zum Haarziel: Tage, Zentimeter, Zeitplan und was gerade wichtig ist.
/// Im Code heißt er weiter ModCut, weil die gespeicherten Daten so heißen.
struct ModCut: Equatable {
    /// So heißt der Schnitt überall in der App
    static let name = "Mittellanger Stufenschnitt, wellig"
    /// Derselbe Name in zwei Zeilen, sonst trennt iOS ihn mitten im Wort
    static let lines = "Mittellanger\nStufenschnitt, wellig"
    static let look = "Oben mittellang mit viel Textur, Pony in lockeren Strähnen, Seiten bis oben ans Ohr, Nacken etwas länger, kein Fade."
    /// Der Zeitplan: ab dem 27. Dezember, Ende Januar, Ende Februar, Ende März
    static let plan = (start: Day(2026, 12, 27), flat: Day(2027, 1, 31), ears: Day(2027, 2, 28), goal: Day(2027, 3, 31))
    /// So viele Tage hat er. Weniger werden es auch nach einem neuen kurzen Schnitt nicht.
    static var least: Int { plan.goal - plan.start }

    var last: Day
    var goal: Day
    var today: Day
    /// Konturen zuletzt sauber gemacht, Seiten flach geföhnt, am Ohr nachgesehen, Schnitt fertig
    var tidy: Day?
    var flat: Day?
    var ears: Day?
    var done: Day?
    /// Das eingestellte Ziel lag nicht nach dem letzten Schnitt, deshalb ist dieses hier gerechnet
    var guessed: Bool

    /// Kopfhaar wächst im Mittel etwa 0,37 mm am Tag, je nach Mensch deutlich mehr oder weniger.
    /// Loussouarn 2005, doi 10.1111/j.1365-4632.2005.02800.x, ähnlich 2001, doi 10.1046/j.1365-2133.2001.04350.x, beide an Erwachsenen.
    static let pace = 0.037
    /// So viel wächst auf der Zeichnung höchstens. Was bis zum Ziel noch dazukommt, schneidet der Friseur zu Stufen.
    static let need = 2.3

    init(_ s: Settings, today: Day) {
        last = s.lastCut
        self.today = today
        guessed = s.hairGoal <= s.lastCut
        goal = guessed ? s.lastCut + Self.least : s.hairGoal
        // Was vor dem Zeitplan oder vor dem letzten Schnitt war, zählt nicht mehr
        let from = max(s.lastCut, Self.plan.start)
        func since(_ d: Day?) -> Day? { d.flatMap { $0 >= from ? $0 : nil } }
        tidy = since(s.neckCut)
        flat = since(s.sidesFlat)
        ears = since(s.earsChecked)
        done = since(s.modDone)
    }

    enum Phase { case growing, ready, cut }
    var phase: Phase { done != nil ? .cut : left > 0 ? .growing : .ready }

    /// Ab hier läuft der Zeitplan
    var start: Day { max(last, Self.plan.start) }
    var left: Int { goal - today }
    var span: Int { goal - last }

    /// 0 beim letzten Schnitt, 1 am Ziel
    func share(_ day: Day) -> Double { min(1, max(0, Double(day - last) / Double(span))) }
    func day(_ share: Double) -> Day { last + Int((min(1, max(0, share)) * Double(span)).rounded()) }

    /// Zentimeter seit dem letzten Schnitt
    func grown(_ day: Day) -> Double { Double(max(0, day - last)) * Self.pace }
    /// So viel wächst auf der Zeichnung bis zum Ziel
    var grow: Double { min(Self.need, max(1.2, Double(span) * Self.pace)) }

    // MARK: Zeitplan

    struct Stage: Identifiable, Equatable {
        enum Kind: String { case tidy, flat, ears, cut }
        var kind: Kind
        var day: Day
        /// An dem Tag wirklich gemacht. Sonst gleich dem geplanten Tag.
        var when: Day
        var done: Bool
        /// Das hakst du selbst ab. Ist schon das Nächste dran, hat es sich von allein erledigt.
        var yours: Bool
        var id: String { kind.rawValue }
        var title: String {
            switch kind {
            case .tidy: return "Nur Konturen sauber machen"
            case .flat: return "Seiten flach föhnen"
            case .ears: return "Prüfen, ob die Seiten ans\(Num.gap)Ohr reichen"
            case .cut: return "Friseur"
            }
        }
        /// Kleiner darunter
        var note: String? {
            switch kind {
            case .tidy: return "Seiten und Nacken wachsen lassen"
            case .flat: return "Nichts kürzen"
            case .ears: return nil
            case .cut: return "Stufen und Textur rein, kein\(Num.gap)Fade"
            }
        }
        /// „Ende Januar“ am letzten Tag im Monat, sonst „12. Februar“, und kurz, sobald es erledigt ist
        var label: String { (when + 1).ymd.d == 1 ? "Ende \(Day.months[when.ymd.m - 1])" : done ? when.short : when.dayMonth }
    }

    /// Verschiebst du das Ziel oder fängst du von vorn an, rücken die Tage dazwischen im selben Verhältnis mit
    var stages: [Stage] {
        let p = Self.plan, over = done != nil
        func at(_ d: Day) -> Day { start + Int((Double((goal - start) * (d - p.start)) / Double(Self.least)).rounded()) }
        let way: [(kind: Stage.Kind, day: Day, ticked: Day?)] = [(.tidy, start, tidy), (.flat, at(p.flat), flat), (.ears, at(p.ears), ears)].filter { $0.1 < goal }
        let s = way.enumerated().map { i, e -> Stage in
            let past = over || today >= (i + 1 < way.count ? way[i + 1].day : goal)
            return Stage(kind: e.kind, day: e.day, when: e.ticked ?? e.day, done: e.ticked != nil || past, yours: !past)
        }
        return s + [Stage(kind: .cut, day: goal, when: done ?? goal, done: over, yours: false)]
    }

    /// Die erste, die noch offen ist
    var next: Stage? { stages.first { !$0.done } }

    /// So viele Etappen liegen bis zu diesem Tag hinter dir, für das Ticken beim Wischen
    func passed(_ day: Day) -> Int { stages.filter { $0.day <= day }.count }

    // MARK: Worte

    /// Was heute darunter steht
    var words: String {
        switch phase {
        case .cut:
            guard let done else { return "" }
            return "Geschnitten am \(done.dayMonth). Lass ihn etwa alle sechs bis acht Wochen nachschneiden, dann bleibt er in Form."
        case .ready:
            return "Geh zum Friseur und zeig die Karte, dann ist gleich klar, was du willst."
        case .growing:
            let cm = grown(today)
            if cm < 0.1 { return "Frisch geschnitten. Ab jetzt wächst es, etwa einen Zentimeter im Monat." }
            return "Etwa \(Self.cm(cm)) nachgewachsen. \(advice)"
        }
    }

    private var advice: String {
        guard let n = next else { return "" }
        if left <= 14 { return "Mach jetzt einen Termin für die Tage ab dem \(goal.dayMonth)." }
        let due = n.day <= today
        switch n.kind {
        case .ears where due: return "Kämm die Seiten glatt nach unten und schau, ob sie bis ans Ohr reichen."
        case .flat where due, .ears: return "Stehen die Seiten ab, hilft Föhnen mehr als Schneiden."
        case .tidy, .flat: return "Stehen die Seiten ab, ist das normal und geht vorbei."
        case .cut: return "Bis zum Friseur bleibt jetzt alles dran."
        }
    }

    /// Was dasteht, während du durch die Zeit wischst
    func words(on day: Day) -> String {
        if day == today { return words }
        if day >= goal { return "Am \(goal.dayMonth) reicht die Länge für den mittellangen, welligen Stufenschnitt." }
        if day <= last { return "Am \(last.dayMonth) wurde zuletzt geschnitten." }
        return "Am \(day.dayMonth) \(day < today ? "waren" : "sind") es etwa \(Self.cm(grown(day)))."
    }

    static func cm(_ v: Double) -> String { Num.with(max(0.1, v), "cm", 1) }

    // MARK: Waschtag

    static let often = "2- bis 3-mal pro Woche"
    /// Die Routine an Waschtagen, der Reihe nach
    static let wash: [(what: String, how: String?)] = [
        ("Conditioner", "Nass durchkämmen"),
        ("Mit T-Shirt andrücken", "Nicht kneten"),
        ("Hitzeschutz", "3 bis 5 Sprüher Sea Salt Spray"),
        ("Strähnen beim Föhnen leicht langziehen", nil),
        ("Pony nach vorne, Seiten nach\(Num.gap)unten", "Ganz trocken föhnen"),
        ("Erbsengroß matte Paste", nil),
    ]

    // MARK: Beim Friseur

    /// Was auf der Karte steht
    static let card = [("Oben", "Mittellang mit viel Textur"), ("Pony", "In lockeren Strähnen"), ("Seiten", "Bis oben ans Ohr"), ("Nacken", "Etwas länger")]

    enum Visit { case tidy, shorter, mod }

    /// Der fertige Schnitt steht erst zur Wahl, wenn die Länge fast reicht
    var close: Bool { phase != .cut && left <= 21 }

    /// Was der Besuch beim Friseur ändert
    static func visit(_ v: Visit, _ s: inout Settings, today: Day) {
        switch v {
        case .tidy: s.neckCut = today
        case .mod: s.modDone = today
        case .shorter:
            // Von vorn, mit so viel Zeit wie beim letzten Mal, aber mindestens so viel wie im Zeitplan
            let before = s.hairGoal - s.lastCut
            s.lastCut = today
            s.hairGoal = today + max(least, min(before, 200))
            s.neckCut = nil
            s.sidesFlat = nil
            s.earsChecked = nil
            s.cutBooked = nil
            s.modDone = nil
        }
    }
}

extension Settings {
    /// Wann der Schnitt dran ist
    var hairGoal: Day {
        get { cutGoal ?? ModCut.plan.goal }
        set { cutGoal = newValue }
    }
}
