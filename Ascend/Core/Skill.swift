import Foundation

/// Drei Wege bis zum Zieltag. Jeden Tag ein paar Minuten, immer mit der Übung, die gerade dran ist.
enum Track: String, Codable, CaseIterable, Identifiable {
    case stand, press, lever
    var id: String { rawValue }

    var title: String {
        switch self {
        case .stand: return "Handstand"
        case .press: return "Handstand-Push-up"
        case .lever: return "Elbow Lever"
        }
    }

    var goal: String {
        switch self {
        case .stand: return "30 Sekunden frei stehen"
        case .press: return "Erst an der Wand, dann frei"
        case .lever: return "Daraus in den Handstand drücken"
        }
    }
}

struct Move: Identifiable, Equatable {
    var id: String
    var name: String
    /// true: Sekunden halten, sonst Wiederholungen
    var hold: Bool
    var sets: Int
    /// So viel in jedem Satz, dann ist es geschafft
    var goal: Int
    /// Wie viel vom Weg diese Stufe braucht
    var weight: Double
    var setup: String
    var steps: [String]
    var mistake: String

    var unit: String { hold ? "Sekunden" : goal == 1 ? "Wiederholung" : "Wiederholungen" }
    var dose: String { "\(sets) × \(goal)\(hold ? " s" : "")" }
}

struct SkillDay: Codable, Equatable {
    var day: Day
    /// Übung → jeder Satz
    var sets: [String: [Int]]
}

struct SkillState: Codable, Equatable {
    var start: Day
    /// Weg → Stufe
    var level: [String: Int] = [:]
    /// Weg → so oft das Ziel dieser Stufe schon geschafft
    var hits: [String: Int] = [:]
    var log: [SkillDay] = []
    /// Etwas hat gezwickt: Bis zu diesem Tag ist Pause, danach geht es weiter
    var rest: Day? = nil
}

enum Skill {
    /// So oft muss ein Ziel an verschiedenen Tagen klappen, bis die nächste Stufe kommt
    static let need = 2

    static func moves(_ t: Track) -> [Move] {
        switch t {
        case .stand: return stand
        case .press: return press
        case .lever: return lever
        }
    }

    private static let stand = [
        Move(id: "hsWall", name: "Handstand, Bauch zur Wand", hold: true, sets: 4, goal: 40, weight: 1.5,
             setup: "Hände schulterbreit auf den Boden, eine Hand breit vor der Wand. Lauf mit den Füßen die Wand hoch.",
             steps: ["Drück dich lang aus den Schultern, Arme ganz gestreckt.", "Bauch und Po fest, die Rippen nicht rausschieben.", "Zum Schluss mit den Füßen wieder runterlaufen, solange noch Kraft da ist."],
             mistake: "Hohlkreuz. Zieh den Bauch ein und komm mit den Händen näher an die Wand."),
        Move(id: "hsPull", name: "Von der Wand lösen", hold: false, sets: 4, goal: 8, weight: 2,
             setup: "Handstand mit dem Bauch zur Wand, die Hände etwas weiter weg. Nur die Zehen berühren die Wand.",
             steps: ["Drück mit den Fingerspitzen, bis die Zehen sich von der Wand lösen.", "Kurz frei stehen, dann sanft zurück.", "Fällst du über, dreh eine Hand und steig zur Seite aus."],
             mistake: "Mit den Füßen abstoßen. Die Finger machen die Arbeit."),
        Move(id: "hsKick", name: "Freier Handstand, kurz", hold: true, sets: 6, goal: 5, weight: 2,
             setup: "Mitten im Raum, rundherum zwei Meter Platz. Üb zuerst das Aussteigen zur Seite, wie beim Rad.",
             steps: ["Ein Bein gestreckt hochschwingen, das andere kommt nach.", "Schau zwischen deine Hände.", "Kippst du nach vorn, drück mit den Fingern. Kippst du zurück, drück mit den Handballen."],
             mistake: "Zu viel Schwung. Lieber zu wenig und nochmal."),
        Move(id: "hsFree", name: "Freier Handstand", hold: true, sets: 5, goal: 15, weight: 2.5,
             setup: "Wie eben, jetzt zählt die Zeit.",
             steps: ["Ruhig einschwingen und die Beine schließen.", "Der ganze Körper bleibt fest wie ein Brett.", "Ruhig weiteratmen."],
             mistake: "Mit gebeugten Armen ausgleichen. Steuern sollen die Finger."),
        Move(id: "hsLong", name: "Freier Handstand, lang", hold: true, sets: 4, goal: 30, weight: 2,
             setup: "Dein Ziel. Ab hier wird er jede Woche sauberer.",
             steps: ["Schultern hoch an die Ohren.", "Zehen strecken, Beine zusammen.", "Geh runter, bevor du umfällst."],
             mistake: "Die Luft anhalten."),
    ]

    private static let press = [
        Move(id: "pike", name: "Pike-Liegestütz", hold: false, sets: 3, goal: 10, weight: 1,
             setup: "Liegestütz, dann den Po weit nach oben schieben. Dein Körper ist ein umgedrehtes V.",
             steps: ["Senk den Kopf schräg nach vorn, vor die Hände.", "Die Ellbogen zeigen nach hinten, nicht zur Seite.", "Drück dich denselben Weg zurück."],
             mistake: "Der Po sinkt ab. Dann wird ein normaler Liegestütz daraus."),
        Move(id: "pikeBox", name: "Pike-Liegestütz, Füße hoch", hold: false, sets: 3, goal: 8, weight: 1.5,
             setup: "Füße auf einen Stuhl, der nicht wegrutscht. Der Po steht über den Schultern.",
             steps: ["Langsam runter, bis der Kopf fast den Boden berührt.", "Kopf und Hände bilden unten ein Dreieck.", "Kräftig hoch, Arme ganz strecken."],
             mistake: "Die Ellbogen gehen nach außen. Das mag die Schulter nicht."),
        Move(id: "hsNeg", name: "Handstand, langsam runter", hold: false, sets: 3, goal: 4, weight: 2,
             setup: "Handstand mit dem Rücken zur Wand. Leg ein festes Kissen dahin, wo dein Kopf hinkommt.",
             steps: ["Senk dich fünf Sekunden lang ab, bis der Kopf das Kissen berührt.", "Dann die Füße runter und neu aufschwingen.", "Hör auf, sobald du nicht mehr bremsen kannst."],
             mistake: "Auf den Kopf plumpsen lassen. Schaffst du keine drei Sekunden, geh eine Stufe zurück."),
        Move(id: "hsHalf", name: "Handstand-Push-up, halber Weg", hold: false, sets: 4, goal: 5, weight: 2.5,
             setup: "Rücken zur Wand, so viele Kissen unter dem Kopf, dass du nur den halben Weg gehst.",
             steps: ["Langsam runter bis zu den Kissen.", "Ohne Schwung hoch, bis die Arme gestreckt sind.", "Klappt es gut, nimm ein Kissen weg."],
             mistake: "Hohlkreuz beim Drücken. Bauch fest, Fersen locker an der Wand."),
        Move(id: "hsPush", name: "Handstand-Push-up an der Wand", hold: false, sets: 3, goal: 5, weight: 3,
             setup: "Rücken zur Wand, nur noch ein flaches Kissen.",
             steps: ["Kopf leicht vor die Hände, bis er das Kissen berührt.", "Die Ellbogen bleiben schräg hinten.", "Ganz hoch drücken."],
             mistake: "Zu oft bis zum Letzten gehen. Eine Wiederholung sollte immer noch drin sein."),
        Move(id: "hsPushFree", name: "Handstand-Push-up, frei", hold: false, sets: 5, goal: 1, weight: 2.5,
             setup: "Erst wenn du 15 Sekunden frei stehst. Fang mit wenigen Zentimetern an.",
             steps: ["Sicher stehen, dann langsam ein Stück runter.", "Die Schultern gehen nach vorn, die Beine etwas nach hinten.", "Hoch drücken und wieder ruhig stehen."],
             mistake: "Zu tief, zu früh. Jede Woche ein kleines Stück."),
    ]

    private static let lever = [
        Move(id: "elStand", name: "Ellbogen-Stütz", hold: true, sets: 4, goal: 20, weight: 1,
             setup: "Knie dich hin, Hände flach auf den Boden, Finger zur Seite oder nach hinten. Die Ellbogen kommen vorn an den Bauch, neben den Nabel.",
             steps: ["Lehn dich vor, bis dein Gewicht auf den Ellbogen liegt.", "Körper lang machen, die Zehen bleiben am Boden.", "Schau leicht nach vorn."],
             mistake: "Die Ellbogen rutschen nach außen. Drück sie fest zusammen."),
        Move(id: "elTuck", name: "Elbow Lever, Beine angezogen", hold: true, sets: 4, goal: 12, weight: 1.5,
             setup: "Wie eben, die Knie sind gebeugt.",
             steps: ["Lehn dich weiter vor, bis die Füße von allein abheben.", "Halt die Knie angewinkelt und ruhig.", "Drück den Boden mit den Fingern weg."],
             mistake: "Mit den Füßen hochspringen. Das Vorlehnen hebt sie."),
        Move(id: "elFull", name: "Elbow Lever", hold: true, sets: 4, goal: 15, weight: 2,
             setup: "Ellbogen an den Bauch, vorlehnen, Beine gestreckt.",
             steps: ["Po und unterer Rücken fest, dann werden die Beine leicht.", "Der Körper ist waagerecht wie ein Brett.", "Ruhig weiteratmen, auch wenn es am Bauch drückt."],
             mistake: "Die Beine hängen. Lehn dich weiter vor, statt sie hochzureißen."),
        Move(id: "elDown", name: "Vom Handstand in den Elbow Lever", hold: false, sets: 4, goal: 2, weight: 2.5,
             setup: "Handstand mit dem Bauch zur Wand, etwas Abstand. Weicher Boden oder Matte.",
             steps: ["Beug langsam die Arme und lehn die Schultern nach vorn.", "Die Ellbogen fangen dich am Bauch ab, der Körper wird waagerecht.", "Zähl beim Absenken bis vier."],
             mistake: "In den Hebel fallen. Kannst du nicht bremsen, erst mehr Handstand-Push-ups."),
        Move(id: "elKick", name: "Elbow Lever in den Handstand, mit Schwung", hold: false, sets: 4, goal: 2, weight: 2.5,
             setup: "Aus dem Hebel vor der Wand, sie fängt dich oben auf.",
             steps: ["Beine kurz senken, dann nach oben schwingen.", "Im selben Moment kräftig drücken.", "Oben die Arme strecken und stehen."],
             mistake: "Erst schwingen, dann drücken. Beides gehört zusammen."),
        Move(id: "elPress", name: "Elbow Lever in den Handstand", hold: false, sets: 4, goal: 1, weight: 2.5,
             setup: "Dein Ziel: vom Bauch in den Hebel, daraus langsam in den Handstand.",
             steps: ["Schultern weit nach vorn, dann drücken.", "Die Beine steigen in einem Bogen nach oben.", "Oben kurz stehen, dann sauber runter."],
             mistake: "Zu wenig Vorlage. Die Schultern müssen klar vor den Händen sein."),
    ]

    static func move(_ id: String) -> Move? { Track.allCases.lazy.flatMap(moves).first { $0.id == id } }

    // MARK: Stand

    static func level(_ s: SkillState, _ t: Track) -> Int { min(moves(t).count - 1, max(0, s.level[t.rawValue] ?? 0)) }
    static func current(_ s: SkillState, _ t: Track) -> Move { moves(t)[level(s, t)] }
    /// Letzte Stufe oft genug geschafft
    static func finished(_ s: SkillState, _ t: Track) -> Bool { level(s, t) == moves(t).count - 1 && (s.hits[t.rawValue] ?? 0) >= need }

    /// Bis wann eine Stufe sitzen sollte. Die letzte liegt zwei Wochen vor dem Zieltag, falls mal etwas dazwischenkommt.
    static func due(_ s: SkillState, _ t: Track, _ i: Int, goal: Day) -> Day {
        let all = moves(t).map(\.weight), days = Double(max(1, goal - 14 - s.start))
        return s.start + Int((days * all.prefix(i + 1).reduce(0, +) / all.reduce(0, +)).rounded())
    }

    // MARK: Heute

    struct Today: Equatable {
        var moves: [(track: Track, move: Move)]
        var note: String
        static func == (a: Today, b: Today) -> Bool { a.note == b.note && a.moves.map(\.move) == b.moves.map(\.move) }
    }

    static func resting(_ s: SkillState, _ day: Day) -> Bool { s.rest.map { day < $0 } ?? false }

    /// Der Handstand ist Übungssache und kommt jeden Tag. Drücken ist schwer für die Schultern:
    /// höchstens jeden zweiten Tag und nie am Tag mit Brust. An den anderen Tagen ist der Hebel dran.
    static func today(_ s: SkillState, on day: Day, focus: Focus?, light: Bool) -> Today {
        let last = s.log.filter { d in d.day < day && moves(.press).contains { d.sets[$0.id] != nil } }.map(\.day).max()
        let heavy = focus != .push && !light && (last.map { day - $0 >= 2 } ?? true)
        let second: Track = heavy ? .press : .lever
        let why = heavy ? "Heute mit Drücken" : focus == .push ? "Drücken ist heute beim Brusttraining dran" : light ? "Leichte Woche, ohne Drücken" : "Schultern vom Drücken erholen"
        return Today(moves: [.stand, second].map { ($0, current(s, $0)) }, note: why)
    }

    /// Mit Handgelenken, Pausen und Aufschwingen
    static func minutes(_ t: Today) -> Int {
        let sec = t.moves.reduce(90) { n, x in n + x.move.sets * ((x.move.hold ? x.move.goal : x.move.goal * 4) + 15) + (x.move.sets - 1) * pause(x.move) + 30 }
        return Int((Double(sec) / 60).rounded(.up))
    }

    static func pause(_ m: Move) -> Int { m.hold ? 45 : 75 }

    static func done(_ s: SkillState, on day: Day) -> Bool { s.log.contains { $0.day == day } }

    /// Tage hintereinander. Heute zählt, sobald du geübt hast, fehlt aber noch nicht.
    static func streak(_ s: SkillState, on day: Day) -> Int {
        let all = Set(s.log.map(\.day))
        var d = all.contains(day) ? day : day - 1, n = 0
        while all.contains(d) { n += 1; d = d - 1 }
        return n
    }

    static func best(_ s: SkillState, _ id: String) -> Int? { s.log.compactMap { $0.sets[id]?.max() }.max() }

    // MARK: Eintragen

    enum News: Equatable { case up(Track, Move), almost(Track), goal(Track), keep(Track) }

    /// Jeder Satz muss das Ziel treffen, an zwei verschiedenen Tagen. Dann kommt die nächste Stufe.
    static func finish(_ sets: [String: [Int]], on day: Day, in s: inout SkillState) -> [News] {
        let real = sets.filter { !$0.value.isEmpty }
        guard !real.isEmpty else { return [] }
        let before = s.log.first { $0.day == day }
        s.log.removeAll { $0.day == day }
        // Zweimal am selben Tag: beides behalten, aber nur einmal zählen
        s.log.append(SkillDay(day: day, sets: (before?.sets ?? [:]).merging(real) { $0 + $1 }))
        s.log.sort { $0.day < $1.day }
        var out: [News] = []
        for t in Track.allCases {
            let m = current(s, t)
            guard let r = real[m.id] else { continue }
            let hit = r.count >= m.sets && r.allSatisfy { $0 >= m.goal }
            let again = before?.sets[m.id].map { $0.count >= m.sets && $0.prefix(m.sets).allSatisfy { $0 >= m.goal } } ?? false
            guard hit, !again else { out.append(.keep(t)); continue }
            let n = (s.hits[t.rawValue] ?? 0) + 1
            if n < need { s.hits[t.rawValue] = n; out.append(.almost(t)); continue }
            let i = level(s, t)
            if i + 1 < moves(t).count { set(t, i + 1, in: &s); out.append(.up(t, moves(t)[i + 1])) } else { s.hits[t.rawValue] = n; out.append(.goal(t)) }
        }
        return out
    }

    /// Von Hand auf eine Stufe, zum Beispiel weil du sie schon kannst
    static func set(_ t: Track, _ i: Int, in s: inout SkillState) {
        s.level[t.rawValue] = min(moves(t).count - 1, max(0, i))
        s.hits[t.rawValue] = 0
    }

    /// Drei Tage Pause, danach beim Drücken eine Stufe leichter
    static func hurt(on day: Day, in s: inout SkillState) {
        s.rest = day + 3
        set(.press, level(s, .press) - 1, in: &s)
    }
}
