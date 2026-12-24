import Foundation

/// Eine Stelle, die auf dem Foto von ganz nah auffällt. Leberflecken und Sommersprossen zählen nicht dazu.
struct SkinSpot: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable {
        /// Klein, rund und deutlich röter als die Haut drumherum
        case pimple
        /// Größerer roter Bereich ohne scharfen Rand
        case patch
        /// Kleiner dunkler Punkt auf der Nase
        case pore
    }

    var kind: Kind
    /// Mitte auf dem ausgerichteten Foto, 0…1 von links und von oben
    var x: Double
    var y: Double
    /// Radius als Anteil der Fotobreite
    var r: Double
    /// Wie deutlich, 0…1
    var strength: Double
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
    /// Wie rot deine Haut im Schnitt ist. Die Zahl sagt nur etwas im Vergleich mit deinen eigenen Fotos.
    var red: Double
    /// Dasselbe je Stelle, Schlüssel ist `SkinZone.rawValue`
    var zones: [String: Double] = [:]
    /// Anteil der Haut, der deutlich röter ist als deine blassesten Stellen, 0…1
    var flushed: Double = 0
    var spots: [SkinSpot] = []
    /// Scharf genug, um Mitesser zu erkennen
    var sharp: Bool = true

    func count(_ k: SkinSpot.Kind) -> Int { spots.reduce(0) { $0 + ($1.kind == k ? 1 : 0) } }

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
        let all = entries(d).map(\.scan.red)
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
