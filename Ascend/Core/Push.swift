import Foundation

/// Was die Face-ID-Kamera sieht, wenn das iPhone mit dem Display nach oben auf dem Boden liegt
struct PushSample: Equatable {
    var t: Double
    /// Meter bis zu dem, was darüber ist. nil: nichts Verlässliches
    var near: Double?
    /// So viel vom Bild ist näher als ein Meter, 0 bis 1
    var fill: Double
    /// So viel vom Bild lässt sich überhaupt messen. Ganz dicht davor wird die Kamera blind.
    var sees: Double
    /// Es liegt flach und still
    var flat = true
}

extension PushSample {
    /// Aus einzelnen Tiefenwerten in Metern. Löcher sind null oder keine Zahl.
    init(t: Double, depths: [Float], flat: Bool = true) {
        var bins = [Int](repeating: 0, count: 120), good = 0, close = 0
        for z in depths where z.isFinite && z > 0.02 && z < 8 {
            good += 1
            if z < 1 { close += 1 }
            let k = Int(z * 100)
            if k < bins.count { bins[k] += 1 }
        }
        // Nicht der allernächste Punkt, sonst zählt jede Haarsträhne
        let all = bins.reduce(0, +), mark = max(1, all * 15 / 100)
        var sum = 0
        let k = bins.firstIndex { sum += $0; return sum >= mark }
        let n = Double(max(1, depths.count))
        self.init(t: t, near: all * 50 > depths.count ? k.map { (Double($0) + 0.5) / 100 } : nil, fill: Double(close) / n, sees: Double(good) / n, flat: flat)
    }
}

/// Zählt Liegestütze über dem iPhone. Es zählt erst, wenn du wieder oben bist.
struct PushCounter {
    enum Phase: Equatable {
        /// Niemand darüber, oder das iPhone liegt nicht
        case empty
        case top, bottom
    }

    private(set) var phase = Phase.empty
    private(set) var count = 0
    /// Wie weit unten du gerade bist, 0 oben bis 1 unten. Nur zum Anzeigen.
    private(set) var dip = 0.0

    /// So viel Bild muss ein Oberkörper oben füllen. Eine Hand schafft das nicht.
    private static let body = 0.2
    /// Näher misst die Kamera nicht mehr
    private static let blind = 0.12

    private var last: [Double] = []
    private var seen: (t: Double, d: Double)?
    private var calm: (t: Double, low: Double, high: Double)?
    private var high = 0.0, low = 0.0
    private var turned = 0.0, counted = -1.0, prior: Double?

    init(count: Int = 0) { self.count = count }

    /// true: Eben war einer fertig
    mutating func add(_ s: PushSample) -> Bool {
        let dt = min(0.5, max(0, s.t - (prior ?? s.t)))
        prior = s.t
        guard s.flat else { leave(); return false }
        guard let d = distance(s) else {
            if s.t - (seen?.t ?? -9) > 1.5 { leave() }
            return false
        }
        switch phase {
        case .empty:
            guard d > 0.27, d < 0.95, s.fill >= Self.body else { calm = nil; break }
            // Kurz stillhalten, dann weiß es, wo oben ist
            if rest(s.t, d, 0.07) >= 0.5 { (phase, high, calm) = (.top, calm?.high ?? d, nil) }
        case .top:
            // Rutschst du anders hin, zieht die Höhe langsam nach
            high = d > high ? min(0.95, high + (d - high) * min(1, dt * 6)) : high - (high - d) * min(1, dt * 0.12)
            if d <= high - Self.need(high) { (phase, low, turned, calm) = (.bottom, d, s.t, nil) }
        case .bottom:
            low = min(low, d)
            if s.t - turned > 8 { leave(); break }
            // Doch nicht unten, sondern anders hingekniet: Dann ist das jetzt oben
            if d > 0.3, s.fill >= Self.body { if rest(s.t, d, 0.04) >= 1.5 { (phase, high, calm) = (.top, d, nil); break } } else { calm = nil }
            if d >= low + 0.65 * (high - low), d > 0.24, s.t - turned >= 0.25, s.t - counted >= 0.7 {
                phase = .top
                high = max(d, high * 0.9)
                counted = s.t
                count += 1
                dip = 0
                return true
            }
        }
        dip = phase == .empty ? 0 : min(1, max(0, (high - d) / max(0.12, high - 0.18)))
        return false
    }

    /// So weit musst du runter: gut elf Zentimeter, mit gestreckten Armen etwas mehr
    private static func need(_ top: Double) -> Double { max(0.11, 0.25 * top) }

    /// So lange bleibt der Abstand schon fast gleich
    private mutating func rest(_ t: Double, _ d: Double, _ wobble: Double) -> Double {
        var c = calm ?? (t, d, d)
        (c.low, c.high) = (min(c.low, d), max(c.high, d))
        if c.high - c.low > wobble { c = (t, d, d) }
        calm = c
        return t - c.t
    }

    private mutating func leave() { (phase, dip, calm, last) = (.empty, 0, nil, []) }

    /// Mittlerer von drei Werten, damit ein einzelner falscher nichts auslöst
    private mutating func distance(_ s: PushSample) -> Double? {
        var d = s.near
        if s.sees < 0.25 || d == nil {
            // Eben warst du noch dicht davor: Dann ist das Schwarze deine Brust
            guard let l = seen, l.d < 0.4, phase == .bottom || phase == .top && s.t - l.t < 1.5, s.sees < 0.25 || s.t - l.t < 1.5 else { return s.sees < 0.25 ? nil : d }
            d = Self.blind
        } else if let x = d {
            seen = (s.t, x)
        }
        guard let x = d else { return nil }
        last.append(x)
        if last.count > 3 { last.removeFirst() }
        return last.sorted()[last.count / 2]
    }
}
