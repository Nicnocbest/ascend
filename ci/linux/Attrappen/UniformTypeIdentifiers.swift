import Foundation
public struct UTType: Hashable, Sendable { public init(exportedAs: String, conformingTo: UTType? = nil) {}; private init() {}; public static let data = UTType(), item = UTType(), image = UTType(), jpeg = UTType() }
