import Foundation

/// Was die Kamera nacheinander aufnimmt
enum Take: Hashable {
    case face(Angle)
    /// Von ganz nah, für die Haut
    case near

    var label: String {
        switch self {
        case let .face(a): return a.label
        case .near: return "Nah"
        }
    }
}

/// Was auf Home, nach dem Foto und auf der Seite „Haut“ steht. Verglichen wird nur mit deinen eigenen Fotos.
enum SkinPage {
    /// Nach dem Foto von vorne kommt das von ganz nah, wenn es heute noch fehlt
    static func takes(_ angles: [Angle], _ d: AppData, _ today: Day) -> [Take] {
        let list = angles.map(Take.face)
        return angles.contains(.front) && SkinTrend.on(d, today) == nil ? list + [.near] : list
    }

    // MARK: Worte

    static func count(_ n: Int, _ k: SkinSpot.Kind) -> String { n == 0 ? "Keine \(name(0, k))" : "\(n) \(name(n, k))" }

    /// Nur das Wort, für unter die Zahl
    static func name(_ n: Int, _ k: SkinSpot.Kind) -> String {
        switch k {
        case .pimple: return "Pickel"
        case .patch: return n == 1 ? "roter Bereich" : n == 0 ? "roten Bereiche" : "rote Bereiche"
        case .pore, .bump: return "Mitesser"
        }
    }

    /// Mitesser zählen zusammen, offene und geschlossene
    static func total(_ s: SkinScan, _ k: SkinSpot.Kind) -> Int { k == .pore || k == .bump ? s.clogged : s.count(k) }

    /// „Stirn 30, Nase 9, Kinn 4“. nil, wenn es nur wenige sind
    static func places(_ s: SkinScan) -> String? {
        guard s.sharp, s.clogged >= 8 else { return nil }
        let l = SkinZone.allCases.map { ($0, s.clogged($0)) }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }.prefix(3)
        return l.map { "\($0.0.label.prefix(1).uppercased() + $0.0.label.dropFirst()) \($0.1)" }.joined(separator: ", ")
    }

    /// Bei so vielen steht vorne, was am meisten auffällt: „Etwa 40 Mitesser“
    private static func many(_ s: SkinScan) -> String? { s.sharp && s.clogged >= SkinPlan.many ? "Etwa \(s.clogged) Mitesser" : nil }

    /// Das Auffälligste in einer Zeile: „3 Pickel, Nase am rötesten“
    static func summary(_ s: SkinScan) -> String {
        let pimples = count(s.count(.pimple), .pimple), patches = s.count(.patch)
        if let m = many(s) { return "\(m), \(pimples.prefix(1).lowercased() + pimples.dropFirst())" }
        guard s.even else { return pimples }
        if let z = s.reddest { return "\(pimples), \(z.label) am rötesten" }
        return pimples + ", " + (patches > 0 ? count(patches, .patch) : "Haut \(s.tone.label)")
    }

    /// Zeile auf Home. Ohne heutiges Foto der letzte Stand mit Tag.
    static func line(_ d: AppData, _ today: Day) -> String {
        guard let s = SkinTrend.entries(d).last(where: { $0.day <= today }) else { return "Von ganz nah sieht Ascend Pickel und rote Stellen" }
        let n = many(s.scan) ?? count(s.scan.count(.pimple), .pimple), c = s.scan.even && many(s.scan) == nil ? red(d, until: s.day).flatMap { $0.sure ? words($0) : nil } : nil
        let text = c.map { "\(n), \($0)" } ?? summary(s.scan)
        if s.day == today { return text }
        let small = text.prefix(1).lowercased() + text.dropFirst()
        // Weiter zurück wird die Zeile sonst zu lang
        return s.day == today - 1 ? "Gestern " + small : "Am \(s.day.dayMonth) " + n.prefix(1).lowercased() + n.dropFirst()
    }

    // MARK: Rötung

    /// Stelle auf dem Maßband, 0 ist ruhig und 1 sehr rot
    static func mark(_ red: Double) -> Double { min(1, max(0.02, red / 12)) }

    /// Rötung an diesem Tag gegen den Start. Spätere Fotos zählen nicht mit.
    static func red(_ d: AppData, until day: Day) -> SkinTrend.Change? {
        var past = d
        past.skin = d.skin?.filter { $0.day <= day }
        return SkinTrend.red(past)
    }

    static func words(_ c: SkinTrend.Change) -> String { !c.sure ? "etwa wie am Start" : c.value < 0 ? "weniger rot als am Start" : "röter als am Start" }

    /// „Deine Haut ist leicht gerötet, weniger als am Start. Am rötesten ist die Nase.“
    static func verdict(_ s: SkinScan, _ c: SkinTrend.Change?) -> String {
        guard s.even else { return "Das Licht kam von zwei Seiten, Rötung lässt sich so nicht messen." }
        var out = "Deine Haut ist \(s.tone.label)"
        // Bei ruhiger Haut steht „rot“ noch nicht im Satz
        if let c { out += ", " + (!c.sure || s.tone == .calm ? words(c) : c.value < 0 ? "weniger als am Start" : "mehr als am Start") }
        out += "."
        if let z = s.reddest { out += " Am rötesten ist \(z == .chin ? "das" : "die") \(z.label)." }
        return out
    }

    // MARK: Verlauf

    /// Was die Säulen zeigen
    enum Chart: String, CaseIterable, Hashable {
        case clogged, pimple
        var label: String { self == .clogged ? "Mitesser" : "Pickel" }

        /// nil: Auf diesem Foto lässt es sich nicht zählen
        func count(_ s: SkinScan) -> Int? { self == .pimple ? s.count(.pimple) : SkinPlan.fits(s) ? s.clogged : nil }
    }

    struct Bar: Identifiable, Equatable {
        var day: Day
        /// So viele waren es an diesem Tag. nil heißt: kein Foto
        var count: Int?
        var id: Int { day.index }
    }

    static func bars(_ d: AppData, _ today: Day, _ chart: Chart = .pimple, days: Int = 14) -> [Bar] {
        (0..<days).reversed().map { i in Bar(day: today - i, count: SkinTrend.on(d, today - i).flatMap { chart.count($0.scan) }) }
    }

    /// Mindestens fünf hoch, sonst sähe ein einzelner Pickel nach viel aus
    static func top(_ b: [Bar]) -> Int { max(5, b.compactMap(\.count).max() ?? 0) }

    /// Ein Satz unter den Säulen: der Vergleich mit den Tagen davor, am Anfang, wie es weitergeht
    static func usual(_ d: AppData, _ day: Day, _ chart: Chart = .pimple) -> String {
        guard let s = SkinTrend.on(d, day)?.scan else { return "Jeden Tag kommt eine Säule dazu." }
        guard let now = chart.count(s) else { return s.covered ? "Hier verdecken Haare die Stirn, deshalb zählt dieses Foto nicht." : "Dieses Foto war dafür nicht scharf genug." }
        let past = SkinTrend.entries(d).filter { $0.day < day && day - $0.day <= 7 }.compactMap { chart.count($0.scan) }
        guard past.count >= 3 else { return "Jeden Tag kommt eine Säule dazu." }
        let u = Double(past.reduce(0, +)) / Double(past.count), gap = Double(now) - u
        // Mitesser schwanken von Foto zu Foto mehr, weil das Licht jeden Huckel anders zeigt
        if abs(gap) < (chart == .pimple ? 1 : max(3, 0.12 * u)) { return "\(chart == .pimple ? "So" : "Etwa so") viele wie in den Tagen davor." }
        return "\(gap < 0 ? "Weniger" : "Mehr") als in den Tagen davor, da waren es etwa \(Int(u.rounded()))."
    }

    // MARK: Was gestern war

    static func name(_ h: SkinHabit) -> String {
        switch h {
        case .sweet: return "Viel Süßes"
        case .salty: return "Spät und salzig"
        case .new: return "Etwas Neues drauf"
        case .picked: return "Pickel gedrückt"
        }
    }

    /// An- oder ausschalten. Ist nichts mehr an, steht auch nichts mehr da.
    static func toggle(_ h: SkinHabit, on day: Day, in d: inout AppData) {
        var c = d.checks[day.iso] ?? DayChecks()
        let old = c.habits ?? [], new = SkinHabit.allCases.filter { ($0 == h) != old.contains($0) }
        c.habits = new.isEmpty ? nil : new
        d.checks[day.iso] = c == DayChecks() ? nil : c
    }

    // MARK: Ringe

    /// Was auf dem Foto eingezeichnet wird: erst die roten Bereiche, dann die Pickel von oben nach unten, zuletzt die Mitesser.
    /// Kam das Licht von zwei Seiten, sind die roten Bereiche nur Licht.
    static func marks(_ s: SkinScan) -> [SkinSpot] {
        func rank(_ k: SkinSpot.Kind) -> Int { k == .patch ? 0 : k == .pimple ? 1 : k == .bump ? 2 : 3 }
        return s.spots.filter { s.even || $0.kind != .patch }.sorted { (rank($0.kind), $0.y, $0.x) < (rank($1.kind), $1.y, $1.x) }
    }

    /// Wie weit Ring i von n schon offen ist. grown läuft gleichmäßig von 0 bis 1.
    static func pop(_ grown: Double, _ i: Int, of n: Int) -> Double {
        let share = 0.45, start = n > 1 ? (1 - share) * Double(i) / Double(n - 1) : 0
        let t = min(1, max(0, (grown - start) / share))
        return 1 - (1 - t) * (1 - t) * (1 - t)
    }

    /// Sekunden, bis alle offen sind
    static func time(_ n: Int) -> Double { min(1.3, 0.45 + 0.07 * Double(n)) }
}
