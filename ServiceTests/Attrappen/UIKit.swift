@_exported import Foundation
/// Nur so viel UIKit, wie Speicher, Mitteilungen und Hintergrund brauchen, mit Zustand zum Umstellen
@MainActor open class UIScene: NSObject { public nonisolated static var willEnterForegroundNotification: NSNotification.Name { .init("scene-in") } }
public struct UIBackgroundTaskIdentifier: RawRepresentable, Hashable, Sendable { public var rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let invalid = UIBackgroundTaskIdentifier(rawValue: 0) }
@MainActor public final class UIApplication {
  public static let shared = UIApplication()
  public enum State: Int, Sendable { case active, inactive, background }
  public var applicationState = State.background
  public var isProtectedDataAvailable = true
  /// Was andere Apps beim Öffnen tun. false: Die App gibt es nicht
  public var opens: (URL) async -> Bool = { _ in false }
  public func open(_ url: URL) async -> Bool { await opens(url) }
  public var tasks: Set<Int> = [], begun = 0
  public func beginBackgroundTask(withName taskName: String?, expirationHandler handler: (@MainActor @Sendable () -> Void)? = nil) -> UIBackgroundTaskIdentifier { begun += 1; tasks.insert(begun); return .init(rawValue: begun) }
  public func endBackgroundTask(_ identifier: UIBackgroundTaskIdentifier) { precondition(tasks.remove(identifier.rawValue) != nil, "Hintergrundzeit doppelt zurückgegeben") }
  public nonisolated static var willResignActiveNotification: NSNotification.Name { .init("app-pause") }
  public nonisolated static var didEnterBackgroundNotification: NSNotification.Name { .init("app-out") }
  public nonisolated static var didBecomeActiveNotification: NSNotification.Name { .init("app-in") }
  public nonisolated static var willEnterForegroundNotification: NSNotification.Name { .init("app-fore") }
  public nonisolated static var willTerminateNotification: NSNotification.Name { .init("app-end") }
  public nonisolated static var protectedDataDidBecomeAvailableNotification: NSNotification.Name { .init("unlocked") }
}
extension ProcessInfo { public var isLowPowerModeEnabled: Bool { false } }
