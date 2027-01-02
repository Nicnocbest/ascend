import Foundation

/// Richtung im Raum
struct Vec: Codable, Equatable {
    var x = 0.0, y = 0.0, z = 0.0

    static func * (a: Vec, b: Vec) -> Double { a.x * b.x + a.y * b.y + a.z * b.z }
    static func + (a: Vec, b: Vec) -> Vec { Vec(x: a.x + b.x, y: a.y + b.y, z: a.z + b.z) }
    func times(_ k: Double) -> Vec { Vec(x: x * k, y: y * k, z: z * k) }
    func cross(_ b: Vec) -> Vec { Vec(x: y * b.z - z * b.y, y: z * b.x - x * b.z, z: x * b.y - y * b.x) }
    var length: Double { (self * self).squareRoot() }
    var unit: Vec { length > 1e-9 ? times(1 / length) : Vec(z: -1) }
}

/// Merkt sich, wohin die Schwerkraft zeigt, wenn du gerade sitzt, und in welche Richtung du krumm wirst.
/// So ist egal, wie die AirPods genau im Ohr stecken.
struct PostureFit: Codable, Equatable {
    var zero = Vec(z: -1)
    var axis = Vec(x: 1)
    /// So weit ging dein Kopf beim Krummsitzen nach vorn, in Grad
    var bent = 26.0
    /// Bei dir gemessen. Sonst gilt die übliche Richtung.
    var own = false

    /// Weniger Unterschied zwischen gerade und krumm sagt nichts
    static let least = 7.0

    init() {}

    init(straight: Vec, bent g: Vec) {
        zero = straight.unit
        let a = zero.cross(g.unit), w = asin(min(1, a.length)) * 180 / .pi
        if w >= Self.least {
            axis = a.unit
            bent = min(w, 55)
            own = true
        } else {
            // Die übliche Richtung, rechtwinklig zu deiner geraden Haltung
            let x = Vec(x: 1)
            axis = (x + zero.times(-(x * zero))).unit
        }
    }

    /// Neigung in Grad: nach vorn positiv, zur rechten Schulter positiv
    func angle(_ g: Vec) -> (front: Double, side: Double) {
        let ahead = axis.cross(zero)
        return (atan2(g * ahead, g * zero) * 180 / .pi, atan2(g * axis, g * zero) * 180 / .pi)
    }

    /// Ab so viel Grad zählt es als krumm
    func limit(_ s: PostureRules.Strict) -> Double { min(30, max(7, bent * 0.55 * s.factor)) }
}

/// Wann und wie gewarnt wird
struct PostureRules: Codable, Equatable {
    enum Strict: String, Codable, CaseIterable {
        case easy, normal, strict
        var label: String { self == .easy ? "Locker" : self == .normal ? "Normal" : "Streng" }
        var factor: Double { self == .easy ? 1.35 : self == .normal ? 1 : 0.7 }
    }

    var strict = Strict.normal
    /// So viele Sekunden darfst du krumm sitzen, bevor die Warnung kommt
    var delay = 5
    var sound = true
    var buzz = true
    /// Mitteilung, wenn Ascend gerade nicht offen ist
    var notice = true
    /// Kurzer Ton, wenn du dich wieder aufrichtest
    var praise = true
    /// Von allein messen, sobald die AirPods drin sind. nil heißt: ja
    var always: Bool? = nil

    static let delays = [3, 5, 10, 20, 30, 60]
}

/// Entscheidet Messung für Messung, ob du krumm sitzt und wann gewarnt wird.
/// Liegst du, zählt gar nichts: Auf dem Rücken wäre sonst alles gerade und auf der Seite alles krumm.
struct PostureGuard {
    enum State: Equatable { case good, bent, warned }
    enum Event: Equatable { case warn, again, back }

    var limit = 14.0
    var delay = 5.0
    /// Bleibst du krumm, kommt die Warnung nach dieser Zeit nochmal, danach nach der doppelten und so weiter. Alle paar Sekunden würde nur nerven.
    var gap = 30.0
    static let most = 300.0
    private(set) var state = State.good
    private(set) var angle = 0.0
    /// Du liegst
    private(set) var flat = false
    private var last: Double?
    private var since = 0.0
    private var warnedAt = 0.0
    /// So oft schon wiederholt, ohne dass du dich aufgerichtet hast
    private var again = 0

    init(limit: Double = 14, delay: Double = 5, gap: Double = 30) {
        self.limit = limit
        self.delay = delay
        self.gap = gap
    }

    /// Sekunden bis zur Warnung
    var left: Double { state == .bent ? max(0, delay - ((last ?? 0) - since)) : 0 }

    mutating func reset() { self = PostureGuard(limit: limit, delay: delay, gap: gap) }

    /// Zurück geht es auch hier erst ein Stück später, sonst springt es an der Grenze hin und her
    private func lies(_ front: Double, _ side: Double) -> Bool { front < (flat ? -35 : -40) || front > (flat ? 75 : 80) || abs(side) > (flat ? 40 : 45) }

    /// raw: Grad nach vorn, side: Grad zur Seite. seconds: so viel Zeit seit der letzten Messung zählt
    mutating func add(_ t: Double, _ raw: Double, _ side: Double = 0) -> (event: Event?, seconds: Double) {
        if lies(raw, side) {
            reset()
            flat = true
            return (nil, 0)
        }
        flat = false
        // Nach einem Aussetzer fängt die Zeit neu an
        guard let old = last, t > old, t - old < 2 else {
            last = t
            angle = raw
            if state == .bent { since = t }
            return (nil, 0)
        }
        let dt = t - old
        last = t
        angle += (raw - angle) * (1 - exp(-dt / 0.3))
        // Zurück geht es erst ein Stück unter der Grenze, sonst springt es dort hin und her
        let up = angle < limit * 0.75
        var event: Event?
        switch state {
        case .good:
            if angle > limit { state = .bent; since = t }
        case .bent:
            if up { state = .good } else if t - since >= delay { state = .warned; warnedAt = t; again = 0; event = .warn }
        case .warned:
            if up { state = .good; event = .back } else if t - warnedAt >= min(Self.most, gap * pow(2, Double(again))) { warnedAt = t; again += 1; event = .again }
        }
        return (event, dt)
    }
}

/// Was an einem Tag zusammenkam, alle Zeiten in Sekunden
struct PostureDay: Codable, Equatable {
    var good = 0.0
    var bent = 0.0
    var warnings = 0
    /// Am längsten am Stück gerade
    var best = 0.0
    /// Die drei Minuten Übungen gemacht
    var drill: Bool? = nil

    var total: Double { good + bent }
    var share: Double { total > 0 ? good / total : 0 }
    /// Abgerundet, damit bei 74,9 nicht schon 75 steht und der Plan trotzdem etwas dazulegt
    var percent: Int { Int((share * 100).rounded(.down)) }

    mutating func add(_ o: PostureDay) {
        good += o.good
        bent += o.bent
        warnings += o.warnings
        best = max(best, o.best)
        drill = o.drill ?? drill
    }
}

/// Wie gerade du sitzt. Gemessen wird nur, wie weit dein Kopf nach vorn kippt, den Rücken sehen die AirPods nicht.
enum Posture {
    /// Ab hier bleibt der Plan, wie er ist
    static let fine = 0.75
    /// Darunter kommen zwei Sätze dazu statt einem
    static let low = 0.6
    /// So viel muss in sieben Tagen gemessen sein, und an so vielen Tagen. Sonst wäre es nur Zufall.
    static let hour = 3600.0, days = 2
    /// Ein Tag zählt ab zehn Minuten
    static let counts = 600.0

    struct Week: Equatable {
        var sum = PostureDay()
        /// Tage, an denen genug gemessen wurde, um zu zählen
        var days = 0
        var enough: Bool { sum.total >= Posture.hour && days >= Posture.days }
    }

    static func day(_ d: AppData, _ day: Day) -> PostureDay { d.posture?[day.iso] ?? PostureDay() }

    /// Sieben Tage, der letzte zählt mit
    static func week(_ d: AppData, until last: Day) -> Week {
        var w = Week()
        for i in 0..<7 {
            let x = day(d, last - i)
            w.sum.add(x)
            if x.total >= counts { w.days += 1 }
        }
        return w
    }

    /// Trägt ein, was gerade gemessen wurde
    static func add(_ o: PostureDay, on day: Day, to d: inout AppData) {
        guard o != PostureDay() else { return }
        var all = d.posture ?? [:]
        all[day.iso, default: PostureDay()].add(o)
        d.posture = all
    }

    // MARK: Training

    static let rowing = ["row", "rowDB", "rowDad"]

    /// So viele Sätze Rudern mehr würden zu deiner Haltung passen
    static func wish(_ w: Week) -> Int {
        guard w.enough, w.sum.share < fine else { return 0 }
        return w.sum.share < low ? 2 : 1
    }

    /// Warum es trotz krummer Haltung nichts extra gibt
    enum Stop: Equatable { case ill, sore }

    static func stop(_ d: AppData, on day: Day) -> Stop? {
        if Sick.on(d, day, today: day) || Sick.back(d, day) || HealthBaseline.level(d, on: day) == .alert { return .ill }
        return Warmup.sore(d) ? .sore : nil
    }

    /// Was davon an diesem Tag geht. In der leichten Woche und an lockeren Tagen gibt es auch nichts extra, das regelt `Dosing`.
    static func rows(_ d: AppData, on day: Day) -> Int {
        let n = wish(week(d, until: day))
        guard n > 0, stop(d, on: day) == nil else { return 0 }
        return min(n, Block.busy(d) ? 1 : 2)
    }

    /// Steht im Training neben dem Rudern
    static func why(_ n: Int) -> String { "Wegen deiner Haltung: \(n) \(n == 1 ? "Satz" : "Sätze") Rudern extra" }

    /// Unter den sieben Tagen: was deine Haltung für den Plan heißt
    static func effect(_ d: AppData, on day: Day) -> String {
        let w = week(d, until: day)
        guard w.enough else {
            guard w.sum.total > 0 else { return "Ab einer Stunde an zwei Tagen richtet sich dein Rückentraining danach." }
            if w.sum.total >= hour { return "Miss noch an einem anderen Tag, dann richtet sich dein Rückentraining danach." }
            return "Noch \(time(hour - w.sum.total, up: true)) messen\(w.days < days ? ", an mindestens zwei Tagen" : ""), dann richtet sich dein Rückentraining danach."
        }
        let n = wish(w)
        if n == 0 { return "Ab 75\(Num.gap)% bleibt dein Trainingsplan, wie er ist." }
        switch stop(d, on: day) {
        case .ill: return "Beim Rudern kommt etwas dazu, sobald du wieder fit bist."
        case .sore: return "Beim Rudern kommt etwas dazu, sobald deine Schulter ruhig ist."
        case nil:
            let k = min(n, Block.busy(d) ? 1 : 2)
            return "Unter \(n == 1 ? 75 : 60)\(Num.gap)% \(k == 1 ? "kommt am Rückentag ein Satz" : "kommen am Rückentag bis zu zwei Sätze") Rudern dazu, außer in leichten Trainings."
        }
    }

    // MARK: Drei Minuten dagegen

    /// Ohne Geräte, geht auch bei Papa. Zusammen genau drei Minuten.
    static let drill: [Warmup.Step] = [Warmup.catCow, Warmup.wall, Warmup.squeeze, Warmup.rotate].map { var s = $0; s.seconds = 45; return s }

    /// Heute schon viel krumm gesessen und noch nichts dagegen gemacht
    static func advised(_ x: PostureDay) -> Bool { x.drill != true && x.bent >= 1200 && x.share < fine }

    // MARK: Worte

    /// "25 Minuten", "1 Stunde", "1 h 50 min"
    static func time(_ seconds: Double, up: Bool = false) -> String {
        let m = Int((max(0, seconds) / 60).rounded(up ? .up : .down))
        if m < 60 { return m == 1 ? "1\(Num.gap)Minute" : "\(m)\(Num.gap)Minuten" }
        return m % 60 == 0 ? "\(m / 60)\(Num.gap)\(m == 60 ? "Stunde" : "Stunden")" : "\(m / 60)\(Num.gap)h \(m % 60)\(Num.gap)min"
    }

    /// Kurz für große Ziffern: "0:25", "1:50"
    static func short(_ seconds: Double) -> String { Num.clock(Int(max(0, seconds) / 60)) }
}
