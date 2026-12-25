import Foundation
public class BGTask: NSObject { public var identifier: String { "" }; public var expirationHandler: (() -> Void)?; public func setTaskCompleted(success: Bool) {} }
public class BGAppRefreshTask: BGTask {}
public class BGTaskRequest: NSObject { public var identifier: String { "" }; public var earliestBeginDate: Date? }
public class BGAppRefreshTaskRequest: BGTaskRequest { public init(identifier: String) { super.init() } }
public class BGTaskScheduler: NSObject, @unchecked Sendable {
    public static var shared: BGTaskScheduler { BGTaskScheduler() }
    @discardableResult public func register(forTaskWithIdentifier identifier: String, using queue: DispatchQueue?, launchHandler: @escaping (BGTask) -> Void) -> Bool { true }
    public func submit(_ taskRequest: BGTaskRequest) throws {}
    public func cancel(taskRequestWithIdentifier identifier: String) {}
}
