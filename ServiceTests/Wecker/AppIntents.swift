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
public struct IntentModes: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let background = IntentModes(rawValue: 1); public enum Foreground: Sendable { case dynamic }; public static func foreground(_ m: Foreground) -> IntentModes { IntentModes(rawValue: 2) } }
public enum IntentAuthenticationPolicy: Sendable { case alwaysAllowed }
public struct IntentDescription: Sendable { public init(_ s: LocalizedStringResource) {} }
/// So oft kam die App nach vorn, weil ein Kurzbefehl es wollte
@MainActor public enum Front { public static var count = 0, run: () -> Void = {} }
extension AppIntent { public func continueInForeground(alwaysConfirm: Bool = true) async throws { await MainActor.run { Front.count += 1; Front.run() } } }
