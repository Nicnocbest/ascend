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

    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        let f = Figure.of(id)
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !moving || calm)) { t in
            Canvas { c, size in
                let time = moving && !calm ? t.date.timeIntervalSinceReferenceDate : f.go * still
                FigureView.draw(f, f.bones(at: time), in: &c, size, weight, cropped ? FigureView.bounds(f) : CGRect(x: 0, y: 0, width: 120, height: 120))
            }
        }
        .accessibilityHidden(true)
    }

    /// Fläche, die die Figur über die ganze Bewegung braucht
    static func bounds(_ f: Figure) -> CGRect {
        var r = CGRect.null
        for k in 0...8 {
            let b = Figure.bones(Pose.mix(f.a, f.b, Double(k) / 8))
            for p in [b.head, b.hand, b.foot, b.elbow, b.knee, b.hip, b.shoulder] + [b.hand2, b.foot2, b.elbow2, b.knee2].compactMap({ $0 }) {
                r = r.union(CGRect(x: p.x - 8, y: p.y - 8, width: 16, height: 16))
            }
            if case let .plate(q)? = f.gear { r = r.union(CGRect(x: b.hand.x - q - 1, y: b.hand.y - q - 1, width: 2 * q + 2, height: 2 * q + 2)) }
        }
        return r
    }

    static func draw(_ f: Figure, _ b: Figure.Bones, in c: inout GraphicsContext, _ size: CGSize, _ w: Double, _ view: CGRect) {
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
        func mix(_ a: Pt, _ e: Pt, _ t: Double) -> Pt { a + (e - a) * t }

        let prop = Color.white.opacity(0.24), far = Color(white: 0.42)
        for p in f.props {
            switch p {
            case let .line(a, e) where a.y == e.y && e.x - a.x > 100:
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
        if let k = b.knee2, let e = b.foot2 { chain([b.hip, k, e], far) }
        if let k = b.elbow2, let e = b.hand2 { chain([b.shoulder, k, e], far) }
        chain([b.neck, b.shoulder, b.hip, b.knee, b.foot], .white)
        chain([b.shoulder, b.elbow, b.hand], .white)
        if f.parts.contains(.chest) { line(mix(b.shoulder, b.hip, 0.05), mix(b.shoulder, b.hip, 0.48), Ink.gain, w) }
        if f.parts.contains(.belly) { line(mix(b.shoulder, b.hip, 0.5), mix(b.shoulder, b.hip, 0.95), Ink.gain, w) }
        if f.parts.contains(.upperArm) { line(b.shoulder, b.elbow, Ink.gain, w) }
        if f.parts.contains(.forearm) { line(b.elbow, b.hand, Ink.gain, w) }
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
