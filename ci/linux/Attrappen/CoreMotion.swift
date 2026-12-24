// Attrappe
@_exported import Foundation
public struct CMAcceleration { public var x = 0.0, y = 0.0, z = 0.0 }
public class CMAttitude: NSObject { public var yaw: Double { 0 } }
public class CMDeviceMotion: NSObject { public var timestamp: TimeInterval { 0 }; public var gravity: CMAcceleration { CMAcceleration() }; public var attitude: CMAttitude { CMAttitude() } }
public enum CMAuthorizationStatus: Int { case notDetermined, restricted, denied, authorized }
public class CMHeadphoneMotionManager: NSObject { public class func authorizationStatus() -> CMAuthorizationStatus { .authorized }; public var isDeviceMotionActive: Bool { false }; public var isDeviceMotionAvailable: Bool { true }; public func startDeviceMotionUpdates(to queue: OperationQueue, withHandler handler: @escaping (CMDeviceMotion?, (any Error)?) -> Void) {}; public func stopDeviceMotionUpdates() {} }
