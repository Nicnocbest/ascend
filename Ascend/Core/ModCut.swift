import Foundation

/// Der Weg zum Mod Cut: Tage, Zentimeter, Etappen und was gerade wichtig ist
struct ModCut: Equatable {
    var last: Day
    var goal: Day
    var today: Day
    /// Nacken zuletzt sauber gemacht, Termin gemacht, Mod Cut geschnitten
    var neck: Day?
    var booked: Day?
    var done: Day?
    /// Das eingestellte Ziel lag nicht nach dem letzten Schnitt, deshalb ist dieses hier gerechnet
    var guessed: Bool

    /// Kopfhaar wächst im Mittel etwa 0,37 mm am Tag, je nach Mensch deutlich mehr oder weniger.
    /// Loussouarn 2005, doi 10.1111/j.1365-4632.2005.02800.x, ähnlich 2001, doi 10.1046/j.1365-2133.2001.04350.x, beide an Erwachsenen.
    static let pace = 0.037
    /// So viel muss nach einem kurzen Schnitt nachwachsen, damit die Seiten über das Ohr reichen
    static let need = 2.3

    static func days(_ cm: Double) -> Int { Int((cm / pace).rounded(.up)) }

    init(_ s: Settings, today: Day) {
        last = s.lastCut
        self.today = today
        guessed = s.modCut <= s.lastCut
        goal = guessed ? s.lastCut + Self.days(Self.need) : s.modCut
        // Was vor dem letzten Schnitt war, zählt nicht mehr
        func since(_ d: Day?) -> Day? { d.flatMap { $0 >= s.lastCut ? $0 : nil } }
        neck = since(s.neckCut)
        booked = since(s.cutBooked)
        done = since(s.modDone)
    }

    enum Phase { case growing, ready, cut }
    var phase: Phase { done != nil ? .cut : left > 0 ? .growing : .ready }

    var left: Int { goal - today }
    var span: Int { goal - last }

    /// 0 beim letzten Schnitt, 1 am Ziel
    func share(_ day: Day) -> Double { min(1, max(0, Double(day - last) / Double(span))) }
    func day(_ share: Double) -> Day { last + Int((min(1, max(0, share)) * Double(span)).rounded()) }

    /// Zentimeter seit dem letzten Schnitt
    func grown(_ day: Day) -> Double { Double(max(0, day - last)) * Self.pace }
    /// So viel wächst auf der Zeichnung bis zum Ziel. Bei sehr langen Wegen wäre der Kopf sonst am Anfang kahl.
    var grow: Double { min(3.6, max(1.2, Double(span) * Self.pace)) }

    // MARK: Etappen

    struct Stage: Identifiable, Equatable {
        enum Kind: String { case neck, ear, book, cut }
        var kind: Kind
        var day: Day
        /// An dem Tag wirklich gemacht. Sonst gleich dem geplanten Tag.
        var when: Day
        var done: Bool
        var id: String { kind.rawValue }
        /// Das hakst du selbst ab. Der Rest passiert von allein oder über „Ich war beim Friseur“.
        var yours: Bool { kind == .neck || kind == .book }
        var title: String {
            switch kind {
            case .neck: return "Nacken säubern lassen"
            case .ear: return "Haare reichen übers Ohr"
            case .book: return "Friseurtermin machen"
            case .cut: return "Mod Cut schneiden lassen"
            }
        }
    }

    /// Nach einem Zentimeter wird der Nacken unordentlich, nach 1,6 liegen die Seiten auf dem Ohr.
    /// Was du nicht gemacht hast, fällt weg, sobald das Nächste dran ist. So bleibt nichts liegen, was sich erledigt hat.
    var stages: [Stage] {
        let tidy = last + Self.days(1), ear = last + Self.days(1.6), book = max(last + 1, goal - 14), over = done != nil
        var s: [Stage] = []
        if tidy < goal, neck != nil || today < max(book, tidy) { s.append(Stage(kind: .neck, day: tidy, when: neck ?? tidy, done: neck != nil)) }
        if ear < goal { s.append(Stage(kind: .ear, day: ear, when: ear, done: today >= ear || over)) }
        if booked != nil || today < goal { s.append(Stage(kind: .book, day: book, when: booked ?? book, done: booked != nil)) }
        s = s.enumerated().sorted { ($0.element.day, $0.offset) < ($1.element.day, $1.offset) }.map(\.element)
        return s + [Stage(kind: .cut, day: goal, when: done ?? goal, done: over)]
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
        let due = n.day - today
        switch n.kind {
        case .neck where due <= 7: return "Lass jetzt nur Nacken und Konturen machen, die Seiten bleiben dran."
        case .neck: return "Lass gerade nichts schneiden, auch nicht an den Seiten."
        case .ear: return "Stehen die Seiten ab, ist das normal und geht vorbei."
        case .book where due <= 3: return "Mach jetzt einen Termin für die Tage ab dem \(goal.dayMonth)."
        case .book: return "Die Seiten bleiben dran, bald ist es so weit."
        case .cut: return "Jetzt nichts mehr schneiden lassen."
        }
    }

    /// Was dasteht, während du durch die Zeit wischst
    func words(on day: Day) -> String {
        if day == today { return words }
        if day >= goal { return "Am \(goal.dayMonth) reicht die Länge für den Mod Cut." }
        if day <= last { return "Am \(last.dayMonth) wurde zuletzt geschnitten." }
        return "Am \(day.dayMonth) \(day < today ? "waren" : "sind") es etwa \(Self.cm(grown(day)))."
    }

    static func cm(_ v: Double) -> String { Num.with(max(0.1, v), "cm", 1) }

    // MARK: Beim Friseur

    enum Visit { case tidy, shorter, mod }

    /// Der Mod Cut steht erst zur Wahl, wenn die Länge fast reicht
    var close: Bool { phase != .cut && left <= 21 }

    /// Was der Besuch beim Friseur ändert
    static func visit(_ v: Visit, _ s: inout Settings, today: Day) {
        switch v {
        case .tidy: s.neckCut = today
        case .mod: s.modDone = today
        case .shorter:
            // Von vorn, mit so viel Zeit wie beim letzten Mal, aber mindestens so viel, wie das Haar braucht
            let before = s.modCut - s.lastCut
            s.lastCut = today
            s.modCut = today + max(days(need), min(before, 200))
            s.neckCut = nil
            s.cutBooked = nil
            s.modDone = nil
        }
    }
}
