import SwiftUI

/// Wo der Berg liegt: Tal links, Gipfel rechts, dazwischen dein Weg
struct Ridge {
    var w: Double
    var h: Double
    /// Höhe des Gipfels, von oben gemessen
    var top: Double

    var x0: Double { w * 0.19 }
    var x1: Double { w - 46 }
    var y0: Double { h - 30 }

    /// Unten ist der Berg steiler, damit man auch am Anfang jeden Haken sieht
    func point(_ time: Double, _ share: Double) -> CGPoint {
        let up = pow(max(0, min(1.05, share)), 0.7)
        return CGPoint(x: x0 + (x1 - x0) * min(1, max(0, time)), y: y0 - (y0 - top) * up)
    }

    /// Das Tal, bevor es losging
    var valley: [CGPoint] {
        (0...12).map { i in
            let t = Double(i) / 12
            let wave = 2.2 * sin(t * 7.5) * (1 - t) + 3 * (1 - t)
            return CGPoint(x: x0 * t, y: y0 + wave)
        }
    }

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
        guard x > x0 else { return y0 }
        guard x < x1 else { return top + 10 }
        let u = (x - x0) / (x1 - x0)
        return Double(point(u, u).y)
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
    private var time: Double
    private var share: Double

    init(shape: Ascent.Shape, stars: [Int] = [], top: Double, goal: String? = nil, reveal: Double = 1, flare: Double = 0) {
        self.shape = shape
        self.stars = stars
        self.top = top
        self.goal = goal
        self.reveal = reveal
        self.flare = flare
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

    var body: some View {
        let path = walked, tip = path.last ?? (x: 0, y: 0)
        Canvas(opaque: true) { c, size in
            Self.draw(&c, Ridge(w: size.width, h: size.height, top: top), path, light: 0.72 + 0.4 * share, reveal: reveal, flare: flare, stars: stars)
        }
        .overlay {
            GeometryReader { g in
                let r = Ridge(w: g.size.width, h: g.size.height, top: top)
                let dot = r.point(tip.x, tip.y)
                Halo().position(dot).opacity(reveal)
                Color.clear.frame(width: 1, height: 1).anchorPreference(key: Spots.self, value: .center) { ["dot": $0] }.position(dot)
                if let goal {
                    Text(goal).font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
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

    static func draw(_ c: inout GraphicsContext, _ r: Ridge, _ walked: [(x: Double, y: Double)], light k0: Double, reveal: Double, flare: Double, stars: [Int]) {
        let size = CGSize(width: r.w, height: r.h)
        let all = Path(CGRect(origin: .zero, size: size))
        c.fill(all, with: .color(.black))
        let tip = walked.last ?? (x: 0, y: 0)
        let dot = r.point(tip.x, tip.y)
        let k = k0 * (0.25 + 0.75 * reveal) + 0.45 * flare

        // Himmel
        light(c, CGPoint(x: dot.x, y: dot.y + 8), 300, 1.25, 0.92, [
            stop(Ink.ember, 0.62 * k, 0), stop(Ink.ember, 0.36 * k, 0.18), stop(Ink.dusk, 0.26 * k, 0.42), stop(Ink.deep, 0.15 * k, 0.7), stop(Ink.deep, 0, 1),
        ])
        light(c, CGPoint(x: dot.x, y: dot.y + 4), 120 * (1 + 0.35 * flare), 1.5, 0.8, [
            stop(Ink.gain, 0.85 * k, 0), stop(Ink.glow, 0.42 * k, 0.25), stop(Ink.ember, 0.12 * k, 0.6), stop(Ink.ember, 0, 1),
        ])

        // Für jeden vollen Tag ein Stern
        for s in stars {
            let p = star(s, r)
            let big = 0.6 + 0.7 * p.z
            let a = (0.35 + 0.6 * p.z) * min(1, reveal * 1.4)
            c.fill(Path(ellipseIn: CGRect(x: p.x - big, y: p.y - big, width: 2 * big, height: 2 * big)), with: .color(.white.opacity(a)))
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
        let peak = Path(ellipseIn: CGRect(x: r.x1 - 4.5, y: r.top - 4.5, width: 9, height: 9))
        c.fill(peak, with: .color(.black))
        c.stroke(peak, with: .color(.white.opacity(0.65)), lineWidth: 1.5)

        // Du
        var sun = c
        sun.addFilter(.shadow(color: Ink.gain, radius: 9 + 10 * flare))
        let s = 6.5 + 1.5 * flare
        sun.fill(Path(ellipseIn: CGRect(x: dot.x - s, y: dot.y - s, width: 2 * s, height: 2 * s)), with: .color(Ink.gain))
    }

    /// Jeder Tag hat seinen festen Platz am Himmel
    private static func star(_ day: Int, _ r: Ridge) -> (x: Double, y: Double, z: Double) {
        var s = UInt64(bitPattern: Int64(day)) &* 0x9E37_79B9_7F4A_7C15
        func next() -> Double {
            s ^= s >> 30; s = s &* 0xBF58_476D_1CE4_E5B9; s ^= s >> 27
            return Double(s % 10_000) / 10_000
        }
        let x = 8 + (r.w - 16) * next()
        let low = r.crest(at: x) - 16
        return (x, 14 + (low - 14) * next(), next())
    }
}

/// Atmet langsam um den Punkt
private struct Halo: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: calm)) { t in
            let b = 0.5 + 0.5 * sin(t.date.timeIntervalSinceReferenceDate * 1.5)
            Circle()
                .fill(RadialGradient(colors: [Ink.gain.opacity(0.55), Ink.gain.opacity(0)], center: .center, startRadius: 4, endRadius: 34))
                .frame(width: 68, height: 68)
                .scaleEffect(0.8 + 0.3 * b)
                .opacity(0.45 + 0.4 * b)
        }
        .blendMode(.plusLighter)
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

/// Ein Funke fliegt vom Haken zum Punkt auf dem Berg
struct SparkView: View {
    var from: CGPoint
    var to: CGPoint
    var land: () -> Void
    @State private var start = Date()
    private let time = 0.8

    var body: some View {
        TimelineView(.animation) { t in
            let p = t.date.timeIntervalSince(start) / time
            Canvas { c, _ in
                for k in (0..<18).reversed() {
                    let q = p - Double(k) * 0.016
                    guard q > 0, q <= 1 else { continue }
                    let e = q * q * (3 - 2 * q)
                    let at = spot(e), fade = 1 - Double(k) / 18
                    let r = 5.5 * fade
                    c.fill(Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: 2 * r, height: 2 * r)), with: .color(Ink.gain.opacity(fade * fade)))
                }
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(time * 0.96))
            land()
        }
        .accessibilityHidden(true)
    }

    private func spot(_ t: Double) -> CGPoint {
        let bend = CGPoint(x: from.x - 6, y: to.y - 50)
        let a = (1 - t) * (1 - t), b = 2 * t * (1 - t), c = t * t
        return CGPoint(x: a * from.x + b * bend.x + c * to.x, y: a * from.y + b * bend.y + c * to.y)
    }
}
