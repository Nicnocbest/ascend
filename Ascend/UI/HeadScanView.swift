import SwiftUI
import UIKit

/// Der Scan: Aus deinem Gesicht werden Lichtpunkte, und der Kopf dreht sich mit wie im Spiegel.
struct HeadScanView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var scanner: HeadScanner?
    @State private var voice = Voice()
    /// Der fertige Kopf steht da
    @State private var shown = false
    @State private var round = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let s = scanner { page(s) }
        }
        .task(id: round) { await start() }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear {
            scanner?.end()
            voice.close(now: !shown)
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private func start() async {
        // Verglichen wird immer mit dem ersten, deshalb wird der neue genau darauf gelegt
        let first = HeadPlan.sorted(store.data).first { $0.day != store.today }?.file
        let before = await Task.detached(priority: .userInitiated) { first.flatMap(HeadVault.map) }.value
        guard !Task.isCancelled else { return }
        scanner?.end()
        let s = HeadScanner(before: before, voice: voice)
        scanner = s
        withAnimation(.snappy) { shown = false }
        await s.begin()
    }

    private func page(_ s: HeadScanner) -> some View {
        VStack(spacing: 0) {
            Button { dismiss() } label: { GlassIcon(name: "xmark", size: 15) }
                .buttonStyle(.plain).accessibilityLabel(shown ? "Schließen" : "Abbrechen")
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            stage(s)
            Spacer(minLength: 0)
            words(s)
            buttons(s).padding(.top, 20)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        // Hinter dem Kopf liegt die Hand leicht auf dem Display
        .allowsHitTesting(!s.aside)
        .animation(.snappy(duration: 0.3), value: s.enough)
        .onChange(of: s.result != nil) { _, there in if there { Task { await show(s) } } }
        .sensoryFeedback(.impact(weight: .medium), trigger: s.step) { a, b in b.rawValue > a.rawValue && b != .done }
        .sensoryFeedback(.success, trigger: shown) { _, now in now }
    }

    /// Der Kopf und der Ring darum
    private func stage(_ s: HeadScanner) -> some View {
        ZStack {
            Hologram(model: s.model)
                .contentShape(.rect)
                .gesture(SidePan(changed: { if shown { s.model.drag($0) } }, ended: { s.model.drop() }))
            ScanRing(ticks: ticks(s))
                .frame(width: 344, height: 344)
                .scaleEffect(shown ? 1.2 : 1)
                .opacity(shown || s.trouble != nil ? 0 : 1)
                .allowsHitTesting(false)
        }
        .frame(minHeight: 360, maxHeight: 452)
        .padding(.horizontal, -24)
        .accessibilityHidden(true)
        .sensoryFeedback(.impact(weight: .medium), trigger: s.round?.step) { a, b in b != nil && a != b }
        // Hinter dem Kopf siehst du das Display nicht. Jedes neue Stück tickt deshalb in der Hand.
        .sensoryFeedback(.impact(weight: .light), trigger: s.pieces) { a, b in b > a }
    }

    private func ticks(_ s: HeadScanner) -> [ScanTick] {
        guard let r = s.round else { return ScanTick.all(s.part, s.step) }
        return ScanTick.round(s.cover, at: r.angle, sign: s.turn)
    }

    /// Aus dem Gescannten wird der ganze Kopf. Hinter der Linie erscheint, was die Kamera nicht sehen konnte.
    private func show(_ s: HeadScanner) async {
        guard let map = s.result else { return }
        let look = await Task.detached(priority: .userInitiated) { HoloModel.Look([map]) }.value
        let m = s.model
        // Ab hier steht er da, wie andere dich sehen
        (m.look, m.mirror, m.zoom) = (look, false, 1.46)
        m.unwind()
        m.aim(Demo.isOn ? 24 : 0, -4, 0)
        if !calm { m.sweep(2.6, reveal: true) }
        _ = store.add(map)
        withAnimation(.smooth(duration: 0.9)) { shown = true }
        // Erst die Linie, dann dreht er sich
        try? await Task.sleep(for: .seconds(calm ? 0.5 : 2.4))
        m.turns = !calm && !Demo.isOn
        m.free()
    }

    // MARK: Worte und Knöpfe

    private func words(_ s: HeadScanner) -> some View {
        let w = said(s)
        return VStack(spacing: 8) {
            Text(w.big).font(.system(size: 32, weight: .bold)).minimumScaleFactor(0.7).lineLimit(2)
                .contentTransition(.opacity).accessibilityAddTraits(.isHeader)
            Text(w.small).font(.body).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .top)
        .animation(.snappy(duration: 0.25), value: w.big)
    }

    private func said(_ s: HeadScanner) -> (big: String, small: String) {
        switch s.trouble {
        case .denied: return ("Die Kamera ist gesperrt", "Erlaub sie Ascend in den Einstellungen, dann geht es los.")
        case .broken: return ("Die Kamera ist gerade nicht frei", "Schließ andere Apps mit Kamera und versuch es nochmal.")
        case .unfit: return ("Hier geht es leider nicht", "Dafür braucht es ein iPhone mit Face ID.")
        case .thin: return ("Das war zu wenig", "Geh etwas näher ran und dreh den Kopf langsamer.")
        case nil: break
        }
        if shown {
            if let m = s.result, m.behind < 0.35 { return ("Das bist du", "Hinten hat die Kamera zu wenig gesehen, da hat Ascend Haare ergänzt.") }
            return ("Das bist du", HeadPlan.sorted(store.data).count > 1 ? "Auf der Seite siehst du, was sich verändert hat." : "Rundherum gescannt. In einem Monat siehst du, was sich verändert hat.")
        }
        switch s.snag {
        case .face: return s.step == .look ? ("Kein Gesicht zu sehen", "Halt das iPhone auf Augenhöhe, etwa 30 Zentimeter weg.") : ("Etwas zurückdrehen", "Die Kamera sieht dein Gesicht gerade nicht.")
        case .near: return ("Etwas weiter weg", "Etwa 30 Zentimeter sind gut.")
        case .far: return ("Etwas näher ran", "Etwa 30 Zentimeter sind gut.")
        case .fast: return ("Langsamer", "Sonst verwischt es.")
        case .mouth: return ("Mund zu", "Und möglichst nicht reden.")
        case .lost: return ("Ein Stück zurück", "Dahin, wo es zuletzt ging, und dann langsamer weiter.")
        case .none: break
        }
        if s.step != .done, let r = s.round {
            switch r.step {
            case .hold: return ("Jetzt noch hinten", "Halt den Kopf still und das iPhone gerade vors Gesicht.")
            case .first: return ("Langsam nach hinten", "Führ das iPhone an der Seite vorbei hinter den Kopf. Das Display zeigt immer zu dir.")
            case .second: return ("Jetzt die andere Seite", "Zurück nach vorn, dann mit der anderen Hand nach hinten.")
            case .done: break
            }
        }
        switch s.step {
        case .look: return ("Schau geradeaus", "Halt das iPhone auf Augenhöhe, etwa 30 Zentimeter weg. Brille und Mütze ab.")
        case .first: return ("Langsam nach links", "Nur der Kopf dreht sich, das iPhone bleibt still.")
        case .second: return ("Langsam nach rechts", "So weit, wie es bequem geht.")
        case .down: return ("Langsam nach unten", "Der Blick bleibt beim iPhone.")
        case .up: return ("Langsam nach oben", "Gleich ist es geschafft.")
        case .done: return ("Einen Moment", "Ascend setzt alles zusammen.")
        }
    }

    @ViewBuilder private func buttons(_ s: HeadScanner) -> some View {
        VStack(spacing: 4) {
            if shown {
                Button("Fertig") { dismiss() }.buttonStyle(SolidButton())
                quiet("Nochmal scannen") { round += 1 }
            } else if s.trouble == .denied {
                Button("Einstellungen öffnen") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(SolidButton())
                quiet("Nochmal versuchen") { round += 1 }
            } else if s.trouble == .broken || s.trouble == .thin {
                Button("Nochmal versuchen") { round += 1 }.buttonStyle(SolidButton())
            } else if s.enough {
                quiet(s.round != nil && s.pieces < 8 ? "Ohne Hinterkopf fertig" : "Reicht so") { s.enoughNow() }.transition(.opacity)
            }
        }
        .frame(minHeight: 108, alignment: .bottom)
    }

    private func quiet(_ name: String, _ run: @escaping () -> Void) -> some View {
        Button(name, action: run).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.soft).frame(maxWidth: .infinity, minHeight: 48).buttonStyle(RowButton())
    }
}

/// Striche rundherum wie beim Einrichten von Face ID. Sie leuchten auf der Seite, zu der der Kopf schon geschaut hat, und danach da, wo das iPhone schon war.
private struct ScanRing: View {
    var ticks: [ScanTick]

    var body: some View {
        Canvas { c, size in
            let r = Double(min(size.width, size.height)) / 2 - 2, x = Double(size.width) / 2, y = Double(size.height) / 2
            for t in ticks {
                let s = sin(t.angle), k = -cos(t.angle)
                let p = Path { p in
                    p.move(to: CGPoint(x: x + s * r, y: y + k * r))
                    p.addLine(to: CGPoint(x: x + s * (r - t.long), y: y + k * (r - t.long)))
                }
                c.stroke(p, with: .color(.white.opacity(t.light)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}
