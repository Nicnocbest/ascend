@_exported import Foundation
/// Mitteilungszentrale zum Nachspielen: geplant, zugestellt, ersetzt, angetippt. Alles läuft wie auf dem iPhone über eine eigene Schlange.
public struct UNAuthorizationOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }; public static let alert = Self(rawValue: 4), sound = Self(rawValue: 2), badge = Self(rawValue: 1) }
public struct UNNotificationPresentationOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }; public static let banner = Self(rawValue: 16), list = Self(rawValue: 8), sound = Self(rawValue: 2) }
public enum UNAuthorizationStatus: Sendable { case notDetermined, denied, authorized, provisional, ephemeral }
public class UNNotificationSettings { public var authorizationStatus = UNAuthorizationStatus.authorized }
public struct UNNotificationSoundName: RawRepresentable, Hashable, Sendable { public let rawValue: String; public init(_ rawValue: String) { self.rawValue = rawValue }; public init(rawValue: String) { self.rawValue = rawValue } }
public class UNNotificationSound { public let name: String?; init(_ n: String?) { name = n }; public class var `default`: UNNotificationSound { UNNotificationSound(nil) }; public convenience init(named name: UNNotificationSoundName) { self.init(name.rawValue) } }
public enum UNNotificationInterruptionLevel: UInt, Sendable { case passive, active, timeSensitive, critical }
public class UNNotificationContent: NSObject, @unchecked Sendable { public fileprivate(set) var title = "", body = "", categoryIdentifier = "", interruptionLevel = UNNotificationInterruptionLevel.active; fileprivate(set) var loud = false }
public class UNMutableNotificationContent: UNNotificationContent, @unchecked Sendable {
  public override init() {}
  public override var title: String { get { super.title } set { super.title = newValue } }
  public override var body: String { get { super.body } set { super.body = newValue } }
  public override var categoryIdentifier: String { get { super.categoryIdentifier } set { super.categoryIdentifier = newValue } }
  public override var interruptionLevel: UNNotificationInterruptionLevel { get { super.interruptionLevel } set { super.interruptionLevel = newValue } }
  public var sound: UNNotificationSound? { didSet { loud = sound != nil && sound?.name == nil } }
}
public class UNNotificationTrigger: NSObject {}
public class UNCalendarNotificationTrigger: UNNotificationTrigger { let when: DateComponents, repeats: Bool; public init(dateMatching: DateComponents, repeats: Bool) { when = dateMatching; self.repeats = repeats } }
public class UNTimeIntervalNotificationTrigger: UNNotificationTrigger { let at: Date; public init(timeInterval: TimeInterval, repeats: Bool) { precondition(timeInterval > 0, "Null Sekunden ist ein Absturz"); at = Date().addingTimeInterval(timeInterval) } }
public class UNNotificationRequest: NSObject, @unchecked Sendable { public let identifier: String, content: UNNotificationContent, trigger: UNNotificationTrigger?; public init(identifier: String, content: UNNotificationContent, trigger: UNNotificationTrigger?) { self.identifier = identifier; self.content = content; self.trigger = trigger } }
public class UNNotification: NSObject, @unchecked Sendable { public let date: Date, request: UNNotificationRequest; init(_ d: Date, _ r: UNNotificationRequest) { date = d; request = r } }
public class UNNotificationResponse: NSObject { public let notification: UNNotification, actionIdentifier: String; init(_ n: UNNotification, _ a: String) { notification = n; actionIdentifier = a } }
public let UNNotificationDefaultActionIdentifier = "com.apple.UNNotificationDefaultActionIdentifier"
public struct UNNotificationActionOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }; public static let foreground = Self(rawValue: 4) }
public class UNNotificationActionIcon: NSObject { public convenience init(systemImageName: String) { self.init() } }
public class UNNotificationAction: NSObject { public let identifier: String, title: String, options: UNNotificationActionOptions; public init(identifier: String, title: String, options: UNNotificationActionOptions = [], icon: UNNotificationActionIcon?) { self.identifier = identifier; self.title = title; self.options = options } }
public struct UNNotificationCategoryOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue } }
public class UNNotificationCategory: NSObject { public let identifier: String, actions: [UNNotificationAction]; public init(identifier: String, actions: [UNNotificationAction], intentIdentifiers: [String], options: UNNotificationCategoryOptions = []) { self.identifier = identifier; self.actions = actions } }
public protocol UNUserNotificationCenterDelegate: NSObjectProtocol {
  func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void)
  func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) }

/// So übersteht die Zentrale das Beenden der App
struct Saved: Codable { var id, title, body, sort: String; var passive, loud: Bool; var at: Date?; var when: DateComponents?; var repeats = false }

public final class UNUserNotificationCenter: NSObject, @unchecked Sendable {
  private static let one = UNUserNotificationCenter()
  public class func current() -> UNUserNotificationCenter { one }
  public weak var delegate: (any UNUserNotificationCenterDelegate)?
  public var status = UNAuthorizationStatus.authorized
  private let q = DispatchQueue(label: "usernotificationsd")
  private var pending: [String: (UNNotificationRequest, Date)] = [:], delivered: [UNNotification] = [], sorts: [String: UNNotificationCategory] = [:]
  /// Was wirklich ankam: Uhrzeit, Kennung, Titel, Text, Ton, nur in der Liste
  public struct Seen { public var at: Date, id: String, title: String, body: String, loud: Bool, passive: Bool, buttons: [String] }
  public private(set) var seen: [Seen] = []

  public func requestAuthorization(options: UNAuthorizationOptions = []) async throws -> Bool { status == .authorized }
  public func notificationSettings() async -> UNNotificationSettings { let s = UNNotificationSettings(); s.authorizationStatus = status; return s }
  public func setNotificationCategories(_ c: Set<UNNotificationCategory>) { q.async { self.sorts = Dictionary(uniqueKeysWithValues: c.map { ($0.identifier, $0) }) } }
  public func add(_ r: UNNotificationRequest, withCompletionHandler done: (@Sendable ((any Error)?) -> Void)? = nil) {
    q.async { [self] in
      guard status == .authorized else { done?(CocoaError(.userCancelled)); return }
      precondition(r.content.categoryIdentifier.isEmpty || sorts[r.content.categoryIdentifier] != nil, "Sorte \(r.content.categoryIdentifier) ist nicht angemeldet")
      pending[r.identifier] = nil
      if r.trigger == nil { deliver(r, Date()) } else { pending[r.identifier] = (r, Date()) }
      done?(nil)
    }
  }
  public func deliveredNotifications() async -> [UNNotification] { await withCheckedContinuation { c in q.async { c.resume(returning: self.delivered) } } }
  public func removePendingNotificationRequests(withIdentifiers l: [String]) { q.async { l.forEach { self.pending[$0] = nil } } }
  public func removeDeliveredNotifications(withIdentifiers l: [String]) { q.async { self.delivered.removeAll { l.contains($0.request.identifier) } } }

  /// Ist die App offen, entscheidet sie selbst, ob etwas zu sehen ist
  public var open = false
  private func deliver(_ r: UNNotificationRequest, _ at: Date) {
    let n = UNNotification(at, r)
    var show: UNNotificationPresentationOptions = [.banner, .list, .sound]
    if open, let d = delegate { let s = DispatchSemaphore(value: 0); DispatchQueue.main.async { d.userNotificationCenter(self, willPresent: n) { show = $0; s.signal() } }; s.wait() }
    delivered.removeAll { $0.request.identifier == r.identifier }
    if show.contains(.list) { delivered.append(n) }
    if !show.isEmpty { seen.append(Seen(at: at, id: r.identifier, title: r.content.title, body: r.content.body, loud: r.content.loud && show.contains(.sound), passive: r.content.interruptionLevel == .passive, buttons: sorts[r.content.categoryIdentifier]?.actions.map(\.title) ?? [])) }
  }

  // MARK: Für die Simulation

  static func next(_ t: UNNotificationTrigger?, after: Date) -> Date? {
    if let t = t as? UNTimeIntervalNotificationTrigger { return t.at }
    guard let t = t as? UNCalendarNotificationTrigger else { return nil }
    if let y = t.when.year, y > 0 { return Calendar.current.date(from: t.when).flatMap { $0 > after ? $0 : nil } }
    return Calendar.current.nextDate(after: after, matching: t.when, matchingPolicy: .nextTime)
  }
  /// Stellt zu, was zwischen zwei Zeitpunkten fällig wird
  public func pass(from a: Date, to b: Date) async {
    await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in q.async { [self] in
      var due: [(Date, String)] = []
      for (id, p) in pending {
        var t = Self.next(p.0.trigger, after: p.1)
        while let x = t, x <= b { if x > a { due.append((x, id)) }; guard (p.0.trigger as? UNCalendarNotificationTrigger)?.repeats == true else { break }; t = Self.next(p.0.trigger, after: x) }
      }
      for (at, id) in due.sorted(by: { ($0.0, $0.1) < ($1.0, $1.1) }) { guard let p = pending[id] else { continue }; deliver(p.0, at); if (p.0.trigger as? UNCalendarNotificationTrigger)?.repeats != true { pending[id] = nil } }
      c.resume()
    } }
  }
  /// Antippen. iOS nimmt die Mitteilung dabei weg.
  public func tap(_ id: String, _ action: String = UNNotificationDefaultActionIdentifier) async -> Bool {
    let n: UNNotification? = await withCheckedContinuation { c in q.async { let n = self.delivered.last { $0.request.identifier == id }; self.delivered.removeAll { $0.request.identifier == id }; c.resume(returning: n) } }
    guard let n, let d = delegate else { return false }
    await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in DispatchQueue.main.async { d.userNotificationCenter(self, didReceive: UNNotificationResponse(n, action)) { precondition(Thread.isMainThread, "Antwort muss auf den Hauptthread"); c.resume() } } }
    return true
  }
  public func list() async -> (pending: [String: (title: String, body: String, at: Date?)], delivered: [String: (title: String, body: String)]) {
    await withCheckedContinuation { c in q.async { [self] in
      c.resume(returning: (pending.mapValues { ($0.0.content.title, $0.0.content.body, Self.next($0.0.trigger, after: Date())) }, Dictionary(delivered.map { ($0.request.identifier, ($0.request.content.title, $0.request.content.body)) }) { $1 }))
    } }
  }
  public func store(_ url: URL) { q.sync { [self] in
    func s(_ r: UNNotificationRequest, _ at: Date?) -> Saved { let t = r.trigger as? UNCalendarNotificationTrigger; return Saved(id: r.identifier, title: r.content.title, body: r.content.body, sort: r.content.categoryIdentifier, passive: r.content.interruptionLevel == .passive, loud: r.content.loud, at: (r.trigger as? UNTimeIntervalNotificationTrigger)?.at ?? at, when: t?.when, repeats: t?.repeats ?? false) }
    try! JSONEncoder().encode([pending.values.map { s($0.0, $0.1) }, delivered.map { s($0.request, $0.date) }]).write(to: url)
  } }
  public func load(_ url: URL) { q.sync { [self] in
    guard let d = try? Data(contentsOf: url), let l = try? JSONDecoder().decode([[Saved]].self, from: d) else { return }
    func r(_ s: Saved, _ t: UNNotificationTrigger?) -> UNNotificationRequest { let c = UNMutableNotificationContent(); c.title = s.title; c.body = s.body; c.categoryIdentifier = s.sort; if s.passive { c.interruptionLevel = .passive }; if s.loud { c.sound = .default }; return UNNotificationRequest(identifier: s.id, content: c, trigger: t) }
    for s in l[0] { if let w = s.when { pending[s.id] = (r(s, UNCalendarNotificationTrigger(dateMatching: w, repeats: s.repeats)), s.at ?? Date()) } else if let a = s.at { pending[s.id] = (r(s, UNTimeIntervalNotificationTrigger(timeInterval: max(0.001, a.timeIntervalSinceNow), repeats: false)), Date()) } }
    delivered = l[1].map { UNNotification($0.at ?? Date(), r($0, nil)) }
  } }
}
