import SwiftUI

/// Dein Kopf aus Lichtpunkten, und wie er sich von Monat zu Monat verändert. Bringt ihre eigene Navigation mit.
struct HeadView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var model = HoloModel()
    /// Die Scans, die gerade zu sehen sind, von früher bis heute
    @State private var scans: [HeadScan]?
    /// Wo der Regler steht. 0 ist der erste Scan, 1 der zweite
    @State private var at = 0.0
    /// Irgendwo sind es mehr als zwei Millimeter
    @State private var moved = false
    @State private var film: Task<Void, Never>?
    @State private var scanning = false
    @State private var asking = false

    private var end: Double { Double(max(0, (scans?.count ?? 0) - 1)) }
    private var near: HeadScan? { scans.flatMap { $0.isEmpty ? nil : $0[min($0.count - 1, max(0, Int(at.rounded())))] } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    head
                    VStack(alignment: .leading, spacing: 0) {
                        if let scans { if scans.isEmpty { empty } else { filled(scans) } }
                    }
                    .padding(.horizontal, 24)
                }
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .modifier(DemoScroll())
            .background(.black)
            .navigationTitle("Hologramm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let n = near {
                    ToolbarItem(placement: .topBarLeading) {
                        Menu { Button("Scan vom \(n.day.dayMonth) löschen", systemImage: "trash", role: .destructive) { asking = true } } label: { Image(systemName: "ellipsis") }
                            .accessibilityLabel("Mehr")
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } }
            }
        }
        .fullScreenCover(isPresented: $scanning) { HeadScanView() }
        .confirmationDialog("Scan löschen", isPresented: $asking, titleVisibility: .visible, presenting: near) { n in
            Button("Löschen", role: .destructive) { store.remove(n) }
            Button("Abbrechen", role: .cancel) {}
        } message: { n in
            Text("Der Scan vom \(n.day.full) ist dann weg.")
        }
        .task(id: store.data.heads) { await load() }
        .task { if Demo.value("-scan") != nil { try? await Task.sleep(for: .seconds(1)); scanning = true } }
        .onAppear { PostureService.shared.onPose = { [model] front, _, gaze in model.follow(front, gaze) } }
        .onDisappear {
            film?.cancel()
            PostureService.shared.onPose = nil
        }
    }

    private var head: some View {
        Hologram(model: model, live: !scanning)
            .frame(height: 440)
            .contentShape(.rect)
            .gesture(SidePan(changed: { model.drag($0) }, ended: { model.drop() }))
            .gesture(HoloPinch(changed: { model.pinch($0) }, ended: { model.pinched() }))
            .accessibilityElement()
            .accessibilityAddTraits(.isImage)
            .accessibilityLabel(near.map { "Dein Kopf aus Lichtpunkten, Scan vom \($0.day.full)" } ?? "Ein Kopf aus Lichtpunkten")
    }

    // MARK: Ohne Scan

    private var empty: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Dein Kopf aus Licht").font(.title2.weight(.bold)).accessibilityAddTraits(.isHeader)
            Text("Die Face-ID-Kamera tastet deinen Kopf ab, und Ascend baut ihn aus Lichtpunkten nach. Mit einem Scan im Monat siehst du von allen Seiten, was sich verändert.")
                .foregroundStyle(Ink.soft).padding(.top, 8)
            Text("Dauert eine knappe Minute. Es entsteht kein Foto, nur die Form, und die bleibt auf dem iPhone.")
                .foregroundStyle(Ink.soft).padding(.top, 10)
            Button("Kopf scannen") { scanning = true }.buttonStyle(SolidButton()).padding(.top, 22)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Mit Scans

    @ViewBuilder private func filled(_ scans: [HeadScan]) -> some View {
        let n = scans.count, day = near?.day ?? store.today
        VStack(alignment: .leading, spacing: 1) {
            Text(day.full).font(.tall(46)).lineLimit(1).minimumScaleFactor(0.7)
            Text(n > 1 ? "Scan \(Int(at.rounded()) + 1) von \(n)" : "Dein erster Scan").font(.subheadline).monospacedDigit().foregroundStyle(Ink.soft)
        }
        .accessibilityElement(children: .combine)
        if n > 1 {
            let k = max(4, 60 / (n - 1))
            RulerSlider(value: at / end, ticks: k * (n - 1), every: k, name: "Zeitpunkt", said: day.full) { t in
                film?.cancel()
                (at, model.at) = (t * end, Float(t * end))
            }
            .sensoryFeedback(.selection, trigger: near?.id)
            .padding(.top, 14)
        }
        Text(note(scans)).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
        let next = HeadPlan.next(store.data) ?? store.today, due = next <= store.today
        // Die ersten Scans gingen nur von vorn. Den Hinterkopf kannst du jederzeit nachholen.
        let half = scans.last?.back != true
        Button(due ? "Neuer Scan" : half ? "Auch von hinten scannen" : "Nächster Scan am \(next.dayMonth)") { scanning = true }.buttonStyle(SolidButton(quiet: !due && !half)).padding(.top, 20)
    }

    private func note(_ scans: [HeadScan]) -> String {
        guard scans.count > 1 else { return "In einem Monat siehst du von allen Seiten, was sich verändert hat. Zieh ihn herum, mit zwei Fingern kommst du näher ran." }
        let since = "Seit dem \(scans[0].day.dayMonth)"
        let what = moved ? "Was leuchtet, ist seit dem \(scans[0].day.dayMonth) mehr als 2 Millimeter anders." : "\(since) ist nichts mehr als 2 Millimeter anders."
        return what + " Darunter ist es Messrauschen, und auch Haare und Mimik zählen mit."
    }

    private func load() async {
        let list = HeadPlan.sorted(store.data), first = scans == nil
        // Text und Knöpfe warten nicht auf die Punkte
        if first { (scans, at) = (list, calm || Demo.isOn ? Double(max(0, list.count - 1)) : 0) }
        let (look, known, far) = await Task.detached(priority: .userInitiated) { () -> (HoloModel.Look, [HeadScan], Bool) in
            let all = list.compactMap { s in HeadVault.map(s.file).map { (scan: s, map: $0) } }
            let look = HoloModel.Look(all.isEmpty ? [HeadVault.neutral] : all.map(\.map))
            // Ein paar Punkte über der Grenze sind noch keine Veränderung
            return (look, all.map(\.scan), (look.change.last ?? []).filter { $0 > 0.2 }.count > 60)
        }.value
        guard !Task.isCancelled else { return }
        film?.cancel()
        (model.look, model.bright, scans, moved) = (look, known.isEmpty ? 1.5 : 1, known, far)
        model.turns = !calm && !Demo.isOn
        if first { model.stand(Demo.value("-face").flatMap(Float.init) ?? 24, 4) }
        play(first)
    }

    /// Beim Öffnen einmal von früher bis heute
    private func play(_ first: Bool) {
        let end = end, stop = Demo.value("-at").flatMap(Double.init)
        (at, model.at) = (stop ?? end, Float(stop ?? end))
        guard first, !calm, !Demo.isOn else { return }
        model.sweep(1.9)
        guard end > 0 else { return }
        (at, model.at) = (0, 0)
        film = Task {
            try? await Task.sleep(for: .seconds(1.6))
            for i in 0...75 {
                guard !Task.isCancelled else { return }
                let u = Double(i) / 75, s = u * u * (3 - 2 * u)
                (at, model.at) = (end * s, Float(end * s))
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
    }
}

/// Auf Journey: der Kopf klein, und wann er wieder dran ist
struct HoloCard: View {
    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var model = HoloModel()
    @State private var way = Way.shared
    /// Steht im Bild. Sonst wird nichts gezeichnet.
    @State private var seen = false
    @State private var open = false
    @State private var scanning = false

    var body: some View {
        let last = HeadPlan.sorted(store.data).last, next = HeadPlan.next(store.data), due = HeadPlan.due(store.data, store.today)
        VStack(alignment: .leading, spacing: 0) {
            Section_(title: "Hologramm")
            Button { way.open = .head } label: {
                Hologram(model: model, live: seen && open && !scanning && way.open == nil, rate: 30)
                    .frame(maxWidth: .infinity).frame(height: 292).contentShape(.rect)
            }
            .buttonStyle(RowButton())
            .accessibilityLabel(last == nil ? "Hologramm" : "Dein Hologramm")
            Text(words(last)).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            let half = last?.back != true
            Button(last == nil ? "Kopf scannen" : due ? "Neuer Scan" : half ? "Auch von hinten scannen" : "Nächster Scan am \((next ?? store.today).dayMonth)") {
                if due || half { scanning = true } else { way.open = .head }
            }
            .buttonStyle(SolidButton(quiet: !due && !half)).padding(.top, 18)
        }
        .onScrollVisibilityChange(threshold: 0.08) { seen = $0 }
        .onAppear { open = true }
        .onDisappear { open = false }
        .task(id: store.data.heads) { await load(last) }
        .fullScreenCover(isPresented: $scanning) { HeadScanView() }
    }

    private func words(_ last: HeadScan?) -> String {
        guard let last else { return "Die Face-ID-Kamera tastet deinen Kopf ab, und Ascend baut ihn aus Lichtpunkten nach. Mit einem Scan im Monat siehst du von allen Seiten, was sich verändert." }
        return last.day == store.today ? "Dein Kopf, heute gescannt." : "Dein Kopf am \(last.day.dayMonth)."
    }

    private func load(_ last: HeadScan?) async {
        let look = await Task.detached(priority: .utility) { HoloModel.Look([last.flatMap { HeadVault.map($0.file) } ?? HeadVault.neutral], every: 2, gap: 3) }.value
        guard !Task.isCancelled else { return }
        (model.look, model.bright) = (look, last == nil ? 1.5 : 1)
        model.turns = !calm && !Demo.isOn
        if calm || Demo.isOn { model.stand(28, 4) }
    }
}
