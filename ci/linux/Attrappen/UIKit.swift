@_exported import AVFoundation
public final class UIColor { public static let black = UIColor(), white = UIColor(), clear = UIColor(); public convenience init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) { self.init() }; public init(white: CGFloat, alpha: CGFloat) {}; public init() {}; public var cgColor: CGColor { CGColor() } }
public final class CGColor {}
open class UIView: NSObject { public override init() {}; open func layoutSubviews() {}; public func setNeedsLayout() {}; public var bounds: CGRect { .zero }; open class var layerClass: AnyClass { CALayer.self }; public var layer: CALayer { CALayer() }; public var isOpaque = true; public var isUserInteractionEnabled = true; public var isAccessibilityElement = false; public var backgroundColor: UIColor? }
public final class UIImage: @unchecked Sendable { public init?(contentsOfFile: String) {}; public init(cgImage: CGImage) {}; public var cgImage: CGImage? { nil }; public func preparingForDisplay() -> UIImage? { self }; public func pngData() -> Data? { nil }; public func jpegData(compressionQuality: CGFloat) -> Data? { nil } }
@MainActor public final class UIApplication { public static let shared = UIApplication(); public var isIdleTimerDisabled = false; public static let openSettingsURLString = ""; public static let openNotificationSettingsURLString = "" }
@MainActor open class UIGestureRecognizer: NSObject { public enum State { case possible, began, changed, ended, cancelled, failed }; public nonisolated override init() {}; public var state: State { .possible }; public weak var delegate: UIGestureRecognizerDelegate?; public var view: UIView? { nil } }
@MainActor public protocol UIGestureRecognizerDelegate: NSObjectProtocol { func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool; func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool }
extension UIGestureRecognizerDelegate { public func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { true }; public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { false } }
@MainActor open class UIPanGestureRecognizer: UIGestureRecognizer { public var maximumNumberOfTouches = 1; public func velocity(in: UIView?) -> CGPoint { .zero } }
// Fenster und Szenen (für den Vorhang)
@MainActor open class UIScene: NSObject { public enum ActivationState: Int { case unattached = -1, foregroundActive, foregroundInactive, background }; public var activationState: ActivationState { .background }
  public nonisolated class var didEnterBackgroundNotification: NSNotification.Name { .init("1") }; public nonisolated class var willEnterForegroundNotification: NSNotification.Name { .init("2") }; public nonisolated class var didActivateNotification: NSNotification.Name { .init("3") } }
@MainActor public final class UIWindowScene: UIScene { public var windows: [UIWindow] { [] } }
@MainActor open class UIViewController: NSObject { public var view: UIView! { get { nil } set {} }; public var presentedViewController: UIViewController? { nil }; public var children: [UIViewController] { [] } }
public enum UIUserInterfaceStyle: Int { case unspecified, light, dark }
@MainActor public final class UIWindow: UIView { public struct Level: RawRepresentable, Equatable, Sendable { public var rawValue: CGFloat; public init(rawValue: CGFloat) { self.rawValue = rawValue }; public static let alert = Level(rawValue: 2000), normal = Level(rawValue: 0) }
  public init(windowScene: UIWindowScene) { super.init() }; public var windowScene: UIWindowScene?; public var windowLevel = Level.normal; public var overrideUserInterfaceStyle = UIUserInterfaceStyle.unspecified; public var accessibilityViewIsModal = false; public var rootViewController: UIViewController?; public var isHidden = true; public func layoutIfNeeded() {} }
extension UIApplication { public var connectedScenes: Set<UIScene> { [] }; public var isProtectedDataAvailable: Bool { true }
  public nonisolated static var willEnterForegroundNotification: NSNotification.Name { .init("7") }; public nonisolated static var willTerminateNotification: NSNotification.Name { .init("8") }; public nonisolated static var willResignActiveNotification: NSNotification.Name { .init("4") }; public nonisolated static var didEnterBackgroundNotification: NSNotification.Name { .init("4") }; public nonisolated static var didBecomeActiveNotification: NSNotification.Name { .init("5") }; public nonisolated static var protectedDataDidBecomeAvailableNotification: NSNotification.Name { .init("6") } }
extension URL { public func startAccessingSecurityScopedResource() -> Bool { true }; public func stopAccessingSecurityScopedResource() {} }
// Zeichnen für die Beispielbilder
public final class CGPath {}
public enum CGPathDrawingMode { case fill, stroke, fillStroke }
public enum CGLineCap { case butt, round, square }
public enum CGLineJoin { case miter, round, bevel }
public final class CGContext { public func setFillColor(_ c: CGColor) {}; public func setStrokeColor(_ c: CGColor) {}; public func fill(_ r: CGRect) {}; public func fillEllipse(in r: CGRect) {}; public func strokeEllipse(in r: CGRect) {}; public func setLineWidth(_ w: CGFloat) {}; public func setLineCap(_ c: CGLineCap) {}; public func setLineJoin(_ c: CGLineJoin) {}
  public func beginPath() {}; public func closePath() {}; public func move(to p: CGPoint) {}; public func addLine(to p: CGPoint) {}; public func addCurve(to p: CGPoint, control1: CGPoint, control2: CGPoint) {}; public func addQuadCurve(to p: CGPoint, control: CGPoint) {}; public func addLines(between p: [CGPoint]) {}; public func fillPath() {}; public func strokePath() {}; public func saveGState() {}; public func restoreGState() {}; public func translateBy(x: CGFloat, y: CGFloat) {}; public func scaleBy(x: CGFloat, y: CGFloat) {}; public func rotate(by: CGFloat) {} }
public final class UIGraphicsImageRendererFormat { public init() {}; public var scale: CGFloat = 1; public var opaque = false }
public final class UIGraphicsImageRendererContext { public var cgContext: CGContext { CGContext() } }
public final class UIGraphicsImageRenderer { public init(size: CGSize, format: UIGraphicsImageRendererFormat) {}; public init(size: CGSize) {}; public func image(actions: (UIGraphicsImageRendererContext) -> Void) -> UIImage { UIImage(cgImage: CGImage()) } }
// Start, Zustand und Zeit im Hintergrund
@MainActor public protocol UIApplicationDelegate: NSObjectProtocol { func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool }
public struct UIBackgroundTaskIdentifier: RawRepresentable, Hashable, Sendable { public var rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let invalid = UIBackgroundTaskIdentifier(rawValue: 0) }
extension UIApplication {
  public struct LaunchOptionsKey: RawRepresentable, Hashable, Sendable { public var rawValue: String; public init(rawValue: String) { self.rawValue = rawValue } }
  public enum State: Int, Sendable { case active, inactive, background }
  public var applicationState: State { .active }
  public func beginBackgroundTask(withName taskName: String?, expirationHandler handler: (@MainActor @Sendable () -> Void)? = nil) -> UIBackgroundTaskIdentifier { .invalid }
  public func endBackgroundTask(_ identifier: UIBackgroundTaskIdentifier) {}
}
// Langes Tippen auf das App-Zeichen
@MainActor public final class UISceneSession: NSObject { public struct Role: RawRepresentable, Hashable, Sendable { public var rawValue: String; public init(rawValue: String) { self.rawValue = rawValue } }; public var role: Role { Role(rawValue: "") } }
@MainActor public final class UIApplicationShortcutItem: NSObject { public var type: String { "" } }
extension UIScene { @MainActor public final class ConnectionOptions: NSObject { public var shortcutItem: UIApplicationShortcutItem? { nil } } }
@MainActor public final class UISceneConfiguration: NSObject { public init(name: String?, sessionRole: UISceneSession.Role) {}; public var delegateClass: AnyClass? }
@MainActor public protocol UISceneDelegate: NSObjectProtocol {}
@MainActor public protocol UIWindowSceneDelegate: UISceneDelegate { func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) }

// Helligkeit und zwei Finger
@MainActor public final class UIScreen: NSObject { public var brightness: CGFloat = 0.5 }
extension UIWindowScene { public var screen: UIScreen { UIScreen() } }
@MainActor open class UIPinchGestureRecognizer: UIGestureRecognizer { public var scale: CGFloat = 1; public var velocity: CGFloat { 0 } }
extension UIGestureRecognizer { public func location(in view: UIView?) -> CGPoint { .zero }; public var numberOfTouches: Int { 0 } }

public final class CGGradient { public init?(colorsSpace space: CGColorSpace?, colors: CFArray, locations: UnsafePointer<CGFloat>?) {} }
public typealias CFArray = NSArray
public struct CGGradientDrawingOptions: OptionSet { public let rawValue: UInt32; public init(rawValue: UInt32) { self.rawValue = rawValue } }
public func CGColorSpaceCreateDeviceRGB() -> CGColorSpace { CGColorSpace() }
extension CGContext { public func clip() {}; public func drawRadialGradient(_ gradient: CGGradient, startCenter: CGPoint, startRadius: CGFloat, endCenter: CGPoint, endRadius: CGFloat, options: CGGradientDrawingOptions) {} }
extension ProcessInfo { public var isLowPowerModeEnabled: Bool { false } }
public enum UIInterfaceOrientation: Int, Sendable { case unknown = 0, portrait, portraitUpsideDown, landscapeLeft, landscapeRight }

extension UIView { public class func animate(withDuration duration: TimeInterval, animations: @escaping () -> Void, completion: ((Bool) -> Void)? = nil) {} }
extension UIView { public var alpha: CGFloat { get { 1 } set {} } }

public struct UIAccessibility { public struct Notification: RawRepresentable, Hashable, Sendable { public var rawValue: UInt32; public init(rawValue: UInt32) { self.rawValue = rawValue }; public static let announcement = Notification(rawValue: 1008), layoutChanged = Notification(rawValue: 1001), screenChanged = Notification(rawValue: 1000) }
  public static func post(notification: Notification, argument: Any?) {} }

// Kamera von iOS
@MainActor public protocol UINavigationControllerDelegate: NSObjectProtocol {}
@MainActor public protocol UIImagePickerControllerDelegate: NSObjectProtocol {
  func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]); func imagePickerControllerDidCancel(_ picker: UIImagePickerController) }
@MainActor open class UIImagePickerController: UIViewController {
  public enum SourceType: Int { case photoLibrary, camera, savedPhotosAlbum }; public enum CameraCaptureMode: Int { case photo, video }
  public struct InfoKey: Hashable, RawRepresentable, Sendable { public var rawValue: String; public init(rawValue: String) { self.rawValue = rawValue }; public static let originalImage = InfoKey(rawValue: "o") }
  public class func isSourceTypeAvailable(_ s: SourceType) -> Bool { false }; public var sourceType = SourceType.photoLibrary; public var cameraCaptureMode = CameraCaptureMode.photo
  public weak var delegate: (any UIImagePickerControllerDelegate & UINavigationControllerDelegate)? }

extension CGContext { public var interpolationQuality: CGInterpolationQuality { get { .high } set {} } }
public enum CGInterpolationQuality { case high }
