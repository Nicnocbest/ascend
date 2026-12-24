import Foundation

/// Ein neutraler Kopf aus feinen Linien, von vorne und im Profil. Er zeigt, wie das Foto aussehen soll, solange es noch keins gibt.
/// Maße in cm, y nach unten. Von vorne liegt der Nullpunkt zwischen den Augen, im Profil am Ohr.
struct Bust {
    /// Ein Punkt der Linie: wohin sie dort läuft (0 rechts, 90 unten) und wie weich sie ankommt und weiterläuft
    private struct Knot {
        var p: Pt, way: Double, back: Double, on: Double
        init(_ x: Double, _ y: Double, _ way: Double, _ back: Double, _ on: Double) { p = Pt(x: x, y: y); self.way = way; self.back = back; self.on = on }
        func step(_ d: Double) -> Pt { Pt(x: p.x + cos(way * .pi / 180) * d, y: p.y + sin(way * .pi / 180) * d) }
    }

    /// Eine Linie aus Bögen: Anfang, dann immer zwei Griffe und das Ende
    struct Line: Equatable {
        struct Bow: Equatable { var a: Pt; var b: Pt; var end: Pt }
        var start: Pt
        var bows: [Bow]
    }

    /// Linien, die gleich hell und gleich dick sind
    struct Layer {
        var lines: [Line]
        /// Deckkraft. Die Umrisse laufen nach unten aus, siehe fade.
        var light: Double
        var width: Double
        var outline = false
    }

    var layers: [Layer]
    /// Mitte, oberer Rand und zwischen welchen Höhen die Umrisse auslaufen
    var middle: Double
    var top: Double
    var fade: (from: Double, to: Double)

    init(_ a: Angle) {
        let front = a == .front, flips: [Double] = front ? [1, -1] : [a == .left ? 1 : -1]
        layers = (front ? Self.face : Self.profile).map { s in
            Layer(lines: flips.flatMap { f in s.lines.map { Self.line($0, flip: f) } }, light: s.light, width: s.width, outline: s.light > 0.9)
        }
        middle = front ? 0 : flips[0] * -1.3
        top = front ? -11.35 : -13
        fade = front ? (10.5, 18.2) : (10, 18.6)
    }

    private static func line(_ k: [Knot], flip: Double) -> Line {
        func at(_ p: Pt) -> Pt { Pt(x: p.x * flip, y: p.y) }
        return Line(start: at(k[0].p), bows: zip(k, k.dropFirst()).map { a, b in Line.Bow(a: at(a.step(a.on)), b: at(b.step(-b.back)), end: at(b.p)) })
    }

    private struct Sketch { var lines: [[Knot]]; var light: Double; var width: Double }

    /// Rechte Hälfte, die linke ist gespiegelt
    private static let face: [Sketch] = [
        Sketch(lines: [
            [Knot(0, -11.35, 0, 0, 4.1), Knot(7.35, -3.9, 91, 4.2, 2.1), Knot(6.95, 2.2, 96, 2.1, 1.9), Knot(5.35, 7.75, 117, 2.0, 1.6), Knot(2.3, 11.15, 156, 1.5, 0.8), Knot(0, 11.65, 180, 0.9, 0)],
            [Knot(4.7, 9.0, 91, 0, 2.0), Knot(5.5, 13.6, 62, 1.6, 1.5), Knot(14.5, 18.2, 21, 5.6, 0)],
        ], light: 0.92, width: 1.8),
        Sketch(lines: [
            [Knot(7.2, -0.9, -60, 0, 0.6), Knot(8.4, -1.25, 46, 0.55, 0.7), Knot(8.15, 2.0, 104, 1.3, 0.7), Knot(7.05, 3.4, 196, 0.6, 0)],
            [Knot(1.75, 0.3, -42, 0, 0.8), Knot(4.65, 0.15, 40, 1.0, 0)],
        ], light: 0.62, width: 1.5),
        Sketch(lines: [
            [Knot(1.6, -2.3, -18, 0, 0.9), Knot(5.1, -2.05, 28, 1.3, 0)],
            [Knot(1.62, 4.0, 86, 0, 0.4), Knot(1.0, 4.95, 196, 0.5, 0.35), Knot(0, 5.15, 180, 0.5, 0)],
            [Knot(2.4, 7.75, 190, 0, 0.8), Knot(0, 7.8, 180, 0.8, 0)],
        ], light: 0.48, width: 1.5),
        Sketch(lines: [
            [Knot(2.05, 0.55, 28, 0, 0.6), Knot(4.5, 0.4, -28, 0.7, 0)],
            [Knot(1.05, 9.05, 166, 0, 0.4), Knot(0, 9.2, 180, 0.5, 0)],
        ], light: 0.28, width: 1.2),
    ]

    /// Nase nach links
    private static let throat = [
        Knot(-2.9, 19.4, -104, 0, 2.4), Knot(-4.5, 13.3, -100, 2.2, 1.0), Knot(-5.9, 11.35, -170, 1.05, 0.9), Knot(-8.3, 11.0, -172, 0.9, 1.15),
        Knot(-10.3, 9.3, -90, 1.05, 0.55), Knot(-9.95, 7.7, -88, 0.55, 0.4), Knot(-10.75, 6.6, -94, 0.5, 0.4), Knot(-10.45, 5.9, -48, 0.2, 0),
    ]
    private static let crown = [
        Knot(-10.45, 5.9, -150, 0, 0.3), Knot(-11.1, 5.05, -84, 0.45, 0.5), Knot(-10.75, 3.7, -90, 0.5, 0.35), Knot(-11.45, 3.05, 188, 0.45, 0.4),
        Knot(-12.5, 2.25, -90, 0.5, 0.55), Knot(-11.4, 0.15, -64, 0.9, 0.9), Knot(-10.4, -2.1, -88, 0.8, 0.7), Knot(-10.75, -4.1, -94, 0.8, 3.3),
        Knot(-1.2, -13.0, 0, 5.6, 5.8), Knot(9.5, -3.9, 92, 4.9, 2.5), Knot(7.3, 3.1, 110, 2.2, 1.6), Knot(6.2, 8.4, 90, 1.9, 2.6), Knot(13.2, 17.6, 27, 4.8, 0),
    ]
    private static let ear = [Knot(-0.35, -0.7, -102, 0, 1.0), Knot(1.0, -3.25, -4, 0.95, 1.35), Knot(3.05, -1.15, 98, 1.15, 1.5), Knot(0.55, 3.0, 176, 1.35, 0.5), Knot(-0.3, 2.05, -84, 0.5, 0)]
    private static let shell = [Knot(0.5, -1.5, -60, 0, 0.6), Knot(1.95, -1.35, 86, 0.75, 0.8), Knot(0.85, 1.15, 150, 0.8, 0)]
    private static let brow = [Knot(-9.95, -3.25, -22, 0, 0.6), Knot(-7.3, -3.55, 14, 1.0, 0)]
    private static let lid = [Knot(-9.45, -1.25, -28, 0, 0.55), Knot(-7.5, -0.7, 40, 0.75, 0)]
    private static let wing = [Knot(-10.45, 1.75, 52, 0, 0.45), Knot(-10.35, 3.05, 165, 0.6, 0.35), Knot(-11.05, 2.85, -150, 0.25, 0)]
    private static let mouth = [Knot(-10.45, 5.9, 6, 0, 0.6), Knot(-8.95, 6.0, 16, 0.5, 0)]

    private static let profile: [Sketch] = [
        Sketch(lines: [throat, crown], light: 0.92, width: 1.8),
        Sketch(lines: [ear, lid], light: 0.68, width: 1.6),
        Sketch(lines: [brow, wing, mouth], light: 0.46, width: 1.4),
        Sketch(lines: [shell, [Knot(0.35, 4.1, 98, 0, 1.4), Knot(-1.6, 7.6, 138, 1.3, 1.6), Knot(-6.6, 10.25, 166, 2.0, 0)], [Knot(-9.2, -0.45, 10, 0, 0.4), Knot(-7.7, -0.65, -24, 0.5, 0)]], light: 0.3, width: 1.3),
    ]

    /// Einzelne Linien des Profils, damit die gezeichneten Beispielfotos dieselbe Form haben
    enum Piece { case throat, crown, ear, shell, brow, lid, wing, mouth }

    static func piece(_ p: Piece) -> Line {
        switch p {
        case .throat: return line(throat, flip: 1)
        case .crown: return line(crown, flip: 1)
        case .ear: return line(ear, flip: 1)
        case .shell: return line(shell, flip: 1)
        case .brow: return line(brow, flip: 1)
        case .lid: return line(lid, flip: 1)
        case .wing: return line(wing, flip: 1)
        case .mouth: return line(mouth, flip: 1)
        }
    }
}
