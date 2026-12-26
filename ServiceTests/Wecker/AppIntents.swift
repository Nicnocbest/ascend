// Attrappe von AppIntents, die wirklich etwas ausführt
@_exported import Foundation
public struct LocalizedStringResource: ExpressibleByStringLiteral, ExpressibleByStringInterpolation, Sendable { public let text: String; public init(stringLiteral v: String) { text = v } }
@propertyWrapper public final class IntentParameter<Value>: @unchecked Sendable { var v: Value?; public init(title: LocalizedStringResource) {}; public var wrappedValue: Value { get { v! } set { v = newValue } } }
public protocol IntentResult {}
public struct Done: IntentResult {}
extension IntentResult where Self == Done { public static func result() -> Done { Done() } }
public protocol AppIntent { associatedtype R: IntentResult; func perform() async throws -> R }
extension AppIntent { public typealias Parameter = IntentParameter }
public protocol LiveActivityIntent: AppIntent { init() }
public struct IntentModes: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let background = IntentModes(rawValue: 1) }
public enum IntentAuthenticationPolicy: Sendable { case alwaysAllowed }
