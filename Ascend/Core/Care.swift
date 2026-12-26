import Foundation
import Observation

/// Womit du dein Gesicht pflegst, in der Reihenfolge, in der es drankommt
enum CareItem: String, Codable, CaseIterable, Identifiable {
    case wash, cool, serum, cream, drain, sun
    var id: String { rawValue }

    /// Was man hat und auswählt. Nur das steht in `Care.items`, denn ältere Versionen kennen die anderen Schritte nicht.
    static let owned: [CareItem] = [.wash, .serum, .cream, .sun]

    /// Wie das Produkt heißt
    var label: String {
        switch self {
        case .wash: return "Porenreiniger oder Waschgel"
        case .cool: return "Kühlen"
        case .serum: return "Augenserum"
        case .cream: return "Feuchtigkeitscreme"
        case .drain: return "Ausstreichen"
        case .sun: return "Sonnencreme"
        }
    }

    /// Ein Wort für die Aufzählung. Kühlen und Ausstreichen stehen nicht drin, sonst wird die Zeile auf Home zu lang.
    fileprivate var word: String? {
        switch self {
        case .wash: return "waschen"
        case .serum: return "Augenserum"
        case .cream: return "eincremen"
        case .sun: return "Sonnencreme"
        case .cool, .drain: return nil
        }
    }
}

/// Wann die Pflege dran ist
enum CareMoment: String, Codable, CaseIterable, Identifiable {
    case morning, workout, evening
    var id: String { rawValue }
}

/// Deine Pflege: was du hast und woran erinnert wird
struct Care: Codable, Equatable {
    /// Seit diesem Tag gehört die Pflege zu deinen Haken
    var from: Day
    var items: [CareItem] = [.wash, .cream]
    /// Ab diesem Tag fragt die App, ob das bestellte Augenserum da ist
    var serumDue: Day? = Day(2026, 12, 28)
    /// Seit diesem Tag nimmst du das Augenserum
    var serumFrom: Day? = nil
    /// Nach dem Training ans Waschen erinnern
    var afterWorkout = true
    /// Auch abends erinnern
    var evening = false
    /// Wann das letzte sicher erkannte Krafttraining zu Ende war, in Ascend oder von der Fitbit
    var sweat: Date? = nil
    /// Wann du dein Gesicht zuletzt mit der Anleitung gewaschen hast
    var washed: Date? = nil
    /// Morgens kühlen und ausstreichen, damit Schwellungen schneller weggehen. nil heißt an
    var puff: Bool? = nil
    /// Wie deine Produkte heißen, Schlüssel `CareItem.rawValue`. Was fehlt, heißt wie in `names`
    var products: [String: String]? = nil
    /// Bis zu diesem Tag morgens nur Wasser, der Reiniger ist abends dran. nil heißt: bis `mildUntil`
    var mild: Day? = nil

    static let names: [CareItem: String] = [.wash: "CeraVe Porentiefe Reinigung", .cream: "CeraVe Feuchtigkeitslotion", .serum: "alverde Eye Caffeine Shot"]
    /// Salicylsäure kann die Haut austrocknen und röten. Deshalb erst mal zwei Wochen nur abends.
    static let mildUntil = Day(2027, 1, 8)

    /// nil heißt: kein Name, dann steht auch nichts da
    func product(_ i: CareItem) -> String? {
        let n = (products?[i.rawValue] ?? Self.names[i] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? nil : n
    }

    /// Gespeichert wird nur, was anders heißt als vorgegeben
    mutating func rename(_ i: CareItem, _ name: String) {
        var p = products ?? [:]
        p[i.rawValue] = name == Self.names[i] ?? "" ? nil : name
        products = p.isEmpty ? nil : p
    }

    func isMild(_ day: Day) -> Bool { day <= mild ?? Self.mildUntil }

    /// An heißt: noch bis zum vorgegebenen Tag, danach wieder für zwei Wochen
    mutating func setMild(_ on: Bool, today: Day) {
        mild = !on ? today - 1 : today <= Self.mildUntil ? nil : today + 13
    }
}

/// Stellen im Gesicht, die bei einem Schritt leuchten
enum CareZone: String, CaseIterable, Identifiable {
    case forehead, nose, cheeks, chin, eyes, ears, neck
    var id: String { rawValue }

    var label: String {
        switch self {
        case .forehead: return "Stirn"
        case .nose: return "Nase"
        case .cheeks: return "Wangen"
        case .chin: return "Kinn"
        case .eyes: return "Unter den Augen"
        case .ears: return "Ohren"
        case .neck: return "Hals"
        }
    }
}

/// Wie sich die Finger bei einem Schritt bewegen
enum CareMotion: String {
    case circle, spread, pat
    /// Ein Waschlappen legt sich auf Augen und Wangen
    case cloth
    /// Die Finger gleiten von der Nase zu den Ohren und den Hals hinunter
    case glide
}

/// Ein Schritt der Anleitung
struct CareStep: Identifiable, Equatable {
    var item: CareItem
    var title: String
    /// Wie dein Produkt heißt, steht unter der Überschrift
    var product: String? = nil
    /// Ein bis drei kurze Sätze
    var lines: [String]
    /// So lange dauert es, mit Zähler zum Mitlaufen
    var seconds: Int? = nil
    /// Überschrift nach dem Zähler. Dazu steht dann der letzte Satz.
    var then: String? = nil
    var zones: [CareZone]
    var motion: CareMotion
    /// Gegen Mitesser: Stirn, Nase und Kinn bekommen den größten Teil der Zeit
    var focus = false
    var id: String { item.rawValue }

    /// Alles auf einmal: Der Waschlappen liegt still, und mit geschlossenen Augen siehst du eh nicht hin
    private var still: Bool { motion == .cloth }

    /// Welche Stelle gerade dran ist, wenn der Zähler so viele Sekunden läuft
    func zone(after elapsed: Double) -> CareZone? {
        guard seconds != nil, !still else { return nil }
        return zones.first { elapsed < span($0).upperBound } ?? zones.last
    }

    /// Steht groß über dem Zähler
    func name(after elapsed: Double) -> String {
        guard let z = zone(after: elapsed) else { return title }
        guard motion == .glide else { return z.label }
        return z == .neck ? "Den Hals hinunter" : "Zu den Ohren"
    }

    /// Anteil an der Zeit
    private func share(_ z: CareZone) -> Double {
        switch (z, motion) {
        case (.cheeks, .glide): return 5
        case (.neck, .glide): return 4
        case (.forehead, _): return focus ? 24 : 8
        case (.nose, _): return focus ? 13 : 5
        case (.cheeks, _): return 11
        case (.chin, _): return focus ? 12 : 6
        default: return 0
        }
    }

    /// 0…1, wie hell eine Stelle beim Zählen leuchtet. Das Licht wandert weich weiter.
    func light(_ z: CareZone, after elapsed: Double) -> Double {
        guard seconds != nil, zones.contains(z) else { return 0 }
        if still { return 1 }
        let s = span(z), soft = 0.7
        let up = z == zones.first ? 1 : (elapsed - s.lowerBound) / soft + 0.5
        let down = z == zones.last ? 1 : (s.upperBound - elapsed) / soft + 0.5
        let t = min(1, max(0, min(up, down)))
        return t * t * (3 - 2 * t)
    }

    /// Von wann bis wann eine Stelle dran ist
    private func span(_ z: CareZone) -> ClosedRange<Double> {
        let all = zones.reduce(0) { $0 + share($1) }, scale = Double(seconds ?? 0) / max(1, all)
        let before = zones.prefix { $0 != z }.reduce(0) { $0 + share($1) }
        return before * scale...(before + share(z)) * scale
    }
}

/// Was wann drankommt. Sanft und kurz, denn öfter waschen oder schrubben hilft der Haut nicht.
enum CarePlan {
    /// Vorher zählt es noch zum Abend davor
    static let dawn = 4.0
    /// Bis hier geht der Morgen
    static let noon = 13.0
    /// Ab hier geht der Abend los
    static let dusk = 19.5
    /// Nach dem Training: so lange lohnt sich das Waschen noch, in Sekunden
    static let fresh = 3.0 * 3600
    /// Wer in dieser Zeit gewaschen hat, wäscht abends nicht nochmal
    static let clean = 4.0 * 3600

    private static func clock(_ now: Date, _ cal: Calendar) -> Double {
        let c = cal.dateComponents([.hour, .minute], from: now)
        return Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60
    }

    /// Zu welchem Tag die Pflege zählt. Der Abend geht bis vier Uhr nachts.
    static func day(_ m: CareMoment, now: Date, calendar: Calendar = .current) -> Day {
        let d = Day(now, calendar: calendar)
        return m == .evening && clock(now, calendar) < dawn ? d - 1 : d
    }

    // MARK: Augenserum

    enum Serum: Equatable {
        case none
        /// Bestellt, kommt frühestens an diesem Tag
        case ordered(Day)
        /// Müsste da sein, also nachfragen
        case ask
        /// Ist da und kommt an diesem Tag zum ersten Mal dran
        case soon(Day)
        /// Gehört zum Morgen. first: noch nie benutzt
        case active(first: Bool)
    }

    static func serum(_ data: AppData, on day: Day) -> Serum {
        guard let c = data.care else { return .none }
        if let from = c.serumFrom {
            guard day >= from else { return .soon(from) }
            // Der erste Tag ist der, an dem du es wirklich zum ersten Mal nimmst. War die Haut da zu rot, blieb es weg.
            let used = (from.index..<max(from.index, day.index)).lazy.map(Day.init(index:)).contains { d in
                data.checks[d.iso]?.care?.contains(.morning) == true && !SkinTips.redder(data, d)
            }
            return .active(first: !used)
        }
        guard let due = c.serumDue else { return .none }
        return day >= due ? .ask : .ordered(due)
    }

    /// Gerade angekommen: Ist der Morgen schon vorbei, geht es morgen los
    static func serumStart(_ data: AppData, now: Date = Date(), calendar: Calendar = .current) -> Day {
        let d = Day(now, calendar: calendar)
        let open = clock(now, calendar) < noon && !done(data, .morning, now: now, calendar: calendar)
        return open ? d : d + 1
    }

    // MARK: Sonne

    /// Von März bis September erreicht der UV-Index in Deutschland 3 oder mehr, ab da rät das Bundesamt für Strahlenschutz zu Schutz
    static func sunny(_ day: Day) -> Bool { (3...9).contains(day.ymd.m) }

    // MARK: Schritte

    static func steps(_ m: CareMoment, _ data: AppData, now: Date = Date(), calendar: Calendar = .current) -> [CareStep] {
        let today = Day(now, calendar: calendar)
        let c = data.care ?? Care(from: today)
        // Wer morgens trainiert, nimmt danach gleich alles vom Morgen mit
        let whole = m == .morning || (covers(m, now: now, calendar: calendar).contains(.morning) && !done(data, .morning, now: now, calendar: calendar))
        let again = m == .evening && washed(c, now: now)
        // Deutlich röter als sonst: heute so sanft wie möglich
        let red = SkinTips.redder(data, today), puff = whole && c.puff != false
        var drops: Bool? = nil
        if whole, case let .active(first) = serum(data, on: today) { drops = first }
        /// Was deshalb wegfällt, steht im letzten Schritt davor
        var less: String?
        if red, puff || drops != nil {
            let what = [drops == nil ? nil : "Augenserum", puff ? "Ausstreichen" : nil].compactMap { $0 }.joined(separator: " und ")
            less = "\(what) \(puff && drops != nil ? "fallen" : "fällt") heute weg, deine Haut ist röter als sonst."
        }
        let creams = c.items.contains(.cream)
        var out: [CareStep] = []
        if !again { out.append(wash(c, water(m, data, SkinTips.sore(data, today), now: now, calendar), long: SkinPlan(data, today) != nil)) }
        if puff { out.append(cool(creams ? nil : less)) }
        if let first = drops, !red { out.append(eyes(first, c)) }
        if creams { out.append(cream(again, less, c)) }
        if puff, !red { out.append(drain) }
        if whole, c.items.contains(.sun), sunny(today) { out.append(sun(c)) }
        return out
    }

    /// Warum diesmal nur Wasser
    private enum Water { case morning, used }

    /// Solange die Haut geschont wird: morgens nur Wasser und der Reiniger höchstens einmal am Tag. nil heißt: mit Reiniger
    private static func water(_ m: CareMoment, _ data: AppData, _ sore: Bool, now: Date, _ cal: Calendar) -> Water? {
        guard let c = data.care, c.items.contains(.wash), sore || c.isMild(Day(now, calendar: cal)) else { return nil }
        if m == .morning { return .morning }
        let done = data.checks[day(m, now: now, calendar: cal).iso]?.care ?? []
        return done.contains(.workout) || done.contains(.evening) ? .used : nil
    }

    /// Kürzlich gewaschen und seitdem nicht mehr trainiert
    private static func washed(_ c: Care, now: Date) -> Bool {
        guard let w = c.washed, w >= c.sweat ?? .distantPast else { return false }
        return now.timeIntervalSince(w) < clean
    }

    /// long: Der Plan gegen Mitesser läuft
    private static func wash(_ c: Care, _ water: Water?, long: Bool) -> CareStep {
        let all: [CareZone] = [.forehead, .nose, .cheeks, .chin]
        if let water {
            return CareStep(item: .wash, title: "Mit Wasser waschen", lines: [
                water == .morning ? "Nur lauwarmes Wasser, kein Reiniger. Den nimmst du abends." : "Nur lauwarmes Wasser. Der Reiniger war heute schon dran.",
                "Tupf dich danach mit einem sauberen Handtuch sanft ab.",
            ], seconds: 15, then: "Jetzt abtupfen", zones: all, motion: .circle)
        }
        let gel = c.items.contains(.wash), slow = gel && long
        return CareStep(item: .wash, title: "Gesicht waschen", product: gel ? c.product(.wash) : nil, lines: [
            "Wasch dir die Hände und mach dein Gesicht lauwarm nass.",
            slow ? "Massier den Reiniger eine Minute ein, auf der Stirn am längsten. Kleine Kreise, ohne zu schrubben."
                : gel ? "Verteil den Reiniger mit den Fingerspitzen in kleinen Kreisen, ohne zu schrubben." : "Kreise mit den Fingerspitzen sanft über die Haut, ohne zu schrubben.",
            gel ? "Spül alles ab und tupf dich mit einem sauberen Handtuch trocken." : "Tupf dich mit einem sauberen Handtuch trocken.",
        ], seconds: slow ? 60 : 30, then: gel ? "Jetzt abspülen" : "Jetzt abtrocknen", zones: all, motion: .circle, focus: slow)
    }

    // Die beiden gegen Schwellungen. Kühlen und sanftes Streichen helfen kurz, mehr ist nicht belegt.

    private static func cool(_ less: String?) -> CareStep {
        CareStep(item: .cool, title: "Kühlen", lines: [
            "Tränk einen sauberen Waschlappen mit kühlem Wasser und drück ihn aus.",
            "Leg ihn auf Augen und Wangen. Eis kommt nie direkt auf die Haut.",
            less ?? "Tupf dich danach nur leicht ab.",
        ], seconds: 30, then: "Jetzt abtupfen", zones: [.eyes, .cheeks], motion: .cloth)
    }

    private static let drain = CareStep(item: .drain, title: "Ausstreichen", lines: [
        "Streich ganz sanft von der Nase zu den Ohren, dann den Hals hinunter.",
        "Fast ohne Druck und nicht über Pickel.",
        "Das wirkt nur kurz. Sobald du auf bist, geht eine Schwellung auch von allein zurück.",
    ], seconds: 45, then: "Das reicht", zones: [.cheeks, .neck], motion: .glide)

    private static func eyes(_ first: Bool, _ c: Care) -> CareStep {
        CareStep(item: .serum, title: "Augenserum", product: c.product(.serum), lines: first ? [
            "Nimm beim ersten Mal nur ganz wenig und streich es mit der Metallspitze unter beide Augen.",
            "Klopf es sanft ein. Es enthält Alkohol, also weg vom Wimpernrand und nicht ins Auge.",
            "Brennt es oder wird es rot, wasch es ab und lass es weg.",
        ] : [
            "Drück leicht auf die Tube und streich das Serum mit der Metallspitze unter beide Augen.",
            "Klopf es mit den Fingerspitzen sanft ein.",
            "Bleib weg vom Wimpernrand. Es enthält Alkohol und soll nicht ins Auge.",
        ], zones: [.eyes], motion: .pat)
    }

    private static func cream(_ again: Bool, _ less: String?, _ c: Care) -> CareStep {
        CareStep(item: .cream, title: "Eincremen", product: c.product(.cream), lines: again ? [
            "Gewaschen hast du vorhin schon, das reicht.",
            "Setz fünf kleine Tupfer: Stirn, Nase, Kinn und beide Wangen.",
            "Verteil sie sanft nach außen und lass die Augen frei.",
        ] : [
            "Setz fünf kleine Tupfer: Stirn, Nase, Kinn und beide Wangen.",
            less == nil ? "Verteil sie sanft nach außen, solange die Haut noch etwas feucht ist." : "Verteil sie sanft nach außen und lass die Augen frei.",
            less ?? "Die Augen lässt du frei.",
        ], zones: [.forehead, .nose, .cheeks, .chin], motion: .spread)
    }

    private static func sun(_ c: Care) -> CareStep {
        CareStep(item: .sun, title: "Sonnencreme", product: c.product(.sun), lines: [
            "Nimm reichlich, am besten mit Lichtschutzfaktor 30 oder mehr.",
            "Verteil sie auf Gesicht, Ohren und Hals.",
            "Bist du lange draußen, creme nach zwei Stunden nach.",
        ], zones: [.forehead, .nose, .cheeks, .chin, .ears], motion: .spread)
    }

    // MARK: Wann

    /// Vor 13 Uhr ist das Waschen nach dem Training auch die Pflege vom Morgen, ab 19:30 Uhr auch die vom Abend.
    /// So musst du nicht zweimal kurz hintereinander.
    static func covers(_ m: CareMoment, now: Date = Date(), calendar: Calendar = .current) -> [CareMoment] {
        guard m == .workout else { return [m] }
        let t = clock(now, calendar)
        if t >= dawn, t < noon { return [.workout, .morning] }
        return t >= dusk || t < dawn ? [.workout, .evening] : [.workout]
    }

    /// Schon erledigt? Nach dem Training zählt, ob du dich seitdem gewaschen hast.
    static func done(_ data: AppData, _ m: CareMoment, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        let ticked = data.checks[day(m, now: now, calendar: calendar).iso]?.care?.contains(m) == true
        if m == .workout, let s = data.care?.sweat, let w = data.care?.washed { return w >= s }
        return ticked
    }

    /// Was gerade dran ist. nil heißt: nichts zu tun.
    static func due(_ data: AppData, now: Date = Date(), calendar: Calendar = .current) -> CareMoment? {
        guard let c = data.care else { return nil }
        if let s = c.sweat, now.timeIntervalSince(s) < fresh, now.timeIntervalSince(s) > -120, !done(data, .workout, now: now, calendar: calendar) { return .workout }
        let t = clock(now, calendar)
        if t >= dawn, t < noon { return done(data, .morning, now: now, calendar: calendar) ? nil : .morning }
        guard c.evening, t >= dusk || t < dawn, !done(data, .evening, now: now, calendar: calendar) else { return nil }
        return steps(.evening, data, now: now, calendar: calendar).isEmpty ? nil : .evening
    }

    /// Die Zeile auf der Startseite
    struct Card: Equatable {
        /// Diese Anleitung geht beim Antippen auf
        var moment: CareMoment
        var text: String
        var done: Bool
        /// Gerade dran
        var now: Bool
    }

    static func card(_ data: AppData, now: Date = Date(), calendar: Calendar = .current) -> Card? {
        guard data.care != nil else { return nil }
        if let m = due(data, now: now, calendar: calendar) {
            return Card(moment: m, text: text(m, data, now: now, calendar: calendar), done: false, now: true)
        }
        // Auch wenn gerade nichts dran ist, lässt sich der Haken für heute noch holen
        let m: CareMoment = clock(now, calendar) < noon ? .morning : .evening
        let done = Ascent.cared(data, Day(now, calendar: calendar))
        return Card(moment: m, text: done ? "Geschafft" : text(m, data, now: now, calendar: calendar), done: done, now: false)
    }

    /// "Nach dem Training: waschen und eincremen"
    static func text(_ m: CareMoment, _ data: AppData, now: Date = Date(), calendar: Calendar = .current) -> String {
        let w = steps(m, data, now: now, calendar: calendar).compactMap(\.item.word)
        let list = w.count == 2 ? w.joined(separator: " und ") : w.joined(separator: ", ")
        switch m {
        case .workout: return "Nach dem Training: " + list
        case .evening: return "Vor dem Schlafen: " + list
        case .morning: return list.prefix(1).uppercased() + list.dropFirst()
        }
    }

    // MARK: Training

    /// Zählt als richtiges Krafttraining
    static func counts(_ s: Session) -> Bool { s.minutes >= 15 || s.logs.reduce(0) { $0 + $1.sets.count } >= 6 }

    /// Dasselbe Training nochmal? Es kommt erst aus Ascend und später oft auch von der Fitbit.
    static func same(_ old: Date?, _ new: Date) -> Bool { old.map { new.timeIntervalSince($0) < 45 * 60 } ?? false }

    /// Zehn Minuten nach dem Ende. Erfährt die App erst später davon, dann gleich.
    static func remind(_ ended: Date, now: Date = Date()) -> Date? {
        guard now.timeIntervalSince(ended) < fresh else { return nil }
        return max(ended.addingTimeInterval(600), now.addingTimeInterval(5))
    }

    // MARK: Einrichten

    /// Ist heute schon alles drin, zählt die Pflege erst ab morgen. Sonst ginge der Stern wieder aus.
    static func start(_ data: AppData, today: Day) -> Day { Ascent.full(data, today) ? today + 1 : today }
}

/// Welche Anleitung gerade offen sein soll. Die Karte auf Home und angetippte Mitteilungen setzen sie, AscendApp zeigt sie.
@MainActor
@Observable
final class CareRouter {
    static let shared = CareRouter()

    var open: CareMoment?

    /// Wie weit du bist. Bleibt kurz stehen, falls Face ID dazwischenkommt.
    struct Place: Equatable {
        var moment: CareMoment
        var step = 0
        var until: Date? = nil
        var since = Date()
    }

    @ObservationIgnored private var place: Place?

    func keep(_ p: Place?) { place = p }

    func resume(_ m: CareMoment, now: Date = Date()) -> Place? {
        guard let p = place, p.moment == m, now.timeIntervalSince(p.since) < 900 else { return nil }
        return p
    }

    /// Zu welcher Anleitung eine Mitteilung gehört
    nonisolated static func moment(_ id: String) -> CareMoment? {
        if id.hasPrefix("care-workout") { return .workout }
        if id.hasPrefix("care-evening") { return .evening }
        return id.hasPrefix("morning") ? .morning : nil
    }

    /// Eine Mitteilung wurde angetippt
    func tapped(_ id: String, _ data: AppData, now: Date = Date()) {
        guard data.care != nil, let m = Self.moment(id) else { return }
        // Morgens geht es nur dann direkt in die Anleitung, wenn sie noch offen ist
        if m == .morning, CarePlan.done(data, .morning, now: now) { return }
        open = m
    }
}
