import AVFoundation
import Foundation

public struct CMAcceleration { public var x = 0.0, y = 0.0, z = 0.0 }
public final class CMDeviceMotion: NSObject { public let gravity: CMAcceleration; init(_ g: CMAcceleration) { gravity = g } }
public final class CMMotionManager: NSObject {
    /// So viele messen gerade
    public nonisolated(unsafe) static var active = 0
    private var on = false
    public var isDeviceMotionAvailable: Bool { true }
    public var deviceMotionUpdateInterval = 0.1
    public func startDeviceMotionUpdates() { if !on { on = true; Self.active += 1 } }
    public func stopDeviceMotionUpdates() { if on { on = false; Self.active -= 1 } }
    deinit { if on { Self.active -= 1 } }
    public var deviceMotion: CMDeviceMotion? {
        guard on else { return nil }
        let a = 0.8 + (World.shared.now.walks ? 0.06 * sin(2 * .pi * 1.9 * CACurrentMediaTime()) : 0)
        return CMDeviceMotion(CMAcceleration(x: 0, y: -sin(a), z: -cos(a)))
    }
}
