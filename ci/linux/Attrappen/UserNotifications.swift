import Foundation
public struct UNAuthorizationOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }; public static let alert = Self(rawValue: 4), sound = Self(rawValue: 2), badge = Self(rawValue: 1) }
public struct UNNotificationPresentationOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }; public static let banner = Self(rawValue: 16), list = Self(rawValue: 8), sound = Self(rawValue: 2) }
public enum UNAuthorizationStatus: Sendable { case notDetermined, denied, authorized, provisional, ephemeral }
public class UNNotificationSettings { public var authorizationStatus: UNAuthorizationStatus { .authorized } }
public struct UNNotificationSoundName: RawRepresentable, Hashable, Sendable { public let rawValue: String; public init(_ rawValue: String) { self.rawValue = rawValue }; public init(rawValue: String) { self.rawValue = rawValue } }
public class UNNotificationSound { public let name: String?; init(_ n: String?) { name = n }; public class var `default`: UNNotificationSound { UNNotificationSound(nil) }; public convenience init(named name: UNNotificationSoundName) { self.init(name.rawValue) } }
public enum UNNotificationInterruptionLevel: UInt, Sendable { case passive, active, timeSensitive, critical }
public class UNNotificationContent: NSObject { public var title: String { "" }; public var body: String { "" }; public var interruptionLevel: UNNotificationInterruptionLevel { .active }; public var categoryIdentifier: String { "" } }
public class UNMutableNotificationContent: UNNotificationContent { public override init() {}; public override var title: String { get { "" } set {} }; public override var body: String { get { "" } set {} }; public var sound: UNNotificationSound?; public override var interruptionLevel: UNNotificationInterruptionLevel { get { .active } set {} }; public override var categoryIdentifier: String { get { "" } set {} } }
public struct UNNotificationActionOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }; public static let authenticationRequired = Self(rawValue: 1), destructive = Self(rawValue: 2), foreground = Self(rawValue: 4) }
public class UNNotificationActionIcon: NSObject { public convenience init(systemImageName: String) { self.init() } }
public class UNNotificationAction: NSObject { public convenience init(identifier: String, title: String, options: UNNotificationActionOptions = [], icon: UNNotificationActionIcon?) { self.init() } }
public struct UNNotificationCategoryOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }; public static let customDismissAction = Self(rawValue: 1) }
public class UNNotificationCategory: NSObject { public convenience init(identifier: String, actions: [UNNotificationAction], intentIdentifiers: [String], options: UNNotificationCategoryOptions = []) { self.init() } }
public class UNNotificationTrigger: NSObject {}
public class UNCalendarNotificationTrigger: UNNotificationTrigger { public init(dateMatching: DateComponents, repeats: Bool) {} }
public class UNTimeIntervalNotificationTrigger: UNNotificationTrigger { public init(timeInterval: TimeInterval, repeats: Bool) {} }
public class UNNotificationRequest: NSObject { public let identifier: String; public var content: UNNotificationContent { fatalError() }; public init(identifier: String, content: UNNotificationContent, trigger: UNNotificationTrigger?) { self.identifier = identifier } }
public class UNNotification: NSObject { public var date: Date { Date() }; public var request: UNNotificationRequest { fatalError() } }
public class UNNotificationResponse: NSObject { public var notification: UNNotification { fatalError() }; public var actionIdentifier: String { "" } }
public let UNNotificationDefaultActionIdentifier = "com.apple.UNNotificationDefaultActionIdentifier"
public protocol UNUserNotificationCenterDelegate: NSObjectProtocol {
  func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void)
  func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) }
public class UNUserNotificationCenter: NSObject {
  public class func current() -> UNUserNotificationCenter { UNUserNotificationCenter() }
  public weak var delegate: (any UNUserNotificationCenterDelegate)?
  public func requestAuthorization(options: UNAuthorizationOptions = []) async throws -> Bool { true }
  public func notificationSettings() async -> UNNotificationSettings { UNNotificationSettings() }
  public func add(_ r: UNNotificationRequest, withCompletionHandler: (@Sendable (Error?) -> Void)? = nil) {}
  public func setNotificationCategories(_ categories: Set<UNNotificationCategory>) {}
  public func deliveredNotifications() async -> [UNNotification] { [] }
  public func removePendingNotificationRequests(withIdentifiers: [String]) {}
  public func removeDeliveredNotifications(withIdentifiers: [String]) {}
}
