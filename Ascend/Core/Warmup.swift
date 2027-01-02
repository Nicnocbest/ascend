import Foundation

/// Die geführten Minuten vor dem ersten Satz: erst ein paar Bewegungen mit Uhr, bei der Stange danach zwei leichte Sätze.
enum Warmup {
    struct Step: Identifiable, Equatable {
        var id: String
        var name: String
        var text: String
        var figure: String
        /// 0 = leichter Satz ohne Uhr, da sagst du selbst, wann du fertig bist
        var seconds = 0
        /// „Leere Stange“ oder „10 kg pro Seite“
        var load = ""
        var reps = 0
    }

    /// Übungen mit der Stange, bei denen sich Reinkommen lohnt
    static let bar = ["bench", "floorPress", "row", "pressDad", "rowDad"]
    /// So oft hintereinander übersprungen, dann bleibt nur noch ein kleiner Knopf
    static let patience = 3

    /// War die Schulter zuletzt gereizt? Der Plan merkt sich das bei jeder Übung als Schonzeit.
    /// Was du weggetauscht hast, zählt nicht. Das machst du ja nicht mehr, also könnte es auch nie wieder ruhig werden.
    static func sore(_ data: AppData) -> Bool {
        Place.allCases.contains { p in
            Library.base(.push, p).contains { id in
                let mine = data.swaps[id].flatMap { Library.available($0, at: p) ? $0 : nil } ?? id
                return Library.get(mine).shoulder && data.state(mine).hold > 0
            }
        }
    }

    static func quiet(_ data: AppData) -> Bool { (data.settings.warmSkips ?? 0) >= patience }

    /// done: Du warst mindestens bis zur Hälfte dabei
    static func note(_ d: inout AppData, done: Bool) {
        d.settings.warmSkips = done ? nil : min(patience, (d.settings.warmSkips ?? 0) + 1)
    }

    private static func move(_ id: String, _ name: String, _ text: String) -> Step { Step(id: id, name: name, text: text, figure: id) }

    private static let circles = move("circles", "Armkreisen", "Große, ruhige Kreise, erst vorwärts, dann zurück.")
    static let squeeze = move("squeeze", "Schulterblätter zusammen", "Ellbogen nach hinten, kurz halten, wieder nach vorn.")
    private static let scapPush = move("scapPush", "Schulterblatt-Liegestütz", "Arme gestreckt, nur die Brust sinkt ein Stück und kommt wieder hoch.")
    static let rotate = move("rotate", "Arme nach außen drehen", "Ellbogen bleiben am Körper. Ohne Gewicht und ganz ruhig.")
    static let wall = move("wall", "Arme die Wand hoch", "Unterarme an die Wand und nur so hoch, wie nichts zwickt.")
    static let catCow = move("catCow", "Katze und Kuh", "Rücken langsam rund machen, dann leicht durchhängen lassen.")
    private static let hang = move("hang", "Locker hängen", "An der Stange lang werden. Zieht es, bleiben die Füße am Boden.")
    private static let scapPull = move("scapPull", "Schulterblatt-Klimmzug", "Arme gestreckt, nur die Schultern von den Ohren wegziehen.")
    private static let kneePush = move("kneePush", "Liegestütze auf den Knien", "Locker und sauber, weit weg vom Limit.")
    private static let rowFree = move("rowFree", "Rudern ohne Hantel", "Hand auf den Stuhl, Ellbogen nach hinten, nach der Hälfte wechseln.")

    /// list und doses so, wie sie heute im Training stehen
    static func steps(_ data: AppData, _ focus: Focus, list: [Exercise], doses: [Dose]) -> [Step] {
        var moves = focus == .push ? [circles, squeeze, scapPush, rotate] : [circles, catCow, hang, scapPull]
        let sets = feeders(list, doses)
        // Ohne Stange kommt stattdessen eine leichte Runde der Übung
        if sets.isEmpty { moves.append(focus == .push ? kneePush : rowFree) }
        if sore(data) {
            // Vor dem Leichten, damit die Schulter schon warm ist
            moves.insert(focus == .push ? wall : rotate, at: sets.isEmpty ? moves.count - 1 : moves.count)
        }
        // Zusammen etwa drei Minuten
        let each = min(40, max(30, 180 / moves.count))
        return moves.map { var s = $0; s.seconds = each; return s } + sets
    }

    /// Zwei leichte Sätze vor der ersten Übung mit der Stange, wenn genug drauf kommt, dass es sich lohnt
    static func feeders(_ list: [Exercise], _ doses: [Dose]) -> [Step] {
        guard let i = list.firstIndex(where: { bar.contains($0.id) }), doses.indices.contains(i) else { return [] }
        let e = list[i], load = doses[i].load
        guard load >= 5 else { return [] }
        func set(_ n: Int, _ text: String, _ weight: String, _ reps: Int) -> Step {
            Step(id: "set\(n)", name: e.name, text: text, figure: n == 1 ? e.id + "Bar" : e.id, load: weight, reps: reps)
        }
        var out = [set(1, e.id.hasPrefix("row") ? "Zum Reinkommen. Rücken gerade, ganz ruhig ziehen." : "Zum Reinkommen. Schultern nach hinten unten, langsam runter.", "Leere Stange", 10)]
        // Gut die Hälfte vom Arbeitsgewicht, auf Scheiben gerundet, die man schnell auflegt
        let half = e.atDad ? Progression.fit(e, load * 0.6) : (load * 0.6 / 2.5).rounded(.down) * 2.5
        if load >= 10, half > 0, half < load { out.append(set(2, "Noch nicht anstrengend. Danach kommt dein echtes Gewicht.", Num.with(half, "kg") + " pro Seite", 5)) }
        return out
    }
}

/// Die Uhr einer Bewegung, lässt sich anhalten
struct Countdown: Equatable {
    let total: Double
    private var from: Date
    /// Beim Anhalten schon vergangen
    private var held: Double?

    init(_ total: Double, now: Date = Date()) {
        self.total = total
        from = now
    }

    var paused: Bool { held != nil }
    func passed(_ now: Date = Date()) -> Double { min(total, max(0, held ?? now.timeIntervalSince(from))) }
    func left(_ now: Date = Date()) -> Double { total - passed(now) }

    mutating func pause(_ now: Date = Date()) {
        if held == nil { held = passed(now) }
    }

    mutating func resume(_ now: Date = Date()) {
        guard let h = held else { return }
        from = now.addingTimeInterval(-h)
        held = nil
    }
}
