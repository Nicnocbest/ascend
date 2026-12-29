import Foundation

/// Foto von der Seite: Wo ist der Kopf, und wohin schaust du? Alles in Bildpunkten, y nach unten.
/// Deine linke Seite sieht man, wenn die Nase im Foto nach links zeigt. Gespiegelt wird nie.
enum Profile {
    struct Found: Equatable {
        /// Ausschnitt mit dem Kopf darin, so hoch und breit wie alle Fotos in Ascend
        var x: Double, y: Double, wide: Double
        /// nil: war nicht sicher zu erkennen
        var side: Angle?
    }

    /// An diesen Stellen liegen Nase und Ohr im fertigen Foto, als Anteil der Breite und Höhe
    static let nose = Pt(x: 0.18, y: 0.52), ear = Pt(x: 0.67, y: 0.445)
    private static let shape = Double(FaceMeasure.height) / Double(FaceMeasure.width)

    /// Nase und Ohr sind da: der genaueste Weg
    static func find(nose n: Pt, ear e: Pt) -> Found? {
        let d = abs(n.x - e.x)
        // Fast übereinander heißt: von vorne, oder die Punkte stimmen nicht. So weit nach unten kippt niemand den Kopf.
        guard d > 8, abs(n.y - e.y) < d * 0.9 else { return nil }
        let left = n.x < e.x, wide = d / (ear.x - nose.x)
        return Found(x: n.x - wide * (left ? nose.x : 1 - nose.x), y: n.y - wide * shape * nose.y, wide: wide, side: left ? .left : .right)
    }

    /// Sonst aus dem Umriss: Das Gesicht sitzt vorne am Kopf, dahinter kommt nur noch Haar.
    /// face: Rahmen ums Gesicht. Maske und Rahmen in denselben Bildpunkten.
    static func find(_ m: Mask, face: CGRect) -> Found? {
        let top = Int(face.minY), chin = min(m.h - 1, Int(face.maxY)), mid = Int(face.midX), h = Double(face.height)
        guard h > 12, chin > top, mid >= 0, mid < m.w else { return nil }
        // Von der Stirn nach oben, bis kein Haar mehr kommt
        var crown = max(0, top)
        let floor = max(0, Int(Double(top) - h * 0.9))
        while crown > floor, row(m, crown - 1, near: mid, reach: Int(h)) != nil { crown -= 1 }
        var a: [Int] = [], b: [Int] = []
        // Nur bis knapp unter die Nase, darunter fangen Hals und Schultern an
        for y in crown...max(crown, Int(Double(face.minY) + h * 0.72)) {
            guard let r = row(m, y, near: mid, reach: Int(h)) else { continue }
            a.append(r.lowerBound); b.append(r.upperBound)
        }
        guard a.count > 8 else { return nil }
        // Einzelne Ausreißer zählen nicht
        a.sort(); b.sort()
        let x0 = Double(a[a.count / 20]), x1 = Double(b[b.count - 1 - b.count / 20]), long = x1 - x0
        guard long > h * 0.6 else { return nil }
        let off = (Double(face.midX) - (x0 + x1) / 2) / long
        let side: Angle? = abs(off) < 0.05 ? nil : off < 0 ? .left : .right
        // Von der Nase bis zum Hinterkopf sind es gut 21 cm, das Foto zeigt knapp 25
        let wide = max(long / 0.87, (Double(chin) - Double(crown)) * 1.12 / shape)
        let x = side == .left ? x0 - wide * nose.x * 0.8 : side == .right ? x1 - wide * (1 - nose.x * 0.8) : (x0 + x1 - wide) / 2
        return Found(x: x, y: Double(chin) - wide * shape * 0.77, wide: wide, side: side)
    }

    /// Das Stück der Person in dieser Zeile, das am Gesicht hängt. Kleine Löcher zählen nicht.
    private static func row(_ m: Mask, _ y: Int, near x: Int, reach: Int) -> ClosedRange<Int>? {
        guard y >= 0, y < m.h else { return nil }
        guard let s = (0...max(1, reach / 2)).lazy.flatMap({ [x - $0, x + $0] }).first(where: { m.on($0, y) }) else { return nil }
        func run(_ way: Int) -> Int {
            var at = s, gap = 0, p = s + way
            while p >= 0, p < m.w, gap < 4 { if m.on(p, y) { at = p; gap = 0 } else { gap += 1 }; p += way }
            return at
        }
        return run(-1)...run(1)
    }

    /// Ausschnitt für ein Foto, das schon gespeichert ist: linke obere Ecke und Breite, als Anteil vom Bild.
    /// Nie größer als das Foto, nie so nah, dass es unscharf wird. nil: Das ganze Foto passt schon.
    static func view(_ f: Found, width: Double) -> [Double]? {
        let wide = min(1, max(0.4, f.wide / width)), high = width * shape
        guard wide < 0.96 else { return nil }
        return [min(1 - wide, max(0, f.x / width)), min(1 - wide, max(0, f.y / high)), wide]
    }

    // MARK: Einsortieren

    /// Trägt ein, was auf den Fotos zu sehen ist. Steht eins auf der falschen Seite, wechselt es dorthin, wo es hingehört.
    static func sort(_ seen: [UUID: (view: [Double]?, side: Angle?)], in d: inout AppData) {
        for i in d.faces.indices {
            guard d.faces[i].angle != .front, let s = seen[d.faces[i].id] else { continue }
            d.faces[i].view = s.view ?? [0, 0, 1]
            // Alte Fotos aus der Mediathek können gespiegelt sein, da gilt, was du gewählt hast
            if d.faces[i].guided, let side = s.side { move(i, side, in: &d) }
        }
    }

    /// Von Hand auf die andere Seite
    static func swap(_ f: FaceEntry, in d: inout AppData) {
        guard f.angle != .front, let i = d.faces.firstIndex(where: { $0.id == f.id }) else { return }
        move(i, f.angle == .left ? .right : .left, in: &d)
    }

    private static func move(_ i: Int, _ side: Angle, in d: inout AppData) {
        let old = d.faces[i].angle
        guard old != side else { return }
        d.faces[i].angle = side
        // War es dort der gewählte Start, gilt da wieder das erste Foto
        if d.anchor?[old.rawValue] == d.faces[i].id { d.anchor?[old.rawValue] = nil }
    }
}
