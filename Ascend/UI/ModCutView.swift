import SwiftUI

/// Der Weg zum Mod Cut, steht in Journey
struct ModCutCard: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let s = store.data.settings, p = FaceTrend.modCut(s, today: store.today), left = s.modCut - store.today
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Section_(title: "Mod Cut")
                Text("\(Int((p * 100).rounded()))\(Num.gap)%").font(.tall(34))
            }
            Strands(length: p).frame(height: 118)
            Text(left > 0 ? "Seiten wachsen lassen. Ab dem \(s.modCut.dayMonth) reicht die Länge ungefähr für den Friseur." : "Lang genug. Du kannst zum Friseur.")
                .font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Haare, die bis zur Ziellinie wachsen
struct Strands: View {
    /// 0…1
    var length: Double
    @State private var grown = 0.0
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        Field(length: grown)
            .onScrollVisibilityChange(threshold: 0.4) { v in
                guard v, grown != length else { return }
                if calm { grown = length } else { withAnimation(.easeOut(duration: 1.3)) { grown = length } }
            }
            .onChange(of: length) { _, n in withAnimation(.snappy) { grown = n } }
            .accessibilityHidden(true)
    }

    private struct Field: View, Animatable {
        var length: Double
        var animatableData: Double {
            get { length }
            set { length = newValue }
        }

        var body: some View {
            Canvas { c, size in
                let base = size.height - 1, full = size.height - 12, n = 88
                let goal = Path { p in p.move(to: CGPoint(x: 0, y: base - full)); p.addLine(to: CGPoint(x: size.width, y: base - full)) }
                c.stroke(goal, with: .color(.white.opacity(0.42)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                for i in 0..<n {
                    // Jedes Haar ist etwas anders, aber immer gleich
                    let r1 = Self.noise(i, 12.9), r2 = Self.noise(i, 78.2)
                    let h = full * max(0.03, length) * (0.86 + 0.18 * r1)
                    let sway = (4 + 20 * length) * (0.75 + 0.5 * r2)
                    let x = 2 + (size.width - 28) * Double(i) / Double(n - 1)
                    let hair = Path { p in
                        p.move(to: CGPoint(x: x, y: base))
                        p.addQuadCurve(to: CGPoint(x: x + sway, y: base - h), control: CGPoint(x: x + sway * 0.18, y: base - h * 0.62))
                    }
                    let tone = Gradient(stops: [.init(color: Ink.gain, location: 0), .init(color: .white.opacity(0.95), location: 0.34), .init(color: .white.opacity(0.16), location: 1)])
                    c.stroke(hair, with: .linearGradient(tone, startPoint: CGPoint(x: 0, y: base - h), endPoint: CGPoint(x: 0, y: base)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                }
            }
        }

        private static func noise(_ i: Int, _ k: Double) -> Double {
            let v = sin(Double(i) * k + 4.1) * 43_758.5453
            return v - v.rounded(.down)
        }
    }
}
