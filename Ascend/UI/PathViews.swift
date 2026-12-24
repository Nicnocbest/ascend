import SwiftUI

/// Fünf Stufen: Vier werden höher, die letzte ist zum Aufholen
struct PhaseSteps: View {
    var index: Int
    private let levels = [0.42, 0.6, 0.8, 1, 0.3]

    var body: some View {
        GeometryReader { g in
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(levels.indices, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                        .fill(i == index ? Color.white : .white.opacity(i < index ? 0.42 : 0.17))
                        .frame(height: g.size.height * levels[i])
                        .shadow(color: i == index ? Ink.gain.opacity(0.9) : .clear, radius: 9)
                }
            }
            .frame(height: g.size.height, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}

/// Alle Wochen bis zum Zieltag
struct WaveBars: View, Animatable {
    var bars: [Block.Bar]
    /// Wächst von links nach rechts
    var grown: Double = 1

    var animatableData: Double {
        get { grown }
        set { grown = newValue }
    }

    var body: some View {
        Canvas { c, size in
            let n = Double(max(1, bars.count)), step = size.width / n, gap = min(3.0, step * 0.28)
            for b in bars {
                let t = Double(b.id) / n
                let up = min(1, max(0, grown * 1.6 - t * 0.6))
                let h = max(3, (size.height - 14) * b.height * up)
                let box = CGRect(x: Double(b.id) * step + gap / 2, y: size.height - h, width: step - gap, height: h)
                let shape = Path(roundedRect: box, cornerRadius: min(4, box.width / 2), style: .continuous)
                if b.now {
                    var lit = c
                    lit.addFilter(.shadow(color: Ink.gain, radius: 9))
                    lit.fill(shape, with: .color(.white))
                } else {
                    let a = b.past ? (0.62, 0.36) : (0.30, 0.05)
                    let fade = Gradient(colors: [.white.opacity(a.0), .white.opacity(a.1)])
                    c.fill(shape, with: .linearGradient(fade, startPoint: CGPoint(x: 0, y: box.minY), endPoint: CGPoint(x: 0, y: box.maxY)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Wie der Plan bis zum Zieltag schwerer wird
struct PathSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var grown = 0.0
    /// Hintergrund, den iOS einem großen Blatt gibt
    private static let ground = Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255)

    var body: some View {
        let p = store.phase, bars = Block.outlook(store.data, today: store.today)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("So wirst du stärker").font(.title.weight(.bold)).padding(.top, 30)
                Text("Vier Wochen wird es mehr, dann eine leichte. Danach geht es schwerer weiter.")
                    .foregroundStyle(Ink.soft).padding(.top, 6).fixedSize(horizontal: false, vertical: true)
                WaveBars(bars: bars, grown: grown).frame(height: 150).padding(.top, 20)
                HStack {
                    Text("Jetzt: \(p.title)").foregroundStyle(.white)
                    Spacer()
                    Text(store.data.goalDay.dayMonth).foregroundStyle(Ink.soft)
                }
                .font(.footnote.weight(.semibold)).padding(.top, 10)
                VStack(alignment: .leading, spacing: 0) {
                    part("Diese Woche", p.text)
                    part("Jeden Morgen", "Nach einer guten Nacht kommt etwas dazu, nach einer schlechten wird es leichter.")
                    part("Nach jedem Training", "Alles geschafft? Dann mehr Wiederholungen, danach mehr Gewicht.")
                    part("Für die Schulter", "Zwickt sie, wird es sofort leichter, bis es zweimal ruhig bleibt.")
                }
                .padding(.top, 20)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("Fertig") { dismiss() }.buttonStyle(SolidButton()).padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 8)
                .background { LinearGradient(colors: [Self.ground.opacity(0), Self.ground], startPoint: .top, endPoint: .init(x: 0.5, y: 0.35)).ignoresSafeArea() }
        }
        .onAppear { if calm { grown = 1 } else { withAnimation(.easeOut(duration: 1.3)) { grown = 1 } } }
    }

    private func part(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.body.weight(.semibold))
            Text(text).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Hairline() }
        .accessibilityElement(children: .combine)
    }
}
