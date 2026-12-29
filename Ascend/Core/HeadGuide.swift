import Foundation

/// Führt durch den Scan: geradeaus, zu beiden Seiten, runter und hoch
struct HeadGuide: Equatable {
    enum Step: Int { case look, first, second, down, up, done }

    private(set) var step = Step.look
    /// Wie weit der Kopf schon in jede Richtung war, 0 bis 1: links, rechts, runter, hoch
    private(set) var part: [Float] = [0, 0, 0, 0]
    /// 1: Drehst du dich nach links, wird der Winkel größer, −1: kleiner. Welche Seite links ist, zeigst du selbst mit der ersten Drehung.
    private(set) var sign: Float?
    private var opened: Double?, still: Double?
    private var began = 0.0

    /// So weit muss der Kopf gehen, in Grad. Bei 40 ist das Ohr gut zu sehen.
    static let side: Float = 40, high: Float = 17

    /// Alles zusammen, 0 bis 1
    var share: Float { step == .look ? 0 : 0.1 + 0.9 * part.reduce(0, +) / 4 }

    /// yaw: zur Seite, pitch: nach oben ist plus, t: Sekunden. true: Jetzt ist etwas Neues dran
    mutating func add(yaw: Float, pitch: Float, _ t: Double) -> Bool {
        let before = step
        if step == .look {
            // Wer das iPhone einfach nicht höher hält, kommt nach ein paar Sekunden trotzdem weiter
            let patient = t - (opened ?? t) > 5
            opened = opened ?? t
            guard abs(yaw) < (patient ? 22 : 14), abs(pitch) < (patient ? 34 : 18) else { still = nil; return false }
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

/// Führt das iPhone um den Kopf: davor anfangen, an einer Seite nach hinten, zurück und an der anderen. Wer es in einem Zug ganz herum schafft, ist auch fertig.
struct RoundGuide: Equatable {
    enum Step: Int { case hold, first, second, done }

    private(set) var step = Step.hold
    /// Wo das iPhone steht, in Grad. Zählt über 180 hinaus weiter, damit nichts springt.
    private(set) var angle: Float = 0
    /// Wie viel vom Hinterkopf schon da ist, 0 bis 1
    private(set) var share: Float = 0
    /// Die Seite, an der es zuerst nach hinten ging
    private var side: Float?
    private var still: Double?, began = 0.0

    /// So weit muss es herum, in Grad. 180 ist genau hinten, aber so weit kommt nicht jeder Arm.
    static let far: Float = 160

    /// angle: 0 ist vor dem Gesicht, ±180 genau dahinter. cover: `HeadBuilder.round`, t: Sekunden. true: Jetzt ist etwas Neues dran
    mutating func add(_ now: Float, cover: [Float], _ t: Double) -> Bool {
        let before = step
        angle += remainder(now - angle, 360)
        let half = cover.count / 2, all = cover.isEmpty ? 0 : cover.reduce(0, +) / Float(cover.count)
        share = max(share, all)
        switch step {
        case .hold:
            guard abs(angle) < 26 else { still = nil; return false }
            let s = still ?? t
            still = s
            if t - s >= 0.6 { (step, began) = (.first, t) }
        case .first:
            if side == nil, abs(angle) > 35 { side = angle > 0 ? 1 : -1 }
            if let s = side, half > 0 {
                // Die erste Hälfte liegt auf der Seite mit Plus
                let mine = (s > 0 ? cover.prefix(half) : cover.suffix(half)).reduce(0, +) / Float(half)
                if angle * s > Self.far && mine > 0.6 || mine > 0.88 || angle * s > 205 { (step, began) = (.second, t) }
            }
        case .second, .done: break
        }
        // Weiter geht es nicht bei jedem. Wer sich Mühe gegeben hat, bekommt trotzdem ein Ergebnis.
        if step == .second, all > 0.86 || all > 0.7 && t - began > 14 || t - began > 40 { step = .done }
        if step == .first, all > 0.86 || t - began > 45 { step = .done }
        return step != before
    }
}

extension HeadPose {
    /// Wie der Kopf für jemanden steht, der von der Kamera aus auf ihn schaut und selbst aufrecht ist. In Grad: zur Seite (plus nach dessen rechts), nach oben, geneigt
    static func facing(_ head: HeadPose, from eye: P3) -> (yaw: Float, pitch: Float, roll: Float) {
        let to = (eye - head.t).unit
        // Liegt das iPhone genau darüber oder darunter, gibt es kein Oben. Dann gilt das des Kopfs.
        var right = P3(0, 1, 0).cross(to)
        if right.size < 0.15 { right = head.y.cross(to) }
        right = right.unit
        let up = to.cross(right), k = 180 / Float.pi
        let f = P3(head.z.dot(right), head.z.dot(up), head.z.dot(to)), y = P3(head.y.dot(right), head.y.dot(up), head.y.dot(to))
        let yaw = atan2(f.x, f.z), pitch = asin(max(-1, min(1, f.y)))
        // Was nach Drehen und Heben noch an Neigung übrig ist
        let side = P3(cos(yaw), 0, -sin(yaw)), top = P3(f.x, f.y, f.z).cross(side)
        return (yaw * k, pitch * k, -atan2(y.dot(side), y.dot(top)) * k)
    }
}

/// Ein Strich im Ring um den Scan
struct ScanTick {
    /// Oben ist 0, im Uhrzeigersinn
    var angle: Double
    var long: Double, light: Double

    static let count = 96

    /// part: links, rechts, runter, hoch. Jedes Viertel füllt sich von seiner Mitte aus.
    static func all(_ part: [Float], _ step: HeadGuide.Step) -> [ScanTick] {
        guard part.count == 4 else { return [] }
        return (0..<count).map { n in
            let turn = Double(n) / Double(count) * 4, q = Int((turn + 0.5).rounded(.down)) % 4, off = abs(turn - (turn + 0.5).rounded(.down)) * 2
            let k = [3, 1, 2, 0][q], lit = max(0, min(1, (Double(part[k]) * 1.2 - off) / 0.2))
            // Wo es gerade hingeht, sind sie schon etwas heller
            let next = step.rawValue - 1 == k ? 0.42 - 0.2 * off : 0.2
            return ScanTick(angle: Double(n) / Double(count) * 2 * .pi, long: 10 + 9 * lit, light: next + (1 - next) * lit)
        }
    }

    /// Der Kopf von oben, die Nase zeigt nach oben. Was gescannt ist, leuchtet, und ein langer Strich zeigt, wo das iPhone gerade ist.
    /// sign: Dreht sich der Winkel nach links größer, 1, sonst −1. Rechts im Ring ist deine rechte Seite.
    static func round(_ cover: [Float], at: Float, sign: Float) -> [ScanTick] {
        guard !cover.isEmpty else { return [] }
        return (0..<count).map { n in
            let turn: Float = Float(n) / Float(count) * 360, a: Float = remainder(-turn * sign, 360), w: Float = a < 0 ? a + 360 : a
            // Vorn und an den Seiten war die Kamera schon
            var lit: Float = 1
            if w >= 96, w <= 264 {
                let slice = Int((w - 96) / 168 * Float(cover.count))
                lit = min(1, cover[max(0, min(cover.count - 1, slice))] / 0.7)
            }
            let off: Float = abs(remainder(w - at, 360)), near: Float = max(0, 1 - off / 7)
            let long: Float = 10 + 7 * lit + 13 * near, light: Float = max(0.2 + 0.62 * lit, near)
            return ScanTick(angle: Double(turn) * .pi / 180, long: Double(long), light: Double(light))
        }
    }
}
