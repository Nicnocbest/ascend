import Foundation
import Observation

/// Womit du dein Gesicht pflegst, in der Reihenfolge, in der es drankommt
enum CareItem: String, Codable, CaseIterable, Identifiable {
    case floss, rinse, teeth, wash, cool, serum, acid, cream, drain, sun, balm
    var id: String { rawValue }

    /// Was man hat und auswählt. Nur das steht in `Care.items`, denn ältere Versionen kennen die anderen Schritte nicht.
    static let owned: [CareItem] = [.wash, .serum, .cream, .sun]

    /// Wie das Produkt heißt
    var label: String {
        switch self {
        case .floss: return "Zahnseide"
        case .rinse: return "Mundspülung"
        case .teeth: return "Zähne putzen"
        case .wash: return "Porenreiniger oder Waschgel"
        case .cool: return "Kühlen"
        case .serum: return "Augenserum"
        case .acid: return "Serum mit Salicylsäure"
        case .cream: return "Feuchtigkeitscreme"
        case .drain: return "Gesichtsmassage"
        case .sun: return "Sonnencreme"
        case .balm: return "Nasensalbe"
        }
    }

    /// Ein Wort für die Aufzählung. Mundspülung, Kühlen, Massage und Salbe stehen nicht drin, sonst wird die Zeile auf Home zu lang.
    fileprivate var word: String? {
        switch self {
        case .teeth: return "Zähne"
        case .wash: return "waschen"
        case .serum: return "Augenserum"
        case .acid: return "Salicylsäure"
        case .cream: return "eincremen"
        case .sun: return "Sonnencreme"
        case .floss, .rinse, .cool, .drain, .balm: return nil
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
    var serumDue: Day? = Care.parcel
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
    /// Morgens kühlen und massieren, damit Schwellungen schneller weggehen. nil heißt an
    var puff: Bool? = nil
    /// Wie deine Produkte heißen, Schlüssel `CareItem.rawValue`. Was fehlt, heißt wie in `names`
    var products: [String: String]? = nil
    /// Bis zu diesem Tag morgens nur Wasser, der Reiniger ist abends dran. nil heißt: bis `mildUntil`
    var mild: Day? = nil
    /// Das Serum mit Salicylsäure. nil heißt: bestellt, kommt am `parcel`
    var acid: Acid? = nil
    /// Morgens und abends Zähne putzen, und davor die Mundspülung. nil heißt: noch nicht gefragt, also nein
    var teeth: Bool? = nil
    var rinse: Bool? = nil
    /// Abends Zahnseide, vor dem Putzen. nil heißt: noch nicht gefragt, also nein
    var floss: Bool? = nil
    /// Was es bei Papa nicht gibt, `CareItem.rawValue`. nil heißt: nur das Augenserum
    var missing: [String]? = nil
    /// Salbe für die wunde Haut an der Nase, morgens und abends zum Schluss
    var balm: Balm? = nil

    struct Balm: Codable, Equatable {
        /// Seit diesem Tag dabei
        var from: Day
        var off: Bool? = nil
    }

    func misses(_ i: CareItem) -> Bool { (missing ?? [CareItem.serum.rawValue]).contains(i.rawValue) }

    mutating func miss(_ i: CareItem, _ on: Bool) {
        let old = (missing ?? [CareItem.serum.rawValue]).filter { $0 != i.rawValue }
        missing = on ? old + [i.rawValue] : old
    }

    struct Acid: Codable, Equatable {
        /// Seit diesem Tag ist es da
        var from: Day? = nil
        /// Ab diesem Tag fragt die App nochmal, ob es da ist
        var due: Day? = nil
        /// Weggelassen, zum Beispiel weil es gebrannt hat
        var off: Bool? = nil
        /// An diesen Abenden benutzt. Die ersten davon sind der Test am Unterarm.
        var used: [Day]? = nil
        /// So viele Abende waren oder sind Test. nil heißt: `CarePlan.tests`, und die App fragt nach
        var tests: Int? = nil
        /// Auf Stirn, Nase und Kinn. nil heißt: nur auf die Nase
        var wide: Bool? = nil

        /// In den letzten zwei Tagen war schon etwas drauf
        func lately(_ today: Day) -> Bool { used?.last.map { today - $0 <= 2 } ?? false }

        /// Die Haut verträgt es, der Test ist vorbei.
        /// face: Es war heute oder gestern schon im Gesicht. Dann zählt das mit, sonst käme es zu bald wieder dran. War es nur am Arm, geht es heute Abend los.
        mutating func fine(_ today: Day, face: Bool) {
            if face, !lately(today) { used = (used ?? []) + [today - 1] }
            tests = max(0, (used?.count ?? 0) - (face ? 1 : 0))
        }
    }

    /// An diesem Dienstag kommen beide Seren
    static let parcel = Day(2026, 12, 29)
    static let names: [CareItem: String] = [.teeth: "Dontodent Brillant Weiß", .floss: "Dontodent Zahnseidesticks", .wash: "CeraVe Porentiefe Reinigung", .cream: "CeraVe Feuchtigkeitslotion", .balm: "tetesept Nasen Heilsalbe", .serum: "alverde Eye Caffeine Shot", .acid: "The Ordinary Salicylic Acid 2 %"]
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
    case forehead, nose, cheeks, chin, eyes, ears, neck, collar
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
        case .collar: return "Schlüsselbein"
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
    /// Zähne statt Gesicht: Zahn für Zahn, und einmal rundherum gespült
    case brush, swish
}

/// Ein Schritt der Anleitung
struct CareStep: Identifiable, Equatable {
    var item: CareItem
    var title: String
    /// Wie dein Produkt heißt, steht unter der Überschrift
    var product: String? = nil
    /// Das Bild dazu
    var picture: Product? = nil
    /// Kurzes Wort für die Zeile auf Home, falls es ein anderes ist als sonst
    var word: String? = nil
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
    /// Abschnitte, die gleich lange dauern. Steht beim Zählen groß darüber.
    var parts: [String] = []
    /// Zu jedem Abschnitt die Stelle. Eine darf auch zweimal drankommen.
    var route: [CareZone] = []
    var id: String { item.rawValue }

    /// Statt des Gesichts sind die Zähne zu sehen
    var mouth: Bool { motion == .brush || motion == .swish }

    /// Welcher Abschnitt gerade dran ist
    func part(after elapsed: Double) -> Int? {
        guard !parts.isEmpty, let s = seconds else { return nil }
        return max(0, min(parts.count - 1, Int(elapsed / Double(s) * Double(parts.count))))
    }

    /// Alles auf einmal: Der Waschlappen liegt still, und mit geschlossenen Augen siehst du eh nicht hin
    private var still: Bool { motion == .cloth }

    /// Welche Stelle gerade dran ist, wenn der Zähler so viele Sekunden läuft
    func zone(after elapsed: Double) -> CareZone? {
        guard seconds != nil, !still else { return nil }
        if let p = part(after: elapsed), route.indices.contains(p) { return route[p] }
        return zones.first { elapsed < span($0).upperBound } ?? zones.last
    }

    /// Steht groß über dem Zähler
    func name(after elapsed: Double) -> String {
        if let p = part(after: elapsed) { return parts[p] }
        return zone(after: elapsed)?.label ?? title
    }

    /// Anteil an der Zeit
    private func share(_ z: CareZone) -> Double {
        switch (z, motion) {
        case (.forehead, _): return focus ? 24 : 8
        case (.nose, _): return focus ? 13 : 5
        case (.cheeks, _): return 11
        case (.chin, _): return focus ? 12 : 6
        default: return 0
        }
    }

    /// 0…1, wie hell eine Stelle beim Zählen leuchtet. Das Licht wandert weich weiter.
    func light(_ z: CareZone, after elapsed: Double) -> Double {
        guard let seconds, zones.contains(z) else { return 0 }
        if still { return 1 }
        if !route.isEmpty {
            let long = Double(seconds) / Double(route.count)
            return route.indices.filter { route[$0] == z }.reduce(0) { sum, i in
                sum + Self.glow(elapsed, Double(i) * long...Double(i + 1) * long, first: i == 0, last: i == route.count - 1)
            }
        }
        return Self.glow(elapsed, span(z), first: z == zones.first, last: z == zones.last)
    }

    private static func glow(_ elapsed: Double, _ s: ClosedRange<Double>, first: Bool, last: Bool) -> Double {
        let soft = 0.7
        let up = first ? 1 : (elapsed - s.lowerBound) / soft + 0.5
        let down = last ? 1 : (s.upperBound - elapsed) / soft + 0.5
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
    /// Bis hier geht der Morgen. In den Ferien fängt er auch mal erst mittags an, deshalb so spät.
    static let noon = 17.0
    /// Ab hier geht der Abend los
    static let dusk = 19.5
    /// Wer ab hier noch trainiert hat, geht danach ins Bett
    static let late = 21.5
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
        return m != .morning && clock(now, calendar) < dawn ? d - 1 : d
    }

    // MARK: Bei Papa

    /// Was zu Hause liegt, kommt bei Papa nicht dran
    static func gone(_ i: CareItem, _ data: AppData, on day: Day) -> Bool {
        data.place(on: day) == .dad && data.care?.misses(i) == true
    }

    /// Hier lässt sich sagen, dass es bei Papa fehlt. Eine Zahnbürste gibt es überall.
    static func optional(_ s: CareStep) -> Bool { s.item != .teeth && s.picture?.bought == true }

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
        guard var due = c.serumDue else { return .none }
        // Einen Tag später als zuerst gedacht. In deinen Daten steht noch der alte.
        if due == Care.parcel - 1 { due = Care.parcel }
        return day >= due ? .ask : .ordered(due)
    }

    /// Gerade angekommen: Ist der Morgen schon vorbei, geht es morgen los
    static func serumStart(_ data: AppData, now: Date = Date(), calendar: Calendar = .current) -> Day {
        let d = Day(now, calendar: calendar)
        let open = clock(now, calendar) < noon && !done(data, .morning, now: now, calendar: calendar)
        return open ? d : d + 1
    }

    // MARK: Salicylsäure

    /// Nur abends, so steht es auf der Seite von The Ordinary. Dort steht auch der Test: drei Tage je einmal auf eine kleine Stelle am Unterarm.
    enum Night: Equatable {
        case none
        /// Bestellt, kommt frühestens an diesem Tag
        case ordered(Day)
        /// Müsste da sein, also nachfragen
        case ask
        /// Der wievielte Abend vom Test am Unterarm
        case test(Int)
        /// Heute Abend ins Gesicht. first: zum ersten Mal
        case tonight(first: Bool)
        /// Erst an diesem Abend wieder
        case pause(Day)
    }

    /// So viele Abende wird getestet. Danach ist es jeden dritten Abend dran, das sind zwei- bis dreimal pro Woche.
    static let tests = 3, every = 3

    static func acid(_ data: AppData, on day: Day) -> Night {
        guard let c = data.care, c.acid?.off != true else { return .none }
        guard let from = c.acid?.from else {
            let due = c.acid?.due ?? Care.parcel
            return day >= due ? .ask : .ordered(due)
        }
        let used = c.acid?.used ?? [], need = c.acid?.tests ?? tests, next = used.last.map { $0 + (used.count > need ? every : 1) } ?? from
        guard day >= next else { return .pause(next) }
        if used.count < need { return .test(used.count + 1) }
        // Solange die Haut geschont wird, kommt nur einmal am Tag Salicylsäure drauf. Im Reiniger steckt auch welche.
        if c.isMild(day) || SkinTips.sore(data, day), c.items.contains(.wash), data.checks[day.iso]?.care?.contains(.workout) == true { return .pause(day + 1) }
        return .tonight(first: used.count == need)
    }

    /// Einmal nachfragen: Wer es schon verträgt, braucht den Test nicht mehr
    static func asksAcid(_ data: AppData, on day: Day) -> Bool {
        guard let a = data.care?.acid, let from = a.from, a.off != true, a.tests == nil else { return false }
        return day >= from && (a.used?.count ?? 0) < tests
    }

    /// Damit gehört morgens Sonnencreme dazu, auch noch eine Woche danach
    static func peels(_ data: AppData, on day: Day) -> Bool {
        guard let a = data.care?.acid, let used = a.used, used.count > a.tests ?? tests, let last = used.last else { return false }
        return day - last <= 7
    }

    /// Steht abends in der Mitteilung. nil heißt: An dem Abend ist es nicht dran.
    static func acidCall(_ data: AppData, on day: Day) -> String? {
        guard !gone(.acid, data, on: day) else { return nil }
        switch acid(data, on: day) {
        case let .test(n): return "Heute das Serum mit Salicylsäure testen, Abend \(n) von \(tests)."
        case .tonight: return SkinTips.sore(data, day) ? nil : "Heute mit Salicylsäure. Vorher nur mit Wasser waschen."
        default: return nil
        }
    }

    // MARK: Sonne

    /// Von März bis September erreicht der UV-Index in Deutschland 3 oder mehr, ab da rät das Bundesamt für Strahlenschutz zu Schutz
    static func sunny(_ day: Day) -> Bool { (3...9).contains(day.ymd.m) }

    // MARK: Schritte

    static func steps(_ m: CareMoment, _ data: AppData, now: Date = Date(), calendar: Calendar = .current) -> [CareStep] {
        let today = day(m, now: now, calendar: calendar)
        let c = data.care ?? Care(from: today)
        // Wer morgens trainiert, nimmt danach gleich alles vom Morgen mit
        let whole = m == .morning || (covers(m, now: now, calendar: calendar).contains(.morning) && !done(data, .morning, now: now, calendar: calendar))
        let again = m == .evening && washed(c, now: now)
        // Deutlich röter als sonst: heute so sanft wie möglich
        let red = SkinTips.redder(data, today), puff = whole && c.puff != false
        var drops: Bool? = nil
        if whole, !gone(.serum, data, on: today), case let .active(first) = serum(data, on: today) { drops = first }
        /// Was deshalb wegfällt, steht im letzten Schritt davor
        var less: String?
        if red, puff || drops != nil {
            let what = drops == nil ? "Die Massage fällt" : puff ? "Augenserum und Massage fallen" : "Das Augenserum fällt"
            less = what + " heute weg, deine Haut ist röter als sonst."
        }
        // Die Salicylsäure kommt nur abends, nicht gleich nach dem Training
        var peel: CareStep?, bare = false
        if m == .evening, !gone(.acid, data, on: today) {
            switch acid(data, on: day(m, now: now, calendar: calendar)) {
            case let .test(n): peel = tryOut(n, c)
            case let .tonight(first):
                if SkinTips.sore(data, today) { less = "Die Salicylsäure fällt heute weg, deine Haut ist gerade zu rot." } else { (peel, bare) = (face(first, c), true) }
            default: break
            }
        }
        // Die Säure macht die Haut empfindlicher für Sonne, und Sonnencreme ist noch keine da
        if whole, less == nil, peels(data, on: today), !c.items.contains(.sun) { less = "Heute Sonnencreme drüber, das Serum macht die Haut empfindlicher für Sonne." }
        let creams = c.items.contains(.cream) && !gone(.cream, data, on: today)
        var out: [CareStep] = []
        // Erst der Mund, dann das Gesicht. So wäschst du Reste der Zahnpasta gleich mit ab.
        if whole || m == .evening {
            if m == .evening, c.floss == true, !gone(.floss, data, on: today) { out.append(floss(c)) }
            if c.rinse == true, !gone(.rinse, data, on: today) { out.append(rinse(c)) }
            if c.teeth == true { out.append(brush(c, evening: m == .evening)) }
        }
        if !again {
            let plain = water(m, data, SkinTips.sore(data, today), now: now, calendar) ?? (c.items.contains(.wash) && gone(.wash, data, on: today) ? .away : nil)
            out.append(wash(c, bare ? .acid : plain, long: SkinPlan(data, today) != nil))
        }
        if puff { out.append(cool(creams ? nil : less)) }
        if let first = drops, !red { out.append(eyes(first, c)) }
        if let peel { out.append(peel) }
        if creams { out.append(cream(again, less, c, after: bare)) }
        if puff, !red { out.append(drain) }
        if whole, c.items.contains(.sun), !gone(.sun, data, on: today), sunny(today) || peels(data, on: today) { out.append(sun(c)) }
        // Ganz zum Schluss, sonst wischst du sie beim Eincremen wieder weg
        if whole || m == .evening, let b = c.balm, b.off != true, !gone(.balm, data, on: today) { out.append(balm(b, today, c)) }
        return out
    }

    /// So steht es in der Anleitung vom Hersteller: ein- bis mehrmals täglich etwa 1 cm, danach die Nasenflügel leicht massieren. Nach 14 Tagen ohne Besserung zum Arzt oder in die Apotheke.
    private static func balm(_ b: Care.Balm, _ today: Day, _ c: Care) -> CareStep {
        CareStep(item: .balm, title: "Nasensalbe", product: c.product(.balm), picture: .balm, lines: [
            "Gib etwa 1\(Num.gap)cm Salbe dünn um beide Nasenlöcher und ein bisschen hinein.",
            "Massier die Nasenflügel leicht, dann verteilt sie sich.",
            today - b.from >= 14 ? "Nach zwei Wochen immer noch wund? Dann frag in der Apotheke oder beim Arzt." : "Tagsüber geht das nach dem Naseputzen nochmal. Tupf dabei, statt zu reiben.",
        ], zones: [.nose], motion: .spread)
    }

    // Mundspülung direkt nach dem Putzen wäscht das Fluorid der Zahnpasta wieder weg, sagt der britische Gesundheitsdienst NHS. Deshalb kommt sie davor.

    private static func rinse(_ c: Care) -> CareStep {
        CareStep(item: .rinse, title: "Mundspülung", product: c.product(.rinse), picture: .mouthwash, lines: [
            "Nimm so viel, wie auf der Flasche steht, und spül kräftig durch.",
            c.teeth == true ? "Immer vor dem Putzen, sonst ist das Fluorid der Zahnpasta wieder weg." : "Danach eine halbe Stunde nichts essen und trinken.",
            "Spuck alles aus und spül nicht mit Wasser nach.",
        ], seconds: 30, then: "Jetzt ausspucken", zones: [], motion: .swish)
    }

    private static func floss(_ c: Care) -> CareStep {
        CareStep(item: .floss, title: "Zahnseide", product: c.product(.floss), picture: .floss, lines: [
            "Ein Stick reicht für alle Zähne. Spül ihn zwischendurch kurz ab.",
            "Sägend durch die Lücke gleiten, nicht drücken. Dann an beiden Zähnen auf und ab.",
            "Blutet es anfangs, mach sanft weiter. Nach einer Woche immer noch: Frag den Zahnarzt.",
        ], seconds: 90, then: "Zahnseide fertig", zones: [], motion: .brush, parts: ["Oben", "Unten"])
    }

    /// Weißmacher schmirgeln etwas mehr, deshalb kommen sie nur abends dran
    private static func brush(_ c: Care, evening: Bool) -> CareStep {
        let own = c.product(.teeth), white = own == Care.names[.teeth]
        return CareStep(item: .teeth, title: "Zähne putzen", product: white && !evening ? nil : own, picture: white && !evening ? .brush : .toothpaste, lines: [
            white && !evening ? "Morgens mit normaler Fluorid-Zahnpasta. Zwei Minuten, ohne viel Druck." : "Zwei Minuten, jedes Viertel eine halbe. Kleine Kreise, ohne viel Druck.",
            "Kauflächen, dann außen, dann innen.",
            "Spuck nur aus und spül nicht nach. So wirkt das Fluorid länger.",
        ], seconds: 120, then: "Jetzt ausspucken", zones: [], motion: .brush, parts: ["Oben rechts", "Oben links", "Unten links", "Unten rechts"])
    }

    /// Warum diesmal nur Wasser
    private enum Water { case morning, used, acid, away }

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
            // In deinem Reiniger steckt auch Salicylsäure, beides zusammen wäre zu viel
            let both = c.items.contains(.wash) && c.product(.wash) == Care.names[.wash]
            let why: String
            switch water {
            case .morning: why = "Nur lauwarmes Wasser, kein Reiniger. Den nimmst du abends."
            case .used: why = "Nur lauwarmes Wasser. Der Reiniger war heute schon dran."
            case .away: why = "Nur lauwarmes Wasser, dein Reiniger ist zu Hause. Das reicht für heute."
            case .acid: why = both ? "Nur lauwarmes Wasser. In deinem Reiniger steckt auch Salicylsäure, beides wäre zu viel." : "Nur lauwarmes Wasser, gleich kommt das Serum mit Salicylsäure."
            }
            return CareStep(item: .wash, title: "Mit Wasser waschen", picture: .water, lines: [
                why, water == .acid ? "Tupf dich danach mit einem sauberen Handtuch ganz trocken." : "Tupf dich danach mit einem sauberen Handtuch sanft ab.",
            ], seconds: 15, then: "Jetzt abtupfen", zones: all, motion: .circle)
        }
        let gel = c.items.contains(.wash), slow = gel && long
        return CareStep(item: .wash, title: "Gesicht waschen", product: gel ? c.product(.wash) : nil, picture: gel ? .wash : .water, lines: [
            "Wasch dir die Hände und mach dein Gesicht lauwarm nass.",
            slow ? "Massier den Reiniger eine Minute ein, auf der Stirn am längsten. Kleine Kreise, ohne zu schrubben."
                : gel ? "Verteil den Reiniger mit den Fingerspitzen in kleinen Kreisen, ohne zu schrubben." : "Kreise mit den Fingerspitzen sanft über die Haut, ohne zu schrubben.",
            gel ? "Spül alles ab und tupf dich mit einem sauberen Handtuch trocken." : "Tupf dich mit einem sauberen Handtuch trocken.",
        ], seconds: slow ? 60 : 30, then: gel ? "Jetzt abspülen" : "Jetzt abtrocknen", zones: all, motion: .circle, focus: slow)
    }

    // Die beiden gegen Schwellungen. Kühlen und sanftes Streichen helfen kurz, mehr ist nicht belegt.

    private static func cool(_ less: String?) -> CareStep {
        CareStep(item: .cool, title: "Kühlen", picture: .cloth, lines: [
            "Tränk einen sauberen Waschlappen mit kühlem Wasser und drück ihn aus.",
            "Leg ihn auf Augen und Wangen. Eis kommt nie direkt auf die Haut.",
            less ?? "Tupf dich danach nur leicht ab.",
        ], seconds: 30, then: "Jetzt abtupfen", zones: [.eyes, .cheeks], motion: .cloth)
    }

    /// Sechs Abschnitte mit je fünf Strichen. Erst der Hals, damit die Flüssigkeit aus dem Gesicht danach dorthin abfließen kann.
    private static let drain = CareStep(item: .drain, title: "Gesichtsmassage", lines: [
        "Erst Schlüsselbein und Hals, dann Kinn, Wangen und Augen. Nie vorne am Kehlkopf.",
        "Ganz leicht, je fünfmal, nicht über Pickel oder wunde Stellen. Am Hals nur an den Seiten.",
        "Das wirkt nur kurz. Sobald du auf bist, geht eine Schwellung auch von allein zurück.",
    ], seconds: 78, then: "Das reicht", zones: [.collar, .neck, .chin, .cheeks, .eyes], motion: .glide,
       parts: ["Am Schlüsselbein", "Den Hals hinunter", "Vom Kinn zum Ohr", "Von der Nase zum Ohr", "Zur Schläfe", "Den Hals hinunter"],
       route: [.collar, .neck, .chin, .cheeks, .eyes, .neck])

    private static func eyes(_ first: Bool, _ c: Care) -> CareStep {
        CareStep(item: .serum, title: "Augenserum", product: c.product(.serum), picture: .serum, lines: first ? [
            "Nimm beim ersten Mal nur ganz wenig und streich es mit der Metallspitze unter beide Augen.",
            "Klopf es sanft ein. Es enthält Alkohol, also weg vom Wimpernrand und nicht ins Auge.",
            "Brennt es oder wird es rot, wasch es ab und lass es weg.",
        ] : [
            "Drück leicht auf die Tube und streich das Serum mit der Metallspitze unter beide Augen.",
            "Klopf es mit den Fingerspitzen sanft ein.",
            "Bleib weg vom Wimpernrand. Es enthält Alkohol und soll nicht ins Auge.",
        ], zones: [.eyes], motion: .pat)
    }

    /// Erst am Unterarm, dort sieht man am besten, ob die Haut es verträgt
    private static func tryOut(_ n: Int, _ c: Care) -> CareStep {
        CareStep(item: .acid, title: "Am Unterarm testen", product: c.product(.acid), picture: .acid, word: "Serum testen", lines: [
            "Gib einen Tropfen auf eine saubere Stelle am Unterarm. Lass ihn dran und halt die Stelle trocken.",
            "Das ist Abend \(n) von \(tests). Nimm jedes Mal dieselbe Stelle.",
            "Brennt es, juckt es oder wird es rot, wasch es ab und lass es weg.",
        ], zones: [], motion: .pat)
    }

    private static func face(_ first: Bool, _ c: Care) -> CareStep {
        CareStep(item: .acid, title: "Salicylsäure", product: c.product(.acid), picture: .acid, lines: [
            c.acid?.wide == true ? (first ? "Der Test war gut. Nimm heute nur zwei Tropfen für Stirn, Nase und Kinn." : "Verteil zwei, drei Tropfen dünn auf Stirn, Nase und Kinn.")
                : first ? "Fang klein an: ein Tropfen, dünn auf der Nase verteilt." : "Verteil einen Tropfen dünn auf der Nase, auch an den Seiten.",
            c.balm != nil && c.balm?.off != true ? "Lass Augen, Lippen und die wunden Stellen an der Nase frei. Nichts abspülen." : "Lass Augen, Lippen und gereizte Stellen frei. Nichts abspülen.",
            "Kurz kribbeln ist okay. Brennt es, wasch es ab und lass es weg.",
        ], zones: c.acid?.wide == true ? [.forehead, .nose, .chin] : [.nose], motion: .spread)
    }

    /// after: Gerade kam das Serum mit Salicylsäure drauf
    private static func cream(_ again: Bool, _ less: String?, _ c: Care, after: Bool) -> CareStep {
        CareStep(item: .cream, title: "Eincremen", product: c.product(.cream), picture: .cream, lines: after || again ? [
            after ? "Warte kurz, bis das Serum eingezogen ist." : "Gewaschen hast du vorhin schon, das reicht.",
            "Setz fünf kleine Tupfer: Stirn, Nase, Kinn und beide Wangen.",
            "Verteil sie sanft nach außen und lass die Augen frei.",
        ] : [
            "Setz fünf kleine Tupfer: Stirn, Nase, Kinn und beide Wangen.",
            less == nil ? "Verteil sie sanft nach außen, solange die Haut noch etwas feucht ist." : "Verteil sie sanft nach außen und lass die Augen frei.",
            less ?? "Die Augen lässt du frei.",
        ], zones: [.forehead, .nose, .cheeks, .chin], motion: .spread)
    }

    private static func sun(_ c: Care) -> CareStep {
        CareStep(item: .sun, title: "Sonnencreme", product: c.product(.sun), picture: .sun, lines: [
            "Nimm reichlich, am besten mit Lichtschutzfaktor 30 oder mehr.",
            "Verteil sie auf Gesicht, Ohren und Hals.",
            "Bist du lange draußen, creme nach zwei Stunden nach.",
        ], zones: [.forehead, .nose, .cheeks, .chin, .ears], motion: .spread)
    }

    // MARK: Wann

    /// Vor 17 Uhr ist das Waschen nach dem Training auch die Pflege vom Morgen, ab 19:30 Uhr auch die vom Abend.
    /// So musst du nicht zweimal kurz hintereinander.
    static func covers(_ m: CareMoment, now: Date = Date(), calendar: Calendar = .current) -> [CareMoment] {
        guard m == .workout else { return [m] }
        let t = clock(now, calendar)
        if t >= dawn, t < noon { return [.workout, .morning] }
        return t >= dusk || t < dawn ? [.workout, .evening] : [.workout]
    }

    /// Was nach dieser Anleitung abgehakt ist. Nach dem Training gehört der Abend nur dazu, wenn dort nichts weiter ansteht, sonst fielen Zähne und Serum aus.
    static func ticks(_ m: CareMoment, _ data: AppData, now: Date = Date(), calendar: Calendar = .current) -> [CareMoment] {
        covers(m, now: now, calendar: calendar).filter { m != .workout || $0 != .evening || !more(data, now: now, calendar) }
    }

    /// Abends gibt es mehr zu tun als waschen und eincremen
    private static func more(_ data: AppData, now: Date, _ cal: Calendar) -> Bool {
        guard let c = data.care else { return false }
        return c.teeth == true || acidCall(data, on: day(.evening, now: now, calendar: cal)) != nil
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
        if let s = c.sweat, now.timeIntervalSince(s) < fresh, now.timeIntervalSince(s) > -120, !done(data, .workout, now: now, calendar: calendar) {
            // Spät am Abend kommt danach nur noch das Bett, also gleich alles auf einmal
            let t = clock(now, calendar), bed = t >= late || t < dawn
            return bed && more(data, now: now, calendar) && !done(data, .evening, now: now, calendar: calendar) ? .evening : .workout
        }
        let t = clock(now, calendar)
        if t >= dawn, t < noon { return done(data, .morning, now: now, calendar: calendar) ? nil : .morning }
        guard t >= dusk || t < dawn, !done(data, .evening, now: now, calendar: calendar), c.evening || c.teeth == true || acidCall(data, on: day(.evening, now: now, calendar: calendar)) != nil else { return nil }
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
        let t = clock(now, calendar), m: CareMoment = t >= dawn && t < noon ? .morning : .evening
        // Wer nur nach dem Training gewaschen hat, war damit noch nicht fertig, solange abends mehr ansteht
        let ticked = data.checks[day(m, now: now, calendar: calendar).iso]?.care ?? []
        let done = ticked.contains { $0 != .workout } || !ticked.isEmpty && data.care?.evening != true && !more(data, now: now, calendar)
        return Card(moment: m, text: done ? "Geschafft" : text(m, data, now: now, calendar: calendar), done: done, now: false)
    }

    /// "Nach dem Training: waschen und eincremen"
    static func text(_ m: CareMoment, _ data: AppData, now: Date = Date(), calendar: Calendar = .current) -> String {
        var w = steps(m, data, now: now, calendar: calendar).compactMap { $0.word ?? $0.item.word }
        func line() -> String {
            let list = w.count == 2 ? w.joined(separator: " und ") : w.joined(separator: ", ")
            switch m {
            case .workout: return "Nach dem Training: " + list
            case .evening: return "Vor dem Schlafen: " + list
            case .morning: return list.prefix(1).uppercased() + list.dropFirst()
            }
        }
        // Auf Home ist nur Platz für eine Zeile. Wird es mehr, stehen Waschen und Creme als „Gesicht“ da.
        if line().count > 44, let i = w.firstIndex(of: "waschen") {
            w[i] = "Gesicht"
            w.removeAll { $0 == "eincremen" }
        }
        return line()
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
        // Spät trainiert: gleich die ganze Pflege für die Nacht
        open = m == .workout && CarePlan.due(data, now: now) == .evening ? .evening : m
    }
}
