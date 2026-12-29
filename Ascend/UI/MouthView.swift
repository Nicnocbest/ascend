import SwiftUI

/// Die Zähne in der Anleitung: Beim Putzen wird einer nach dem anderen hell, beim Spülen läuft Licht hin und her
struct MouthView: View {
    var motion: CareMotion
    /// Bis wann der Zähler läuft und wie lange er insgesamt geht. nil: Er läuft noch nicht
    var end: Date? = nil
    var seconds = 120
    /// Alles sauber
    var done = false
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: end == nil && (calm || motion == .brush))) { t in
            Canvas { c, size in draw(c, size, t.date) }
        }
        .accessibilityHidden(true)
    }

    private func draw(_ c: GraphicsContext, _ size: CGSize, _ now: Date) {
        let s = min(size.width / MouthDrawing.width, size.height / MouthDrawing.height) * 0.94
        let x = (size.width - MouthDrawing.width * s) / 2, y = (size.height - MouthDrawing.height * s) / 2
        func at(_ p: Pt) -> CGPoint { CGPoint(x: x + p.x * s, y: y + p.y * s) }
        let clock = calm ? 0 : now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000)
        let time = end.map { max(0, min(1, 1 - $0.timeIntervalSince(now) / Double(max(1, seconds)))) }
        for (n, t) in MouthDrawing.teeth.enumerated() {
            var p = Path()
            p.addLines(t.p.map(at))
            p.closeSubpath()
            let light = done ? 1 : motion == .swish ? (time == nil ? 0.35 : 1) * MouthDrawing.swish(n, clock) : MouthDrawing.clean(n, time ?? 0)
            c.fill(p, with: .color(.white.opacity(0.07 + 0.85 * light)))
            c.stroke(p, with: .color(.white.opacity(0.55 + 0.45 * light)), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
        }
        guard motion == .brush, !done, let time, time < 1 else { return }
        let m = at(MouthDrawing.brush(time, clock)), r = 7.5 * s
        var glow = c
        glow.addFilter(.blur(radius: 9))
        glow.fill(Path(ellipseIn: CGRect(x: m.x - r, y: m.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.4)))
        c.stroke(Path(ellipseIn: CGRect(x: m.x - r, y: m.y - r, width: r * 2, height: r * 2)), with: .color(.white), lineWidth: 2.4)
    }
}
