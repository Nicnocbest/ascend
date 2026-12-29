@_exported import ImageIO
public typealias NSObjectProtocolStub = AnyObject
public func CACurrentMediaTime() -> Double { 0 }
public final class CMSampleBuffer {}
public func CMSampleBufferGetImageBuffer(_ s: CMSampleBuffer) -> CVPixelBuffer? { nil }
public final class CMFormatDescription {}
public struct CMVideoDimensions { public var width: Int32; public var height: Int32 }
public func CMVideoFormatDescriptionGetDimensions(_ f: CMFormatDescription) -> CMVideoDimensions { .init(width: 0, height: 0) }
public struct AVMediaType: Sendable { public static let video = AVMediaType() }
open class AVCaptureInput: NSObject {}
open class AVCaptureOutput: NSObject { public func connection(with: AVMediaType) -> AVCaptureConnection? { nil } }
public final class AVCaptureConnection: NSObject { public var videoRotationAngle: CGFloat = 0; public func isVideoRotationAngleSupported(_ a: CGFloat) -> Bool { true }; public var isVideoMirroringSupported: Bool { true }; public var automaticallyAdjustsVideoMirroring = true; public var isVideoMirrored = false; public var isEnabled = true; public var isActive: Bool { true } }
public final class AVCaptureDevice: NSObject, @unchecked Sendable {
  public struct DeviceType: Sendable { public static let builtInTrueDepthCamera = DeviceType(), builtInWideAngleCamera = DeviceType() }
  public enum Position { case front, back }
  public final class Format { public var videoFieldOfView: Float { 0 }; public var formatDescription: CMFormatDescription { CMFormatDescription() } }
  public var activeFormat: Format { Format() }
  public static func requestAccess(for: AVMediaType) async -> Bool { true }
  public static func `default`(_ t: DeviceType, for: AVMediaType?, position: Position) -> AVCaptureDevice? { nil } }
public final class AVCaptureDeviceInput: AVCaptureInput { public init(device: AVCaptureDevice) throws {} }
public let AVCaptureSessionInterruptionReasonKey = ""
public final class AVCaptureSession: NSObject, @unchecked Sendable {
  public struct Preset: Equatable { public static let photo = Preset(), hd1920x1080 = Preset(), vga640x480 = Preset() }
  public enum InterruptionReason: Int { case videoDeviceNotAvailableInBackground = 1, audioDeviceInUseByAnotherClient, videoDeviceInUseByAnotherClient, videoDeviceNotAvailableWithMultipleForegroundApps, videoDeviceNotAvailableDueToSystemPressure, sensitiveContentMitigationActivated }
  public static let wasInterruptedNotification = NSNotification.Name("a"), interruptionEndedNotification = NSNotification.Name("b"), runtimeErrorNotification = NSNotification.Name("c")
  public var sessionPreset = Preset(); public func canSetSessionPreset(_ p: Preset) -> Bool { true }
  public var isRunning: Bool { true }; public var isInterrupted: Bool { false }; public func startRunning() {}; public func stopRunning() {}; public func beginConfiguration() {}; public func commitConfiguration() {}
  public var inputs: [AVCaptureInput] { [] }; public var outputs: [AVCaptureOutput] { [] }
  public func canAddInput(_ i: AVCaptureInput) -> Bool { true }; public func addInput(_ i: AVCaptureInput) {}; public func removeInput(_ i: AVCaptureInput) {}
  public func canAddOutput(_ i: AVCaptureOutput) -> Bool { true }; public func addOutput(_ i: AVCaptureOutput) {}; public func removeOutput(_ i: AVCaptureOutput) {} }
public protocol AVCaptureVideoDataOutputSampleBufferDelegate: NSObjectProtocol { func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) }
public final class AVCaptureVideoDataOutput: AVCaptureOutput { public var alwaysDiscardsLateVideoFrames = true; public var videoSettings: [String: Any]!; public func setSampleBufferDelegate(_ d: AVCaptureVideoDataOutputSampleBufferDelegate?, queue: DispatchQueue?) {} }
public final class AVSemanticSegmentationMatte { public struct MatteType: Equatable { public static let hair = MatteType() }; public func applyingExifOrientation(_ o: CGImagePropertyOrientation) -> Self { self }; public var mattingImage: CVPixelBuffer { CVPixelBuffer() } }
public final class AVCapturePhotoOutput: AVCaptureOutput { public enum QualityPrioritization { case speed, balanced, quality }
  public var maxPhotoQualityPrioritization = QualityPrioritization.speed; public var isDepthDataDeliverySupported: Bool { true }; public var isDepthDataDeliveryEnabled = false; public var isPortraitEffectsMatteDeliverySupported: Bool { true }; public var isPortraitEffectsMatteDeliveryEnabled = false
  public var availableSemanticSegmentationMatteTypes: [AVSemanticSegmentationMatte.MatteType] { [] }; public var enabledSemanticSegmentationMatteTypes: [AVSemanticSegmentationMatte.MatteType] = []
  public func capturePhoto(with: AVCapturePhotoSettings, delegate: AVCapturePhotoCaptureDelegate) {} }
public final class AVCapturePhotoSettings { public init() {}; public var uniqueID: Int64 { 0 }; public enum FlashMode { case off, on, auto }
  public var photoQualityPrioritization = AVCapturePhotoOutput.QualityPrioritization.speed; public var flashMode = FlashMode.off; public var isDepthDataDeliveryEnabled = false; public var isPortraitEffectsMatteDeliveryEnabled = false; public var embedsDepthDataInPhoto = true; public var embedsPortraitEffectsMatteInPhoto = true; public var embedsSemanticSegmentationMattesInPhoto = true; public var enabledSemanticSegmentationMatteTypes: [AVSemanticSegmentationMatte.MatteType] = [] }
public final class AVCaptureResolvedPhotoSettings { public var uniqueID: Int64 { 0 } }
public final class AVCapturePhoto { public var resolvedSettings: AVCaptureResolvedPhotoSettings { AVCaptureResolvedPhotoSettings() }; public func fileDataRepresentation() -> Data? { nil }; public var metadata: [String: Any] { [:] }; public func semanticSegmentationMatte(for: AVSemanticSegmentationMatte.MatteType) -> AVSemanticSegmentationMatte? { nil } }
public protocol AVCapturePhotoCaptureDelegate: NSObjectProtocol {
  func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?)
  func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) }
public struct AVLayerVideoGravity { public static let resizeAspectFill = AVLayerVideoGravity() }
open class CALayer: NSObject { public var contents: Any?; public var contentsScale: CGFloat = 1; public var frame: CGRect = .zero; public var superlayer: CALayer? { nil }; public func addSublayer(_ layer: CALayer) {}; public func removeFromSuperlayer() {} }
public final class AVCaptureVideoPreviewLayer: CALayer { public var session: AVCaptureSession?; public var videoGravity = AVLayerVideoGravity() }
public let AVAudioSessionInterruptionTypeKey = "type"
public final class AVAudioSession { public class var interruptionNotification: NSNotification.Name { .init("i") }; public class var routeChangeNotification: NSNotification.Name { .init("route") }; public class var mediaServicesWereResetNotification: NSNotification.Name { .init("reset") }; public enum InterruptionType: UInt { case began = 1, ended = 0 }; public struct Category { public static let playback = Category() }; public struct CategoryOptions: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let duckOthers = CategoryOptions(rawValue: 1), mixWithOthers = CategoryOptions(rawValue: 2) }
  public struct SetActiveOptions: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let notifyOthersOnDeactivation = SetActiveOptions(rawValue: 1) }
  public static func sharedInstance() -> AVAudioSession { AVAudioSession() }; public func setCategory(_ c: Category, options: CategoryOptions = []) throws {}; public func setActive(_ a: Bool, options: SetActiveOptions = []) throws {} }
public final class AVAudioPlayer { public init(data: Data) throws {}; public var volume: Float = 1; public func setVolume(_ volume: Float, fadeDuration: TimeInterval) {}; public var currentTime = 0.0; public var numberOfLoops = 0; public var isPlaying: Bool { false }; @discardableResult public func play() -> Bool { true }; public func pause() {}; public func stop() {} }
public enum AVSpeechBoundary { case immediate, word }
public enum AVSpeechSynthesisVoiceQuality: Int { case `default` = 1, enhanced, premium }
public final class AVSpeechSynthesisVoice { public init?(language: String?) {}; public var language: String { "de-DE" }; public var quality: AVSpeechSynthesisVoiceQuality { .default }; public class func speechVoices() -> [AVSpeechSynthesisVoice] { [] } }
public final class AVSpeechUtterance { public init(string: String) {}; public var voice: AVSpeechSynthesisVoice?; public var rate: Float = 0.5; public var preUtteranceDelay: TimeInterval = 0 }
public protocol AVSpeechSynthesizerDelegate: NSObjectProtocol { func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance); func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance); func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) }
public final class AVSpeechSynthesizer: @unchecked Sendable { public init() {}; public weak var delegate: (any AVSpeechSynthesizerDelegate)?; public var usesApplicationAudioSession = true; public var isSpeaking: Bool { false }; @discardableResult public func stopSpeaking(at: AVSpeechBoundary) -> Bool { true }; public func speak(_ u: AVSpeechUtterance) {} }
// Video schreiben (für Timelapse)
public struct CMTime: Sendable { public init(seconds: Double, preferredTimescale: Int32) {}; public static let zero = CMTime(seconds: 0, preferredTimescale: 1) }
public struct AVFileType: Sendable { public static let mp4 = AVFileType() }
public struct AVVideoCodecType: Sendable { public static let h264 = AVVideoCodecType() }
public let AVVideoCodecKey = "", AVVideoWidthKey = "", AVVideoHeightKey = ""
public final class AVAssetWriterInput: NSObject { public init(mediaType: AVMediaType, outputSettings: [String: Any]?) {}; public var expectsMediaDataInRealTime = false; public var isReadyForMoreMediaData: Bool { true }; public func markAsFinished() {} }
public typealias CVPixelBufferPool = NSObject
@discardableResult public func CVPixelBufferPoolCreatePixelBuffer(_ a: AnyObject?, _ p: CVPixelBufferPool, _ b: UnsafeMutablePointer<CVPixelBuffer?>) -> Int32 { 0 }
public final class AVAssetWriterInputPixelBufferAdaptor: NSObject { public init(assetWriterInput: AVAssetWriterInput, sourcePixelBufferAttributes: [String: Any]?) {}; public var pixelBufferPool: CVPixelBufferPool? { nil }; @discardableResult public func append(_ b: CVPixelBuffer, withPresentationTime: CMTime) -> Bool { true } }
public final class AVAssetWriter: NSObject { public enum Status: Int { case unknown, writing, completed, failed, cancelled }; public init(outputURL: URL, fileType: AVFileType) throws {}; public var status: Status { .completed }; public var error: Error? { nil }; public func add(_ i: AVAssetWriterInput) {}
  public func startWriting() -> Bool { true }; public func startSession(atSourceTime: CMTime) {}; public func endSession(atSourceTime: CMTime) {}; public func finishWriting() async {} }
public let kCVPixelBufferWidthKey: CFString = "", kCVPixelBufferHeightKey: CFString = ""
public let kCVPixelFormatType_32BGRA: OSType = 0
public func CVPixelBufferGetBaseAddress(_ b: CVPixelBuffer) -> UnsafeMutableRawPointer? { nil }
public func CVPixelBufferGetBytesPerRow(_ b: CVPixelBuffer) -> Int { 0 }
public enum CGImageAlphaInfo: UInt32 { case none = 0, premultipliedLast, premultipliedFirst, last, first, noneSkipLast, noneSkipFirst, alphaOnly }
extension CGImage { public var alphaInfo: CGImageAlphaInfo { .none } }
public struct CGBitmapInfo: OptionSet { public let rawValue: UInt32; public init(rawValue: UInt32) { self.rawValue = rawValue }; public static let byteOrder32Little = CGBitmapInfo(rawValue: 1) }
public final class CGContext { public init?(data: UnsafeMutableRawPointer?, width: Int, height: Int, bitsPerComponent: Int, bytesPerRow: Int, space: CGColorSpace, bitmapInfo: UInt32) {}; public func draw(_ i: CGImage, in: CGRect) {} }

public final class AVAudioSessionPortDescription { public let portType: AVAudioSession.Port; public init(_ p: AVAudioSession.Port) { portType = p } }
public final class AVAudioSessionRouteDescription { public let outputs: [AVAudioSessionPortDescription]; public init(_ o: [AVAudioSession.Port]) { outputs = o.map(AVAudioSessionPortDescription.init) } }
extension AVAudioSession { public struct Port: Hashable, RawRepresentable, Sendable { public let rawValue: String; public init(rawValue: String) { self.rawValue = rawValue }; public static let bluetoothA2DP = Port(rawValue: "a2dp"), bluetoothHFP = Port(rawValue: "hfp"), bluetoothLE = Port(rawValue: "le"), headphones = Port(rawValue: "phones"), usbAudio = Port(rawValue: "usb"), builtInSpeaker = Port(rawValue: "speaker") } }
extension AVAudioSession { public var currentRoute: AVAudioSessionRouteDescription { AVAudioSessionRouteDescription([]) } }

// Scharfstellen und Belichten (iOS 26)
extension AVCaptureDevice {
  public enum FocusMode: Int { case locked, autoFocus, continuousAutoFocus }
  public enum ExposureMode: Int { case locked, autoExpose, continuousAutoExposure, custom }
  public func lockForConfiguration() throws {}
  public func unlockForConfiguration() {}
  public var maxAvailableVideoZoomFactor: CGFloat { 1 }
  public var videoZoomFactor: CGFloat { get { 1 } set {} }
  public var isFocusPointOfInterestSupported: Bool { true }
  public var focusPointOfInterest: CGPoint { get { .zero } set {} }
  public func isFocusModeSupported(_ focusMode: FocusMode) -> Bool { true }
  public var focusMode: FocusMode { get { .locked } set {} }
  public var isExposurePointOfInterestSupported: Bool { true }
  public var exposurePointOfInterest: CGPoint { get { .zero } set {} }
  public func isExposureModeSupported(_ exposureMode: ExposureMode) -> Bool { true }
  public var exposureMode: ExposureMode { get { .locked } set {} }
  public var isAdjustingFocus: Bool { false }
  public var minimumFocusDistance: Int { -1 }
  public var iso: Float { 0 }
  public var exposureDuration: CMTime { .zero }
  public var lensAperture: Float { 0 }
}
extension CMTime { public var seconds: Double { 0 } }

// Tiefe aus der Face-ID-Kamera
public let kCVPixelFormatType_DepthFloat32: OSType = 1717855600, kCVPixelFormatType_DepthFloat16: OSType = 1751410032, kCVPixelFormatType_DisparityFloat32: OSType = 1717856627, kCVPixelFormatType_DisparityFloat16: OSType = 1751411059
public class AVCameraCalibrationData: NSObject {}
public class AVDepthData: NSObject { public var depthDataMap: CVPixelBuffer { CVPixelBuffer() }; public var depthDataType: OSType { 0 }; public func converting(toDepthDataType t: OSType) -> Self { self }; public var isDepthDataFiltered: Bool { false }; public var cameraCalibrationData: AVCameraCalibrationData? { nil } }
public protocol AVCaptureDepthDataOutputDelegate: NSObjectProtocol { func depthDataOutput(_ output: AVCaptureDepthDataOutput, didOutput depthData: AVDepthData, timestamp: CMTime, connection: AVCaptureConnection) }
public final class AVCaptureDepthDataOutput: AVCaptureOutput { public override init() {}; public func setDelegate(_ delegate: (any AVCaptureDepthDataOutputDelegate)?, callbackQueue: DispatchQueue?) {}; public var alwaysDiscardsLateDepthData = true; public var isFilteringEnabled = true }
public func CMFormatDescriptionGetMediaSubType(_ f: CMFormatDescription) -> UInt32 { 0 }
extension AVCaptureDevice.Format { public var supportedDepthDataFormats: [AVCaptureDevice.Format] { [] } }
extension AVCaptureDevice { public var activeDepthDataFormat: Format? { get { nil } set {} } }

// Scannen: Strichcodes, Taschenlampe, nah scharfstellen
open class AVMetadataObject: NSObject { public struct ObjectType: RawRepresentable, Hashable, Sendable { public let rawValue: String; public init(rawValue: String) { self.rawValue = rawValue }
    public static let ean13 = ObjectType(rawValue: "org.gs1.EAN-13"), ean8 = ObjectType(rawValue: "org.gs1.EAN-8"), upce = ObjectType(rawValue: "org.gs1.UPC-E"), itf14 = ObjectType(rawValue: "org.gs1.ITF14"), code128 = ObjectType(rawValue: "org.iso.Code128"), code39 = ObjectType(rawValue: "org.iso.Code39"), qr = ObjectType(rawValue: "org.iso.QRCode"), dataMatrix = ObjectType(rawValue: "org.iso.DataMatrix") }
  public var type: ObjectType { .ean13 }; public var bounds: CGRect { .zero } }
open class AVMetadataMachineReadableCodeObject: AVMetadataObject { public var stringValue: String? { nil }; public var corners: [CGPoint] { [] } }
public protocol AVCaptureMetadataOutputObjectsDelegate: NSObjectProtocol { func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) }
public final class AVCaptureMetadataOutput: AVCaptureOutput { public override init() {}; public func setMetadataObjectsDelegate(_ objectsDelegate: (any AVCaptureMetadataOutputObjectsDelegate)?, queue objectsCallbackQueue: DispatchQueue?) {}; public var availableMetadataObjectTypes: [AVMetadataObject.ObjectType] { [] }; public var metadataObjectTypes: [AVMetadataObject.ObjectType]!; public var rectOfInterest: CGRect = .zero }
extension AVCaptureDevice {
  public enum TorchMode: Int, Sendable { case off, on, auto }
  public var hasTorch: Bool { true }
  public var isTorchAvailable: Bool { true }
  public var torchMode: TorchMode { get { .off } set {} }
  public func setTorchModeOn(level torchLevel: Float) throws {}
  public enum AutoFocusRangeRestriction: Int, Sendable { case none, near, far }
  public var isAutoFocusRangeRestrictionSupported: Bool { true }
  public var autoFocusRangeRestriction: AutoFocusRangeRestriction { get { .none } set {} }
}
extension AVCaptureSession { public var automaticallyConfiguresApplicationAudioSession: Bool { get { true } set {} } }
extension AVCaptureVideoPreviewLayer { public convenience init(session: AVCaptureSession) { self.init() } }
public final class CATransaction: NSObject { public class func begin() {}; public class func commit() {}; public class func setDisableActions(_ flag: Bool) {} }

public enum CGInterpolationQuality { case high }
extension CGContext { public var interpolationQuality: CGInterpolationQuality { get { .high } set {} } }
