import AppIntents
import Foundation
import HealthKit
import Observation

/// Liest deine Fitbit-Werte aus Apple Health. Google Health schreibt sie dort hinein.
@MainActor
@Observable
final class HealthService {
    enum Status: Equatable {
        case unknown, working, connected
        /// Die App wurde ohne Health-Berechtigung signiert
        case blocked
        case empty
    }

    static let shared = HealthService()
    /// So weit geht es beim vollen Abgleich zurück
    private static let far = 180
    /// Wann zuletzt ganz zurück geschaut wurde. Neuer Name seit 1.4, damit auch die alten Nächte einmal ihre Schlafphasen bekommen.
    private static let full = "healthFull14"

    private(set) var status: Status = UserDefaults.standard.bool(forKey: "healthConnected") ? .connected : .unknown
    private(set) var lastSync: Date?
    /// Wann zuletzt neue Werte ankamen, nicht nur nachgesehen wurde
    private(set) var arrived: Date? = {
        // Nur für Screenshots: vor so vielen Stunden
        if Demo.isOn { return Demo.value("-news").flatMap(Double.init).map { Demo.now.addingTimeInterval(-$0 * 3600) } }
        let t = UserDefaults.standard.double(forKey: "healthNews")
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }()
    /// iOS weckt Ascend, sobald etwas Neues da ist. Fehlt der Installation das Recht dazu, bleibt es beim Nachsehen beim Öffnen.
    var delivers = Demo.isOn

    @ObservationIgnored private let reader = HealthReader()
    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var counting: Task<Void, Never>?
    @ObservationIgnored private var again: Task<Void, Never>?

    /// Fragt nach Zugriff und holt danach alles. Beim ersten Mal bis zu 180 Tage zurück.
    func connect(_ app: AppStore, days: Int = 180) async {
        guard status != .working else { return }
        guard HKHealthStore.isHealthDataAvailable() else { status = .blocked; return }
        let before = status
        status = .working
        guard let allowed = await reader.ask() else { status = before; return }
        guard allowed else { status = .blocked; return }
        UserDefaults.standard.set(true, forKey: "healthAsked")
        // Erst die letzten Tage, dann ist heute sofort da
        await sync(app, days: min(days, 14))
        // Keine Antwort: so weiter wie vorher
        if status == .working { status = before == .connected ? .connected : .empty }
        if status == .connected { await sync(app, days: days) }
        others(app, days: days)
        Background.shared.start()
    }

    /// Holt beim Öffnen die letzten Tage, ohne nochmal zu fragen. heard: Apple Health hat gemeldet, dass es etwas Neues gibt.
    func refresh(_ app: AppStore, heard: Bool = false) async {
        let d = UserDefaults.standard
        guard status != .working, d.bool(forKey: "healthAsked") else { return }
        if let running { await running.value }
        if let l = lastSync {
            let ago = Date().timeIntervalSince(l)
            if heard {
                if ago < 5 { try? await Task.sleep(for: .seconds(5 - ago)) }
            } else if ago < (waiting(app) ? 5 : 60) {
                // Fehlt die Nacht noch, kommst du vielleicht gerade aus Google Health zurück. Sonst reicht einmal pro Minute.
                return
            }
        }
        await sync(app, days: 14)
        others(app, days: 14)
        look(app)
        // Google Health liefert alte Nächte erst nach und nach. Ganz zurück geht es alle sechs Stunden, am Anfang öfter.
        let few = app.data.health.values.filter { $0.restingHR != nil }.count < HealthBaseline.needed
        if status == .connected, Date().timeIntervalSince1970 - d.double(forKey: Self.full) > (few ? 600 : 6 * 3600) {
            await sync(app, days: Self.far)
        }
    }

    /// Im Hintergrund nur das Nötigste: die letzten Nächte und ein gerade beendetes Training. Schritte und alles von früher holt das nächste Öffnen.
    /// false: Apple Health hat nicht geantwortet, meistens weil das iPhone gesperrt ist.
    func wake(_ app: AppStore, nights: Bool, training: Bool) async -> Bool {
        if training, let w = await reader.strength(now: Date()) { app.strengthFound(ended: w.end, minutes: w.minutes) }
        return nights ? await sync(app, days: 3, quick: true) : true
    }

    /// Wann du dich seitdem bewegt hast, laut Fitbit oder iPhone
    func moves(since: Date, _ now: Date) async -> [Date] {
        guard UserDefaults.standard.bool(forKey: "healthAsked") else { return [] }
        return await reader.moves(since: since, now)
    }

    private func waiting(_ app: AppStore) -> Bool { app.data.health[Day.today.iso]?.sleep == nil }

    /// Google Health schreibt manchmal erst, wenn du schon wieder hier bist. Fehlt morgens die Nacht, noch zweimal nachsehen.
    private func look(_ app: AppStore) {
        again?.cancel()
        again = Task { [weak self] in
            for pause in [15.0, 45] {
                try? await Task.sleep(for: .seconds(pause))
                guard let self, !Task.isCancelled, self.status == .connected, self.waiting(app),
                      (5..<14).contains(Calendar.current.component(.hour, from: Date())) else { return }
                await self.sync(app, days: 14)
            }
        }
    }

    /// Immer nur ein Abgleich gleichzeitig. Er läuft weiter, auch wenn du die Seite verlässt.
    /// quick: im Hintergrund, da bleibt der Stand der Verbindung, wie er ist. false: keine Antwort
    @discardableResult
    private func sync(_ app: AppStore, days: Int, quick: Bool = false) async -> Bool {
        while let r = running { await r.value }
        var ok = false
        let t = Task {
            ok = await self.nights(app, days: days, quick: quick)
            // Erst eintragen, dann melden: Kommt die Erinnerung noch, steht die Nacht schon drin
            await app.tell()
            self.running = nil
        }
        running = t
        await t.value
        return ok
    }

    private func nights(_ app: AppStore, days: Int, quick: Bool) async -> Bool {
        let now = Date(), reader = reader, known = app.data.health[Day(now).iso]?.sleep
        let got = await Task.detached(priority: .userInitiated) { await reader.nights(days: days, known: known, now: now) }.value
        // Gesperrt oder keine Antwort: Alles bleibt, wie es war
        guard let got, app.loaded else { return false }
        let d = UserDefaults.standard
        if put(app, got.days) {
            let at = Date()
            arrived = at
            d.set(at.timeIntervalSince1970, forKey: "healthNews")
            // Im Hintergrund kann iOS die App sofort wieder beenden
            app.save()
            Notifier.schedule(app.data)
        }
        if quick { return true }
        lastSync = Date()
        if got.sure, days >= Self.far { d.set(now.timeIntervalSince1970, forKey: Self.full) }
        if got.any {
            status = .connected
            d.set(true, forKey: "healthConnected")
        } else if got.sure {
            // In den letzten Tagen nichts dabei. Erst ganz zurück schauen, bevor es heißt, da ist nichts.
            if days < Self.far { return await nights(app, days: Self.far, quick: false) }
            status = .empty
            d.set(false, forKey: "healthConnected")
        }
        return true
    }

    /// Training und Schritte laufen nebenher. Schritte bleiben auf manchen iPhones hängen und dürfen die Nacht nicht aufhalten.
    private func others(_ app: AppStore, days: Int) {
        let now = Date(), reader = reader
        Task { if let w = await reader.strength(now: now) { app.strengthFound(ended: w.end, minutes: w.minutes) } }
        guard counting == nil else { return }
        counting = Task {
            _ = self.put(app, await reader.steps(days: days, now: now))
            self.counting = nil
        }
    }

    /// Nur, was sich geändert hat, sonst würde die App bei jedem Öffnen alles neu speichern. false: Es war nichts Neues dabei.
    private func put(_ app: AppStore, _ days: [Day: HealthDay]) -> Bool {
        let new = days.filter { day, new in
            let old = app.data.health[day.iso] ?? HealthDay()
            var h = old
            h.merge(new)
            return h != old
        }
        app.mergeHealth(new)
        return !new.isEmpty
    }
}

/// Alles, was mit Apple Health redet. Läuft nie auf dem Hauptthread, und jede Frage hat ein Zeitlimit.
private struct HealthReader: @unchecked Sendable {
    let store = HKHealthStore()

    private static let perMinute = HKUnit.count().unitDivided(by: .minute())

    private var types: Set<HKObjectType> {
        [HKQuantityType(.restingHeartRate), HKQuantityType(.respiratoryRate), HKQuantityType(.heartRateVariabilitySDNN),
         HKQuantityType(.stepCount), HKCategoryType(.sleepAnalysis), HKObjectType.workoutType()]
    }

    /// Fragt nach den Leserechten. false: Die App darf Apple Health gar nicht benutzen. nil: Es kam keine Antwort.
    func ask() async -> Bool? {
        do {
            try await Patience.wait(300) { try await store.requestAuthorization(toShare: [], read: types) }
            return true
        } catch {
            let code = (error as? HKError)?.code
            return error is Patience.Late || code == .errorDatabaseInaccessible || code == .errorUserCanceled ? nil : false
        }
    }

    /// nil heißt: keine Antwort. Gibt es nur keine Werte, kommt eine leere Liste.
    private func query<T>(_ seconds: Double, _ work: @escaping @Sendable () async throws -> T) async -> T? {
        for turn in 0..<3 {
            do { return try await Patience.wait(seconds, work) } catch {
                // Direkt nach dem Entsperren ist der Speicher manchmal noch einen Moment zu
                guard turn < 2, (error as? HKError)?.code == .errorDatabaseInaccessible else { return nil }
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
        return nil
    }

    // MARK: Nächte

    struct Nights {
        var days: [Day: HealthDay]
        /// Es gibt überhaupt Werte
        var any: Bool
        /// Schlaf und Puls wurden beide beantwortet
        var sure: Bool
    }

    func nights(days: Int, known: Double?, now: Date) async -> Nights? {
        let today = Day(now), first = today - days, wait = days > 30 ? 40.0 : days > 3 ? 12 : 8
        // Einen Tag früher anfangen, sonst fehlt der ersten Nacht der Abend und sie sähe zu kurz aus
        let start = Calendar.current.startOfDay(for: (first - 1).date)
        async let s = sleep(since: start, wait)
        async let p = values(.restingHeartRate, Self.perMinute, 30...130, since: start, wait)
        async let b = values(.respiratoryRate, Self.perMinute, 5...40, since: start, wait)
        async let v = values(.heartRateVariabilitySDNN, .secondUnit(with: .milli), 1...300, since: start, wait)
        let parts = await s, pulse = await p
        guard parts != nil || pulse != nil else { return nil }
        let nights = SleepMath.nights(parts ?? [])
        var whole = true
        if let n = nights[today] {
            whole = SleepMath.whole(n, known: known, moves: [], now: now)
            if !whole { whole = SleepMath.whole(n, known: known, moves: await moves(since: n.end, now), now: now) }
        }
        let out = HealthDays.build(nights: nights, whole: whole, pulse: pulse ?? [], breath: await b ?? [], hrv: await v ?? [], first: first, now: now)
        return Nights(days: out, any: !nights.isEmpty || pulse?.isEmpty == false, sure: parts != nil && pulse != nil)
    }

    private func sleep(since: Date, _ seconds: Double) async -> [SleepPart]? {
        await query(seconds) {
            let q = HKSampleQueryDescriptor(
                predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: HKQuery.predicateForSamples(withStart: since, end: nil))],
                sortDescriptors: [SortDescriptor(\.startDate)])
            return try await q.result(for: store).map {
                SleepPart(start: $0.startDate, end: $0.endDate, kind: Self.kind($0.value), source: $0.sourceRevision.source.bundleIdentifier, zone: Self.zone($0))
            }
        }
    }

    private static func kind(_ value: Int) -> SleepPart.Kind {
        guard let v = HKCategoryValueSleepAnalysis(rawValue: value) else { return .bed }
        switch v {
        case .asleepCore: return .stage
        case .asleepDeep: return .deep
        case .asleepREM: return .rem
        case .asleepUnspecified: return .asleep
        case .awake: return .awake
        default: return .bed
        }
    }

    /// Manche Apps schreiben einfach immer Weltzeit dazu. Das ist kein Ort.
    private static func zone(_ s: HKSample) -> TimeZone? {
        guard let id = s.metadata?[HKMetadataKeyTimeZone] as? String, let z = TimeZone(identifier: id) else { return nil }
        return z.secondsFromGMT() == 0 && !id.hasPrefix("Europe/") && !id.hasPrefix("Atlantic/") ? nil : z
    }

    private func values(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ likely: ClosedRange<Double>, since: Date, _ seconds: Double) async -> [HealthSample]? {
        await query(seconds) {
            let q = HKSampleQueryDescriptor(
                predicates: [.quantitySample(type: HKQuantityType(id), predicate: HKQuery.predicateForSamples(withStart: since, end: nil))],
                sortDescriptors: [SortDescriptor(\.startDate)])
            let all = try await q.result(for: store).map {
                HealthSample(start: $0.startDate, end: $0.endDate, value: $0.quantity.doubleValue(for: unit), source: $0.sourceRevision.source.bundleIdentifier)
            }
            return all.filter { likely.contains($0.value) }
        }
    }

    /// Wann du dich seit dem Aufwachen bewegt hast
    func moves(since: Date, _ now: Date) async -> [Date] {
        let l: [Date]? = await query(8) {
            let q = HKSampleQueryDescriptor(
                predicates: [.quantitySample(type: HKQuantityType(.stepCount), predicate: HKQuery.predicateForSamples(withStart: since, end: now))],
                sortDescriptors: [SortDescriptor(\.startDate)])
            return try await q.result(for: store).flatMap { [$0.startDate, $0.endDate] }
        }
        return l ?? []
    }

    // MARK: Schritte und Training

    /// Schritte zählt Apple Health selbst zusammen, damit iPhone und Fitbit nicht doppelt zählen
    func steps(days: Int, now: Date) async -> [Day: HealthDay] {
        let start = Calendar.current.startOfDay(for: (Day(now) - days).date)
        let l: [HealthSample]? = await query(days > 30 ? 40 : 12) {
            let q = HKStatisticsCollectionQueryDescriptor(
                predicate: .quantitySample(type: HKQuantityType(.stepCount), predicate: HKQuery.predicateForSamples(withStart: start, end: now)),
                options: .cumulativeSum, anchorDate: start, intervalComponents: DateComponents(day: 1))
            return try await q.result(for: store).statistics().compactMap { s in
                s.sumQuantity().map { HealthSample(start: s.startDate, end: s.endDate, value: $0.doubleValue(for: .count())) }
            }
        }
        var out: [Day: HealthDay] = [:]
        // Die Mitte des Tages bleibt auch bei der Zeitumstellung am richtigen Tag
        for s in l ?? [] { out[Day(s.middle)] = HealthDay(steps: s.value) }
        return out
    }

    /// Ein Krafttraining, das gerade erst vorbei ist. Nur eindeutige Arten, sonst käme die Erinnerung auch nach dem Fußball.
    func strength(now: Date) async -> HealthWorkout? {
        let strong: Set<HKWorkoutActivityType> = [.traditionalStrengthTraining, .functionalStrengthTraining, .coreTraining]
        let l: [HealthWorkout]? = await query(12) {
            let q = HKSampleQueryDescriptor(
                predicates: [.workout(HKQuery.predicateForSamples(withStart: now.addingTimeInterval(-3 * 3600), end: nil))],
                sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)])
            return try await q.result(for: store).map { w in
                let time = w.duration > 0 ? w.duration : w.endDate.timeIntervalSince(w.startDate)
                return HealthWorkout(end: w.endDate, minutes: Int(time / 60), strength: strong.contains(w.workoutActivityType), source: w.sourceRevision.source.bundleIdentifier)
            }
        }
        return HealthDays.strength(l ?? [], own: Bundle.main.bundleIdentifier ?? "", now: now)
    }
}

// MARK: Weg über die Kurzbefehle-App, falls Apple Health für die App gesperrt ist

enum HealthKind: String, AppEnum {
    case puls, atmung, schlaf
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Messwert"
    static let caseDisplayRepresentations: [HealthKind: DisplayRepresentation] = [
        .puls: "Ruhepuls", .atmung: "Atemfrequenz", .schlaf: "Schlaf",
    ]
}

struct ImportHealthIntent: AppIntent {
    static let title: LocalizedStringResource = "Messwerte übernehmen"
    static let description = IntentDescription("Übergibt Werte aus Apple Health an Ascend.")
    static let openAppWhenRun = false

    @Parameter(title: "Art") var kind: HealthKind
    @Parameter(title: "Werte", default: []) var values: [Double]
    @Parameter(title: "Beginn") var starts: [Date]
    @Parameter(title: "Ende", default: []) var ends: [Date]

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$kind) übernehmen") {
            \.$values
            \.$starts
            \.$ends
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let app = AppStore.shared, now = Date(), today = Day(now)
        var out: [Day: HealthDay] = [:]
        let samples = zip(values, starts).filter { $0.0 > 0 }.map { HealthSample(start: $0.1, end: $0.1, value: $0.0) }
        switch kind {
        case .schlaf:
            let known = app.data.health[today.iso]?.sleep
            for (d, n) in SleepMath.nights(zip(starts, ends).map { SleepPart(start: $0.0, end: $0.1) }) where d <= today {
                // Auch hier zählt eine halbe Nacht noch nicht
                if d < today || SleepMath.whole(n, known: known, moves: [], now: now) { out[d] = n.record }
            }
        case .puls:
            for (d, v) in HealthDays.pulse(samples) { out[d] = HealthDay(restingHR: v) }
        case .atmung:
            for (d, v) in HealthDays.night(samples) { out[d] = HealthDay(respiration: v) }
        }
        app.mergeHealth(out)
        app.save()
        return .result()
    }
}
