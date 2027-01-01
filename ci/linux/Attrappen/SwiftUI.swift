import UniformTypeIdentifiers
@_exported import UIKit
@_exported import Observation
import Foundation

@MainActor @preconcurrency public protocol View { associatedtype Body: View; @ViewBuilder @MainActor @preconcurrency var body: Self.Body { get } }
extension Never: View { public var body: Never { fatalError() } }
@MainActor @preconcurrency public protocol Prim: View where Body == Never {}
extension Prim { public var body: Never { fatalError() } }
public struct EmptyView: Prim { public nonisolated init() {} }
public struct TupleView<T>: Prim { nonisolated init() {} }
public struct Cond<T: View, F: View>: Prim { nonisolated init() {} }
extension Optional: View where Wrapped: View { public var body: Never { fatalError() } }
@resultBuilder public struct ViewBuilder {
  public static func buildExpression<C: View>(_ c: C) -> C { c }
  public static func buildBlock() -> EmptyView { EmptyView() }
  public static func buildBlock<C: View>(_ c: C) -> C { c }
  public static func buildBlock<each C: View>(_ c: repeat each C) -> TupleView<(repeat each C)> { TupleView() }
  public static func buildIf<C: View>(_ c: C?) -> C? { c }
  public static func buildEither<T: View, F: View>(first: T) -> Cond<T, F> { Cond() }
  public static func buildEither<T: View, F: View>(second: F) -> Cond<T, F> { Cond() }
}
@MainActor @preconcurrency public protocol ViewModifier { associatedtype Body: View; typealias Content = ModContent<Self>; @ViewBuilder @MainActor func body(content: Content) -> Body }
public struct ModContent<M>: Prim { nonisolated init() {} }
public struct Mod<C>: Prim { nonisolated init() {} }
public struct EdgeInsets { public init(top: CGFloat = 0, leading: CGFloat = 0, bottom: CGFloat = 0, trailing: CGFloat = 0) {}; public var top: CGFloat = 0; public var bottom: CGFloat = 0 }

// Grundlagen
public protocol VectorArithmetic {}
extension Double: VectorArithmetic {}
extension CGFloat: VectorArithmetic {}
public struct EmptyAnimatableData: VectorArithmetic {}
public struct AnimatablePair<A: VectorArithmetic, B: VectorArithmetic>: VectorArithmetic { public var first: A; public var second: B; public init(_ a: A, _ b: B) { first = a; second = b } }
public protocol Animatable { associatedtype AnimatableData: VectorArithmetic; var animatableData: AnimatableData { get set } }
extension Animatable where AnimatableData == EmptyAnimatableData { public var animatableData: EmptyAnimatableData { get { EmptyAnimatableData() } set {} } }
public struct UnitPoint: Sendable { public var x: CGFloat; public var y: CGFloat; public init(x: CGFloat, y: CGFloat) { self.x = x; self.y = y }; public static let top = UnitPoint(x: 0, y: 0), bottom = top, leading = top, trailing = top, center = top, topLeading = top }
public struct Alignment: Sendable { public static let center = Alignment(), leading = Alignment(), trailing = Alignment(), top = Alignment(), bottom = Alignment(), topLeading = Alignment(), topTrailing = Alignment(), bottomLeading = Alignment() }
public struct HorizontalAlignment: Sendable { public static let center = HorizontalAlignment(), leading = HorizontalAlignment(), trailing = HorizontalAlignment() }
public struct VerticalAlignment: Sendable { public static let center = VerticalAlignment(), top = VerticalAlignment(), bottom = VerticalAlignment(), firstTextBaseline = VerticalAlignment(), lastTextBaseline = VerticalAlignment() }
public enum TextAlignment { case leading, center, trailing }
public struct Edge { public static let top = Edge(), bottom = Edge(), leading = Edge(), trailing = Edge(); public struct Set: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let top = Set(rawValue: 1), bottom = Set(rawValue: 2), leading = Set(rawValue: 4), trailing = Set(rawValue: 8), horizontal = Set(rawValue: 12), vertical = Set(rawValue: 3), all = Set(rawValue: 15) } }
public enum VerticalEdge { case top, bottom }
public struct Axis { public struct Set: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let horizontal = Set(rawValue: 1), vertical = Set(rawValue: 2) } }
public enum ContentMode { case fit, fill }

// Farben und Formen
public protocol ShapeStyle: Sendable {}
public struct AnyStyle: ShapeStyle {}
extension ShapeStyle { public func opacity(_ o: Double) -> some ShapeStyle { AnyStyle() } }
public struct Color: ShapeStyle, Prim, Hashable { public nonisolated init() {}; public nonisolated init(red: Double, green: Double, blue: Double, opacity: Double = 1) {}; public nonisolated init(white: Double, opacity: Double = 1) {}; public nonisolated func opacity(_ o: Double) -> Color { self }
  public static let white = Color(), black = Color(), clear = Color() }
extension ShapeStyle where Self == Color { public static var white: Color { Color() }; public static var black: Color { Color() }; public static var clear: Color { Color() } }
public struct Gradient: ShapeStyle { public struct Stop: Sendable { public init(color: Color, location: CGFloat) {} }; public init(stops: [Stop]) {}; public init(colors: [Color]) {} }
public struct LinearGradient: ShapeStyle, Prim { public nonisolated init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) {}; public nonisolated init(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) {} }
public struct RadialGradient: ShapeStyle, Prim { public nonisolated init(gradient: Gradient, center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) {}; public nonisolated init(colors: [Color], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) {}; public nonisolated init(stops: [Gradient.Stop], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) {} }
public enum LineCap { case round, butt }
public enum LineJoin { case round, miter }
public struct StrokeStyle { public init(lineWidth: CGFloat = 1, lineCap: LineCap = .butt, lineJoin: LineJoin = .miter, miterLimit: CGFloat = 10, dash: [CGFloat] = [], dashPhase: CGFloat = 0) {} }
public struct FillStyle { public init(eoFill: Bool = false, antialiased: Bool = true) {} }
public enum RoundedCornerStyle { case circular, continuous }
@MainActor @preconcurrency public protocol Shape: Animatable, View, Sendable { nonisolated func path(in rect: CGRect) -> Path }
extension Shape { public typealias AnimatableData = EmptyAnimatableData; public var body: some View { EmptyView() } 
  public nonisolated func fill<S: ShapeStyle>(_ s: S, style: FillStyle = FillStyle()) -> some View { EmptyView() }
  public nonisolated func stroke<S: ShapeStyle>(_ s: S, style: StrokeStyle) -> some View { EmptyView() }
  public nonisolated func stroke<S: ShapeStyle>(_ s: S, lineWidth: CGFloat = 1) -> some View { EmptyView() }
  public nonisolated func trimmedPath(from: CGFloat, to: CGFloat) -> Path { Path() } }
public protocol InsettableShape: Shape {}
extension InsettableShape { public nonisolated func strokeBorder<S: ShapeStyle>(_ s: S, lineWidth: CGFloat = 1) -> some View { EmptyView() }; public nonisolated func strokeBorder<S: ShapeStyle>(_ s: S, style: StrokeStyle) -> some View { EmptyView() } }
public struct Path: Shape { public nonisolated init() {}; public nonisolated init(_ r: CGRect) {}; public nonisolated init(ellipseIn: CGRect) {}; public nonisolated init(roundedRect: CGRect, cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {}; public nonisolated init(_ b: (inout Path) -> Void) {}
  public nonisolated func path(in rect: CGRect) -> Path { self }
  public nonisolated mutating func move(to: CGPoint) {}; public nonisolated mutating func addLine(to: CGPoint) {}; public nonisolated mutating func addLines(_ l: [CGPoint]) {}; public nonisolated mutating func addQuadCurve(to: CGPoint, control: CGPoint) {}
  public nonisolated mutating func addCurve(to: CGPoint, control1: CGPoint, control2: CGPoint) {}; public nonisolated mutating func closeSubpath() {}; public nonisolated mutating func addRect(_ r: CGRect) {}; public nonisolated mutating func addEllipse(in: CGRect) {}; public nonisolated mutating func addPath(_ p: Path) {} }
public struct Rectangle: InsettableShape { public nonisolated init() {}; public nonisolated func path(in rect: CGRect) -> Path { Path() } }
public struct RoundedRectangle: InsettableShape { public nonisolated init(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {}; public nonisolated func path(in rect: CGRect) -> Path { Path() } }
public struct Circle: InsettableShape { public nonisolated init() {}; public nonisolated func path(in rect: CGRect) -> Path { Path() } }
public struct Capsule: InsettableShape { public nonisolated init() {}; public nonisolated func path(in rect: CGRect) -> Path { Path() } }
public struct Ellipse: InsettableShape { public nonisolated init() {}; public nonisolated func path(in rect: CGRect) -> Path { Path() } }
extension Shape where Self == Capsule { public nonisolated static var capsule: Capsule { Capsule() } }
extension Shape where Self == Circle { public nonisolated static var circle: Circle { Circle() } }
extension Shape where Self == Rectangle { public nonisolated static var rect: Rectangle { Rectangle() } }
extension Shape where Self == RoundedRectangle { public nonisolated static func rect(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) -> RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius) } }

// Schrift
public struct Font: Sendable { public struct Weight: Sendable { public static let medium = Weight(), semibold = Weight(), bold = Weight(), light = Weight(), regular = Weight(), heavy = Weight(), black = Weight(), thin = Weight(), ultraLight = Weight() }; public struct Width: Sendable { public static let compressed = Width() }
  public static let largeTitle = Font(), title = Font(), title2 = Font(), title3 = Font(), headline = Font(), body = Font(), subheadline = Font(), footnote = Font(), caption = Font(), caption2 = Font()
  public static func system(size: CGFloat, weight: Weight? = nil) -> Font { Font() }; public func weight(_ w: Weight) -> Font { self }; public func width(_ w: Width) -> Font { self }; public func monospacedDigit() -> Font { self } }
public struct Text: Prim { public nonisolated init<S: StringProtocol>(_ s: S) {} }
public struct Image: Prim { public nonisolated init(systemName: String) {}; public nonisolated init(uiImage: UIImage) {}; public nonisolated init(decorative: CGImage, scale: CGFloat) {}; public nonisolated func resizable() -> Image { self } }

// Zustand
@propertyWrapper public struct State<V> { public init(wrappedValue: V) {}; public init(initialValue: V) {}; public var wrappedValue: V { get { fatalError() } nonmutating set {} }; public var projectedValue: Binding<V> { fatalError() } }
@propertyWrapper @dynamicMemberLookup public struct Binding<V> { public init(get: @escaping () -> V, set: @escaping (V) -> Void) {}; public var wrappedValue: V { get { fatalError() } nonmutating set {} }; public var projectedValue: Binding<V> { self }; public subscript<S>(dynamicMember k: WritableKeyPath<V, S>) -> Binding<S> { fatalError() }; public func animation(_ a: Animation? = nil) -> Binding<V> { self } }
@propertyWrapper public struct Environment<V> { public init(_ k: KeyPath<EnvironmentValues, V>) {}; public init(_ t: V.Type) where V: AnyObject {}; public var wrappedValue: V { fatalError() } }
@propertyWrapper public struct Namespace { public struct ID: Hashable {}; public init() {}; public var wrappedValue: ID { ID() } }
@MainActor public struct DismissAction { public func callAsFunction() {} }
@MainActor public struct OpenURLAction { public func callAsFunction(_ u: URL) {} }
public enum ScenePhase { case active, inactive, background }
public struct EnvironmentValues { public var dismiss: DismissAction { fatalError() }; public var openURL: OpenURLAction { fatalError() }; public var accessibilityReduceMotion: Bool { false }; public var isEnabled: Bool { true }; public var scenePhase: ScenePhase { .active }; public var locale = Locale.current }

// Behälter
public struct VStack<C: View>: Prim { public nonisolated init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
public struct HStack<C: View>: Prim { public nonisolated init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
public struct LazyHStack<C: View>: Prim { public nonisolated init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
public struct ZStack<C: View>: Prim { public nonisolated init(alignment: Alignment = .center, @ViewBuilder content: () -> C) {} }
public struct Group<C: View>: Prim { public nonisolated init(@ViewBuilder content: () -> C) {} }
public struct Spacer: Prim { public nonisolated init(minLength: CGFloat? = nil) {} }
public struct ScrollView<C: View>: Prim { public nonisolated init(_ a: Axis.Set = .vertical, @ViewBuilder content: () -> C) {} }
public struct ForEach<D: RandomAccessCollection, ID: Hashable, C: View>: Prim { public nonisolated init(_ d: D, id: KeyPath<D.Element, ID>, @ViewBuilder content: @escaping (D.Element) -> C) {} }
extension ForEach where D.Element: Identifiable, ID == D.Element.ID { public nonisolated init(_ d: D, @ViewBuilder content: @escaping (D.Element) -> C) {} }
public struct GeometryProxy { public var size: CGSize { .zero }; public var safeAreaInsets: EdgeInsets { EdgeInsets() }; public func frame<S: CoordinateSpaceProtocol>(in: S) -> CGRect { .zero }; public subscript<T>(a: Anchor<T>) -> T { fatalError() } }
public protocol CoordinateSpaceProtocol {}
public struct ScrollSpace: CoordinateSpaceProtocol {}
extension CoordinateSpaceProtocol where Self == ScrollSpace { public static var scrollView: ScrollSpace { ScrollSpace() } }
public struct GeometryReader<C: View>: Prim { public nonisolated init(@ViewBuilder content: @escaping (GeometryProxy) -> C) {} }
public struct Button<L: View>: Prim { public nonisolated init(action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> L) {}; public nonisolated init(role: ButtonRole?, action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> L) {} }
public enum ButtonRole { case destructive, cancel }
extension Button where L == Text { public nonisolated init<S: StringProtocol>(_ s: S, action: @escaping @MainActor () -> Void) {}; public nonisolated init<S: StringProtocol>(_ s: S, role: ButtonRole?, action: @escaping @MainActor () -> Void) {} }
extension Button where L == Label<Text, Image> { public nonisolated init<S: StringProtocol>(_ s: S, systemImage: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) {}; public nonisolated init<S: StringProtocol>(_ s: S, systemImage: String, action: @escaping @MainActor () -> Void) {} }
public struct Label<T: View, I: View>: Prim {}
extension Label where T == Text, I == Image { public nonisolated init<S: StringProtocol>(_ s: S, systemImage: String) {} }
public struct Menu<L: View, C: View>: Prim { public nonisolated init(@ViewBuilder content: () -> C, @ViewBuilder label: () -> L) {} }
extension Menu where L == Text { public nonisolated init<S: StringProtocol>(_ s: S, @ViewBuilder content: () -> C) {} }
public struct ProgressView: Prim { public nonisolated init() {} }
public struct Toggle<L: View>: Prim { public nonisolated init(isOn: Binding<Bool>, @ViewBuilder label: () -> L) {} }
extension Toggle where L == Text { public nonisolated init<S: StringProtocol>(_ s: S, isOn: Binding<Bool>) {} }
public struct DatePickerComponents: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let date = Self(rawValue: 1), hourAndMinute = Self(rawValue: 2) }
public struct DatePicker<L: View>: Prim { public nonisolated init(selection: Binding<Date>, displayedComponents: DatePickerComponents, @ViewBuilder label: () -> L) {} }
extension DatePicker where L == Text { public nonisolated init<S: StringProtocol>(_ s: S, selection: Binding<Date>, displayedComponents: DatePickerComponents) {}; public nonisolated init<S: StringProtocol>(_ s: S, selection: Binding<Date>, in: PartialRangeThrough<Date>, displayedComponents: DatePickerComponents) {} ; public nonisolated init(_ t: String, selection: Binding<Date>, in: ClosedRange<Date>, displayedComponents: DatePickerComponents) {} }
public struct NavigationStack<C: View>: Prim { public nonisolated init(@ViewBuilder root: () -> C) {}; public nonisolated init<P>(path: Binding<P>, @ViewBuilder root: () -> C) {} }
public struct NavigationLink<L: View, D: View>: Prim {}
extension NavigationLink where L == Text { public nonisolated init<S: StringProtocol>(_ s: S, @ViewBuilder destination: () -> D) {} }
public struct List<C: View>: Prim { public nonisolated init(@ViewBuilder content: () -> C) {} }
public struct Section<P: View, C: View, F: View>: Prim {}
extension Section where P == Text, F == EmptyView { public nonisolated init<S: StringProtocol>(_ s: S, @ViewBuilder content: () -> C) {} }
extension Section where P == EmptyView, F == EmptyView { public nonisolated init(@ViewBuilder content: () -> C) {} }
extension Section where P == EmptyView { public nonisolated init(@ViewBuilder content: () -> C, @ViewBuilder footer: () -> F) {} }
public struct Stepper<L: View>: Prim { public nonisolated init<V: Strideable>(value: Binding<V>, in: ClosedRange<V>, step: V.Stride, @ViewBuilder label: () -> L) {} }
public struct ShareLink<L: View>: Prim { public nonisolated init(item: URL, @ViewBuilder label: () -> L) {}; public nonisolated init(item: String, @ViewBuilder label: () -> L) {}
  public nonisolated init<I: Transferable>(item: I, preview: SharePreview, @ViewBuilder label: () -> L) {} }
public struct SharePreview { public init<I: Transferable>(_ title: String, image: I) {} }
@MainActor public final class ImageRenderer<Content: View> { public init(content: Content) {}; public var scale: CGFloat = 1; public var uiImage: UIImage? { nil } }
public struct TabView<C: View>: Prim { public nonisolated init<S: Hashable>(selection: Binding<S>, @ViewBuilder content: () -> C) {} }
public struct Tab<V: Hashable, C: View>: Prim { public nonisolated init<S: StringProtocol>(_ s: S, systemImage: String, value: V, @ViewBuilder content: () -> C) {} }
public protocol ToolbarContent {}
public enum ToolbarItemPlacement { case primaryAction, confirmationAction, cancellationAction, topBarLeading, topBarTrailing }
public struct ToolbarItem<C: View>: ToolbarContent { public init(placement: ToolbarItemPlacement, @ViewBuilder content: () -> C) {} }
extension Optional: ToolbarContent where Wrapped: ToolbarContent {}
@resultBuilder public struct ToolbarBuilder { public static func buildIf<C: ToolbarContent>(_ c: C?) -> C? { c }; public static func buildBlock<C: ToolbarContent>(_ c: C) -> C { c }; public static func buildBlock<C: ToolbarContent, D: ToolbarContent>(_ c: C, _ d: D) -> C { c } }

// Zeichnen
public struct GraphicsContext { public struct Shading { public static func color(_ c: Color) -> Shading { Shading() }; public static func linearGradient(_ g: Gradient, startPoint: CGPoint, endPoint: CGPoint) -> Shading { Shading() }; public static func radialGradient(_ g: Gradient, center: CGPoint, startRadius: CGFloat, endRadius: CGFloat) -> Shading { Shading() }; public static func tiledImage(_ i: Image, origin: CGPoint = .zero, scale: CGFloat = 1) -> Shading { Shading() } }
  public struct Filter { public static func blur(radius: CGFloat) -> Filter { Filter() }; public static func shadow(color: Color = Color(), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> Filter { Filter() } }
  public struct BlendMode { public static let plusLighter = BlendMode(), overlay = BlendMode(), normal = BlendMode(), screen = BlendMode() }
  public var opacity = 1.0; public var blendMode = BlendMode.normal
  public func fill(_ p: Path, with: Shading, style: FillStyle = FillStyle()) {}; public func stroke(_ p: Path, with: Shading, style: StrokeStyle) {}; public func stroke(_ p: Path, with: Shading, lineWidth: CGFloat = 1) {}
  public mutating func addFilter(_ f: Filter) {}; public mutating func translateBy(x: CGFloat, y: CGFloat) {}; public mutating func scaleBy(x: CGFloat, y: CGFloat) {}; public mutating func clip(to: Path, style: FillStyle = FillStyle()) {}; public func drawLayer(content: (inout GraphicsContext) throws -> Void) rethrows {} }
public struct Canvas: Prim { public nonisolated init(opaque: Bool = false, renderer: @escaping (inout GraphicsContext, CGSize) -> Void) {} }
public protocol TimelineSchedule {}
public struct AnimationSchedule: TimelineSchedule {}
public struct PeriodicSchedule: TimelineSchedule {}
extension TimelineSchedule where Self == AnimationSchedule { public static var animation: AnimationSchedule { AnimationSchedule() }; public static func animation(minimumInterval: Double? = nil, paused: Bool = false) -> AnimationSchedule { AnimationSchedule() } }
extension TimelineSchedule where Self == PeriodicSchedule { public static func periodic(from: Date, by: TimeInterval) -> PeriodicSchedule { PeriodicSchedule() } }
public struct TimelineContext { public var date: Date { Date() } }
public struct TimelineView<S: TimelineSchedule, C: View>: Prim { public nonisolated init(_ s: S, @ViewBuilder content: @escaping (TimelineContext) -> C) {} }

// Level-Seite und Feier
extension Shape { public nonisolated func trim(from startFraction: CGFloat = 0, to endFraction: CGFloat = 1) -> some Shape { Path() } }
extension View { public nonisolated func dynamicTypeSize(_ size: DynamicTypeSize) -> some View { EmptyView() } }
extension PresentationDetent { public static func height(_ height: CGFloat) -> PresentationDetent { PresentationDetent() } }
extension Alignment { public static let bottomTrailing = Alignment() }
public struct GridItem { public enum Size { case fixed(CGFloat), flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity), adaptive(minimum: CGFloat, maximum: CGFloat = .infinity) }; public init(_ size: Size = .flexible(), spacing: CGFloat? = nil, alignment: Alignment? = nil) {} }
public struct LazyVGrid<C: View>: Prim { public nonisolated init(columns: [GridItem], alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }

// Bewegung
public struct Animation: Sendable, Equatable { public static let snappy = Animation(), smooth = Animation(), easeOut = Animation(); public static func easeIn(duration: Double) -> Animation { Animation() }; public static func smooth(duration: Double = 0.5, extraBounce: Double = 0) -> Animation { Animation() }; public static func snappy(duration: Double = 0.5, extraBounce: Double = 0) -> Animation { Animation() }; public static func easeOut(duration: Double) -> Animation { Animation() }; public static func easeInOut(duration: Double) -> Animation { Animation() }; public static func linear(duration: Double) -> Animation { Animation() }; public static func spring(duration: Double = 0.5, bounce: Double = 0) -> Animation { Animation() }; public func delay(_ d: Double) -> Animation { self } }
public func withAnimation<R>(_ a: Animation? = nil, _ b: () throws -> R) rethrows -> R { try b() }
public protocol Transition {}
public struct OpacityTransition: Transition {}
public struct BlurReplaceTransition: Transition {}
extension Transition where Self == BlurReplaceTransition { public static var blurReplace: BlurReplaceTransition { BlurReplaceTransition() } }
extension Transition where Self == OpacityTransition { public static var opacity: OpacityTransition { OpacityTransition() } }
public struct SymbolReplace {}
public struct ContentTransition { public static let opacity = ContentTransition(); public static func numericText(countsDown: Bool = false) -> ContentTransition { ContentTransition() }; public static func symbolEffect(_ e: SymbolEffectStub) -> ContentTransition { ContentTransition() } }
public struct SymbolEffectStub { public static let replace = SymbolEffectStub() }
public struct SensoryFeedback: Equatable { public enum Weight { case light, medium, heavy }; public static let selection = SensoryFeedback(), success = SensoryFeedback(), warning = SensoryFeedback(), error = SensoryFeedback(); public static func impact(weight: Weight = .medium, intensity: Double = 1) -> SensoryFeedback { SensoryFeedback() } }
public struct Glass { public static let regular = Glass(), clear = Glass(); public func interactive(_ b: Bool = true) -> Glass { self }; public func tint(_ c: Color?) -> Glass { self } }
public enum BlendMode { case plusLighter, overlay, normal, screen }
public enum ColorScheme { case dark, light }
public struct PresentationDetent: Hashable { public static let medium = PresentationDetent(), large = PresentationDetent(); public static func fraction(_ f: CGFloat) -> PresentationDetent { PresentationDetent() } }
public enum Visibility { case hidden, visible, automatic }
public struct ScrollIndicatorVisibility { public static let hidden = ScrollIndicatorVisibility() }
public struct ButtonRepeatBehavior { public static let enabled = ButtonRepeatBehavior() }
public enum ControlSize { case large, regular }
public struct AccessibilityTraits: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let isImage = Self(rawValue: 8), isHeader = Self(rawValue: 1), isSelected = Self(rawValue: 2), isButton = Self(rawValue: 4) }
public struct AccessibilityChildBehavior { public static let ignore = AccessibilityChildBehavior(), combine = AccessibilityChildBehavior(), contain = AccessibilityChildBehavior() }
public enum AccessibilityAdjustmentDirection { case increment, decrement }
public enum NavigationBarDisplayMode { case inline, large }
public enum ToolbarPlacementStub { case navigationBar }
public struct ScrollBounceBehavior { public static let basedOnSize = ScrollBounceBehavior() }
public struct ViewAligned {}
public struct ScrollTargetStub { public static let viewAligned = ScrollTargetStub() }
public struct ContentMarginPlacement { public static let scrollContent = ContentMarginPlacement() }
public struct ScrollPosition { public init() {}; public mutating func scrollTo(y: CGFloat) {} }
public struct ScrollGeometry { public var contentOffset: CGPoint { .zero }; public var contentInsets: EdgeInsets { EdgeInsets() } }

// Knöpfe
@MainActor @preconcurrency public protocol ButtonStyle { associatedtype Body: View; typealias Configuration = ButtonStyleConfiguration; @ViewBuilder func makeBody(configuration: Configuration) -> Body }
public struct ButtonStyleConfiguration { public struct Label: Prim {}; public var label: Label { Label() }; public var isPressed: Bool { false } }
public struct PlainButtonStyle: ButtonStyle { public func makeBody(configuration: Configuration) -> some View { EmptyView() } }
extension ButtonStyle where Self == PlainButtonStyle { public static var plain: PlainButtonStyle { PlainButtonStyle() } }

// Gesten
public protocol Gesture {}
public struct DragGesture: Gesture { public struct Value { public var location: CGPoint { .zero }; public var startLocation: CGPoint { .zero }; public var translation: CGSize { .zero } }; public init(minimumDistance: CGFloat = 10) {}; public func onChanged(_ a: @escaping @MainActor (Value) -> Void) -> DragGesture { self }; public func onEnded(_ a: @escaping @MainActor (Value) -> Void) -> DragGesture { self } }
public struct UIGestureRecognizerRepresentableContext<R> { public struct Converter { public var localLocation: CGPoint { .zero } }; public var converter: Converter { Converter() } }
@MainActor @preconcurrency public protocol UIGestureRecognizerRepresentable { associatedtype UIGestureRecognizerType: UIGestureRecognizer; typealias Context = UIGestureRecognizerRepresentableContext<Self>; func makeUIGestureRecognizer(context: Context) -> UIGestureRecognizerType; func handleUIGestureRecognizerAction(_ r: UIGestureRecognizerType, context: Context) }
public struct UIViewRepresentableContext<R> {}
@MainActor @preconcurrency public protocol UIViewRepresentable: View where Body == Never { associatedtype UIViewType: UIView; typealias Context = UIViewRepresentableContext<Self>; func makeUIView(context: Context) -> UIViewType; func updateUIView(_ v: UIViewType, context: Context) }
extension UIViewRepresentable { public var body: Never { fatalError() } }
public struct UIViewControllerRepresentableContext<R: UIViewControllerRepresentable> { public var coordinator: R.Coordinator { fatalError() } }
@MainActor @preconcurrency public protocol UIViewControllerRepresentable: View where Body == Never { associatedtype UIViewControllerType: UIViewController; associatedtype Coordinator = Void; typealias Context = UIViewControllerRepresentableContext<Self>; func makeUIViewController(context: Context) -> UIViewControllerType; func updateUIViewController(_ v: UIViewControllerType, context: Context); func makeCoordinator() -> Coordinator }
extension UIViewControllerRepresentable { public var body: Never { fatalError() } }

// Weitergeben
public struct Anchor<T> { public struct Source {} }
extension Anchor.Source where T == CGPoint { public static var center: Anchor<CGPoint>.Source { .init() } }
public protocol PreferenceKey { associatedtype Value; static var defaultValue: Value { get }; static func reduce(value: inout Value, nextValue: () -> Value) }
public protocol VisualEffect {}
public struct EmptyVisualEffect: VisualEffect {}
extension VisualEffect { public func scaleEffect(_ s: CGFloat, anchor: UnitPoint = .center) -> some VisualEffect { EmptyVisualEffect() }; public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some VisualEffect { EmptyVisualEffect() } }

extension View {
  public nonisolated func modifier<M: ViewModifier>(_ m: M) -> some View { EmptyView() }
  public nonisolated func padding(_ e: Edge.Set, _ v: CGFloat? = nil) -> some View { EmptyView() }
  public nonisolated func padding(_ v: CGFloat) -> some View { EmptyView() }
  public nonisolated func padding() -> some View { EmptyView() }
  public nonisolated func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View { EmptyView() }
  public nonisolated func frame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil, minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil, alignment: Alignment = .center) -> some View { EmptyView() }
  public nonisolated func font(_ f: Font?) -> some View { EmptyView() }
  public nonisolated func foregroundStyle<S: ShapeStyle>(_ s: S) -> some View { EmptyView() }
  public nonisolated func tint(_ c: Color?) -> some View { EmptyView() }
  public nonisolated func opacity(_ o: Double) -> some View { EmptyView() }
  public nonisolated func background<S: ShapeStyle, T: Shape>(_ s: S, in: T, fillStyle: FillStyle = FillStyle()) -> some View { EmptyView() }
  public nonisolated func background<S: ShapeStyle>(_ s: S, ignoresSafeAreaEdges: Edge.Set = .all) -> some View { EmptyView() }
  public nonisolated func background<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { EmptyView() }
  public nonisolated func overlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { EmptyView() }
  public nonisolated func mask<V: View>(alignment: Alignment = .center, @ViewBuilder _ m: () -> V) -> some View { EmptyView() }
  public nonisolated func clipShape<S: Shape>(_ s: S, style: FillStyle = FillStyle()) -> some View { EmptyView() }
  public nonisolated func contentShape<S: Shape>(_ s: S) -> some View { EmptyView() }
  public nonisolated func clipped() -> some View { EmptyView() }
  public nonisolated func shadow(color: Color = Color(), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View { EmptyView() }
  public nonisolated func glassEffect<S: Shape>(_ g: Glass = .regular, in: S) -> some View { EmptyView() }
  public nonisolated func scaleEffect(_ s: CGFloat, anchor: UnitPoint = .center) -> some View { EmptyView() }
  public nonisolated func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> some View { EmptyView() }
  public nonisolated func offset(x: CGFloat = 0, y: CGFloat = 0) -> some View { EmptyView() }
  public nonisolated func position(_ p: CGPoint) -> some View { EmptyView() }
  public nonisolated func position(x: CGFloat = 0, y: CGFloat = 0) -> some View { EmptyView() }
  public nonisolated func aspectRatio(_ r: CGFloat? = nil, contentMode: ContentMode) -> some View { EmptyView() }
  public nonisolated func scaledToFill() -> some View { EmptyView() }
  public nonisolated func scaledToFit() -> some View { EmptyView() }
  public nonisolated func ignoresSafeArea(edges: Edge.Set = .all) -> some View { EmptyView() }
  public nonisolated func safeAreaInset<V: View>(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View { EmptyView() }
  public nonisolated func lineLimit(_ n: Int?) -> some View { EmptyView() }
  public nonisolated func minimumScaleFactor(_ f: CGFloat) -> some View { EmptyView() }
  public nonisolated func multilineTextAlignment(_ a: TextAlignment) -> some View { EmptyView() }
  public nonisolated func monospacedDigit() -> some View { EmptyView() }
  public nonisolated func tracking(_ t: CGFloat) -> some View { EmptyView() }
  public nonisolated func fixedSize(horizontal: Bool, vertical: Bool) -> some View { EmptyView() }
  public nonisolated func layoutPriority(_ p: Double) -> some View { EmptyView() }
  public nonisolated func id<I: Hashable>(_ i: I) -> some View { EmptyView() }
  public nonisolated func animation<V: Equatable>(_ a: Animation?, value: V) -> some View { EmptyView() }
  public nonisolated func transition<T: Transition>(_ t: T) -> some View { EmptyView() }
  public nonisolated func contentTransition(_ t: ContentTransition) -> some View { EmptyView() }
  public nonisolated func matchedGeometryEffect<I: Hashable>(id: I, in: Namespace.ID) -> some View { EmptyView() }
  public nonisolated func blendMode(_ b: BlendMode) -> some View { EmptyView() }
  public nonisolated func allowsHitTesting(_ b: Bool) -> some View { EmptyView() }
  public nonisolated func disabled(_ b: Bool) -> some View { EmptyView() }
  public nonisolated func buttonStyle<S: ButtonStyle>(_ s: S) -> some View { EmptyView() }
  public nonisolated func buttonRepeatBehavior(_ b: ButtonRepeatBehavior) -> some View { EmptyView() }
  public nonisolated func controlSize(_ c: ControlSize) -> some View { EmptyView() }
  public nonisolated func gesture<G: Gesture>(_ g: G) -> some View { EmptyView() }
  public nonisolated func gesture<G: UIGestureRecognizerRepresentable>(_ g: G) -> some View { EmptyView() }
  public nonisolated func onTapGesture(count: Int = 1, perform: @escaping @MainActor () -> Void) -> some View { EmptyView() }
  public nonisolated func onTapGesture(perform: @escaping @MainActor (CGPoint) -> Void) -> some View { EmptyView() }
  public nonisolated func onAppear(perform: (@MainActor () -> Void)? = nil) -> some View { EmptyView() }
  public nonisolated func onDisappear(perform: (@MainActor () -> Void)? = nil) -> some View { EmptyView() }
  public nonisolated func task(_ a: @escaping @MainActor () async -> Void) -> some View { EmptyView() }
  public nonisolated func task<I: Equatable>(id: I, _ a: @escaping @MainActor () async -> Void) -> some View { EmptyView() }
  public nonisolated func onChange<V: Equatable>(of: V, initial: Bool = false, _ a: @escaping @MainActor (V, V) -> Void) -> some View { EmptyView() }
  public nonisolated func onChange<V: Equatable>(of: V, initial: Bool = false, _ a: @escaping @MainActor () -> Void) -> some View { EmptyView() }
  public nonisolated func sensoryFeedback<T: Equatable>(_ f: SensoryFeedback, trigger: T) -> some View { EmptyView() }
  public nonisolated func sensoryFeedback<T: Equatable>(_ f: SensoryFeedback, trigger: T, condition: @escaping (T, T) -> Bool) -> some View { EmptyView() }
  public nonisolated func sheet<V: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> V) -> some View { EmptyView() }
  public nonisolated func sheet<I: Identifiable, V: View>(item: Binding<I?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (I) -> V) -> some View { EmptyView() }
  public nonisolated func fullScreenCover<V: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> V) -> some View { EmptyView() }
  public nonisolated func fullScreenCover<I: Identifiable, V: View>(item: Binding<I?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (I) -> V) -> some View { EmptyView() }
  public nonisolated func alert<S: StringProtocol, V: View>(_ s: S, isPresented: Binding<Bool>, @ViewBuilder actions: () -> V) -> some View { EmptyView() }
  public nonisolated func confirmationDialog<S: StringProtocol, V: View>(_ s: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> V) -> some View { EmptyView() }
  public nonisolated func presentationDetents(_ d: Set<PresentationDetent>) -> some View { EmptyView() }
  public nonisolated func presentationDragIndicator(_ visibility: Visibility) -> some View { EmptyView() }
  public nonisolated func scrollIndicators(_ v: ScrollIndicatorVisibility) -> some View { EmptyView() }
  public nonisolated func scrollPosition(_ p: Binding<ScrollPosition>) -> some View { EmptyView() }
  public nonisolated func scrollPosition<I: Hashable>(id: Binding<I?>, anchor: UnitPoint? = nil) -> some View { EmptyView() }
  public nonisolated func scrollTargetLayout() -> some View { EmptyView() }
  public nonisolated func scrollTargetBehavior(_ b: ScrollTargetStub) -> some View { EmptyView() }
  public nonisolated func scrollBounceBehavior(_ b: ScrollBounceBehavior) -> some View { EmptyView() }
  public nonisolated func scrollContentBackground(_ v: Visibility) -> some View { EmptyView() }
  public nonisolated func defaultScrollAnchor(_ a: UnitPoint?) -> some View { EmptyView() }
  public nonisolated func contentMargins(_ e: Edge.Set, _ v: CGFloat?, for: ContentMarginPlacement) -> some View { EmptyView() }
  public nonisolated func onScrollVisibilityChange(threshold: Double = 0.5, _ a: @escaping @MainActor (Bool) -> Void) -> some View { EmptyView() }
  public nonisolated func onScrollGeometryChange<T: Equatable>(for: T.Type, of: @escaping (ScrollGeometry) -> T, action: @escaping @MainActor (T, T) -> Void) -> some View { EmptyView() }
  public nonisolated func visualEffect<E: VisualEffect>(_ e: @escaping (EmptyVisualEffect, GeometryProxy) -> E) -> some View { EmptyView() }
  public nonisolated func anchorPreference<A, K: PreferenceKey>(key: K.Type, value: Anchor<A>.Source, transform: @escaping (Anchor<A>) -> K.Value) -> some View { EmptyView() }
  public nonisolated func overlayPreferenceValue<K: PreferenceKey, V: View>(_ k: K.Type, @ViewBuilder _ t: @escaping (K.Value) -> V) -> some View { EmptyView() }
  public nonisolated func navigationTitle<S: StringProtocol>(_ s: S) -> some View { EmptyView() }
  public nonisolated func navigationBarTitleDisplayMode(_ m: NavigationBarDisplayMode) -> some View { EmptyView() }
  public nonisolated func toolbar<C: ToolbarContent>(@ToolbarBuilder content: () -> C) -> some View { EmptyView() }
  public nonisolated func toolbarBackground(_ v: Visibility, for: ToolbarPlacementStub) -> some View { EmptyView() }
  public nonisolated func statusBarHidden(_ b: Bool = true) -> some View { EmptyView() }
  public nonisolated func environment<V>(_ k: WritableKeyPath<EnvironmentValues, V>, _ v: V) -> some View { EmptyView() }
  public nonisolated func environment<V: AnyObject>(_ v: V?) -> some View { EmptyView() }
  public nonisolated func preferredColorScheme(_ c: ColorScheme?) -> some View { EmptyView() }
  public nonisolated func accessibilityHidden(_ b: Bool) -> some View { EmptyView() }
  public nonisolated func accessibilityLabel<S: StringProtocol>(_ s: S) -> some View { EmptyView() }
  public nonisolated func accessibilityValue<S: StringProtocol>(_ s: S) -> some View { EmptyView() }
  public nonisolated func accessibilityHint<S: StringProtocol>(_ s: S) -> some View { EmptyView() }
  public nonisolated func accessibilityIdentifier(_ s: String) -> some View { EmptyView() }
  public nonisolated func accessibilityElement(children: AccessibilityChildBehavior = .ignore) -> some View { EmptyView() }
  public nonisolated func accessibilityAddTraits(_ t: AccessibilityTraits) -> some View { EmptyView() }
  public nonisolated func accessibilityAdjustableAction(_ a: @escaping @MainActor (AccessibilityAdjustmentDirection) -> Void) -> some View { EmptyView() }
}
@MainActor public protocol Scene {}
public struct WindowGroup<C: View>: Scene { public init(@ViewBuilder content: () -> C) {} }
@MainActor public protocol App { associatedtype S: Scene; var body: S { get }; init() }
extension App { public static func main() {} }
// Dateien, Fenster und was sonst für Einstellungen und Training fehlt
@MainActor public final class UIHostingController<C: View>: UIViewController { public init(rootView: C) { super.init() } }
import UniformTypeIdentifiers
public final class FileWrapper { public init(regularFileWithContents: Data) {}; public var regularFileContents: Data? { nil } }
public struct FileDocumentReadConfiguration { public var file: FileWrapper { fatalError() } }
public struct FileDocumentWriteConfiguration {}
@preconcurrency public protocol FileDocument { typealias ReadConfiguration = FileDocumentReadConfiguration; typealias WriteConfiguration = FileDocumentWriteConfiguration; static var readableContentTypes: [UTType] { get }; init(configuration: ReadConfiguration) throws; func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper }
extension View {
  public nonisolated func fileExporter<D: FileDocument>(isPresented: Binding<Bool>, document: D?, contentType: UTType, defaultFilename: String? = nil, onCompletion: @escaping @MainActor (Result<URL, Error>) -> Void) -> some View { EmptyView() }
  public nonisolated func fileImporter(isPresented: Binding<Bool>, allowedContentTypes: [UTType], onCompletion: @escaping @MainActor (Result<URL, Error>) -> Void) -> some View { EmptyView() }
  public nonisolated func alert<S: StringProtocol, T, A: View, M: View>(_ s: S, isPresented: Binding<Bool>, presenting: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View { EmptyView() }
}
public enum DynamicTypeSize: Int, Comparable, Sendable { case xSmall, small, medium, large, xLarge, xxLarge, xxxLarge, accessibility1; public static func < (l: Self, r: Self) -> Bool { l.rawValue < r.rawValue }; public var isAccessibilitySize: Bool { false } }
extension EnvironmentValues { public var dynamicTypeSize: DynamicTypeSize { .large }; public var isPresented: Bool { false }; public var defaultMinListRowHeight: CGFloat { get { 0 } set {} } }
extension View { public nonisolated func dynamicTypeSize(_ r: PartialRangeThrough<DynamicTypeSize>) -> some View { EmptyView() } }
public struct ListStyleStub { public static let insetGrouped = ListStyleStub() }
extension NavigationLink { public nonisolated init(@ViewBuilder destination: () -> D, @ViewBuilder label: () -> L) {} }
extension DatePicker where L == Text { public nonisolated init<S: StringProtocol>(_ s: S, selection: Binding<Date>, in: PartialRangeFrom<Date>, displayedComponents: DatePickerComponents) {} }
extension View {
  public nonisolated func listStyle(_ s: ListStyleStub) -> some View { EmptyView() }
  public nonisolated func listSectionSpacing(_ v: CGFloat) -> some View { EmptyView() }
  public nonisolated func listRowBackground<V: View>(_ v: V?) -> some View { EmptyView() }
  public nonisolated func listRowSeparator(_ v: Visibility, edges: VerticalEdgeSet = .all) -> some View { EmptyView() }
  public nonisolated func listRowSeparatorTint(_ c: Color?) -> some View { EmptyView() }
  public nonisolated func listRowInsets(_ e: EdgeInsets?) -> some View { EmptyView() }
}
public struct VerticalEdgeSet { public static let top = VerticalEdgeSet(), bottom = VerticalEdgeSet(), all = VerticalEdgeSet() }

extension ShareLink where L == EmptyView { public nonisolated init(item: String) { self.init(item: URL(fileURLWithPath: ""), label: { EmptyView() }) } }
public struct Link<L: View>: Prim { public nonisolated init(destination: URL, @ViewBuilder label: () -> L) {} }
extension View {
  public func navigationDestination<V: View>(isPresented: Binding<Bool>, @ViewBuilder destination: () -> V) -> some View { self }
  public func navigationDestination<I: Hashable, V: View>(item: Binding<I?>, @ViewBuilder destination: (I) -> V) -> some View { self }
  public nonisolated func navigationDestination<D: Hashable, C: View>(for: D.Type, @ViewBuilder destination: @escaping (D) -> C) -> some View { EmptyView() }
}
extension Text { public func strikethrough(_ on: Bool = true, color: Color? = nil) -> Text { self } }

public struct EveryMinuteSchedule: TimelineSchedule { public init() {} }
extension TimelineSchedule where Self == EveryMinuteSchedule { public static var everyMinute: EveryMinuteSchedule { EveryMinuteSchedule() } }
public struct Angle { public static func degrees(_ d: Double) -> Angle { Angle() } }
extension View {
  public nonisolated func rotationEffect(_ a: Angle, anchor: UnitPoint = .center) -> some View { EmptyView() }
  public nonisolated func fixedSize() -> some View { EmptyView() }
  public nonisolated func alert<S: StringProtocol, A: View, M: View>(_ s: S, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { EmptyView() }
}
public struct VStackLayout { public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) {} }
public struct HStackLayout { public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) {} }
public struct AnyLayout { public init(_ l: VStackLayout) {}; public init(_ l: HStackLayout) {}; public func callAsFunction<C: View>(@ViewBuilder _ c: () -> C) -> some View { EmptyView() } }
extension Path { public func subtracting(_ o: Path, eoFill: Bool = false) -> Path { self } }

extension State where V: ExpressibleByNilLiteral { public init() { self.init(wrappedValue: nil) } }

extension GraphicsContext { public mutating func clipToLayer(opacity: Double = 1, content: (inout GraphicsContext) throws -> Void) rethrows {} }

public struct ViewThatFits<C: View>: Prim { public nonisolated init(in axes: Axis.Set = [.horizontal, .vertical], @ViewBuilder content: () -> C) {} }
public struct LazyVStack<C: View>: Prim { public nonisolated init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, pinnedViews: Int = 0, @ViewBuilder content: () -> C) {} }
extension NavigationLink where D == Never { public nonisolated init<P: Hashable>(value: P?, @ViewBuilder label: () -> L) {} }
public struct AnyTransition: Sendable {
  public static func offset(x: CGFloat = 0, y: CGFloat = 0) -> AnyTransition { AnyTransition() }
  public static func move(edge: Edge) -> AnyTransition { AnyTransition() }
  public static var opacity: AnyTransition { AnyTransition() }
  public func combined(with other: AnyTransition) -> AnyTransition { self }
  public static func asymmetric(insertion: AnyTransition, removal: AnyTransition) -> AnyTransition { AnyTransition() }
  public func animation(_ a: Animation?) -> AnyTransition { self }
}
extension View {
  public nonisolated func transition(_ t: AnyTransition) -> some View { EmptyView() }
  public nonisolated func confirmationDialog<S: StringProtocol, A: View, M: View, T>(_ s: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting data: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View { EmptyView() }
  public nonisolated func confirmationDialog<S: StringProtocol, A: View, M: View>(_ s: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { EmptyView() }
  public nonisolated func accessibilityAction<S: StringProtocol>(named name: S, _ handler: @escaping () -> Void) -> some View { EmptyView() }
}

// Vergleich in Journey
public protocol TransferRepresentation { associatedtype Item }
public struct NamedRepresentation<Item>: TransferRepresentation {}
extension TransferRepresentation { public func suggestedFileName(_ name: String) -> some TransferRepresentation { NamedRepresentation<Item>() } }
public protocol Transferable: Sendable { associatedtype Representation: TransferRepresentation; static var transferRepresentation: Representation { get } }
public struct DataRepresentation<Item>: TransferRepresentation { public init(exportedContentType: UTType, exporting: @escaping @Sendable (Item) async throws -> Data) {} }
extension Data: Transferable { public static var transferRepresentation: some TransferRepresentation { NamedRepresentation<Data>() } }
extension Image: Transferable { public static var transferRepresentation: some TransferRepresentation { NamedRepresentation<Image>() } }
public struct ScrollViewReader<C: View>: Prim { public nonisolated init(@ViewBuilder content: @escaping (ScrollViewProxy) -> C) {} }
public struct ScrollViewProxy { public func scrollTo<ID: Hashable>(_ id: ID, anchor: UnitPoint? = nil) {} }
@propertyWrapper public struct AppStorage<V> { public init(wrappedValue: V, _ key: String, store: UserDefaults? = nil) where V == Bool {}; public var wrappedValue: V { get { fatalError() } nonmutating set {} }; public var projectedValue: Binding<V> { fatalError() } }
public struct Divider: Prim { public nonisolated init() {} }
extension View {
  public nonisolated func contextMenu<M: View>(@ViewBuilder menuItems: () -> M) -> some View { EmptyView() }
  public nonisolated func contextMenu<M: View, P: View>(@ViewBuilder menuItems: () -> M, @ViewBuilder preview: () -> P) -> some View { EmptyView() }
  public nonisolated func onGeometryChange<T: Equatable>(for type: T.Type, of transform: @escaping (GeometryProxy) -> T, action: @escaping (T) -> Void) -> some View { EmptyView() }
}

public struct AccessibilityActionKind: Sendable { public static let `default` = AccessibilityActionKind(), escape = AccessibilityActionKind(), magicTap = AccessibilityActionKind() }
extension View { public nonisolated func accessibilityAction(_ kind: AccessibilityActionKind = .default, _ handler: @escaping () -> Void) -> some View { EmptyView() } }
// Eigenes Layout, versteckt, Größe melden (echte Signaturen, iOS 26)
public struct ProposedViewSize: Equatable, Sendable { public var width: CGFloat?; public var height: CGFloat?; public static let zero = ProposedViewSize(width: 0, height: 0), unspecified = ProposedViewSize(width: nil, height: nil), infinity = ProposedViewSize(width: .infinity, height: .infinity); public init(width: CGFloat?, height: CGFloat?) { self.width = width; self.height = height } }
public struct LayoutSubview: Equatable { public func sizeThatFits(_ p: ProposedViewSize) -> CGSize { .zero }; public func place(at position: CGPoint, anchor: UnitPoint = .topLeading, proposal: ProposedViewSize) {} }
public struct LayoutSubviews: Equatable, RandomAccessCollection { public var startIndex: Int { 0 }; public var endIndex: Int { 0 }; public subscript(i: Int) -> LayoutSubview { LayoutSubview() } }
public protocol Layout: Sendable { associatedtype Cache = Void; typealias Subviews = LayoutSubviews; func makeCache(subviews: Subviews) -> Cache; func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize; func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) }
extension Layout where Cache == Void { public func makeCache(subviews: Subviews) {} }
extension Layout { public func callAsFunction<V: View>(@ViewBuilder _ content: () -> V) -> some View { EmptyView() } }
extension View {
  public nonisolated func hidden() -> some View { EmptyView() }
}
@MainActor @preconcurrency @propertyWrapper public struct UIApplicationDelegateAdaptor<DelegateType> where DelegateType: NSObject, DelegateType: UIApplicationDelegate { public init(_ delegateType: DelegateType.Type = DelegateType.self) {}; public var wrappedValue: DelegateType { fatalError() } }

extension UIColor { public convenience init(_ color: Color) { self.init() } }

extension Text { public nonisolated init(timerInterval: ClosedRange<Date>, pauseTime: Date? = nil, countsDown: Bool = true, showsHours: Bool = true) { self.init("") } }
public struct Picker<L: View, S: Hashable, C: View>: Prim {}
extension Picker where L == Text { public nonisolated init<T: StringProtocol>(_ s: T, selection: Binding<S>, @ViewBuilder content: () -> C) {} }
extension View { public nonisolated func tag<V: Hashable>(_ v: V, includeOptional: Bool = true) -> some View { EmptyView() } }
extension View { public nonisolated func labelsHidden() -> some View { EmptyView() }; public nonisolated func zIndex(_ v: Double) -> some View { EmptyView() } }

extension View {
  public nonisolated func scrollDisabled(_ disabled: Bool) -> some View { EmptyView() }
  public nonisolated func onTapGesture(count: Int, perform: @escaping @MainActor (CGPoint) -> Void) -> some View { EmptyView() }
}
extension Text { public func fontWeight(_ w: Font.Weight?) -> Text { self } }
// Textfeld in der Pflege
public struct TextField<L: View>: Prim {}
extension TextField where L == Text { public nonisolated init<S: StringProtocol>(_ title: S, text: Binding<String>) {} }
public struct SubmitLabel: Sendable { public static let done = SubmitLabel(), next = SubmitLabel() }
public struct ScrollDismissesKeyboardMode: Sendable { public static let interactively = ScrollDismissesKeyboardMode(), immediately = ScrollDismissesKeyboardMode() }
extension View {
  public nonisolated func submitLabel(_ l: SubmitLabel) -> some View { EmptyView() }
  public nonisolated func autocorrectionDisabled(_ disable: Bool = true) -> some View { EmptyView() }
  public nonisolated func scrollDismissesKeyboard(_ mode: ScrollDismissesKeyboardMode) -> some View { EmptyView() }
}

extension View { public func onLongPressGesture(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10, perform action: @escaping () -> Void, onPressingChanged: ((Bool) -> Void)? = nil) -> some View { self } }

// Text in einer Zeichnung
extension GraphicsContext { public func draw(_ text: Text, at point: CGPoint, anchor: UnitPoint = .center) {} }
extension Text { public nonisolated func font(_ font: Font?) -> Text { self }; public nonisolated func foregroundStyle<S: ShapeStyle>(_ style: S) -> Text { self } }
@propertyWrapper public struct FocusState<V: Hashable> { public init() where V == Bool {}; public var wrappedValue: V { get { fatalError() } nonmutating set {} }; public var projectedValue: Binding { fatalError() }; public struct Binding {} }
extension View { public nonisolated func focused(_ c: FocusState<Bool>.Binding) -> some View { EmptyView() } }
extension View { public nonisolated func onSubmit(_ action: @escaping () -> Void) -> some View { EmptyView() } }
