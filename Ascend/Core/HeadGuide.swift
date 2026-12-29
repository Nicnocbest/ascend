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

/// Der Hinterkopf: Das iPhone steht, und du drehst dich davor einmal ganz herum.
struct SpinGuide: Equatable {
    enum Step: Int { case place, turn, done }
    enum News { case none, start, half, wrong, done }

    private(set) var step = Step.place
    /// Wie weit herum, 0 bis 1. Solange kein Gesicht zu sehen ist, nur geschätzt.
    private(set) var share: Float = 0
    private var still: Double?, side: Float?, gone: Double?, last: Float = 0, told = false

    /// Ab so viel Grad ist das Gesicht nicht mehr gut zu sehen
    static let away: Float = 36
    /// So lange braucht eine Runde ungefähr, in Sekunden
    static let long = 13.0

    /// yaw: wohin das Gesicht schaut, nil: keins zu sehen. shake: so viel Grad pro Sekunde bewegt sich das iPhone
    mutating func add(yaw: Float?, shake: Float, _ t: Double) -> News {
        switch step {
        case .place:
            guard let y = yaw, abs(y) < 16, shake < 2.5 else { still = nil; return .none }
            let s = still ?? t
            still = s
            guard t - s >= 1.2 else { return .none }
            (step, share, side, gone, told) = (.turn, 0, nil, nil, false)
            return .start
        case .turn:
            if let y = yaw, abs(y) < Self.away {
                if let g = gone, let s = side, t - g > 1.2 {
                    // Kommt das Gesicht da wieder, wo es verschwunden ist, war es keine ganze Runde
                    if y * s > 8 { (step, still, share) = (.place, nil, 0); return .wrong }
                    // So schnell ist niemand ganz herum. Dann hat die Kamera sich nur ein Gesicht eingebildet.
                    guard t - g > 4 else { return .none }
                    share = max(share, 1 - abs(y) / 360)
                    if abs(y) < 14 { (step, share) = (.done, 1); return .done }
                } else {
                    (gone, last) = (nil, y)
                    share = abs(y) / 360
                }
                return .none
            }
            let y = yaw ?? last
            if gone == nil {
                // Wer sich noch kaum gedreht hat, ist nur kurz aus dem Bild
                guard abs(y) > 20 else { return .none }
                (gone, side) = (t, y > 0 ? 1 : -1)
            }
            let f = Float(min(1, (t - (gone ?? t)) / (Self.long * 0.8)))
            share = max(share, 0.1 + 0.78 * f)
            if f > 0.5, !told { told = true; return .half }
            return .none
        case .done: return .none
        }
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

    /// Beim Drehen füllt sich der Ring einmal herum. Der vorderste Strich ist länger, damit man sieht, dass etwas passiert.
    static func spin(_ share: Float) -> [ScanTick] {
        (0..<count).map { n in
            let u = Float(n) / Float(count), lit = max(0, min(1, (share * 1.05 - u) * 24)), near = max(0, 1 - abs(u - share) * 28)
            return ScanTick(angle: Double(u) * 2 * .pi, long: Double(10 + 9 * lit + 9 * near), light: Double(max(0.2 + 0.8 * lit, near)))
        }
    }
}
