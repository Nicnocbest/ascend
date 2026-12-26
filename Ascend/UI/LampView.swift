import SwiftUI

/// WiZ-Lampen verbinden, die mit dem Wecker angehen
struct LampView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL
    /// Seit wann gesucht wird. Findet sich nichts, kommen nach einer Weile die Tipps.
    @State private var since = Date()
    @State private var help = false
    @State private var busy = false
    private let lamp = LampService.shared

    private var chosen: [Bulb] { store.data.settings.lamps ?? [] }
    /// Die gewählten stehen auch da, wenn sie gerade nicht antworten
    private var all: [Bulb] { chosen + lamp.nearby.filter { l in !chosen.contains { $0.mac == l.mac } } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Ascend macht deine WiZ-Lampe selbst an, direkt über dein WLAN. Der Wecker gibt erst Ruhe, wenn sie leuchtet.")
                    .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                Section_(title: "In deinem WLAN").padding(.top, 28).padding(.bottom, 4)
                Hairline()
                ForEach(Array(all.enumerated()), id: \.element.id) { i, l in
                    row(l, i)
                    Hairline()
                }
                if all.isEmpty || lamp.searching && chosen.isEmpty { seeking }
                if lamp.state == .locked, !chosen.isEmpty { note("Sie lässt Ascend nicht ran", "Öffne die WiZ-App, oben rechts Einstellungen, dann Sicherheit. Schalte dort „Allow local“ und „Allow all controls“ ein. Steht beides schon an, schalte es einmal um und wieder zurück.") }
                if !chosen.isEmpty {
                    Section_(title: "Morgens").padding(.top, 34).padding(.bottom, 4)
                    Hairline()
                    Toggle(isOn: Binding(get: { store.data.settings.wake?.dawn != false }, set: { on in store.update { d in
                        var w = d.settings.wake ?? Wake(work: false)
                        w.dawn = on ? nil : false
                        d.settings.wake = w
                    } })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Sonnenaufgang").font(.body.weight(.semibold))
                            Text("\(Int(LampDawn.minutes)) Minuten vorher wird sie langsam hell").font(.subheadline).foregroundStyle(Ink.soft)
                        }
                    }
                    .frame(minHeight: 76)
                    Hairline()
                    Button(busy ? "Einen Moment" : lamp.state == .on ? "Lampe ausschalten" : "Lampe einschalten") { Task { busy = true; await lamp.test(); busy = false } }
                        .buttonStyle(SolidButton(quiet: true)).disabled(busy).padding(.top, 26)
                    if lamp.state == .silent { note("Sie antwortet gerade nicht", "Ist der Lichtschalter an und das iPhone im selben WLAN?") }
                    Text("Der Sonnenaufgang klappt, solange Ascend im Hintergrund läuft. Wisch es abends nicht weg. Klingeln tut der Wecker auch ohne. Bei Papa bleibt die Lampe außen vor.")
                        .font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 18)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .modifier(DemoScroll())
        .background(.black)
        .navigationTitle("Lampe")
        .navigationBarTitleDisplayMode(.inline)
        .tint(Ink.gain)
        .animation(.snappy, value: all)
        .animation(.snappy, value: help)
        .task { await lamp.search() }
        .task { if !chosen.isEmpty { _ = await lamp.look() } }
        .task { try? await Task.sleep(for: .seconds(9)); if !Task.isCancelled { help = true } }
        .sensoryFeedback(.selection, trigger: chosen)
    }

    private func row(_ l: Bulb, _ i: Int) -> some View {
        let on = chosen.contains { $0.mac == l.mac }
        return Button { lamp.choose(l, !on) } label: {
            HStack(spacing: 14) {
                Image(systemName: l.kind == .plug ? "powerplug" : "lightbulb").font(.system(size: 22)).frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(l.kind == .plug ? "Steckdose \(i + 1)" : "Lampe \(i + 1)").font(.body.weight(.semibold))
                    Text(kind(l)).font(.subheadline).foregroundStyle(Ink.soft)
                }
                Spacer(minLength: 8)
                Tick(done: on)
            }
            .frame(minHeight: 76)
        }
        .buttonStyle(RowButton())
        .accessibilityHint("Leuchtet beim Auswählen kurz auf")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func kind(_ l: Bulb) -> String {
        switch l.kind {
        case .color: return "Farben und Weiß, blinkt beim Antippen"
        case .white: return "Warm bis kalt, blinkt beim Antippen"
        case .dim: return "Hell und dunkel, blinkt beim Antippen"
        case .plug: return "Geht erst mit dem Wecker an"
        }
    }

    @ViewBuilder
    private var seeking: some View {
        HStack(spacing: 12) {
            ProgressView().tint(.white)
            Text("Suche läuft").foregroundStyle(Ink.soft)
        }
        .frame(minHeight: 72)
        if help, all.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                tip("Erlaub Ascend das lokale Netzwerk", "In den iPhone-Einstellungen unter Ascend.")
                tip("Lampe und iPhone im selben WLAN", "Und der Lichtschalter muss an sein.")
                tip("In der WiZ-App freigeben", "Oben rechts Einstellungen, dann Sicherheit: „Allow local“ und „Allow all controls“ an.")
                Button("iPhone-Einstellungen öffnen") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(SolidButton(quiet: true)).padding(.top, 6)
            }
            .padding(.top, 6)
            .transition(.opacity)
        }
    }

    private func tip(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.body.weight(.semibold))
            Text(text).font(.subheadline).foregroundStyle(Ink.soft)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private func note(_ title: String, _ text: String) -> some View { tip(title, text).padding(.top, 18) }
}
