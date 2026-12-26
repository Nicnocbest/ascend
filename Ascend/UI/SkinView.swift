import SwiftUI

extension AppStore {
    /// Was gestern war, an- oder ausschalten
    func toggle(_ h: SkinHabit) {
        update { SkinPage.toggle(h, on: self.today - 1, in: &$0) }
        Notifier.schedule(data)
    }
}

// MARK: Startseite

/// „Haut“ auf Home: was auf dem Foto von ganz nah zu sehen war
struct SkinRow: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button { Way.shared.open = .skin } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Haut").font(.body.weight(.semibold))
                    Text(SkinPage.line(store.data, store.today)).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(type.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.85)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 12)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
            }
            .frame(minHeight: 72)
        }
        .buttonStyle(RowButton())
    }
}

// MARK: Seite

/// Dein Foto von ganz nah, was darauf auffällt und was du heute machen kannst
struct SkinView: View {
    private enum Page: Hashable { case contour, science }

    /// Was die Kamera gleich aufnimmt. Steht beim Öffnen fest, denn mit jedem Foto fehlt eins weniger.
    private struct Shoot: Identifiable { var id = UUID(); var first: [Angle] }

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var pages: [Page] = []
    /// Unter „Verlauf“ angetippt. nil heißt: das neueste
    @State private var picked: Day?
    @State private var camera: Shoot?
    /// Soll gelöscht werden, wartet auf dein Ja
    @State private var doomed: SkinEntry?
    /// Zwei Finger liegen auf dem Foto, dann rollt die Seite nicht mit
    @State private var held = false
    /// Was die Säulen zeigen. nil heißt: was gerade wichtiger ist
    @State private var chart: SkinPage.Chart?

    private var today: Day { store.today }
    private var shown: SkinEntry? { picked.flatMap { SkinTrend.on(store.data, $0) } ?? SkinTrend.entries(store.data).last }
    private var fresh: Bool { SkinTrend.on(store.data, today) != nil }

    var body: some View {
        NavigationStack(path: $pages) {
            page
                .navigationTitle("Haut")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
                .navigationDestination(for: Page.self) { p in
                    switch p {
                    case .contour: ContourView()
                    case .science: ScienceView(groups: [.skin])
                    }
                }
        }
        .fullScreenCover(item: $camera) { FaceCaptureView(skin: $0.first) }
        .alert("Foto löschen?", isPresented: Binding(get: { doomed != nil }, set: { if !$0 { doomed = nil } }), presenting: doomed) { s in
            Button("Löschen", role: .destructive) { withAnimation(.snappy) { drop(s) } }
            Button("Abbrechen", role: .cancel) {}
        } message: { s in
            Text("Das Foto \(s.day == today ? "von heute" : "vom \(s.day.dayMonth)") ist dann weg, und was darauf gezählt wurde auch.")
        }
        // Ein neues Foto ist da: Dann soll es auch oben stehen
        .onChange(of: SkinTrend.on(store.data, today)?.id) { picked = nil }
        .sensoryFeedback(.selection, trigger: picked)
    }

    private var page: some View {
        ScrollViewReader { way in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let shown { full(shown, way) } else { SkinStart(shoot: shoot) }
                    yesterday.padding(.top, 38)
                    more.padding(.top, 34)
                    Text("Die App zählt, was sie auf dem Foto sieht, und kann sich irren. Tut etwas weh, brennt oder schuppt es, geh zum Hautarzt.")
                        .font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 18)
                    if let shown { quiet(shown) }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 36)
            }
            .scrollIndicators(.hidden)
            .scrollDisabled(held)
            .modifier(DemoScroll())
            .background(.black)
        }
    }

    @ViewBuilder private func full(_ s: SkinEntry, _ way: ScrollViewProxy) -> some View {
        SkinPhoto(entry: s, name: Story.name(s.day, today), held: $held).padding(.top, 6)
        if !fresh { Button("Foto von heute machen", action: shoot).buttonStyle(SolidButton()).padding(.top, 14) }
        SkinNumbers(scan: s.scan).padding(.top, 18)
        history(s, way).padding(.top, 30).id(Self.bars)
        plan
        tips
        redness(s).padding(.top, 36)
    }

    // MARK: Aufnehmen und löschen

    /// Fehlt heute auch das Foto von vorne, kommt das zuerst
    private func shoot() { camera = Shoot(first: store.data.hasFace(on: today) ? [] : Story.missing(store.data, today)) }

    private func drop(_ s: SkinEntry) {
        picked = nil
        store.remove(s)
    }

    private func quiet(_ s: SkinEntry) -> some View {
        // Mit großer Schrift untereinander
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                if fresh { again }
                Spacer(minLength: 0)
                delete(s)
            }
            VStack(alignment: .leading, spacing: 0) {
                if fresh { again }
                delete(s)
            }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Ink.soft)
        .buttonStyle(RowButton())
        .padding(.top, 10)
    }

    private var again: some View { Button { camera = Shoot(first: []) } label: { Text("Nochmal aufnehmen").frame(minHeight: 44).contentShape(.rect) } }

    private func delete(_ s: SkinEntry) -> some View { Button { doomed = s } label: { Text("Dieses Foto löschen").frame(minHeight: 44).contentShape(.rect) } }

    // MARK: Rötung

    private func redness(_ s: SkinEntry) -> some View {
        let known = s.scan.even, c = known ? SkinPage.red(store.data, until: s.day) : nil, better = c.map { $0.sure && $0.value < 0 } ?? false
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Section_(title: "Rötung")
                if let c { Text(Num.change(c.value)).font(.tall(34)).foregroundStyle(better ? Ink.gain : .white).lineLimit(1).fixedSize().contentTransition(.numericText()) }
            }
            .frame(minHeight: 40)
            .accessibilityElement(children: .combine)
            if known {
                Ruler(value: SkinPage.mark(s.scan.red), color: better ? Ink.gain : .white).padding(.top, 4)
                HStack {
                    Text("ruhig")
                    Spacer()
                    Text("sehr rot")
                }
                .font(.footnote).foregroundStyle(Ink.soft).padding(.top, 6).accessibilityHidden(true)
            }
            Text(SkinPage.verdict(s.scan, c)).fixedSize(horizontal: false, vertical: true).padding(.top, known ? 12 : 2)
            if known, c == nil { Text("Ab dem vierten Foto siehst du, ob es weniger wird.").font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 4) }
        }
        .animation(.snappy, value: s.id)
    }

    // MARK: Verlauf

    private static let bars = "bars"

    private func history(_ s: SkinEntry, _ way: ScrollViewProxy) -> some View {
        let many = SkinPlan(store.data, today) != nil, chart = chart ?? (many ? .clogged : .pimple)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Section_(title: many ? "Verlauf" : "Pickel")
                Text("letzte 14 Tage").font(.subheadline).foregroundStyle(Ink.soft).lineLimit(1).fixedSize()
            }
            .accessibilityElement(children: .combine)
            if many { Segments(options: SkinPage.Chart.allCases, selected: chart, name: { $0.label }) { self.chart = $0 }.padding(.top, 12) }
            SkinBars(bars: SkinPage.bars(store.data, today, chart), kind: chart == .pimple ? .pimple : .pore, picked: s.day, today: today) { d in
                picked = d == today ? nil : d
                // So weit hoch, dass darüber das Foto zu sehen ist und die Säulen noch unter dem Finger liegen
                withAnimation(calm ? nil : .smooth(duration: 0.4)) { way.scrollTo(Self.bars, anchor: .bottom) }
            }
            .padding(.top, 12)
            Text(SkinPage.usual(store.data, s.day, chart)).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
        }
    }

    // MARK: Gegen Mitesser

    @ViewBuilder private var plan: some View {
        if let p = SkinPlan(store.data, today) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Section_(title: "Gegen Mitesser")
                    Text(p.when).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(1).fixedSize()
                }
                .accessibilityElement(children: .combine)
                HStack(spacing: 5) {
                    ForEach(1...SkinPlan.weeks, id: \.self) { w in Capsule().fill(.white.opacity(w <= p.week ? 1 : 0.2)).frame(height: 4) }
                }
                .padding(.top, 12)
                .accessibilityHidden(true)
                Text(p.status).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
                Hairline().padding(.top, 16)
                ForEach(p.steps) { s in
                    tip(s.title, s.text)
                    Hairline()
                }
            }
            .padding(.top, 36)
        }
    }

    private func tip(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.body.weight(.semibold))
            Text(text).font(.subheadline).foregroundStyle(Ink.soft)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }

    // MARK: Heute

    @ViewBuilder private var tips: some View {
        let list = SkinTips.today(store.data, today)
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Section_(title: "Heute").padding(.bottom, 8)
                Hairline()
                ForEach(list) { t in
                    tip(t.title, t.text)
                    Hairline()
                }
            }
            .padding(.top, 36)
        }
    }

    // MARK: Gestern

    private var yesterday: some View {
        let on = store.data.checks[(today - 1).iso]?.habits ?? []
        return VStack(alignment: .leading, spacing: 0) {
            Section_(title: "Was war gestern?")
            Text("Tipp an, was stimmt. So merkt Ascend mit der Zeit, worauf deine Haut reagiert.").font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 3)
            VStack(spacing: 8) {
                HStack(spacing: 8) { habit(.sweet, on); habit(.salty, on) }
                HStack(spacing: 8) { habit(.new, on); habit(.picked, on) }
            }
            .padding(.top, 14)
            if let p = SkinTips.pattern(store.data, today) { Text(p).fixedSize(horizontal: false, vertical: true).padding(.top, 14) }
        }
        .sensoryFeedback(.selection, trigger: on)
    }

    private func habit(_ h: SkinHabit, _ on: [SkinHabit]) -> some View {
        let lit = on.contains(h)
        return Button { store.toggle(h) } label: {
            Text(SkinPage.name(h)).font(.subheadline.weight(.semibold)).foregroundStyle(lit ? .black : .white).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
                .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 52).modifier(Pill(solid: lit)).contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .animation(.snappy(duration: 0.2), value: lit)
        .accessibilityAddTraits(lit ? .isSelected : [])
    }

    // MARK: Weiter

    private var more: some View {
        VStack(spacing: 0) {
            Hairline()
            Button { pages = [.contour] } label: { line("Definierteres Gesicht", "Was über Wochen wirklich hilft") }.buttonStyle(RowButton())
            Hairline()
            Button { pages = [.science] } label: { line("Was die Studien sagen", "Waschen, Schlaf und was auf die Haut geht") }.buttonStyle(RowButton())
            Hairline()
        }
    }

    private func line(_ title: String, _ detail: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold))
                Text(detail).font(.subheadline).foregroundStyle(Ink.soft)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 12)
            Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
        }
        .frame(minHeight: 72)
    }
}

// MARK: Noch kein Foto

/// Zeigt am gezeichneten Gesicht, wonach die App sucht
private struct SkinStart: View {
    var shoot: () -> Void
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var grown = 0.0

    /// Stellen in den Maßen von `FaceMap`, umgerechnet auf 0…1
    private static let sample: [SkinSpot] = {
        let w = FaceMap.width, h = FaceMap.height
        let cheeks = [62.0, 138].map { SkinSpot(kind: .patch, x: $0 / w, y: 143 / h, r: 15 / w, strength: 0.5) }
        let pimples = [(84.0, 72.0), (106, 190), (146, 150)].map { SkinSpot(kind: .pimple, x: $0.0 / w, y: $0.1 / h, r: 1.4 / w, strength: 0.6) }
        let nose = [(97.0, 117.0), (102, 121), (98, 126), (104, 129), (100, 134)].map { SkinSpot(kind: .pore, x: $0.0 / w, y: $0.1 / h, r: 0.5 / w, strength: 0.4) }
        return cheeks + pimples + nose
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CareFace(awake: true)
                .overlay { SkinMarks(spots: Self.sample, grown: grown) }
                .frame(maxWidth: .infinity)
                .frame(height: 330)
                .padding(.top, 6)
                .accessibilityHidden(true)
            Text("Deine Haut von ganz nah").font(.title.weight(.bold)).fixedSize(horizontal: false, vertical: true).padding(.top, 26).accessibilityAddTraits(.isHeader)
            Text("Ascend sucht auf dem Foto Pickel, rote Stellen und Mitesser und sagt dir, was dagegen hilft. Es bleibt auf deinem iPhone.")
                .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            Button("Foto machen", action: shoot).buttonStyle(SolidButton()).padding(.top, 22)
        }
        .onAppear {
            if calm { grown = 1 } else { withAnimation(.linear(duration: 1.2).delay(0.5)) { grown = 1 } }
        }
    }
}

// MARK: Foto mit Ringen

/// Das ausgerichtete Foto. Ringe zeigen Pickel, gestrichelt sind rote Bereiche, Punkte und ganz kleine Ringe sind Mitesser.
private struct SkinPhoto: View {
    var entry: SkinEntry
    /// „Heute“ oder das Datum
    var name: String
    @Binding var held: Bool
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var loupe = Loupe()
    /// Ausschnitt, als die zwei Finger aufgesetzt haben
    @State private var from = Loupe()
    @State private var rings = true
    @State private var grown = 0.0
    @State private var opening: Task<Void, Never>?

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                Photo(file: entry.file).id(entry.file).transition(.opacity)
                    .frame(width: g.size.width, height: g.size.height)
                    .scaleEffect(loupe.zoom, anchor: .topLeading)
                    .offset(x: loupe.x, y: loupe.y)
                SkinMarks(spots: SkinPage.marks(entry.scan), grown: grown, loupe: loupe).id(entry.id)
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
            .contentShape(.rect)
            .gesture(Pinch(changed: { by, a, b in
                if !held { held = true; from = loupe }
                loupe = from.pinched(by, from: a, to: b, g.size)
            }, ended: { held = false }))
            .onTapGesture(count: 2) { p in withAnimation(calm ? nil : .snappy(duration: 0.35)) { loupe = loupe.tapped(p, g.size) } }
        }
        .aspectRatio(CGFloat(1200) / 1520, contentMode: .fit)
        .background(Color(white: 0.11))
        .clipShape(.rect(cornerRadius: 28))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Foto von ganz nah, \(name)")
        .accessibilityValue(SkinPage.summary(entry.scan))
        .overlay(alignment: .top) { knobs }
        .overlay(alignment: .bottomLeading) { tag }
        .animation(.easeInOut(duration: 0.3), value: entry.id)
        .onAppear { reveal(0.35) }
        .onDisappear { opening?.cancel() }
        .onChange(of: entry.id) {
            loupe = Loupe()
            if rings { reveal(0.2) }
        }
        .sensoryFeedback(.selection, trigger: rings)
    }

    /// Die Ringe gehen nacheinander auf. Erst muss alles einmal zu sein, sonst gäbe es nichts zu bewegen.
    private func reveal(_ wait: Double) {
        opening?.cancel()
        guard !calm else { grown = 1; return }
        grown = 0
        let time = SkinPage.time(entry.scan.spots.count { !$0.isClogged })
        opening = Task {
            try? await Task.sleep(for: .seconds(max(0.03, wait)))
            if !Task.isCancelled { withAnimation(.linear(duration: time)) { grown = 1 } }
        }
    }

    private func toggle() {
        rings.toggle()
        if rings { reveal(0); return }
        opening?.cancel()
        withAnimation(calm ? nil : .easeOut(duration: 0.25)) { grown = 0 }
    }

    private var knobs: some View {
        HStack(alignment: .top) {
            if loupe.open {
                Button { withAnimation(calm ? nil : .snappy(duration: 0.35)) { loupe = Loupe() } } label: { knob("arrow.down.right.and.arrow.up.left") }
                    .accessibilityLabel("Ganzes Foto zeigen").transition(.opacity)
            }
            Spacer(minLength: 0)
            Button(action: toggle) { knob(rings ? "eye" : "eye.slash") }
                .accessibilityLabel(rings ? "Ringe ausblenden" : "Ringe zeigen")
        }
        .buttonStyle(.plain)
        .padding(10)
        .animation(.easeOut(duration: 0.2), value: loupe.open)
    }

    private func knob(_ icon: String) -> some View {
        Image(systemName: icon).font(.system(size: 15, weight: .medium)).contentTransition(.symbolEffect(.replace))
            .frame(width: 40, height: 40).glassEffect(.regular.tint(.black.opacity(0.35)).interactive(), in: .circle)
            .frame(width: 44, height: 44).contentShape(.circle)
    }

    private var tag: some View {
        Text(name).font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(.white).lineLimit(1).contentTransition(.opacity)
            .padding(.horizontal, 12).frame(minHeight: 32).glassEffect(.regular.tint(.black.opacity(0.45)), in: .capsule)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge).padding(14).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Zeichnet alle Stellen in einem Zug. Beim Vergrößern wandern sie mit, die Linien bleiben fein.
private struct SkinMarks: View, Animatable {
    var spots: [SkinSpot]
    /// 0…1, die Ringe gehen nacheinander auf
    var grown: Double
    var loupe = Loupe()

    var animatableData: AnimatablePair<Double, AnimatablePair<Double, AnimatablePair<Double, Double>>> {
        get { AnimatablePair(grown, AnimatablePair(loupe.zoom, AnimatablePair(loupe.x, loupe.y))) }
        set {
            grown = newValue.first
            loupe = Loupe(zoom: newValue.second.first, x: newValue.second.second.first, y: newValue.second.second.second)
        }
    }

    var body: some View {
        Canvas { c, size in
            var g = c
            // Weiß auf heller Haut braucht einen Hauch Schatten
            g.addFilter(.shadow(color: .black.opacity(0.55), radius: 1.5))
            let rings = spots.filter { !$0.isClogged }, scale = Double(size.width) * loupe.zoom
            for (i, s) in rings.enumerated() {
                let t = SkinPage.pop(grown, i, of: rings.count)
                guard t > 0 else { continue }
                let m = loupe.at(s.x, s.y, size), patch = s.kind == .patch
                // Um Pickel bleibt Luft, damit man sie noch sieht
                let r = (patch ? s.r * scale : max(9, s.r * scale + 5)) * (0.45 + 0.55 * t)
                let ring = Path(ellipseIn: CGRect(x: Double(m.x) - r, y: Double(m.y) - r, width: 2 * r, height: 2 * r))
                let pen = patch ? StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [4, 4.5]) : StrokeStyle(lineWidth: 1.7)
                g.stroke(ring, with: .color(.white.opacity(t * (patch ? 0.9 : 1))), style: pen)
            }
            // Die Mitesser kommen am Ende zusammen
            let late = min(1, max(0, (grown - 0.7) / 0.3)), r = 1.5 * loupe.zoom.squareRoot()
            guard late > 0 else { return }
            for s in spots where s.isClogged {
                let m = loupe.at(s.x, s.y, size)
                if s.kind == .pore {
                    g.fill(Path(ellipseIn: CGRect(x: Double(m.x) - r, y: Double(m.y) - r, width: 2 * r, height: 2 * r)), with: .color(.white.opacity(0.95 * late)))
                } else {
                    // Ein Huckel bleibt in der Mitte frei, sonst wäre er unter dem Punkt verschwunden
                    let o = max(2.6, s.r * scale + 1.2)
                    g.stroke(Path(ellipseIn: CGRect(x: Double(m.x) - o, y: Double(m.y) - o, width: 2 * o, height: 2 * o)), with: .color(.white.opacity(0.95 * late)), lineWidth: 1)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Zwei Finger: wie weit sie auseinandergehen, wo ihre Mitte am Anfang lag und wo sie jetzt ist
private struct Pinch: UIGestureRecognizerRepresentable {
    var changed: (Double, CGPoint, CGPoint) -> Void
    var ended: () -> Void

    final class Two: UIPinchGestureRecognizer, UIGestureRecognizerDelegate {
        var first = CGPoint.zero
        // Sonst gewinnt manchmal das Rollen der Seite. Die hält an, sobald das hier losgeht.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
    }

    func makeUIGestureRecognizer(context: Context) -> Two {
        let p = Two()
        p.delegate = p
        return p
    }

    func handleUIGestureRecognizerAction(_ recognizer: Two, context: Context) {
        let now = context.converter.localLocation
        switch recognizer.state {
        case .began:
            recognizer.first = now
            changed(1, now, now)
        // Hebt ein Finger zuerst ab, springt die Mitte zum anderen. Das zählt nicht mehr.
        case .changed: if recognizer.numberOfTouches > 1 { changed(Double(recognizer.scale), recognizer.first, now) }
        case .ended, .cancelled, .failed: ended()
        default: break
        }
    }
}

// MARK: Zahlen

/// Wie viel von allem, groß. Das Zeichen davor ist dasselbe wie auf dem Foto.
private struct SkinNumbers: View {
    var scan: SkinScan
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
        VStack(alignment: .leading, spacing: 0) {
            row {
                number(.pimple)
                number(.patch)
                number(.pore)
            }
            if let t = note { Text(t).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 14) }
        }
        .animation(.snappy, value: scan)
    }

    /// Was mit den Mitessern nicht stimmt, oder wo sie sitzen
    private var note: String? {
        if !scan.sharp { return "Für Mitesser war das Foto nicht scharf genug. Wisch vorher kurz über die Kamera und halt still, bis der Ring voll ist." }
        if scan.covered { return "Haare verdecken die Stirn. Streich sie beim Foto nach hinten, dann zählt sie mit." }
        return SkinPage.places(scan).map { "Mitesser: \($0)" }
    }

    private func number(_ k: SkinSpot.Kind) -> some View {
        let n = SkinPage.total(scan, k), known = k == .pimple || (k == .pore ? scan.sharp : scan.even)
        // „roten Bereiche“ steht nur hinter „Keine“
        let word = k == .patch && n == 0 ? "rote Bereiche" : SkinPage.name(n, k)
        return VStack(alignment: .leading, spacing: 1) {
            Text(known ? "\(n)" : "–").font(.tall(56)).lineLimit(1).contentTransition(.numericText())
            HStack(spacing: 6) {
                sign(k)
                Text(word).font(.footnote).foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.85)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(known ? SkinPage.count(n, k) : "\(k == .pore ? "Mitesser" : "Rote Bereiche") nicht zu erkennen")
    }

    @ViewBuilder private func sign(_ k: SkinSpot.Kind) -> some View {
        switch k {
        case .pimple: Circle().strokeBorder(.white, lineWidth: 1.5).frame(width: 10, height: 10)
        case .patch: Circle().strokeBorder(.white, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [2, 2.3])).frame(width: 10, height: 10)
        case .pore, .bump: Circle().fill(.white).frame(width: 4, height: 4)
        }
    }
}

// MARK: Säulen

/// Vierzehn Tage, je höher, desto mehr. Antippen zeigt oben das Foto von dem Tag.
private struct SkinBars: View {
    var bars: [SkinPage.Bar]
    var kind: SkinSpot.Kind
    var picked: Day
    var today: Day
    var tap: (Day) -> Void
    private static let high = 84.0

    var body: some View {
        let top = Double(SkinPage.top(bars))
        VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(bars) { b in
                    if let n = b.count {
                        Button { tap(b.day) } label: { column(n, top, b.day == picked) }
                            .buttonStyle(RowButton())
                            .accessibilityLabel(b.day == today ? "Heute" : b.day.dayMonth)
                            .accessibilityValue(SkinPage.count(n, kind))
                            .accessibilityAddTraits(b.day == picked ? .isSelected : [])
                    } else {
                        // Kein Foto an dem Tag
                        Circle().fill(Ink.faint).frame(width: 4, height: 4).frame(maxWidth: .infinity).accessibilityHidden(true)
                    }
                }
            }
            .frame(height: Self.high + 26, alignment: .bottom)
            // Der Abstand zwischen den Säulen gehört zur Tippfläche, deshalb steht er außen über
            .padding(.horizontal, -3)
            HStack {
                Text(bars.first?.day.short ?? "")
                Spacer()
                Text("Heute").fontWeight(picked == today ? .semibold : .regular).foregroundStyle(picked == today ? .white : Ink.soft)
            }
            .font(.footnote).foregroundStyle(Ink.soft).accessibilityHidden(true)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .animation(.snappy, value: picked)
    }

    private func column(_ n: Int, _ top: Double, _ on: Bool) -> some View {
        VStack(spacing: 4) {
            Spacer(minLength: 0)
            Text("\(n)").font(.tall(19)).fixedSize().opacity(on ? 1 : 0)
            // Null ist auch ein Ergebnis und bekommt einen Strich
            RoundedRectangle(cornerRadius: 5).fill(.white.opacity(on ? 1 : 0.42)).frame(height: max(4, Self.high * Double(n) / top)).padding(.horizontal, 3)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }
}
