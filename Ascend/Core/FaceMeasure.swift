import Foundation

/// Misst auf dem ausgerichteten Gesicht. Beide Augen liegen immer an derselben Stelle,
/// deshalb sind Fotos aus verschiedenen Tagen direkt vergleichbar.
enum FaceMeasure {
    static let width = 512
    static let height = 680
    static let eyeL = Pt(x: 176, y: 280)
    static let eyeR = Pt(x: 336, y: 280)
    static let ipd = 160.0
    /// Angenommener Augenabstand in cm. Für die Veränderung ist nur wichtig, dass er gleich bleibt.
    static let ipdCm = 6.1

    private struct Ellipse {
        var c: Pt, rx: Double, ry: Double
        func contains(_ x: Double, _ y: Double) -> Bool {
            let dx = (x - c.x) / rx, dy = (y - c.y) / ry
            return dx * dx + dy * dy <= 1
        }
    }

    private static func trimmedMean(_ v: [Float]) -> Double? {
        guard v.count >= 40 else { return nil }
        let s = v.sorted()
        let cut = s.count / 6
        let mid = s[cut..<(s.count - cut)]
        return Double(mid.reduce(0, +)) / Double(mid.count)
    }

    /// Wie verschieden die beiden Wangen beleuchtet sind, in Helligkeit und Farbe. Ab 1 fällt es deutlich auf.
    static func light(_ img: PixelImage) -> Double? {
        let mid = (eyeL.x + eyeR.x) / 2
        func cheek(_ side: Double) -> (l: Double, a: Double, b: Double)? {
            let e = Ellipse(c: Pt(x: mid + side * 0.62 * ipd, y: eyeL.y + 0.64 * ipd), rx: 0.18 * ipd, ry: 0.18 * ipd)
            var l: [Float] = [], a: [Float] = [], b: [Float] = []
            for y in max(0, Int(e.c.y - e.ry))...min(img.h - 1, Int(e.c.y + e.ry)) {
                for x in max(0, Int(e.c.x - e.rx))...min(img.w - 1, Int(e.c.x + e.rx)) where e.contains(Double(x), Double(y)) {
                    let i = (y * img.w + x) * 4, c = Lab.from(img.px[i], img.px[i + 1], img.px[i + 2])
                    l.append(c.l); a.append(c.a); b.append(c.b)
                }
            }
            guard let L = trimmedMean(l), let A = trimmedMean(a), let B = trimmedMean(b) else { return nil }
            return (L, A, B)
        }
        guard let l = cheek(-1), let r = cheek(1) else { return nil }
        return max(abs(l.l - r.l) / 14, hypot(l.a - r.a, l.b - r.b) / 8)
    }

    private static func lightness(_ img: PixelImage, _ e: Ellipse) -> Double? {
        var v: [Float] = []
        for y in max(0, Int(e.c.y - e.ry))...min(img.h - 1, Int(e.c.y + e.ry)) {
            for x in max(0, Int(e.c.x - e.rx))...min(img.w - 1, Int(e.c.x + e.rx)) where e.contains(Double(x), Double(y)) {
                let i = (y * img.w + x) * 4
                v.append(Lab.from(img.px[i], img.px[i + 1], img.px[i + 2]).l)
            }
        }
        return trimmedMean(v)
    }

    /// Schatten unter den Augen: Wange minus Augenring. 0 heißt gleich hell.
    /// lids: y-Höhe der Unterlider auf dem ausgerichteten Bild
    static func eyes(_ img: PixelImage, lids: (left: Double, right: Double)? = nil) -> Double? {
        let l = lids ?? (eyeL.y + 0.09 * ipd, eyeR.y + 0.09 * ipd)
        var sum = 0.0, n = 0.0
        for (eye, lid, side) in [(eyeL, l.left, -1.0), (eyeR, l.right, 1.0)] {
            let under = Ellipse(c: Pt(x: eye.x, y: lid + 0.15 * ipd), rx: 0.17 * ipd, ry: 0.065 * ipd)
            let cheek = Ellipse(c: Pt(x: eye.x + side * 0.05 * ipd, y: lid + 0.52 * ipd), rx: 0.16 * ipd, ry: 0.11 * ipd)
            if let a = lightness(img, under), let b = lightness(img, cheek) { sum += b - a; n += 1 }
        }
        return n > 0 ? sum / n : nil
    }

    /// Unruhe der Haut: Rötungen und Flecken auf Wangen, Stirn und Kinn. Kleiner ist glatter.
    static func skin(_ img: PixelImage) -> Double? {
        let mid = (eyeL.x + eyeR.x) / 2, y0 = eyeL.y
        let zones = [
            Ellipse(c: Pt(x: eyeL.x - 0.13 * ipd, y: y0 + 0.64 * ipd), rx: 0.20 * ipd, ry: 0.19 * ipd),
            Ellipse(c: Pt(x: eyeR.x + 0.13 * ipd, y: y0 + 0.64 * ipd), rx: 0.20 * ipd, ry: 0.19 * ipd),
            Ellipse(c: Pt(x: mid, y: y0 - 0.58 * ipd), rx: 0.36 * ipd, ry: 0.13 * ipd),
            Ellipse(c: Pt(x: mid, y: y0 + 1.62 * ipd), rx: 0.20 * ipd, ry: 0.09 * ipd),
        ]
        let w = img.w, h = img.h
        var L = [Float](repeating: 0, count: w * h), A = L, B = L, m = L
        var cl: [Float] = [], ca: [Float] = [], cb: [Float] = []
        for (k, z) in zones.enumerated() {
            for y in max(0, Int(z.c.y - z.ry))...min(h - 1, Int(z.c.y + z.ry)) {
                for x in max(0, Int(z.c.x - z.rx))...min(w - 1, Int(z.c.x + z.rx)) where z.contains(Double(x), Double(y)) {
                    let i = y * w + x
                    let c = Lab.from(img.px[i * 4], img.px[i * 4 + 1], img.px[i * 4 + 2])
                    L[i] = c.l; A[i] = c.a; B[i] = c.b; m[i] = 1
                    if k < 2 { cl.append(c.l); ca.append(c.a); cb.append(c.b) }
                }
            }
        }
        guard cl.count > 500 else { return nil }
        let ml = cl.sorted()[cl.count / 2], ma = ca.sorted()[ca.count / 2], mb = cb.sorted()[cb.count / 2]
        var kept = 0
        for i in m.indices where m[i] > 0 {
            // Haare, Schatten und Hintergrund fliegen raus
            if abs(L[i] - ml) > 20 || abs(A[i] - ma) > 16 || abs(B[i] - mb) > 16 { m[i] = 0 } else { kept += 1 }
        }
        guard kept > 800 else { return nil }
        let fine = max(1, Int(ipd * 0.012)), broad = Int(ipd * 0.09)
        let a1 = Blur.masked(A, m, w, h, radius: fine), a2 = Blur.masked(A, m, w, h, radius: broad)
        let l1 = Blur.masked(L, m, w, h, radius: fine), l2 = Blur.masked(L, m, w, h, radius: broad)
        // Nur was röter oder dunkler ist als die Haut drumherum, Glanzstellen zählen nicht
        var red = 0.0, dark = 0.0
        for i in m.indices where m[i] > 0 {
            let da = Double(max(0, a1[i] - a2[i])), dl = Double(min(0, l1[i] - l2[i]))
            red += da * da; dark += dl * dl
        }
        return (red / Double(kept)).squareRoot() + 0.5 * (dark / Double(kept)).squareRoot()
    }

    /// Wie weit die Haare neben dem Gesicht unter die Augenbraue reichen, in cm
    static func hair(_ mask: Mask) -> Double? {
        guard mask.w == width, mask.h == height else { return nil }
        let mid = (eyeL.x + eyeR.x) / 2
        let brow = Int(eyeL.y - 0.36 * ipd), end = Int(eyeL.y + 1.5 * ipd)
        var total = 0.0
        for side in [-1.0, 1.0] {
            let xs = stride(from: 0.98, through: 1.36, by: 0.02).map { Int(mid + side * $0 * ipd) }.filter { $0 >= 0 && $0 < mask.w }
            guard !xs.isEmpty else { return nil }
            var last = brow, gap = 0
            for y in brow..<min(end, mask.h) {
                let hit = xs.reduce(0) { $0 + (mask.on($1, y) ? 1 : 0) }
                if hit * 4 >= xs.count { last = y; gap = 0 } else { gap += 1; if gap > 6 { break } }
            }
            total += Double(last - brow)
        }
        return total / 2 / ipd * ipdCm
    }

    /// Haarmaske ohne Kamera-Hilfe: dunkler als die Haut und Teil der Person
    static func guessHair(_ img: PixelImage, person: Mask) -> Mask? {
        guard img.w == width, img.h == height, person.w == width, person.h == height else { return nil }
        let mid = (eyeL.x + eyeR.x) / 2
        var top: [Float] = [], skin: [Float] = []
        for y in stride(from: Int(eyeL.y - 1.30 * ipd), to: Int(eyeL.y - 0.95 * ipd), by: 3) where y >= 0 {
            for x in stride(from: Int(mid - 0.4 * ipd), to: Int(mid + 0.4 * ipd), by: 3) where person.on(x, y) {
                let i = (y * width + x) * 4
                top.append(Lab.from(img.px[i], img.px[i + 1], img.px[i + 2]).l)
            }
        }
        for y in stride(from: Int(eyeL.y + 0.6 * ipd), to: Int(eyeL.y + 0.85 * ipd), by: 3) {
            for x in stride(from: Int(eyeL.x - 0.1 * ipd), to: Int(eyeL.x + 0.1 * ipd), by: 3) {
                let i = (y * width + x) * 4
                skin.append(Lab.from(img.px[i], img.px[i + 1], img.px[i + 2]).l)
            }
        }
        guard top.count > 30, skin.count > 10 else { return nil }
        let hl = top.sorted()[top.count / 2], sl = skin.sorted()[skin.count / 2]
        guard sl - hl > 14 else { return nil }
        let limit = hl + (sl - hl) * 0.45
        var out = [UInt8](repeating: 0, count: width * height)
        for i in 0..<(width * height) where person.px[i] > 127 {
            if Lab.from(img.px[i * 4], img.px[i * 4 + 1], img.px[i * 4 + 2]).l < limit { out[i] = 255 }
        }
        return Mask(w: width, h: height, px: out)
    }
}

/// Was sich seit deinen ersten App-Fotos getan hat.
/// Verglichen werden immer mehrere Fotos am Anfang mit mehreren vom Ende, und nur solche mit gleichmäßigem Licht. Ein einzelnes Bild sagt nichts.
enum FaceTrend {
    enum Kind: String, CaseIterable, Identifiable {
        case eyes, skin, hair
        var id: String { rawValue }
        var title: String {
            switch self {
            case .eyes: return "Augenringe"
            case .skin: return "Haut"
            case .hair: return "Haare"
            }
        }
        var key: KeyPath<FaceMetrics, Double?> {
            switch self {
            case .eyes: return \.eyes
            case .skin: return \.skin
            case .hair: return \.hair
            }
        }
        /// Ab hier ist es mehr als der normale Unterschied zwischen zwei Fotos
        var noise: Double { self == .hair ? 0.4 : 10 }
        /// So viele Fotos zählen am Anfang und am Ende
        fileprivate var some: Int { self == .hair ? 5 : 3 }
        /// So viele Tage müssen dazwischenliegen. Haare wachsen gut einen Zentimeter im Monat, vorher sieht man nur, wie sie gerade fallen.
        fileprivate var apart: Int { self == .hair ? 21 : 6 }
    }

    struct Change: Equatable {
        var kind: Kind
        /// Augen und Haut: Prozent besser (+) oder schlechter (−). Haare: cm länger.
        var value: Double
        var sure: Bool
        var text: String {
            kind == .hair ? Num.change(value, digits: 1, unit: "cm") : Num.change(value)
        }
        var words: String {
            if !sure { return "kein klarer Unterschied" }
            switch kind {
            case .eyes: return value > 0 ? "heller als am Anfang" : "gerade dunkler als am Anfang"
            case .skin: return value > 0 ? "ruhiger als am Anfang" : "gerade unruhiger als am Anfang"
            case .hair: return "länger als am Anfang"
            }
        }
    }

    /// Fotos aus der App, die sich vergleichen lassen, das älteste zuerst
    private static func fair(_ f: [FaceEntry], _ k: Kind) -> [FaceEntry] {
        f.filter { $0.guided && $0.metrics.fair && $0.metrics[keyPath: k.key] != nil }.sorted { $0.day < $1.day }
    }

    /// Mittlerer Wert, damit ein schlechtes Bild nichts verfälscht
    private static func middle(_ f: some Sequence<FaceEntry>, _ k: Kind) -> Double? { HealthBaseline.median(f.compactMap { $0.metrics[keyPath: k.key] }) }

    private static func change(_ k: Kind, _ a: Double, _ b: Double) -> Change {
        if k == .hair { return Change(kind: k, value: b - a, sure: b - a >= k.noise) }
        // Ein Mindestwert unten verhindert riesige Prozentzahlen bei winzigen Unterschieden
        let v = max(-100, min(100, (a - b) / max(a, k == .eyes ? 8 : 1) * 100))
        return Change(kind: k, value: v, sure: abs(v) >= k.noise)
    }

    /// Die ersten App-Fotos gegen die letzten. nil, solange es zu wenige sind.
    static func change(_ k: Kind, faces: [FaceEntry]) -> Change? {
        let l = fair(faces, k)
        guard l.count >= 2 * k.some, let first = l.first, let last = l.last, last.day - first.day >= k.apart,
              let a = middle(l.prefix(k.some), k), let b = middle(l.suffix(k.some), k) else { return nil }
        // Ohne Friseur werden Haare nicht kürzer. Dann lagen sie nur anders.
        if k == .hair, b < a { return nil }
        return change(k, a, b)
    }

    /// Wie viele Fotos mit gutem Licht noch fehlen, bis die ersten Werte da sind. 0 heißt: genug.
    static func missing(_ faces: [FaceEntry]) -> Int { max(0, 2 * Kind.eyes.some - fair(faces, .eyes).count) }

    /// Vorher und nachher um einen Tag herum, zum Beispiel seit dem Augenserum. Zählt erst eine Woche danach und ab drei Fotos auf jeder Seite.
    static func around(_ day: Day, _ k: Kind, faces: [FaceEntry]) -> Change? {
        let l = fair(faces, k), before = l.filter { $0.day <= day }, after = l.filter { $0.day >= day + 7 }
        guard k != .hair, before.count > 2, after.count > 2, let a = middle(before.suffix(5), k), let b = middle(after.suffix(5), k) else { return nil }
        return change(k, a, b)
    }
}
