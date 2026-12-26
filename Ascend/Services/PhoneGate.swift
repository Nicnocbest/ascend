import AlarmKit
import AppIntents
import LocalAuthentication
import Observation
import SwiftUI
import UIKit

/// Steht vor den gesperrten Apps: Ein Kurzbefehl fragt hier, ob sie aufgehen dürfen. Ohne gezahlte Minuten kommt Ascend dazwischen.
@MainActor
@Observable
final class PhoneGate {
    static let shared = PhoneGate()

    enum Reason: Equatable {
        /// Selbst auf „Minuten zahlen“ getippt
        case chosen
        /// Eine gesperrte App ist aufgegangen
        case blocked
        /// Die gezahlte Zeit ist um
        case over
    }

    /// Warum Ascend gerade davorsteht. nil heißt: gar nicht
    private(set) var up: Reason?
    /// Beim Ausprobieren: Gleich muss sich der Kurzbefehl melden
    private(set) var probing = false
    /// Wann er sich zuletzt gemeldet hat
    @ObservationIgnored private var heard = Date.distantPast
    @ObservationIgnored private var job: Task<Void, Never>?

    /// Im Test vergeht die Zeit schneller
    static var pace = 1.0
    private func nap(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds * Self.pace)) }

    private var store: AppStore { .shared }
    private var phone: Phone? { store.data.phone }

    // MARK: iOS fragt

    /// true: Die App darf aufgehen
    func pass() -> Bool {
        let now = Date()
        heard = now
        // Sind die Daten noch nicht da, lieber aufmachen als grundlos zusperren
        guard store.loaded, var p = phone else { return true }
        p.settle(now)
        // Nicht bei jedem Öffnen speichern
        if p.broken != nil || now.timeIntervalSince(p.asked ?? .distantPast) > 600 { (p.asked, p.broken) = (now, nil) }
        if p != phone { store.update { $0.phone = p } }
        if probing { return false }
        guard p.open(now) != nil else { return false }
        if job == nil { run() }
        return true
    }

    func block(_ r: Reason) {
        // Das war nur die Probe
        if probing, r == .blocked { probing = false; return }
        up = r
    }

    func ask() { up = .chosen }
    func close() { up = nil }

    // MARK: Zahlen

    /// Erst Face ID, dann ist es bezahlt
    func pay(_ minutes: Int, _ app: Phone.App?) async -> Bool {
        guard await face("\(minutes) Minuten zahlen") else { return false }
        let d = store.data
        guard var p = d.phone, p.pay(minutes, app?.name, d, now: Demo.now) else { return false }
        store.update { $0.phone = p }
        run()
        return true
    }

    func face(_ why: String) async -> Bool {
        if Demo.isOn { return true }
        let c = LAContext()
        c.localizedCancelTitle = "Abbrechen"
        // Geht Face ID gerade nicht, zählt der Code vom iPhone
        let p: LAPolicy = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) ? .deviceOwnerAuthenticationWithBiometrics : .deviceOwnerAuthentication
        guard c.canEvaluatePolicy(p, error: nil) else { return true }
        return (try? await c.evaluatePolicy(p, localizedReason: why)) ?? false
    }

    /// Macht die App auf. false: Das geht nur von Hand
    func launch(_ app: Phone.App) async -> Bool {
        guard let u = app.link.flatMap(URL.init) else { return false }
        let at = Date()
        guard await UIApplication.shared.open(u) else { return false }
        Task {
            // Jetzt müsste iOS fragen. Tut es das nicht, gibt es den Kurzbefehl nicht mehr.
            await nap(8)
            guard heard < at, UIApplication.shared.applicationState != .active, phone != nil else { return }
            let first = phone?.asked == nil
            store.update { $0.phone?.broken = true }
            if !first { Notifier.unlocked() }
        }
        return true
    }

    /// Öffnet eine gesperrte App. Klappt die Sperre, bist du sofort wieder hier.
    func probe(_ app: Phone.App) async -> Bool {
        probing = true
        let ok = await launch(app)
        if !ok { probing = false }
        Task {
            await nap(12)
            probing = false
        }
        return ok
    }

    // MARK: Die Zeit läuft

    /// Solange gezahlt ist, bleibt Ascend wach. Ist die Zeit um und du bist noch dran, klingelt es.
    func run() {
        job?.cancel()
        job = nil
        guard !Demo.isOn, let end = phone?.open(Date()) else { return }
        Notifier.phone(until: end)
        EarTone.shared.start(.phone)
        job = Task {
            while !Task.isCancelled, let end = phone?.open(Date()) { await nap(min(15, max(0.3, end.timeIntervalSinceNow))) }
            guard !Task.isCancelled else { return }
            await insist()
            guard !Task.isCancelled else { return }
            EarTone.shared.stop(.phone)
            job = nil
        }
    }

    /// Klingelt so lange, bis du in Ascend bist oder das iPhone weglegst. Ausmachen führt immer zu Ascend, und zurück geht es nur mit neuen Minuten.
    private func insist() async {
        for _ in 0..<10 {
            // Offen heißt, du siehst es selbst. Gesperrt heißt, es liegt schon weg, vielleicht im Unterricht.
            guard phone?.open(Date()) == nil, UIApplication.shared.applicationState != .active, UIApplication.shared.isProtectedDataAvailable else { break }
            let id = UUID()
            guard await ring(id) else { return }
            Notifier.phoneRings()
            for _ in 0..<60 where !Task.isCancelled {
                await nap(1)
                if ((try? AlarmManager.shared.alarms) ?? []).contains(where: { $0.id == id }) == false { break }
            }
            try? AlarmManager.shared.stop(id: id)
            await nap(10)
            if Task.isCancelled { return }
        }
        if UIApplication.shared.applicationState == .active, phone?.open(Date()) == nil, up == nil { up = .over }
    }

    private func ring(_ id: UUID) async -> Bool {
        guard AlarmManager.shared.authorizationState == .authorized else { return false }
        let title: LocalizedStringResource = "Deine Handyzeit ist um", more = AlarmButton(text: "Zu Ascend", textColor: .white, systemImageName: "hourglass"), alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: title, secondaryButton: more, secondaryButtonBehavior: .custom)
        } else {
            alert = AlarmPresentation.Alert(title: title, stopButton: AlarmButton(text: "Aus", textColor: .white, systemImageName: "stop.fill"), secondaryButton: more, secondaryButtonBehavior: .custom)
        }
        let c = AlarmManager.AlarmConfiguration<WakeInfo>(
            countdownDuration: nil, schedule: .fixed(Date().addingTimeInterval(1.5)),
            attributes: AlarmAttributes(presentation: AlarmPresentation(alert: alert), metadata: WakeInfo(), tintColor: Ink.gain),
            stopIntent: TimeUp(), secondaryIntent: TimeUp(), sound: .default)
        return (try? await AlarmManager.shared.schedule(id: id, configuration: c)) != nil
    }

    /// Bei jedem Öffnen: Was fällig ist, gilt. Und läuft noch Zeit, zählt Ascend weiter.
    func check() {
        guard store.loaded, var p = phone else { return }
        p.settle(Demo.now)
        if p != phone { store.update { $0.phone = p } }
        if job == nil { run() }
    }

    /// Ausgeschaltet
    func end() {
        job?.cancel()
        job = nil
        EarTone.shared.stop(.phone)
        store.update { $0.phone = nil }
    }
}

// MARK: Für Kurzbefehle

/// Läuft in einer Automation, sobald eine gesperrte App aufgeht. Hast du gezahlt, merkst du davon nichts.
struct CheckPhone: AppIntent {
    static let title: LocalizedStringResource = "Handyzeit prüfen"
    static let description = IntentDescription("Für die Automation „App wird geöffnet“. Hast du keine Minuten gezahlt, kommt Ascend dazwischen.")
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    func perform() async throws -> some IntentResult {
        if await PhoneGate.shared.pass() { return .result() }
        // Vorher, dann steht beim Aufgehen gleich das Richtige da
        await PhoneGate.shared.block(.blocked)
        try await continueInForeground(alwaysConfirm: false)
        return .result()
    }
}

/// „Deine Handyzeit ist um“: Egal, welchen Knopf du drückst, Ascend geht auf
struct TimeUp: LiveActivityIntent {
    static let title: LocalizedStringResource = "Handyzeit ist um"
    static let isDiscoverable = false
    static let openAppWhenRun = true

    init() {}

    func perform() async throws -> some IntentResult {
        await PhoneGate.shared.block(.over)
        return .result()
    }
}

// MARK: Fenster

/// Das Zahlen liegt über allem, auch über der Sperre von Ascend. Zu sehen sind dort nur Minuten.
@MainActor
final class PhoneWindow {
    static let shared = PhoneWindow()
    private var window: UIWindow?
    private var reason: PhoneGate.Reason?

    func show(_ r: PhoneGate.Reason?) {
        guard let r else {
            guard let w = window else { return }
            (window, reason) = (nil, nil)
            UIView.animate(withDuration: 0.3, animations: { w.alpha = 0 }, completion: { _ in w.isHidden = true })
            return
        }
        if reason != r { window?.isHidden = true; window = nil }
        guard window == nil, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let host = UIHostingController(rootView: PayView(reason: r).environment(AppStore.shared).environment(\.locale, Locale(identifier: "de_DE")).preferredColorScheme(.dark).tint(.white))
        host.view.backgroundColor = .black
        let w = UIWindow(windowScene: scene)
        // Der Wecker geht vor
        w.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.alert.rawValue + 1)
        w.backgroundColor = .black
        w.overrideUserInterfaceStyle = .dark
        w.accessibilityViewIsModal = true
        w.rootViewController = host
        w.isHidden = false
        (window, reason) = (w, r)
    }
}
