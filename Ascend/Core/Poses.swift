import Foundation

/// Eine Pose, die jeden Monat gleich aufgenommen wird
struct BodyPose: Codable, Identifiable, Equatable {
    var id: String
    var name: String
}

/// Ein Körperbild, immer im Format 3 zu 4. Liegt nur auf dem iPhone und kommt in keine Sicherung und kein Video.
struct PoseShot: Codable, Identifiable, Equatable {
    var id = UUID()
    var pose: String
    var day: Day
    var file: String
    /// Gelenke, in Bildhöhen gemessen
    var joints: [String: [Double]]? = nil
    /// Umriss für die Schablone, abwechselnd x und y, in Bildhöhen
    var line: [Double]? = nil
}

/// Die Körperbilder: einmal der Start, danach jeden Monat dieselben Posen.
enum Poses {
    /// In dieser Reihenfolge werden die Startbilder angetippt
    static let names = ["Rücken", "Bizeps", "Trizeps", "Seite", "Linker Arm", "Rechter Arm"]
    /// Breite geteilt durch Höhe
    static let aspect = 0.75
    /// Was so kurz danach dran wäre, kommt gleich mit
    private static let near = 10

    static func list(_ d: AppData) -> [BodyPose] { d.poses ?? [] }

    static func shots(_ d: AppData, _ pose: String) -> [PoseShot] { (d.poseShots ?? []).filter { $0.pose == pose }.sorted { $0.day < $1.day } }

    static func start(_ d: AppData, _ pose: String) -> PoseShot? { shots(d, pose).first }

    /// Das neueste, aber nur, wenn es ein anderes als der Start ist
    static func now(_ d: AppData, _ pose: String) -> PoseShot? {
        let s = shots(d, pose)
        return s.count > 1 ? s.last : nil
    }

    // MARK: Wann

    /// Ein Monat später, am 31. notfalls der letzte Tag des Monats
    static func month(after day: Day) -> Day {
        let c = day.ymd, y = c.m == 12 ? c.y + 1 : c.y, m = c.m == 12 ? 1 : c.m + 1
        let last = (m == 12 ? Day(y + 1, 1, 1) : Day(y, m + 1, 1)) - 1
        return min(Day(y, m, c.d), last)
    }

    private static func turn(_ d: AppData, _ pose: BodyPose) -> Day? { shots(d, pose.id).last.map { month(after: $0.day) } }

    /// Der nächste Termin. nil, solange es keine Startbilder gibt.
    static func next(_ d: AppData) -> Day? { list(d).compactMap { turn(d, $0) }.min() }

    /// Was heute dran ist. Brichst du mittendrin ab, steht hier nur noch der Rest.
    static func due(_ d: AppData, _ today: Day) -> [BodyPose] {
        guard let n = next(d), n <= today else { return [] }
        return list(d).filter { p in turn(d, p).map { $0 <= today + near } ?? true }
    }

    // MARK: Ändern. Zurück kommen die Dateien, die danach niemand mehr braucht.

    /// Neue Startbilder, in der Reihenfolge, in der sie angetippt wurden
    static func begin(_ new: [PoseShot], in d: inout AppData) -> [String] {
        var all = list(d)
        for s in new {
            let id = UUID().uuidString, used = Set(all.map(\.name))
            all.append(BodyPose(id: id, name: names.first { !used.contains($0) } ?? "Pose \(all.count + 1)"))
            var s = s
            s.pose = id
            d.poseShots = (d.poseShots ?? []) + [s]
        }
        d.poses = all
        return []
    }

    /// Pro Tag und Pose zählt das letzte
    static func add(_ s: PoseShot, to d: inout AppData) -> [String] {
        // Der Start bleibt, auch wenn du am selben Tag schon eins nachlegst
        let first = start(d, s.pose)?.id, gone = (d.poseShots ?? []).filter { $0.pose == s.pose && $0.day == s.day && $0.id != first }
        d.poseShots = (d.poseShots ?? []).filter { x in !gone.contains { $0.id == x.id } } + [s]
        return gone.map(\.file)
    }

    /// Anderes Startbild für diese Pose
    static func replace(_ pose: String, with s: PoseShot, in d: inout AppData) -> [String] {
        guard let old = start(d, pose) else { return [] }
        var s = s
        s.pose = pose
        // Ein Start, der nach den anderen liegt, wäre keiner
        if let second = shots(d, pose).dropFirst().first { s.day = min(s.day, second.day) }
        d.poseShots = [s] + (d.poseShots ?? []).filter { $0.id != old.id }
        return [old.file]
    }

    static func remove(_ pose: String, from d: inout AppData) -> [String] {
        let gone = shots(d, pose).map(\.file)
        d.poseShots?.removeAll { $0.pose == pose }
        d.poses?.removeAll { $0.id == pose }
        return gone
    }

    /// Hat schon eine andere Pose diesen Namen, tauschen die beiden
    static func name(_ pose: String, _ name: String, in d: inout AppData) {
        guard var all = d.poses, let i = all.firstIndex(where: { $0.id == pose }) else { return }
        if let k = all.firstIndex(where: { $0.name == name }), k != i { all[k].name = all[i].name }
        all[i].name = name
        d.poses = all
    }

    // MARK: Ausschnitt

    /// Ausschnitt im Format 3 zu 4 um die Person, in Bildpunkten. So ist sie auf dem alten und dem neuen Bild gleich groß.
    static func crop(_ w: Double, _ h: Double, around box: (x: Double, y: Double, w: Double, h: Double)?) -> (x: Double, y: Double, w: Double, h: Double) {
        let most = min(h, w / aspect)
        guard let b = box else { return ((w - most * aspect) / 2, (h - most) / 2, most * aspect, most) }
        let tall = min(most, max(b.h / 0.9, b.w / 0.9 / aspect)), wide = tall * aspect
        return (min(max(0, b.x + b.w / 2 - wide / 2), w - wide), min(max(0, b.y + b.h / 2 - tall / 2), h - tall), wide, tall)
    }
}

/// Vergleicht, wie du stehst, mit der Pose vom Start
enum PoseMatch {
    enum Look: Equatable { case nobody, closer, back, left, right, up, down, pose, good }

    private static let core = ["sl", "sr", "hl", "hr"]
    /// Von hinten und im Spiegel verwechselt iOS manchmal links und rechts
    private static let other = ["sl": "sr", "sr": "sl", "el": "er", "er": "el", "wl": "wr", "wr": "wl", "hl": "hr", "hr": "hl", "hd": "hd"]

    struct Fit: Equatable {
        /// So groß bist du im Bild, verglichen mit dem Start
        var size: Double
        /// So weit daneben, in Bildhöhen
        var dx: Double
        var dy: Double
        /// Wie anders Arme und Oberkörper stehen. 0 ist genau gleich.
        var bend: Double
    }

    static func fit(_ want: [String: [Double]], _ have: [String: [Double]]) -> Fit? {
        let turned = Dictionary(uniqueKeysWithValues: have.compactMap { k, v in other[k].map { ($0, v) } })
        return [one(want, have), one(want, turned)].compactMap { $0 }.min { $0.bend < $1.bend }
    }

    private static func one(_ want: [String: [Double]], _ have: [String: [Double]]) -> Fit? {
        func at(_ d: [String: [Double]], _ k: String) -> Pt? { d[k].flatMap { $0.count == 2 ? Pt(x: $0[0], y: $0[1]) : nil } }
        let both = other.keys.sorted().filter { at(want, $0) != nil && at(have, $0) != nil }, trunk = both.filter(core.contains)
        guard both.count >= 4, trunk.count >= 2 else { return nil }
        // Größe und Lage am besten nur am Rumpf messen, der bewegt sich nicht mit den Armen
        let hold = trunk.count >= 3 ? trunk : both
        func middle(_ d: [String: [Double]]) -> Pt { hold.reduce(Pt(x: 0, y: 0)) { $0 + at(d, $1)! } * (1 / Double(hold.count)) }
        func reach(_ d: [String: [Double]], _ m: Pt) -> Double { (hold.reduce(0) { $0 + pow((at(d, $1)! - m).length, 2) } / Double(hold.count)).squareRoot() }
        let a = middle(want), b = middle(have), ra = reach(want, a), rb = reach(have, b)
        guard ra > 0.01, rb > 0.01 else { return nil }
        let size = rb / ra
        let off = both.map { ((at(have, $0)! - b) * (1 / size) - (at(want, $0)! - a)).length / ra }
        return Fit(size: size, dx: b.x - a.x, dy: b.y - a.y, bend: off.reduce(0, +) / Double(off.count))
    }

    /// loose: 1 ist genau. Klappt es länger nicht, darf es etwas ungenauer sein.
    static func look(_ want: [String: [Double]], _ have: [String: [Double]], loose: Double = 1) -> Look {
        guard let f = fit(want, have) else { return .nobody }
        if f.size < 1 - 0.12 * loose { return .closer }
        if f.size > 1 + 0.14 * loose { return .back }
        if f.dx > 0.05 * loose { return .right }
        if f.dx < -0.05 * loose { return .left }
        if f.dy > 0.06 * loose { return .down }
        if f.dy < -0.06 * loose { return .up }
        return f.bend > 0.42 * loose ? .pose : .good
    }

    /// Was auf dem Bildschirm steht
    static func text(_ l: Look) -> String {
        switch l {
        case .nobody: return "Stell dich vor den Spiegel, Rückkamera zum Spiegel"
        case .closer: return "Geh etwas näher ran"
        case .back: return "Geh ein Stück zurück"
        // Du bist zu weit rechts im Bild, also muss das iPhone nach rechts
        case .right: return "iPhone etwas nach rechts"
        case .left: return "iPhone etwas nach links"
        case .down: return "iPhone etwas tiefer"
        case .up: return "iPhone etwas höher"
        case .pose: return "Stell dich genau in die Linie"
        case .good: return "Stillhalten"
        }
    }
}
