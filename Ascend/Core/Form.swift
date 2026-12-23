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
        case .normal: return score == nil ? "Wie fit bist du?" : "Alles bereit"
        case .easy: return "Heute etwas lockerer"
        }
    }
}

/// Rechnet jeden Morgen aus Schlaf, Puls und den letzten Tagen, wie viel heute drin ist.
enum Readiness {
    private static func clamp(_ v: Double) -> Double { min(1, max(0, v)) }

    /// Jugendliche brauchen 8 bis 10 Stunden. Dazu zählt, ob es mehr oder weniger war als sonst.
    static func sleepShare(_ h: Double, usual: Double?) -> Double {
        let enough = clamp((h - 4.5) / 4)
        guard let u = usual else { return enough }
        return 0.6 * enough + 0.4 * clamp(0.75 + (h - u) / 3)
    }

    /// z: Abweichung vom Normalwert in typischen Schwankungen, positiv ist anstrengender
    static func strainShare(_ z: Double) -> Double { clamp(0.8 - 0.22 * z) }

    static func of(_ data: AppData, on day: Day) -> DayForm {
        var parts: [DayForm.Part] = [], sum = 0.0, weight = 0.0
        func add(_ name: String, _ value: String, _ share: Double, _ note: String, _ w: Double) {
            parts.append(.init(id: name, value: value, share: share, note: note))
            sum += share * w; weight += w
        }
        let h = data.health[day.iso], strain = HealthBaseline.strain(data, on: day)
        var known = false
        if let s = h?.sleep {
            known = true
            let usual = HealthBaseline.sleepRange(data, before: day)?.mid
            let d = usual.map { s - $0 } ?? 0
            let note = usual == nil ? (s >= 8 ? "genug" : s >= 7 ? "geht noch" : "zu wenig") : abs(d) < 0.4 ? "wie sonst" : "\(Num.hours(abs(d))) \(d > 0 ? "mehr" : "weniger") als sonst"
            add("Schlaf", "\(Num.hours(s)) h", sleepShare(s, usual: usual), note, 0.45)
        }
        if let v = h?.restingHR, let z = strain.pulse {
            known = true
            add("Ruhepuls", Num.de(v, 0), strainShare(z), z > 1 ? "höher als sonst" : z < -1 ? "ruhiger als sonst" : "wie sonst", 0.30)
        }
        if let v = h?.hrv, let z = strain.hrv {
            add("Erholung", "\(Num.de(v, 0)) ms", strainShare(z), z > 1 ? "niedriger als sonst" : z < -1 ? "höher als sonst" : "wie sonst", 0.10)
        }
        // Was dir noch in den Knochen steckt
        var load = 0.0, why: [String] = []
        if data.week[(day - 1).weekday].plays { load += 1; why.append("Fußball") }
        if let s = data.session(on: day - 1), s.light != true { load += 1; why.append("Training") }
        if let s = data.session(on: day - 2), s.light != true { load += 0.5 }
        add("Belastung", why.isEmpty ? "frei" : why.joined(separator: " + "), clamp(1 - 0.2 * load), why.isEmpty ? "gestern erholt" : "gestern", 0.15)

        var score = known ? Int((sum / weight * 100).rounded()) : nil
        let level = HealthBaseline.level(data, on: day)
        if level == .alert { score = min(score ?? 25, 25) }
        if level == .watch { score = min(score ?? 50, 50) }
        let advice: Form = score.map { $0 >= 84 ? .strong : $0 < 58 ? .easy : .normal } ?? .normal
        let own = data.formFor?[day.iso]
        return DayForm(score: score, advice: advice, form: own ?? advice, chosen: own != nil, sick: level == .alert && own == nil, parts: parts)
    }
}

/// Fünf Wochen am Stück: Vier Wochen lang wird es mehr, dann holt der Körper in einer leichten Woche auf und es geht schwerer von vorn los.
enum Block {
    static let length = 5

    struct Phase: Equatable {
        var index: Int
        var light: Bool { index == Block.length - 1 }
        /// Bei so vielen Übungen kommt ein Satz dazu
        var extra: Int { light ? 0 : index }
        var title: String { light ? "Leichte Woche" : "Woche \(index + 1) von \(Block.length)" }
        var text: String {
            if light { return "Weniger Sätze und Gewicht, damit deine Muskeln aufholen. Danach geht es schwerer weiter." }
            return index == 0 ? "Der Start. Jede Woche kommt etwas dazu." : index == 1 ? "Ein Satz mehr als am Anfang." : "\(Num.words(index)) Sätze mehr als am Anfang."
        }
    }

    /// Eine Woche zählt ab zwei Trainings. Nach einer ganzen Woche Pause geht es wieder von vorn los.
    static func phase(_ data: AppData, on day: Day) -> Phase {
        guard let first = data.sessions.map(\.day).min() else { return Phase(index: 0) }
        var count: [Int: Int] = [:]
        for s in data.sessions { count[s.day.weekStart.index, default: 0] += 1 }
        var i = 0, monday = first.weekStart
        while monday < day.weekStart {
            let n = count[monday.index] ?? 0
            if n == 0 { i = 0 } else if n >= 2 { i = (i + 1) % length }
            monday = monday + 7
        }
        return Phase(index: i)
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
    /// Bis ans Limit nur da, wo keine Stange auf dich fallen kann und die Schulter nicht leidet
    static func mayOpen(_ e: Exercise) -> Bool { e.kind != .hold && !e.abs && !e.shoulder && e.id != "floorPress" }

    static func doses(_ data: AppData, _ list: [Exercise], form: Form, phase: Block.Phase) -> [Dose] {
        list.enumerated().map { i, e in
            let s = data.state(e.id)
            var d = Dose(sets: e.sets, load: s.load)
            if phase.light || form == .easy {
                d.light = true
                d.sets = max(2, e.sets - 1)
                if e.kind == .weight { d.load = max(e.step, ((s.load * 0.9) / e.step).rounded(.down) * e.step) }
                return d
            }
            // Solange sich die Schulter beruhigt, kommt dort nichts dazu
            guard s.hold == 0 else { return d }
            if i < phase.extra { d.sets += 1 }
            if form == .strong {
                if i == 0 { d.sets += 1 }
                d.open = i < 3 && mayOpen(e)
            }
            return d
        }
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
