import Foundation

/// Die ruhigen Bewegungen beim Kühlen und bei der Gesichtsmassage, im selben Feld wie das Gesicht: 200 mal 240.
/// Nur Punkte, gezeichnet wird in CareViews.
enum CareDrawing {
    private static func mirror(_ l: [Pt]) -> [Pt] { l.map { Pt(x: 200 - $0.x, y: $0.y) } }

    private static func ease(_ v: Double) -> Double {
        let t = min(1, max(0, v))
        return t * t * (3 - 2 * t)
    }

    // MARK: Kühlen

    /// Ein nasser Waschlappen, der sich auf Augen und Wangen legt
    struct Cloth: Equatable {
        /// Umriss, geschlossen
        var edge: [Pt]
        /// Naht am Rand entlang, auch geschlossen
        var hem: [Pt]
        /// Aufhänger an der Ecke
        var loop: [Pt]
        /// 0…1
        var alpha: Double
    }

    /// Einmal auflegen, liegen lassen, abnehmen
    static let layTime = 7.4

    /// Rechte Hälfte des Umrisses, von oben in der Mitte bis unten in der Mitte. Unten leicht gewellt, wie nasser Stoff.
    private static let half = [
        100.0, 98, 114, 98, 134, 96.5, 145, 97.5, 150.5, 98, 153, 101, 153, 106,
        153, 122, 151, 138, 149.6, 151, 149, 156.5, 146, 159.6, 140.5, 159.6, 128, 159.6, 116, 155.5, 100, 155.5,
    ]
    /// Genähter Saum, überall gleich weit vom Rand
    private static let hem = [
        100.0, 104.8, 114, 104.8, 132, 103.4, 141.5, 104.2, 145, 104.6, 146.4, 106.6, 146.3, 109.6,
        146.2, 123, 144.6, 136, 143.2, 148, 142.6, 151.2, 141, 152.8, 137.8, 152.8, 126, 152.6, 115, 148.8, 100, 148.8,
    ]
    /// Aufhänger an der Ecke
    private static let loop = [150.5, 100.5, 153, 93, 161, 90.5, 162.5, 96, 164, 101, 158, 104.5, 152.6, 104.5]

    /// held: Der Zähler läuft, er bleibt also liegen. Ohne Zeit liegt er einfach da.
    static func cloth(at time: Double?, held: Bool = false) -> Cloth {
        let t = time.map { held ? $0 : $0.truncatingRemainder(dividingBy: layTime) } ?? 3
        let down = ease(t / 1.3), up = held ? 0 : ease((t - 5.6) / 1.2)
        let lift = -24 * (1 - down) - 13 * up
        /// Beim Auflegen sinken die Seiten zuletzt, dann sieht er weich aus
        func fall(_ p: Pt) -> Pt {
            let side = abs(p.x - 100) / 55, late = ease((t - 0.25) / 1.45)
            return Pt(x: p.x, y: p.y + lift - 7 * side * side * (down - late) - 5 * side * side * up)
        }
        func round(_ v: [Double]) -> [Pt] {
            let right = Head.curve(v, 10)
            return (right + mirror(right).reversed().dropFirst().dropLast()).map(fall)
        }
        return Cloth(edge: round(half), hem: round(hem), loop: Head.curve(loop, 8).map(fall), alpha: down * (1 - up))
    }

    // MARK: Massage

    /// Eine Fingerspitze und ihre Spur
    struct Glide: Equatable {
        /// Vom Ende der Spur bis zur Fingerspitze
        var trail: [Pt]
        var alpha: Double
        var tip: Pt { trail[trail.count - 1] }
    }

    /// So lange dauert ein Strich
    static let stroke = 2.6

    /// Drei Finger von der Nase zu den Ohren
    private static let out = [
        [89.0, 125, 78, 134, 61, 134, 46, 122],
        [86.0, 138, 74, 148, 59, 146, 46, 133],
        [82.0, 152, 73, 161, 61, 158, 51, 145],
    ].map { Head.curve($0, 40) }

    /// Zwei Finger am Kiefer entlang und seitlich den Hals hinunter, weit weg vom Kehlkopf
    private static let down = [
        [48.0, 140, 51, 158, 58, 176, 66, 189, 70, 199, 72, 211, 72, 235],
        [57.0, 139, 60, 156, 67, 172, 76, 185, 80, 195, 81, 208, 81, 235],
    ].map { Head.curve($0, 24) }

    /// Über dem Schlüsselbein zur Mitte
    private static let collar = [[36.0, 224, 48, 227, 60, 228.5, 73, 228.5]].map { Head.curve($0, 24) }

    /// Von der Mitte vom Kinn am Kiefer entlang zu den Ohren
    private static let jaw = [
        [94.0, 197, 76, 191, 60, 175, 49, 150],
        [92.0, 186, 79, 181, 67, 168, 57, 146],
    ].map { Head.curve($0, 30) }

    /// Unter dem Auge zur Schläfe
    private static let under = [[87.0, 127, 74, 133, 58, 127, 47, 107]].map { Head.curve($0, 30) }

    /// Die Schulter als Halt fürs Auge, sonst hinge das Schlüsselbein in der Luft
    static let shoulder = Head.curve([75.0, 205, 68, 213, 50, 216.5, 28, 219], 24)

    /// In dieser Reihenfolge, so wie in der Anleitung
    private static let order: [(zone: CareZone, paths: [[Pt]])] = [(.collar, collar), (.neck, down), (.chin, jaw), (.cheeks, out), (.eyes, under)]

    /// Wo die Finger gerade sind, links und rechts gleich. levels: wie hell jede Stelle beim Zählen ist, leer heißt alle nacheinander.
    static func glides(at time: Double?, _ levels: [CareZone: Double] = [:]) -> [Glide] {
        // Steht das Bild still, fangen die Pfeile am Hals erst am Kiefer an, sonst kreuzt sich alles
        guard let time else { return (out + down.map { Array($0[($0.count * 2 / 5)...]) }).flatMap { both(Glide(trail: $0, alpha: 0.9)) } }
        guard levels.isEmpty else {
            let t = time.truncatingRemainder(dividingBy: stroke)
            return order.flatMap { run($0.paths, t, levels[$0.zone] ?? 0) }
        }
        let t = time.truncatingRemainder(dividingBy: Double(order.count) * stroke + 0.5), i = Int(t / stroke)
        return i < order.count ? run(order[i].paths, t - Double(i) * stroke, 1) : []
    }

    /// Langsam los, langsam aus. Die Spur ist knapp halb so lang wie der Weg.
    private static func run(_ paths: [[Pt]], _ t: Double, _ k: Double) -> [Glide] {
        let far = ease(t / (stroke * 0.82)), alpha = ease(t / 0.3) * (1 - ease((t - stroke * 0.8) / (stroke * 0.2))) * k
        guard alpha > 0.01 else { return [] }
        return paths.flatMap { p -> [Glide] in
            let end = Double(p.count - 1) * far, start = max(0, end - Double(p.count - 1) * 0.45)
            return both(Glide(trail: (0...14).map { point(p, start + (end - start) * Double($0) / 14) }, alpha: alpha))
        }
    }

    private static func point(_ l: [Pt], _ at: Double) -> Pt {
        let i = min(l.count - 2, max(0, Int(at))), t = min(1, max(0, at - Double(i)))
        return l[i] * (1 - t) + l[i + 1] * t
    }

    private static func both(_ g: Glide) -> [Glide] { [g, Glide(trail: mirror(g.trail), alpha: g.alpha)] }
}
