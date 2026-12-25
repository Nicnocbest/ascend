import Foundation

/// Prüft ein Kamerabild für das Foto von ganz nah: Abstand, Mitte, Kopfhaltung und Licht.
enum CloseUp {
    /// Erlaubter Abstand in cm. Noch näher würde die Nase zu groß, und für Pickel und Mitesser reicht es so.
    static let reach = 28.0...38.0

    struct Look {
        /// cm bis zum Gesicht
        var distance: Double
        /// Mitte vom Gesicht im Bild, 0…1 von links und von unten
        var x = 0.5
        var y = 0.51
        /// Grad
        var yaw = 0.0
        var pitch = 0.0
        var roll = 0.0
        /// Helligkeit im Gesicht, 0…255, und wie schief sie verteilt ist. nil heißt: ließ sich nicht messen
        var light: Double? = nil
        var tilt = 0.0
        /// Wie viel Licht auf dein Gesicht fällt, aus der Belichtung geschätzt
        var lux: Double? = nil
    }

    enum Verdict { case closer, farther, center, straight, level, dark, bright, uneven, good }

    /// Manche Kameras stellen erst ab einem bestimmten Abstand scharf. nearest: Millimeter, −1 heißt unbekannt.
    static func reach(nearest: Int) -> ClosedRange<Double> {
        let low = min(34, max(reach.lowerBound, Double(nearest) / 10))
        return low...(low + reach.upperBound - reach.lowerBound)
    }

    /// Abstand in cm aus dem Augenabstand im Bild. Anders als `Perspective.distance` ohne untere Grenze, hier zählen gerade die letzten Zentimeter.
    static func distance(eyes pixels: Double, focal: Double) -> Double { focal * FaceMeasure.ipdCm / max(1, pixels) }

    /// Die Kamera hellt dunkle Bilder selbst auf. Wie viel Licht wirklich da ist, verraten Belichtung und Blende.
    static func lux(iso: Double, seconds: Double, aperture: Double) -> Double? {
        guard iso > 0, seconds > 0, aperture > 0 else { return nil }
        return 250 * aperture * aperture / (seconds * iso)
    }

    /// Unter so viel Licht rauscht die Haut auf dem Foto
    static let dim = 45.0
    /// So lange wird auf mehr Licht bestanden, danach reicht der Bildschirm als Lampe
    static let patience = 5.0

    /// held: Eben war schon alles gut. Dann darf es etwas schwanken, sonst springt die Ansage an der Grenze hin und her.
    /// waited: So viele Sekunden fehlt schon Licht.
    static func check(_ l: Look, in r: ClosedRange<Double> = reach, held: Bool = false, waited: Double = 0) -> Verdict {
        let slack = held ? 1.5 : 0
        if l.distance > r.upperBound + slack { return .closer }
        if l.distance < r.lowerBound - slack { return .farther }
        if abs(l.x - 0.5) > 0.07 || abs(l.y - 0.51) > 0.09 { return .center }
        if abs(l.yaw) > 7 || abs(l.pitch) > 16 { return .straight }
        if abs(l.roll) > 6 { return .level }
        if let v = l.light {
            if v < 78 { return .dark }
            if v > 212 { return .bright }
            if l.tilt > 0.26 { return .uneven }
        }
        if let x = l.lux, x < dim, waited < patience { return .dark }
        return .good
    }
}

/// Ausschnitt vom Foto, wenn du es mit zwei Fingern vergrößerst. Das Foto füllt sein Feld immer ganz.
struct Loupe: Equatable {
    var zoom = 1.0
    /// Wo die linke obere Ecke vom Foto liegt, in Punkten
    var x = 0.0
    var y = 0.0

    static let most = 5.0
    /// So weit fährt zweimal Tippen heran
    static let step = 2.5

    var open: Bool { zoom > 1.01 }

    /// Wo eine Stelle vom Foto (0…1) gerade auf dem Feld liegt
    func at(_ px: Double, _ py: Double, _ size: CGSize) -> CGPoint {
        CGPoint(x: x + px * Double(size.width) * zoom, y: y + py * Double(size.height) * zoom)
    }

    /// Zwei Finger: from und to sind ihre Mitte am Anfang und jetzt. Was am Anfang darunter lag, bleibt darunter.
    func pinched(_ by: Double, from: CGPoint, to: CGPoint, _ size: CGSize) -> Loupe {
        let z = min(Self.most, max(1, zoom * by)), k = z / zoom
        return Loupe(zoom: z, x: Double(to.x) - (Double(from.x) - x) * k, y: Double(to.y) - (Double(from.y) - y) * k).inside(size)
    }

    /// Zweimal tippen fährt heran, nochmal wieder zurück
    func tapped(_ p: CGPoint, _ size: CGSize) -> Loupe { open ? Loupe() : pinched(Self.step, from: p, to: p, size) }

    private func inside(_ s: CGSize) -> Loupe {
        let w = Double(s.width), h = Double(s.height)
        return Loupe(zoom: zoom, x: min(0, max(w - w * zoom, x)), y: min(0, max(h - h * zoom, y)))
    }
}
