// Attrappe von AppIntents, nur so viel wie Health.swift braucht
@_exported import Foundation
public struct TypeDisplayRepresentation: ExpressibleByStringLiteral, Sendable { public init(stringLiteral v: String) {} }
public struct DisplayRepresentation: ExpressibleByStringLiteral, Sendable { public init(stringLiteral v: String) {} }
public struct LocalizedStringResource: ExpressibleByStringLiteral, ExpressibleByStringInterpolation, Sendable { public init(stringLiteral v: String) {} }
public struct IntentDescription: Sendable { public init(_ s: LocalizedStringResource) {} }
public protocol AppEnum: RawRepresentable, CaseIterable, Hashable, Sendable where RawValue == String { static var typeDisplayRepresentation: TypeDisplayRepresentation { get }; static var caseDisplayRepresentations: [Self: DisplayRepresentation] { get } }
@propertyWrapper public final class IntentParameter<Value>: @unchecked Sendable {
    var v: Value?
    public init(title: LocalizedStringResource) {}
    public init(title: LocalizedStringResource, default d: Value) { v = d }
    public var wrappedValue: Value { get { v! } set { v = newValue } }
    public var projectedValue: IntentParameter<Value> { self }
}
public protocol IntentResult {}
public struct Done: IntentResult {}
extension IntentResult where Self == Done { public static func result() -> Done { Done() } }
public protocol ParameterSummary {}
public struct ParameterSummaryString<I>: ExpressibleByStringInterpolation {
    public init(stringLiteral v: String) {}
    public init(stringInterpolation: Interpolation) {}
    public struct Interpolation: StringInterpolationProtocol {
        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ s: String) {}
        public mutating func appendInterpolation<V>(_ k: KeyPath<I, IntentParameter<V>>) {}
    }
}
@resultBuilder public struct SummaryBuilder<I> { public static func buildExpression<V>(_ k: KeyPath<I, IntentParameter<V>>) -> Int { 0 }; public static func buildBlock(_ l: Int...) -> Int { 0 } }
public struct IntentParameterSummary<I>: ParameterSummary { public init(_ s: ParameterSummaryString<I>, @SummaryBuilder<I> _ b: () -> Int) {} }
public protocol AppIntent { static var title: LocalizedStringResource { get }; associatedtype P: ParameterSummary; static var parameterSummary: P { get }; associatedtype R: IntentResult; func perform() async throws -> R }
extension AppIntent { public typealias Parameter = IntentParameter; public typealias Summary = IntentParameterSummary<Self> }
public struct NoSummary: ParameterSummary { public init() {} }
extension AppIntent { public static var openAppWhenRun: Bool { false } }
extension AppIntent where P == NoSummary { public static var parameterSummary: NoSummary { NoSummary() } }
public protocol LiveActivityIntent: AppIntent { init(); static var isDiscoverable: Bool { get } }
public struct IntentModes: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let background = IntentModes(rawValue: 1); public enum Foreground: Sendable { case immediate, dynamic, deferred }; public static func foreground(_ m: Foreground) -> IntentModes { IntentModes(rawValue: 2) }; public static let foreground = IntentModes(rawValue: 2) }
extension AppIntent { public func continueInForeground(alwaysConfirm: Bool = true) async throws {} }
public enum IntentAuthenticationPolicy: Sendable { case alwaysAllowed, requiresAuthentication, requiresLocalDeviceAuthentication }
