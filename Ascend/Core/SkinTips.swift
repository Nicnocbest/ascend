import Foundation

/// Was gestern war und auf die Haut gehen kann. Nur antippen, nichts wird gezählt.
enum SkinHabit: String, Codable, CaseIterable, Identifiable {
    /// Viel Süßes oder süße Getränke
    case sweet
    /// Abends spät und salzig gegessen
    case salty
    /// Etwas Neues ins Gesicht gemacht
    case new
    /// An Pickeln gedrückt
    case picked
    var id: String { rawValue }
}

struct SkinTip: Identifiable, Equatable {
    var id: String
    var title: String
    var text: String
    /// Studie dazu, Kennung aus `Science`
    var finding: String? = nil
}

/// Macht aus dem Foto von ganz nah, deinem Schlaf und dem, was gestern war, Tipps für heute.
/// Jeder Tipp hat seinen Grund in deinen Daten. Fehlt der, gibt es ihn nicht.
enum SkinTips {
    /// Ab so vielen Pickeln sind es viele
    static let many = 5

    // MARK: Was die Regeln brauchen

    private struct Facts {
        var d: AppData
        var today: Day
        var photo: SkinEntry?
        var pimples = 0
        /// Mehr Pickel als in der Woche davor
        var more = false
        var redder = false
        /// Genug Fotos, um „als sonst“ zu sagen
        var known = false
        /// Was gestern war
        var habits: [SkinHabit]
        /// Wann zuletzt etwas Neues auf die Haut kam, höchstens eine Woche her
        var fresh: Day?

        init(_ d: AppData, _ today: Day, within days: Int = 2) {
            self.d = d
            self.today = today
            habits = SkinTips.habits(d, today - 1)
            fresh = (0...7).map { today - $0 }.first { SkinTips.habits(d, $0).contains(.new) }
            photo = SkinTrend.latest(d, today, within: days)
            guard let p = photo else { return }
            pimples = p.scan.count(.pimple)
            redder = SkinTips.redder(d, today, within: days)
            if let u = SkinTrend.usual(d, .pimple, before: p.day) {
                known = true
                more = Double(pimples) >= u + max(1.5, 0.3 * u)
            }
        }

        /// „heute“, „gestern“, „vorgestern“
        var when: String { photo.map { SkinTips.ago($0.day, today) } ?? "" }
    }

    private static func habits(_ d: AppData, _ day: Day) -> [SkinHabit] { d.checks[day.iso]?.habits ?? [] }

    /// Wann das war, mitten im Satz: „gestern“, „am Montag“
    private static func ago(_ day: Day, _ today: Day) -> String {
        switch today - day {
        case ...0: return "heute"
        case 1: return "gestern"
        case 2: return "vorgestern"
        case 3...6: return "am \(day.longName)"
        default: return "vor einer Woche"
        }
    }

    /// Deutlich röter als sonst? Das neueste Foto gegen die drei Wochen davor. Ein Unterschied, den man kaum sieht, zählt nicht.
    static func redder(_ d: AppData, _ day: Day, within days: Int = 2) -> Bool {
        guard let now = SkinTrend.latest(d, day, within: days), now.scan.even, now.scan.red >= 4.5 else { return false }
        let past = (d.skin ?? []).filter { $0.scan.even && $0.day < now.day && now.day - $0.day <= 21 }.map(\.scan.red)
        guard past.count >= 3, let mid = HealthBaseline.median(past), let mad = HealthBaseline.median(past.map { abs($0 - mid) }) else { return false }
        // Bei manchen schwankt es von allein stärker, dann muss es auch mehr sein
        return now.scan.red - mid >= max(1.5, 2.5 * 1.4826 * mad)
    }

    /// Röter als sonst oder überhaupt stark rot: Dann soll der Reiniger nur abends dran sein. Tipps, Plan und Pflege fragen alle hier, sonst würden sie sich widersprechen.
    static func sore(_ d: AppData, _ day: Day) -> Bool {
        redder(d, day) || SkinTrend.latest(d, day).map { $0.scan.even && $0.scan.tone == .strong } == true
    }

    /// Stimmt etwas seit so vielen Tagen auf den meisten Fotos, bis heute? Ein paar Lücken sind in Ordnung.
    private static func lasting(_ d: AppData, _ today: Day, days: Int, _ test: (SkinScan) -> Bool) -> Bool {
        let l = SkinTrend.entries(d).filter { $0.day <= today && today - $0.day < days }
        guard l.count * 2 >= days - 2, let first = l.first, let last = l.last, today - first.day >= days - 4, today - last.day <= 2 else { return false }
        func most(_ l: some Collection<SkinEntry>) -> Bool { Double(l.filter { test($0.scan) }.count) >= 0.6 * Double(l.count) }
        return most(l) && most(l.suffix(5)) && most(l.prefix(l.count / 2))
    }

    // MARK: Tipps

    /// Was heute dran ist, das Wichtigste zuerst, höchstens vier. Läuft der Plan gegen Mitesser, nur zwei, und nichts, was dort schon steht.
    static func today(_ d: AppData, _ today: Day) -> [SkinTip] {
        let f = Facts(d, today), help = lastingTip(f), sore = red(f), plan = SkinPlan(d, today) != nil
        // Rote Haut soll sich erst beruhigen, bevor etwas aus der Apotheke dazukommt
        let rules = [
            help?.id == "doctor" ? help : nil, new(f), sore, help?.id == "doctor" || sore != nil ? nil : help,
            picked(f), plan ? nil : pimples(f), plan ? nil : calm(f, help == nil), wash(f), sleep(f), plan ? nil : sweet(f), salty(f), warm(f), fresh(f), sun(f),
        ]
        return Array(rules.compactMap { $0 }.prefix(plan ? 2 : 4))
    }

    /// Seit Wochen viele Pickel oder stark rot: Da hilft Waschen allein nicht weiter
    private static func lastingTip(_ f: Facts) -> SkinTip? {
        func many(_ s: SkinScan) -> Bool { s.count(.pimple) >= Self.many }
        if lasting(f.d, f.today, days: 28, many) {
            return SkinTip(id: "doctor", title: "Zeig es einem Hautarzt", text: "Seit vier Wochen sind es meist fünf oder mehr Pickel. Dagegen kann er dir mehr geben als die Apotheke.", finding: "skin-guideline")
        }
        if lasting(f.d, f.today, days: 28, { $0.even && $0.tone == .strong }) {
            return SkinTip(id: "doctor", title: "Zeig es einem Hautarzt", text: "Seit vier Wochen ist deine Haut meist stark rot. Er findet am ehesten heraus, woran es liegt.")
        }
        guard lasting(f.d, f.today, days: 14, many) else { return nil }
        return SkinTip(id: "pharmacy", title: "Frag in der Apotheke", text: "Seit zwei Wochen sind es meist fünf oder mehr Pickel. Leitlinien empfehlen dafür Benzoylperoxid.", finding: "skin-guideline")
    }

    private static func new(_ f: Facts) -> SkinTip? {
        guard f.redder, let day = f.fresh else { return nil }
        return SkinTip(id: "new", title: "Lass das Neue weg", text: "Deine Haut ist deutlich röter als sonst, und \(ago(day, f.today)) kam etwas Neues dazu. Das zuerst weglassen.", finding: "skin-few")
    }

    /// Röter als sonst oder überhaupt stark rot: Der Reiniger trocknet aus, also nur einmal am Tag. Ein bisschen rot ist jede Haut.
    private static func red(_ f: Facts) -> SkinTip? {
        guard let p = f.photo, sore(f.d, f.today) else { return nil }
        let day = f.when.prefix(1).uppercased() + f.when.dropFirst(), spot = p.scan.reddest.map { ", vor allem \(the($0))" } ?? ""
        return SkinTip(id: "red", title: "Reiniger nur abends", text: "\(day) \(f.redder ? "röter als sonst" : "stark rot")\(spot). Morgens nur Wasser, dann Lotion auf leicht feuchte Haut.", finding: "skin-few")
    }

    private static func warm(_ f: Facts) -> SkinTip? {
        guard sore(f.d, f.today) else { return nil }
        return SkinTip(id: "warm", title: "Lauwarm statt heiß", text: "\(f.redder && f.fresh == nil ? "Heute nichts Neues auf die Haut. " : "")Heißes Wasser macht rote Haut noch röter, auch unter der Dusche.", finding: "skin-wash")
    }

    /// Mit Artikel: „die linke Wange“
    private static func the(_ z: SkinZone) -> String { (z == .chin ? "das " : "die ") + z.label }

    private static func picked(_ f: Facts) -> SkinTip? {
        guard f.habits.contains(.picked) else { return nil }
        return SkinTip(id: "picked", title: "Heute in Ruhe lassen", text: "Gestern hast du gedrückt. Hände weg und nur sanft waschen, dann heilt es schneller.")
    }

    private static func pimples(_ f: Facts) -> SkinTip? {
        guard f.pimples >= 3, !f.habits.contains(.picked) else { return nil }
        let much = f.more ? "Etwa \(f.pimples) Pickel, mehr als sonst." : "Etwa \(f.pimples) Pickel auf dem Foto von \(f.when)."
        return SkinTip(id: "pimples", title: "Nicht drücken", text: "\(much) Hände weg und sanft waschen, nicht schrubben.", finding: "skin-wash")
    }

    /// Nichts los: Dann ist der beste Tipp, nichts zu ändern
    private static func calm(_ f: Facts, _ fine: Bool) -> SkinTip? {
        guard fine, let p = f.photo, f.pimples < 3, !f.more, !f.redder, !p.scan.even || p.scan.tone < .strong, !f.habits.contains(.picked) else { return nil }
        let text: String
        switch f.pimples {
        case 0: text = f.known ? "Keine Pickel zu sehen und nicht röter als sonst. Mach genau so weiter." : "Auf dem Foto von \(f.when) sind keine Pickel zu sehen. Mach genau so weiter."
        case 1: text = "Nur etwa ein Pickel\(f.known ? " und nicht röter als sonst" : ""). Nicht drücken, sonst nichts ändern."
        default: text = "Nur etwa zwei Pickel\(f.known ? " und nicht röter als sonst" : ""). Nicht drücken, sonst nichts ändern."
        }
        return SkinTip(id: "calm", title: "Alles ruhig", text: text)
    }

    /// Fehlt der Haken fürs Waschen? Ob du es ohne Haken gemacht hast, weiß die App nicht. Deshalb steht das so da.
    private static func wash(_ f: Facts) -> SkinTip? {
        guard let c = f.d.care, c.from < f.today else { return nil }
        let eve = f.today - 1, then = f.d.checks[eve.iso]?.care ?? []
        let sweat = c.sweat.map { Day($0) }, open = c.sweat.map { ($0 > c.washed ?? .distantPast) } ?? false
        if sweat == f.today, open {
            return SkinTip(id: "wash", title: "Erst das Gesicht waschen", text: "Nach dem Training heute fehlt noch das Waschen. Lauwarm und kurz, dann eincremen.", finding: "skin-sweat")
        }
        // Heute schon gewaschen, dann ist gestern egal
        guard !Ascent.cared(f.d, f.today) else { return nil }
        let late = then.contains(.workout) || then.contains(.evening)
        let sport = sweat == eve ? open : f.d.sessions.contains { $0.day == eve && CarePlan.counts($0) }
        if sport, !late {
            return SkinTip(id: "wash", title: "Heute ans Waschen denken", text: "Gestern hast du trainiert, danach fehlt der Haken fürs Waschen. Lauwarm und kurz reicht.", finding: "skin-sweat")
        }
        if c.evening, !late {
            return SkinTip(id: "wash", title: "Heute Abend waschen", text: "Gestern Abend fehlt der Haken fürs Waschen. Einmal sanft mit lauwarmem Wasser reicht.", finding: "skin-wash")
        }
        guard then.isEmpty else { return nil }
        return SkinTip(id: "wash", title: "Heute ans Waschen denken", text: "Gestern fehlt der Haken bei der Pflege. Einmal sanft waschen und eincremen reicht.", finding: "skin-wash")
    }

    private static func sleep(_ f: Facts) -> SkinTip? {
        guard let h = f.d.health[f.today.iso]?.sleep, h < 7 else { return nil }
        let bed = Bedtime.text(Bedtime.plan(f.d, for: f.today + 1).bed)
        return SkinTip(id: "sleep", title: "Heute früher ins Bett", text: "Nur \(Num.hours(h))\(Num.gap)h geschlafen, das sieht man vor allem um die Augen. Heute um \(bed) ins Bett.", finding: "skin-sleep")
    }

    /// Ein lockerer Vorschlag, kein Verbot. Der Beleg ist dünn, das steht dabei.
    private static func sweet(_ f: Facts) -> SkinTip? {
        let days = (1...7).filter { habits(f.d, f.today - $0).contains(.sweet) }.count, title = "Heute lieber Wasser statt Cola"
        if f.habits.contains(.sweet), f.more {
            return SkinTip(id: "sweet", title: title, text: "Gestern war es viel Süßes, dazu mehr Pickel als sonst. Süßes zählt zu den gesicherten Auslösern.", finding: "skin-diet")
        }
        guard days >= 4, f.pimples >= 3 else { return nil }
        return SkinTip(id: "sweet", title: title, text: "An \(days) der letzten 7 Tage war es viel Süßes. Laut der deutschen Leitlinie ist das ein gesicherter Auslöser.", finding: "skin-diet")
    }

    private static func salty(_ f: Facts) -> SkinTip? {
        guard f.habits.contains(.salty), let c = f.d.care, c.puff != false, f.d.checks[f.today.iso]?.care?.contains(.morning) != true else { return nil }
        return SkinTip(id: "salty", title: "Heute Morgen kühlen", text: "Gestern war es spät und salzig, davon kann das Gesicht geschwollen sein. Kühlen hilft, aber nur kurz.", finding: "puff-massage")
    }

    private static func fresh(_ f: Facts) -> SkinTip? {
        guard !f.redder, let day = f.fresh else { return nil }
        let when = ago(day, f.today)
        return SkinTip(id: "fresh", title: "Eins nach dem anderen", text: "\(when.prefix(1).uppercased() + when.dropFirst()) kam etwas Neues auf die Haut. Warte zwei Wochen, bevor noch etwas dazukommt.", finding: "skin-few")
    }

    private static func sun(_ f: Facts) -> SkinTip? {
        guard let c = f.d.care, CarePlan.sunny(f.today), !c.items.contains(.sun) else { return nil }
        return SkinTip(id: "sun", title: "Sonnencreme fehlt noch", text: "Bis September braucht deine Haut Schutz. Hast du eine, schalte sie bei der Pflege ein.", finding: "skin-sun")
    }

    // MARK: Mitteilung am Morgen

    /// Ein kurzer Satz für die Mitteilung am Morgen. Sie steht auf dem Sperrbildschirm, deshalb nie „Pickel“ und nur, was von gestern oder heute ist.
    static func morning(_ d: AppData, _ today: Day) -> String? {
        let f = Facts(d, today, within: 1)
        if f.redder { return f.fresh == nil ? "Haut: heute früh nur Wasser und Lotion." : "Haut: heute früh nur Wasser und Lotion, ohne das Neue." }
        if f.habits.contains(.picked) { return "Haut: heute in Ruhe lassen." }
        if f.more { return f.habits.contains(.sweet) ? "Haut: heute lieber Wasser statt Cola." : "Haut: nur sanft waschen, Hände weg." }
        if f.habits.contains(.salty), let c = d.care, c.puff != false { return "Haut: heute kurz kühlen, gestern war es salzig." }
        return nil
    }

    // MARK: Was auffällt

    /// Womit verglichen wird und wie es dann dasteht
    private struct Question {
        var habit: SkinHabit
        var value: (SkinScan) -> Double
        /// Es geht um die Rötung
        var red = false
        /// Weniger Unterschied wäre auch dann nichts wert, wenn er sicher wäre
        var least: Double
        var text: (Double) -> String
    }

    private static let questions: [Question] = {
        func spots(_ s: SkinScan) -> Double { Double(s.count(.pimple)) }
        func more(_ v: Double) -> String { v < 1.5 ? "etwa einen Pickel mehr" : "etwa \(Int(v.rounded())) Pickel mehr" }
        return [
            Question(habit: .sweet, value: spots, least: 1) { "An Tagen nach viel Süßem hattest du \(more($0))." },
            Question(habit: .salty, value: spots, least: 1) { "Am Tag nach spätem, salzigem Essen hattest du \(more($0))." },
            Question(habit: .new, value: spots, least: 1) { "Am Tag nach etwas Neuem auf der Haut hattest du \(more($0))." },
            Question(habit: .new, value: \.red, red: true, least: 1) { _ in "Am Tag nach etwas Neuem auf der Haut war sie röter als sonst." },
        ]
    }()

    /// Was bei dir auffällt, sobald genug Tage da sind. Nur, wenn der Unterschied deutlich größer ist als Zufall.
    static func pattern(_ d: AppData, _ today: Day) -> String? {
        // Gefragt wird erst, seit du das erste Mal etwas angetippt hast. Kein Haken davor heißt nicht, dass nichts war.
        guard let first = d.checks.compactMap({ k, v in v.habits == nil ? nil : Day(iso: k) }).min() else { return nil }
        let l = SkinTrend.entries(d).filter { $0.day > first && $0.day <= today && today - $0.day < 120 }
        var best: (chance: Double, text: String)?
        for q in questions {
            // Bei schiefem Licht stimmt die Rötung nicht, die Pickel schon
            let l = q.red ? l.filter(\.scan.even) : l
            guard let r = Shuffle.test(l.map { (day: $0.day, value: q.value($0.scan), after: habits(d, $0.day - 1).contains(q.habit)) }),
                  r.more >= q.least, r.chance <= 0.01, r.chance < best?.chance ?? 1 else { continue }
            best = (r.chance, "\(q.text(r.more)) Gerechnet aus \(r.days) Tagen, es kann trotzdem Zufall sein.")
        }
        return best?.text
    }
}

/// Vertauschungstest: Wie oft käme so ein Unterschied heraus, wenn es gar keinen Zusammenhang gäbe?
enum Shuffle {
    struct Result: Equatable {
        /// So viel mehr war es an den Tagen danach
        var more: Double
        /// Anteil der Vertauschungen, bei denen es mindestens so viel war
        var chance: Double
        var days: Int
    }

    /// So viele Fotos braucht jede Seite
    static let least = 6
    private static let rounds = 1000, block = 5

    /// nil unter sechs Tagen auf einer der beiden Seiten
    static func test(_ all: [(day: Day, value: Double, after: Bool)]) -> Result? {
        // Verglichen wird jeder Tag mit den Tagen rundherum. Sonst sähe es nach Süßem aus, wenn die Haut nur insgesamt besser wird und die Ferien vorbei sind.
        let l = all.sorted { $0.day < $1.day }
        var rest: [Double] = [], mark: [Bool] = []
        for x in l {
            let near = l.filter { $0.day != x.day && abs($0.day - x.day) <= 7 }
            guard !near.isEmpty else { continue }
            rest.append(x.value - near.reduce(0) { $0 + $1.value } / Double(near.count))
            mark.append(x.after)
        }
        let yes = mark.filter { $0 }.count, no = mark.count - yes
        guard yes >= least, no >= least else { return nil }
        let sum = rest.reduce(0, +)
        func gap(_ m: [Bool]) -> Double {
            var s = 0.0
            for i in rest.indices where m[i] { s += rest[i] }
            return s / Double(yes) - (sum - s) / Double(no)
        }
        let more = gap(mark)
        guard more > 0 else { return Result(more: more, chance: 1, days: mark.count) }
        // Ein Pickel bleibt mehrere Tage, und Süßes gibt es oft mehrere Tage am Stück. Deshalb wandern ganze Stücke von fünf Tagen, nicht einzelne Tage.
        // Feste Startzahl, damit immer dasselbe herauskommt
        var g = Dice(), hits = 0
        for n in 1...rounds {
            var parts: [ArraySlice<Bool>] = [], a = 0, b = Int.random(in: 1...block, using: &g)
            while a < mark.count {
                parts.append(mark[a..<min(b, mark.count)])
                (a, b) = (b, b + block)
            }
            let m = Array(parts.shuffled(using: &g).joined()), turn = Int.random(in: 0..<m.count, using: &g)
            if gap(Array(m[turn...] + m[..<turn])) >= more - 1e-9 { hits += 1 }
            // Schon klar, dass es Zufall sein kann
            if hits > rounds / 20 { return Result(more: more, chance: Double(hits) / Double(n), days: mark.count) }
        }
        return Result(more: more, chance: Double(hits + 1) / Double(rounds + 1), days: mark.count)
    }

    private struct Dice: RandomNumberGenerator {
        var s: UInt64 = 2026
        mutating func next() -> UInt64 {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            let x = (s ^ (s >> 33)) &* 0xff51afd7ed558ccd
            return x ^ (x >> 29)
        }
    }
}
