import BackgroundTasks
import Foundation
import HealthKit
import UIKit

/// Apple Health meldet sich, sobald Google Health etwas Neues hineinschreibt. iOS startet Ascend dafür kurz im Hintergrund, ganz ohne Fenster.
/// So merkt es auch, wann du aufgestanden bist. Klappt das Lesen nicht, weil das iPhone noch gesperrt ist, sieht es kurz danach nochmal nach.
@MainActor
final class Background {
    static let shared = Background()

    private enum Kind: CaseIterable, Sendable {
        case sleep, pulse, training, steps

        var type: HKSampleType {
            switch self {
            case .sleep: return HKCategoryType(.sleepAnalysis)
            case .pulse: return HKQuantityType(.restingHeartRate)
            case .training: return HKObjectType.workoutType()
            case .steps: return HKQuantityType(.stepCount)
            }
        }

        /// Den Ruhepuls rechnet die Fitbit den ganzen Tag über nach. Einmal pro Stunde reicht, das spart Akku. Schritte gibt es bei iOS nicht öfter.
        var often: HKUpdateFrequency { self == .pulse || self == .steps ? .hourly : .immediate }
    }

    /// Die Antwort an iOS. Sie geht genau einmal raus und spätestens nach 15 Sekunden, egal was sonst hängt.
    /// Bleibt sie ein paar Mal aus, weckt iOS die App nie wieder.
    private final class Reply: @unchecked Sendable {
        private let lock = NSLock()
        private var run: (() -> Void)?

        init(_ run: @escaping () -> Void) {
            self.run = run
            Task.detached {
                try? await Task.sleep(for: .seconds(15))
                self.send()
            }
        }

        func send() {
            let r = lock.withLock { () -> (() -> Void)? in
                defer { run = nil }
                return run
            }
            r?()
        }
    }

    private let store = HKHealthStore()
    /// Eine Abfrage pro Art. Sie muss leben, solange die App läuft.
    private var queries: [Kind: HKObserverQuery] = [:]
    /// Diese Abfragen haben sich schon einmal gemeldet
    private var greeted: Set<Kind> = []
    /// Was noch zu holen ist. false: nur der Gruß beim Anmelden. Der kommt immer, auch wenn es nichts Neues gibt.
    private var news: [Kind: Bool] = [:]
    private var replies: [Reply] = []
    private var job: Task<Void, Never>?
    private var again: Task<Void, Never>?
    /// Was sich nicht lesen ließ, weil das iPhone gesperrt war
    private var owed: Set<Kind> = []
    private var time = UIBackgroundTaskIdentifier.invalid

    private init() {
        NotificationCenter.default.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil, queue: nil) { _ in
            MainActor.assumeIsolated { Background.shared.unlocked() }
        }
    }

    /// iOS will schon beim Start wissen, was es im Hintergrund aufrufen darf
    func register() {
        guard !Demo.isOn else { return }
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.look, using: .main) { t in MainActor.assumeIsolated { Background.shared.peek(t) } }
    }

    private static let look = "de.nicnocc.ascend.morgen"

    /// Solange heute noch niemand weiß, ob du wach bist, nochmal nachsehen. Wann genau, entscheidet iOS.
    func later() {
        let app = AppStore.shared, now = Date(), day = Day(now)
        guard !Demo.isOn, app.loaded, app.data.settings.morningReminder, News.waits(app.data), UserDefaults.standard.bool(forKey: "healthAsked") else { return }
        let morning = Bedtime.date(Bedtime.wake(app.data, on: day).hour, day), open = Rise.known(app.data, day) == nil && now < morning.addingTimeInterval(5 * 3600)
        let next = open ? day : day + 1
        let r = BGAppRefreshTaskRequest(identifier: Self.look)
        r.earliestBeginDate = max(now.addingTimeInterval(8 * 60), Bedtime.date(Bedtime.wake(app.data, on: next).hour, next).addingTimeInterval(10 * 60))
        try? BGTaskScheduler.shared.submit(r)
    }

    private func peek(_ t: BGTask) {
        // iOS will genau eine Antwort, spätestens wenn die Zeit um ist
        let reply = Reply { t.setTaskCompleted(success: true) }
        t.expirationHandler = { reply.send() }
        Task {
            await fetch([.sleep, .steps])
            later()
            reply.send()
        }
    }

    /// Bei jedem Start und jedem Öffnen aufrufen. Was schon läuft, läuft einfach weiter.
    func start() {
        guard !Demo.isOn, HKHealthStore.isHealthDataAvailable(), UserDefaults.standard.bool(forKey: "healthAsked") else { return }
        for k in Kind.allCases where queries[k] == nil { watch(k) }
    }

    private func watch(_ k: Kind) {
        let q = HKObserverQuery(sampleType: k.type, predicate: nil) { q, done, error in
            let reply = Reply(done), shut = (error as? HKError)?.code == .errorDatabaseInaccessible
            Task { @MainActor in
                if error == nil { Background.shared.heard(k, reply) } else { Background.shared.failed(k, q, reply, locked: shut) }
            }
        }
        queries[k] = q
        store.execute(q)
        store.enableBackgroundDelivery(for: k.type, frequency: k.often) { ok, _ in
            // Ohne das Recht in der Installation kommt hier ein Nein. Dann sieht Ascend wie bisher beim Öffnen nach.
            Task { @MainActor in if k == .sleep { HealthService.shared.delivers = ok } }
        }
    }

    /// Nach einem Fehler meldet sich eine Abfrage nicht mehr, deshalb kommt später eine neue
    private func failed(_ k: Kind, _ q: HKObserverQuery, _ reply: Reply, locked: Bool) {
        reply.send()
        store.stop(q)
        if queries[k] === q { queries[k] = nil; greeted.remove(k) }
        if locked { later() }
        guard locked, again == nil else { return }
        // Schläft die App inzwischen, läuft das weiter, sobald iOS sie das nächste Mal weckt
        again = Task {
            try? await Task.sleep(for: .seconds(20))
            again = nil
            start()
        }
    }

    private func unlocked() {
        start()
        guard !owed.isEmpty else { return }
        for k in owed { news[k] = true }
        owed = []
        run()
    }

    private func heard(_ k: Kind, _ reply: Reply) {
        news[k] = !greeted.insert(k).inserted || news[k] == true
        replies.append(reply)
        run()
    }

    /// Nacht, Puls und Training kommen oft im selben Moment. Kurz sammeln, dann reicht ein Abgleich für alle.
    private func run() {
        guard job == nil else { return }
        time = UIApplication.shared.beginBackgroundTask(withName: "Apple Health") { MainActor.assumeIsolated { Background.shared.letGo() } }
        job = Task {
            try? await Task.sleep(for: .seconds(1))
            while !news.isEmpty {
                let now = news, all = replies
                news = [:]
                replies = []
                if UIApplication.shared.applicationState == .background {
                    await fetch(Set(now.keys))
                } else {
                    // Ist die App offen, eilt nur die Antwort
                    all.forEach { $0.send() }
                    // Beim Öffnen sieht sie ohnehin selbst nach, der Gruß bringt da nichts Neues
                    if now.contains(where: { $0.key != .steps && $0.value }) { await HealthService.shared.refresh(AppStore.shared, heard: true) }
                }
                all.forEach { $0.send() }
            }
            job = nil
            letGo()
        }
    }

    /// Fertig, oder iOS will die Zeit zurück. Wer dann nicht loslässt, wird beendet.
    private func letGo() {
        guard time != .invalid else { return }
        UIApplication.shared.endBackgroundTask(time)
        time = .invalid
    }

    private func fetch(_ kinds: Set<Kind>) async {
        let app = AppStore.shared
        app.refreshDay()
        // Bei jeder Gelegenheit: So reicht der Wecker immer wieder acht Tage voraus
        AlarmService.shared.sync()
        await AlarmService.shared.settled()
        if app.loaded, Rise.known(app.data, app.today) == nil, AlarmService.shared.over() { await app.tell(rose: true) }
        // Schritte sind nur ein Zeichen, dass du auf bist. Weiß Ascend das schon oder ist der Morgen vorbei, gibt es nichts zu tun.
        let curious = app.loaded && News.waits(app.data) && Rise.known(app.data, app.today) == nil && Rise.hours.contains(Calendar.current.component(.hour, from: Date()))
        let nights = kinds.contains(.sleep) || kinds.contains(.pulse) || curious
        guard nights || kinds.contains(.training) || !app.loaded else { return }
        // Nach einem Neustart sind deine Daten zu, bis du das iPhone einmal entsperrst. Bis dahin nichts anfassen und nichts melden.
        guard app.loaded, await HealthService.shared.wake(app, nights: nights, training: kinds.contains(.training)) else { owed.formUnion(kinds); later(); return }
        await Notifier.settled()
    }
}
