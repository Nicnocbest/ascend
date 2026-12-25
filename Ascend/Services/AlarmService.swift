import ActivityKit
import AlarmKit
import AppIntents
import Observation
import SwiftUI

/// Trägt den Wecker bei iOS ein. Klingeln tut das iPhone selbst, auch wenn Ascend gar nicht läuft.
@MainActor
@Observable
final class AlarmService {
    static let shared = AlarmService()

    enum Access { case unasked, allowed, denied }

    private(set) var access = Access.unasked
    /// Was wirklich bei iOS steht, das Nächste zuerst
    private(set) var rings: [Wake.Ring] = []
    /// iOS hat einen Wecker nicht angenommen
    private(set) var trouble = false
    @ObservationIgnored private var job: Task<Void, Never>?
    @ObservationIgnored private var dirty = false

    /// Für die Bilder steht alles so da, als hätte iOS es angenommen. Mit -alarm läuft es auch im Simulator echt.
    private static let real = !Demo.isOn || Demo.value("-alarm") != nil

    // MARK: Erlaubnis

    private func look() {
        guard Self.real else { access = .allowed; return }
        switch AlarmManager.shared.authorizationState {
        case .authorized: access = .allowed
        case .denied: access = .denied
        default: access = .unasked
        }
    }

    /// Fragt nur beim ersten Mal
    func allow() async -> Bool {
        if Self.real { _ = try? await AlarmManager.shared.requestAuthorization() }
        look()
        // Was schon eingestellt war, kommt jetzt gleich dazu
        if access == .allowed { sync() }
        return access == .allowed
    }

    // MARK: Abgleich

    /// Nach jeder Änderung und bei jeder Gelegenheit im Hintergrund. Was schon stimmt, bleibt unangetastet.
    func sync() {
        dirty = true
        guard job == nil else { return }
        job = Task {
            while dirty {
                dirty = false
                await match()
            }
            job = nil
        }
    }

    /// Im Hintergrund kann die App gleich wieder schlafen. Vorher muss alles bei iOS stehen.
    func settled() async { await job?.value }

    private func match() async {
        let app = AppStore.shared
        // Sind die Daten noch nicht lesbar, würde das alle Wecker löschen
        guard app.loaded else { return }
        look()
        let want = Wake.rings(app.data, now: Demo.now)
        guard Self.real else { rings = want; return }
        let w = app.data.settings.wake, on = w.map { $0.work || $0.free || $0.once != nil } ?? false
        // Eingeschaltet, aber nie gefragt: zum Beispiel aus einer Sicherung auf einem neuen iPhone
        if on, access == .unasked, UIApplication.shared.applicationState == .active {
            _ = try? await AlarmManager.shared.requestAuthorization()
            look()
        }
        guard access == .allowed, let all = try? AlarmManager.shared.alarms else { rings = []; return }
        let c = Wake.change(want: want, have: all.compactMap { Wake.Ring($0.id) }, ringing: all.filter { $0.state == .alerting }.compactMap { Wake.Ring($0.id) }, on: on)
        for r in c.drop { try? AlarmManager.shared.cancel(id: r.id) }
        var failed = false
        for r in c.add where !(await plan(r)) { failed = true }
        trouble = failed
        read()
    }

    private func read() {
        guard Self.real else { return }
        rings = ((try? AlarmManager.shared.alarms) ?? []).compactMap { Wake.Ring($0.id) }.filter { $0.kind != .test }.sorted { $0.at < $1.at }
    }

    /// Solange die Seite offen ist: Klingelt er oder schläfst du nach, steht das gleich da
    func follow() async {
        guard Self.real else { return }
        for await _ in AlarmManager.shared.alarmUpdates { read() }
    }

    // MARK: Klingeln

    private func plan(_ r: Wake.Ring) async -> Bool {
        do {
            _ = try await AlarmManager.shared.schedule(id: r.id, configuration: Self.setup(r))
            return true
        } catch {
            PostureLog.shared.add("Wecker nicht angenommen: \(error)")
            return false
        }
    }

    private static func setup(_ r: Wake.Ring) -> AlarmManager.AlarmConfiguration<WakeInfo> {
        let test = r.kind == .test
        let title: LocalizedStringResource = test ? "So klingelt es" : r.kind == .nap ? "Jetzt aber raus" : "Guten Morgen"
        let nap: AlarmButton? = test ? nil : AlarmButton(text: "Noch 9 Minuten", textColor: .white, systemImageName: "zzz")
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: title, secondaryButton: nap, secondaryButtonBehavior: test ? nil : .custom)
        } else {
            alert = AlarmPresentation.Alert(title: title, stopButton: AlarmButton(text: "Aus", textColor: .white, systemImageName: "stop.fill"), secondaryButton: nap, secondaryButtonBehavior: test ? nil : .custom)
        }
        return AlarmManager.AlarmConfiguration(
            countdownDuration: nil, schedule: .fixed(r.at),
            attributes: AlarmAttributes(presentation: AlarmPresentation(alert: alert), metadata: WakeInfo(), tintColor: Ink.gain),
            stopIntent: test ? nil : StopWake(r), secondaryIntent: test ? nil : NapWake(r), sound: .default)
    }

    /// Klingelt in ein paar Sekunden einmal zur Probe
    func test(after seconds: Double) async -> Bool {
        guard await allow() else { return false }
        return Self.real ? await plan(Wake.Ring(.test, Date().addingTimeInterval(seconds))) : true
    }

    /// Ausgemacht heißt: Du bist wach. Die Mitteilung vom Morgen kommt sofort, ohne auf die Fitbit zu warten.
    func stopped(_ id: UUID) async {
        PostureLog.shared.add("Wecker ausgemacht")
        try? AlarmManager.shared.stop(id: id)
        await up()
    }

    /// Der Wecker von heute ist aus, aber iOS hat nichts gesagt. Das passiert, wenn du ihn wegwischst, statt auf den Knopf zu tippen.
    func over() -> Bool {
        let now = Date()
        guard Self.real, access == .allowed, let h = Wake.hour(AppStore.shared.data, on: Day(now)), let all = try? AlarmManager.shared.alarms else { return false }
        let since = now.timeIntervalSince(Bedtime.date(h, Day(now)))
        return since > 0 && since < 3 * 3600 && !all.contains { a in Wake.Ring(a.id).map { $0.kind == .nap || $0.kind == .wake && $0.at <= now } ?? false }
    }

    /// Auch von Hand, wenn nach „Noch 9 Minuten“ schon alles wach ist
    func up() async {
        read()
        for r in rings where r.kind == .nap { try? AlarmManager.shared.cancel(id: r.id) }
        await AppStore.shared.tell(rose: true)
        sync()
        await settled()
    }

    /// Nochmal neun Minuten. Erst wenn der neue Wecker steht, geht der alte aus. Klappt das nicht, klingelt es lieber weiter, als dass du verschläfst.
    func napped(_ id: UUID) async {
        guard await plan(Wake.Ring(.nap, Date().addingTimeInterval(Wake.nap * 60))) else { return }
        PostureLog.shared.add("Wecker: noch 9 Minuten")
        try? AlarmManager.shared.stop(id: id)
        read()
    }
}

/// Mehr als Titel und Knöpfe braucht die Anzeige nicht
struct WakeInfo: AlarmMetadata {}

struct StopWake: LiveActivityIntent {
    static let title: LocalizedStringResource = "Wecker aus"
    static let isDiscoverable = false
    /// Läuft im Hintergrund, auch bei gesperrtem iPhone, ohne dass Ascend aufgeht
    static let supportedModes: IntentModes = .background
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Kennung") var ring: String

    init() {}
    init(_ r: Wake.Ring) { ring = r.id.uuidString }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: ring) { await AlarmService.shared.stopped(id) }
        return .result()
    }
}

struct NapWake: LiveActivityIntent {
    static let title: LocalizedStringResource = "Noch 9 Minuten"
    static let isDiscoverable = false
    /// Läuft im Hintergrund, auch bei gesperrtem iPhone, ohne dass Ascend aufgeht
    static let supportedModes: IntentModes = .background
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Kennung") var ring: String

    init() {}
    init(_ r: Wake.Ring) { ring = r.id.uuidString }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: ring) { await AlarmService.shared.napped(id) }
        return .result()
    }
}
