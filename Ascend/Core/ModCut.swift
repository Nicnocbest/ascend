import Foundation

/// Der Weg zum Haarziel: Tage, Zentimeter, Zeitleiste, Waschtag und was gerade wichtig ist.
/// Im Code heißt er weiter ModCut, weil die gespeicherten Daten so heißen.
struct ModCut: Equatable {
    /// So heißt der Schnitt überall in der App
    static let name = "Mittellanger Stufenschnitt mit Locken, kurzer Nacken"
    /// Derselbe Name in zwei Zeilen, sonst trennt iOS ihn mitten im Wort
    static let lines = "Mittellanger Stufenschnitt\nmit Locken, kurzer Nacken"
    /// So soll er aussehen. Neben der Vorlage steht es schmal, deshalb die Umbrüche, auf der Karte für den Friseur ohne, siehe `plain`.
    static let look = [
        ("Oben", "Jetzige Länge behalten,\nstufig, viel Textur,\nlockere Locken"),
        ("Pony", "Einzelne Strähnen locker\nin die Stirn, enden über\nden Augenbrauen"),
        ("Seiten", "Gleichmäßig bis oben\nans Ohr, auch die\nuntere Schicht"),
        ("Nacken", "Kurz und anliegend,\nsauberer Haaransatz"),
    ]
    static func plain(_ s: String) -> String { s.replacingOccurrences(of: "\n", with: " ") }
    static let never = "Kein Fade, kein Undercut"

    /// Was heute beim Friseur dran ist, solange die Seiten noch wachsen. Stufen kommen nur beim ersten Mal rein.
    var job: [(String, String)] {
        let layers = [("Oben", "Stufen und Textur, Länge bleibt")]
        return [("Pony", "Bis über die Augenbrauen kürzen")] + (necks.isEmpty ? layers : []) + [("Nacken", "Kurz, mit sauberem Haaransatz")]
    }
    /// Und was nicht
    static let hands = (what: "Seiten heute nicht schneiden", why: "Sie wachsen noch bis ans Ohr.\n\(never).")

    /// Der Zeitplan: ab dem 27. Dezember, Ende Februar der Blick auf die Seiten, spätestens Ende März zum Friseur
    static let plan = (start: Day(2026, 12, 27), ears: Day(2027, 2, 28), goal: Day(2027, 3, 31))
    /// So viele Tage hat er. Weniger werden es auch nach einem neuen kurzen Schnitt nicht.
    static var least: Int { plan.goal - plan.start }
    /// Alle vier Wochen ist der Nacken dran, zum ersten Mal also am 24. Januar
    static let trim = 28

    var last: Day
    var goal: Day
    var today: Day
    /// Wann der Nacken gekürzt wurde, der Reihe nach
    var necks: [Day]
    /// Der erste Besuch beim Friseur: Pony, Stufen, Nacken. Der Tag steht auch in `necks`.
    var front: Day?
    /// Nachgesehen, ob die Seiten bis ans Ohr reichen, und Schnitt fertig
    var ears: Day?
    var done: Day?
    /// Das eingestellte Ziel lag nicht nach dem letzten Schnitt, deshalb ist dieses hier gerechnet
    var guessed: Bool

    /// Kopfhaar wächst im Mittel etwa 0,37 mm am Tag, je nach Mensch deutlich mehr oder weniger.
    /// Loussouarn 2005, doi 10.1111/j.1365-4632.2005.02800.x, ähnlich 2001, doi 10.1046/j.1365-2133.2001.04350.x, beide an Erwachsenen.
    static let pace = 0.037
    /// So viel wachsen die Seiten auf der Zeichnung höchstens. Was bis zum Ziel noch dazukommt, schneidet der Friseur zu Stufen.
    static let need = 2.3

    init(_ s: Settings, today: Day) {
        last = s.lastCut
        self.today = today
        guessed = s.hairGoal <= s.lastCut
        goal = guessed ? s.lastCut + Self.least : s.hairGoal
        // Was vor dem Zeitplan oder vor dem letzten Schnitt war, zählt nicht mehr
        func counts(_ d: Day) -> Bool { d >= Self.plan.start && d > s.lastCut }
        necks = Set((s.neckCuts ?? []) + [s.neckCut].compactMap { $0 }).filter(counts).sorted()
        front = s.frontCut.flatMap { counts($0) ? $0 : nil }
        ears = s.earsChecked.flatMap { counts($0) ? $0 : nil }
        done = s.modDone.flatMap { counts($0) ? $0 : nil }
    }

    enum Phase { case growing, ready, cut }
    var phase: Phase { done != nil ? .cut : left > 0 ? .growing : .ready }

    /// Ab hier läuft der Zeitplan
    var start: Day { max(last, Self.plan.start) }
    var left: Int { goal - today }
    var span: Int { goal - last }
    /// Wann Nacken und Pony als Nächstes dran sind. Beim fertigen Schnitt werden sie mitgemacht.
    var neckDue: Day { max(necks.last ?? start, done ?? start) + Self.trim }
    /// Der erste Besuch steht noch an. Ist bis zum nächsten Nackenschnitt nichts passiert, geht er darin auf.
    var opens: Bool { front == nil && necks.isEmpty && done == nil && start == Self.plan.start && start < goal && today < min(neckDue, goal) }
    /// Wann du nachsiehst, ob die Seiten reichen. Verschiebst du das Ziel, rückt der Tag im selben Verhältnis mit.
    var look: Day { start + Int((Double((goal - start) * (Self.plan.ears - Self.plan.start)) / Double(Self.least)).rounded()) }

    /// 0 beim letzten Schnitt, 1 am Ziel
    func share(_ day: Day) -> Double { min(1, max(0, Double(day - last) / Double(span))) }
    func day(_ share: Double) -> Day { last + Int((min(1, max(0, share)) * Double(span)).rounded()) }

    /// So viele Zentimeter sind die Seiten seit dem letzten Schnitt gewachsen
    func grown(_ day: Day) -> Double { Double(max(0, day - last)) * Self.pace }
    /// So viel wächst auf der Zeichnung bis zum Ziel
    var grow: Double { min(Self.need, max(1.2, Double(span) * Self.pace)) }

    // MARK: Zeitleiste

    struct Stage: Identifiable, Equatable {
        enum Kind: Int { case sides, front, neck, ears, cut }
        var kind: Kind
        /// Das wievielte Mal, nur beim Nacken
        var nr = 0
        /// Geplant oder, wenn du es abgehakt hast, wirklich gemacht
        var day: Day
        var done = false
        /// Lässt sich antippen: abhaken oder den letzten Haken zurücknehmen
        var yours = false
        var id: Int { kind.rawValue * 100 + nr }

        var title: String {
            switch kind {
            case .sides: return "Untere Seiten wachsen lassen"
            case .front: return "Pony, Stufen und Nacken"
            case .neck: return "Nacken und Pony kürzen"
            case .ears: return "Prüfen, ob die Seiten bis\(Num.gap)ans\(Num.gap)Ohr\(Num.gap)reichen"
            case .cut: return "Friseur mit Vorlage"
            }
        }
        /// Kleiner darunter
        var note: String? {
            switch kind {
            case .sides: return "Nicht nachrasieren"
            case .front: return "Friseur, Seiten nicht anfassen"
            case .cut: return "Stufen und Textur, kein\(Num.gap)Fade"
            case .neck, .ears: return nil
            }
        }
        /// „Ende Februar“ am letzten Tag im Monat, sonst „24. Januar“, und kurz, sobald es erledigt ist. Ausgeschrieben bricht „27. Dezember“ die Zeile um.
        var label: String {
            if done { return day.short }
            let when = ModCut.when(day)
            return kind == .cut ? "bis \(when)" : when
        }
    }

    static func when(_ d: Day) -> String { (d + 1).ymd.d == 1 ? "Ende \(Day.months[d.ymd.m - 1])" : d.dayMonth }

    /// Alles bis zum Ziel, der Reihe nach. Hast du beim Nacken nichts abgehakt, erledigt er sich, sobald das nächste Mal dran ist.
    var stages: [Stage] {
        let over = done != nil
        var s: [Stage] = []
        if start < goal { s.append(Stage(kind: .sides, day: start, done: ears != nil || over)) }
        if let front {
            if front <= goal { s.append(Stage(kind: .front, day: front, done: true, yours: necks.last == front && !over)) }
        } else if opens { s.append(Stage(kind: .front, day: start, yours: true)) }
        for (i, d) in necks.enumerated() where d <= goal && d != front { s.append(Stage(kind: .neck, nr: i, day: d, done: true, yours: i == necks.count - 1 && !over)) }
        let next = Array(stride(from: neckDue.index, to: goal.index, by: Self.trim)).map(Day.init(index:))
        for (i, d) in next.enumerated() {
            let past = over || today >= (i + 1 < next.count ? next[i + 1] : goal)
            s.append(Stage(kind: .neck, nr: necks.count + i, day: d, done: past, yours: !past && !s.contains { $0.kind == .neck && !$0.done }))
        }
        if let ears { s.append(Stage(kind: .ears, day: min(ears, goal), done: true, yours: !over)) } else if look > start, look < goal {
            s.append(Stage(kind: .ears, day: look, done: over || today >= goal, yours: !over && today < goal))
        }
        s.append(Stage(kind: .cut, day: done ?? goal, done: over))
        return s.sorted { ($0.day, $0.id) < ($1.day, $1.id) }
    }

    /// So viele Etappen liegen bis zu diesem Tag hinter dir, für das Ticken beim Wischen
    func passed(_ day: Day) -> Int { stages.filter { $0.day <= day }.count }

    // MARK: Worte

    /// Was heute darunter steht
    var words: String {
        switch phase {
        case .cut:
            guard let done else { return "" }
            return "Geschnitten am \(done.dayMonth). Der Nacken ist um den \(neckDue.dayMonth) wieder dran."
        case .ready:
            return "Geh zum Friseur und zeig die Karte, dann ist gleich klar, was du willst."
        case .growing:
            let cm = grown(today)
            if cm < 0.1 { return "Frisch geschnitten. Ab jetzt wachsen die Seiten, etwa einen Zentimeter im Monat." }
            return "Die Seiten sind etwa \(Self.cm(cm)) gewachsen. \(advice)"
        }
    }

    private var advice: String {
        if left <= 14 { return "Mach jetzt einen Termin, spätestens für den \(goal.dayMonth)." }
        if opens { return "Geh jetzt schon zum Friseur und zeig die Karte." }
        if neckDue <= today { return "Lass jetzt Nacken und Pony kürzen, die Seiten bleiben dran." }
        if ears == nil, look <= today { return "Kämm sie glatt nach unten und schau auch auf die untere Schicht." }
        return "Stehen sie ab, ist das normal und geht vorbei."
    }

    /// Was dasteht, während du durch die Zeit wischst
    func words(on day: Day) -> String {
        if day == today { return words }
        if day >= goal { return "Bis zum \(goal.dayMonth) geht es zum Friseur: Stufen und Textur, kein Fade." }
        if day <= last { return "Am \(last.dayMonth) wurde zuletzt geschnitten." }
        return "Am \(day.dayMonth) \(day < today ? "waren" : "sind") die Seiten etwa \(Self.cm(grown(day))) länger."
    }

    static func cm(_ v: Double) -> String { Num.with(max(0.1, v), "cm", 1) }

    // MARK: Waschtag

    /// Ein Schritt an Waschtagen, zum Abhaken
    struct Wash: Identifiable, Equatable {
        var id: Int
        var what: String
        var how: String? = nil
        /// Was du dafür brauchst, mit Bild
        var with: [Product]
        /// Nur bei Bedarf, dafür fehlt also kein Haken
        var maybe = false
    }

    static let wash = [
        Wash(id: 1, what: "Shampoo auf die Kopfhaut", how: "Conditioner in die Längen, nass durchkämmen", with: [.shampoo, .conditioner]),
        Wash(id: 2, what: "Mit T-Shirt ausdrücken", how: "Nicht rubbeln", with: [.shirt]),
        Wash(id: 3, what: "Lockencreme in die nassen Haare", how: "Haselnussgroß von den Spitzen nach oben kneten. Schützt auch beim Föhnen.", with: [.curl]),
        Wash(id: 4, what: "Pony und Seiten mit den Fingern nach unten föhnen", how: "Lauwarm und auf kleiner Stufe", with: [.dryer]),
        Wash(id: 5, what: "Oben lockig an der Luft trocknen lassen", how: "Nicht anfassen, bis alles trocken ist", with: [.air]),
        Wash(id: 6, what: "Bei Bedarf erbsengroß matte Paste", with: [.paste], maybe: true),
    ]

    /// Alles drin, was an einem Waschtag dazugehört
    static func washed(_ d: AppData, _ day: Day) -> Bool {
        let l = d.checks[day.iso]?.hair ?? []
        return wash.allSatisfy { $0.maybe || l.contains($0.id) }
    }

    /// Haken setzen oder zurücknehmen
    static func tick(_ d: inout AppData, _ step: Int, on day: Day) {
        var c = d.checks[day.iso] ?? DayChecks()
        let l = c.hair ?? []
        c.hair = l.contains(step) ? l.filter { $0 != step } : (l + [step]).sorted()
        if c.hair?.isEmpty == true { c.hair = nil }
        d.checks[day.iso] = c
    }

    /// „2- bis 3-mal pro Woche, bisher 1-mal“
    static func often(_ d: AppData, _ today: Day) -> String {
        let n = (0..<7).filter { washed(d, today.weekStart + $0) }.count
        return "2- bis 3-mal pro Woche" + (n == 0 ? "" : ", bisher \(n)-mal")
    }

    // MARK: Beim Friseur

    enum Visit { case front, tidy, shorter, mod }

    /// Der fertige Schnitt steht erst zur Wahl, wenn die Länge fast reicht
    var close: Bool { phase != .cut && left <= 21 }

    /// Was der Besuch beim Friseur ändert. Frühere Tage bleiben immer gespeichert.
    static func visit(_ v: Visit, _ s: inout Settings, today: Day) {
        switch v {
        case .front:
            s.frontCut = today
            trimmed(&s, on: today)
        case .tidy: trimmed(&s, on: today)
        case .mod:
            s.modDone = today
            trimmed(&s, on: today)
        case .shorter:
            // Von vorn, mit so viel Zeit wie beim letzten Mal, aber mindestens so viel wie im Zeitplan
            let before = s.hairGoal - s.lastCut
            s.lastCut = today
            s.hairGoal = today + max(least, min(before, 200))
            s.earsChecked = nil
            s.modDone = nil
        }
    }

    /// Den ersten Besuch wieder zurücknehmen
    static func unfronted(_ s: inout Settings) {
        guard let day = s.frontCut else { return }
        s.frontCut = nil
        let l = (s.neckCuts ?? []).filter { $0 != day }
        (s.neckCuts, s.neckCut) = (l.isEmpty ? nil : l, l.last)
    }

    /// Nacken gekürzt
    static func trimmed(_ s: inout Settings, on day: Day) {
        // Der Tag aus einer früheren Version kommt mit in die Liste
        let l = Set((s.neckCuts ?? []) + [s.neckCut].compactMap { $0 } + [day]).sorted()
        (s.neckCuts, s.neckCut) = (l, l.last)
    }

    /// Den letzten Haken zurücknehmen
    static func untrimmed(_ s: inout Settings, today: Day) {
        guard let last = ModCut(s, today: today).necks.last else { return }
        let l = Set((s.neckCuts ?? []) + [s.neckCut].compactMap { $0 }).filter { $0 != last }.sorted()
        (s.neckCuts, s.neckCut) = (l.isEmpty ? nil : l, l.last)
    }
}

extension Settings {
    /// Bis wann der Schnitt dran ist
    var hairGoal: Day {
        get { cutGoal ?? ModCut.plan.goal }
        set { cutGoal = newValue }
    }
}
