import Foundation

/// Führt durch den Scan: geradeaus, zu beiden Seiten, runter und hoch
struct HeadGuide: Equatable {
    enum Step: Int { case look, first, second, down, up, done }

    private(set) var step = Step.look
    /// Wie weit der Kopf schon in jede Richtung war, 0 bis 1: links, rechts, runter, hoch
    private(set) var part: [Float] = [0, 0, 0, 0]
    /// 1: Drehst du dich nach links, wird der Winkel größer, −1: kleiner. Welche Seite links ist, zeigst du selbst mit der ersten Drehung.
    private(set) var sign: Float?
    private var still: Double?
    private var began = 0.0

    /// So weit muss der Kopf gehen, in Grad. Bei 40 ist das Ohr gut zu sehen.
    static let side: Float = 40, high: Float = 17

    /// Alles zusammen, 0 bis 1
    var share: Float { step == .look ? 0 : 0.1 + 0.9 * part.reduce(0, +) / 4 }

    /// yaw: zur Seite, pitch: nach oben ist plus, t: Sekunden. true: Jetzt ist etwas Neues dran
    mutating func add(yaw: Float, pitch: Float, _ t: Double) -> Bool {
        let before = step
        if step == .look {
            guard abs(yaw) < 14, abs(pitch) < 18 else { still = nil; return false }
            let s = still ?? t
            still = s
            if t - s >= 0.7 { (step, began) = (.first, t) }
            return step != before
        }
        guard step != .done else { return false }
        if sign == nil, step == .first, abs(yaw) > 13 { sign = yaw > 0 ? 1 : -1 }
        func far(_ n: Int, _ v: Float) { part[n] = max(part[n], min(1, (v - 0.14) / 0.86)) }
        if let s = sign { far(0, yaw * s / Self.side); far(1, -yaw * s / Self.side) }
        far(2, -pitch / Self.high)
        far(3, pitch / Self.high)
        step(t)
        return step != before
    }

    /// Ganz zur Seite gedreht verliert die Kamera das Gesicht manchmal. War der Weg schon weit genug, zählt er.
    mutating func lost(_ t: Double) -> Bool {
        let before = step, n = step.rawValue - 1
        guard part.indices.contains(n), part[n] > 0.7 else { return false }
        part[n] = 1
        step(t)
        return step != before
    }

    private mutating func step(_ t: Double) {
        while step != .look, step != .done {
            let n = step.rawValue - 1, wait = t - began
            // Weiter geht es nicht bei jedem. Nach ein paar Sekunden reicht auch weniger.
            guard part[n] >= 1 || wait > 6 && part[n] > 0.5 || wait > 11 else { return }
            step = Step(rawValue: step.rawValue + 1) ?? .done
            began = t
        }
    }
}
