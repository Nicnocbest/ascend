import Foundation

/// Im Training ohne die Hände: was sie fragt, wann, und was ein Nicken gerade heißt.
/// Kennt weder Ton noch AirPods noch Oberfläche, damit sich jeder Fall testen lässt. Alle Zeiten in Sekunden, die Uhr ist egal.
@MainActor
struct NodFlow {
    /// Der Satz, der gerade dran ist
    struct Job: Equatable {
        var reps: Int
        /// So viele, wie sauber gehen
        var open = false
        var hold = false
        /// Im Liegen oder im Stütz. Danach stehst du auf, und das merken die AirPods.
        var floor = false
        /// So lange dauert er ungefähr, mit Hinlegen und Aufnehmen
        var seconds = 30.0
    }

    struct Ask: Equatable {
        enum Kind: Equatable {
            /// Geschafft?
            case done
            /// Offener Satz: Jedes Nicken ist eine mehr
            case more
            /// Pause abkürzen?
            case go
        }

        var kind: Kind
        var count: Int
    }

    enum Out: Equatable {
        case say(String)
        /// So viele eintragen
        case log(Int)
        /// Halteübung läuft ab jetzt
        case hold
        /// Pause vorbei
        case go
    }

    private enum Stage: Equatable {
        case off, work, rest(Double)
        /// Vor einer Halteübung
        case ready
        /// Gleich geht sie los
        case count(Double)
    }

    /// So lange wartet sie auf eine Antwort, wenn sie ausgeredet hat
    var patience = 5.0
    /// Im Simulator dauert ein Satz nicht so lange
    var pace = 1.0
    /// Vorher war es kein Satz
    static let least = 6.0
    /// Nach dem Hinweis fragt sie von allein höchstens noch einmal, frühestens dann
    static let again = 22.0

    private(set) var ask: Ask?
    private(set) var reader: NodReader
    private var job = Job(reps: 0)
    private var stage = Stage.off
    private var since = 0.0
    /// So oft hat sie in diesem Satz schon ohne Antwort gefragt
    private var unheard = 0
    private var next = 0.0
    /// „Nick einfach, wenn du fertig bist“ kommt nur einmal im Training
    private var hinted = false
    /// Lange genug gelegen, dass es der Satz gewesen sein kann
    private var lay = false
    /// Ab hier zählt eine Antwort, und bis hier wird gewartet
    private var from = 0.0, until = Double.infinity
    /// Das Nicken von eben hat schon geantwortet, der Rest davon zählt nicht mehr
    private var spent = false
    /// Seit wann ein Ja da ist. Es gilt erst, wenn der Kopf kurz still hält. Wer zur Musik wippt, tut das nicht.
    private var nodded: Double?
    /// Zeit der letzten Messung, in der Uhr der AirPods
    private var clock = 0.0
    /// Die Stimme spricht gerade, oder seit wann sie still ist
    private var talks: Double?, quiet = -Double.infinity

    init(_ fit: PostureFit? = nil) { reader = NodReader(fit) }

    // MARK: Was im Training passiert

    /// Ein Satz fängt an
    mutating func begin(_ j: Job, _ now: Double) -> [Out] {
        clear(now)
        job = j
        (unheard, next, lay) = (0, 0, false)
        stage = j.hold ? .ready : .work
        return j.hold ? [.say(Coach.ready)] : []
    }

    /// Die Pause läuft bis dahin
    mutating func rest(until end: Double, _ now: Double) {
        clear(now)
        unheard = 0
        stage = .rest(end)
    }

    /// Es gibt gerade nichts zu fragen
    mutating func stop(_ now: Double) {
        clear(now)
        stage = .off
    }

    /// Am Bildschirm verstellt. Das gilt sofort.
    mutating func set(count n: Int) {
        if ask != nil { ask?.count = n }
        job.reps = n
    }

    private mutating func clear(_ now: Double) {
        ask = nil
        nodded = nil
        since = now
        spent = true
    }

    /// Fängt sie an zu reden oder ist sie fertig? Was du währenddessen machst, zählt nur bei ihrer eigenen Frage.
    mutating func voice(_ on: Bool, _ now: Double) {
        if on { if talks == nil { talks = now } } else {
            talks = nil
            quiet = now
            if ask != nil { until = now + (ask?.kind == .done ? patience : patience - 1) }
        }
    }

    // MARK: Bewegung und Zeit

    mutating func add(_ s: HeadSample, _ now: Double) -> [Out] {
        clock = s.t
        var out: [Out] = []
        for m in reader.add(s) { out += hear(m, now) }
        if reader.lying(clock) > 4 { lay = true }
        return out + tick(now, moving: true)
    }

    /// Auch ohne neue Messung aufrufen, sonst bleibt eine Frage offen stehen, wenn die AirPods weg sind
    mutating func tick(_ now: Double) -> [Out] { tick(now, moving: false) }

    private mutating func hear(_ m: NodReader.Move, _ now: Double) -> [Out] {
        switch m {
        case let .nod(n, ago):
            if n == 1 { spent = false }
            guard !spent, open(now - ago) else { return [] }
            guard let a = ask else {
                // Im Stütz gleich beim ersten, da nickt niemand aus Versehen
                return stage == .ready && reader.lying(clock) > 1 ? start(now) : []
            }
            if a.kind == .more {
                ask?.count += 1
                until = now + patience
            } else if n < 4 {
                nodded = now
            } else {
                (nodded, spent) = (nil, true)
            }
            return []
        case let .nodded(n, ago):
            defer { spent = false }
            guard !spent, open(now - ago) else { return [] }
            if let a = ask { return a.kind == .more ? put(a, Coach.more(a.count), now) : [] }
            switch stage {
            // Zweimal heißt immer fertig. Einmal reicht, wenn es ohnehin bald so weit ist oder sie schon gefragt hat.
            case .work where (2...3).contains(n) || n == 1 && !reader.flat && (unheard > 0 || now - since > job.seconds * 0.6): return done(now)
            case .ready where n <= 3: return start(now)
            case let .rest(end) where (2...3).contains(n) && end - now > 6 && unheard == 0: return put(Ask(kind: .go, count: 0), Coach.onward, now)
            default: return []
            }
        case let .shake(ago):
            nodded = nil
            // Auch mitten ins Zählen hinein
            if case .count = stage {
                stage = .ready
                return [.say(Coach.okay)]
            }
            guard let a = ask, open(now - ago) else { return [] }
            switch a.kind {
            case .done:
                guard a.count > 0 else { return never(now) }
                return put(Ask(kind: .done, count: a.count - 1), Coach.fewer(a.count - 1), now)
            case .more: return finish(a.count, now)
            case .go:
                ask = nil
                unheard += 1
                return []
            }
        }
    }

    /// Zählt eine Bewegung, die da angefangen hat? Eine Frage darf man beantworten, bevor sie ganz ausgesprochen ist.
    private func open(_ began: Double) -> Bool {
        ask != nil ? began >= from : talks == nil && began >= max(quiet + 0.1, since + 0.2)
    }

    private mutating func put(_ a: Ask, _ text: String, _ now: Double) -> [Out] {
        ask = a
        nodded = nil
        spent = true
        from = now + 0.2
        // Falls niemand sagt, wann sie fertig ist
        until = now + 2.5 + patience
        return [.say(text)]
    }

    private mutating func done(_ now: Double) -> [Out] { put(Ask(kind: .done, count: job.reps), Coach.asks, now) }

    private mutating func yes(_ a: Ask, _ now: Double) -> [Out] {
        if a.kind == .go {
            clear(now)
            return [.go]
        }
        // Weniger als geplant ist schon die genaue Zahl
        if job.open, a.count == job.reps { return put(Ask(kind: .more, count: a.count), Coach.more(a.count), now) }
        return finish(a.count, now)
    }

    private mutating func finish(_ n: Int, _ now: Double) -> [Out] {
        stop(now)
        return [.log(n)]
    }

    /// Doch noch nicht fertig: Dann fragt sie in diesem Satz nicht mehr von allein
    private mutating func never(_ now: Double) -> [Out] {
        ask = nil
        unheard = 2
        return [.say(Coach.okay)]
    }

    private mutating func start(_ now: Double) -> [Out] {
        stage = .count(now + 3)
        spent = true
        return [.say(Coach.count)]
    }

    /// moving: Gerade kam etwas von den AirPods. Ohne sie fragt sie nichts Neues.
    private mutating func tick(_ now: Double, moving: Bool) -> [Out] {
        // Bleibt die Meldung aus, dass sie ausgeredet hat, geht es trotzdem weiter
        if let v = talks, now - v > 12 { voice(false, now) }
        if let a = ask {
            if let n = nodded, reader.hush(clock) > 0.3 && now - n > 0.2 || now - n > 1.3 { return yes(a, now) }
            guard now >= until, nodded == nil else { return [] }
            ask = nil
            switch a.kind {
            case .more: return finish(a.count, now)
            case .go: unheard += 1; return []
            case .done:
                unheard += 1
                next = now + Self.again
                if hinted { return [] }
                hinted = true
                return [.say(Coach.hint)]
            }
        }
        switch stage {
        case let .count(at) where now >= at:
            stop(now)
            return [.hold]
        case .work where moving && due(now): return done(now)
        default: return []
        }
    }

    /// Ist der Satz wohl vorbei? Lieber etwas zu spät als mitten hinein.
    private func due(_ now: Double) -> Bool {
        let ran = (now - since) / pace, still = reader.still(clock)
        guard talks == nil, unheard < 2, now >= next, ran >= Self.least, now - quiet > 1 else { return false }
        if job.floor {
            if lay { return reader.upright(clock) >= 1.5 && (still > 0.6 || reader.upright(clock) > 5) || ran > job.seconds * 1.8 + 15 && still > 3 }
            // Die AirPods haben nichts vom Liegen gemerkt, dann bleibt nur die Zeit
            return ran > job.seconds * 1.5 + 10 && !reader.flat && still > 1
        }
        return ran > job.seconds && !reader.flat && (still > 1 || ran > job.seconds + 40)
    }
}

extension NodFlow.Job {
    /// Übungen am Boden und auf der Bank
    private static let down: Set = ["bench", "floorPress", "pressDad", "pushUp", "pushUpFeet", "pushUpClose", "dragon", "flutter", "plank"]

    @MainActor
    init(_ w: Workout) {
        let e = w.exercise, reps = w.reps, level = e.levels.indices.contains(w.state.level) ? e.levels[w.state.level] : ""
        // Eine Wiederholung dauert gut drei Sekunden, mit langsamem Ablassen mehr
        let each = level.contains("4 Sekunden") ? 6.5 : level.contains("Sekunden") ? 5.0 : 3.2
        let arms = e.note.contains("je Arm") ? 2.0 : 1
        self.init(reps: reps, open: w.open && e.kind != .hold, hold: e.kind == .hold, floor: Self.down.contains(e.id),
                  seconds: Double(reps) * each * arms * (w.open ? 1.3 : 1) + (e.kind == .weight ? 10 : 6) + (arms - 1) * 4)
    }
}
