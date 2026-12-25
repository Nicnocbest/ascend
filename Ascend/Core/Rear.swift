import Foundation

/// Fotos mit der Rückkamera. Du siehst den Bildschirm dabei nicht, deshalb sagt eine Stimme, wohin das iPhone soll.
enum Rear {
    /// Alle Richtungen aus deiner Sicht, wenn du in die Kamera schaust
    enum Call: Equatable {
        case seek, closer, farther, higher, lower, left, right, look, level, light, glare, turn(Angle), hold

        var text: String {
            switch self {
            case .seek: return "Ich sehe dein Gesicht noch nicht"
            case .closer: return "Etwas näher"
            case .farther: return "Etwas weiter weg"
            case .higher: return "Etwas höher"
            case .lower: return "Etwas tiefer"
            case .left: return "Mehr nach links"
            case .right: return "Mehr nach rechts"
            case .look: return "Schau in die Kamera"
            case .level: return "Kopf gerade"
            case .light: return "Dreh dich zum Licht"
            case .glare: return "Dreh dich etwas vom Licht weg"
            // Damit man deine linke Seite sieht, schaust du nach rechts
            case let .turn(a): return a == .left ? "Dreh den Kopf nach rechts, bis der Ton kommt" : "Dreh den Kopf nach links, bis der Ton kommt"
            case .hold: return "Stillhalten"
            }
        }
    }

    /// Erlaubter Abstand in cm. Näher passt der Kopf bei zweifacher Vergrößerung nicht mehr ganz aufs Bild.
    static let reach = 48.0...110.0
    /// So groß ist der Ausschnitt, der am Ende gespeichert wird, in cm
    private static let crop = (wide: 19.6, high: 26.0)

    /// Wohin das iPhone muss, damit dein Gesicht in die Mitte kommt. x und y: Mitte vom Gesicht im Bild, 0…1 von links und von unten.
    /// Die Kamera schaut dich an, deshalb ist deine linke Seite im Bild rechts. Liegt dein Gesicht dort, muss das iPhone nach links.
    /// Steht es im Bild zu hoch, muss das iPhone höher.
    static func shift(x: Double, y: Double, slack: (x: Double, y: Double)) -> Call? {
        let side = (x - 0.5) / slack.x, up = (y - 0.48) / slack.y
        guard max(abs(side), abs(up)) > 1 else { return nil }
        // Zuerst die Richtung, in der mehr fehlt
        if abs(side) >= abs(up) { return side > 0 ? .left : .right }
        return up > 0 ? .higher : .lower
    }

    /// Wie weit dein Gesicht neben der Mitte sein darf, ohne dass am Rand etwas fehlt. wide und high: so viele cm sieht die Kamera auf Höhe deines Gesichts.
    static func slack(wide: Double, high: Double) -> (x: Double, y: Double) {
        func share(_ all: Double, _ need: Double) -> Double { min(0.15, max(0.05, (all - need) / 2 / max(1, all))) }
        return (share(wide, crop.wide), share(high, crop.high))
    }

    /// held: Eben war schon alles gut, dann darf es etwas schwanken. waited: So lange ist dieses Foto schon dran, auf besseres Licht wird nicht ewig gewartet.
    static func check(_ l: CloseUp.Look, wide: Double, high: Double, held: Bool = false, waited: Double = 0) -> Call {
        let more = held ? 3.0 : 0
        if l.distance > reach.upperBound + more { return .closer }
        if l.distance < reach.lowerBound - more { return .farther }
        let s = slack(wide: wide, high: high), k = held ? 1.2 : 1
        if let c = shift(x: l.x, y: l.y, slack: (s.x * k, s.y * k)) { return c }
        if abs(l.yaw) > 9 || abs(l.pitch) > 18 { return .look }
        // Das Foto wird hinterher gerade gedreht, nur sehr schief darf es nicht sein
        if abs(l.roll) > 14 { return .level }
        if let v = l.light {
            let calm = waited > 9
            if v < (calm ? 45 : 62) || (l.tilt > 0.34 && !calm) { return .light }
            if v > 222, !calm { return .glare }
        }
        return .hold
    }

    /// Im Profil liegen Nase und Ohr gut 12 cm auseinander. gap: ihr Abstand im Bild als Anteil der Breite.
    static func profile(gap: Double) -> Call? { gap > 0.47 ? .farther : gap < 0.2 ? .closer : nil }

    /// Entscheidet, wann die Stimme etwas sagt
    struct Speaker {
        /// Sekunden zwischen zwei Ansagen, und bis dieselbe nochmal kommt
        static let gap = 2.5
        static let again = 5.0

        private var said: Call?
        private var at = -Double.infinity
        private var want: Call?
        private var since = 0.0

        /// true heißt: jetzt sagen
        mutating func hear(_ c: Call, at t: Double) -> Bool {
            if c != want {
                want = c
                since = t
            }
            // Stillhalten eilt. Alles andere muss kurz so bleiben, und zum Umdrehen brauchst du einen Moment.
            guard t - since >= (c == .hold ? 0 : c == .seek ? 4 : 0.3) else { return false }
            guard t - at >= (c == said ? Self.again : c == .hold ? 0 : Self.gap) else { return false }
            said = c
            at = t
            return true
        }
    }
}
