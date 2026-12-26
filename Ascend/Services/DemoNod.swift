import Foundation

/// Spielt im Simulator einen Kopf, der auf die Fragen im Training antwortet:
/// -nod ask antwortet nicht, less schüttelt einmal und wartet dann, yes nickt, both schüttelt erst und nickt dann.
/// Mit still kommt gar keine Frage, und denied darf nicht messen. -nod try öffnet in den Einstellungen das Ausprobieren und macht dort beides vor.
extension Demo {
    static var nods: String? { value("-nod") }

    @MainActor static var nodder: HeadSensor? {
        guard isOn else { return nil }
        guard let way = nods else { return FakeHead { _ in nil } }
        let actor = NodActor(way)
        return FakeHead(denied: way == "denied", turn: { actor.turn($0) }) { actor.tilt($0) }
    }

    /// Der Satz ist gleich vorbei, und für die Bilder bleibt die Frage stehen
    @MainActor static func hurry(_ f: inout NodFlow) {
        guard let way = nods else { return }
        f.pace = way == "still" ? 100 : 0.02
        if way == "ask" || way == "less" { f.patience = 900 }
    }
}

/// Wartet nach jeder Frage kurz und bewegt sich dann
@MainActor
private final class NodActor {
    private let way: String
    /// Seit wann die Frage offen ist, und die wievielte es ist
    private var asked: Double?, number = 0, last: NodFlow.Ask?

    init(_ way: String) { self.way = way }

    /// Sekunden seit der Frage
    private func since(_ t: Double) -> Double? {
        let a = NodService.shared.ask
        if a != last {
            last = a
            asked = a == nil ? nil : t
            if a != nil { number += 1 }
        }
        return asked.map { t - $0 }
    }

    /// Den Kopf schüttelt er nur bei der ersten Frage
    private var no: Bool { number == 1 && (way == "less" || way == "both") }

    func tilt(_ t: Double) -> Double {
        let idle = 3 + 0.5 * sin(t * 1.7)
        if way == "try" { return idle + Self.dip(t, 3) }
        guard let s = since(t), !no, way == "yes" || way == "both" else { return idle }
        return idle + Self.dip(s, 1.2)
    }

    func turn(_ t: Double) -> Double {
        if way == "try" { return Self.wag(t, 6) }
        guard let s = since(t), no else { return 0 }
        return Self.wag(s, 1.2)
    }

    private static func dip(_ t: Double, _ at: Double) -> Double {
        let u = (t - at) / 0.55
        return u > 0 && u < 1 ? 16 * (1 - cos(2 * .pi * u)) / 2 : 0
    }

    private static func wag(_ t: Double, _ at: Double) -> Double {
        let u = (t - at) / 0.55
        return u > 0 && u < 1.5 ? 20 * sin(2 * .pi * u) : 0
    }
}
