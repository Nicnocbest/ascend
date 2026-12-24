import SwiftUI

@main
struct AscendApp: App {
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
        .task { await lock.unlock(enabled: guarded) }
        .task { await Notifier.refresh(store.data.settings) }
        .onChange(of: phase) { _, p in
            switch p {
            case .active:
                store.refreshDay()
                lock.back()
                Task {
                    await lock.unlock(enabled: guarded)
                    await health.refresh(store)
                }
            case .background:
                lock.leave()
                store.save()
            default: break
            }
        }
        .alert(store.problem ?? "", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) { Button("OK") {} }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            Tab("Home", systemImage: "house", value: 0) { HomeView { tab = 1 } }
            Tab("Training", systemImage: "dumbbell", value: 1) { TrainingView() }
            Tab("Journey", systemImage: "point.bottomleft.forward.to.point.topright.scurvepath", value: 2) { JourneyView() }
            Tab("Report", systemImage: "waveform.path.ecg", value: 3) { ReportView() }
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
