import Foundation

/// Die letzten Nächte eines Wertes, fertig zum Zeichnen. Kennt keine Oberfläche, damit sich alles testen und vorher ansehen lässt.
struct WarnPlot: Equatable {
    struct Spot: Equatable {
        var x: Double
        var y: Double
    }

    struct Dot: Equatable {
        /// Die wievielte Nacht, von links
        var slot: Int
        var at: Spot
        /// Außerhalb des Normalbereichs: wie weit weg vom Streifen, nach oben negativ. 0 heißt: mittendrin
        var out: Double
    }

    /// Ein Stück Kurve bis zum nächsten Punkt
    struct Bend: Equatable {
        var a: Spot
        var b: Spot
        var to: Spot
    }

    /// Ober- und Unterkante des hellen Streifens. nil: noch kein Normalbereich
    var top: Double?
    var bottom: Double?
    var dots: [Dot]
    /// Nächte am Stück. Fehlt eine, bleibt eine Lücke.
    var runs: [(start: Spot, bends: [Bend])]
    /// Mitte jeder Nacht, auch wenn sie fehlt
    var columns: [Double]

    static func == (l: WarnPlot, r: WarnPlot) -> Bool { l.top == r.top && l.bottom == r.bottom && l.dots == r.dots && l.columns == r.columns }

    /// low und high: Grenzen des Normalbereichs. side: Rand links und rechts, damit der letzte Punkt nicht anstößt.
    init(_ values: [Double?], low: Double?, high: Double?, width: Double, height: Double, side: Double = 9) {
        let v = values.compactMap { $0 }, n = max(2, values.count)
        // Ohne Ausreißer nimmt der Streifen die mittlere Hälfte ein. So sieht man sofort, wenn etwas herausragt.
        let lo = low ?? v.min() ?? 0, hi = high ?? v.max() ?? 1, air = max(0.0001, hi - lo) * (low == nil ? 0.9 : 0.5)
        let floor = min(lo - air, (v.min() ?? lo) - air * 0.45), roof = max(hi + air, (v.max() ?? hi) + air * 0.45)
        func y(_ x: Double) -> Double { height * (1 - (x - floor) / (roof - floor)) }
        columns = values.indices.map { side + (width - 2 * side) * Double($0) / Double(n - 1) }
        top = high.map(y)
        bottom = low.map(y)
        var dots: [Dot] = []
        for (i, x) in values.enumerated() {
            guard let x else { continue }
            var out = 0.0
            if let high, x > high { out = y(x) - y(high) }
            if let low, x < low { out = y(x) - y(low) }
            dots.append(Dot(slot: i, at: Spot(x: columns[i], y: y(x)), out: out))
        }
        self.dots = dots
        var groups: [[Dot]] = []
        for d in dots {
            if let l = groups.last?.last, d.slot - l.slot == 1 { groups[groups.count - 1].append(d) } else { groups.append([d]) }
        }
        runs = groups.map { (start: $0[0].at, bends: Self.smooth($0.map(\.at))) }
    }

    /// Weiche Linie, die nie über einen Punkt hinausschießt (Fritsch und Carlson)
    static func smooth(_ p: [Spot]) -> [Bend] {
        guard p.count > 1 else { return [] }
        let slope = zip(p, p.dropFirst()).map { ($1.y - $0.y) / max(0.0001, $1.x - $0.x) }
        var m = p.indices.map { i -> Double in
            if i == 0 { return slope[0] }
            if i == p.count - 1 { return slope[i - 1] }
            return slope[i - 1] * slope[i] <= 0 ? 0 : (slope[i - 1] + slope[i]) / 2
        }
        for i in slope.indices {
            guard slope[i] != 0 else {
                m[i] = 0
                m[i + 1] = 0
                continue
            }
            let a = m[i] / slope[i], b = m[i + 1] / slope[i], s = a * a + b * b
            if s > 9 {
                m[i] = 3 * a / s.squareRoot() * slope[i]
                m[i + 1] = 3 * b / s.squareRoot() * slope[i]
            }
        }
        return slope.indices.map { i in
            let h = (p[i + 1].x - p[i].x) / 3
            return Bend(a: Spot(x: p[i].x + h, y: p[i].y + m[i] * h), b: Spot(x: p[i + 1].x - h, y: p[i + 1].y - m[i + 1] * h), to: p[i + 1])
        }
    }

    /// Welche Nacht liegt unter dem Finger?
    static func slot(_ x: Double, width: Double, count: Int, side: Double = 9) -> Int {
        let t = (x - side) / max(1, width - 2 * side) * Double(count - 1)
        return min(count - 1, max(0, Int(t.rounded())))
    }
}
