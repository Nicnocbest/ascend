import SwiftUI

struct HomeView: View {
    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    @Environment(\.accessibilityReduceMotion) private var calm
    var openTraining: () -> Void

    @State private var camera = false
    @State private var body_ = false
    @State private var settings = false
    @State private var fitbit = false
    @State private var dad = false

    // Der Berg läuft den Daten kurz hinterher, bis der Funke oben ankommt
    @State private var shown: Ascent.Shape?
    @State private var stars: [Int] = []
    @State private var ticked: Set<Goal> = []
    @State private var spark: Spark?
    @State private var reveal = 0.0
    @State private var flare = 0.0
    @State private var visible = false
    @State private var landed = 0

    private enum Goal: String { case face, training, creatine }
    private struct Spark { var goal: Goal; var key = UUID() }

    private var today: Day { store.today }
    private var left: Int { max(0, store.data.goalDay - today) }
    private var sunday: Bool { today.weekday == 6 }

    private var faceDone: Bool {
        sunday ? Angle.allCases.allSatisfy { store.data.hasFace(on: today, $0) } : store.data.hasFace(on: today)
    }

    private var done: Set<Goal> {
        var s = Set<Goal>()
        if store.data.hasFace(on: today) { s.insert(.face) }
        if store.data.session(on: today) != nil { s.insert(.training) }
        if store.creatineDone { s.insert(.creatine) }
        return s
    }

    var body: some View {
        GeometryReader { screen in
            let top = screen.safeAreaInsets.top
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    hero(top)
                    VStack(alignment: .leading, spacing: 0) {
                        warning
                        FormCard { fitbit = true }
                        tasks.padding(.top, 22)
                    }
                    .padding(.horizontal, 24)
                }
                .padding(.bottom, 28)
                .overlayPreferenceValue(Spots.self) { spots in flight(spots) }
            }
            .scrollIndicators(.hidden)
            .modifier(DemoScroll())
            .modifier(ClockFade(height: top + 16))
            .ignoresSafeArea(edges: .top)
        }
        .background(.black)
        .fullScreenCover(isPresented: $camera) { FaceCaptureView(angles: sunday ? Angle.allCases.filter { !store.data.hasFace(on: today, $0) }.ifEmpty(Angle.allCases) : [.front]) }
        .fullScreenCover(isPresented: $body_) { BodyCaptureView() }
        .sheet(isPresented: $settings) { SettingsView() }
        .sheet(isPresented: $fitbit) { NavigationStack { FitbitView().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { fitbit = false } } } } }
        .sheet(isPresented: $dad) { DadSheet().presentationDetents([.medium]) }
        .task { await health.refresh(store) }
        .sensoryFeedback(.success, trigger: landed)
        .onAppear { visible = true; arrive() }
        .onDisappear { visible = false }
        .onChange(of: done) { sync() }
        .onChange(of: camera) { _, open in if !open { Task { try? await Task.sleep(for: .milliseconds(500)); sync() } } }
        .onChange(of: today) { ticked = done; settle() }
        .onAppear { demo() }
    }

    private func demo() {
        switch Demo.value("-open") {
        case "dad": dad = true
        case "settings": settings = true
        case "face": camera = true
        case "body": body_ = true
        default: break
        }
    }

    // MARK: Berg

    private func hero(_ top: CGFloat) -> some View {
        let shape = shown ?? Ascent.shape(store.data, today: today)
        return ZStack(alignment: .topLeading) {
            DawnView(shape: shape, stars: stars, top: Double(top) + 84, goal: store.data.goalDay.dayMonth, reveal: reveal, flare: flare)
                .visualEffect { c, p in
                    let pull = max(0, p.frame(in: .scrollView).minY)
                    return c.scaleEffect(1 + pull / 380, anchor: .bottom)
                }
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("\(today.longName), \(today.dayMonth)").font(.subheadline).foregroundStyle(.white.opacity(0.78))
                    Spacer()
                    Button { settings = true } label: { GlassIcon(name: "slider.horizontal.3", size: 16) }.buttonStyle(.plain).accessibilityLabel("Einstellungen")
                }
                .frame(height: 44)
                Text("\(left)").font(.tall(132)).tracking(-1).lineLimit(1).contentTransition(.numericText(countsDown: true)).padding(.leading, -4).frame(height: 116)
                    .accessibilityHidden(true)
                Text(left == 1 ? "Tag" : "Tage").font(.body.weight(.semibold)).padding(.top, 2).accessibilityHidden(true)
            }
            .padding(.top, top - 4)
            .padding(.horizontal, 24)
        }
        .frame(height: top + 312)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Noch \(left) Tage bis zum \(store.data.goalDay.dayMonth). \(shape.ticks) Haken und \(stars.count) Sterne gesammelt.")
    }

    @ViewBuilder private func flight(_ spots: [String: Anchor<CGPoint>]) -> some View {
        GeometryReader { g in
            if let s = spark, let a = spots[s.goal.rawValue], let b = spots["dot"] {
                SparkView(from: g[a], to: g[b]) { spark = nil; land() }.id(s.key)
            }
        }
        .allowsHitTesting(false)
    }

    /// Beim ersten Öffnen läuft der Punkt den Weg hoch. Kommst du vom Training zurück, fliegt der Funke.
    private func arrive() {
        guard shown != nil else {
            shown = Ascent.shape(store.data, today: today)
            stars = Ascent.stars(store.data)
            ticked = done
            if calm { reveal = 1 } else { withAnimation(.easeInOut(duration: 1.7)) { reveal = 1 } }
            return
        }
        Task { try? await Task.sleep(for: .milliseconds(350)); sync() }
    }

    private func sync() {
        guard visible, !camera, !body_ else { return }
        let now = done, fresh = now.subtracting(ticked)
        ticked = now
        if let g = fresh.first, !calm { spark = Spark(goal: g) } else { settle() }
    }

    private func land() {
        landed += 1
        withAnimation(.easeOut(duration: 0.16)) { flare = 1 }
        withAnimation(.easeOut(duration: 1.4).delay(0.18)) { flare = 0 }
        settle()
    }

    private func settle() {
        withAnimation(.spring(duration: 0.75, bounce: 0.35)) {
            shown = Ascent.shape(store.data, today: today)
            stars = Ascent.stars(store.data)
        }
    }

    // MARK: Heute

    @ViewBuilder private var warning: some View {
        let r = HealthBaseline.reading(store.data, today: today)
        if r.level == .alert || r.level == .watch {
            VStack(alignment: .leading, spacing: 6) {
                Text(r.title).font(.headline)
                Text(r.detail).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(r.level == .alert ? Color.black : Color.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(r.level == .alert ? Color.white : Ink.fill, in: .rect(cornerRadius: 24))
            .padding(.bottom, 20)
        }
    }

    private var tasks: some View {
        let p = store.plan
        return VStack(alignment: .leading, spacing: 0) {
            Hairline()
            // Die Papa-Tage sind jede Woche anders, deshalb einmal pro Woche fragen
            if store.data.dadWeek != today.weekStart {
                row("Papa-Tage", "Wann bist du diese Woche dort?", nil) { dad = true }
                Hairline()
            }
            row("Gesicht", sunday ? "Vorne und beide Seiten" : "Foto von vorne", faceDone, .face) { camera = true }
            Hairline()
            if let f = p.focus {
                row(f.title, p.done ? "Geschafft" : workout(f, p), p.done, .training, openTraining)
            } else {
                row(p.kind == .football ? "Fußball" : "Pause", p.kind == .football ? "Heute kein Krafttraining" : "Heute wachsen die Muskeln", nil) { openTraining() }
            }
            Hairline()
            if store.data.nextBodyScan(from: today) == today, store.data.height != nil || store.data.bodies.isEmpty {
                row("Körper-Scan", "Alle zwei Wochen, dauert zwei Minuten", false) { body_ = true }
                Hairline()
            }
            row("Kreatin", "\(Num.de(store.data.settings.creatineGrams)) g", store.creatineDone, .creatine) { store.toggleCreatine() }
            Hairline()
            if Ascent.full(store.data, today) {
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Image(systemName: "sparkle").foregroundStyle(Ink.gain)
                    Text("Alles drin. Über deinem Berg leuchtet ein neuer Stern.").fixedSize(horizontal: false, vertical: true)
                }
                .font(.subheadline).padding(.top, 16).transition(.opacity)
            }
        }
        .animation(.snappy, value: Ascent.full(store.data, today))
    }

    /// "Bei Papa, zwei Sätze mehr, etwa 45 Minuten"
    private func workout(_ f: Focus, _ p: DayPlan) -> String {
        let list = Planner.exercises(store.data, f, p.place), doses = store.doses(list)
        var out: [String] = []
        if p.place == .dad { out.append("bei Papa") }
        let change = Dosing.short(doses, list)
        if !change.isEmpty { out.append(change.prefix(1).lowercased() + change.dropFirst()) }
        out.append("etwa \(Planner.minutes(list, store.data, doses)) Minuten")
        let t = out.joined(separator: ", ")
        return t.prefix(1).uppercased() + t.dropFirst()
    }

    private func row(_ title: String, _ detail: String, _ done: Bool?, _ goal: Goal? = nil, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold))
                    Text(detail).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.85)
                }
                Spacer(minLength: 12)
                if let done {
                    Tick(done: done).anchorPreference(key: Spots.self, value: .center) { a in goal.map { [$0.rawValue: a] } ?? [:] }
                } else {
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
                }
            }
            .frame(minHeight: 72)
        }
        .buttonStyle(RowButton())
        .accessibilityValue(done.map { $0 ? "Erledigt" : "Offen" } ?? "")
    }
}

extension Array {
    func ifEmpty(_ other: [Element]) -> [Element] { isEmpty ? other : self }
}
