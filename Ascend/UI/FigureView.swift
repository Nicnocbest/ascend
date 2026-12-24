import SwiftUI

/// Zeichnet die Strichfigur. Bewegt sich nur, wenn moving gesetzt ist.
struct FigureView: View {
    var id: String
    var moving = false
    /// Strichstärke im 120er-Raster
    var weight: Double = 3.2
    /// Schneidet auf die Figur zu statt immer das ganze Quadrat zu zeigen
    var cropped = false
    var still: Double = 0.75
    /// Bühnenlicht: Die Muskeln, die arbeiten, leuchten
    var stage = false
    /// Uhr von außen, damit die Bewegung beim Anhalten genau dort stehen bleibt
    var clock: Double? = nil

    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        let f = Figure.of(id)
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !moving || calm || clock != nil)) { t in
            Canvas { c, size in
                let time = calm ? f.go * still : clock ?? (moving ? t.date.timeIntervalSinceReferenceDate : f.go * still)
                let view = cropped ? FigureView.bounds(f, stage: stage) : CGRect(x: 0, y: 0, width: 120, height: 120)
                FigureView.draw(f, f.bones(at: time), in: &c, size, weight, view, stage)
            }
        }
        .background {
            if stage {
                RadialGradient(stops: [.init(color: Ink.ember.opacity(0.30), location: 0), .init(color: Ink.dusk.opacity(0.20), location: 0.42), .init(color: Ink.deep.opacity(0), location: 1)],
                               center: .center, startRadius: 0, endRadius: 215)
                    .frame(width: 430, height: 430).allowsHitTesting(false)
            }
        }
        .accessibilityHidden(true)
    }

    /// So tief unter dem Boden endet das Licht
    private static let shine = 6.0

    /// Fläche, die die Figur über die ganze Bewegung braucht. Auf der Bühne kommt das Licht am Boden dazu.
    static func bounds(_ f: Figure, stage: Bool = false) -> CGRect {
        var r = CGRect.null
        for k in 0...8 {
            let b = Figure.bones(Pose.mix(f.a, f.b, Double(k) / 8))
            for p in [b.head, b.hand, b.foot, b.elbow, b.knee, b.hip, b.shoulder, b.spine, b.torso(0.5)] + [b.hand2, b.foot2, b.elbow2, b.knee2].compactMap({ $0 }) {
                r = r.union(CGRect(x: p.x - 8, y: p.y - 8, width: 16, height: 16))
            }
            if case let .plate(q)? = f.gear { r = r.union(CGRect(x: b.hand.x - q - 1, y: b.hand.y - q - 1, width: 2 * q + 2, height: 2 * q + 2)) }
        }
        if stage, let y = ground(f) { r = r.union(CGRect(x: r.midX, y: y, width: 1, height: shine + 1.5)) }
        return r
    }

    /// Höhe des Bodens, wenn es einen gibt
    private static func ground(_ f: Figure) -> Double? {
        for case let .line(a, e) in f.props where a.y == e.y && e.x - a.x > 100 { return a.y }
        return nil
    }

    static func draw(_ f: Figure, _ b: Figure.Bones, in c: inout GraphicsContext, _ size: CGSize, _ w: Double, _ view: CGRect, _ stage: Bool = false) {
        let s = min(size.width / view.width, size.height / view.height)
        let dx = (size.width - view.width * s) / 2 - view.minX * s, dy = (size.height - view.height * s) / 2 - view.minY * s
        func P(_ p: Pt) -> CGPoint { CGPoint(x: p.x * s + dx, y: p.y * s + dy) }
        func line(_ a: Pt, _ e: Pt, _ color: Color, _ width: Double) {
            var p = Path()
            p.move(to: P(a)); p.addLine(to: P(e))
            c.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width * s, lineCap: .round))
        }
        func chain(_ pts: [Pt], _ color: Color) {
            var p = Path()
            p.addLines(pts.map(P))
            c.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: w * s, lineCap: .round, lineJoin: .round))
        }
        func ring(_ m: Pt, _ r: Double, _ width: Double, _ color: Color = .white) {
            let q = P(m)
            c.stroke(Path(ellipseIn: CGRect(x: q.x - r * s, y: q.y - r * s, width: 2 * r * s, height: 2 * r * s)), with: .color(color), lineWidth: width * s)
        }
        /// Die Muskeln, die gerade arbeiten
        var working: [(Pt, Pt)] = []
        // Der Rumpf in kurzen Stücken, damit auch ein runder Rücken leuchtet
        func along(_ from: Double, _ to: Double) {
            let n = b.bend == 0 ? 1 : 8
            for i in 0..<n { working.append((b.torso(from + (to - from) * Double(i) / Double(n)), b.torso(from + (to - from) * Double(i + 1) / Double(n)))) }
        }
        if f.parts.contains(.chest) { along(0.05, 0.48) }
        if f.parts.contains(.belly) { along(0.5, 0.95) }
        if f.parts.contains(.upperArm) { working.append((b.shoulder, b.elbow)) }
        if f.parts.contains(.forearm) { working.append((b.elbow, b.hand)) }
        if b.front, let e = b.elbow2, let h = b.hand2 {
            if f.parts.contains(.upperArm) { working.append((b.shoulder2, e)) }
            if f.parts.contains(.forearm) { working.append((e, h)) }
        }

        let prop = Color.white.opacity(0.24), far = Color(white: 0.42)
        for p in f.props {
            switch p {
            case let .line(a, e) where a.y == e.y && e.x - a.x > 100:
                if stage {
                    // Licht am Boden statt einer Linie
                    var g = c
                    let m = P(Pt(x: 60, y: a.y + 0.5)), flat = shine * s, wide = size.width / 2
                    g.translateBy(x: m.x, y: m.y)
                    g.scaleBy(x: 1, y: flat / wide)
                    let pool = Gradient(stops: [.init(color: .white.opacity(0.30), location: 0), .init(color: .white.opacity(0.11), location: 0.45), .init(color: .white.opacity(0), location: 1)])
                    g.fill(Path(ellipseIn: CGRect(x: -wide, y: -wide, width: 2 * wide, height: 2 * wide)), with: .radialGradient(pool, center: .zero, startRadius: 0, endRadius: wide))
                    continue
                }
                // Der Boden läuft über die ganze Breite
                var q = Path()
                q.move(to: CGPoint(x: 0, y: P(a).y)); q.addLine(to: CGPoint(x: size.width, y: P(a).y))
                c.stroke(q, with: .color(prop), lineWidth: s)
            case let .line(a, e): line(a, e, prop, 1)
            case let .box(x, y, bw, bh):
                let o = P(Pt(x: x, y: y))
                c.stroke(Path(roundedRect: CGRect(x: o.x, y: o.y, width: bw * s, height: bh * s), cornerRadius: 1.5 * s), with: .color(prop), lineWidth: s)
            case .bar: break
            }
        }
        if stage {
            // Das Leuchten liegt hinter der Figur, so bleiben weiße Linien weiß
            var g = c
            g.addFilter(.blur(radius: 4 * s))
            for m in working {
                let p = Path { p in p.move(to: P(m.0)); p.addLine(to: P(m.1)) }
                g.stroke(p, with: .color(Ink.glow), style: StrokeStyle(lineWidth: w * 2.4 * s, lineCap: .round))
            }
        }
        // Von vorn liegt keine Seite hinten
        let rear = b.front ? Color.white : far
        if let k = b.knee2, let e = b.foot2 { chain([b.hip, k, e], rear) }
        if let k = b.elbow2, let e = b.hand2 { chain([b.shoulder2, k, e], rear) }
        let spine = b.bend == 0 ? [b.spine] : (0..<12).map { b.torso(Double($0) / 12) }
        chain([b.neck] + spine + [b.hip, b.knee, b.foot], .white)
        if b.front { chain([b.shoulder, b.shoulder2], .white) }
        chain((b.front || b.spine == b.shoulder ? [] : [b.spine]) + [b.shoulder, b.elbow, b.hand], .white)
        for m in working { line(m.0, m.1, Ink.gain, w) }
        ring(b.head, Figure.headRadius - w / 2, w)
        for p in f.props { if case let .bar(m) = p { c.fill(Path(ellipseIn: CGRect(x: P(m).x - 2.8 * s, y: P(m).y - 2.8 * s, width: 5.6 * s, height: 5.6 * s)), with: .color(.white)) } }

        switch f.gear {
        case let .plate(r)?: ring(b.hand, r, 1.3)
        case let .dumbbell(both)?:
            for (h, e, col) in [(b.hand2, b.elbow2, far), (b.hand, b.elbow, Color.white)] as [(Pt?, Pt?, Color)] {
                guard let h, let e, both || col == .white else { continue }
                let a = atan2(h.y - e.y, h.x - e.x) + .pi / 2, u = Pt(x: cos(a), y: sin(a)), n = Pt(x: -u.y, y: u.x)
                line(h + u * -6, h + u * 6, col, 1.3)
                for q in [-6.0, 6.0] { line(h + u * q + n * -3.4, h + u * q + n * 3.4, col, 1.9) }
            }
        case .kettlebell?:
            let a = atan2(b.hand.y - b.elbow.y, b.hand.x - b.elbow.x)
            ring(b.hand + Pt(x: cos(a), y: sin(a)) * 5.5, 4.8, 1.4)
        case nil: break
        }
    }
}

#Preview { FigureView(id: "pullUp", moving: true).frame(width: 300, height: 300).background(.black) }
