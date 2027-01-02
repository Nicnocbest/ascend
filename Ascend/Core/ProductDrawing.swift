import Foundation

/// Womit du dich wäschst, pflegst und stylst. Zu jedem Schritt gehört ein Bild: dein eigenes Foto, eins, das schon in der App liegt, oder eine Zeichnung.
enum Product: String, CaseIterable, Identifiable {
    case brush, toothpaste, floss, mouthwash, wash, acid, serum, cream, balm, sun, water, cloth
    case shampoo, conditioner, curl, shirt, heat, salt, dryer, air, paste
    var id: String { rawValue }

    var label: String {
        switch self {
        case .brush: return "Zahnbürste"
        case .toothpaste: return "Zahnpasta"
        case .floss: return "Zahnseidesticks"
        case .mouthwash: return "Mundspülung"
        case .wash: return "Reiniger"
        case .acid: return "Serum mit Salicylsäure"
        case .serum: return "Augenserum"
        case .cream: return "Feuchtigkeitscreme"
        case .balm: return "Nasensalbe"
        case .sun: return "Sonnencreme"
        case .water: return "Lauwarmes Wasser"
        case .cloth: return "Waschlappen"
        case .shampoo: return "Shampoo"
        case .conditioner: return "Conditioner"
        case .curl: return "Lockencreme"
        case .shirt: return "T-Shirt"
        case .heat: return "Hitzeschutz"
        case .salt: return "Sea Salt Spray"
        case .dryer: return "Föhn"
        case .air: return "Luft"
        case .paste: return "Matte Paste"
        }
    }

    /// Davon lohnt sich ein eigenes Foto. Wasser und Luft sehen überall gleich aus.
    var bought: Bool { ![.water, .cloth, .shirt, .dryer, .air].contains(self) }
}

/// Einfache Zeichnungen der Produkte in einem Feld von 100 mal 140, im selben Strich wie das Gesicht in der Anleitung.
/// Nur Punkte, gezeichnet wird in ProductView.
enum ProductDrawing {
    static let width = 100.0, height = 140.0

    struct Line: Equatable {
        var p: [Pt]
        var closed = false
        /// Wie hell die Fläche ist und wie hell der Strich, 0…1
        var fill = 0.0
        var tone = 1.0
    }

    // MARK: Formen

    private static func curve(_ v: [Double], closed: Bool = false, fill: Double = 0, tone: Double = 1) -> Line { Line(p: Head.curve(v, 14), closed: closed, fill: fill, tone: tone) }

    private static func path(_ v: [Double], closed: Bool = false, fill: Double = 0, tone: Double = 1) -> Line {
        Line(p: stride(from: 0, to: v.count - 1, by: 2).map { Pt(x: v[$0], y: v[$0 + 1]) }, closed: closed, fill: fill, tone: tone)
    }

    /// Bogen, Winkel in Grad, von rechts im Uhrzeigersinn
    private static func arc(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ from: Double, _ to: Double) -> [Pt] {
        (0...24).map { (i: Int) -> Pt in
            let turn: Double = from + (to - from) * Double(i) / 24, a: Double = turn * Double.pi / 180
            return Pt(x: x + rx * cos(a), y: y + ry * sin(a))
        }
    }

    private static func dot(_ x: Double, _ y: Double, _ r: Double, fill: Double = 0, tone: Double = 1) -> Line { Line(p: arc(x, y, r, r, 0, 360), closed: true, fill: fill, tone: tone) }

    private static func box(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ r: Double, fill: Double = 0.1, tone: Double = 1) -> Line {
        var p: [Pt] = arc(x1 - r, y0 + r, r, r, -90, 0)
        p += arc(x1 - r, y1 - r, r, r, 0, 90)
        p += arc(x0 + r, y1 - r, r, r, 90, 180)
        p += arc(x0 + r, y0 + r, r, r, 180, 270)
        return Line(p: p, closed: true, fill: fill, tone: tone)
    }

    /// Flasche mit runden Schultern, oben offen für den Verschluss
    private static func bottle(_ x0: Double, _ x1: Double, neck: Double, _ top: Double) -> Line {
        let l: Double = 50 - neck, r: Double = 50 + neck
        let left: [Double] = [l, top, l, top + 9, x0, top + 8, x0, top + 26, x0, 90, x0, 100, x0, 122, x0, 130, x0 + 4, 134, x0 + 12, 134]
        let right: [Double] = [50, 134, 50, 134, x1 - 12, 134, x1 - 4, 134, x1, 130, x1, 122, x1, 100, x1, 90, x1, top + 26, x1, top + 8, r, top + 9, r, top]
        return curve(left + right, closed: true, fill: 0.1)
    }

    private static func pump(_ x0: Double, _ y0: Double, _ r: Double) -> [Line] {
        [box(x0, y0, 100 - x0, 134, r), box(39, y0 - 14, 61, y0, 3), path([50, y0 - 14, 50, y0 - 26]), box(39, y0 - 38, 65, y0 - 26, 5, fill: 0.2),
         curve([39, y0 - 34, 30, y0 - 34, 21, y0 - 35, 21, y0 - 22])]
    }

    /// Steht auf dem Deckel, oben zusammengepresst
    private static let tube = [path([25, 21, 75, 21, 70, 106, 30, 106], closed: true, fill: 0.1), box(21, 12, 79, 21, 2, fill: 0.2), box(31, 106, 69, 133, 5, fill: 0.2)]

    private static func spray(_ x0: Double, _ r: Double) -> [Line] {
        [box(x0, 58, 100 - x0, 134, r), box(40, 47, 60, 58, 2), box(40, 28, 64, 47, 5, fill: 0.2), path([40, 36, 34, 36])]
            + [(25.0, 29.0), (24, 36), (25, 43), (15, 24), (13, 36), (15, 48)].map { dot($0.0, $0.1, 1.1, fill: 0.9, tone: 0.9) }
    }

    private static func waves(_ y: [Double], _ x0: Double, _ x1: Double) -> [Line] {
        y.map { y in let w = (x1 - x0) / 4; return curve([x0, y, x0 + w * 0.6, y - 7, x0 + w * 1.4, y - 7, x0 + 2 * w, y, x0 + w * 2.6, y + 7, x0 + w * 3.4, y + 7, x1, y], tone: 0.7) }
    }

    private static func drop(_ x: Double, _ y: Double, _ s: Double, fill: Double = 0, tone: Double = 1) -> Line {
        curve([0, -1.45, 0.45, -0.75, 1, -0.3, 1, 0.3, 1, 0.92, 0.55, 1.35, 0, 1.35, -0.55, 1.35, -1, 0.92, -1, 0.3, -1, -0.3, -0.45, -0.75, 0, -1.45].enumerated().map { $0.offset % 2 == 0 ? x + s * $0.element : y + s * $0.element },
              closed: true, fill: fill, tone: tone)
    }

    // MARK: Alle

    static func lines(_ p: Product) -> [Line] {
        let foam = [dot(42, 93, 7, tone: 0.7), dot(57, 87, 5, tone: 0.7), dot(56, 104, 8, tone: 0.7)]
        switch p {
        case .brush:
            let hairs = [24, 32.5, 41].map { y -> Line in path([41, y, 28, y], tone: 0.7) }
            return [path([42.4, 16, 27, 16, 25, 18, 25, 47, 27, 49, 42, 49], fill: 0.06), curve([42, 12, 42, 8, 54, 8, 54, 14, 54, 24, 54, 39, 53, 53, 53, 65, 60, 76, 60, 93, 60, 109, 58, 134, 50, 134, 42, 134, 42, 109, 42, 93, 42, 79, 47, 66, 46, 53, 42, 47, 42, 26, 42, 12], closed: true, fill: 0.1),
                    path([48, 88, 54, 88], tone: 0.7), path([48, 96, 54, 96], tone: 0.7), path([48, 104, 54, 104], tone: 0.7)] + hairs
        case .toothpaste:
            return tube + [curve([50, 48, 44, 42, 36, 44, 36, 54, 36, 62, 40, 66, 41, 74, 42, 82, 47, 82, 47, 74, 47, 69, 53, 69, 53, 74, 53, 82, 58, 82, 59, 74, 60, 66, 64, 62, 64, 54, 64, 44, 56, 42, 50, 48], closed: true, tone: 0.7)]
        case .floss:
            return [curve([30, 20, 30, 8, 70, 8, 70, 20, 70, 34, 70, 44, 62, 50, 56, 54, 55, 62, 55, 74, 55, 96, 54, 116, 50, 134, 46, 116, 45, 96, 45, 74, 45, 62, 44, 54, 38, 50, 34, 47, 30, 40, 30, 20], fill: 0.1), path([30, 22, 70, 22], tone: 0.7)]
        case .mouthwash:
            return [bottle(24, 76, neck: 12, 46), path([36, 46, 33, 14, 67, 14, 64, 46], closed: true, fill: 0.2), path([42, 22, 43, 40], tone: 0.7), path([50, 22, 50, 40], tone: 0.7), path([58, 22, 57, 40], tone: 0.7),
                    curve([24, 84, 34, 79, 40, 79, 50, 84, 60, 89, 66, 89, 76, 84], tone: 0.7), dot(44, 104, 4, tone: 0.7), dot(57, 112, 5.5, tone: 0.7), dot(58, 98, 2.6, tone: 0.7)]
        case .wash: return pump(24, 58, 13) + foam
        case .balm:
            return [path([32, 22, 68, 22, 62, 108, 38, 108], closed: true, fill: 0.1), path([30, 14, 70, 14, 68, 22, 32, 22], closed: true, fill: 0.2), box(42, 108, 58, 126, 4, fill: 0.2),
                    curve([50, 42, 47, 54, 41, 66, 45, 72, 50, 68, 55, 72, 59, 66], tone: 0.7)]
        case .cream: return pump(18, 64, 18) + [drop(50, 100, 11, tone: 0.7)]
        case .acid:
            return [bottle(26, 74, neck: 11, 58), box(34, 44, 66, 58, 3, fill: 0.2), curve([41, 44, 41, 30, 38, 10, 50, 10, 62, 10, 59, 30, 59, 44], closed: true, fill: 0.2),
                    box(35, 92, 65, 121, 3, fill: 0, tone: 0.7), path([42, 102, 58, 102], tone: 0.7), path([42, 111, 53, 111], tone: 0.7)]
        case .serum:
            return [curve([43, 42, 43, 30, 44, 18, 50, 11, 56, 18, 57, 30, 57, 42], closed: true, fill: 0.45), box(37, 42, 63, 53, 3, fill: 0.2),
                    path([37, 53, 63, 53, 69, 124, 31, 124], closed: true, fill: 0.1), box(27, 124, 73, 133, 2, fill: 0.2),
                    curve([38, 88, 44, 79, 56, 79, 62, 88, 56, 97, 44, 97, 38, 88], closed: true, tone: 0.7), dot(50, 88, 3.4, fill: 0.7, tone: 0.7)]
        case .sun:
            return tube + [dot(50, 62, 8, tone: 0.7)] + (0..<8).map { k in
                let a = Double(k) * .pi / 4
                return path([50 + 13 * cos(a), 62 + 13 * sin(a), 50 + 18 * cos(a), 62 + 18 * sin(a)], tone: 0.7)
            }
        case .water: return [drop(50, 78, 33, fill: 0.1), Line(p: arc(50, 88, 20, 20, 95, 165), tone: 0.7)]
        case .cloth:
            return [box(14, 56, 86, 122, 8), path([14, 80, 86, 80], tone: 0.7), curve([22, 113, 40, 113, 60, 113, 78, 113], tone: 0.5), curve([70, 56, 70, 40, 84, 40, 82, 56])]
        case .shampoo: return [bottle(23, 77, neck: 13, 42), box(35, 16, 65, 42, 5, fill: 0.2), path([35, 25, 65, 25], tone: 0.7)] + foam
        case .conditioner: return tube + waves([52, 66, 80], 35, 65)
        case .curl:
            return [box(22, 44, 78, 134, 14), box(30, 24, 70, 44, 5, fill: 0.2), curve([60, 74, 52, 64, 36, 70, 38, 86, 40, 100, 62, 102, 64, 88, 65, 78, 50, 74, 48, 86, 48, 92, 54, 94, 56, 89], tone: 0.7)]
        case .shirt:
            let neck = Head.curve([38, 28, 42, 40, 58, 40, 62, 28], 14)
            return [Line(p: neck + [Pt(x: 90, y: 44), Pt(x: 81, y: 68), Pt(x: 71, y: 62), Pt(x: 71, y: 124), Pt(x: 29, y: 124), Pt(x: 29, y: 62), Pt(x: 19, y: 68), Pt(x: 10, y: 44)], closed: true, fill: 0.1)]
        case .heat:
            return spray(29, 11) + [curve([51, 76, 60, 87, 64, 94, 64, 103, 64, 112, 58, 118, 50, 118, 42, 118, 36, 112, 36, 103, 36, 96, 41, 92, 42, 86, 46, 90, 50, 88, 51, 76], closed: true, tone: 0.7)]
        case .salt: return spray(32, 6) + waves([88, 101, 114], 39, 61)
        case .dryer:
            let back = arc(66, 46, 21, 21, -90, 90)
            return [Line(p: [Pt(x: 27, y: 35), Pt(x: 42, y: 27)] + back + [Pt(x: 42, y: 65), Pt(x: 27, y: 57)], closed: true, fill: 0.1), dot(66, 46, 8, tone: 0.7),
                    curve([54, 67, 53, 90, 49, 110, 47, 124, 46, 131, 61, 133, 63, 126, 66, 110, 70, 90, 72, 66], fill: 0.1),
                    path([18, 37, 7, 34], tone: 0.7), path([17, 46, 4, 46], tone: 0.7), path([18, 55, 7, 58], tone: 0.7)]
        case .air:
            return [curve([14, 52, 34, 52, 48, 52, 60, 52, 78, 52, 80, 26, 63, 26, 53, 26, 50, 36, 57, 41]), curve([8, 72, 34, 72, 60, 72, 76, 72, 98, 72, 97, 102, 77, 101, 66, 100, 64, 90, 72, 86]),
                    curve([20, 92, 32, 92, 38, 92, 46, 92, 60, 92, 60, 114, 46, 113, 39, 112, 37, 106, 41, 102], tone: 0.7)]
        case .paste:
            return [Line(p: [Pt(x: 81, y: 75)] + arc(50, 98, 31, 10, 0, 180) + [Pt(x: 19, y: 75)], fill: 0.1),
                    Line(p: arc(50, 68, 36, 11, 0, 180) + [Pt(x: 14, y: 52)] + arc(50, 52, 36, 11, 180, 360), closed: true, fill: 0.2), Line(p: arc(50, 52, 36, 11, 0, 360), closed: true, fill: 0.1)]
        }
    }
}
