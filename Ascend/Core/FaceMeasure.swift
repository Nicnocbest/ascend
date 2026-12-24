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

/// Was sich seit dem Startfoto getan hat.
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
        var noise: Double { self == .hair ? 0.3 : 8 }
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
            case .eyes: return value > 0 ? "heller als am Start" : "gerade dunkler als am Start"
            case .skin: return value > 0 ? "ruhiger als am Start" : "gerade unruhiger als am Start"
            case .hair: return value > 0 ? "länger seit App-Start" : "kürzer seit App-Start"
            }
        }
    }

    /// Mittlerer Wert der letzten Fotos, damit ein schlecht belichtetes Bild nichts verfälscht
    static func now(_ f: [FaceEntry], _ key: KeyPath<FaceMetrics, Double?>, count: Int = 5) -> Double? {
        HealthBaseline.median(Array(f.filter(\.guided).compactMap { $0.metrics[keyPath: key] }.suffix(count)))
    }

    /// from: das Foto, mit dem verglichen wird
    static func change(_ kind: Kind, from start: FaceEntry, faces: [FaceEntry]) -> Change? {
        let later = faces.filter { $0.id != start.id && $0.day >= start.day }
        guard let a = start.metrics[keyPath: kind.key], let b = now(later, kind.key) else { return nil }
        if kind == .hair {
            // Haare nur mit App-Fotos vergleichen: dort kommt die Haarmaske von der Kamera
            return start.guided ? Change(kind: kind, value: b - a, sure: abs(b - a) >= kind.noise) : nil
        }
        // Ein Mindestwert unten verhindert riesige Prozentzahlen bei winzigen Unterschieden
        let base = max(a, kind == .eyes ? 8 : 1)
        let v = max(-100, min(100, (a - b) / base * 100))
        return Change(kind: kind, value: v, sure: abs(v) >= kind.noise)
    }

    /// Vorher und nachher um einen Tag herum, zum Beispiel seit dem Augenserum. Zählt erst eine Woche danach und ab drei Fotos auf jeder Seite.
    static func around(_ day: Day, _ kind: Kind, faces: [FaceEntry]) -> Change? {
        let before = faces.filter { $0.guided && $0.day <= day && $0.metrics[keyPath: kind.key] != nil }, after = faces.filter { $0.guided && $0.day >= day + 7 && $0.metrics[keyPath: kind.key] != nil }
        guard kind != .hair, before.count > 2, after.count > 2, let a = now(before, kind.key), let b = now(after, kind.key) else { return nil }
        let v = max(-100, min(100, (a - b) / max(a, kind == .eyes ? 8 : 1) * 100))
        return Change(kind: kind, value: v, sure: abs(v) >= kind.noise)
    }

    /// Fortschritt zum Mod Cut nach Kalender, 0…1
    static func modCut(_ s: Settings, today: Day) -> Double {
        let span = max(1, s.modCut - s.lastCut)
        return min(1, max(0, Double(today - s.lastCut) / Double(span)))
    }
}
