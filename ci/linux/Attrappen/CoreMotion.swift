// Attrappe
@_exported import Foundation
public struct CMAcceleration { public var x = 0.0, y = 0.0, z = 0.0 }
public struct CMRotationRate { public var x = 0.0, y = 0.0, z = 0.0 }
public class CMAttitude: NSObject { public var yaw: Double { 0 } }
public class CMDeviceMotion: NSObject { public var timestamp: TimeInterval { 0 }; public var gravity: CMAcceleration { CMAcceleration() }; public var userAcceleration: CMAcceleration { CMAcceleration() }; public var rotationRate: CMRotationRate { CMRotationRate() }; public var attitude: CMAttitude { CMAttitude() } }
public class CMMotionManager: NSObject { public override init() {}; public var isDeviceMotionAvailable: Bool { true }; public var isDeviceMotionActive: Bool { false }; public var deviceMotionUpdateInterval: TimeInterval = 0.1; public var deviceMotion: CMDeviceMotion? { nil }; public func startDeviceMotionUpdates() {}; public func stopDeviceMotionUpdates() {} }
public enum CMAuthorizationStatus: Int { case notDetermined, restricted, denied, authorized }
public protocol CMHeadphoneMotionManagerDelegate: AnyObject { func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager); func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) }
public class CMHeadphoneMotionManager: NSObject { public weak var delegate: (any CMHeadphoneMotionManagerDelegate)?; public class func authorizationStatus() -> CMAuthorizationStatus { .authorized }; public var isDeviceMotionActive: Bool { false }; public var isDeviceMotionAvailable: Bool { true }; public func startDeviceMotionUpdates(to queue: OperationQueue, withHandler handler: @escaping (CMDeviceMotion?, (any Error)?) -> Void) {}; public func stopDeviceMotionUpdates() {} }
