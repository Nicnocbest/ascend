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
    private(set) var status: Status = .unknown
    private(set) var lastSync: Date?

    @ObservationIgnored private let store = HKHealthStore()

    private var types: Set<HKObjectType> {
        [HKQuantityType(.restingHeartRate), HKQuantityType(.respiratoryRate), HKQuantityType(.heartRateVariabilitySDNN),
         HKQuantityType(.stepCount), HKCategoryType(.sleepAnalysis)]
    }

    /// Fragt nach Zugriff und holt danach alles. Beim ersten Mal bis zu 180 Tage zurück.
    func connect(_ app: AppStore, days: Int = 180) async {
        guard HKHealthStore.isHealthDataAvailable() else { status = .blocked; return }
        status = .working
        do {
            try await store.requestAuthorization(toShare: [], read: types)
        } catch {
            status = .blocked
            return
        }
        await sync(app, days: days)
    }

    /// Holt die letzten Tage, ohne nochmal zu fragen
    func refresh(_ app: AppStore) async {
        guard UserDefaults.standard.bool(forKey: "healthConnected") else { return }
        await sync(app, days: 14)
    }

    private func sync(_ app: AppStore, days: Int) async {
        let today = Day.today
        var out: [Day: HealthDay] = [:]
        let bpm = HKUnit.count().unitDivided(by: .minute())
        for (day, v) in await daily(.restingHeartRate, bpm, .discreteAverage, days) { out[day, default: HealthDay()].restingHR = v }
        for (day, v) in await daily(.respiratoryRate, bpm, .discreteAverage, days) { out[day, default: HealthDay()].respiration = v }
        for (day, v) in await daily(.heartRateVariabilitySDNN, .secondUnit(with: .milli), .discreteAverage, days) { out[day, default: HealthDay()].hrv = v }
        for (day, v) in await daily(.stepCount, .count(), .cumulativeSum, days) { out[day, default: HealthDay()].steps = v }
        for (day, v) in await sleep(days) { out[day, default: HealthDay()].sleep = v }
        out = out.filter { $0.key <= today }
        app.mergeHealth(out)
        let good = out.values.contains { $0.restingHR != nil || $0.sleep != nil }
        status = good ? .connected : .empty
        if good { UserDefaults.standard.set(true, forKey: "healthConnected") }
        lastSync = Date()
    }

    private func daily(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ option: HKStatisticsOptions, _ days: Int) async -> [Day: Double] {
        let cal = Calendar.current
        let end = Date(), start = cal.startOfDay(for: cal.date(byAdding: .day, value: -days, to: end)!)
        let q = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(id), predicate: HKQuery.predicateForSamples(withStart: start, end: end)),
            options: option, anchorDate: start, intervalComponents: DateComponents(day: 1))
        guard let r = try? await q.result(for: store) else { return [:] }
        var out: [Day: Double] = [:]
        r.enumerateStatistics(from: start, to: end) { s, _ in
            let v = option == .cumulativeSum ? s.sumQuantity() : s.averageQuantity()
            if let v { out[Day(s.startDate)] = v.doubleValue(for: unit) }
        }
        return out
    }

    private func sleep(_ days: Int) async -> [Day: Double] {
        let start = Calendar.current.date(byAdding: .day, value: -days - 1, to: Date())!
        let q = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: HKQuery.predicateForSamples(withStart: start, end: nil))],
            sortDescriptors: [SortDescriptor(\.startDate)])
        guard let samples = try? await q.result(for: store) else { return [:] }
        let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        return SleepMath.perDay(samples.filter { asleep.contains($0.value) }.map { ($0.startDate, $0.endDate) })
    }
}

enum SleepMath {
    /// Fasst überlappende Abschnitte zusammen. Eine Nacht zählt zu dem Tag, an dem du aufwachst.
    static func perDay(_ parts: [(Date, Date)]) -> [Day: Double] {
        var merged: [(Date, Date)] = []
        for p in parts.sorted(by: { $0.0 < $1.0 }) where p.1 > p.0 {
            if let l = merged.last, p.0 <= l.1 { merged[merged.count - 1].1 = max(l.1, p.1) } else { merged.append(p) }
        }
        var out: [Day: Double] = [:]
        // Ab 18 Uhr gehört der Schlaf schon zum nächsten Morgen
        for (a, b) in merged { out[Day(a.addingTimeInterval(6 * 3600)), default: 0] += b.timeIntervalSince(a) / 3600 }
        return out.filter { $0.value >= 1 && $0.value <= 18 }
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
        var out: [Day: HealthDay] = [:]
        if kind == .schlaf {
            for (d, h) in SleepMath.perDay(Array(zip(starts, ends))) { out[d, default: HealthDay()].sleep = h }
        } else {
            var sums: [Day: [Double]] = [:]
            for (v, s) in zip(values, starts) where v > 0 { sums[Day(s), default: []].append(v) }
            for (d, v) in sums {
                let m = v.reduce(0, +) / Double(v.count)
                if kind == .puls { out[d, default: HealthDay()].restingHR = m } else { out[d, default: HealthDay()].respiration = m }
            }
        }
        AppStore.shared.mergeHealth(out)
        AppStore.shared.save()
        return .result()
    }
}
