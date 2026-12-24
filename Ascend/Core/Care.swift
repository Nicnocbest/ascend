import Foundation
import Observation

/// Womit du dein Gesicht pflegst, in der Reihenfolge, in der es drankommt
enum CareItem: String, Codable, CaseIterable, Identifiable {
    case wash, serum, cream, sun
    var id: String { rawValue }

    /// Wie das Produkt heißt
    var label: String {
        switch self {
        case .wash: return "Porenreiniger oder Waschgel"
        case .serum: return "Augenserum"
        case .cream: return "Feuchtigkeitscreme"
        case .sun: return "Sonnencreme"
        }
    }

    /// Ein Wort für die Aufzählung
    fileprivate var word: String {
        switch self {
        case .wash: return "waschen"
        case .serum: return "Augenserum"
        case .cream: return "eincremen"
        case .sun: return "Sonnencreme"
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
}

/// Stellen im Gesicht, die bei einem Schritt leuchten
enum CareZone: String, CaseIterable, Identifiable {
    case forehead, nose, cheeks, chin, eyes, ears
    var id: String { rawValue }

    var label: String {
        switch self {
        case .forehead: return "Stirn"
        case .nose: return "Nase"
        case .cheeks: return "Wangen"
        case .chin: return "Kinn"
        case .eyes: return "Unter den Augen"
        case .ears: return "Ohren"
        }
    }

    /// Anteil an der Waschzeit
    fileprivate var share: Double {
        switch self {
        case .forehead: return 8
        case .nose: return 5
        case .cheeks: return 11
        case .chin: return 6
        default: return 0
        }
    }
}

/// Wie sich die Finger bei einem Schritt bewegen
enum CareMotion: String { case circle, spread, pat }

/// Ein Schritt der Anleitung
struct CareStep: Identifiable, Equatable {
    var item: CareItem
    var title: String
    /// Ein bis drei kurze Sätze
    var lines: [String]
    /// So lange dauert es, mit Zähler zum Mitlaufen
    var seconds: Int? = nil
    /// Überschrift nach dem Zähler. Dazu steht dann der letzte Satz.
    var then: String? = nil
    var zones: [CareZone]
    var motion: CareMotion
    var id: String { item.rawValue }

    /// Welche Stelle gerade dran ist, wenn der Zähler so viele Sekunden läuft
    func zone(after elapsed: Double) -> CareZone? {
        guard seconds != nil else { return nil }
        return zones.first { elapsed < span($0).upperBound } ?? zones.last
    }

    /// 0…1, wie hell eine Stelle beim Zählen leuchtet. Das Licht wandert weich weiter.
    func light(_ z: CareZone, after elapsed: Double) -> Double {
        guard seconds != nil, zones.contains(z) else { return 0 }
        let s = span(z), soft = 0.7
        let up = z == zones.first ? 1 : (elapsed - s.lowerBound) / soft + 0.5
        let down = z == zones.last ? 1 : (s.upperBound - elapsed) / soft + 0.5
        let t = min(1, max(0, min(up, down)))
        return t * t * (3 - 2 * t)
    }

    /// Von wann bis wann eine Stelle dran ist
    private func span(_ z: CareZone) -> ClosedRange<Double> {
        let all = zones.reduce(0) { $0 + $1.share }, scale = Double(seconds ?? 0) / max(1, all)
        let before = zones.prefix { $0 != z }.reduce(0) { $0 + $1.share }
        return before * scale...(before + z.share) * scale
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
            // Der erste Tag ist der, an dem du es wirklich zum ersten Mal nimmst
            var used = false
            for i in from.index..<max(from.index, day.index) where data.checks[Day(index: i).iso]?.care?.contains(.morning) == true { used = true }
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
        var out: [CareStep] = []
        if !again { out.append(wash(c)) }
        if whole, case let .active(first) = serum(data, on: today) { out.append(eyes(first)) }
        if c.items.contains(.cream) { out.append(cream(again)) }
        if whole, c.items.contains(.sun), sunny(today) { out.append(sun) }
        return out
    }

    /// Kürzlich gewaschen und seitdem nicht mehr trainiert
    private static func washed(_ c: Care, now: Date) -> Bool {
        guard let w = c.washed, w >= c.sweat ?? .distantPast else { return false }
        return now.timeIntervalSince(w) < clean
    }

    private static func wash(_ c: Care) -> CareStep {
        let gel = c.items.contains(.wash)
        return CareStep(item: .wash, title: "Gesicht waschen", lines: [
            "Wasch dir die Hände und mach dein Gesicht lauwarm nass.",
            gel ? "Verteil den Reiniger mit den Fingerspitzen in kleinen Kreisen, ohne zu schrubben." : "Kreise mit den Fingerspitzen sanft über die Haut, ohne zu schrubben.",
            gel ? "Spül alles ab und tupf dich mit einem sauberen Handtuch trocken." : "Tupf dich mit einem sauberen Handtuch trocken.",
        ], seconds: 30, then: gel ? "Jetzt abspülen" : "Jetzt abtrocknen", zones: [.forehead, .nose, .cheeks, .chin], motion: .circle)
    }

    private static func eyes(_ first: Bool) -> CareStep {
        CareStep(item: .serum, title: "Augenserum", lines: first ? [
            "Nimm beim ersten Mal nur ganz wenig und streich es mit der Metallspitze unter beide Augen.",
            "Klopf es sanft ein. Es enthält Alkohol, also weg vom Wimpernrand und nicht ins Auge.",
            "Brennt es oder wird es rot, wasch es ab und lass es weg.",
        ] : [
            "Drück leicht auf die Tube und streich das Serum mit der Metallspitze unter beide Augen.",
            "Klopf es mit den Fingerspitzen sanft ein.",
            "Bleib weg vom Wimpernrand. Es enthält Alkohol und soll nicht ins Auge.",
        ], zones: [.eyes], motion: .pat)
    }

    private static func cream(_ again: Bool) -> CareStep {
        CareStep(item: .cream, title: "Eincremen", lines: again ? [
            "Gewaschen hast du vorhin schon, das reicht.",
            "Setz fünf kleine Tupfer: Stirn, Nase, Kinn und beide Wangen.",
            "Verteil sie sanft nach außen und lass die Augen frei.",
        ] : [
            "Setz fünf kleine Tupfer: Stirn, Nase, Kinn und beide Wangen.",
            "Verteil sie sanft nach außen, solange die Haut noch etwas feucht ist.",
            "Die Augen lässt du frei.",
        ], zones: [.forehead, .nose, .cheeks, .chin], motion: .spread)
    }

    private static let sun = CareStep(item: .sun, title: "Sonnencreme", lines: [
        "Nimm reichlich, am besten mit Lichtschutzfaktor 30 oder mehr.",
        "Verteil sie auf Gesicht, Ohren und Hals.",
        "Bist du lange draußen, creme nach zwei Stunden nach.",
    ], zones: [.forehead, .nose, .cheeks, .chin, .ears], motion: .spread)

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
        let w = steps(m, data, now: now, calendar: calendar).map(\.item.word)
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

    /// Text der einen Mitteilung am Morgen. Das Foto kommt zuerst, denn Creme verändert, wie die Haut darauf aussieht.
    static func wake(_ care: Care?) -> String {
        care == nil ? "Foto, Kreatin und deine Tagesform. Dauert eine Minute." : "Erst das Foto, dann die Pflege, danach Tagesform und Kreatin."
    }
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
