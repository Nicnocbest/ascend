import Foundation

/// Spielt im Simulator einen Kopf, der auf die Fragen im Training antwortet:
/// -nod ask lässt die Frage offen stehen, less schüttelt den Kopf, yes nickt, still sagt gar nichts, denied darf nicht messen.
extension Demo {
    static var nods: String? { value("-nod") }

    @MainActor static var nodder: HeadSensor? {
        guard isOn else { return nil }
        guard let way = nods else { return FakeHead { _ in nil } }
        let actor = NodActor(way)
        return FakeHead(denied: way == "denied", turn: { actor.turn($0) }) { actor.tilt($0) }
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

    func tilt(_ t: Double) -> Double {
        let idle = 3 + 0.5 * sin(t * 1.7)
        // Beim Ausprobieren von allein: erst nicken, später schütteln
        if way == "try" { return idle + Self.dip(t, 2) + Self.dip(t, 5.2) }
        guard let s = since(t), way == "yes" || way == "less" && number > 1 else { return idle }
        return idle + Self.dip(s, 0.9)
    }

    func turn(_ t: Double) -> Double {
        if way == "try" { return Self.wag(t, 3.4) }
        guard way == "less", number == 1, let s = since(t) else { return 0 }
        return Self.wag(s, 0.9)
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
