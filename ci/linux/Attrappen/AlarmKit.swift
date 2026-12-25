// Attrappe von AlarmKit, nach der Doku von Apple
import ActivityKit
import AppIntents
import SwiftUI
public protocol AlarmMetadata: Codable, Hashable, Sendable {}
public struct AlarmButton: Codable, Hashable, Sendable { public init(text: LocalizedStringResource, textColor: Color, systemImageName: String) {}; public init(from d: Decoder) throws { fatalError() }; public func encode(to e: Encoder) throws {}; public static func == (a: Self, b: Self) -> Bool { true }; public func hash(into h: inout Hasher) {} }
public struct AlarmPresentation: Sendable {
    public struct Alert: Sendable {
        public enum SecondaryButtonBehavior: Sendable { case countdown, custom }
        public init(title: LocalizedStringResource, stopButton: AlarmButton, secondaryButton: AlarmButton? = nil, secondaryButtonBehavior: SecondaryButtonBehavior? = nil) {}
        public init(title: LocalizedStringResource, secondaryButton: AlarmButton? = nil, secondaryButtonBehavior: SecondaryButtonBehavior? = nil) {}
    }
    public init(alert: Alert) {}
}
public struct AlarmAttributes<M: AlarmMetadata>: Sendable { public init(presentation: AlarmPresentation, metadata: M? = nil, tintColor: Color) {} }
public struct Alarm: Identifiable, Sendable {
    public typealias ID = UUID
    public enum Schedule: Sendable, Hashable { case fixed(Date) }
    public enum State: Sendable, Hashable { case scheduled, countdown, paused, alerting }
    public struct CountdownDuration: Sendable { public init(preAlert: TimeInterval?, postAlert: TimeInterval?) {} }
    public var id: UUID
    public var schedule: Schedule?
    public var state: State
}
public final class AlarmManager: Sendable {
    public enum AuthorizationState: Sendable { case notDetermined, authorized, denied }
    public struct AlarmConfiguration<M: AlarmMetadata>: Sendable {
        public init(countdownDuration: Alarm.CountdownDuration? = nil, schedule: Alarm.Schedule? = nil, attributes: AlarmAttributes<M>, stopIntent: (any LiveActivityIntent)? = nil, secondaryIntent: (any LiveActivityIntent)? = nil, sound: AlertConfiguration.AlertSound = .default) {}
    }
    public struct AlarmUpdates: AsyncSequence, Sendable {
        public typealias Element = [Alarm]
        public struct AsyncIterator: AsyncIteratorProtocol { public mutating func next() async -> [Alarm]? { nil } }
        public func makeAsyncIterator() -> AsyncIterator { AsyncIterator() }
    }
    public static let shared = AlarmManager()
    public var authorizationState: AuthorizationState { .authorized }
    public func requestAuthorization() async throws -> AuthorizationState { .authorized }
    public var alarms: [Alarm] { get throws { [] } }
    public var alarmUpdates: AlarmUpdates { AlarmUpdates() }
    public func schedule<M: AlarmMetadata>(id: Alarm.ID, configuration: AlarmConfiguration<M>) async throws -> Alarm { Alarm(id: id, schedule: nil, state: .scheduled) }
    public func cancel(id: Alarm.ID) throws {}
    public func stop(id: Alarm.ID) throws {}
}
