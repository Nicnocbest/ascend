import Foundation

/// Ein echter Berg. Jedes Level führt auf einen.
struct Peak: Equatable {
    var name: String
    /// Meter über dem Meer
    var height: Int
    /// "zum Brocken", "zur Zugspitze"
    var to: String

    init(_ name: String, _ height: Int, to: String? = nil) {
        self.name = name
        self.height = height
        self.to = to ?? "zum " + name
    }

    static let all = [
        Peak("Drachenfels", 321), Peak("Kahler Asten", 841, to: "zum Kahlen Asten"), Peak("Brocken", 1141), Peak("Feldberg", 1493), Peak("Watzmann", 2713),
        Peak("Zugspitze", 2962, to: "zur Zugspitze"), Peak("Großglockner", 3798), Peak("Matterhorn", 4478), Peak("Mont Blanc", 4810), Peak("Elbrus", 5642),
        Peak("Kilimandscharo", 5895), Peak("Denali", 6190), Peak("Aconcagua", 6961), Peak("K2", 8611), Peak("Mount Everest", 8849),
    ]
    static let top = all.map(\.height).max() ?? 1
}

/// Ein Level: das Stück vom letzten Gipfel zum nächsten
struct Leg: Equatable, Identifiable {
    /// Zählt ab 1. Wer noch keinen Berg geschafft hat, ist in Level 1.
    var number: Int
    /// Über dem Everest geht es wieder unten los, dann zum zweiten Mal
    var round: Int
    /// Der wievielte Berg der Runde, ab 0
    var index: Int
    /// Höhenmeter am Fuß und am Gipfel, über alle Runden gezählt
    var from: Int
    var to: Int

    var peak: Peak { Peak.all[index] }
    /// Kennung in `AppData.feats`
    var id: String { "berg-\(peak.height)" + (round > 1 ? "-\(round)" : "") }
    /// "Brocken", später "Brocken, zum 2. Mal"
    var name: String { peak.name + again }
    private var again: String { round > 1 ? ", zum \(round). Mal" : "" }
    /// "zum Brocken"
    var toward: String { peak.to + again }
    /// Unter dem Namen am Gipfel: "1141 m"
    var detail: String { Climb.text(peak.height) + again }

    init(_ number: Int) {
        let n = max(1, number) - 1, count = Peak.all.count
        self.number = n + 1
        round = n / count + 1
        index = n % count
        let below = (round - 1) * Peak.top
        from = below + (index == 0 ? 0 : Peak.all[index - 1].height)
        to = below + Peak.all[index].height
    }

    /// Wohin es mit so vielen Höhenmetern gerade geht. Genau auf dem Gipfel fängt schon das nächste Stück an.
    init(at meters: Int) {
        let m = max(0, meters), i = Peak.all.firstIndex { m % Peak.top < $0.height } ?? 0
        self.init(m / Peak.top * Peak.all.count + i + 1)
    }
}

/// Deine Höhenmeter. Nichts davon wird mitgezählt oder gespeichert, alles steht schon in deinen Daten: Löschst du etwas, stimmt es sofort wieder.
struct Climb: Equatable {
    /// Meter, eingestellt auf deine Zeit: Mit drei Vierteln von allem stehst du am 2. August 2027 auf dem Everest.
    static let training = 40, small = 4, full = 8
    /// Einmal je Training, egal bei wie vielen Übungen. Rekorde gibt es sonst so viele, dass nur noch sie zählen.
    static let record = 10

    struct Summit: Equatable, Identifiable {
        var leg: Leg
        var day: Day
        var id: String { leg.id }
    }

    let start: Day
    /// Höhenmeter je Tag, vom Starttag bis heute
    let days: [Int]
    let meters: Int
    /// Geschaffte Berge, der erste zuerst
    let summits: [Summit]
    /// Wohin es gerade geht
    let leg: Leg

    init(_ data: AppData, today: Day) {
        let book = Set(RecordBook(data.sessions).all.map(\.new.day)), trained = Set(data.sessions.map(\.day))
        let photos = Set(data.faces.filter { $0.angle == .front && $0.guided }.map(\.day)), first = data.startDay
        start = first
        // Davor gab es Ascend noch nicht. Alte Nächte aus der Fitbit bringen deshalb nichts.
        days = (0..<max(0, today - first + 1)).map { i in
            let day = first + i, key = day.iso, c = data.checks[key], p = data.posture?[key]
            var m = 0
            if trained.contains(day) { m += Self.training + (book.contains(day) ? Self.record : 0) }
            if photos.contains(day) { m += Self.small }
            if c?.creatine == true { m += Self.small }
            if c?.care?.isEmpty == false { m += Self.small }
            if let s = data.health[key]?.sleep, Nights.full(s) { m += Self.small }
            if let p, p.total >= Posture.counts, p.share >= Posture.fine { m += Self.small }
            if c?.star == true { m += Self.full }
            return m
        }
        var sum = 0, next = Leg(1), done: [Summit] = []
        for (i, m) in days.enumerated() {
            sum += m
            while sum >= next.to {
                done.append(Summit(leg: next, day: first + i))
                next = Leg(next.number + 1)
            }
        }
        (meters, summits, leg) = (sum, done, Leg(at: sum))
    }

    /// Bis zum nächsten Gipfel
    var left: Int { leg.to - meters }
    /// Wie weit du auf diesem Stück bist, 0…1
    var share: Double { min(1, max(0, Double(meters - leg.from) / Double(leg.to - leg.from))) }

    /// Höhenmeter der Woche ab diesem Montag
    func week(_ monday: Day) -> Int {
        days.indices.reduce(0) { $0 + ((start + $1).weekStart == monday ? days[$1] : 0) }
    }

    // MARK: Worte

    /// "120 m". Ab zehntausend mit schmaler Lücke, wie man es schreibt.
    static func text(_ m: Int) -> String { digits(m) + Num.gap + "m" }

    static func digits(_ m: Int) -> String {
        let s = String(abs(m)), cut = s.count - 3
        return (m < 0 ? "−" : "") + (s.count > 4 ? s.prefix(cut) + "\u{202F}" + s.suffix(3) : s)
    }

    /// Für Home: "Level 3, noch 120 m"
    var line: String { "Level \(leg.number), noch \(Self.text(left))" }
    /// "Noch 120 m bis zum Brocken"
    var goal: String { "Noch \(Self.text(left)) bis \(leg.toward)" }

    /// Was heute noch zu holen ist: alles, was auf Home offen ist. Ein Rekord lässt sich nicht versprechen.
    static func open(_ data: AppData, today: Day) -> Int {
        let c = data.checks[today.iso]
        var m = c?.star == true ? 0 : full
        if data.session(on: today) == nil, Planner.plan(data, on: today, today: today).focus != nil { m += training }
        if data.settings.dailyFace != false, !data.hasFace(on: today) { m += small }
        if c?.creatine != true { m += small }
        if Ascent.cares(data, today), !Ascent.cared(data, today) { m += small }
        return m
    }

    /// Wie du da hinkommst, in einem Satz
    func hint(_ data: AppData, today: Day) -> String {
        if Sick.on(data, today, today: today) { return "Der Berg läuft nicht weg. Werd erst mal gesund." }
        if left <= Self.open(data, today: today) { return "Machst du heute alles, bist du oben." }
        // Heute läuft noch und würde den Schnitt drücken
        let past = days.dropLast().suffix(14), pace = Double(past.reduce(0, +)) / Double(max(1, past.count))
        guard past.count >= 3, pace >= 5 else { return "Ein Training bringt dich \(Self.text(Self.training)) höher." }
        return "Wenn du so weitermachst, bist du in etwa \(Self.wait(Int((Double(left) / pace).rounded(.up)))) oben."
    }

    /// "drei Tagen", "zwei Wochen", "drei Monaten"
    private static func wait(_ days: Int) -> String {
        func many(_ n: Int, _ one: String, _ more: String) -> String { n == 1 ? one : Num.words(n).lowercased() + " " + more }
        if days <= 12 { return many(max(1, days), "einem Tag", "Tagen") }
        if days <= 60 { return many(Int((Double(days) / 7).rounded()), "einer Woche", "Wochen") }
        return many(Int((Double(days) / 30.4).rounded()), "einem Monat", "Monaten")
    }

    /// Nach dem Training: "+50 m, noch 120 m bis zum Gipfel". nil, wenn es nichts gab, etwa beim zweiten Training am selben Tag.
    static func gained(_ old: AppData, _ new: AppData, today: Day) -> String? {
        let a = Climb(old, today: today), b = Climb(new, today: today)
        guard b.meters > a.meters else { return nil }
        let plus = "+" + text(b.meters - a.meters)
        if b.summits.count > a.summits.count, let s = b.summits.last { return "\(plus), \(s.leg.peak.name) geschafft" }
        return "\(plus), noch \(text(b.left)) bis zum Gipfel"
    }
}

// MARK: Serien

/// Wie lange du am Stück dranbleibst, in Tagen oder in Wochen
struct Streak: Equatable {
    enum Mark: Equatable {
        case done
        /// Hat gefehlt oder du warst krank, die Serie läuft weiter
        case spared
        /// Fehlt oder kommt noch
        case open
    }

    private(set) var now = 0
    private(set) var best = 0
    /// Tage: die letzten sieben, in der ersten Woche ab dem Starttag. Wochen: die Trainings dieser Woche.
    private(set) var marks: [Mark] = []
    /// Wann eine Serie zum ersten Mal so lang war
    private(set) var reached: [Int: Day] = [:]
    /// Ab diesem Tag darf wieder einer fehlen. nil heißt: ab sofort
    private(set) var spare: Day?
    /// Heute oder diese Woche ist schon drin
    private(set) var full = false
    /// So viele Trainings fehlen diese Woche noch, und an so vielen Tagen geht noch eins
    private(set) var missing = 0
    private(set) var room = 0
    private(set) var sick = false

    private mutating func count(_ day: Day) {
        now += 1
        if now > best { reached[now] = day }
        best = max(best, now)
    }

    /// Tage, an denen alles drin war. Einer von sieben darf fehlen, kranke zählen nicht, und heute ist noch offen.
    static func days(_ data: AppData, today: Day) -> Streak {
        var s = Streak(), all: [Mark] = [], gap: Day?
        let start = data.startDay
        for day in (0..<max(0, today - start + 1)).map({ start + $0 }) {
            if data.checks[day.iso]?.star == true {
                s.count(day)
                s.full = day == today
                all.append(.done)
            } else if Sick.on(data, day, today: today) {
                s.sick = day == today
                all.append(.spared)
            } else if day == today {
                all.append(.open)
            } else if s.now > 0, gap.map({ day - $0 >= 7 }) ?? true {
                gap = day
                all.append(.spared)
            } else {
                // Gerissen. Die neue Serie bekommt auch wieder einen freien Tag.
                (s.now, gap) = (0, nil)
                all.append(.open)
            }
        }
        s.spare = gap.flatMap { today - $0 < 7 ? $0 + 7 : nil }
        s.marks = Array(all.suffix(7))
        while s.marks.count < 7 { s.marks.append(.open) }
        return s
    }

    /// Wochen, in denen alle geplanten Trainings drin waren. Ab vier geplanten darf eins fehlen. Kranke Wochen zählen nicht, die laufende zählt, sobald sie voll ist.
    static func weeks(_ data: AppData, today: Day) -> Streak {
        var s = Streak(), monday = data.startDay.weekStart
        while monday <= today {
            let week = Planner.days(data, from: monday, count: 7, today: today)
            // In der ersten Woche zählt erst, was ab dem Start geplant war
            let want = week.filter { data.week[$0.day.weekday].trains && $0.day >= data.startDay }.count, need = want > 3 ? want - 1 : want
            let done = week.filter(\.done), here = monday == today.weekStart, ill = week.contains { Sick.on(data, $0.day, today: today) }
            if need > 0, done.count >= need {
                s.count(done[need - 1].day)
                s.full = here
            } else if !here, !ill, want > 0, monday >= data.startDay {
                s.now = 0
            }
            if here {
                s.missing = max(0, need - done.count)
                s.room = week.filter { $0.day >= today && !$0.done }.count
                s.marks = (0..<max(want, done.count)).map { $0 < done.count ? .done : ill ? .spared : .open }
                s.sick = ill
            }
            monday = monday + 7
        }
        return s
    }

    // MARK: Worte

    /// Neben der Zahl: "beste Serie 12"
    var record: String { best > now ? "beste Serie \(best)" : now > 1 ? "deine beste bisher" : "" }

    /// Unter den Tagen
    func dayText(today: Day) -> String {
        if sick { return "Solange du krank bist, wartet deine Serie." }
        if best == 0 { return "Ist an einem Tag alles abgehakt, fängt deine Serie an. Ein Tag pro Woche darf fehlen." }
        if now == 0 { return "Neue Serie, heute ist Tag 1." + (best > 1 ? " Deine beste ging \(best) Tage." : "") }
        if now == 1, best > 1, full { return "Neue Serie, heute ist Tag 1." }
        if let spare { return "Ein Tag hat gefehlt, das ist okay. Ab \(spare - today == 1 ? "morgen" : spare.longName) darf wieder einer fehlen." }
        return full ? "Heute ist alles drin." : "Ein Tag pro Woche darf fehlen."
    }

    /// Unter den Wochen
    var weekText: String {
        if full { return "Diese Woche zählt schon." }
        if sick { return "Kranke Wochen zählen nicht, deine Serie wartet." }
        if missing == 0 { return "Diese Woche ist kein Training geplant." }
        if missing > room { return "Am Montag geht es mit einer neuen Woche weiter." }
        return "Noch \(missing == 1 ? "ein Training" : "\(Num.words(missing).lowercased()) Trainings"), dann zählt diese Woche."
    }
}

// MARK: Kraft

/// Wie viel stärker du geworden bist. Verglichen wird nur mit deinem eigenen ersten Mal.
struct Power: Equatable {
    enum Rank: Int, CaseIterable {
        case start, iron, bronze, silver, gold, platinum, diamond, titan

        var label: String {
            switch self {
            case .start: return "Start"
            case .iron: return "Eisen"
            case .bronze: return "Bronze"
            case .silver: return "Silber"
            case .gold: return "Gold"
            case .platinum: return "Platin"
            case .diamond: return "Diamant"
            case .titan: return "Titan"
            }
        }
        /// Ab so viel Prozent mehr
        var from: Double { [0, 5, 10, 20, 35, 50, 75, 100][rawValue] }
        var next: Rank? { Rank(rawValue: rawValue + 1) }
    }

    struct Jump: Equatable, Identifiable {
        var name: String
        var percent: Double
        var id: String { name }
    }

    /// So viele Übungen zählen. Mit dem Schnitt über alle würde der Rang fallen, sobald du etwas Neues ausprobierst.
    static let counted = 5

    /// Schnitt deiner fünf größten Sprünge, in Prozent. Wird mit neuen Trainings nie kleiner.
    let gain: Double
    /// Alle Übungen, die besser geworden sind, der größte Sprung zuerst
    let jumps: [Jump]

    init(_ data: AppData) {
        jumps = Library.all.compactMap { e -> Jump? in
            let v = Strength.series(data, e.id).map(\.value)
            // Das beste statt des letzten Mals, ein schwacher Tag nimmt dir nichts weg
            guard v.count > 1, let a = v.first, a > 0, let top = v.max(), top > a * 1.005 else { return nil }
            return Jump(name: e.name, percent: (top / a - 1) * 100)
        }
        .sorted { ($1.percent, $0.name) < ($0.percent, $1.name) }
        gain = jumps.prefix(Self.counted).reduce(0) { $0 + $1.percent } / Double(Self.counted)
    }

    /// Gerundet wie angezeigt. Sonst stünde da 10 %, und der Rang für 10 % fehlt noch.
    private var shown: Double { gain.rounded() }
    var rank: Rank { Rank.allCases.last { shown >= $0.from } ?? .start }

    /// Wie weit es bis zum nächsten Rang ist, 0…1
    var share: Double {
        guard let next = rank.next else { return 1 }
        return min(1, max(0, (gain - rank.from) / (next.from - rank.from)))
    }

    /// Unter dem Maßband, links und rechts: "10 %" und "Silber ab 20 %"
    var marks: (low: String, high: String) {
        guard let next = rank.next else { return (Num.with(rank.from, "%"), "höchster Rang") }
        return (Num.with(rank.from, "%"), "\(next.label) ab \(Num.with(next.from, "%"))")
    }

    var text: String {
        if gain <= 0 { return "Nach dem zweiten Training mit einer Übung siehst du hier, wie viel stärker du geworden bist." }
        return "So viel stärker sind deine fünf besten Übungen im Schnitt als beim ersten Mal."
    }
}

// MARK: Abzeichen

/// Eine Münze für etwas, das du geschafft hast
struct Medal: Equatable, Identifiable {
    enum Kind: String, CaseIterable, Identifiable {
        case training, record, days, weeks, photo, night, care, creatine, once
        var id: String { rawValue }

        /// Vorne in der Reihe
        var label: String {
            switch self {
            case .training: return "Trainings"
            case .record: return "Rekorde"
            case .days: return "Tage am Stück"
            case .weeks: return "Wochen am Stück"
            case .photo: return "Fotos"
            case .night: return "Volle Nächte"
            case .care: return "Pflege"
            case .creatine: return "Kreatin"
            case .once: return "Einmalig"
            }
        }

        /// Ab wie vielen es eine Münze gibt
        var steps: [Int] {
            switch self {
            case .training: return [1, 10, 25, 50, 100]
            case .record: return [1, 50, 200]
            case .days: return [3, 7, 14, 30, 60]
            case .weeks: return [4, 12, 24]
            case .photo: return [7, 50, 200]
            case .night: return [7, 30]
            case .care: return [14, 60]
            case .creatine: return [30, 100]
            case .once: return []
            }
        }
    }

    /// Kennung in `AppData.feats`
    var id: String
    var kind: Kind
    /// Steht auf der Münze
    var face: String
    var title: String
    /// Ein Satz, wenn sie geschafft ist
    var text: String
    /// Ein Satz, solange noch etwas fehlt
    var open: String
    /// "7 von 10"
    var state: String
    /// Wie viel davon schon da ist, 0…1
    var share: Double
    /// An diesem Tag war es geschafft
    var day: Day?

    var done: Bool { day != nil }

    static func all(_ data: AppData, today: Day, days: Streak, weeks: Streak) -> [Medal] {
        let start = data.startDay, checks = data.checks.compactMap { k, v in Day(iso: k).map { (day: $0, value: v) } }.filter { $0.day >= start }
        let dates: [Kind: [Day]] = [
            .training: data.sessions.map(\.day), .record: RecordBook(data.sessions).all.map(\.new.day),
            .photo: Array(Set(data.faces.filter { $0.angle == .front && $0.guided }.map(\.day))),
            .night: data.healthDays.filter { $0.day >= start && $0.value.sleep.map(Nights.full) == true }.map(\.day),
            .care: checks.filter { $0.value.care?.isEmpty == false }.map(\.day), .creatine: checks.filter(\.value.creatine).map(\.day),
        ]
        var out: [Medal] = []
        for kind in Kind.allCases {
            let list = (dates[kind] ?? []).sorted(), run = kind == .days ? days : weeks
            for n in kind.steps {
                let serial = kind == .days || kind == .weeks
                // Eine gerissene Serie fängt auch hier wieder an
                let have = serial ? run.now : list.count, day = serial ? run.reached[n] : have >= n ? list[n - 1] : nil
                out.append(Medal(id: "\(kind.rawValue)-\(n)", kind: kind, face: "\(n)", title: title(kind, n), text: text(kind, n), open: missing(kind, n - have),
                                 state: "\(min(have, n)) von \(n)", share: min(1, Double(have) / Double(n)), day: day))
            }
        }
        return out + once(data, today)
    }

    /// "Erstes Training", "10 Trainings"
    private static func title(_ k: Kind, _ n: Int) -> String {
        switch k {
        case .training: return n == 1 ? "Erstes Training" : "\(n) Trainings"
        case .record: return n == 1 ? "Erster Rekord" : "\(n) Rekorde"
        case .days: return "\(n) Tage am Stück"
        case .weeks: return "\(n) Wochen am Stück"
        case .photo: return "\(n) Fotos"
        case .night: return "\(n) volle Nächte"
        case .care: return "\(n) Tage Pflege"
        case .creatine: return "\(n) Tage Kreatin"
        case .once: return ""
        }
    }

    private static func text(_ k: Kind, _ n: Int) -> String {
        switch k {
        case .training: return n == 1 ? "Der Anfang ist gemacht." : n < 50 ? "\(n)-mal angefangen und durchgezogen." : "\(n)-mal gemacht statt verschoben."
        case .record: return n == 1 ? "Bei einer Übung mehr geschafft als je zuvor." : "\(n)-mal mehr geschafft als je zuvor."
        case .days: return n == 7 ? "Eine ganze Woche war alles drin." : n == 30 ? "Einen ganzen Monat war alles drin." : "An \(n) Tagen am Stück war alles drin."
        case .weeks: return "In \(n) Wochen am Stück hast du dein Training geschafft."
        case .photo: return n == 7 ? "Genug für einen kurzen Zeitraffer." : "Im Zeitraffer sind das \(n) Tage von dir."
        case .night: return "\(n)-mal mindestens acht Stunden geschlafen."
        case .care: return "An \(n) Tagen hast du dich um deine Haut gekümmert."
        case .creatine: return "An \(n) Tagen hast du daran gedacht."
        case .once: return ""
        }
    }

    /// Was noch fehlt
    private static func missing(_ k: Kind, _ n: Int) -> String {
        func some(_ one: String, _ more: String) -> String { "Noch " + (n == 1 ? one : "\(n) \(more)") }
        switch k {
        case .training: return some("ein Training.", "Trainings.")
        case .record: return some("ein Rekord.", "Rekorde.")
        case .days: return some("ein Tag, an dem alles drin ist.", "Tage, an denen alles drin ist.")
        case .weeks: return some("eine Woche mit allen Trainings.", "Wochen mit allen Trainings.")
        case .photo: return some("ein Foto von vorne.", "Fotos von vorne.")
        case .night: return some("eine Nacht mit acht Stunden.", "Nächte mit acht Stunden.")
        case .care: return some("ein Tag mit Pflege.", "Tage mit Pflege.")
        case .creatine: return some("ein Tag mit Kreatin.", "Tage mit Kreatin.")
        case .once: return ""
        }
    }

    /// Zehn Stunden gerade, am 1. Januar trainiert, Haarziel erreicht
    private static func once(_ data: AppData, _ today: Day) -> [Medal] {
        let goal = 10 * 3600.0
        var good = 0.0, upright: Day?
        for (key, p) in (data.posture ?? [:]).sorted(by: { $0.key < $1.key }) {
            good += p.good
            if good >= goal, upright == nil { upright = Day(iso: key) }
        }
        let newYear = data.sessions.map(\.day).filter { $0.ymd.m == 1 && $0.ymd.d == 1 }.min()
        let next = today.ymd.m == 1 && today.ymd.d == 1 ? today : Day(today.ymd.y + 1, 1, 1), wait = next - today
        let cut = data.settings.modDone, plan = data.settings.hairGoal
        return [
            Medal(id: "gerade-10", kind: .once, face: "10\(Num.gap)h", title: "10 Stunden gerade", text: "So lange hast du mit den AirPods gerade gesessen.",
                  open: "Noch \(Posture.time(goal - good, up: true)) gerade sitzen, mit den AirPods gemessen.", state: "\(Int(min(good, goal) / 3600)) von 10 h", share: min(1, good / goal), day: upright),
            Medal(id: "neujahr", kind: .once, face: "1.1.", title: "Neujahr", text: "Am 1. Januar trainiert, gleich am ersten Tag.",
                  open: wait == 0 ? "Heute trainieren, dann hast du sie." : "Am 1. Januar trainieren.\(wait == 1 ? " Das ist morgen." : wait <= 60 ? " Das ist in \(wait) Tagen." : "")", state: "noch offen", share: 0, day: newYear),
            Medal(id: "modcut", kind: .once, face: "Haar", title: ModCut.lines, text: "Lang genug gewachsen und dann geschnitten.",
                  open: plan > today ? "Kommt nach dem Schnitt, geplant am \(plan.dayMonth)." : "Kommt, sobald er geschnitten ist.", state: "noch offen", share: 0, day: cut),
        ]
    }
}

// MARK: Alles zusammen

/// Alles auf einmal ausgerechnet, für die Seite und zum Feiern
struct Level: Equatable {
    let climb: Climb
    let days: Streak
    let weeks: Streak
    let power: Power
    let medals: [Medal]

    init(_ data: AppData, today: Day) {
        climb = Climb(data, today: today)
        days = Streak.days(data, today: today)
        weeks = Streak.weeks(data, today: today)
        power = Power(data)
        medals = Medal.all(data, today: today, days: days, weeks: weeks)
    }

    var won: Int { medals.filter(\.done).count }

    /// Wofür es Höhenmeter gibt
    static let rules = [
        "Training \(Climb.text(Climb.training)), mit einem neuen Rekord \(Climb.text(Climb.training + Climb.record)).",
        "Foto, Kreatin, Pflege, acht Stunden Schlaf und gerades Sitzen je \(Climb.text(Climb.small)).",
        "Ist an einem Tag alles abgehakt, noch mal \(Climb.text(Climb.full)).",
    ]
}

/// Neue Berge und Abzeichen, die du noch nicht gesehen hast
struct Feast: Equatable, Identifiable {
    var summits: [Climb.Summit]
    var medals: [Medal]
    /// Zum ersten Mal nachgesehen: Dann kommt alles von früher zusammen
    var early: Bool
    /// Was als Nächstes kommt
    var ahead: String

    var ids: [String] { summits.map(\.id) + medals.map(\.id) }
    var id: String { ids.joined(separator: " ") }

    /// Groß gezeigt wird der höchste neue Berg. Ist keiner dabei, das neueste Abzeichen.
    var summit: Climb.Summit? { summits.last }
    var medal: Medal? { summits.isEmpty ? medals.last { $0.day == medals.compactMap(\.day).max() } : nil }
    var rest: [Medal] { medals.filter { $0.id != medal?.id } }

    /// nil heißt: nichts Neues
    init?(_ data: AppData, _ level: Level) {
        let known = Set(data.feats ?? [])
        summits = level.climb.summits.filter { !known.contains($0.id) }
        medals = level.medals.filter { $0.done && !known.contains($0.id) }
        early = data.feats == nil
        ahead = level.climb.goal + "."
        if summits.isEmpty && medals.isEmpty { return nil }
        if let m = medal, let next = level.medals.first(where: { $0.kind == m.kind && m.kind != .once && !$0.done }) { ahead = "Als Nächstes: \(next.title)." }
    }

    /// Über dem Namen
    var when: String {
        if early, ids.count > 1 { return "Das hast du schon geschafft" }
        return (summit?.day ?? medal?.day).map { "Geschafft am \($0.dayMonth)" } ?? ""
    }

    /// "Davor Drachenfels und Kahler Asten"
    var below: String {
        let names = summits.dropLast().map(\.leg.peak.name)
        guard let last = names.last else { return "" }
        return "Davor " + (names.count > 1 ? names.dropLast().joined(separator: ", ") + " und " + last : last) + "."
    }

    /// Gesehen. Danach kommt es nie wieder, auch nicht nach Löschen und neu Schaffen.
    static func seen(_ f: Feast?, in data: inout AppData) {
        let old = data.feats ?? []
        data.feats = old + (f?.ids ?? []).filter { !old.contains($0) }
    }
}
