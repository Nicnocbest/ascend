import Foundation

/// Was gescannt werden soll
enum ScanGoal: Equatable {
    case pants
    /// nil heißt: irgendein Strichcode
    case code(String?)
}

/// Was beim Scannen passiert, ohne Kamera und ohne Oberfläche. Alle Zeiten sind Sekunden auf einer Uhr, die nur vorwärts läuft.
struct ScanFlow {
    /// Warum gerade nichts zu sehen ist
    enum Trouble: CaseIterable { case denied, broken, taken, hot }

    /// Gefunden. Beim Strichcode steht drin, welcher es war.
    struct Hit: Equatable { var code: String? = nil }

    /// Alles, was davon zu sehen ist
    struct Look: Equatable {
        /// So voll ist der Rahmen, 0 bis 1
        var sure = 0.0
        /// Es kommen Bilder
        var live = false
        var trouble: Trouble? = nil
        /// Taschenlampe. nil heißt: Es gibt keine
        var torch: Bool? = nil
        var dark = false
        /// Eben kam ein anderer Strichcode
        var wrong = false
        /// Es dauert schon länger, dann hilft ein Tipp
        var late = false
        /// Die Kamera geht schon länger nicht, dann muss es auch ohne sie weitergehen
        var stuck = false
        /// Zählt hoch, solange du dabei bist, höchstens alle paar Sekunden
        var pulse = 0
        var hit: Hit? = nil
    }

    let goal: ScanGoal
    private(set) var now = Look()

    private var hose = PantsWatch()
    private var reader: CodeWatch
    private var hand = HandWatch()
    // Sekunden: gesucht, in diesem Schritt, ohne Kamera, im Dunkeln
    private var seeking = 0.0, up = 0.0, waiting = 0.0, gloom = 0.0
    // Zeitpunkte
    private var ticked: Double?, seen: Double?
    private var stayed = -Double.infinity, missed = -Double.infinity

    /// Danach kommt ein Tipp. Ins Bad musst du erst noch gehen.
    static func patience(_ g: ScanGoal) -> Double { g == .pants ? 20 : 35 }
    /// So lange geht es ohne Kamera nicht weiter. Sonst wäre das Verbieten der bequemste Weg.
    static let fallback = 20.0
    /// Nach der Hose darf das iPhone so lange liegen, bis du sie anhast
    static let dressing = 20.0
    private static let beat = 4.0
    private static let dusk = 1.5

    init(_ goal: ScanGoal) {
        self.goal = goal
        if case let .code(want) = goal { reader = CodeWatch(want: want) } else { reader = CodeWatch() }
    }

    // MARK: Was die Kamera meldet

    /// Ab jetzt kommen Bilder. torch: Hat sie eine Taschenlampe?
    mutating func open(torch: Bool) {
        guard now.hit == nil else { return }
        (now.live, now.trouble) = (true, nil)
        now.torch = torch ? now.torch ?? false : nil
    }

    mutating func fail(_ t: Trouble) {
        guard now.hit == nil else { return }
        (now.live, now.trouble, now.sure, now.dark) = (false, t, 0, false)
        hose = PantsWatch()
    }

    /// Was die Taschenlampe wirklich macht
    mutating func shine(_ on: Bool) {
        guard now.hit == nil else { return }
        now.torch = on
        if on { now.dark = false }
    }

    /// Ein Bild: wie hell (0 bis 255) und wie sehr es nach Hose aussieht. Über 0 heißt Hose, nil heißt: nicht geprüft
    mutating func look(light l: Double, score: Double?, at t: Double) {
        guard now.hit == nil, now.trouble == nil else { return }
        // Zu dunkel erst, wenn es eine Weile so ist, denn am Anfang stellt sich die Kamera noch ein. Und an der Grenze soll es nicht flackern.
        let dt = min(0.3, max(0, t - (seen ?? t)))
        seen = t
        gloom = min(Self.dusk, max(0, gloom + (l < ScanFrame.dim + (now.dark ? 8 : 0) ? dt : -2 * dt)))
        now.dark = now.torch == false && (now.dark ? gloom > 0 : gloom >= Self.dusk)
        guard goal == .pants, let score else { return }
        let done = hose.add(score, at: t)
        now.sure = hose.sure
        // Ein einzelner Treffer heißt nicht, dass du dabei bist. Den gibt es auch auf der Bettdecke.
        if now.sure > 0.4 { stay(t) }
        if done { finish(Hit()) }
    }

    /// Diese Strichcodes sind gerade zu lesen, der wichtigste zuerst
    mutating func read(_ all: [String], at t: Double) {
        guard now.hit == nil, now.trouble == nil, case let .code(want) = goal, let c = reader.add(all, at: t) else { return }
        stay(t)
        if let want, !BarCode.same(want, c) { (now.wrong, missed) = (true, t) } else { finish(Hit(code: c)) }
    }

    /// Mehrmals pro Sekunde. down: wohin die Schwerkraft zeigt
    mutating func tick(down: Vec?, at t: Double) {
        let dt = min(0.5, max(0, t - (ticked ?? t)))
        ticked = t
        if let down, hand.add(down, at: t) { stay(t) }
        guard now.hit == nil else { return }
        up += dt
        if goal != .pants, up < Self.dressing { stay(t) }
        if now.wrong, t - missed > 2.5 { now.wrong = false }
        if now.trouble == nil {
            waiting = 0
            if now.live { seeking += dt }
        } else {
            waiting += dt
        }
        now.late = seeking > Self.patience(goal)
        now.stuck = waiting > Self.fallback
    }

    /// Ascend ist nicht mehr vorn. Was schon gefunden ist, bleibt stehen.
    mutating func pause() {
        (ticked, seen, waiting, gloom, hand, hose) = (nil, nil, 0, 0, HandWatch(), PantsWatch())
        guard now.hit == nil else { return }
        now = Look(late: now.late, pulse: now.pulse)
    }

    mutating func finish(_ h: Hit) {
        now = Look(sure: 1, live: now.live, pulse: now.pulse, hit: h)
    }

    private mutating func stay(_ t: Double) {
        guard t - stayed > Self.beat else { return }
        stayed = t
        now.pulse += 1
    }

    /// Nur für die Bilder
    mutating func pose(_ change: (inout Look) -> Void) { change(&now) }
}

// MARK: Worte

extension ScanFlow {
    /// Überschrift und ein Satz darunter. setup: abends in Ruhe zum Merken, nicht morgens beim Wecker
    func words(setup: Bool = false) -> (title: String, note: String?) {
        if now.hit != nil {
            if setup { return ("Gemerkt", "Morgens zählt nur dieser.") }
            return goal == .pants ? ("Da ist sie", "Zieh sie gleich an.") : ("Passt", nil)
        }
        if let t = now.trouble { return Self.words(t, setup) }
        if now.wrong { return ("Das ist ein anderer", "Gesucht ist der Strichcode von deinem Reiniger.") }
        let title = setup ? "Scann den Strichcode" : goal == .pants ? "Scann deine Hose" : "Ab ins Bad"
        return (title, now.dark ? Self.dim : now.late ? Self.help(goal) : Self.task(goal, setup))
    }

    /// Der längste Satz, der hier üblicherweise steht. So viel Platz bleibt frei, damit das Bild nicht springt.
    static func longest(_ g: ScanGoal, setup: Bool = false) -> String {
        let task = task(g, setup)
        return [task, help(g), dim].max { $0.count < $1.count } ?? task
    }

    private static let dim = "Es ist zu dunkel. Unten rechts ist die Taschenlampe."

    private static func task(_ g: ScanGoal, _ setup: Bool) -> String {
        if setup { return "Meistens ist er hinten auf der Flasche." }
        switch g {
        case .pants: return "Am besten ziehst du sie danach gleich an."
        case .code(nil): return "Scann den Strichcode von deinem Reiniger. Der erste, den du scannst, zählt."
        case .code: return "Scann den Strichcode von deinem Reiniger."
        }
    }

    private static func help(_ g: ScanGoal) -> String {
        g == .pants ? "Nimm sie ganz ins Bild. Mit mehr Licht geht es leichter." : "Geh etwas weiter weg, bis die Striche scharf sind."
    }

    private static func words(_ t: Trouble, _ setup: Bool) -> (title: String, note: String?) {
        switch t {
        case .denied: return ("Ascend darf die Kamera nicht nutzen", "Erlaub sie in den Einstellungen, dann geht es hier weiter.")
        case .taken: return ("Die Kamera ist gerade belegt", "Beende den Anruf oder die andere App, dann geht es weiter.")
        case .hot: return ("Dein iPhone ist zu warm", "Warte einen Moment, dann geht es weiter.")
        case .broken: return ("Die Kamera geht gerade nicht", setup ? "Schließ das hier und versuch es nochmal." : "Warte einen Moment, dann geht es auch ohne sie.")
        }
    }
}
