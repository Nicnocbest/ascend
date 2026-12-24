// Attrappe von HealthKit mit Speicher im RAM. Signaturen nach developer.apple.com (Notizen), damit Health.swift geprüft und durchgespielt werden kann.
@_exported import Foundation

public final class Fake: @unchecked Sendable {
    public static let shared = Fake()
    private let lock = NSLock()
    public var samples: [HKSample] = []
    /// Fehler beim Fragen nach den Rechten, sonst nil
    public var denied: HKError?
    /// Diese Arten antworten nie
    public var hang: Set<String> = []
    /// So viele Fragen lang ist der Speicher noch gesperrt
    public var locked = 0
    public var delay = 0.01
    public var log: [String] = []
    public var onMain = 0
    public var ignoresCancel = true
    public func note(_ s: String) { lock.lock(); log.append(s); if Thread.isMainThread { onMain += 1 }; lock.unlock() }
    public func isLocked() -> Bool { lock.lock(); defer { lock.unlock() }; if locked > 0 { locked -= 1; return true }; return false }
    public var busy = 0
    func count(_ n: Int) { lock.lock(); busy += n; lock.unlock() }
    func answer(_ type: String) async throws {
        note(type)
        if hang.contains(type) { await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in Fake.forever.append(c) } }
        try? await Task.sleep(for: .seconds(delay))
        if isLocked() { throw HKError(.errorDatabaseInaccessible) }
    }
    nonisolated(unsafe) static var forever: [CheckedContinuation<Void, Never>] = []
}

open class HKObjectType: NSObject, @unchecked Sendable {
    public let identifier: String
    init(id: String) { identifier = id }
    public class func workoutType() -> HKWorkoutType { HKWorkoutType(id: "HKWorkoutTypeIdentifier") }
    open override var hash: Int { identifier.hashValue }
    open override func isEqual(_ o: Any?) -> Bool { (o as? HKObjectType)?.identifier == identifier }
}
open class HKSampleType: HKObjectType, @unchecked Sendable {}
public final class HKQuantityType: HKSampleType, @unchecked Sendable { public convenience init(_ i: HKQuantityTypeIdentifier) { self.init(id: i.rawValue) } }
public final class HKCategoryType: HKSampleType, @unchecked Sendable { public convenience init(_ i: HKCategoryTypeIdentifier) { self.init(id: i.rawValue) } }
public final class HKWorkoutType: HKSampleType, @unchecked Sendable {}
public struct HKQuantityTypeIdentifier: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let restingHeartRate = Self(rawValue: "restingHeartRate"), respiratoryRate = Self(rawValue: "respiratoryRate")
    public static let heartRateVariabilitySDNN = Self(rawValue: "heartRateVariabilitySDNN"), stepCount = Self(rawValue: "stepCount")
}
public struct HKCategoryTypeIdentifier: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let sleepAnalysis = Self(rawValue: "sleepAnalysis")
}
public enum HKMetricPrefix: Int, Sendable { case none, milli }
public final class HKUnit: NSObject {
    let name: String
    init(name: String) { self.name = name }
    public class func count() -> Self { Self(name: "count") }
    public class func minute() -> Self { Self(name: "min") }
    public class func secondUnit(with p: HKMetricPrefix) -> Self { Self(name: "ms") }
    public func unitDivided(by u: HKUnit) -> HKUnit { HKUnit(name: name + "/" + u.name) }
}
public final class HKQuantity: NSObject {
    let unit: String, value: Double
    public init(unit: HKUnit, doubleValue: Double) { self.unit = unit.name; value = doubleValue }
    /// Wie auf dem iPhone: eine falsche Einheit ist ein Absturz
    public func doubleValue(for u: HKUnit) -> Double { precondition(u.name == unit, "Einheit \(u.name) passt nicht zu \(unit)"); return value }
}
public final class HKSource: NSObject, @unchecked Sendable {
    public let bundleIdentifier: String, name: String
    public init(_ b: String) { bundleIdentifier = b; name = b }
}
public final class HKSourceRevision: NSObject, @unchecked Sendable { public let source: HKSource; public let version: String?; public init(source: HKSource, version: String?) { self.source = source; self.version = version } }
public let HKMetadataKeyTimeZone = "HKTimeZone"
open class HKObject: NSObject, @unchecked Sendable { public var metadata: [String: Any]?; public let sourceRevision: HKSourceRevision; init(source: String) { sourceRevision = HKSourceRevision(source: HKSource(source), version: "5.14.2") } }
open class HKSample: HKObject, @unchecked Sendable {
    public let startDate: Date, endDate: Date, sampleType: HKSampleType
    init(_ t: HKSampleType, _ a: Date, _ b: Date, _ s: String) { sampleType = t; startDate = a; endDate = b; super.init(source: s) }
}
public final class HKQuantitySample: HKSample, @unchecked Sendable {
    public let quantity: HKQuantity
    public init(_ t: HKQuantityTypeIdentifier, _ q: HKQuantity, _ a: Date, _ b: Date, _ s: String) { quantity = q; super.init(HKQuantityType(t), a, b, s) }
}
public final class HKCategorySample: HKSample, @unchecked Sendable {
    public let value: Int
    public init(_ v: HKCategoryValueSleepAnalysis, _ a: Date, _ b: Date, _ s: String) { value = v.rawValue; super.init(HKCategoryType(.sleepAnalysis), a, b, s) }
}
public enum HKCategoryValueSleepAnalysis: Int, Sendable { case inBed = 0, asleepUnspecified, awake, asleepCore, asleepDeep, asleepREM }
public enum HKWorkoutActivityType: UInt, Sendable { case soccer = 41, walking = 52, coreTraining = 59, functionalStrengthTraining = 20, traditionalStrengthTraining = 50, crossTraining = 11, highIntensityIntervalTraining = 63, other = 3000 }
public final class HKWorkout: HKSample, @unchecked Sendable {
    public let workoutActivityType: HKWorkoutActivityType, duration: TimeInterval
    public init(_ t: HKWorkoutActivityType, _ a: Date, _ b: Date, _ s: String, duration: Double? = nil) { workoutActivityType = t; self.duration = duration ?? b.timeIntervalSince(a); super.init(HKObjectType.workoutType(), a, b, s) }
}
public struct HKError: Error, Sendable {
    public enum Code: Int, Sendable {
        case unknownError = 0, errorHealthDataUnavailable, errorHealthDataRestricted, errorInvalidArgument, errorAuthorizationDenied, errorAuthorizationNotDetermined, errorDatabaseInaccessible, errorUserCanceled
        case errorAnotherWorkoutSessionStarted, errorUserExitedWorkoutSession, errorRequiredAuthorizationDenied, errorNoData
    }
    public let code: Code
    public init(_ c: Code) { code = c }
}
public struct HKQueryOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }; public static let strictStartDate = HKQueryOptions(rawValue: 1), strictEndDate = HKQueryOptions(rawValue: 2) }
public struct HKStatisticsOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }; public static let discreteAverage = HKStatisticsOptions(rawValue: 2), cumulativeSum = HKStatisticsOptions(rawValue: 16) }
open class HKQuery: NSObject, @unchecked Sendable {
    /// Laut Apple: endDate >= start AND startDate < end
    public class func predicateForSamples(withStart a: Date?, end b: Date?, options: HKQueryOptions = []) -> NSPredicate {
        NSPredicate { o, _ in
            guard let s = o as? HKSample else { return false }
            if let a, s.endDate < a { return false }
            if let b, s.startDate >= b { return false }
            return true
        }
    }
}
public struct HKSamplePredicate<Sample: HKSample>: @unchecked Sendable {
    let type: HKSampleType, predicate: NSPredicate?
    public static func quantitySample(type: HKQuantityType, predicate: NSPredicate? = nil) -> HKSamplePredicate<HKQuantitySample> { .init(type: type, predicate: predicate) }
    public static func categorySample(type: HKCategoryType, predicate: NSPredicate? = nil) -> HKSamplePredicate<HKCategorySample> { .init(type: type, predicate: predicate) }
    public static func workout(_ predicate: NSPredicate? = nil) -> HKSamplePredicate<HKWorkout> { .init(type: HKObjectType.workoutType(), predicate: predicate) }
    func matches() -> [Sample] { Fake.shared.samples.filter { $0.sampleType == type && predicate?.evaluate(with: $0) != false }.compactMap { $0 as? Sample } }
}
public struct HKSampleQueryDescriptor<Sample: HKSample>: @unchecked Sendable {
    public var predicates: [HKSamplePredicate<Sample>], sortDescriptors: [SortDescriptor<Sample>], limit: Int?
    public init(predicates: [HKSamplePredicate<Sample>], sortDescriptors: [SortDescriptor<Sample>], limit: Int? = nil) { self.predicates = predicates; self.sortDescriptors = sortDescriptors; self.limit = limit }
    public func result(for store: HKHealthStore) async throws -> [Sample] {
        Fake.shared.count(1); defer { Fake.shared.count(-1) }
        try await Fake.shared.answer(predicates[0].type.identifier)
        var l = predicates.flatMap { $0.matches() }
        l.sort(using: sortDescriptors)
        return limit.map { Array(l.prefix($0)) } ?? l
    }
}
public final class HKStatistics: NSObject, @unchecked Sendable {
    public let startDate: Date, endDate: Date; let sum: HKQuantity?
    init(_ a: Date, _ b: Date, _ s: HKQuantity?) { startDate = a; endDate = b; sum = s }
    public func sumQuantity() -> HKQuantity? { sum }
}
public final class HKStatisticsCollection: NSObject, @unchecked Sendable { let l: [HKStatistics]; init(_ l: [HKStatistics]) { self.l = l }; public func statistics() -> [HKStatistics] { l } }
public struct HKStatisticsCollectionQueryDescriptor: @unchecked Sendable {
    let predicate: HKSamplePredicate<HKQuantitySample>, options: HKStatisticsOptions, anchorDate: Date, intervalComponents: DateComponents
    public init(predicate: HKSamplePredicate<HKQuantitySample>, options: HKStatisticsOptions, anchorDate: Date, intervalComponents: DateComponents) { self.predicate = predicate; self.options = options; self.anchorDate = anchorDate; self.intervalComponents = intervalComponents }
    /// Wie Apple Health: pro Tag die wichtigste Quelle, nicht die Summe aller (vereinfacht: die größte)
    public func result(for store: HKHealthStore) async throws -> HKStatisticsCollection {
        if !Fake.shared.hang.contains("collection.stepCount") { Fake.shared.count(1) }
        defer { if !Fake.shared.hang.contains("collection.stepCount") { Fake.shared.count(-1) } }
        try await Fake.shared.answer("collection." + predicate.type.identifier)
        var out: [HKStatistics] = [], a = anchorDate
        let l = predicate.matches().sorted { $0.startDate < $1.startDate }
        var i = 0
        while a < Date() {
            let b = Calendar.current.date(byAdding: intervalComponents, to: a)!
            var part: [HKQuantitySample] = []
            while i < l.count, l[i].startDate < b { if l[i].startDate >= a { part.append(l[i]) }; i += 1 }
            let d = Dictionary(grouping: part) { $0.sourceRevision.source.bundleIdentifier }.mapValues { $0.reduce(0) { $0 + $1.quantity.value } }
            if let m = d.values.max() { out.append(HKStatistics(a, b, HKQuantity(unit: .count(), doubleValue: m))) }
            a = b
        }
        return HKStatisticsCollection(out)
    }
}
/// Beobachter: Rufen beim Anmelden einmal und dann bei jeder Änderung. Zählt mit, ob jede Meldung genau einmal beantwortet wird.
public typealias HKObserverQueryCompletionHandler = () -> Void
public enum HKUpdateFrequency: Int, Sendable { case immediate = 1, hourly, daily, weekly }
public final class HKObserverQuery: HKQuery, @unchecked Sendable {
    let type: HKSampleType, handler: @Sendable (HKObserverQuery, @escaping HKObserverQueryCompletionHandler, (any Error)?) -> Void
    public init(sampleType: HKSampleType, predicate: NSPredicate?, updateHandler: @escaping @Sendable (HKObserverQuery, @escaping HKObserverQueryCompletionHandler, (any Error)?) -> Void) { type = sampleType; handler = updateHandler }
}
extension Fake {
    public final class Watch: @unchecked Sendable {
        let lock = NSLock()
        var running: [HKObserverQuery] = []
        /// Alles, was gemeldet wurde, und wann die Antwort kam
        public var calls: [(type: String, at: ContinuousClock.Instant, answers: [ContinuousClock.Instant])] = []
        public var background: [String: HKUpdateFrequency] = [:]
        /// Hat die Installation das Recht für den Hintergrund?
        public var right = true
        /// Gesperrt: Lesen geht nicht, Geschriebenes erscheint erst beim Entsperren
        public var shut = false
        var held: [HKSample] = []
        func ring(_ q: HKObserverQuery, _ e: (any Error)?) {
            lock.lock(); let i = calls.count; calls.append((q.type.identifier, .now, [])); lock.unlock()
            DispatchQueue.global().async { q.handler(q, { [self] in lock.lock(); calls[i].answers.append(.now); lock.unlock() }, e) }
        }
        public var count: Int { lock.lock(); defer { lock.unlock() }; return running.count }
        public var kinds: [String] { lock.lock(); defer { lock.unlock() }; return running.map(\.type.identifier).sorted() }
    }
    public static let watch = Watch()
    /// Eine App schreibt etwas in Apple Health
    public func write(_ l: [HKSample]) {
        let w = Self.watch
        if w.shut { w.held += l; return }
        samples += l
        let types = Set(l.map(\.sampleType.identifier))
        w.lock.lock(); let q = w.running; w.lock.unlock()
        for x in q where types.contains(x.type.identifier) { w.ring(x, nil) }
    }
    public func close() { Self.watch.shut = true; locked = .max }
    public func unlock() { let w = Self.watch; w.shut = false; locked = 0; let l = w.held; w.held = []; if !l.isEmpty { write(l) } }
}
extension HKHealthStore {
    public func execute(_ query: HKQuery) {
        guard let q = query as? HKObserverQuery else { return }
        let w = Fake.watch
        if w.shut { w.ring(q, HKError(.errorDatabaseInaccessible)); return }
        w.lock.lock(); w.running.append(q); w.lock.unlock()
        w.ring(q, nil)
    }
    public func stop(_ query: HKQuery) { let w = Fake.watch; w.lock.lock(); w.running.removeAll { $0 === query }; w.lock.unlock() }
    public func enableBackgroundDelivery(for type: HKObjectType, frequency: HKUpdateFrequency, withCompletion completion: @escaping @Sendable (Bool, (any Error)?) -> Void) {
        let w = Fake.watch
        if w.right { w.background[type.identifier] = frequency }
        DispatchQueue.global().async { completion(w.right, w.right ? nil : HKError(.errorAuthorizationDenied)) }
    }
}
public final class HKHealthStore: NSObject, @unchecked Sendable {
    nonisolated(unsafe) public static var available = true
    public class func isHealthDataAvailable() -> Bool { available }
    public func requestAuthorization(toShare typesToShare: Set<HKSampleType>, read typesToRead: Set<HKObjectType>) async throws {
        try await Fake.shared.answer("ask." + typesToRead.map(\.identifier).sorted().joined(separator: ","))
        if let e = Fake.shared.denied { throw e }
    }
}
