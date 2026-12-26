import SwiftUI

/// Kurz ausprobieren, ob die AirPods dein Nicken verstehen. Die Büste macht alles mit.
struct NodTryView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var stage: BustStage?
    @State private var nodded = false
    @State private var shook = false
    @State private var feels = false
    /// So lange kommt schon nichts an, in Sekunden
    @State private var quiet = 0.0
    private let service = NodService.shared

    private var done: Bool { nodded && shook }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { dismiss() } label: { GlassIcon(name: "xmark", size: 15) }.buttonStyle(.plain).accessibilityLabel("Schließen").padding(.top, 6)
            // Das Licht darf unter dem Kreuz und dem Text auslaufen
            ZStack { if let stage { BustView(stage: stage, look: done ? .good : .idle, limit: nil) } }.padding(.horizontal, -24).frame(minHeight: 180, maxHeight: 400).frame(maxHeight: .infinity).zIndex(-1)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.title.weight(.bold)).accessibilityAddTraits(.isHeader)
                Text(text).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            }
            // Platz für drei Zeilen, damit darunter nichts rutscht
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            VStack(spacing: 0) {
                Hairline()
                task("Nick einmal", nodded)
                Hairline()
                task("Schüttel den Kopf", shook)
                Hairline()
            }
            .opacity(service.denied || !feels && !done ? 0.35 : 1)
            .padding(.top, 14)
            foot.padding(.top, 18).padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
        .background(.black)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .animation(.easeOut(duration: 0.2), value: title)
        .sensoryFeedback(.success, trigger: nodded)
        .sensoryFeedback(.success, trigger: shook)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            let s = stage ?? BustStage()
            stage = s
            service.onPose = { s.pose($0, $1, $2) }
            service.onMove = { hear($0) }
            service.attempt(true)
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            service.attempt(false)
        }
        .task {
            while !Task.isCancelled {
                feels = service.feels
                quiet = feels ? 0 : quiet + 0.3
                try? await Task.sleep(for: .milliseconds(300))
            }
        }
    }

    private func hear(_ m: NodReader.Move) {
        let was = (nodded, shook)
        switch m {
        case .nod: nodded = true
        case .shake: shook = true
        case .nodded: break
        }
        if was != (nodded, shook) { EarTone.shared.done() }
    }

    private var title: String {
        if service.denied { return "Bewegung ist nicht erlaubt" }
        return done ? "Klappt" : feels ? "Probier es aus" : "Setz die AirPods ein"
    }

    private var text: String {
        if service.denied { return "Schalte in den iPhone-Einstellungen unter Ascend „Bewegung & Fitness“ ein." }
        if done { return "Im Training fragt dich die Stimme „Geschafft?“. Nicken trägt den Satz ein, Kopfschütteln zieht eine ab." }
        if feels { return "Der Kopf hier macht alles mit." }
        return quiet > 8 ? "Es klappt mit AirPods ab der 3. Generation, AirPods Pro und AirPods Max. Sie müssen mit diesem iPhone verbunden sein." : "Beide rein, und sie müssen mit diesem iPhone verbunden sein."
    }

    private func task(_ name: String, _ ok: Bool) -> some View {
        HStack {
            Text(name).font(.body.weight(.semibold))
            Spacer()
            Tick(done: ok)
        }
        .frame(minHeight: 58)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(ok ? "Geschafft" : "Offen")
    }

    @ViewBuilder private var foot: some View {
        if service.denied {
            Button("Einstellungen öffnen") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(SolidButton())
        } else if done {
            Button("Fertig") { dismiss() }.buttonStyle(SolidButton())
        } else {
            Button("Später") { dismiss() }.buttonStyle(SolidButton(quiet: true))
        }
    }
}
