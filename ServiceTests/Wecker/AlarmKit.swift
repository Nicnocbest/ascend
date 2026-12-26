// Attrappe von AlarmKit mit echter Uhr: Was fällig ist, klingelt, bis es jemand ausmacht
import ActivityKit
import AppIntents
import SwiftUI
public protocol AlarmMetadata: Codable, Hashable, Sendable {}
public struct AlarmButton: Sendable { public let text: String; public init(text: LocalizedStringResource, textColor: Color, systemImageName: String) { self.text = text.text } }
public struct AlarmPresentation: Sendable {
    public struct Alert: Sendable {
        public enum SecondaryButtonBehavior: Sendable { case countdown, custom }
        let title: String, second: String?
        public init(title: LocalizedStringResource, stopButton: AlarmButton, secondaryButton: AlarmButton? = nil, secondaryButtonBehavior: SecondaryButtonBehavior? = nil) { (self.title, second) = (title.text, secondaryButton?.text) }
        public init(title: LocalizedStringResource, secondaryButton: AlarmButton? = nil, secondaryButtonBehavior: SecondaryButtonBehavior? = nil) { (self.title, second) = (title.text, secondaryButton?.text) }
    }
    let alert: Alert
    public init(alert: Alert) { self.alert = alert }
}
public struct AlarmAttributes<M: AlarmMetadata>: Sendable { let presentation: AlarmPresentation; public init(presentation: AlarmPresentation, metadata: M? = nil, tintColor: Color) { self.presentation = presentation } }
public struct Alarm: Identifiable, Sendable {
    public typealias ID = UUID
    public enum Schedule: Sendable, Hashable { case fixed(Date) }
    public enum State: Sendable, Hashable { case scheduled, countdown, paused, alerting }
    public struct CountdownDuration: Sendable {}
    public var id: UUID
    public var schedule: Schedule?
    public var state: State
}
public final class AlarmManager: @unchecked Sendable {
    public enum AuthorizationState: Sendable { case notDetermined, authorized, denied }
    public struct AlarmConfiguration<M: AlarmMetadata>: Sendable {
        let at: Date, title: String, second: String?
        let stop: (any LiveActivityIntent & Sendable)?, more: (any LiveActivityIntent & Sendable)?
        public init(countdownDuration: Alarm.CountdownDuration? = nil, schedule: Alarm.Schedule? = nil, attributes: AlarmAttributes<M>, stopIntent: (any LiveActivityIntent)? = nil, secondaryIntent: (any LiveActivityIntent)? = nil, sound: AlertConfiguration.AlertSound = .default) {
            if case let .fixed(d)? = schedule { at = d } else { at = .distantFuture }
            (title, second) = (attributes.presentation.alert.title, attributes.presentation.alert.second)
            stop = unsafeBitCast(stopIntent, to: (any LiveActivityIntent & Sendable)?.self); more = unsafeBitCast(secondaryIntent, to: (any LiveActivityIntent & Sendable)?.self)
        }
    }
    /// Meldet sich, sobald ein Wecker dazukommt, verschwindet oder klingelt
    public struct AlarmUpdates: AsyncSequence, Sendable {
        public typealias Element = [Alarm]
        public struct AsyncIterator: AsyncIteratorProtocol {
            var last: [UUID: Alarm.State]?
            @MainActor func now() -> [Alarm] { (try? AlarmManager.shared.alarms) ?? [] }
            public mutating func next() async -> [Alarm]? {
                while !Task.isCancelled {
                    let all = await now(), s = Dictionary(all.map { ($0.id, $0.state) }, uniquingKeysWith: { a, _ in a })
                    if s != last { last = s; return all }
                    try? await Task.sleep(for: .milliseconds(4))
                }
                return nil
            }
        }
        public func makeAsyncIterator() -> AsyncIterator { AsyncIterator() }
    }
    public struct Full: Error {}
    public struct Item { public let at: Date, title: String, second: String?; let stop: (any LiveActivityIntent)?, more: (any LiveActivityIntent)? }

    public static let shared = AlarmManager()
    public var authorizationState = AuthorizationState.authorized
    public func requestAuthorization() async throws -> AuthorizationState { authorizationState }
    public var alarmUpdates: AlarmUpdates { AlarmUpdates() }

    // Für den Test
    public private(set) var items: [UUID: Item] = [:]
    /// Sagt iOS der App Bescheid, wenn jemand auf einen Knopf drückt?
    public var tells = true
    /// Mehr nimmt iOS nicht an
    public var room = 60
    /// So viele Sekunden braucht iOS vom Zeitpunkt bis zum Klingeln
    public var lag = 0.0
    public private(set) var changes = 0

    public var alarms: [Alarm] { get throws { items.map { id, i in Alarm(id: id, schedule: .fixed(i.at), state: i.at.addingTimeInterval(lag) <= Date() ? .alerting : .scheduled) } } }
    public func schedule<M: AlarmMetadata>(id: Alarm.ID, configuration c: AlarmConfiguration<M>) async throws -> Alarm {
        guard items[id] != nil || items.count < room else { throw Full() }
        changes += 1
        items[id] = Item(at: c.at, title: c.title, second: c.second, stop: c.stop, more: c.more)
        return Alarm(id: id, schedule: .fixed(c.at), state: .scheduled)
    }
    public func cancel(id: Alarm.ID) throws { changes += 1; guard items.removeValue(forKey: id) != nil else { throw Full() } }
    public func stop(id: Alarm.ID) throws { guard items.removeValue(forKey: id) != nil else { throw Full() } }

    /// Was gerade klingelt, das Neueste zuletzt
    public var loud: [(id: UUID, item: Item)] { items.filter { $0.value.at.addingTimeInterval(lag) <= Date() }.map { ($0.key, $0.value) }.sorted { $0.1.at < $1.1.at } }
    /// Jemand drückt am Weckerbild auf Stopp oder auf den zweiten Knopf
    public func press(second: Bool = false) async {
        guard let (id, i) = loud.last else { return }
        if !second { items[id] = nil }
        if tells, let x = second ? i.more : i.stop { _ = try? await x.perform() }
    }
    public func wipe() { items = [:] }
}
