import Foundation

/// Der Rahmen um das Kamerabild. Er füllt sich von unten auf beiden Seiten nach oben, wie das Licht am Morgen, und schließt sich in der Mitte.
enum ScanRim {
    /// Die rechte Hälfte, von unten in der Mitte bis oben in der Mitte. amount: so viel davon. Links ist es dasselbe gespiegelt.
    static func half(width w: Double, height h: Double, radius: Double, amount: Double) -> [Pt] {
        let r = max(0, min(radius, w / 2, h / 2))
        var all = [Pt(x: w / 2, y: h)]
        /// Viertelkreis um (x, y), ab diesem Winkel gegen den Uhrzeigersinn, y zeigt nach unten
        func bow(_ x: Double, _ y: Double, _ from: Double) {
            for i in 0...12 {
                let a: Double = (from - Double(i) * 7.5) * Double.pi / 180
                all.append(Pt(x: x + r * cos(a), y: y + r * sin(a)))
            }
        }
        bow(w - r, h - r, 90)
        bow(w - r, r, 0)
        all.append(Pt(x: w / 2, y: 0))
        var long = 0.0
        for (a, b) in zip(all, all.dropFirst()) { long += (b - a).length }
        guard amount > 0, long > 0 else { return [] }
        var left = long * min(1, amount), out = [all[0]]
        for (a, b) in zip(all, all.dropFirst()) {
            let l = (b - a).length
            guard l > 0 else { continue }
            if l >= left { out.append(a + (b - a) * (left / l)); break }
            out.append(b)
            left -= l
        }
        return out
    }

    /// Vier Ecken, dazwischen gehört der Strichcode hin
    static func corners(width w: Double, height h: Double, radius r: Double, leg: Double) -> [[Pt]] {
        var one = [Pt(x: 0, y: r + leg)]
        for i in 0...8 {
            let a: Double = (180 + Double(i) * 11.25) * Double.pi / 180
            one.append(Pt(x: r + r * cos(a), y: r + r * sin(a)))
        }
        one.append(Pt(x: r + leg, y: 0))
        return [one, one.map { Pt(x: w - $0.x, y: $0.y) }, one.map { Pt(x: w - $0.x, y: h - $0.y) }, one.map { Pt(x: $0.x, y: h - $0.y) }]
    }
}

/// Was die Kamera in den Bildern aus dem Simulator sieht, denn dort gibt es keine: eine Hose auf dem Boden und eine Flasche von hinten.
/// Nur Flächen und Linien auf einem Feld von 300 mal 400, gemalt wird in ScanStep.
struct ScanDrawing {
    struct Tint {
        var r: Double, g: Double, b: Double, a = 1.0
        init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) { (self.r, self.g, self.b, self.a) = (r, g, b, a) }
        func soft(_ k: Double) -> Tint { Tint(r, g, b, a * k) }
    }

    indirect enum Step {
        case area([Pt], Tint)
        /// dash: gestrichelt wie eine Naht
        case line([Pt], Tint, Double, dash: Bool)
        /// Weicher Fleck mit Mitte und zwei Radien, nach außen durchsichtig
        case glow(Pt, Double, Double, Tint)
        /// Um diese Mitte, so hoch
        case text(String, Pt, Double, Tint)
        /// Alles nur innerhalb dieser Fläche
        case inside([Pt], [Step])
    }

    static let width = 300.0, height = 400.0
    /// Die Nummer auf der Flasche. So beginnen Beispiele, es gibt keine Packung dazu.
    static let number = "4012345678901"

    var steps: [Step]

    // MARK: Werkzeug

    private static func curve(_ v: [Double]) -> [Pt] { Head.curve(v, 14) }
    private static func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> [Pt] { [Pt(x: x, y: y), Pt(x: x + w, y: y), Pt(x: x + w, y: y + h), Pt(x: x, y: y + h)] }
    private static func round(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) -> [Pt] {
        let right = ScanRim.half(width: w, height: h, radius: r, amount: 1)
        return (right + right.reversed().map { Pt(x: w - $0.x, y: $0.y) }).map { Pt(x: $0.x + x, y: $0.y + y) }
    }
    private static func disc(_ x: Double, _ y: Double, _ r: Double) -> [Pt] { (0..<28).map { let a = Double($0) * 2 * .pi / 28; return Pt(x: x + r * cos(a), y: y + r * sin(a)) } }

    /// Weiche Linie: viele übereinander, von breit und blass bis schmal
    private static func soft(_ p: [Pt], _ t: Tint, _ wide: Double) -> [Step] {
        let n = wide > 12 ? 18 : 8
        return (0..<n).map { .line(p, t.soft(1.5 / Double(n)), wide * Double(n - $0) / Double(n), dash: false) }
    }

    /// Falte im Stoff: genauso weich, läuft aber an beiden Enden spitz aus
    private static func fold(_ p: [Pt], _ t: Tint, _ wide: Double) -> [Step] {
        let last = p.count - 1, n = 8
        guard last > 1 else { return [] }
        return (0..<n).map { k in
            let half = wide * Double(n - k) / Double(n) / 2
            var up: [Pt] = [], down: [Pt] = []
            for i in 0...last {
                let d = p[min(last, i + 1)] - p[max(0, i - 1)], l = max(1e-6, d.length)
                let off = half * sin(Double.pi * Double(i) / Double(last))
                up.append(Pt(x: p[i].x - d.y / l * off, y: p[i].y + d.x / l * off))
                down.append(Pt(x: p[i].x + d.y / l * off, y: p[i].y - d.x / l * off))
            }
            return .area(up + down.reversed(), t.soft(1.5 / Double(n)))
        }
    }

    // MARK: Hose

    private static let denim = Tint(0.235, 0.315, 0.435), deep = Tint(0.085, 0.12, 0.185), worn = Tint(0.47, 0.565, 0.69), thread = Tint(0.78, 0.60, 0.40)

    /// Liegt da, wo sie gestern gelandet ist
    static let pants: ScanDrawing = {
        // Eigene Maße: oben der Bund, unten der Saum, die Mitte bei null. Danach etwas gedreht auf den Boden gelegt.
        func lay(_ p: [Pt]) -> [Pt] {
            let a = -7 * Double.pi / 180
            return p.map { q in Pt(x: 150 + (q.x * cos(a) - q.y * sin(a)) * 1.06, y: 46 + (q.x * sin(a) + q.y * cos(a)) * 1.06) }
        }
        func bent(_ v: [Double]) -> [Pt] { lay(curve(v)) }
        func flip(_ v: [Double]) -> [Double] { v.enumerated().map { $0 % 2 == 0 ? -$1 : $1 } }
        let rim: [Double] = [
            -50, 2, -18, 9, 18, 8, 50, 0, 54, 18, 60, 40, 63, 62, 68, 100, 73, 150, 76, 188, 79, 225, 86, 262, 90, 298,
            76, 305, 60, 307, 45, 305, 38, 268, 30, 226, 25, 190, 18, 155, 8, 128, 2, 112, -5, 130, -20, 158, -30, 194,
            -38, 230, -58, 262, -66, 300, -80, 303, -98, 298, -110, 290, -104, 258, -92, 222, -84, 186, -77, 150, -69, 100, -64, 62, -60, 40, -54, 18, -50, 2,
        ]
        let edge = bent(rim)
        let back = bent([-50, 2, -46, -14, 44, -16, 50, 0, 18, 8, -18, 9, -50, 2])
        var s = floor
        // Schatten auf dem Boden
        s += soft(edge.map { Pt(x: $0.x + 5, y: $0.y + 7) }, Tint(0, 0, 0, 0.55), 16)
        s.append(.area(edge.map { Pt(x: $0.x + 4, y: $0.y + 6) }, Tint(0, 0, 0, 0.4)))
        // Innen am Bund, mit Schild
        s.append(.area(back, deep))
        s.append(.area(lay(box(-9, -8, 18, 9)), Tint(0.72, 0.72, 0.70)))
        s.append(.line(lay(box(-9, -8, 18, 9)) , Tint(0.4, 0.4, 0.4), 0.6, dash: false))

        var cloth: [Step] = [.area(edge, denim)]
        func shade(_ v: [Double], _ t: Tint, _ wide: Double) { cloth += soft(bent(v), t, wide) }
        func crease(_ v: [Double], _ k: Double, _ wide: Double) { cloth += fold(bent(v), (k > 0 ? deep : worn).soft(abs(k)), wide) }
        func patch(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ k: Double) { let c = lay([Pt(x: x, y: y)])[0]; cloth.append(.glow(c, rx, ry, worn.soft(k))) }
        // Ausgewaschen, wo es immer scheuert
        patch(-40, 112, 30, 72, 0.62); patch(40, 112, 30, 72, 0.62); patch(-62, 200, 28, 58, 0.5); patch(52, 202, 26, 58, 0.5)
        // Rundungen: zum Rand und zwischen den Beinen dunkler
        cloth += soft(edge, deep.soft(0.9), 17)
        // Falten vom Schritt weg und an den Knien, daneben fängt der Stoff Licht
        for m in [1.0, -1] {
            let k = { (v: [Double]) in m > 0 ? v : flip(v) }
            crease(k([3, 106, 16, 98, 32, 88, 52, 86]), 0.85, 9)
            crease(k([5, 102, 18, 92, 32, 81, 50, 78]), -0.5, 6)
            crease(k([4, 118, 20, 114, 36, 108, 60, 112]), 0.7, 8)
            crease(k([8, 112, 22, 108, 36, 101, 56, 103]), -0.4, 5)
            crease(k([9, 132, 24, 134, 38, 128, 54, 134]), 0.5, 8)
        }
        crease([29, 188, 42, 178, 56, 184, 72, 172], 0.8, 10); crease([34, 182, 46, 173, 58, 177, 70, 167], -0.45, 6)
        crease([33, 206, 46, 201, 62, 208, 78, 200], 0.65, 9); crease([37, 224, 50, 226, 60, 220, 74, 226], 0.45, 8)
        crease([-32, 194, -46, 182, -62, 187, -82, 172], 0.85, 11); crease([-37, 187, -50, 177, -64, 180, -78, 167], -0.45, 6)
        crease([-37, 212, -54, 203, -70, 209, -88, 197], 0.7, 10); crease([-44, 230, -60, 226, -76, 230, -92, 218], 0.5, 9)
        crease([-54, 272, -70, 264, -84, 270, -103, 260], 0.6, 9); crease([44, 276, 58, 270, 72, 277, 86, 270], 0.55, 9)
        // Mitte, Hosenschlitz und Taschen
        shade([0, 18, 1, 50, 1, 84, 2, 112], deep.soft(0.9), 3)
        func seam(_ v: [Double]) { cloth.append(.line(bent(v), thread, 1.1, dash: true)) }
        seam([13, 20, 14, 46, 15, 72, 2, 86]); seam([10, 20, 11, 45, 11, 68, 1, 80])
        for m in [1.0, -1] {
            let v: [Double] = [27, 19, 28, 37, 42, 48, 62, 51], w: [Double] = [31, 19, 32, 34, 45, 44, 61, 46]
            shade(m > 0 ? v : flip(v), deep.soft(0.9), 4)
            seam(m > 0 ? w : flip(w))
        }
        seam([42, 26, 48, 29, 54, 30, 59, 30])
        // Naht innen am Bein und der Saum
        seam([4, 118, 12, 134, 21, 160, 28, 191]); seam([28, 191, 33, 227, 41, 266, 47, 297])
        seam([48, 297, 60, 299, 76, 298, 88, 291]); seam([-65, 292, -80, 295, -96, 291, -107, 283])
        // Bund
        cloth.append(.area(bent([-50, 2, -18, 9, 18, 8, 50, 0, 52, 5, 53, 10, 55, 17, 20, 25, -20, 26, -55, 19, -54, 12, -52, 7, -50, 2]), Tint(0.27, 0.355, 0.48)))
        shade([-55, 20, -20, 27, 20, 26, 55, 18], deep.soft(0.8), 3)
        seam([-51, 6, -18, 12.5, 18, 11.5, 51, 4]); seam([-54, 16, -20, 23, 20, 22, 54, 14])
        for x in [-40.0, -21, 24, 42] {
            let y = 5 - abs(x) * 0.09
            cloth.append(.area(lay(box(x - 2.8, y - 2, 5.6, 21)), Tint(0.30, 0.39, 0.52)))
            cloth.append(.line(lay(box(x - 2.8, y - 2, 5.6, 21)), deep.soft(0.8), 0.8, dash: false))
        }
        s.append(.inside(edge + [], cloth))
        // Knopf
        let k = lay([Pt(x: 5, y: 16)])[0]
        s.append(.area(disc(k.x + 0.6, k.y + 1, 5), Tint(0, 0, 0, 0.45))); s.append(.area(disc(k.x, k.y, 4.8), Tint(0.60, 0.45, 0.31))); s.append(.area(disc(k.x, k.y, 3), Tint(0.42, 0.30, 0.20))); s.append(.area(disc(k.x - 1, k.y - 1.2, 1.2), Tint(0.86, 0.72, 0.56)))
        return ScanDrawing(steps: s + corners(0.5))
    }()

    /// Dielen, oben links hängt die Decke vom Bett
    private static let floor: [Step] = {
        var s: [Step] = [.area(box(0, 0, width, height), Tint(0.33, 0.255, 0.195))]
        var g: UInt64 = 5
        func next(_ a: Double, _ b: Double) -> Double {
            g = g &* 6364136223846793005 &+ 1442695040888963407
            return a + (b - a) * Double(g >> 40) / Double(1 << 24)
        }
        let plank = 58.0
        for i in 0...5 {
            let x = Double(i) * plank - 14
            let k = next(0.84, 1.08)
            s.append(.area(box(x, 0, plank, height), Tint(0.335 * k, 0.262 * k, 0.205 * k)))
            // Maserung
            for _ in 0..<7 {
                let u = x + next(4, plank - 4), d = next(-3, 3), y = next(-60, 300), l = next(120, 260)
                s.append(.line(curve([u, y, u + d, y + l * 0.3, u - d, y + l * 0.6, u + d * 0.5, y + l]), Tint(0.16, 0.11, 0.08, next(0.12, 0.35)), next(0.5, 1.4), dash: false))
            }
            s.append(.line([Pt(x: x, y: 0), Pt(x: x, y: height)], Tint(0.09, 0.065, 0.05, 0.9), 1.3, dash: false))
            s.append(.line([Pt(x: x + 1.4, y: 0), Pt(x: x + 1.4, y: height)], Tint(0.55, 0.44, 0.35, 0.35), 0.7, dash: false))
            let cut = next(40, 360)
            s.append(.line([Pt(x: x, y: cut), Pt(x: x + plank, y: cut)], Tint(0.09, 0.065, 0.05, 0.8), 1.1, dash: false))
        }
        // Decke
        let hang = curve([-10, 96, 14, 92, 26, 70, 48, 66, 70, 62, 78, 34, 100, 26, 114, 20, 116, 4, 122, -10])
        let quilt = hang + [Pt(x: -10, y: -10)]
        s += soft(hang.map { Pt(x: $0.x + 4, y: $0.y + 7) }, Tint(0, 0, 0, 0.6), 20)
        s.append(.inside(quilt, [.area(quilt, Tint(0.63, 0.62, 0.60))] + soft(hang, Tint(0.28, 0.27, 0.28, 0.8), 18)
            + soft(curve([-6, 40, 14, 44, 30, 30, 40, 4]), Tint(0.33, 0.32, 0.33, 0.7), 9) + soft(curve([-6, 70, 16, 66, 34, 52, 58, 10]), Tint(0.36, 0.35, 0.36, 0.6), 8)
            + soft(curve([-6, 54, 16, 54, 34, 40, 50, 4]), Tint(0.90, 0.89, 0.87, 0.6), 8)))
        return s
    }()

    /// Zu den Ecken hin wird jedes Kamerabild etwas dunkler
    private static func corners(_ k: Double) -> [Step] { [(0.0, 0.0), (width, 0), (0, height), (width, height)].map { .glow(Pt(x: $0.0, y: $0.1), 150, 170, Tint(0, 0, 0, k)) } }

    // MARK: Flasche

    /// Die Rückseite vom Reiniger, von nah
    static let bottle: ScanDrawing = {
        var s: [Step] = [.area(box(0, 0, width, height), Tint(0.31, 0.345, 0.355))]
        // Fliesen, unscharf
        for x in [-6.0, 294] { s += soft([Pt(x: x, y: -10), Pt(x: x, y: 410)], Tint(0.62, 0.66, 0.67, 0.7), 9) }
        for y in [66.0, 318] { s += soft([Pt(x: -10, y: y), Pt(x: 310, y: y)], Tint(0.62, 0.66, 0.67, 0.7), 9) }
        // Flasche mit runden Kanten, läuft oben und unten aus dem Bild
        let body = box(26, -10, 248, 420)
        s += soft([Pt(x: 26, y: -10), Pt(x: 26, y: 410)], Tint(0, 0, 0, 0.5), 26) + soft([Pt(x: 276, y: -10), Pt(x: 276, y: 410)], Tint(0, 0, 0, 0.6), 30)
        var skin: [Step] = [.area(body, Tint(0.845, 0.85, 0.84))]
        for (x, k, w) in [(26.0, 0.95, 46.0), (274, 1, 60)] { skin += soft([Pt(x: x, y: -10), Pt(x: x, y: 410)], Tint(0.33, 0.36, 0.38, k), w) }
        skin += soft([Pt(x: 66, y: -10), Pt(x: 66, y: 410)], Tint(1, 1, 1, 0.9), 22)
        // Kleingedrucktes: Balken statt Wörter
        let ink = Tint(0.24, 0.29, 0.32)
        func words(_ x: Double, _ y: Double, _ lengths: [Double], _ h: Double, _ gap: Double) {
            var u = x
            for l in lengths { skin.append(.area(round(u, y, l, h, h / 2), ink.soft(0.62))); u += l + gap }
        }
        skin.append(.area(round(62, 32, 96, 9, 4.5), ink.soft(0.85)))
        words(62, 54, [30, 18, 42, 24, 34], 3.6, 5); words(62, 64, [22, 38, 14, 46, 28], 3.6, 5); words(62, 74, [44, 20, 30, 40], 3.6, 5); words(62, 84, [18, 34, 26, 22, 38], 3.6, 5); words(62, 94, [36, 26, 40], 3.6, 5)
        words(62, 298, [26, 40, 20, 34, 24], 3.6, 5); words(62, 308, [40, 18, 32, 46], 3.6, 5); words(62, 318, [20, 30, 24], 3.6, 5)
        // Offener Tiegel und Pfeile im Kreis, wie auf jeder Packung
        skin.append(.line(round(62, 352, 24, 20, 4), ink.soft(0.75), 1.8, dash: false)); skin.append(.line(curve([60, 346, 66, 338, 82, 336, 90, 342]), ink.soft(0.75), 1.8, dash: false))
        skin.append(.line((3..<27).map { let a = Double($0) * 2 * .pi / 28; return Pt(x: 122 + 11 * cos(a), y: 361 + 11 * sin(a)) }, ink.soft(0.75), 1.8, dash: false)); skin.append(.area([Pt(x: 128, y: 366), Pt(x: 138, y: 366), Pt(x: 133, y: 358)], ink.soft(0.75)))
        words(154, 352, [30, 22, 26], 3.6, 5); words(154, 362, [18, 34, 20], 3.6, 5); words(154, 372, [26, 24], 3.6, 5)
        skin += code(68, 132, 164, 132)
        s.append(.inside(body, skin))
        return ScanDrawing(steps: s + corners(0.3))
    }()

    /// Weißes Feld mit den Strichen, darunter die Ziffern
    private static func code(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> [Step] {
        var s: [Step] = [.area(round(x, y, w, h, 5), Tint(0.965, 0.965, 0.955))]
        let bars = stripes(number), m = w / 113, left = x + 11 * m, black = Tint(0.05, 0.05, 0.06)
        var i = 0
        while i < bars.count {
            var n = 1
            while i + n < bars.count, bars[i + n] == bars[i] { n += 1 }
            // Die Striche am Rand und in der Mitte gehen tiefer
            let long = i < 3 || i >= 92 || (45..<50).contains(i)
            if bars[i] { s.append(.area(box(left + Double(i) * m, y + 9, Double(n) * m, h - (long ? 20 : 29)), black)) }
            i += n
        }
        // Die erste Ziffer steht davor, die anderen unter ihren Strichen
        let low = y + h - 13
        s.append(.text(String(number.prefix(1)), Pt(x: left - 6 * m, y: low), 15, black))
        s.append(.text(String(number.dropFirst().prefix(6)), Pt(x: left + 24 * m, y: low), 15, black))
        s.append(.text(String(number.suffix(6)), Pt(x: left + 71 * m, y: low), 15, black))
        return s
    }

    /// EAN-13: 95 Striche und Lücken, true ist schwarz
    static func stripes(_ code: String) -> [Bool] {
        let d = code.compactMap(\.wholeNumberValue)
        guard d.count == 13 else { return [] }
        let odd = ["0001101", "0011001", "0010011", "0111101", "0100011", "0110001", "0101111", "0111011", "0110111", "0001011"]
        let even = ["0100111", "0110011", "0011011", "0100001", "0011101", "0111001", "0000101", "0010001", "0001001", "0010111"]
        // Die erste Ziffer steckt darin, wie die sechs links davon gestrichelt sind
        let way = ["000000", "001011", "001101", "001110", "010011", "011001", "011100", "010101", "010110", "011010"][d[0]]
        let left = zip(d[1...6], way).map { $1 == "0" ? odd[$0] : even[$0] }.joined()
        let right = d[7...12].map { odd[$0].map { $0 == "0" ? "1" : "0" }.joined() }.joined()
        return ("101" + left + "01010" + right + "101").map { $0 == "1" }
    }
}
