import Foundation
public enum LAPolicy: Int { case deviceOwnerAuthentication = 2, deviceOwnerAuthenticationWithBiometrics = 1 }
public typealias NSErrorPointer = UnsafeMutablePointer<NSError?>?
open class LAContext: NSObject { public override init() {}; public var localizedCancelTitle: String?; public func canEvaluatePolicy(_ p: LAPolicy, error: NSErrorPointer) -> Bool { true }; public func evaluatePolicy(_ p: LAPolicy, localizedReason: String) async throws -> Bool { true } }
