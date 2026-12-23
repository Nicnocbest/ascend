import SwiftUI

/// Wo der Berg liegt: Tal links, Gipfel rechts, dazwischen dein Weg
struct Ridge {
    var w: Double
    var h: Double
    /// Höhe des Gipfels, von oben gemessen
    var top: Double

    var x0: Double { w * 0.19 }
    var x1: Double { w - 46 }
    /// Fuß des Berges. Darunter läuft das Tal aus.
    var y0: Double { h - 42 }

    /// So tief liegt das Tal unter dem Fuß
    private static let foot = 22.0

    /// Unten steigt es etwas schneller, damit man auch am Anfang jeden Haken sieht
    static func lift(_ share: Double) -> Double {
        let soft = 0.015, power = 0.7
        let low = pow(soft, power), high = pow(1 + soft, power)
        let s = max(0, min(1.05, share))
        return (pow(s + soft, power) - low) / (high - low)
    }

    func point(_ time: Double, _ share: Double) -> CGPoint {
        CGPoint(x: x0 + (x1 - x0) * min(1, max(0, time)), y: y0 - (y0 - top) * Self.lift(share))
    }

    /// Das Tal, bevor es losging. Zum Berg hin steigt es immer steiler an, damit der Weg ohne Knick beginnt.
    var valley: [CGPoint] {
        (0...24).map { i in
            let t = Double(i) / 24
            let wave = 1.8 * sin(t * 8) * (1 - t)
            return CGPoint(x: x0 * t, y: ground(t) + wave)
        }
    }

    /// Talboden bei t von 0 (links) bis 1 (Fuß)
    private func ground(_ t: Double) -> Double { y0 + Self.foot * (1 - pow(t, 4)) }

    /// Der Weg vom Punkt bis zum Gipfel. Er nähert sich langsam dem Plan an.
    func ahead(from dot: CGPoint, time: Double) -> [CGPoint] {
        let gap = Double(dot.y) - Double(point(time, time).y)
        return (0...50).map { i in
            let t = Double(i) / 50
            let u = time + (1 - time) * t
            let p = point(u, u)
            return CGPoint(x: p.x, y: p.y + CGFloat(gap * pow(1 - t, 1.5)))
        }
    }

    /// Höhe des Berges an einer Stelle, damit Sterne nicht dahinter verschwinden
    func crest(at x: Double) -> Double {
        if x <= x0 { return ground(max(0, x / x0)) }
        if x >= x1 { return top + 10 }
        let u = (x - x0) / (x1 - x0)
        return Double(point(u, u).y)
    }
}

/// Ein voller Tag am Himmel
private struct Star {
    var x: Double
    var y: Double
    /// Helligkeit, 0…1
    var z: Double
    var day: Int
}

/// Verteilt die Sterne. Jeder Tag behält seinen Platz, nie hinter Schrift und nie zu dicht am nächsten.
private enum Sky {
    private struct Key: Equatable {
        var days: [Int]
        var w: Double
        var h: Double
        var top: Double
        var quiet: [CGRect]
    }

    private static var key: Key?
    private static var field: [Star] = []

    static func stars(_ days: [Int], _ r: Ridge, _ quiet: [CGRect]) -> [Star] {
        let now = Key(days: days, w: r.w, h: r.h, top: r.top, quiet: quiet)
        if now == key { return field }
        var out: [Star] = []
        out.reserveCapacity(days.count)
        // Der Reihe nach: Ein neuer Stern weicht den alten aus, nicht umgekehrt
        for d in days { if let s = place(d, r, quiet, out) { out.append(s) } }
        key = now
        field = out
        return out
    }

    private static func place(_ day: Int, _ r: Ridge, _ quiet: [CGRect], _ others: [Star]) -> Star? {
        var seed = UInt64(bitPattern: Int64(day)) &* 0x9E37_79B9_7F4A_7C15
        func next() -> Double {
            seed ^= seed >> 30
            seed = seed &* 0xBF58_476D_1CE4_E5B9
            seed ^= seed >> 27
            return Double(seed % 10_000) / 10_000
        }
        let roof = 46.0
        var spare: Star?
        for k in 0..<60 {
            let x = 5 + (r.w - 10) * next()
            let low = r.crest(at: x) - 12
            let y = roof + (low - roof) * next()
            let z = next(), luck = next()
            guard low >= roof + 14 else { continue }
            // Zu den Rändern hin werden es weniger, sonst sieht man Kanten
            var free = min(low - y + 4, (y - roof) * 0.8)
            for q in quiet { free = min(free, room(x, y, q)) }
            guard free > 0, luck * 15 <= free else { continue }
            let s = Star(x: x, y: y, z: z, day: day)
            if spare == nil { spare = s }
            let gap = max(3, 11 - Double(k) * 0.25)
            if others.allSatisfy({ hypot($0.x - x, $0.y - y) >= gap }) { return s }
        }
        return spare
    }

    /// Abstand zu einer Fläche, negativ heißt mittendrin
    private static func room(_ x: Double, _ y: Double, _ q: CGRect) -> Double {
        let dx = max(Double(q.minX) - x, x - Double(q.maxX))
        let dy = max(Double(q.minY) - y, y - Double(q.maxY))
        return dx > 0 && dy > 0 ? hypot(dx, dy) : max(dx, dy)
    }
}

/// Erstes Licht hinter dem Berg. Der Punkt bist du heute, der Gipfel ist dein Zieltag.
struct DawnView: View, Animatable {
    var shape: Ascent.Shape
    var stars: [Int] = []
    var top: Double
    /// Name des Gipfels
    var goal: String? = nil
    /// Wie weit der Punkt beim Öffnen schon gelaufen ist
    var reveal: Double = 1
    /// Kurzes Aufleuchten nach einem Haken
    var flare: Double = 0
    /// Flächen, vor denen Schrift oder Knöpfe stehen. Dort liegen keine Sterne.
    var quiet: [CGRect] = []
    /// Der Tag, dessen Stern gerade neu ist
    var fresh: Int? = nil
    /// Licht um den Punkt anhalten, solange es niemand sieht
    var still = false
    private var time: Double
    private var share: Double

    init(shape: Ascent.Shape, stars: [Int] = [], top: Double, goal: String? = nil, reveal: Double = 1, flare: Double = 0,
         quiet: [CGRect] = [], fresh: Int? = nil, still: Bool = false) {
        self.shape = shape
        self.stars = stars
        self.top = top
        self.goal = goal
        self.reveal = reveal
        self.flare = flare
        self.quiet = quiet
        self.fresh = fresh
        self.still = still
        time = shape.done.last?.x ?? 0
        share = shape.done.last?.y ?? 0
    }

    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
        get { AnimatablePair(AnimatablePair(time, share), AnimatablePair(reveal, flare)) }
        set {
            time = newValue.first.first
            share = newValue.first.second
            reveal = newValue.second.first
            flare = newValue.second.second
        }
    }

    /// Die geschafften Punkte bis zur gezeigten Stelle
    private var walked: [(x: Double, y: Double)] {
        let limit = time * reveal
        var out: [(x: Double, y: Double)] = []
        for p in shape.done.dropLast() where p.x <= limit { out.append(p) }
        guard reveal < 1 else {
            out.append((x: time, y: share))
            return out
        }
        let last = out.last ?? (x: 0, y: 0)
        let next = shape.done.first { $0.x > limit } ?? (x: time, y: share)
        let gap = next.x - last.x
        let t = gap > 0 ? (limit - last.x) / gap : 0
        out.append((x: limit, y: last.y + (next.y - last.y) * t))
        return out
    }

    /// Schrift vor dem Himmel, dazu der Name am Gipfel
    private func words(_ r: Ridge) -> [CGRect] {
        guard goal != nil else { return quiet }
        return quiet + [CGRect(x: r.x1 - 104, y: r.top - 13, width: 118, height: 26)]
    }

    var body: some View {
        let path = walked, tip = path.last ?? (x: 0, y: 0)
        Canvas(opaque: true) { c, size in
            let r = Ridge(w: size.width, h: size.height, top: top)
            Self.draw(&c, r, path, Sky.stars(stars, r, words(r)), light: 0.72 + 0.4 * share, reveal: reveal, flare: flare, fresh: fresh)
        }
        .overlay {
            GeometryReader { g in
                let r = Ridge(w: g.size.width, h: g.size.height, top: top)
                let dot = r.point(tip.x, tip.y)
                Halo(still: still).position(dot).opacity(reveal)
                Color.clear.frame(width: 1, height: 1).anchorPreference(key: Spots.self, value: .center) { ["dot": $0] }.position(dot)
                if let goal {
                    Text(goal).font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                        .dynamicTypeSize(...DynamicTypeSize.large)
                        .frame(width: 140, alignment: .trailing).position(x: r.x1 - 84, y: r.top)
                }
            }
        }
    }

    // MARK: Zeichnen

    private static func light(_ c: GraphicsContext, _ at: CGPoint, _ r: Double, _ sx: Double, _ sy: Double, _ stops: [Gradient.Stop]) {
        var g = c
        g.blendMode = .plusLighter
        g.translateBy(x: at.x, y: at.y)
        g.scaleBy(x: sx, y: sy)
        let area = Path(CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
        g.fill(area, with: .radialGradient(Gradient(stops: stops), center: .zero, startRadius: 0, endRadius: r))
    }

    private static func stop(_ c: Color, _ a: Double, _ at: Double) -> Gradient.Stop { .init(color: c.opacity(min(1, max(0, a))), location: at) }

    private static func line(_ p: [CGPoint]) -> Path { Path { $0.addLines(p) } }

    private static func disc(_ x: Double, _ y: Double, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }

    private static func draw(_ c: inout GraphicsContext, _ r: Ridge, _ walked: [(x: Double, y: Double)], _ stars: [Star], light k0: Double, reveal: Double, flare: Double, fresh: Int?) {
        let size = CGSize(width: r.w, height: r.h)
        let all = Path(CGRect(origin: .zero, size: size))
        c.fill(all, with: .color(.black))
        let tip = walked.last ?? (x: 0, y: 0)
        let dot = r.point(tip.x, tip.y)
        let k = k0 * (0.25 + 0.75 * reveal) + 0.36 * flare

        // Himmel. Die Mitte ist hell und rötlich, sonst wird das Licht gelb.
        light(c, CGPoint(x: dot.x, y: dot.y + 8), 300, 1.25, 0.92, [
            stop(Ink.ember, 0.56 * k, 0), stop(Ink.ember, 0.36 * k, 0.18), stop(Ink.dusk, 0.27 * k, 0.42), stop(Ink.deep, 0.16 * k, 0.7), stop(Ink.deep, 0, 1),
        ])
        light(c, CGPoint(x: dot.x, y: dot.y + 4), 130 * (1 + 0.35 * flare), 1.5, 0.8, [
            stop(Ink.core, 0.85 * k, 0), stop(Ink.gain, 0.55 * k, 0.10), stop(Ink.glow, 0.33 * k, 0.27), stop(Ink.ember, 0.11 * k, 0.62), stop(Ink.ember, 0, 1),
        ])

        // Für jeden vollen Tag ein Stern. Nahe am Licht verblassen sie.
        let lit = min(1, reveal * 1.4)
        for s in stars {
            if s.day == fresh {
                newborn(c, s, lit, flare)
                continue
            }
            let away = hypot(s.x - Double(dot.x), s.y - Double(dot.y))
            let t = min(1, max(0, (away - 30) / 110))
            let far = 0.28 + 0.72 * t * t * (3 - 2 * t)
            let a = (0.32 + 0.6 * s.z) * far * lit
            c.fill(disc(s.x, s.y, 0.55 + 0.75 * s.z * s.z), with: .color(.white.opacity(a)))
        }
        Grain.lay(c, all, 0.05)

        // Berg
        let done = r.valley + walked.map { r.point($0.x, $0.y) }
        let ahead = r.ahead(from: dot, time: tip.x)
        var rock = Path()
        rock.move(to: CGPoint(x: 0, y: r.h + 2))
        for p in done { rock.addLine(to: p) }
        for p in ahead { rock.addLine(to: p) }
        rock.addCurve(to: CGPoint(x: r.w + 2, y: r.top + 30), control1: CGPoint(x: r.x1 + 12, y: r.top + 2), control2: CGPoint(x: r.w - 14, y: r.top + 22))
        rock.addLine(to: CGPoint(x: r.w + 2, y: r.h + 2))
        rock.closeSubpath()
        c.fill(rock, with: .color(.black))

        // Der Weg, der noch kommt. Nahe am Punkt fällt Licht darauf.
        let rim = Gradient(stops: [.init(color: Ink.gain.opacity(0.9), location: 0), .init(color: .white.opacity(0.38), location: 0.25), .init(color: .white.opacity(0.22), location: 1)])
        c.stroke(line(ahead), with: .linearGradient(rim, startPoint: dot, endPoint: CGPoint(x: max(r.x1, Double(dot.x) + 1), y: Double(dot.y))), lineWidth: 1.2)

        // Der Weg, den du geschafft hast
        let snow = Gradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(0.75), location: 0.5), .init(color: .white, location: 1)])
        c.stroke(line(done), with: .linearGradient(snow, startPoint: .zero, endPoint: CGPoint(x: max(60, dot.x), y: 0)), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))

        // Gipfel
        let peak = disc(r.x1, r.top, 4.5)
        c.fill(peak, with: .color(.black))
        c.stroke(peak, with: .color(.white.opacity(0.65)), lineWidth: 1.5)

        // Du: Pfirsich mit hellem Kern
        let ball = disc(Double(dot.x), Double(dot.y), 6.5 + 1.5 * flare)
        var sun = c
        sun.addFilter(.shadow(color: Ink.gain.opacity(0.9), radius: 9 + 10 * flare))
        sun.fill(ball, with: .color(Ink.gain))
        let face = Gradient(stops: [.init(color: Ink.core, location: 0), .init(color: Ink.core, location: 0.2), .init(color: Ink.gain, location: 1)])
        c.fill(ball, with: .radialGradient(face, center: dot, startRadius: 0, endRadius: 6.5 + 1.5 * flare))
    }

    /// Der Stern von heute funkelt, damit du ihn findest
    private static func newborn(_ c: GraphicsContext, _ s: Star, _ lit: Double, _ flare: Double) {
        light(c, CGPoint(x: s.x, y: s.y), 13 + 14 * flare, 1, 1, [stop(Ink.core, 0.7 * lit, 0), stop(Ink.gain, 0.22 * lit, 0.3), stop(Ink.gain, 0, 1)])
        let arm = 5 + 4 * flare
        let cross = Path { p in
            p.move(to: CGPoint(x: s.x - arm, y: s.y))
            p.addLine(to: CGPoint(x: s.x + arm, y: s.y))
            p.move(to: CGPoint(x: s.x, y: s.y - arm))
            p.addLine(to: CGPoint(x: s.x, y: s.y + arm))
        }
        c.stroke(cross, with: .color(Ink.core.opacity(0.9 * lit)), style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
        c.fill(disc(s.x, s.y, 1.7), with: .color(.white.opacity(lit)))
    }
}

/// Atmet langsam um den Punkt. In der Mitte ist ein Loch, damit der Punkt seine Farbe behält.
private struct Halo: View {
    var still: Bool
    @Environment(\.accessibilityReduceMotion) private var calm

    private static let ring = Gradient(stops: [
        .init(color: Ink.gain.opacity(0), location: 0), .init(color: Ink.gain.opacity(0), location: 0.19), .init(color: Ink.gain.opacity(0.42), location: 0.21),
        .init(color: Ink.gain.opacity(0.19), location: 0.36), .init(color: Ink.gain.opacity(0.06), location: 0.62), .init(color: Ink.gain.opacity(0), location: 1),
    ])

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: calm || still)) { t in
            let b = 0.5 + 0.5 * sin(t.date.timeIntervalSinceReferenceDate * 1.5)
            Circle()
                .fill(RadialGradient(gradient: Self.ring, center: .center, startRadius: 0, endRadius: 36))
                .frame(width: 72, height: 72)
                .scaleEffect(0.96 + 0.1 * b)
                .opacity(0.55 + 0.45 * b)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Feines Korn, damit dunkle Verläufe keine Streifen bekommen
enum Grain {
    private static let tile: Image? = {
        let n = 160
        var s: UInt64 = 42
        var px = [UInt8](repeating: 0, count: n * n)
        for i in px.indices {
            s = s &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            px[i] = UInt8(truncatingIfNeeded: s >> 40)
        }
        guard let data = CGDataProvider(data: Data(px) as CFData),
              let cg = CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(),
                               bitmapInfo: CGBitmapInfo(rawValue: 0), provider: data, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return nil }
        return Image(decorative: cg, scale: 3)
    }()

    static func lay(_ c: GraphicsContext, _ area: Path, _ amount: Double) {
        guard let tile else { return }
        var g = c
        g.blendMode = .overlay
        g.opacity = amount
        g.fill(area, with: .tiledImage(tile))
    }
}

/// Pause als Sonnenaufgang: Ist das Licht oben, geht es weiter. Das siehst du auch, wenn das iPhone am Boden liegt.
struct Sunrise: View {
    var until: Date
    var total: Int

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { t in
            let left = max(0, until.timeIntervalSince(t.date))
            let p = 1 - min(1, left / Double(max(1, total)))
            Canvas(opaque: true) { c, size in Self.draw(&c, size, p) }
        }
        .accessibilityHidden(true)
    }

    static func draw(_ c: inout GraphicsContext, _ size: CGSize, _ p: Double) {
        let all = Path(CGRect(origin: .zero, size: size))
        c.fill(all, with: .color(.black))
        let y = size.height * (1 - p)
        // Schimmer über dem Horizont
        let haze = CGRect(x: 0, y: y - 170, width: size.width, height: 170)
        let mist = Gradient(stops: [.init(color: Ink.ember.opacity(0), location: 0), .init(color: Ink.ember.opacity(0.10), location: 0.55), .init(color: Ink.ember.opacity(0.36), location: 1)])
        c.fill(Path(haze), with: .linearGradient(mist, startPoint: CGPoint(x: 0, y: haze.minY), endPoint: CGPoint(x: 0, y: haze.maxY)))
        // Licht darunter
        let glow = Gradient(stops: [
            .init(color: Color(red: 0.97, green: 0.66, blue: 0.45), location: 0), .init(color: Color(red: 0.90, green: 0.50, blue: 0.32), location: 0.10),
            .init(color: Color(red: 0.66, green: 0.29, blue: 0.22), location: 0.36), .init(color: Color(red: 0.32, green: 0.14, blue: 0.19), location: 0.68),
            .init(color: Color(red: 0.10, green: 0.05, blue: 0.10), location: 1),
        ])
        let sea = CGRect(x: 0, y: y, width: size.width, height: size.height + 2)
        c.fill(Path(sea), with: .linearGradient(glow, startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: 0, y: y + max(size.height * 0.62, size.height - y))))
        c.fill(Path(CGRect(x: 0, y: y - 1, width: size.width, height: 2)), with: .color(Color(red: 1, green: 0.93, blue: 0.87)))
        Grain.lay(c, all, 0.06)
    }
}

/// Wo Haken und Punkt gerade liegen
struct Spots: PreferenceKey {
    static let defaultValue: [String: Anchor<CGPoint>] = [:]
    static func reduce(value: inout [String: Anchor<CGPoint>], nextValue: () -> [String: Anchor<CGPoint>]) { value.merge(nextValue()) { $1 } }
}

/// Ein Funke fliegt vom Haken zum Punkt auf dem Berg. Wann er ankommt, entscheidet der Startbildschirm.
struct SparkView: View {
    var from: CGPoint
    var to: CGPoint
    /// So lange ist er unterwegs, in Sekunden
    static let time = 0.8

    @State private var start = Date()

    var body: some View {
        let bend = CGPoint(x: from.x - 6, y: to.y - 50)
        // Nur so groß wie der Weg, sonst müsste die ganze Seite neu gezeichnet werden
        let left = min(from.x, to.x, bend.x) - 14, right = max(from.x, to.x, bend.x) + 14
        let high = min(from.y, to.y, bend.y) - 14, low = max(from.y, to.y, bend.y) + 14
        TimelineView(.animation) { t in
            let p = t.date.timeIntervalSince(start) / Self.time
            Canvas { c, _ in
                for k in (0..<18).reversed() {
                    let q = p - Double(k) * 0.016
                    guard q > 0, q <= 1 else { continue }
                    let at = spot(q * q * (3 - 2 * q), bend)
                    let fade = 1 - Double(k) / 18
                    let r = CGFloat(5.5 * fade)
                    let box = CGRect(x: at.x - left - r, y: at.y - high - r, width: 2 * r, height: 2 * r)
                    c.fill(Path(ellipseIn: box), with: .color(Ink.gain.opacity(fade * fade)))
                }
            }
        }
        .frame(width: right - left, height: low - high)
        .position(x: (left + right) / 2, y: (high + low) / 2)
        .accessibilityHidden(true)
    }

    private func spot(_ t: Double, _ bend: CGPoint) -> CGPoint {
        let a = (1 - t) * (1 - t), b = 2 * t * (1 - t), c = t * t
        return CGPoint(x: a * from.x + b * bend.x + c * to.x, y: a * from.y + b * bend.y + c * to.y)
    }
}
