import SwiftUI

/// Zwei kurze Messungen, von einer Stimme im Ohr geführt. So musst du dabei nicht aufs iPhone schauen.
struct PostureFitView: View {
    private enum Step: Equatable { case ready, straight, slump, done, nothing }

    let stage: BustStage
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var step = Step.ready
    @State private var measuring = false
    @State private var feels = false
    /// So lange kommt schon nichts an, in Sekunden
    @State private var quiet = 0.0
    @State private var job: Task<Void, Never>?
    private let service = PostureService.shared
    /// Im Simulator geht es schneller
    private static let pace = Demo.isOn ? 0.4 : 1
    private static let listen = 5.0 * pace, hold = 2.5 * pace

    private var look: BustStage.Look { step == .slump ? .bent : step == .done || step == .straight && measuring ? .good : .idle }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { dismiss() } label: { GlassIcon(name: "xmark", size: 15) }.buttonStyle(.plain).accessibilityLabel("Schließen").padding(.top, 6)
            // Das Licht darf unter dem Kreuz und dem Text auslaufen
            BustView(stage: stage, look: look, limit: nil).padding(.horizontal, -24).frame(minHeight: 180, maxHeight: 400).frame(maxHeight: .infinity).zIndex(-1)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.title.weight(.bold)).accessibilityAddTraits(.isHeader)
                Text(text).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
            .animation(.easeOut(duration: 0.2), value: step)
            foot.frame(minHeight: 56).padding(.top, 14).padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
        .background(.black)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .sensoryFeedback(.success, trigger: step) { _, n in n == .done }
        .onAppear {
            // Du schaust dabei nicht aufs iPhone, sperren darf es sich trotzdem nicht
            UIApplication.shared.isIdleTimerDisabled = true
            service.onPose = { stage.pose($0, $1, $2) }
            service.beginFit()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            job?.cancel()
            service.endFit()
        }
        .task {
            while !Task.isCancelled {
                feels = service.feels()
                quiet = feels ? 0 : quiet + 0.3
                try? await Task.sleep(for: .milliseconds(300))
            }
        }
    }

    private var title: String {
        switch step {
        case .ready: return service.denied ? "Bewegung ist nicht erlaubt" : feels ? "AirPods sind da" : "Setz die AirPods ein"
        case .straight: return "Sitz gerade"
        case .slump: return "Jetzt krumm"
        case .done: return "Fertig"
        case .nothing: return "Das hat nicht geklappt"
        }
    }

    private var text: String {
        switch step {
        case .ready:
            if service.denied { return "Schalte in den iPhone-Einstellungen unter Ascend „Bewegung & Fitness“ ein." }
            return feels ? "Eine Stimme sagt dir gleich, wie du sitzen sollst. Leg das iPhone weg und schau geradeaus." : "Beide rein, und sie müssen mit diesem iPhone verbunden sein, nicht mit dem PC." + (quiet > 12 ? " Es klappt mit AirPods ab der 3. Generation, AirPods Pro und AirPods Max." : "")
        case .straight: return measuring ? "Bleib so." : "Kopf hoch, Schultern zurück, Blick geradeaus."
        case .slump: return measuring ? "Bleib so." : "Sitz so, wie du sonst am Schreibtisch zusammensackst."
        case .done:
            let limit = Int(service.limit.rounded())
            guard let f = store.data.fit, f.own else { return "Gerade und krumm lagen fast gleich. Gewarnt wirst du deshalb ab \(limit)°. Genauer wird es, wenn du nochmal misst." }
            return "Krumm geht dein Kopf \(Int(f.bent.rounded()))° nach vorn. Ab \(limit)° wirst du gewarnt."
        case .nothing: return "Von den AirPods kam nichts an. Steck beide ein und versuch es nochmal."
        }
    }

    @ViewBuilder private var foot: some View {
        switch step {
        case .ready where service.denied:
            Button("Einstellungen öffnen") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(SolidButton())
        case .ready, .nothing:
            Button("Los") { go() }.buttonStyle(SolidButton()).disabled(!feels)
        case .straight, .slump:
            GeometryReader { g in
                Capsule().fill(Color.white.opacity(0.24))
                Capsule().fill(.white).frame(width: measuring ? g.size.width : 0).animation(measuring ? .linear(duration: Self.hold) : nil, value: measuring)
            }
            .frame(height: 4)
            .accessibilityHidden(true)
        case .done:
            HStack(spacing: 10) {
                Button("Nochmal") { go() }.buttonStyle(SolidButton(quiet: true))
                Button(service.active ? "Fertig" : "Starten") {
                    dismiss()
                    if !service.active { service.start() }
                }
                .buttonStyle(SolidButton())
            }
        }
    }

    private func go() {
        job?.cancel()
        UIApplication.shared.isIdleTimerDisabled = true
        job = Task {
            service.refit()
            service.slump = false
            guard let a = await measure(.straight, "Setz dich gerade hin und schau geradeaus.") else { return }
            service.assume(a)
            service.slump = true
            guard let b = await measure(.slump, "Gut. Und jetzt sitz so krumm wie sonst.") else { return }
            service.slump = false
            service.finishFit(a, b)
            service.tone.say("Fertig. Du kannst dich wieder aufrichten.")
            step = .done
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    /// Erst zuhören und hinsetzen, dann zweieinhalb Sekunden messen
    private func measure(_ s: Step, _ words: String) async -> Vec? {
        step = s
        measuring = false
        service.tone.say(words)
        try? await Task.sleep(for: .seconds(Self.listen))
        guard !Task.isCancelled else { return nil }
        service.collect()
        measuring = true
        try? await Task.sleep(for: .seconds(Self.hold))
        guard !Task.isCancelled else { return nil }
        let v = service.collected()
        measuring = false
        if v == nil { step = .nothing } else {
            service.tone.done()
            try? await Task.sleep(for: .seconds(0.6))
        }
        return Task.isCancelled ? nil : v
    }
}
