import SwiftUI

/// Läuft bei jedem Start zuerst, auch wenn iOS die App nur im Hintergrund weckt und es gar kein Fenster gibt
final class Launch: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Notifier.listen()
        Background.shared.register()
        Background.shared.start()
        return true
    }

    /// Beim Start vom App-Zeichen aus steht hier, was du angetippt hast. Läuft die App schon, meldet es sich in `QuickScene`.
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let i = options.shortcutItem { Quick.take(i.type) }
        let c = UISceneConfiguration(name: nil, sessionRole: session.role)
        c.delegateClass = QuickScene.self
        return c
    }
}

@main
struct AscendApp: App {
    @UIApplicationDelegateAdaptor(Launch.self) private var launch
    @State private var store = AppStore.shared
    @State private var health = HealthService.shared
    @State private var lock = LockService()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(health)
                .environment(lock)
                .environment(\.locale, Locale(identifier: "de_DE"))
                .preferredColorScheme(.dark)
                .tint(.white)
        }
    }
}

struct RootView: View {
    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    @Environment(LockService.self) private var lock
    @Environment(\.scenePhase) private var phase
    @State private var tab = Int(Demo.value("-tab") ?? "0") ?? 0
    /// Anleitung zur Pflege, von Home oder aus einer Mitteilung
    @State private var router = CareRouter.shared
    @State private var way = Way.shared
    private let alarm = AlarmService.shared
    private let gate = PhoneGate.shared

    private var guarded: Bool { store.data.settings.faceLock && store.data.settings.onboarded }
    /// Nur Vorhang für die App-Übersicht, nichts zum Entsperren
    private var asleep: Bool { !guarded || lock.open || lock.asking || phase != .active }

    var body: some View {
        ZStack {
            if lock.open || !guarded {
                if store.data.settings.onboarded { tabs } else { OnboardingView() }
            }
            // Auch in der App-Übersicht soll man nichts sehen
            if (guarded && !lock.open) || phase != .active && !Demo.isOn { cover }
        }
        .background(.black)
        .fullScreenCover(item: guide) { CareView(moment: $0) }
        .sheet(item: page) { s in
            switch s {
            case .warn: WarnView()
            case .sleep: SleepView()
            case .posture: PostureView()
            case .skin: SkinView()
            case .contour: NavigationStack { ContourView().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { way.open = nil } } } }
            case .level: LevelView()
            case .head: HeadView()
            case .backup: BackupView()
            case .wake: NavigationStack { WakeView().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { way.open = nil } } } }
            }
        }
        .modifier(WhatsNew(ready: (lock.open || !guarded) && store.data.settings.onboarded && way.open == nil && router.open == nil))
        .onAppear { demo() }
        // „Foto machen“ in der Mitteilung: Die Kamera gehört zu Home
        .onChange(of: way.camera) { if way.camera { tab = 0 } }
        .onChange(of: way.training, initial: true) { if way.training { way.training = false; tab = 1 } }
        .task { await lock.unlock(enabled: guarded) }
        .task { await Notifier.refresh(store) }
        .task { PostureService.shared.auto(); AlarmService.shared.sync(); gate.check() }
        // Steht Ascend vor einer gesperrten App, dann ohne Umweg über die eigene Sperre
        .onChange(of: gate.up, initial: true) { _, u in
            PhoneWindow.shared.show(u)
            if u == nil, UIApplication.shared.applicationState == .active { Task { await lock.unlock(enabled: guarded) } } else if u != nil { tab = 4 }
        }
        .onChange(of: way.phone, initial: true) { if way.phone { way.phone = false; tab = 4 } }
        .task { TaskWindow.shared.turn(phase == .active || UIApplication.shared.applicationState == .active); alarm.check(); await alarm.follow() }
        .onChange(of: alarm.duty, initial: true) { _, u in TaskWindow.shared.show(u, lock) }
        .onChange(of: store.data.settings.wakeWork) { rang() }
        .onChange(of: store.data.settings.wakeFree) { rang() }
        .onChange(of: store.data.settings.wake) { rang() }
        .onChange(of: store.data.settings.lamps) { rang() }
        .task(id: lock.open) { if lock.open || !guarded { await PhotoRepair.run(store); await SkinRefresh.run(store) } }
        .onChange(of: phase) { _, p in
            TaskWindow.shared.turn(p == .active)
            switch p {
            case .active:
                store.refreshDay()
                Background.shared.start()
                PostureService.shared.auto()
                AlarmService.shared.check()
                AlarmService.shared.sync()
                gate.check()
                lock.back()
                Task {
                    await lock.unlock(enabled: guarded)
                    await health.refresh(store)
                }
                // Ein Wochentag, der ausgelassen wurde, kommt so wieder dazu
                Task { await Notifier.refresh(store) }
            case .background:
                lock.leave()
                store.save()
            default: break
            }
        }
        .alert(store.problem ?? "", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) { Button("OK") {} }
    }

    /// Der Wecker klingelt anders: iOS muss es wissen, und die Mitteilungen richten sich danach
    private func rang() {
        AlarmService.shared.sync()
        Task { await Notifier.refresh(store) }
    }

    /// Geht erst auf, wenn die App entsperrt ist. Sonst läge die Anleitung über der Sperre.
    private var guide: Binding<CareMoment?> {
        let free = lock.open || !guarded
        let now = free && store.data.settings.onboarded ? router.open : nil
        return Binding(get: { now }, set: { v in
            // Schließt nur die Sperre das Fenster, geht es nach dem Entsperren weiter
            if v == nil, lock.open || !guarded { router.open = nil }
        })
    }

    /// Genau wie bei der Anleitung: erst, wenn entsperrt ist
    private var page: Binding<Way.Spot?> {
        let now = (lock.open || !guarded) && store.data.settings.onboarded ? way.open : nil
        return Binding(get: { now }, set: { v in if v == nil, lock.open || !guarded { way.open = nil } })
    }

    /// Nur für Screenshots: -care on, ask, first, serum oder gym und -open care-morning
    private func demo() {
        guard Demo.isOn else { return }
        if let v = Demo.value("-care"), v != "none" {
            var c = Care(from: store.today - 20)
            c.serumDue = v == "ask" ? store.today : store.today + 5
            if v == "first" { c.serumFrom = store.today }
            if v == "serum" { c.serumFrom = store.today - 9 }
            if v == "gym" { c.sweat = Demo.now.addingTimeInterval(-300) }
            store.update { $0.care = c }
        }
        // -gate blocked: Ascend steht vor einer gesperrten App, over: Die Zeit ist um
        if let g = Demo.value("-gate") { PhoneGate.shared.block(g == "over" ? .over : .blocked) }
        if let o = Demo.value("-open"), o.hasPrefix("care-") { router.open = CareMoment(rawValue: String(o.dropFirst(5))) }
        if Demo.value("-open") == "task" {
            let kind: [String: Wake.Duty.Kind] = ["early": .early, "drill": .drill]
            let steps = Wake.steps(store.data, on: store.today)
            AlarmService.shared.start(Wake.Duty(steps: steps.isEmpty ? [.push(10)] : steps, since: Date(), kind: kind[Demo.value("-duty") ?? ""] ?? .real))
        }
        if let o = Demo.value("-open"), let s = Way.Spot(rawValue: o.hasPrefix("posture") ? "posture" : o) { way.open = s }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            Tab("Home", systemImage: "house", value: 0) { HomeView { tab = 1 } }
            Tab("Training", systemImage: "dumbbell", value: 1) { TrainingView() }
            Tab("Journey", systemImage: "point.bottomleft.forward.to.point.topright.scurvepath", value: 2) { JourneyView() }
            Tab("Report", systemImage: "waveform.path.ecg", value: 3) { ReportView() }
            Tab("Handyzeit", systemImage: "hourglass", value: 4) { PhoneView { tab = 1 } }
        }
    }

    private var cover: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            GeometryReader { g in
                DawnView(shape: Ascent.shape(store.data, today: store.today), stars: Ascent.stars(store.data), top: Double(g.size.height) * 0.30).frame(height: g.size.height * 0.66)
            }
            .ignoresSafeArea()
            VStack(alignment: .leading, spacing: 30) {
                Spacer()
                Text("Ascend").font(.tall(96)).padding(.leading, -3).accessibilityAddTraits(.isHeader)
                // Der Knopf kommt erst, wenn Face ID nicht geklappt hat. Der Platz bleibt frei, damit nichts springt.
                Button { Task { await lock.unlock(enabled: true, tapped: true) } } label: { Label("Entsperren", systemImage: "faceid") }
                    .buttonStyle(SolidButton())
                    .opacity(asleep ? 0 : 1)
                    .animation(.easeOut(duration: 0.25).delay(asleep ? 0 : 0.4), value: asleep)
                    .disabled(asleep)
                    .accessibilityHidden(asleep)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
    }
}
