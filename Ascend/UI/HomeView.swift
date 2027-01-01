import Combine
import SwiftUI

struct HomeView: View {
    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.dynamicTypeSize) private var type
    var openTraining: () -> Void

    @State private var camera: Shoot?
    @State private var body_ = false
    @State private var settings = false
    @State private var fitbit = false
    @State private var dad = false

    // Der Berg läuft den Daten kurz hinterher, bis der Funke oben ankommt
    @State private var shown: Ascent.Shape?
    @State private var stars: [Int] = []
    /// Haken, die der Berg schon kennt, und der Tag, für den sie gelten
    @State private var ticked: Set<Goal> = []
    @State private var day: Day?
    /// Funke, der gerade fliegt
    @State private var spark: Flying?
    @State private var flight: Task<Void, Never>?
    @State private var reveal = 0.0
    @State private var flare = 0.0
    /// Startseite ist offen
    @State private var visible = false
    /// Der Punkt auf dem Berg ist im Bild
    @State private var near = true
    @State private var landed = 0

    /// Welche Fotos gleich drankommen. Steht beim Öffnen fest, sonst würde die Liste mit jedem Foto kürzer und die Ansage falsch.
    private struct Shoot: Identifiable { var id = UUID(); var angles: [Angle] }
    private enum Goal: String, CaseIterable { case face, care, training, creatine }
    private struct Flying { var goal: Goal; var key = UUID() }

    /// Alles, wonach sich der Berg richtet
    private struct Truth: Equatable {
        var day: Day
        var shape: Ascent.Shape
        var height: Double
        var stars: [Int]
        var done: Set<Goal>
    }

    private var today: Day { store.today }
    private var left: Int { max(0, store.data.goalDay - today) }
    private var sunday: Bool { today.weekday == 6 }

    /// Ohne die Seiten ist der Tag trotzdem geschafft, nur sonntags gehören sie dazu
    private var daily: Bool { store.data.settings.dailyFace != false }

    private var faceDone: Bool {
        sunday ? Angle.allCases.allSatisfy { store.data.hasFace(on: today, $0) } : store.data.hasFace(on: today)
    }

    private var done: Set<Goal> {
        var s = Set<Goal>()
        if store.data.hasFace(on: today) { s.insert(.face) }
        if Ascent.cared(store.data, today), Ascent.cares(store.data, today) { s.insert(.care) }
        if store.data.session(on: today) != nil { s.insert(.training) }
        if store.creatineDone { s.insert(.creatine) }
        return s
    }

    private var truth: Truth {
        let s = Ascent.shape(store.data, today: today)
        return Truth(day: today, shape: s, height: s.done.last?.y ?? 0, stars: Ascent.stars(store.data), done: done)
    }

    /// Etwas liegt über der Startseite
    private var covered: Bool { camera != nil || body_ || settings || fitbit || dad || CareRouter.shared.open != nil }

    var body: some View {
        GeometryReader { screen in
            let top = screen.safeAreaInsets.top
            // Ab hier verschwindet der Punkt hinter der Uhrzeit
            let gone = dotY(top, screen.size.width) - top - 12
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    hero(top, screen.size.width)
                    VStack(alignment: .leading, spacing: 0) {
                        BackupCard()
                        FormCard { fitbit = true }
                        WarnRow().padding(.top, 12)
                        tasks.padding(.top, 10)
                    }
                    .padding(.horizontal, 24)
                }
                .padding(.bottom, 28)
                .overlayPreferenceValue(Spots.self) { spots in sparkle(spots) }
            }
            .scrollIndicators(.hidden)
            .onScrollGeometryChange(for: Bool.self) { g in
                g.contentOffset.y + g.contentInsets.top < gone
            } action: { _, v in near = v }
            .modifier(DemoScroll())
            .modifier(ClockFade(height: top + 16))
            .ignoresSafeArea(edges: .top)
        }
        .background(.black)
        .background { Cheer(free: visible && !covered && spark == nil && Way.shared.open == nil) }
        .fullScreenCover(item: $camera) { FaceCaptureView(angles: $0.angles, after: careNext) }
        .fullScreenCover(isPresented: $body_) { BodyCaptureView() }
        .sheet(isPresented: $settings) { SettingsView() }
        .sheet(isPresented: $fitbit) { NavigationStack { FitbitView().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { fitbit = false } } } } }
        .sheet(isPresented: $dad) { DadSheet().presentationDetents([.medium]) }
        .task { await health.refresh(store) }
        .sensoryFeedback(.success, trigger: landed)
        .onAppear { demo(); arrive() }
        .onChange(of: Way.shared.camera, initial: true) { if Way.shared.camera { Way.shared.camera = false; shoot() } }
        .onDisappear { leave() }
        .onChange(of: truth) { sync() }
        .onChange(of: covered) { _, now in if !now { later() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in store.refreshDay() }
    }

    private func demo() {
        switch Demo.value("-open") {
        case "dad": dad = true
        case "settings": settings = true
        case "fitbit": fitbit = true
        case "face": shoot()
        case "body": body_ = true
        default: break
        }
    }

    /// Alles, was heute noch fehlt. Ist alles da, geht es nochmal von vorn.
    private func shoot() {
        camera = Shoot(angles: Story.missing(store.data, today).ifEmpty(sunday ? Angle.allCases : [.front]))
    }

    /// Nach dem Foto am Morgen geht es gleich mit der Pflege weiter
    private var careNext: (() -> Void)? {
        guard store.data.care != nil, CarePlan.due(store.data, now: Demo.now) == .morning else { return nil }
        return { CareRouter.shared.open = .morning }
    }

    // MARK: Berg

    private func hero(_ top: CGFloat, _ width: CGFloat) -> some View {
        let shape = shown ?? Ascent.shape(store.data, today: today)
        return ZStack(alignment: .topLeading) {
            DawnView(shape: shape, stars: stars, top: Double(top) + 84, goal: store.data.goalDay.dayMonth, reveal: reveal, flare: flare,
                     quiet: quiet(top, width), fresh: today.index, still: !near || !visible || covered)
                .visualEffect { c, p in
                    let pull = max(0, p.frame(in: .scrollView).minY)
                    return c.scaleEffect(1 + pull / 380, anchor: .bottom)
                }
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("\(today.longName), \(today.dayMonth)").font(.subheadline).foregroundStyle(.white.opacity(0.78)).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer()
                    Button { settings = true } label: { GlassIcon(name: "slider.horizontal.3", size: 16) }.buttonStyle(.plain).accessibilityLabel("Einstellungen")
                }
                .frame(height: 44)
                Text("\(left)").font(.tall(132)).tracking(-1).lineLimit(1).contentTransition(.numericText(countsDown: true)).padding(.leading, -4).frame(height: 116)
                    .accessibilityHidden(true)
                Text(left == 1 ? "Tag" : "Tage").font(.body.weight(.semibold)).padding(.top, 2).accessibilityHidden(true)
            }
            // Der Berg wächst nicht mit, deshalb hat die Schrift hier eine Obergrenze
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .padding(.top, top - 4)
            .padding(.horizontal, 24)
        }
        .frame(height: top + 312)
        .overlay(alignment: .bottomTrailing) { LevelSpot().dynamicTypeSize(...DynamicTypeSize.xLarge).padding(.trailing, 24).padding(.bottom, 10) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Noch \(left) Tage bis zum \(store.data.goalDay.dayMonth). \(shape.ticks) Haken und \(stars.count) Sterne gesammelt.")
    }

    /// Datum, Zahl, „Tage“ und der Knopf oben rechts. Immer für drei Stellen, sonst würden Sterne umziehen.
    private func quiet(_ top: CGFloat, _ width: CGFloat) -> [CGRect] {
        [CGRect(x: 12, y: top + 2, width: 212, height: 32), CGRect(x: 12, y: top + 34, width: 160, height: 122),
         CGRect(x: 12, y: top + 156, width: 64, height: 32), CGRect(x: width - 78, y: top - 12, width: 64, height: 64)]
    }

    /// Höhe des Punktes auf der Seite
    private func dotY(_ top: CGFloat, _ width: CGFloat) -> CGFloat {
        let tip = shown?.done.last ?? (x: 0, y: 0)
        return Ridge(w: Double(width), h: Double(top) + 312, top: Double(top) + 84).point(tip.x, tip.y).y
    }

    @ViewBuilder private func sparkle(_ spots: [String: Anchor<CGPoint>]) -> some View {
        GeometryReader { g in
            if let s = spark, let a = spots[s.goal.rawValue], let b = spots["dot"] {
                SparkView(from: g[a], to: g[b]).id(s.key)
            }
        }
        .allowsHitTesting(false)
    }

    /// Beim ersten Öffnen läuft der Punkt den Weg hoch. Kommst du vom Training zurück, fliegt der Funke.
    private func arrive() {
        visible = true
        guard shown == nil else {
            later()
            return
        }
        let t = truth
        shown = t.shape
        stars = t.stars
        ticked = t.done
        day = today
        if calm { reveal = 1 } else { withAnimation(.easeInOut(duration: 1.7)) { reveal = 1 } }
    }

    private func leave() {
        visible = false
        if spark != nil {
            flight?.cancel()
            settle()
        }
    }

    /// Kurz warten, bis die Seite wieder frei ist, damit du den Funken auch siehst
    private func later() {
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            sync()
        }
    }

    /// Bringt den Berg auf den Stand der Daten. Neue Haken fliegen hin, alles andere zieht die Linie einfach nach.
    private func sync() {
        guard visible, !covered, shown != nil else { return }
        // Ein neuer Tag fängt ohne Haken an
        if day != today {
            day = today
            ticked = []
        }
        let now = done
        let fresh = now.subtracting(ticked), undone = ticked.subtracting(now)
        ticked = now
        if !fresh.isEmpty {
            if near && !calm {
                fly(Goal.allCases.filter { fresh.contains($0) })
                return
            }
            landed += 1
        } else if spark != nil, undone.isEmpty {
            // Der Funke zieht die Linie nach, sobald er ankommt
            return
        }
        flight?.cancel()
        settle()
    }

    private func fly(_ goals: [Goal]) {
        flight?.cancel()
        flight = Task {
            for (i, g) in goals.enumerated() {
                spark = Flying(goal: g)
                try? await Task.sleep(for: .seconds(SparkView.time))
                // Wer abbricht, bringt die Linie selbst auf den Stand
                if Task.isCancelled { return }
                landed += 1
                blaze()
                settle(1 / Double(goals.count - i))
            }
        }
    }

    /// Das Licht flammt kurz auf
    private func blaze() {
        withAnimation(.easeOut(duration: 0.16)) { flare = 1 }
        Task {
            try? await Task.sleep(for: .milliseconds(170))
            withAnimation(.easeOut(duration: 1.4)) { flare = 0 }
        }
    }

    /// part: wie viel vom fehlenden Stück die Linie jetzt steigt. 1 heißt: genau der echte Stand.
    private func settle(_ part: Double = 1) {
        let t = truth
        var s = t.shape
        if part < 1, let old = shown?.done.last?.y, let new = s.done.last?.y {
            s.done[s.done.count - 1].y = old + (new - old) * part
        }
        spark = nil
        withAnimation(calm ? .easeOut(duration: 0.25) : .spring(duration: 0.75, bounce: 0.35)) {
            shown = s
            if part >= 1 { stars = t.stars }
        }
    }

    // MARK: Heute

    private var tasks: some View {
        let p = store.plan
        return VStack(alignment: .leading, spacing: 0) {
            Hairline()
            // Die Papa-Tage sind jede Woche anders, deshalb einmal pro Woche fragen
            if store.data.dadWeek != today.weekStart {
                row("Papa-Tage", "Wann bist du diese Woche dort?", nil) { dad = true }
                Hairline()
            }
            // Erst die Pflege, dann das Foto: Direkt nach dem Aufstehen ist das Gesicht oft noch geschwollen
            CareCard()
            Hairline()
            if let f = p.focus {
                row(f.title, p.done ? "Geschafft" : store.form.sick ? "Heute besser ausruhen" : workout(f, p), p.done, .training, openTraining)
            } else {
                row(p.kind == .football ? "Fußball" : "Pause", p.ill ? "Bis du wieder fit bist" : p.kind == .football ? "Heute kein Krafttraining" : "Heute wachsen die Muskeln", nil) { openTraining() }
            }
            Hairline()
            SkillRow()
            Hairline()
            if !Poses.due(store.data, today).isEmpty {
                row("Körperbilder", "Ein Monat ist rum, Zeit für den Grand Reveal", false) { Way.shared.poses = true }
                Hairline()
            } else if store.data.nextBodyScan(from: today) == today, store.data.height != nil || store.data.bodies.isEmpty {
                row("Körper-Scan", "Einmal im Monat, dauert zwei Minuten", false) { body_ = true }
                Hairline()
            }
            row("Kreatin", Num.with(store.data.settings.creatineGrams, "g"), store.creatineDone, .creatine) { store.toggleCreatine() }
                .sensoryFeedback(.selection, trigger: store.creatineDone)
            Hairline()
            if store.data.settings.perfume != false {
                row("Parfüm", "Hals und Brust, nicht ins Gesicht", store.perfumeDone) { store.togglePerfume() }
                    .sensoryFeedback(.selection, trigger: store.perfumeDone)
                Hairline()
            }
            if let done = pillow {
                row("Kissenbezug wechseln", "Einmal pro Woche, gut gegen Mitesser", done) { store.togglePillow() }
                    .sensoryFeedback(.selection, trigger: done)
                Hairline()
            }
            FoodRow()
            Hairline()
            SleepRow()
            Hairline()
            PostureRow()
            Hairline()
            // Freiwillig, deshalb ganz unten
            row("Gesicht", daily ? Story.line(store.data, today) : "Foto, wenn du Lust hast", daily ? faceDone : nil, .face) { shoot() }
            Hairline()
            SkinRow()
            Hairline()
            if complete {
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Image(systemName: "sparkle").foregroundStyle(Ink.gain)
                    Text("Alles drin. Über deinem Berg leuchtet ein neuer Stern.").fixedSize(horizontal: false, vertical: true)
                }
                .font(.subheadline).padding(.top, 16).transition(.opacity)
            }
        }
        .animation(.snappy, value: complete)
    }

    /// Alles drin. Sonntags erst mit beiden Seiten und nach dem Training erst nach dem Waschen, sonst stünde das neben einem offenen Kreis.
    private var complete: Bool { Ascent.full(store.data, today) && (!daily || faceDone) && CarePlan.due(store.data, now: Demo.now) == nil && pillow != false }

    private var pillow: Bool? { SkinPlan.pillow(store.data, today) }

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
                    Text(detail).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(type.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.85).multilineTextAlignment(.leading)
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
