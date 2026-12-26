@_exported import Foundation
public enum LAPolicy: Int { case deviceOwnerAuthentication = 2, deviceOwnerAuthenticationWithBiometrics = 1 }
/// Erkennt dich, oder nicht
public final class LAContext: NSObject {
  nonisolated(unsafe) public static var knows = true, asked = 0
  public var localizedCancelTitle: String?
  public func canEvaluatePolicy(_ p: LAPolicy, error: NSErrorPointer) -> Bool { true }
  public func evaluatePolicy(_ p: LAPolicy, localizedReason: String) async throws -> Bool { Self.asked += 1; return Self.knows }
}
public typealias NSErrorPointer = UnsafeMutablePointer<NSError?>?
