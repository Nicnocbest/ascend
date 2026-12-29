import Foundation

/// Alle Zähne in einem Oval, wie im Spiegel: Rechts im Bild ist deine rechte Seite. Nur Punkte, gezeichnet wird in MouthView.
enum MouthDrawing {
    static let width = 100.0, height = 128.0

    struct Tooth: Equatable {
        var p: [Pt]
        var mid: Pt
    }

    /// So breit sind die Zähne von der Mitte nach hinten, in mm
    private static let upper = [8.5, 6.5, 7.5, 7, 6.8, 10.2, 9.6], lower = [5.4, 6, 6.9, 7, 7.2, 11, 10.4]

    /// In der Reihenfolge, in der geputzt wird: oben rechts von hinten nach vorn, weiter nach links, unten links von hinten nach vorn und wieder nach rechts. Jedes Viertel hat sieben.
    static let teeth: [Tooth] = {
        let top = half(upper, up: true), low = half(lower, up: false)
        return top.reversed() + top.map(\.flipped) + low.reversed().map(\.flipped) + low
    }()

    /// Der Bogen von der Mitte bis zum letzten Zahn: wie lang es bis dahin ist, und wo. Oben und unten bleibt in der Mitte Luft.
    private static let arch: [(way: Double, at: Pt)] = {
        func at(_ t: Double) -> Pt {
            let x: Double = 39 * pow(sin(t), 0.86), y: Double = 5 + 52 * pow(max(0, cos(t)), 0.9)
            return Pt(x: x, y: y)
        }
        var line: [(way: Double, at: Pt)] = [(0, at(0))]
        for n in 1...400 {
            let q = at(Double(n) / 400 * Double.pi / 2), last = line[n - 1]
            line.append((last.way + (q - last.at).length, q))
        }
        return line
    }()

    private static func half(_ wide: [Double], up: Bool) -> [Tooth] {
        let long = arch[400].way, scale = long / wide.reduce(0, +)
        func on(_ d: Double) -> Pt { arch.last { $0.way <= d }?.at ?? arch[0].at }
        /// In welche Richtung der Bogen dort läuft
        func way(_ d: Double) -> Pt {
            let a = on(max(0, d - 1)), b = on(min(long, d + 1))
            return (b - a) * (1 / max(1e-6, (b - a).length))
        }
        var from = 0.0
        return wide.enumerated().map { n, w in
            let s = from * scale, e = (from + w) * scale
            from += w
            return tooth(on((s + e) / 2), way((s + e) / 2), broad: (e - s) / 2 - 0.9, thick: thick[n] / 2, turn: turn(way(s), way(e))).moved(up)
        }
    }

    /// Schneidezähne sind schmal, Backenzähne dick
    private static let thick = [8.0, 8, 9.5, 11.5, 12, 14, 13.5]

    private static func turn(_ a: Pt, _ b: Pt) -> Double { abs(atan2(a.x * b.y - a.y * b.x, a.x * b.x + a.y * b.y)) }

    /// Ein Viereck mit runden Ecken. turn: So weit dreht sich der Bogen hier, deshalb ist der Zahn innen schmaler als außen.
    private static func tooth(_ mid: Pt, _ way: Pt, broad: Double, thick: Double, turn: Double) -> Tooth {
        let out = Pt(x: -way.y, y: way.x), soft = min(thick, broad) * 0.62, wedge = tan(turn / 2)
        let away = out.x * mid.x + out.y * mid.y > 0 ? out : out * -1, c = mid + away * -1.5
        var p: [Pt] = []
        for (x, y, start) in [(1.0, 1.0, 0.0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)] {
            for k in 0...5 {
                let v = (start + Double(k) * 18) * Double.pi / 180
                let uy: Double = y * (thick - soft) + soft * sin(v), ux: Double = x * (broad - soft) + soft * cos(v)
                p.append(c + way * (ux * (1 + uy * wedge / broad)) + away * uy)
            }
        }
        return Tooth(p: p, mid: c)
    }

    /// Wie sauber ein Zahn beim Putzen schon ist, 0…1. time: wie viel von der Zeit um ist, 0…1
    static func clean(_ n: Int, _ time: Double) -> Double { max(0, min(1, time * Double(teeth.count) - Double(n))) }

    /// Wo die Bürste gerade ist. Sie macht kleine Kreise.
    static func brush(_ time: Double, _ clock: Double) -> Pt {
        let x = max(0, min(0.9999, time)) * Double(teeth.count), n = Int(x), a = teeth[n].mid, b = teeth[min(teeth.count - 1, n + 1)].mid
        let t = max(0, (x - Double(n) - 0.7) / 0.3), go = a + (b - a) * (t * t * (3 - 2 * t))
        return go + Pt(x: cos(clock * 9), y: sin(clock * 9)) * 2.2
    }

    /// Beim Spülen läuft Licht rundherum, hin und her
    static func swish(_ n: Int, _ clock: Double) -> Double {
        let m = teeth[n].mid, side = m.x / 50 - 1, w = sin(clock * 3.4) * 1.1, d = side - w
        return exp(-d * d * 3.2)
    }
}

private extension MouthDrawing.Tooth {
    /// Aus dem Bogen um die Mitte in das Feld gelegt
    func moved(_ up: Bool) -> Self {
        func put(_ q: Pt) -> Pt { Pt(x: MouthDrawing.width / 2 + q.x, y: MouthDrawing.height / 2 + (up ? -q.y : q.y)) }
        return Self(p: p.map(put), mid: put(mid))
    }

    var flipped: Self {
        func put(_ q: Pt) -> Pt { Pt(x: MouthDrawing.width - q.x, y: q.y) }
        return Self(p: p.map(put), mid: put(mid))
    }
}
