import Foundation

/// Wie hart du heute trainierst
enum Form: String, Codable, CaseIterable, Identifiable {
    case easy, normal, strong
    var id: String { rawValue }
    var label: String {
        switch self {
        case .easy: return "Locker"
        case .normal: return "Normal"
        case .strong: return "Voll"
        }
    }
}

/// Ergebnis der Morgenprüfung
struct DayForm: Equatable {
    struct Part: Equatable, Identifiable {
        var id: String
        var value: String
        /// 0…1, mehr ist besser
        var share: Double
        var note: String
    }

    /// 0…100. nil, wenn von der Nacht nichts bekannt ist.
    var score: Int?
    /// Was die Werte sagen
    var advice: Form
    /// Was gilt: die Werte oder deine eigene Wahl
    var form: Form
    var chosen: Bool
    /// Besser ganz pausieren
    var sick: Bool
    var parts: [Part]
    /// Schlecht geschlafen, aber zuletzt schon locker trainiert: Heute geht es nach Plan weiter
    var steady = false
    /// Gerade erst wieder gesund: Die ersten Tage bleiben locker
    var back = false

    /// Woran es liegt, in einem Satz
    var reason: String {
        var out: [String] = []
        if let s = parts.first(where: { $0.id == "Schlaf" }) { out.append("\(s.value) geschlafen") }
        if let p = parts.first(where: { $0.id == "Ruhepuls" }) { out.append("Puls \(p.note)") }
        return out.joined(separator: ", ")
    }

    var title: String {
        if sick { return "Heute lieber Pause" }
        switch form {
        case .strong: return "Heute ist viel drin"
        case .normal: return score == nil ? "Wie fit bist du?" : steady ? "Trotzdem nach Plan" : "Alles bereit"
        case .easy: return back ? "Noch locker anfangen" : "Heute etwas lockerer"
        }
    }
}

/// Rechnet jeden Morgen aus Schlaf, Puls und den letzten Tagen, wie viel heute drin ist.
enum Readiness {
    /// Darunter wird es locker, ab hier voll. Das Lineal in der App hat dieselben Grenzen.
    static let easy = 58, strong = 84

    private static func clamp(_ v: Double) -> Double { min(1, max(0, v)) }

    /// Jugendliche brauchen 8 bis 10 Stunden. Dazu zählt, ob es mehr oder weniger war als sonst. Ohne Vergleich gilt die Nacht als üblich.
    static func sleepShare(_ h: Double, usual: Double?) -> Double {
        0.6 * clamp((h - 4.5) / 4) + 0.4 * clamp(0.75 + (h - (usual ?? h)) / 3)
    }

    /// Eine einzelne kurze Nacht macht kaum schwächer, mehrere hintereinander schon. Deshalb zählen die zwei davor zu 40 Prozent mit.
    /// Eine gute Nacht zählt sofort ganz.
    static func rested(_ data: AppData, on day: Day, usual: Double?) -> Double? {
        guard let h = data.health[day.iso]?.sleep else { return nil }
        let before = [1, 2].compactMap { data.health[(day - $0).iso]?.sleep }
        let past = before.isEmpty ? usual ?? h : before.reduce(0, +) / Double(before.count)
        return max(h, 0.6 * h + 0.4 * past)
    }

    /// Dein Schlaf der zwei Wochen davor. So wird aus wochenlang kurzen Nächten nicht wochenlang lockeres Training.
    static func usual(_ data: AppData, before day: Day) -> Double? {
        let v = (3...16).compactMap { data.health[(day - $0).iso]?.sleep }
        return v.count >= 5 ? HealthBaseline.median(v) : nil
    }

    /// z: Abweichung vom Normalwert in typischen Schwankungen, positiv ist anstrengender
    static func strainShare(_ z: Double) -> Double { clamp(0.8 - 0.22 * z) }

    /// Eins der letzten zwei Trainings war schon locker, egal ob wegen der Tagesform oder in der leichten Woche
    private static func spared(_ data: AppData, before day: Day) -> Bool {
        data.sessions.filter { $0.day < day && day - $0.day <= 10 }.sorted { $0.day < $1.day }.suffix(2).contains { s in
            s.light == true && !Block.phase(data, on: s.day).back
        }
    }

    static func of(_ data: AppData, on day: Day) -> DayForm {
        var parts: [DayForm.Part] = [], sum = 0.0, weight = 0.0
        func add(_ name: String, _ value: String, _ share: Double, _ note: String, _ w: Double) {
            parts.append(.init(id: name, value: value, share: share, note: note))
            sum += share * w; weight += w
        }
        let h = data.health[day.iso], strain = HealthBaseline.strain(data, on: day)
        var known = false
        let habit = usual(data, before: day)
        if let s = h?.sleep, let r = rested(data, on: day, usual: habit) {
            known = true
            let d = habit.map { s - $0 } ?? 0
            let note = habit == nil ? (s >= 8 ? "genug" : s >= 7 ? "geht noch" : "zu wenig") : abs(d) < 0.4 ? "wie sonst" : "\(Num.hours(abs(d))) \(d > 0 ? "mehr" : "weniger") als sonst"
            add("Schlaf", Num.hours(s) + Num.gap + "h", sleepShare(r, usual: habit), note, 0.45)
        }
        if let v = h?.restingHR, let z = strain.pulse {
            known = true
            add("Ruhepuls", Num.de(v, 0), strainShare(z), z > 1 ? "höher als sonst" : z < -1 ? "ruhiger als sonst" : "wie sonst", 0.30)
        }
        if let v = h?.hrv, let z = strain.hrv {
            add("Erholung", Num.with(v, "ms", 0), strainShare(z), z > 1 ? "niedriger als sonst" : z < -1 ? "höher als sonst" : "wie sonst", 0.10)
        }
        // Was dir noch in den Knochen steckt
        var load = 0.0, why: [String] = []
        if data.week[(day - 1).weekday].plays, !Sick.on(data, day - 1, today: day) { load += 1; why.append("Fußball") }
        if let s = data.session(on: day - 1), s.light != true { load += 1; why.append("Training") }
        if let s = data.session(on: day - 2), s.light != true { load += 0.5 }
        add("Belastung", why.isEmpty ? "frei" : why.joined(separator: " + "), clamp(1 - 0.15 * load), why.isEmpty ? "gestern erholt" : "gestern", 0.15)

        var score = known ? Int((sum / weight * 100).rounded()) : nil, steady = false
        // Mehr als geplant gibt es nur nach genug Schlaf. Ein ruhiger Puls allein reicht nicht.
        if (h?.sleep ?? 0) < 7.5 { score = score.map { min($0, strong - 1) } }
        // Höchstens jedes dritte Training ist wegen einer schlechten Nacht locker, sonst kämst du bei wenig Schlaf nie weiter
        if let s = score, s < easy, data.week[day.weekday].trains, spared(data, before: day) { score = easy; steady = true }
        let level = HealthBaseline.level(data, on: day), ill = Sick.on(data, day, today: day), back = Sick.back(data, day)
        if level == .alert || ill { score = min(score ?? 25, 25) }
        if level == .watch || back { score = min(score ?? 50, 50) }
        let advice: Form = score.map { $0 >= strong ? .strong : $0 < easy ? .easy : .normal } ?? .normal
        let own = data.formFor?[day.iso]
        return DayForm(score: score, advice: advice, form: own ?? advice, chosen: own != nil, sick: ill || level == .alert && own == nil, parts: parts, steady: steady && !back, back: back)
    }
}

/// Fünf Wochen am Stück: Vier Wochen lang wird es mehr, dann holt der Körper in einer leichten Woche auf und es geht schwerer von vorn los.
enum Block {
    static let length = 5

    struct Phase: Equatable {
        var index: Int
        /// Die ersten Trainings nach einer langen Pause
        var back = false
        /// Fünf Trainings pro Woche oder mehr
        var busy = false
        var light: Bool { index == Block.length - 1 }
        /// Bei so vielen Übungen kommt ein Satz dazu
        var extra: Int { light || busy ? 0 : index }
        var title: String { light ? "Leichte Woche" : "Woche \(index + 1) von \(Block.length)" }
        var text: String {
            if light { return "Weniger Sätze und Gewicht, damit deine Muskeln aufholen. Danach geht es schwerer weiter." }
            if back { return "Willkommen zurück. Die ersten Trainings sind etwas leichter." }
            if busy { return "Du trainierst oft. Deshalb kommen keine Sätze dazu, nur Wiederholungen und Gewicht." }
            return index == 0 ? "Der Start. Jede Woche kommt etwas dazu." : index == 1 ? "Ein Satz mehr als am Anfang." : "\(Num.words(index)) Sätze mehr als am Anfang."
        }
    }

    /// Eine Woche zählt ab zwei Trainings, die leichte schon ab einem. Nach einer ganzen Woche Pause geht es wieder von vorn los.
    /// Warst du nur ein paar Tage krank, wartet der Block und macht da weiter, wo er war.
    static func phase(_ data: AppData, on day: Day) -> Phase {
        guard let first = data.sessions.map(\.day).min() else { return Phase(index: 0, busy: busy(data)) }
        var count: [Int: Int] = [:]
        for s in data.sessions { count[s.day.weekStart.index, default: 0] += 1 }
        var i = 0, monday = first.weekStart
        while monday < day.weekStart {
            let n = count[monday.index] ?? 0
            if n == 0 { if !Sick.holds(data, week: monday, today: day) { i = 0 } } else if n >= 2 || i == length - 1 { i = (i + 1) % length }
            monday = monday + 7
        }
        return Phase(index: i, back: back(data, on: day), busy: busy(data))
    }

    /// Der Plan ist für vier Trainings pro Woche gemacht. Ab fünf kämen mit den Extrasätzen zu viele zusammen.
    static func busy(_ data: AppData) -> Bool { Planner.often(data) > 4 }

    /// Drei Wochen Pause kosten kaum Kraft. War es länger, sind die ersten zwei Trainings leichter, nach acht Wochen die ersten vier.
    private static func back(_ data: AppData, on day: Day) -> Bool {
        let d = data.sessions.map(\.day).filter { $0 < day }.sorted() + [day]
        guard let i = d.indices.dropFirst().last(where: { d[$0] - d[$0 - 1] > 21 }) else { return false }
        return d.count - 1 - i < (d[i] - d[i - 1] > 56 ? 4 : 2)
    }
}

extension Block {
    /// Eine Woche auf dem Weg bis zum Zieltag
    struct Bar: Equatable, Identifiable {
        var id: Int
        var height: Double
        var light: Bool
        var past: Bool
        var now: Bool
    }

    /// Alle Wochen bis zum Zieltag. Jede Welle startet höher als die davor.
    static func outlook(_ data: AppData, today: Day) -> [Bar] {
        let here = today.weekStart
        let first = min(data.sessions.map(\.day).min()?.weekStart ?? here, here)
        let now = (here - first) / 7, count = max(now + 1, (data.goalDay.weekStart - first) / 7 + 1)
        let shift = ((phase(data, on: today).index - now) % length + length) % length
        let waves = Double((count + shift - 1) / length)
        return (0..<count).map { i in
            let k = (i + shift) % length, wave = Double((i + shift) / length)
            let base = 0.20 + 0.52 * wave / max(1, waves)
            let light = k == length - 1
            return Bar(id: i, height: light ? base * 0.62 : base + 0.28 * Double(k) / Double(length - 2), light: light, past: i < now, now: i == now)
        }
    }
}

/// Was heute bei einer Übung ansteht
struct Dose: Codable, Equatable {
    var sets: Int
    var load: Double
    /// Beim letzten Satz so viele, wie sauber gehen
    var open = false
    var light = false
}

enum Dosing {
    /// Mehr Sätze bekommt keine Übung
    static let most = 5

    /// Bis ans Limit nur da, wo keine Stange auf dich fallen kann und die Schulter nicht leidet
    static func mayOpen(_ e: Exercise) -> Bool { e.kind != .hold && !e.abs && !e.shoulder && e.id != "floorPress" && e.id != "pressDad" }

    /// Wo im Block Sätze dazukommen: erst die zweite Übung, dann die Arme, dann die Hauptübung. So wächst jeder Bereich mit.
    /// Solange sich die Schulter beruhigt, kommt bei allem, was sie reizt, nichts dazu.
    static func growth(_ data: AppData, _ list: [Exercise]) -> [Int] {
        let free = calm(data, list), arms = list.firstIndex { [.triceps, .biceps].contains(Library.work[$0.id]?.main) }
        var out: [Int] = []
        for i in [1, arms ?? 2, 0] + Array(list.indices.dropFirst(2)) where list.indices.contains(i) && !out.contains(i) {
            if list[i].sets < most, free[i] { out.append(i) }
        }
        return out
    }

    /// Darf hier etwas dazukommen?
    private static func calm(_ data: AppData, _ list: [Exercise]) -> [Bool] {
        let sore = list.contains { $0.shoulder && data.state($0.id).hold > 0 }
        return list.map { data.state($0.id).hold == 0 && !(sore && $0.shoulder) }
    }

    /// Das Gewicht für heute, passend zu deinen Scheiben
    private static func load(_ data: AppData, _ e: Exercise) -> Double {
        let own = data.state(e.id).load
        if e.atDad { return Progression.fit(e, own) }
        // Zum ersten Mal am Boden: nicht schwerer als zuletzt auf der Bank
        let kg = e.id == "floorPress" && data.states[e.id] == nil ? min(own, data.state("bench").load) : own
        return e.kind == .weight ? (kg / e.step).rounded(.down) * e.step : kg
    }

    /// rows: So viele Sätze Rudern kommen wegen deiner Haltung dazu, siehe `Posture.rows`
    static func doses(_ data: AppData, _ list: [Exercise], form: Form, phase: Block.Phase, rows: Int = 0) -> [Dose] {
        let busy = Block.busy(data), extra = busy ? 0 : phase.extra, grow = growth(data, list).prefix(extra), free = calm(data, list)
        var out = list.enumerated().map { i, e in
            var d = Dose(sets: e.sets + (grow.contains(i) ? 1 : 0), load: load(data, e))
            if phase.light || phase.back || form == .easy {
                d.light = true
                d.sets = max(1, d.sets - 1)
                if e.kind == .weight { d.load = Progression.lighter(e, d.load) }
                return d
            }
            // Drei Sätze über dem Grundplan sind genug. In der schwersten Woche kommt auch an guten Tagen keiner mehr dazu.
            guard form == .strong, free[i] else { return d }
            if i == 0, extra < Block.length - 2, !busy, d.sets < most { d.sets += 1 }
            d.open = i < 3 && mayOpen(e)
            return d
        }
        // Ist das Training leicht, bleibt es dabei. Sonst bekommt es die Ruderübung, die am wenigsten Sätze hat.
        for _ in 0..<max(0, rows) {
            let free = list.indices.filter { Posture.rowing.contains(list[$0].id) && !out[$0].light && out[$0].sets < most }
            guard let i = free.min(by: { out[$0].sets < out[$1].sets }) else { break }
            out[i].sets += 1
        }
        return out
    }

    /// "Zwei Sätze mehr", "Ein Satz weniger" oder nichts
    static func short(_ doses: [Dose], _ list: [Exercise]) -> String {
        if doses.contains(where: \.light) { return "Ein Satz weniger" }
        let more = zip(doses, list).reduce(0) { $0 + max(0, $1.0.sets - $1.1.sets) }
        return more == 0 ? "" : more == 1 ? "Ein Satz mehr" : "\(Num.words(more)) Sätze mehr"
    }

    /// Kurz gesagt, was heute anders ist
    static func summary(_ doses: [Dose], _ list: [Exercise]) -> String {
        if doses.contains(where: \.light) { return "Überall ein Satz weniger und etwas leichter." }
        let more = short(doses, list), open = doses.contains(where: \.open)
        if more.isEmpty { return open ? "Im letzten Satz so viele, wie sauber gehen." : "Genau nach Plan." }
        return open ? "\(more). Im letzten Satz so viele, wie sauber gehen." : "\(more) als am Anfang."
    }
}
