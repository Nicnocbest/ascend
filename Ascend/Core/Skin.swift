import Foundation

/// Eine Stelle, die auf dem Foto von ganz nah auffällt. Leberflecken und Sommersprossen zählen nicht dazu.
struct SkinSpot: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable {
        /// Klein, rund und deutlich röter als die Haut drumherum
        case pimple
        /// Größerer roter Bereich ohne scharfen Rand
        case patch
        /// Kleiner dunkler Punkt: ein offener Mitesser
        case pore
        /// Kleiner Huckel ohne Farbe: ein geschlossener Mitesser
        case bump
    }

    var kind: Kind
    /// Mitte auf dem ausgerichteten Foto, 0…1 von links und von oben
    var x: Double
    var y: Double
    /// Radius als Anteil der Fotobreite
    var r: Double
    /// Wie deutlich, 0…1
    var strength: Double

    var isClogged: Bool { kind == .pore || kind == .bump }
    var zone: SkinZone? { SkinMeasure.zone(x * Double(SkinMeasure.width), y * Double(SkinMeasure.height)) }
}

/// Links und rechts aus deiner Sicht. Auf dem Foto ist es andersherum, denn es zeigt dich so, wie andere dich sehen.
enum SkinZone: String, Codable, CaseIterable, Identifiable {
    case forehead, nose, left, right, chin
    var id: String { rawValue }

    var label: String {
        switch self {
        case .forehead: return "Stirn"
        case .nose: return "Nase"
        case .left: return "linke Wange"
        case .right: return "rechte Wange"
        case .chin: return "Kinn"
        }
    }
}

/// Was auf einem Foto von ganz nah zu sehen ist
struct SkinScan: Codable, Equatable {
    /// Um so viel ist deine Haut im Schnitt röter als die blasseste Haut auf demselben Foto. Damit ist egal, wie gelb das Licht war.
    var red: Double
    /// Dasselbe je Stelle, Schlüssel ist `SkinZone.rawValue`
    var zones: [String: Double] = [:]
    /// Anteil der Haut, der deutlich röter ist als deine blassesten Stellen, 0…1
    var flushed: Double = 0
    var spots: [SkinSpot] = []
    /// Scharf genug, um Mitesser zu erkennen
    var sharp: Bool = true
    /// Das Licht war überall gleich. Sonst sagt die Rötung nichts: Sonne von links und Himmel von rechts färben jede Haut verschieden.
    var even: Bool = true
    /// So viel von der Stirn ist frei, 0…1. Unter Haaren sieht die App nichts.
    var forehead: Double? = nil
    /// Womit gemessen wurde. Ältere Fotos misst die App einmal neu, sonst passen die Zahlen nicht zusammen.
    var version: Int? = nil

    /// Haare verdecken die halbe Stirn, dann fehlen dort Mitesser
    var covered: Bool { (forehead ?? 1) < 0.5 }

    /// Seit 2: Mitesser auf der ganzen Stirn, der Nase und am Kinn, auch die hellen Huckel
    static let current = 2

    func count(_ k: SkinSpot.Kind) -> Int { spots.reduce(0) { $0 + ($1.kind == k ? 1 : 0) } }

    /// Alle Mitesser, offene und geschlossene
    var clogged: Int { count(.pore) + count(.bump) }

    /// Mitesser an einer Stelle
    func clogged(_ z: SkinZone) -> Int { spots.reduce(0) { $0 + ($1.isClogged && $1.zone == z ? 1 : 0) } }

    /// Die Rötung in Worten. Eine nackte Zahl sagt niemandem etwas.
    enum Tone: Int, Comparable {
        case calm, slight, red, strong
        static func < (l: Tone, r: Tone) -> Bool { l.rawValue < r.rawValue }
        var label: String {
            switch self {
            case .calm: return "ruhig"
            case .slight: return "leicht gerötet"
            case .red: return "gerötet"
            case .strong: return "stark gerötet"
            }
        }
    }

    static func tone(_ red: Double) -> Tone { red < 3.5 ? .calm : red < 5 ? .slight : red < 8 ? .red : .strong }
    var tone: Tone { Self.tone(red) }

    /// Die röteste Stelle, wenn sie sich deutlich vom Schnitt abhebt
    var reddest: SkinZone? {
        guard let top = zones.max(by: { $0.value < $1.value }), top.value - red > 1.2 else { return nil }
        return SkinZone(rawValue: top.key)
    }
}

struct SkinEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var day: Day
    var file: String
    var scan: SkinScan
}

/// Wie sich deine Haut über die Tage verändert. Verglichen wird immer nur mit deinen eigenen Fotos.
enum SkinTrend {
    /// Vom ältesten zum neuesten
    static func entries(_ d: AppData) -> [SkinEntry] { (d.skin ?? []).sorted { $0.day < $1.day } }

    static func on(_ d: AppData, _ day: Day) -> SkinEntry? { d.skin?.last { $0.day == day } }

    /// Das neueste Foto, höchstens so viele Tage alt
    static func latest(_ d: AppData, _ today: Day, within days: Int = 2) -> SkinEntry? { entries(d).last { $0.day <= today && today - $0.day <= days } }

    struct Change: Equatable {
        /// Prozent röter (+) oder weniger rot (−)
        var value: Double
        /// Mehr als der normale Unterschied zwischen zwei Fotos
        var sure: Bool
    }

    /// Rötung jetzt gegen den Start. Je drei Fotos, damit ein Bild in anderem Licht nichts verfälscht. nil, solange es zu wenige sind.
    static func red(_ d: AppData) -> Change? {
        let all = entries(d).map(\.scan).filter(\.even).map(\.red)
        guard all.count >= 4, let a = HealthBaseline.median(Array(all.prefix(3))), let b = HealthBaseline.median(Array(all.dropFirst(min(3, all.count - 3)).suffix(3))) else { return nil }
        let v = max(-100, min(100, (b - a) / max(4, abs(a)) * 100))
        return Change(value: v, sure: abs(v) >= 10)
    }

    /// So viele waren es im Schnitt an den sieben Tagen davor. nil unter drei Fotos.
    static func usual(_ d: AppData, _ kind: SkinSpot.Kind, before day: Day) -> Double? {
        let past = entries(d).filter { $0.day < day && day - $0.day <= 7 }
        guard past.count >= 3 else { return nil }
        return Double(past.reduce(0) { $0 + $1.scan.count(kind) }) / Double(past.count)
    }

    /// Neues Foto. Pro Tag zählt das letzte. Zurück kommen die Dateien, die danach niemand mehr braucht.
    static func add(_ s: SkinEntry, to d: inout AppData) -> [String] {
        let gone = (d.skin ?? []).filter { $0.day == s.day }.map(\.file)
        d.skin = (d.skin ?? []).filter { $0.day != s.day } + [s]
        return gone
    }

    static func remove(_ s: SkinEntry, from d: inout AppData) -> [String] {
        d.skin?.removeAll { $0.id == s.id }
        return [s.file]
    }
}

// MARK: Messen

/// Lage des Gesichts auf dem ausgerichteten Foto von ganz nah
struct SkinFace {
    /// Umrisse, die keine Haut sind
    var eyes: [[Pt]] = []
    var brows: [[Pt]] = []
    var lips: [Pt] = []
    /// Kiefer von Ohr zu Ohr
    var jaw: [Pt] = []
}

/// Sucht auf dem Foto, was röter oder dunkler ist als die Haut drumherum.
/// Gerechnet wird mit Verhältnissen der Farben statt mit Farben. So ist fast egal, wie hell und wie gelb das Licht war.
enum SkinMeasure {
    static let width = 1200
    static let height = 1520
    static let eyeL = Pt(x: 352, y: 500)
    static let eyeR = Pt(x: 848, y: 500)
    static let ipd = 496.0
    /// Bildpunkte pro Millimeter bei einem Augenabstand von 62 mm
    static let mm = 8.0

    /// Größe des Bildes gegen die volle Fläche. Für die Tests geht es auch kleiner, dann sind alle Längen entsprechend kürzer.
    private static func scale(_ w: Int) -> Double { Double(w) / Double(width) }

    /// Blut schluckt grünes Licht und lässt rotes durch, der Farbstoff von Leberflecken schluckt beides. Daran lassen sie sich trennen.
    private static let bloodRed: Float = 0.12, pigmentRed: Float = 0.62

    /// Hundertstel Zehnerlogarithmus der Lichtmenge. Doppelt so hell sind 30 mehr.
    private static let log: [Float] = (0..<256).map { i in
        let c = Float(i) / 255
        return 100 * log10f(max(0.0008, c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)))
    }

    /// Rot und Grün pro Bildpunkt. mask: 1 heißt Haut
    struct Maps {
        var red: [Float]
        var green: [Float]
        var mask: [Float]
        var w: Int
        var h: Int
    }

    static func maps(_ img: PixelImage, _ mask: [Float]) -> Maps {
        var r = [Float](repeating: 0, count: img.w * img.h), g = r
        for i in r.indices where mask[i] > 0 {
            r[i] = log[Int(img.px[i * 4])]
            g[i] = log[Int(img.px[i * 4 + 1])]
        }
        return Maps(red: r, green: g, mask: mask, w: img.w, h: img.h)
    }

    private static func radius(_ millimeters: Double, _ mm: Double) -> Int { max(1, Int((millimeters * mm).rounded())) }

    // MARK: Einzelne Stellen

    struct Mark: Equatable {
        /// Mitte in Bildpunkten
        var x: Double, y: Double
        /// Durchmesser in mm, gleich große Kreisfläche
        var size: Double
        /// Kurze Seite durch lange Seite
        var round: Double
        /// Wie viel dunkler im Grünen als der Ring drumherum
        var depth: Double
        /// Anteil davon, der vom Blut kommt. Pickel liegen weit über der Hälfte, Leberflecken weit darunter.
        var blood: Double
        /// Wie weit es sich an der stärksten Stelle abhebt
        var peak = 0.0
    }

    /// Wonach gesucht wird: röter als die Haut drumherum, dunkler oder heller
    enum Look { case red, dark, light }

    /// Alles, was sich von der Haut im Umkreis abhebt. fine und wide in mm: so stark geglättet, und so groß ist der Umkreis.
    /// low: So viel von der Grenze reicht für den Rand eines Flecks, in seiner Mitte muss er ganz darüber liegen.
    static func marks(_ m: Maps, _ look: Look, mm: Double, fine: Double, wide: Double, floor: Float, noise k: Float, low: Float = 1) -> [Mark] {
        // Schatten machen Rot und Grün gleich viel dunkler. In der Differenz sind sie weg, nur Farbe bleibt.
        var v = m.green
        if look == .red { for i in v.indices { v[i] -= m.red[i] } }
        if look == .light { for i in v.indices { v[i] = -v[i] } }
        let near = Blur.masked(v, m.mask, m.w, m.h, radius: radius(fine, mm)), far = Blur.masked(v, m.mask, m.w, m.h, radius: radius(wide, mm))
        // Am Rand der Maske fehlt der Vergleich, da entstünden falsche Flecken
        let inner = Blur.box(m.mask, m.w, m.h, radius: radius(1.5, mm))
        var dark = far
        for i in dark.indices { dark[i] = m.mask[i] > 0 ? far[i] - near[i] : 0 }
        let full = max(floor, k * spread(dark, m.mask)), limit = full * low
        var seen = [Bool](repeating: false, count: dark.count), out: [Mark] = [], stack: [Int] = [], area: [Int] = []
        for s in dark.indices where !seen[s] && dark[s] > limit {
            stack = [s]; area = []; seen[s] = true
            while let i = stack.popLast() {
                area.append(i)
                let x = i % m.w
                if x > 0, !seen[i - 1], dark[i - 1] > limit { seen[i - 1] = true; stack.append(i - 1) }
                if x + 1 < m.w, !seen[i + 1], dark[i + 1] > limit { seen[i + 1] = true; stack.append(i + 1) }
                if i >= m.w, !seen[i - m.w], dark[i - m.w] > limit { seen[i - m.w] = true; stack.append(i - m.w) }
                if i + m.w < dark.count, !seen[i + m.w], dark[i + m.w] > limit { seen[i + m.w] = true; stack.append(i + m.w) }
            }
            guard area.count >= 4, let top = area.lazy.map({ dark[$0] }).max(), top > full, var mark = shape(area, m, dark, limit, mm, look), inner[Int(mark.y) * m.w + Int(mark.x)] > 0.93 else { continue }
            mark.peak = Double(top)
            out.append(mark)
        }
        return out
    }

    /// Form eines Flecks, und wie er sich vom Ring drumherum unterscheidet
    private static func shape(_ area: [Int], _ m: Maps, _ dark: [Float], _ limit: Float, _ mm: Double, _ look: Look) -> Mark? {
        var sx = 0.0, sy = 0.0, xx = 0.0, yy = 0.0, xy = 0.0, r0 = 0.0, g0 = 0.0
        for i in area {
            let x = Double(i % m.w), y = Double(i / m.w)
            sx += x; sy += y; xx += x * x; yy += y * y; xy += x * y
            r0 += Double(m.red[i]); g0 += Double(m.green[i])
        }
        let n = Double(area.count), cx = sx / n, cy = sy / n, r = (n / .pi).squareRoot()
        guard 2 * r / mm < 14 else { return nil }
        let a = xx / n - cx * cx + 1 / 12, c = yy / n - cy * cy + 1 / 12, d = xy / n - cx * cy
        let mid = (a + c) / 2, arm = (((a - c) / 2) * ((a - c) / 2) + d * d).squareRoot()
        let from = 1.4 * r + 0.3 * mm, to = 2.2 * r + 0.8 * mm
        var r1 = 0.0, g1 = 0.0, k = 0.0
        for y in max(0, Int(cy - to))...min(m.h - 1, Int(cy + to)) {
            for x in max(0, Int(cx - to))...min(m.w - 1, Int(cx + to)) {
                let i = y * m.w + x, e = hypot(Double(x) - cx, Double(y) - cy)
                guard e > from, e < to, m.mask[i] > 0, dark[i] <= limit else { continue }
                r1 += Double(m.red[i]); g1 += Double(m.green[i]); k += 1
            }
        }
        guard k >= 12 else { return nil }
        let sign = look == .light ? -1.0 : 1, green = sign * (g1 / k - g0 / n), red = sign * (r1 / k - r0 / n)
        guard green > 0 else { return nil }
        let pigment = (red - Double(bloodRed) * green) / Double(pigmentRed - bloodRed)
        return Mark(x: cx, y: cy, size: 2 * r / mm, round: (max(0, mid - arm) / max(1e-9, mid + arm)).squareRoot(), depth: green, blood: min(1.5, max(-0.5, (green - pigment) / green)))
    }

    /// Übliche Streuung, ohne dass einzelne Flecken sie hochtreiben
    private static func spread(_ v: [Float], _ mask: [Float]) -> Float {
        var s: [Float] = []
        for i in stride(from: 0, to: v.count, by: 7) where mask[i] > 0 { s.append(v[i]) }
        guard s.count > 50 else { return 0 }
        s.sort()
        let mid = s[s.count / 2]
        return 1.4826 * s.map { abs($0 - mid) }.sorted()[s.count / 2]
    }

    // MARK: Rötung

    /// Wie rot jede Stelle ist, weich gezeichnet, und der Wert der blassesten Haut im Gesicht
    static func redness(_ m: Maps, mm: Double) -> (map: [Float], pale: Float)? {
        var e = m.red
        for i in e.indices { e[i] -= m.green[i] }
        let soft = Blur.masked(e, m.mask, m.w, m.h, radius: radius(2, mm))
        var s: [Float] = []
        for i in stride(from: 0, to: soft.count, by: 11) where m.mask[i] > 0 { s.append(soft[i]) }
        guard s.count > 200 else { return nil }
        s.sort()
        return (soft, s[s.count / 10])
    }

    /// Ab so viel über der blassesten Haut fällt es auf
    static let flush: Float = 8

    // MARK: Ganzes Gesicht

    /// 1 heißt Haut: Gesicht ohne Augen, Brauen, Lippen, Haare, Schatten und Glanz.
    /// wide: für Mitesser. Dann gehört die ganze Stirn dazu und auch die Seite im Schatten, denn verglichen wird nur mit der Haut direkt daneben.
    static func mask(_ img: PixelImage, _ f: SkinFace, wide: Bool = false) -> [Float] {
        let w = img.w, h = img.h, k = scale(w), mm = Self.mm * k, ipd = Self.ipd * k, eye = eyeL.y * k, mid = (eyeL.x + eyeR.x) / 2 * k
        // Kiefer und Stirn als ein Umriss. Die Stirn hat keine Punkte, deshalb ein Bogen von Ohr zu Ohr.
        var outline = f.jaw
        if let a = f.jaw.first, let b = f.jaw.last, f.jaw.count > 4 {
            let l = min(a.x, b.x), r = max(a.x, b.x), top = eye - (wide ? 1.22 : 0.92) * ipd, base = min(a.y, b.y)
            let arc = (1..<16).map { i -> Pt in
                let t = Double.pi * Double(i) / 16, c = cos(t), s = sin(t)
                // Die ganze Stirn ist oben eher eckig als rund
                func full(_ v: Double) -> Double { wide ? (v < 0 ? -1 : 1) * pow(abs(v), 0.72) : v }
                return Pt(x: mid + (r - l) / 2 * 0.94 * full(c), y: base - (base - top) * full(s))
            }
            outline += a.x < b.x ? arc : arc.reversed()
        } else {
            outline = (0..<40).map { i in
                let t = 2 * Double.pi * Double(i) / 40
                return Pt(x: mid + 0.98 * ipd * cos(t), y: eye + 0.52 * ipd + 1.42 * ipd * sin(t))
            }
        }
        var m = fill([outline], w, h)
        // Etwas Abstand zum Rand, dort knickt die Haut weg
        let edge = Blur.box(m, w, h, radius: radius(3, mm))
        var soft = f.eyes + [f.lips]
        if let top = f.lips.map(\.y).min(), let l = f.lips.map(\.x).min(), let r = f.lips.map(\.x).max() {
            // Nasenlöcher, Steg und die Rinne darunter sind immer dunkler oder röter
            let c = (l + r) / 2
            soft.append([Pt(x: c - 0.27 * ipd, y: top - 0.28 * ipd), Pt(x: c + 0.27 * ipd, y: top - 0.28 * ipd), Pt(x: c + 0.12 * ipd, y: top), Pt(x: c - 0.12 * ipd, y: top)])
        }
        let gone = Blur.box(fill(soft, w, h), w, h, radius: radius(4, mm)), hairy = Blur.box(fill(f.brows, w, h), w, h, radius: radius(wide ? 4 : 2.5, mm))
        for i in m.indices where edge[i] < 0.97 || gone[i] > 0.01 || hairy[i] > 0.01 { m[i] = 0 }
        // Haare, tiefe Schatten und Nasenlöcher sind viel dunkler als die Haut, Glanz ist überbelichtet
        var g = [Float](repeating: 0, count: w * h), some: [Float] = []
        for i in m.indices where m[i] > 0 {
            g[i] = log[Int(img.px[i * 4 + 1])]
            if i % 13 == 0 { some.append(g[i]) }
        }
        guard some.count > 100 else { return [Float](repeating: 0, count: w * h) }
        some.sort()
        let typical = some[some.count * 6 / 10]
        let broad = Blur.masked(g, m, w, h, radius: radius(2.5, mm)), around = wide ? Blur.masked(g, m, w, h, radius: radius(13, mm)) : []
        var bad = [Float](repeating: 0, count: w * h)
        for i in m.indices where m[i] > 0 {
            let dark = wide ? broad[i] < around[i] - 14 || broad[i] < typical - 62 || g[i] < around[i] - 45 : broad[i] < typical - 24 || g[i] < typical - 60
            if dark || (img.px[i * 4] > 251 && img.px[i * 4 + 1] > 246) { bad[i] = 1 }
        }
        // Der Rand der Nasenlöcher ist immer rot und dunkel. Dort bleibt mehr Abstand.
        var holes = bad
        for y in 0..<h {
            let v = (Double(y) - eye) / ipd
            for x in 0..<w where holes[y * w + x] > 0 && !(v > 0.5 && v < 0.95 && abs(Double(x) - mid) < 0.27 * ipd) { holes[y * w + x] = 0 }
        }
        bad = Blur.box(bad, w, h, radius: radius(1, mm))
        holes = Blur.box(holes, w, h, radius: radius(2.5, mm))
        for i in m.indices where bad[i] > 0.2 || holes[i] > 0.04 { m[i] = 0 }
        return islands(m, w, h, mm, cell: max(2, Int(mm)))
    }

    /// Kleine Reste zwischen Haaren und im Schatten weg, es zählen nur zusammenhängende Flächen ab drei Quadratzentimetern
    private static func islands(_ mask: [Float], _ w: Int, _ h: Int, _ mm: Double, cell c: Int) -> [Float] {
        var m = mask
        let cw = (w + c - 1) / c, ch = (h + c - 1) / c
        var full = [Int](repeating: 0, count: cw * ch)
        for y in 0..<h { for x in 0..<w where m[y * w + x] > 0 { full[y / c * cw + x / c] += 1 } }
        var seen = full.map { $0 < c * c / 2 }, keep = [Bool](repeating: false, count: cw * ch)
        for s in full.indices where !seen[s] {
            var stack = [s], all: [Int] = []
            seen[s] = true
            while let i = stack.popLast() {
                all.append(i)
                let x = i % cw, y = i / cw
                for (a, b) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)] where a >= 0 && b >= 0 && a < cw && b < ch && !seen[b * cw + a] { seen[b * cw + a] = true; stack.append(b * cw + a) }
            }
            if Double(all.count * c * c) >= 300 * mm * mm { for i in all { keep[i] = true } }
        }
        for y in 0..<h { for x in 0..<w where !keep[y / c * cw + x / c] { m[y * w + x] = 0 } }
        return m
    }

    /// Zeichnet Vielecke in eine Maske
    static func fill(_ shapes: [[Pt]], _ w: Int, _ h: Int) -> [Float] {
        var m = [Float](repeating: 0, count: w * h)
        for p in shapes where p.count > 2 {
            let y0 = max(0, Int(p.map(\.y).min()!)), y1 = min(h - 1, Int(p.map(\.y).max()!))
            guard y0 <= y1 else { continue }
            for y in y0...y1 {
                let v = Double(y) + 0.5
                var cuts: [Double] = []
                for (i, a) in p.enumerated() {
                    let b = p[(i + 1) % p.count]
                    if (a.y <= v) != (b.y <= v) { cuts.append(a.x + (v - a.y) / (b.y - a.y) * (b.x - a.x)) }
                }
                cuts.sort()
                for k in stride(from: 0, to: cuts.count - 1, by: 2) {
                    let from = max(0, Int(cuts[k].rounded(.up))), to = min(w - 1, Int(cuts[k + 1]))
                    if from <= to { for x in from...to { m[y * w + x] = 1 } }
                }
            }
        }
        return m
    }

    /// Zu welcher Stelle im Gesicht ein Punkt gehört, in Bildpunkten der vollen Fläche
    static func zone(_ x: Double, _ y: Double) -> SkinZone? {
        let u = (x - (eyeL.x + eyeR.x) / 2) / ipd, v = (y - eyeL.y) / ipd
        if v < -0.36 { return abs(u) < 0.72 ? .forehead : nil }
        if v > 0.02, v < 0.84, abs(u) < 0.17 + 0.16 * max(0, v) { return .nose }
        if v > 1.42 { return abs(u) < 0.52 ? .chin : nil }
        if v > 0.16, v < 1.32, abs(u) > 0.24 { return u < 0 ? .right : .left }
        return nil
    }

    static func scan(_ img: PixelImage, _ f: SkinFace) -> SkinScan? {
        let k = scale(img.w), mm = Self.mm * k
        guard abs(Double(img.h) - Double(height) * k) < 2 else { return nil }
        let tight = mask(img, f), wide = mask(img, f, wide: true), m = maps(img, tight), grain = max(1, Int((3 * k).rounded()))
        // Unter 36 Quadratzentimetern Haut ist zu viel verdeckt oder dunkel
        guard m.mask.reduce(0, +) > 3600 * Float(mm * mm), let (heat, pale) = redness(m, mm: mm) else { return nil }
        var sum: [SkinZone: (Double, Double)] = [:], all = 0.0, n = 0.0, hot = 0.0
        for y in stride(from: 0, to: m.h, by: grain) {
            for x in stride(from: 0, to: m.w, by: grain) where m.mask[y * m.w + x] > 0 {
                let v = Double(heat[y * m.w + x] - pale)
                all += v; n += 1
                if v > Double(flush) { hot += 1 }
                if let z = zone(Double(x) / k, Double(y) / k) { let o = sum[z] ?? (0, 0); sum[z] = (o.0 + v, o.1 + 1) }
            }
        }
        var out = SkinScan(red: all / n, flushed: hot / n)
        // Unter zwei Quadratzentimetern sagt eine Stelle nichts
        for (z, s) in sum where s.1 * Double(grain * grain) > 200 * mm * mm { out.zones[z.rawValue] = s.0 / s.1 }
        out.even = steady(out)

        let w = Double(m.w), h = Double(m.h)
        func spot(_ kind: SkinSpot.Kind, _ a: Mark, _ full: Double) -> SkinSpot { SkinSpot(kind: kind, x: a.x / w, y: a.y / h, r: a.size * mm / 2 / w, strength: min(1, max(0.1, a.depth / full))) }
        // Oben auf der Stirn sitzen auch Pickel, für die Rötung zählt sie dort nicht
        var both = tight
        for y in 0..<max(0, Int((eyeL.y - 0.36 * ipd) * k)) { for x in 0..<img.w { both[y * img.w + x] = max(tight[y * img.w + x], wide[y * img.w + x]) } }
        let red = marks(maps(img, both), .red, mm: mm, fine: 0.35, wide: 4, floor: 3, noise: 3).filter(pimple).sorted { $0.depth * $0.blood > $1.depth * $1.blood }
        out.spots += red.prefix(40).map { spot(.pimple, $0, 22) }
        if out.even { out.spots += patches(m, heat, pale, mm, step: max(2, Int(mm))) }

        out.sharp = k > 0.9 && detail(m) > 0.55
        if out.sharp {
            let c = clogged(maps(img, wide), mm: mm), away = out.spots.filter { $0.kind == .pimple }
            // Was schon als Pickel zählt, ist nicht noch ein Mitesser
            func free(_ a: Mark) -> Bool { !away.contains { hypot($0.x * w - a.x, $0.y * h - a.y) < $0.r * w + mm } }
            out.forehead = c.forehead
            out.spots += c.closed.filter(free).prefix(150).map { spot(.bump, $0, 20) } + c.open.filter(free).prefix(150).map { spot(.pore, $0, 20) }
        }
        out.version = SkinScan.current
        return out
    }

    // MARK: Mitesser

    /// Offene Mitesser sind kleine dunkle Punkte. Geschlossene sind Huckel, die das Licht fangen: auf einer Seite hell, auf der anderen oft dunkel.
    static func clogged(_ m: Maps, mm: Double) -> (open: [Mark], closed: [Mark], forehead: Double) {
        let skin = shaved(m, mm)
        var free = 0.0, all = 0.0
        for y in stride(from: 0, to: m.h, by: 4) { for x in stride(from: 0, to: m.w, by: 4) where zone(Double(x) * Self.mm / mm, Double(y) * Self.mm / mm) == .forehead { all += 1; free += Double(skin.mask[y * m.w + x]) } }
        var closed: [Mark] = []
        for a in marks(skin, .light, mm: mm, fine: 0.25, wide: 1.25, floor: 6, noise: 3.9, low: 0.6).filter(bump).sorted(by: { $0.peak > $1.peak }) where !closed.contains(where: { near($0, a, 1.3 * mm) }) { closed.append(a) }
        var open: [Mark] = []
        for a in marks(skin, .dark, mm: mm, fine: 0.15, wide: 1.1, floor: 7.4, noise: 4.3, low: 0.6).filter(pore).sorted(by: { $0.peak > $1.peak }) {
            // Auf den Wangen und dem Nasenrücken sind dunkle Punkte eher Sommersprossen und Leberflecken
            guard let z = zone(a.x * Self.mm / mm, a.y * Self.mm / mm), z != .left, z != .right, z != .nose || a.y * Self.mm / mm > eyeL.y + 0.36 * ipd else { continue }
            // Die dunkle Seite eines Huckels ist kein zweiter Mitesser
            guard !closed.contains(where: { near($0, a, 1.9 * mm) }), !open.contains(where: { near($0, a, 1.3 * mm) }) else { continue }
            open.append(a)
        }
        return (open, closed, all > 0 ? free / all : 1)
    }

    private static func near(_ a: Mark, _ b: Mark, _ d: Double) -> Bool { hypot(a.x - b.x, a.y - b.y) < d }

    /// Ohne Haare: Wo es dicht an dicht hell und dunkel wechselt, ist es kein Huckel
    private static func shaved(_ m: Maps, _ mm: Double) -> Maps {
        let near = Blur.masked(m.green, m.mask, m.w, m.h, radius: radius(0.12, mm)), far = Blur.masked(m.green, m.mask, m.w, m.h, radius: radius(1, mm))
        var e = far
        for i in e.indices { let d = m.mask[i] > 0 ? far[i] - near[i] : 0; e[i] = min(900, d * d) }
        let busy = Blur.masked(e, m.mask, m.w, m.h, radius: radius(2.2, mm))
        var some: [Float] = []
        for i in stride(from: 0, to: busy.count, by: 11) where m.mask[i] > 0 { some.append(busy[i]) }
        guard some.count > 100 else { return m }
        some.sort()
        let limit = max(12, some[some.count / 2] * 6)
        var hair = [Float](repeating: 0, count: m.w * m.h), out = m
        for i in hair.indices where m.mask[i] > 0 && busy[i] > limit { hair[i] = 1 }
        hair = Blur.box(hair, m.w, m.h, radius: radius(1.5, mm))
        for i in hair.indices where hair[i] > 0.05 { out.mask[i] = 0 }
        return out
    }

    /// So verschieden rot sind zwei Wangen nie, und so rot ist kein Gesicht im Schnitt. Dann war es das Licht.
    private static func steady(_ s: SkinScan) -> Bool {
        if let l = s.zones[SkinZone.left.rawValue], let r = s.zones[SkinZone.right.rawValue], abs(l - r) > 10 { return false }
        return s.red < 16
    }

    /// Klein, rund und deutlich röter als der Ring drumherum. Leberflecken fallen über den Blutanteil raus.
    static func pimple(_ a: Mark) -> Bool { a.size >= 1.5 && a.size <= 9 && a.round > 0.45 && a.blood >= 0.5 && a.depth * a.blood >= 5 }

    /// Klein, dunkel und rund. Leberflecken sind größer oder viel dunkler.
    static func pore(_ a: Mark) -> Bool { a.size >= 0.35 && a.size <= 2.2 && a.round > 0.45 && !(a.size >= 1.2 && a.depth > 16) }

    /// Klein und rund und heller als die Haut drumherum. Kleiner ist nur ein Glanzpunkt.
    static func bump(_ a: Mark) -> Bool { a.size >= 0.5 && a.size <= 3 && a.round > 0.42 }

    /// Größere rote Bereiche, höchstens vier. Gezeichnet wird der größte Kreis, der ganz hineinpasst. Sonst läge er halb auf dem Mund.
    private static func patches(_ m: Maps, _ heat: [Float], _ pale: Float, _ mm: Double, step: Int) -> [SkinSpot] {
        // Grobes Raster reicht, die Ränder sind ohnehin weich
        let w = m.w / step, h = m.h / step
        func at(_ i: Int) -> Int { (i / w * step + step / 2) * m.w + i % w * step + step / 2 }
        let on = (0..<w * h).map { i in m.mask[at(i)] > 0 && heat[at(i)] - pale > flush + 1 }
        // Wie weit es von jeder Stelle bis zum Rand ist: einmal von oben links, einmal von unten rechts
        var deep = on.map { $0 ? Float(1e6) : 0 }
        for back in [false, true] {
            for n in 0..<w * h {
                let i = back ? w * h - 1 - n : n, x = i % w, y = i / w, s = back ? 1 : -1
                guard on[i] else { continue }
                func far(_ dx: Int, _ dy: Int, _ d: Float) { let a = x + dx, b = y + dy; deep[i] = min(deep[i], (a >= 0 && b >= 0 && a < w && b < h ? deep[b * w + a] : 0) + d) }
                far(s, 0, 1); far(0, s, 1); far(s, s, 1.4142); far(-s, s, 1.4142)
            }
        }
        var seen = on.map { !$0 }, out: [(Double, SkinSpot)] = []
        for s in on.indices where !seen[s] {
            var stack = [s], n = 0.0, top: Float = 0, mid = s
            seen[s] = true
            while let i = stack.popLast() {
                let x = i % w, y = i / w
                n += 1
                if deep[i] > deep[mid] { mid = i }
                top = max(top, heat[at(i)] - pale)
                for (a, b) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)] where a >= 0 && b >= 0 && a < w && b < h && !seen[b * w + a] { seen[b * w + a] = true; stack.append(b * w + a) }
            }
            // Ab gut einem Quadratzentimeter. Ein schmaler Streifen ist eher ein Schatten.
            let r = Double(deep[mid]) * Double(step)
            guard n * Double(step * step) / (mm * mm) > 120, r > 4.5 * mm else { continue }
            out.append((n, SkinSpot(kind: .patch, x: (Double(mid % w) + 0.5) * Double(step) / Double(m.w), y: (Double(mid / w) + 0.5) * Double(step) / Double(m.h), r: r / Double(m.w), strength: min(1, Double(top) / 24))))
        }
        return out.sorted { $0.0 > $1.0 }.prefix(4).map(\.1)
    }

    /// Wie viel feine Zeichnung die Haut hat. Bei einem unscharfen Foto ist es fast nichts.
    static func detail(_ m: Maps) -> Double {
        let a = Blur.masked(m.green, m.mask, m.w, m.h, radius: 1), b = Blur.masked(m.green, m.mask, m.w, m.h, radius: 4)
        var s = 0.0, n = 0.0
        for i in stride(from: 0, to: a.count, by: 5) where m.mask[i] > 0 { s += Double(abs(a[i] - b[i])); n += 1 }
        return n > 0 ? s / n : 0
    }
}
