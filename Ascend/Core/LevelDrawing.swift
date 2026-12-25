import Foundation

/// Eine fertige Zeichnung: Flächen, Linien und Licht, von hinten nach vorn. Kennt keine Oberfläche, gemalt wird in LevelView.
struct Drawing {
    enum Tint: String { case white, black, core, gain, glow, ember, dusk, deep }

    struct Stop {
        var tint: Tint
        var alpha: Double
        var at: Double
        init(_ tint: Tint, _ alpha: Double, _ at: Double) { (self.tint, self.alpha, self.at) = (tint, min(1, max(0, alpha)), at) }
    }

    enum Fill {
        case flat(Tint, Double)
        /// Verlauf von einem Punkt zum anderen
        case fade([Stop], from: Pt, to: Pt)
        /// Von der Mitte nach außen: Mitte und Radius
        case round([Stop], Pt, Double)
    }

    enum Step {
        case area([Pt], Fill)
        case line([Pt], Fill, Double)
        case ball(Pt, Double, Fill)
        case ring(Pt, Double, Fill, Double)
        /// Licht, das sich addiert: Mitte, Radius, Dehnung quer und hoch. Mit einer Fläche fällt es nur darauf.
        case light(Pt, Double, Double, Double, [Stop], on: [Pt]? = nil)
    }

    var steps: [Step] = []
}

/// Umriss eines Bergs. Der Gipfel liegt bei (0, 1), eine Einheit ist seine Höhe. Links führt der Weg hinauf, rechts geht es wieder runter.
struct Outline {
    /// Weg vom Tal bis zum Gipfel und die Rückseite, als Ecken
    var way: [Pt]
    var back: [Pt]
    /// Linien, die oben anfangen und verblassen: Grate nach vorn, am Everest auch die Schneefahne
    var spines: [[Pt]]
    /// Was oben steht: Ruine, Turm oder Mast, als geschlossene Umrisse
    var sign: [[Pt]]
    /// Wald und Schnee sind rund, Fels ist kantig. 0…1
    var rock: Double

    private init(rock: Double, _ way: [Double], _ back: [Double], _ spines: [[Double]] = [], sign: [[Double]] = []) {
        func pairs(_ v: [Double]) -> [Pt] { stride(from: 0, to: v.count - 1, by: 2).map { Pt(x: v[$0], y: v[$0 + 1]) } }
        (self.way, self.back, self.spines, self.sign, self.rock) = (pairs(way), [Pt(x: 0, y: 1)] + pairs(back), spines.map(pairs), sign.map(pairs), rock)
    }

    /// Hier fängt der Weg an, links davon liegt das Tal
    static let foot = -1.18
    private static let valley = [Pt(x: -1.6, y: -0.1), Pt(x: -0.95, y: -0.098), Pt(x: -0.5, y: -0.088), Pt(x: -0.2, y: -0.052)]
    /// So viele Punkte liegen auf dem Grat zwischen zwei Ecken
    static let fine = 10
    /// Wo auf `whole` der Fuß und der Gipfel sind, gezählt in Punkten von `ridge`
    static let start = valley.count * fine
    var peak: Int { Self.start + (way.count - 1) * Self.fine }

    /// In der Reihenfolge von `Peak.all`, so wie man sie von einer Seite sieht
    static let all: [Outline] = [
        // Drachenfels: oben die Ruine, dahinter geht das Siebengebirge weiter
        Outline(rock: 0.22, [-1.18, 0, -0.98, 0.03, -0.8, 0.08, -0.64, 0.17, -0.5, 0.3, -0.38, 0.46, -0.27, 0.66, -0.17, 0.83, -0.09, 0.95, 0, 1],
                [0.09, 0.985, 0.15, 0.9, 0.22, 0.75, 0.28, 0.68, 0.36, 0.7, 0.45, 0.74, 0.55, 0.68, 0.75, 0.48],
                sign: [[0.03, 0.97, 0.03, 1.055, 0.045, 1.075, 0.053, 1.05, 0.061, 1.05, 0.061, 1.1, 0.075, 1.115, 0.087, 1.095, 0.087, 1.03, 0.099, 1.02, 0.099, 0.95]]),
        // Kahler Asten: breite Kuppe mit dem Turm
        Outline(rock: 0.05, [-1.18, 0, -1, 0.12, -0.8, 0.32, -0.6, 0.54, -0.42, 0.73, -0.24, 0.89, -0.1, 0.97, 0, 1], [0.15, 0.985, 0.32, 0.93, 0.53, 0.82, 0.75, 0.68],
                sign: [[0.08, 0.98, 0.08, 1.02, 0.1, 1.02, 0.1, 1.095, 0.135, 1.095, 0.135, 1.03, 0.175, 1.03, 0.175, 0.97]]),
        // Brocken: oben ganz flach, mit dem Sendemast
        Outline(rock: 0.05, [-1.18, 0, -1.05, 0.1, -0.85, 0.34, -0.66, 0.6, -0.5, 0.78, -0.34, 0.9, -0.16, 0.975, 0, 1], [0.2, 0.99, 0.38, 0.94, 0.53, 0.86, 0.75, 0.7],
                sign: [[0.055, 0.98, 0.055, 1.035, 0.09, 1.035, 0.09, 0.98], [0.128, 0.98, 0.133, 1.08, 0.1355, 1.15, 0.138, 1.08, 0.143, 0.98]]),
        // Feldberg: erst der Seebuck mit dem Turm, dann der Gipfel
        Outline(rock: 0.05, [-1.18, 0, -1, 0.16, -0.8, 0.42, -0.62, 0.66, -0.46, 0.82, -0.34, 0.872, -0.22, 0.862, -0.1, 0.93, 0, 1], [0.15, 0.99, 0.33, 0.9, 0.53, 0.74, 0.75, 0.56],
                sign: [[-0.355, 0.86, -0.35, 0.94, -0.36, 0.95, -0.352, 0.965, -0.345, 1.02, -0.338, 0.965, -0.33, 0.95, -0.34, 0.94, -0.335, 0.86]]),
        // Watzmann, vom Jenner aus: rechts die Kinder und die Frau
        Outline(rock: 0.8, [-1.18, 0, -0.95, 0.13, -0.78, 0.27, -0.6, 0.45, -0.45, 0.62, -0.32, 0.77, -0.22, 0.9, -0.14, 0.95, -0.07, 0.93, 0, 1],
                [0.05, 0.955, 0.09, 0.97, 0.15, 0.76, 0.19, 0.64, 0.21, 0.685, 0.235, 0.615, 0.255, 0.655, 0.28, 0.6, 0.3, 0.635, 0.325, 0.61, 0.37, 0.71, 0.41, 0.8, 0.46, 0.7, 0.53, 0.56, 0.75, 0.34],
                [[0, 1, 0.025, 0.88, 0.01, 0.8, 0.055, 0.66, 0.045, 0.58, 0.1, 0.42], [-0.14, 0.95, -0.125, 0.85, -0.155, 0.76, -0.13, 0.64, -0.17, 0.5], [0.09, 0.97, 0.1, 0.85, 0.135, 0.74, 0.13, 0.66], [0.41, 0.8, 0.4, 0.7, 0.425, 0.62, 0.41, 0.52]]),
        // Zugspitze: langer Grat, rechts der Schneefernerkopf
        Outline(rock: 0.75, [-1.18, 0, -1, 0.12, -0.86, 0.3, -0.75, 0.42, -0.67, 0.415, -0.57, 0.53, -0.49, 0.525, -0.35, 0.68, -0.2, 0.82, -0.08, 0.95, 0, 1],
                [0.09, 0.965, 0.17, 0.9, 0.27, 0.93, 0.38, 0.82, 0.53, 0.62, 0.75, 0.44],
                [[0, 1, 0.02, 0.9, 0.005, 0.82, 0.05, 0.68, 0.04, 0.6, 0.085, 0.45], [-0.35, 0.68, -0.335, 0.6, -0.35, 0.53, -0.31, 0.42, -0.32, 0.34], [0.27, 0.93, 0.28, 0.82, 0.26, 0.74, 0.3, 0.6, 0.295, 0.52], [-0.75, 0.42, -0.73, 0.34, -0.74, 0.28, -0.71, 0.2]]),
        // Großglockner: kurz vor dem Gipfel der Kleinglockner
        Outline(rock: 0.85, [-1.18, 0, -0.9, 0.14, -0.7, 0.3, -0.52, 0.42, -0.4, 0.58, -0.26, 0.74, -0.15, 0.9, -0.085, 0.965, -0.055, 0.935, 0, 1],
                [0.05, 0.93, 0.12, 0.78, 0.2, 0.7, 0.29, 0.665, 0.35, 0.695, 0.44, 0.55, 0.58, 0.42, 0.75, 0.32],
                [[0, 1, -0.01, 0.88, 0.015, 0.79, -0.01, 0.68, 0.03, 0.52, 0.02, 0.44, 0.06, 0.3], [-0.26, 0.74, -0.24, 0.64, -0.255, 0.57, -0.215, 0.44, -0.225, 0.36], [0.35, 0.695, 0.345, 0.6, 0.37, 0.52, 0.36, 0.42]]),
        // Matterhorn: die Schulter, der schiefe Kopf und vorn der Hörnligrat
        Outline(rock: 0.7, [-1.18, 0, -0.95, 0.06, -0.7, 0.15, -0.5, 0.27, -0.36, 0.42, -0.26, 0.6, -0.2, 0.72, -0.15, 0.765, -0.1, 0.88, -0.05, 0.965, 0, 1],
                [0.055, 0.99, 0.082, 0.93, 0.078, 0.86, 0.13, 0.74, 0.2, 0.58, 0.29, 0.42, 0.4, 0.3, 0.55, 0.22, 0.75, 0.16],
                [[0, 1, -0.015, 0.9, 0.005, 0.82, -0.02, 0.7, -0.01, 0.62, -0.055, 0.45, -0.05, 0.36, -0.1, 0.18, -0.09, 0.1], [-0.2, 0.72, -0.185, 0.62, -0.205, 0.54, -0.185, 0.42]]),
        // Mont Blanc: lauter runde Schneekuppen
        Outline(rock: 0.3, [-1.18, 0, -1, 0.19, -0.86, 0.35, -0.74, 0.49, -0.64, 0.545, -0.55, 0.55, -0.42, 0.69, -0.33, 0.745, -0.25, 0.755, -0.13, 0.905, -0.05, 0.985, 0, 1],
                [0.09, 0.97, 0.19, 0.875, 0.27, 0.835, 0.35, 0.84, 0.45, 0.77, 0.56, 0.6, 0.75, 0.38],
                [[0, 1, 0.015, 0.9, 0, 0.82, 0.045, 0.68, 0.04, 0.58], [-0.33, 0.745, -0.31, 0.65, -0.325, 0.57, -0.29, 0.46], [0.35, 0.84, 0.345, 0.74, 0.375, 0.64, 0.365, 0.55]]),
        // Elbrus: zwei Gipfel, fast gleich hoch
        Outline(rock: 0.12, [-1.18, 0, -0.95, 0.2, -0.72, 0.44, -0.5, 0.66, -0.32, 0.83, -0.16, 0.955, -0.05, 0.995, 0, 1],
                [0.07, 0.97, 0.15, 0.89, 0.205, 0.865, 0.27, 0.895, 0.34, 0.965, 0.4, 0.98, 0.47, 0.94, 0.58, 0.8, 0.75, 0.58],
                [[-0.05, 0.995, -0.07, 0.9, -0.06, 0.82, -0.085, 0.72], [0.4, 0.98, 0.385, 0.88, 0.4, 0.8, 0.38, 0.7]]),
        // Kilimandscharo: flach wie ein Tisch, mit Eis am Rand
        Outline(rock: 0.2, [-1.18, 0, -1, 0.17, -0.8, 0.38, -0.6, 0.6, -0.44, 0.78, -0.33, 0.9, -0.27, 0.955, -0.2, 0.965, -0.12, 0.975, -0.06, 0.99, 0, 1],
                [0.1, 0.985, 0.22, 0.975, 0.3, 0.965, 0.35, 0.92, 0.43, 0.82, 0.55, 0.68, 0.75, 0.48],
                [[-0.27, 0.955, -0.3, 0.87, -0.29, 0.8], [-0.1, 0.98, -0.115, 0.89, -0.1, 0.82], [0.1, 0.985, 0.105, 0.88, 0.12, 0.8], [0.27, 0.97, 0.29, 0.88, 0.285, 0.8]]),
        // Denali: breit, links der Nordgipfel
        Outline(rock: 0.6, [-1.18, 0, -1, 0.14, -0.82, 0.36, -0.66, 0.5, -0.5, 0.7, -0.4, 0.86, -0.33, 0.9, -0.25, 0.86, -0.14, 0.9, -0.06, 0.98, 0, 1],
                [0.08, 0.96, 0.16, 0.86, 0.28, 0.74, 0.38, 0.66, 0.5, 0.5, 0.75, 0.3],
                [[0, 1, 0.02, 0.88, 0, 0.78, 0.05, 0.62, 0.04, 0.54, 0.09, 0.4], [-0.33, 0.9, -0.31, 0.79, -0.33, 0.71, -0.285, 0.56, -0.295, 0.47], [0.28, 0.74, 0.275, 0.64, 0.3, 0.56, 0.29, 0.46]]),
        // Aconcagua: ein Klotz mit langem Grat
        Outline(rock: 0.65, [-1.18, 0, -1, 0.12, -0.8, 0.32, -0.64, 0.54, -0.5, 0.66, -0.4, 0.8, -0.3, 0.88, -0.2, 0.93, -0.12, 0.915, -0.05, 0.97, 0, 1],
                [0.07, 0.98, 0.14, 0.86, 0.24, 0.76, 0.36, 0.62, 0.53, 0.44, 0.75, 0.32],
                [[0, 1, 0.01, 0.89, -0.005, 0.81, 0.04, 0.66, 0.03, 0.57, 0.07, 0.44], [-0.2, 0.93, -0.185, 0.83, -0.2, 0.75, -0.155, 0.6, -0.165, 0.5], [-0.5, 0.66, -0.475, 0.56, -0.49, 0.5, -0.455, 0.4], [0.24, 0.76, 0.235, 0.66, 0.26, 0.57, 0.25, 0.48]]),
        // K2: eine Pyramide
        Outline(rock: 0.7, [-1.18, 0, -0.95, 0.1, -0.75, 0.25, -0.56, 0.42, -0.4, 0.58, -0.28, 0.7, -0.2, 0.8, -0.1, 0.9, 0, 1],
                [0.1, 0.86, 0.2, 0.7, 0.3, 0.56, 0.42, 0.4, 0.55, 0.28, 0.75, 0.18],
                [[0, 1, 0.015, 0.88, 0, 0.8, 0.04, 0.64, 0.03, 0.55, 0.075, 0.38, 0.065, 0.28], [-0.28, 0.7, -0.26, 0.6, -0.275, 0.52, -0.235, 0.38, -0.245, 0.3], [0.2, 0.7, 0.195, 0.6, 0.22, 0.52, 0.21, 0.42]]),
        // Mount Everest: Westschulter, Gipfel, Südsattel und Lhotse. Am Gipfel weht fast immer eine Schneefahne.
        Outline(rock: 0.7, [-1.18, 0, -0.98, 0.16, -0.8, 0.34, -0.66, 0.52, -0.54, 0.62, -0.42, 0.655, -0.3, 0.74, -0.16, 0.88, 0, 1],
                [0.08, 0.92, 0.16, 0.82, 0.23, 0.73, 0.29, 0.72, 0.36, 0.83, 0.41, 0.87, 0.47, 0.82, 0.57, 0.66, 0.75, 0.48],
                [[0, 1, 0.01, 0.89, -0.01, 0.8, 0.03, 0.65, 0.02, 0.57, 0.06, 0.43], [-0.54, 0.62, -0.52, 0.53, -0.535, 0.46, -0.495, 0.34, -0.505, 0.26], [0.41, 0.87, 0.405, 0.77, 0.43, 0.68, 0.42, 0.58, 0.45, 0.48],
                 [0.03, 1.005, 0.12, 1.035, 0.21, 1.03, 0.34, 1.06], [0.04, 0.985, 0.13, 1.005, 0.2, 0.995, 0.28, 1.01]]),
    ]

    /// Der ganze Berg, auf beiden Seiten bis ins Tal
    var whole: [Pt] {
        let a = back[back.count - 2], end = back[back.count - 1], run = end.y / max(0.7, (a.y - end.y) / max(0.01, end.x - a.x))
        var out = Self.valley.map { Pt(x: Self.foot + $0.x, y: $0.y) } + way
        out += back.dropFirst()
        out += [Pt(x: end.x + run * 0.7, y: end.y * 0.36), Pt(x: end.x + run * 1.3, y: end.y * 0.1), Pt(x: end.x + run * 2, y: 0)]
        return out
    }

    /// Klein für die Liste: der Grat in einem Feld dieser Größe, von links nach rechts
    static func small(_ index: Int, width: Double, height: Double) -> [Pt] {
        let o = all[index], tall = height - 2
        return ridge(o.whole, rock: o.rock, seed: index + 1).map { Pt(x: width * 0.54 + $0.x * tall, y: height - $0.y * tall) }.filter { $0.x >= -2 && $0.x <= width + 2 }
    }

    /// Aus den Ecken wird ein Grat. seed hält ihn jedes Mal gleich.
    static func ridge(_ p: [Pt], rock: Double, seed: Int) -> [Pt] {
        var dice = Dice(UInt64(seed)), out: [Pt] = []
        for i in 0..<max(0, p.count - 1) {
            let a = p[max(0, i - 1)], b = p[i], c = p[i + 1], d = p[min(p.count - 1, i + 2)]
            // Fels bricht zwischen zwei Ecken noch einmal um, Wald und Schnee nicht
            let kink = dice.sym() * 0.09 * rock * (c - b).length, turn = 0.35 + 0.15 * dice.sym()
            for k in 0..<fine {
                let t = Double(k) / Double(fine), t2 = t * t, t3 = t2 * t
                let soft = (b * 2 + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * t2 + (b * 3 - a - c * 3 + d) * t3) * 0.5
                var hard = b + (c - b) * t
                hard.y += kink * (t < turn ? t / turn : (1 - t) / (1 - turn))
                out.append(soft * (1 - rock) + hard * rock)
            }
        }
        return out + p.suffix(1)
    }
}

/// Berge im ersten Licht. Als Kette: vorn der nächste mit deinem Weg, links dahinter die geschafften. Oder einer allein, wenn du oben bist.
struct Panorama {
    /// Ein Berg, fertig hingestellt
    private struct Hill {
        var line: [Pt]
        /// Der Gipfel, und wo auf dem Grat er liegt
        var top: Pt
        var peak: Int
        var spines: [[Pt]]
        var sign: [[Pt]]

        init(_ o: Outline, seed: Int, _ place: (Pt) -> Pt) {
            line = Outline.ridge(o.whole, rock: o.rock, seed: seed).map(place)
            peak = o.peak
            top = line[o.peak]
            spines = o.spines.enumerated().map { i, s in Outline.ridge(s, rock: max(0.4, o.rock), seed: seed * 10 + i).map(place) }
            sign = o.sign.map { $0.map(place) }
        }
    }

    let width: Double
    let height: Double
    let summit: Pt
    /// Fuß der Berge
    let base: Double
    /// Hier drüber ist Platz für den Namen, auch wenn oben ein Turm steht
    let roof: Double
    /// Der Weg vom linken Rand bis zum Gipfel, und wo darauf das Stück anfängt
    private let path: [Pt]
    private let begin: Int
    /// Länge des Wegs bis zu jedem Punkt, ab dem Fuß
    private let reach: [Double]
    private let main: Hill
    /// Die geschafften, von hinten nach vorn
    private let far: [Hill]

    /// number: Level ab 1. top: so weit von oben liegt der Gipfel
    init(level number: Int, width: Double, height: Double, top: Double, alone: Bool = false) {
        // Beim ersten Aufbau meldet SwiftUI manchmal noch keine Breite
        let width = max(200, width)
        let base = height - 34, tall = base - top, high = width * (alone ? 0.5 : 0.745), start = width * (alone ? 0.02 : 0.165)
        let n = max(1, number) - 1, count = Outline.all.count, i = n % count, stretch = (high - start) / -Outline.foot
        let hill = Hill(Outline.all[i], seed: i + 1) { p in Pt(x: high + p.x * (p.x < 0 ? stretch : tall), y: base - p.y * tall) }
        (self.width, self.height, self.base, main, summit) = (width, height, base, hill, hill.top)
        roof = hill.sign.joined().filter { abs($0.x - hill.top.x) < 48 }.map(\.y).reduce(hill.top.y - 6, min)
        let first = min(Outline.start, hill.line.lastIndex { $0.x <= 0 } ?? 0)
        path = Array(hill.line[first...hill.peak])
        begin = Outline.start - first
        let way = hill.line[Outline.start...hill.peak]
        reach = zip(way, way.dropFirst()).reduce(into: [0]) { sum, p in sum.append(sum[sum.count - 1] + (p.1 - p.0).length) }
        // Der letzte steht am nächsten, die davor werden kleiner und verschwinden im Dunst
        far = alone ? [] : (max(0, n - 4)..<n).map { k in
            let back = n - 1 - k, h = tall * [0.5, 0.41, 0.31, 0.23][back], x = width * [0.335, 0.185, 0.075, -0.01][back]
            return Hill(Outline.all[k % count], seed: k % count + 1) { p in Pt(x: x + p.x * h * 1.05, y: base + 4 - p.y * h) }
        }
    }

    /// Der Punkt auf dem Weg, 0 am Fuß, 1 auf dem Gipfel, und die Stelle dahinter
    private func spot(_ share: Double) -> (at: Pt, next: Int) {
        let goal = reach[reach.count - 1] * min(1, max(0, share)), i = max(1, reach.firstIndex { $0 >= goal } ?? reach.count - 1)
        let a = path[begin + i - 1], b = path[begin + i], t = (goal - reach[i - 1]) / max(1e-9, reach[i] - reach[i - 1])
        return (a + (b - a) * t, begin + i)
    }

    func dot(_ share: Double) -> Pt { spot(share).at }

    func drawing(_ share: Double, flare: Double = 0) -> Drawing {
        var out: [Drawing.Step] = []
        let (dot, next) = spot(share), k = 0.72 + 0.4 * share + 0.36 * flare, floor = height + 2
        /// Erstes Licht am Himmel. Die Mitte ist hell und rötlich, sonst wird es gelb. on: Dunst vor einem Berg
        func sky(_ part: Double, on area: [Pt]? = nil) {
            let a = k * part
            out.append(.light(Pt(x: dot.x, y: dot.y + 8), 300, 1.25, 0.92, [.init(.ember, 0.56 * a, 0), .init(.ember, 0.36 * a, 0.18), .init(.dusk, 0.27 * a, 0.42), .init(.deep, 0.16 * a, 0.7), .init(.deep, 0, 1)], on: area))
            out.append(.light(Pt(x: dot.x, y: dot.y + 4), 130 * (1 + 0.35 * flare), 1.5, 0.8, [.init(.core, 0.85 * a, 0), .init(.gain, 0.55 * a, 0.1), .init(.glow, 0.33 * a, 0.27), .init(.ember, 0.11 * a, 0.62), .init(.ember, 0, 1)], on: area))
        }
        func body(_ line: [Pt]) -> [Pt] { line + [Pt(x: line[line.count - 1].x, y: floor), Pt(x: line[0].x, y: floor)] }
        sky(1)
        for (i, h) in far.enumerated() {
            // Je weiter weg, desto mehr Dunst liegt davor
            let near = Double(i + 1 + 4 - far.count) / 4, area = body(h.line)
            let rim = Drawing.Fill.fade([.init(.white, 0.14 + 0.36 * near, 0), .init(.white, 0, 1)], from: h.top, to: Pt(x: h.top.x, y: base - 4))
            for s in h.sign { out += [.area(s, .flat(.black, 1)), .line(s, rim, 0.9)] }
            out.append(.area(area, .flat(.black, 1)))
            sky(0.62 - 0.36 * near, on: area)
            for s in h.spines { out.append(.line(s, .fade([.init(.white, 0.16 * near, 0), .init(.white, 0, 1)], from: s[0], to: s[s.count - 1]), 0.8)) }
            out.append(.line(h.line, rim, 1))
            out.append(.ball(h.top, 1.2 + 1.2 * near, .flat(.white, 0.3 + 0.65 * near)))
        }
        // Dein Berg
        let back = Array(main.line[main.peak...])
        for s in main.sign { out += [.area(s, .flat(.black, 1)), .line(s, .flat(.white, 0.42), 1)] }
        out.append(.area(body([Pt(x: -2, y: path[0].y)] + path + back), .flat(.black, 1)))
        for s in main.spines { out.append(.line(s, .fade([.init(.white, 0.24, 0), .init(.white, 0.13, 0.5), .init(.white, 0, 1)], from: s[0], to: s[s.count - 1]), 1)) }
        out.append(.line(back, .fade([.init(.white, 0.32, 0), .init(.white, 0.14, 1)], from: summit, to: Pt(x: width, y: summit.y)), 1.2))
        out.append(.line([dot] + path[next...], .fade([.init(.gain, 0.9, 0), .init(.white, 0.42, 0.25), .init(.white, 0.32, 1)], from: dot, to: Pt(x: max(summit.x, dot.x + 1), y: dot.y)), 1.2))
        out.append(.line(path[..<next] + [dot], .fade([.init(.white, 0, 0), .init(.white, 0.75, 0.5), .init(.white, 1, 1)], from: Pt(x: 0, y: 0), to: Pt(x: max(60, dot.x), y: 0)), 3))
        out.append(.ball(summit, 4.5, .flat(.black, 1)))
        out.append(.ring(summit, 4.5, .flat(.white, 0.65), 1.5))
        // Du: Pfirsich mit hellem Kern
        let r = 6.5 + 1.5 * flare
        out.append(.light(dot, 22 + 12 * flare, 1, 1, [.init(.gain, 0.7, 0), .init(.gain, 0.55, 0.3), .init(.gain, 0.16, 0.62), .init(.gain, 0, 1)]))
        out.append(.ball(dot, r, .round([.init(.core, 1, 0), .init(.core, 1, 0.2), .init(.gain, 1, 1)], dot, r)))
        return Drawing(steps: out)
    }
}
