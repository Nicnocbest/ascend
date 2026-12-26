// Attrappe von simd: Matrizen, die es unter Linux nicht gibt
@_exported import Foundation
public typealias simd_float2 = SIMD2<Float>
public typealias simd_float3 = SIMD3<Float>
public typealias simd_float4 = SIMD4<Float>
public struct simd_float4x4: Equatable, Sendable {
    public var columns: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
    public init() { columns = (.zero, .zero, .zero, .zero) }
    public init(columns: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)) { self.columns = columns }
    public var inverse: simd_float4x4 { self }
    public var transpose: simd_float4x4 { self }
    public static func == (a: Self, b: Self) -> Bool { a.columns == b.columns }
    public static func * (a: Self, b: Self) -> Self { a }
    public static func * (a: Self, b: SIMD4<Float>) -> SIMD4<Float> { b }
}
public struct simd_float3x3: Equatable, Sendable {
    public var columns: (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)
    public init() { columns = (.zero, .zero, .zero) }
    public init(columns: (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)) { self.columns = columns }
    public var inverse: simd_float3x3 { self }
    public var transpose: simd_float3x3 { self }
    public static func == (a: Self, b: Self) -> Bool { a.columns == b.columns }
    public static func * (a: Self, b: Self) -> Self { a }
    public static func * (a: Self, b: SIMD3<Float>) -> SIMD3<Float> { b }
}
public let matrix_identity_float4x4 = simd_float4x4()
public func simd_length(_ a: SIMD3<Float>) -> Float { 0 }
public func simd_normalize(_ a: SIMD3<Float>) -> SIMD3<Float> { a }
public func simd_dot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float { 0 }
public func simd_cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> { a }
public func simd_distance(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float { 0 }
