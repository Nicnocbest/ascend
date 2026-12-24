import Foundation

/// Wo die beiden Fotos im Vergleich liegen. Alle Fotos sind gleich ausgerichtet, deshalb zeigt derselbe Ausschnitt auf beiden dieselbe Stelle.
struct Stage: Equatable {
    enum Mode: Equatable {
        /// Nur der Start, es gibt noch nichts zu vergleichen
        case alone
        /// Übereinander, mit dem Finger verschiebbar
        case slide
        case pair
    }

    /// Wo das ganze Foto liegt und durch welches Fenster man es sieht
    struct Spot: Equatable {
        var photo: CGRect
        var window: CGRect
    }

    /// Mitte und Breite in Bildpunkten der Messfläche, siehe FaceMeasure
    struct Crop: Equatable { var x: Double; var y: Double; var wide: Double }

    var size: CGSize
    var before: Spot
    var after: Spot

    /// Breite zu Höhe: ein ganzes Foto, und eins von zweien nebeneinander. Die Hälften sind etwas schmaler, dann wird das Gesicht größer.
    static let whole = Double(FaceMeasure.width) / Double(FaceMeasure.height), half = 0.65
    static let gap = 3.0

    static func aspect(_ m: Mode) -> Double { m == .pair ? 2 * half : whole }

    /// cut: wo die Linie steht, 0…1. near: worauf beide Bilder herangefahren sind.
    init(width w: Double, _ mode: Mode, cut: Double = 0.5, near: FaceTrend.Kind? = nil) {
        if mode == .pair {
            let one = (w - Self.gap) / 2, h = w / Self.aspect(mode), crop = near.map { Self.crop($0, pair: true) }
            size = CGSize(width: w, height: h)
            let l = CGRect(x: 0, y: 0, width: one, height: h), r = CGRect(x: one + Self.gap, y: 0, width: one, height: h)
            before = Spot(photo: Self.place(crop, in: l), window: l)
            after = Spot(photo: Self.place(crop, in: r), window: r)
        } else {
            let all = CGRect(x: 0, y: 0, width: w, height: w / Self.whole)
            size = all.size
            let photo = Self.place(near.map { Self.crop($0, pair: false) }, in: all)
            // Das alte Foto liegt oben und deckt das neue bis zur Linie zu
            before = Spot(photo: photo, window: CGRect(x: 0, y: 0, width: mode == .alone ? w : w * min(1, max(0, cut)), height: all.height))
            after = Spot(photo: photo, window: all)
        }
    }

    /// Das Foto füllt sein Fenster immer ganz, auch wenn der Ausschnitt am Rand liegt
    private static func place(_ c: Crop?, in w: CGRect) -> CGRect {
        let pw = Double(FaceMeasure.width), ph = Double(FaceMeasure.height), ww = Double(w.width), wh = Double(w.height)
        let c = c ?? Crop(x: pw / 2, y: ph / 2, wide: pw)
        let s = max(ww / c.wide, ww / pw, wh / ph)
        let x = min(0, max(ww - pw * s, ww / 2 - c.x * s)), y = min(0, max(wh - ph * s, wh / 2 - c.y * s))
        return CGRect(x: Double(w.minX) + x, y: Double(w.minY) + y, width: pw * s, height: ph * s)
    }

    /// Wo gemessen wird, dahin fahren die Bilder. Nebeneinander ist es schmaler, da reicht ein Auge und eine Wange.
    static func crop(_ k: FaceTrend.Kind, pair: Bool) -> Crop {
        let mid = (FaceMeasure.eyeL.x + FaceMeasure.eyeR.x) / 2, y = FaceMeasure.eyeL.y, one = FaceMeasure.ipd
        switch k {
        case .eyes: return pair ? Crop(x: FaceMeasure.eyeL.x, y: y + 0.26 * one, wide: 1.06 * one) : Crop(x: mid, y: y + 0.2 * one, wide: 1.7 * one)
        case .skin: return pair ? Crop(x: FaceMeasure.eyeR.x + 0.06 * one, y: y + 0.67 * one, wide: 1.18 * one) : Crop(x: mid, y: y + 0.7 * one, wide: 1.8 * one)
        // Die Seite, an der sie unter die Augenbraue wachsen
        case .hair: return pair ? Crop(x: mid + 1.03 * one, y: y + 0.3 * one, wide: 1.25 * one) : Crop(x: mid + 0.8 * one, y: y + 0.3 * one, wide: 1.6 * one)
        }
    }
}
