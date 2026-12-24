import Foundation
import SwiftUI
public protocol ChartContent {}
public struct EmptyMark: ChartContent {}
public struct PlottableValue { public static func value(_ s: String, _ v: Double) -> PlottableValue { .init() }; public static func value(_ s: String, _ v: Date) -> PlottableValue { .init() } }
public struct LineMark: ChartContent { public init(x: PlottableValue, y: PlottableValue) {}; public func foregroundStyle<S: ShapeStyle>(_ s: S) -> LineMark { self }; public func lineStyle(_ s: StrokeStyle) -> LineMark { self } }
public struct Chart<C: ChartContent>: Prim { public nonisolated init<D: RandomAccessCollection, ID: Hashable>(_ d: D, id: KeyPath<D.Element, ID>, content: @escaping (D.Element) -> C) {} }
public protocol AxisMark {}
public struct AxisGridLine: AxisMark { public init() {}; public func foregroundStyle<S: ShapeStyle>(_ s: S) -> AxisGridLine { self } }
public struct AxisValueLabel<C: View>: AxisMark { public init(@ViewBuilder content: () -> C) {} }
public struct AxisPair: AxisMark {}
@resultBuilder public struct AxisMarkBuilder { public static func buildBlock<A: AxisMark>(_ a: A) -> A { a }; public static func buildBlock<A: AxisMark, B: AxisMark>(_ a: A, _ b: B) -> AxisPair { AxisPair() } }
public struct AxisValue { public func `as`<T>(_ t: T.Type) -> T? { nil } }
public enum AxisMarkPosition { case leading, automatic }
public struct AxisMarkValues { public static func automatic(desiredCount: Int) -> AxisMarkValues { .init() } }
public protocol AxisContent {}
public struct AxisMarks<M: AxisMark>: AxisContent { public init(position: AxisMarkPosition = .automatic, values: AxisMarkValues, @AxisMarkBuilder content: @escaping (AxisValue) -> M) {} }
extension View { public nonisolated func chartYAxis<A: AxisContent>(_ a: () -> A) -> some View { EmptyView() }; public nonisolated func chartXAxis<A: AxisContent>(_ a: () -> A) -> some View { EmptyView() } }
