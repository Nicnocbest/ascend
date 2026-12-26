import SwiftUI
import UIKit

/// Ein Schritt mit der Kamera: erst die Hose, dann der Strichcode im Bad
struct ScanStep: View {
    typealias Target = ScanGoal

    var target: Target
    /// Ascend ist vorn und die Kamera frei
    var live: Bool
    /// Du bist noch dabei, dann klingelt nichts
    var alive: () -> Void
    /// Geschafft. Beim Strichcode steht drin, welcher es war.
    var done: (String?) -> Void
    @State private var scan: ScanModel

    init(target: Target, live: Bool, alive: @escaping () -> Void, done: @escaping (String?) -> Void) {
        (self.target, self.live, self.alive, self.done) = (target, live, alive, done)
        _scan = State(initialValue: ScanModel(target))
    }

    var body: some View {
        let w = scan.words()
        VStack(spacing: 0) {
            ScanBox(scan: scan, words: [w.title, w.note].compactMap { $0 }.joined(separator: ". ")).padding(.top, 18).padding(.bottom, 16)
            // Der Platz richtet sich nach dem längsten Satz. Sonst springt das Bild, wenn sich der Text ändert.
            ZStack(alignment: .top) {
                StepWords(title: "Hose", note: ScanFlow.longest(target)).hidden()
                StepWords(title: w.title, note: w.note)
            }
            if scan.now.trouble == .denied { ScanAllow().padding(.top, 14) }
            if scan.now.stuck { HoldButton(title: "Ohne Kamera weiter", note: "Drei Sekunden halten", seconds: 3) { done(nil) }.padding(.top, 6).transition(.opacity) }
            // Nicht jede Hose sieht für Ascend nach Hose aus. Ins Bad musst du danach trotzdem.
            if target == .pants, scan.now.late, !scan.now.stuck, scan.now.trouble == nil, scan.now.hit == nil { HoldButton(title: "Ist aber eine Hose", note: "Fünf Sekunden halten", seconds: 5) { done(nil) }.transition(.opacity) }
        }
        .padding(.bottom, 22)
        .animation(.easeInOut(duration: 0.25), value: scan.now.stuck)
        .animation(.easeInOut(duration: 0.25), value: scan.now.late)
        .task(id: live) { if live { scan.begin() } else { scan.end() } }
        // Die Kamera bleibt noch einen Moment an, falls gleich der Strichcode kommt
        .onDisappear { scan.end(soon: true) }
        .onChange(of: scan.now.pulse) { alive() }
        .task(id: scan.now.hit) {
            // Für die Bilder bleibt es stehen
            guard let h = scan.now.hit, !Demo.isOn || Demo.value("-scan") == "go" else { return }
            try? await Task.sleep(for: .seconds(0.8))
            if !Task.isCancelled { done(h.code) }
        }
    }
}

/// Ohne Erlaubnis für die Kamera geht es nur über die Einstellungen
private struct ScanAllow: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button("Einstellungen öffnen") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(SolidButton())
    }
}

/// Das Kamerabild. Der Rahmen darum füllt sich, je sicherer Ascend ist.
private struct ScanBox: View {
    var scan: ScanModel
    /// Was darunter steht
    var words: String
    @Environment(\.accessibilityReduceMotion) private var calm

    private static let line: CGFloat = 6, gap: CGFloat = 5, radius: CGFloat = 44
    private var now: ScanFlow.Look { scan.now }
    private var found: Bool { now.hit != nil }
    private var reads: Bool { scan.goal != .pants }

    var body: some View {
        picture
            .overlay(alignment: .bottomTrailing) { torch.padding(12) }
            .padding(Self.line + Self.gap)
            .overlay { rim }
            .sensoryFeedback(.impact(weight: .heavy), trigger: found) { _, now in now }
            .sensoryFeedback(.warning, trigger: now.wrong) { _, now in now }
            .sensoryFeedback(.selection, trigger: now.torch) { a, b in a != nil && b != nil }
            // Wer den Bildschirm nicht sieht, hört, was sich ändert
            .onChange(of: words) { UIAccessibility.post(notification: .announcement, argument: words) }
    }

    private var picture: some View {
        ZStack {
            Color.white.opacity(0.07)
            sight
            Color.black.opacity(found ? 0.45 : 0)
            if reads, now.trouble == nil { aim }
            check
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: Self.radius - Self.line - Self.gap, style: .circular))
        .animation(calm ? .easeOut(duration: 0.2) : .spring(duration: 0.35, bounce: 0.4), value: found)
        // Geprüft wird nur, was auch zu sehen ist
        .onGeometryChange(for: CGSize.self) { $0.size } action: { scan.fit($0) }
        .accessibilityElement()
        .accessibilityLabel("Kamerabild")
        .accessibilityAddTraits(.isImage)
    }

    @ViewBuilder
    private var sight: some View {
        if now.trouble != nil {
            Image(systemName: "video.slash").font(.system(size: 64, weight: .thin)).foregroundStyle(Ink.soft)
        } else if Demo.isOn {
            ScanPicture(drawing: reads ? .bottle : .pants)
        } else {
            ScanPreview().opacity(now.live ? 1 : 0).animation(.easeOut(duration: 0.25), value: now.live)
        }
    }

    private var aim: some View {
        Corners().stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            .shadow(color: .black.opacity(0.45), radius: 3)
            .opacity(found ? 0 : 1)
    }

    private var check: some View {
        Image(systemName: "checkmark").font(.system(size: 42, weight: .bold)).foregroundStyle(.black)
            .frame(width: 96, height: 96)
            .background(.white, in: .circle)
            .scaleEffect(found || calm ? 1 : 0.5)
            .opacity(found ? 1 : 0)
    }

    private var rim: some View {
        let half = Self.line / 2
        return ZStack {
            RoundedRectangle(cornerRadius: Self.radius - half, style: .circular).stroke(.white.opacity(0.2), lineWidth: Self.line)
            Rim(amount: now.sure, radius: Double(Self.radius - half)).stroke(Ink.gain, style: StrokeStyle(lineWidth: Self.line, lineCap: .round, lineJoin: .round))
                .shadow(color: Ink.glow.opacity(0.8), radius: 9)
                .animation(calm ? nil : .linear(duration: found ? 0.3 : 0.16), value: now.sure)
        }
        .padding(half)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var torch: some View {
        if let on = now.torch, !found, now.trouble == nil {
            Button { scan.shine() } label: {
                Image(systemName: on ? "flashlight.on.fill" : "flashlight.off.fill").font(.system(size: 22, weight: .semibold)).foregroundStyle(on ? .black : .white)
                    .frame(width: 60, height: 60).modifier(Pill(solid: on)).contentShape(.circle)
            }
            .buttonStyle(RowButton())
            .accessibilityLabel("Taschenlampe")
            .accessibilityValue(on ? "An" : "Aus")
        }
    }
}

/// Der gefüllte Teil vom Rahmen, von unten auf beiden Seiten nach oben
private struct Rim: Shape {
    var amount: Double
    var radius: Double
    var animatableData: Double { get { amount } set { amount = newValue } }

    func path(in rect: CGRect) -> Path {
        guard amount > 0.01 else { return Path() }
        let w = Double(rect.width), right = ScanRim.half(width: w, height: Double(rect.height), radius: radius, amount: amount)
        let left = right.dropFirst().reversed().map { Pt(x: w - $0.x, y: $0.y) }
        let all = (left + right).map { CGPoint(x: Double(rect.minX) + $0.x, y: Double(rect.minY) + $0.y) }
        return Path { p in
            p.addLines(all)
            if amount >= 1 { p.closeSubpath() }
        }
    }
}

/// Vier Ecken in der Mitte: So groß soll der Strichcode im Bild sein
private struct Corners: Shape {
    func path(in rect: CGRect) -> Path {
        let w = min(Double(rect.width) * 0.74, 320), h = w * 0.62, x = Double(rect.midX) - w / 2, y = Double(rect.midY) - h / 2
        var p = Path()
        for l in ScanRim.corners(width: w, height: h, radius: 16, leg: 16) { p.addLines(l.map { CGPoint(x: x + $0.x, y: y + $0.y) }) }
        return p
    }
}

/// Zeigt, was die Kamera sieht. Die Vorschau gibt es nur einmal, sie zieht mit in den nächsten Schritt um.
private struct ScanPreview: UIViewRepresentable {
    final class Host: UIView {
        override func layoutSubviews() {
            super.layoutSubviews()
            let p = ScanCamera.shared.preview
            // Schon weitergezogen
            guard p.superlayer === layer else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            p.frame = bounds
            CATransaction.commit()
        }
    }

    func makeUIView(context: Context) -> Host {
        let v = Host()
        v.backgroundColor = .black
        v.layer.addSublayer(ScanCamera.shared.preview)
        return v
    }

    func updateUIView(_ v: Host, context: Context) {}
}

/// Nur für die Bilder: gezeichnet statt der Kamera
private struct ScanPicture: View {
    var drawing: ScanDrawing

    var body: some View {
        Canvas { c, size in
            let k = max(Double(size.width) / ScanDrawing.width, Double(size.height) / ScanDrawing.height)
            c.translateBy(x: CGFloat((Double(size.width) - ScanDrawing.width * k) / 2), y: CGFloat((Double(size.height) - ScanDrawing.height * k) / 2))
            c.scaleBy(x: CGFloat(k), y: CGFloat(k))
            Self.paint(c, drawing.steps)
        }
    }

    private static func color(_ t: ScanDrawing.Tint, _ k: Double = 1) -> Color { Color(red: t.r, green: t.g, blue: t.b, opacity: min(1, t.a * k)) }
    private static func trace(_ p: [Pt], close: Bool) -> Path {
        Path { q in
            q.addLines(p.map { CGPoint(x: $0.x, y: $0.y) })
            if close { q.closeSubpath() }
        }
    }

    private static func paint(_ c: GraphicsContext, _ steps: [ScanDrawing.Step]) {
        for s in steps {
            switch s {
            case let .area(p, t): c.fill(trace(p, close: true), with: .color(color(t)))
            case let .line(p, t, w, dash):
                c.stroke(trace(p, close: false), with: .color(color(t)), style: StrokeStyle(lineWidth: CGFloat(w), lineCap: dash ? .butt : .round, lineJoin: .round, dash: dash ? [4, 2.4] : []))
            case let .glow(m, rx, ry, t):
                var g = c
                g.translateBy(x: CGFloat(m.x), y: CGFloat(m.y))
                g.scaleBy(x: CGFloat(rx), y: CGFloat(ry))
                let fade = Gradient(stops: [.init(color: color(t), location: 0), .init(color: color(t, 0.5), location: 0.5), .init(color: color(t, 0), location: 1)])
                g.fill(Path(CGRect(x: -1, y: -1, width: 2, height: 2)), with: .radialGradient(fade, center: .zero, startRadius: 0, endRadius: 1))
            case let .text(text, m, size, t): c.draw(Text(text).font(.system(size: CGFloat(size))).foregroundStyle(color(t)), at: CGPoint(x: m.x, y: m.y))
            case let .inside(p, more):
                var g = c
                g.clip(to: trace(p, close: true))
                paint(g, more)
            }
        }
    }
}

// MARK: Vorher einstellen

/// Einstellungen zu „Raus aus dem Bett“: den Reiniger vorher einmal scannen
struct ScanSetup: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    @State private var open = false

    var body: some View {
        let known = store.data.settings.wake?.code != nil
        let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 14))
        return row {
            VStack(alignment: .leading, spacing: 2) {
                Text("Reiniger").font(.body.weight(.semibold))
                Text(known ? "Gemerkt. Morgens zählt nur dieser." : "Noch keiner gemerkt. Der erste, den du morgens zuhause scannst, zählt.").font(.subheadline).foregroundStyle(Ink.soft)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button { open = true } label: { GlassLabel(text: known ? "Neu scannen" : "Jetzt scannen", icon: "barcode.viewfinder").fixedSize() }.buttonStyle(.plain)
        }
        .sheet(isPresented: $open) { ScanSheet() }
        .onAppear { if Demo.value("-scan") == "sheet" { open = true } }
    }
}

/// Dieselbe Kamera, nur in Ruhe am Abend
private struct ScanSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var scan = ScanModel(.code(nil))

    var body: some View {
        let w = scan.words(setup: true)
        NavigationStack {
            VStack(spacing: 0) {
                ScanBox(scan: scan, words: [w.title, w.note].compactMap { $0 }.joined(separator: ". ")).padding(.top, 6).padding(.bottom, 18)
                StepWords(title: w.title, note: w.note)
                if scan.now.trouble == .denied { ScanAllow().padding(.top, 4) }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .navigationTitle("Reiniger")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
        }
        .task(id: phase == .active) { if phase == .active { scan.begin() } else { scan.end() } }
        .onDisappear { scan.end() }
        .task(id: scan.now.hit) {
            guard let code = scan.now.hit?.code else { return }
            store.update { $0.settings.wake?.code = code }
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { dismiss() }
        }
    }
}
