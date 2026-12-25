// Attrappe von ActivityKit, nur so viel wie der Wecker braucht
@_exported import Foundation
public protocol ActivityAttributes: Codable { associatedtype ContentState: Codable, Hashable }
public struct AlertConfiguration: Sendable { public struct AlertSound: Sendable { public static var `default`: AlertSound { AlertSound() }; public static func named(_ name: String) -> AlertSound { AlertSound() } } }
