@_exported import Foundation

// Eine nachgebaute Kamera, die wirklich Bilder schickt und merkt, wenn man sie falsch bedient. Nur das, was Ascend/Services/ScanCamera.swift braucht.

/// Was vor der Linse liegt, und was die Kamera erlebt hat
public final class World: @unchecked Sendable {
    public static let shared = World()
    public struct Code: Sendable { public var type: AVMetadataObject.ObjectType, text: String, x: Double, y: Double; public init(_ t: AVMetadataObject.ObjectType, _ s: String, _ x: Double = 0.5, _ y: Double = 0.5) { (type, text, self.x, self.y) = (t, s, x, y) } }
    public struct State: Sendable {
        public var light: UInt8 = 120, pants = false, codes: [Code] = []
        /// Bewegt sich das iPhone, geht jemand damit
        public var walks = false
        public var allowed = true, exists = true, mute = false
        /// Vision antwortet nicht
        public var blind = false
        public var starts = 0, stops = 0, running = false, problems: [String] = []
        public var torch: Float = 0, zoom: CGFloat = 1, preset = "", types = 0, frames = 0, looks = 0, near = false, rotated = false
    }
    private let lock = NSLock()
    private var state = State()
    public func change<R>(_ f: (inout State) -> R) -> R { lock.withLock { f(&state) } }
    public var now: State { change { $0 } }
    public func problem(_ s: String) { change { $0.problems.append(s) } }
    /// Nichts an der Kamera darf vom Hauptthread aus umgestellt werden
    func off(_ what: String) { if Thread.isMainThread { problem("Hauptthread: \(what)") } }
}

public func CACurrentMediaTime() -> Double { ProcessInfo.processInfo.systemUptime }
public typealias CFString = String
public typealias OSType = UInt32
public let kCVPixelBufferPixelFormatTypeKey: CFString = "format", kCVPixelFormatType_420YpCbCr8BiPlanarFullRange: OSType = 1

public final class CVPixelBuffer: @unchecked Sendable {
    let w: Int, h: Int, row: Int, base: UnsafeMutableRawPointer
    public let pants: Bool
    init(_ w: Int, _ h: Int, _ light: UInt8, _ pants: Bool) {
        (self.w, self.h, row, self.pants) = (w, h, w + 32, pants)
        base = .allocate(byteCount: (w + 32) * h, alignment: 16)
        memset(base, Int32(light), row * h)
    }
    deinit { base.deallocate() }
}
public struct CVPixelBufferLockFlags: OptionSet, Sendable { public let rawValue: UInt64; public init(rawValue: UInt64) { self.rawValue = rawValue }; public static let readOnly = CVPixelBufferLockFlags(rawValue: 1) }
@discardableResult public func CVPixelBufferLockBaseAddress(_ b: CVPixelBuffer, _ f: CVPixelBufferLockFlags) -> Int32 { 0 }
@discardableResult public func CVPixelBufferUnlockBaseAddress(_ b: CVPixelBuffer, _ f: CVPixelBufferLockFlags) -> Int32 { 0 }
public func CVPixelBufferGetBaseAddressOfPlane(_ b: CVPixelBuffer, _ p: Int) -> UnsafeMutableRawPointer? { b.base }
public func CVPixelBufferGetWidthOfPlane(_ b: CVPixelBuffer, _ p: Int) -> Int { b.w }
public func CVPixelBufferGetHeightOfPlane(_ b: CVPixelBuffer, _ p: Int) -> Int { b.h }
public func CVPixelBufferGetBytesPerRowOfPlane(_ b: CVPixelBuffer, _ p: Int) -> Int { b.row }
public func CVPixelBufferGetWidth(_ b: CVPixelBuffer) -> Int { b.w }
public func CVPixelBufferGetHeight(_ b: CVPixelBuffer) -> Int { b.h }
public enum CGImagePropertyOrientation: UInt32, Sendable { case up = 1, right = 6 }

public final class CMSampleBuffer: @unchecked Sendable { let image: CVPixelBuffer; init(_ b: CVPixelBuffer) { image = b } }
public func CMSampleBufferGetImageBuffer(_ s: CMSampleBuffer) -> CVPixelBuffer? { s.image }
public struct CMVideoDimensions { public var width: Int32, height: Int32 }
public final class CMFormatDescription { let size: CMVideoDimensions; init(_ w: Int32, _ h: Int32) { size = CMVideoDimensions(width: w, height: h) } }
public func CMVideoFormatDescriptionGetDimensions(_ f: CMFormatDescription) -> CMVideoDimensions { f.size }

public struct AVMediaType: Sendable { public static let video = AVMediaType() }
public struct AVLayerVideoGravity: Sendable { public static let resizeAspectFill = AVLayerVideoGravity() }
open class AVCaptureInput: NSObject {}
open class AVCaptureOutput: NSObject {
    fileprivate let wire = AVCaptureConnection()
    public func connection(with: AVMediaType) -> AVCaptureConnection? { wire }
}
public final class AVCaptureConnection: NSObject {
    public func isVideoRotationAngleSupported(_ a: CGFloat) -> Bool { a == 0 || a == 90 }
    public var videoRotationAngle: CGFloat { get { World.shared.now.rotated ? 90 : 0 } set { World.shared.off("Drehung"); World.shared.change { $0.rotated = newValue == 90 } } }
}

public final class AVCaptureDevice: NSObject, @unchecked Sendable {
    public struct DeviceType: Sendable { public static let builtInWideAngleCamera = DeviceType() }
    public enum Position: Sendable { case front, back }
    public enum FocusMode: Int, Sendable { case locked, autoFocus, continuousAutoFocus }
    public enum ExposureMode: Int, Sendable { case locked, autoExpose, continuousAutoExposure }
    public enum TorchMode: Int, Sendable { case off, on, auto }
    public enum AutoFocusRangeRestriction: Int, Sendable { case none, near, far }
    public final class Format { public let formatDescription: CMFormatDescription; public let videoFieldOfView: Float = 67; init(_ w: Int32, _ h: Int32) { formatDescription = CMFormatDescription(w, h) } }

    private static let back = AVCaptureDevice()
    private let lock = NSLock()
    private var held = 0
    public static func requestAccess(for: AVMediaType) async -> Bool { try? await Task.sleep(for: .milliseconds(5)); return World.shared.now.allowed }
    public static func `default`(_ t: DeviceType, for: AVMediaType?, position: Position) -> AVCaptureDevice? { World.shared.now.exists ? back : nil }
    public func lockForConfiguration() throws { World.shared.off("Einstellen"); lock.withLock { held += 1 } }
    public func unlockForConfiguration() { lock.withLock { held -= 1 } }
    private func need(_ what: String) { if lock.withLock({ held }) < 1 { World.shared.problem("Nicht gesperrt: \(what)") } }
    public var activeFormat: Format { World.shared.now.preset == "photo" ? Format(4032, 3024) : Format(1920, 1080) }
    public var minimumFocusDistance: Int { 200 }
    public var maxAvailableVideoZoomFactor: CGFloat { 16 }
    public var videoZoomFactor: CGFloat { get { World.shared.now.zoom } set { need("Zoom"); if newValue < 1 || newValue > 16 { World.shared.problem("Zoom \(newValue)") }; World.shared.change { $0.zoom = newValue } } }
    public var isAutoFocusRangeRestrictionSupported: Bool { true }
    public var autoFocusRangeRestriction: AutoFocusRangeRestriction { get { .none } set { need("Bereich"); World.shared.change { $0.near = newValue == .near } } }
    public var isFocusPointOfInterestSupported: Bool { true }
    public var focusPointOfInterest: CGPoint { get { .zero } set { need("Fokus") } }
    public func isFocusModeSupported(_ m: FocusMode) -> Bool { true }
    public var focusMode: FocusMode { get { .locked } set { need("Fokus") } }
    public var isExposurePointOfInterestSupported: Bool { true }
    public var exposurePointOfInterest: CGPoint { get { .zero } set { need("Licht") } }
    public func isExposureModeSupported(_ m: ExposureMode) -> Bool { true }
    public var exposureMode: ExposureMode { get { .locked } set { need("Licht") } }
    public var hasTorch: Bool { true }
    public var isTorchAvailable: Bool { true }
    public var torchMode: TorchMode { get { World.shared.now.torch > 0 ? .on : .off } set { need("Taschenlampe"); World.shared.change { $0.torch = newValue == .off ? 0 : 1 } } }
    public func setTorchModeOn(level: Float) throws { need("Taschenlampe"); if level <= 0 || level > 1 { World.shared.problem("Taschenlampe \(level)") }; World.shared.change { $0.torch = level } }
}
public final class AVCaptureDeviceInput: AVCaptureInput { public init(device: AVCaptureDevice) throws {} }

public protocol AVCaptureVideoDataOutputSampleBufferDelegate: NSObjectProtocol { func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) }
public final class AVCaptureVideoDataOutput: AVCaptureOutput, @unchecked Sendable {
    public var alwaysDiscardsLateVideoFrames = false
    public var videoSettings: [String: Any]!
    fileprivate weak var to: (any AVCaptureVideoDataOutputSampleBufferDelegate)?
    fileprivate var queue: DispatchQueue?
    private let lock = NSLock()
    private var busy = false
    public func setSampleBufferDelegate(_ d: (any AVCaptureVideoDataOutputSampleBufferDelegate)?, queue q: DispatchQueue?) { (to, queue) = (d, q) }
    fileprivate func send(_ b: CMSampleBuffer) {
        // Kommt er nicht hinterher, fällt das Bild weg
        guard let to, let queue, lock.withLock({ busy ? false : { busy = true; return true }() }) else { return }
        nonisolated(unsafe) let d = to
        queue.async { d.captureOutput(self, didOutput: b, from: self.wire); self.lock.withLock { self.busy = false } }
    }
}

open class AVMetadataObject: NSObject {
    public struct ObjectType: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let ean13 = ObjectType(rawValue: "ean13"), ean8 = ObjectType(rawValue: "ean8"), upce = ObjectType(rawValue: "upce"), itf14 = ObjectType(rawValue: "itf14"), code128 = ObjectType(rawValue: "code128"), code39 = ObjectType(rawValue: "code39"), qr = ObjectType(rawValue: "qr"), dataMatrix = ObjectType(rawValue: "dataMatrix")
    }
    public let type: ObjectType, bounds: CGRect
    init(_ c: World.Code) { type = c.type; bounds = CGRect(x: c.x - 0.1, y: c.y - 0.05, width: 0.2, height: 0.1) }
}
public final class AVMetadataMachineReadableCodeObject: AVMetadataObject, @unchecked Sendable { public let stringValue: String?; override init(_ c: World.Code) { stringValue = c.text; super.init(c) } }
public protocol AVCaptureMetadataOutputObjectsDelegate: NSObjectProtocol { func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) }
public final class AVCaptureMetadataOutput: AVCaptureOutput, @unchecked Sendable {
    fileprivate weak var to: (any AVCaptureMetadataOutputObjectsDelegate)?
    fileprivate var queue: DispatchQueue?
    fileprivate var plugged = false
    private let lock = NSLock()
    private var types: [AVMetadataObject.ObjectType] = []
    public func setMetadataObjectsDelegate(_ d: (any AVCaptureMetadataOutputObjectsDelegate)?, queue q: DispatchQueue?) { (to, queue) = (d, q) }
    /// Den Strichcode auf Kartons kann diese Kamera nicht
    public var availableMetadataObjectTypes: [AVMetadataObject.ObjectType] { plugged ? [.ean13, .ean8, .upce, .code128, .code39, .qr, .dataMatrix] : [] }
    public var metadataObjectTypes: [AVMetadataObject.ObjectType]! {
        get { lock.withLock { types } }
        set {
            World.shared.off("Arten")
            if !newValue.allSatisfy(availableMetadataObjectTypes.contains) { World.shared.problem("Absturz: Art nicht verfügbar") }
            lock.withLock { types = newValue }
            World.shared.change { $0.types = newValue.count }
        }
    }
    fileprivate func send(_ codes: [World.Code]) {
        let l = codes.filter { c in lock.withLock { types.contains(c.type) } }.map { AVMetadataMachineReadableCodeObject($0) }
        guard !l.isEmpty, let to, let queue else { return }
        nonisolated(unsafe) let d = to
        queue.async { d.metadataOutput(self, didOutput: l, from: self.wire) }
    }
}

public let AVCaptureSessionInterruptionReasonKey = "reason"
public final class AVCaptureSession: NSObject, @unchecked Sendable {
    public struct Preset: Equatable, Sendable { let name: String; public static let photo = Preset(name: "photo"), hd1920x1080 = Preset(name: "1080"), high = Preset(name: "high") }
    public enum InterruptionReason: Int { case videoDeviceNotAvailableInBackground = 1, audioDeviceInUseByAnotherClient, videoDeviceInUseByAnotherClient, videoDeviceNotAvailableWithMultipleForegroundApps, videoDeviceNotAvailableDueToSystemPressure }
    public static let wasInterruptedNotification = NSNotification.Name("unterbrochen"), interruptionEndedNotification = NSNotification.Name("weiter"), runtimeErrorNotification = NSNotification.Name("fehler")
    private let lock = NSLock(), clock = DispatchQueue(label: "kamera")
    private var depth = 0, running = false, broken = false, size = Preset.high, ins: [AVCaptureInput] = [], outs: [AVCaptureOutput] = [], timer: DispatchSourceTimer?, busy = 0
    /// Die läuft gerade, damit die Prüfung sie unterbrechen kann
    public private(set) nonisolated(unsafe) static weak var current: AVCaptureSession?

    /// Zwei Threads zugleich an derselben Kamera wären ein Absturz
    private func alone<R>(_ what: String, _ f: () -> R) -> R {
        World.shared.off(what)
        if lock.withLock({ busy += 1; return busy }) > 1 { World.shared.problem("Gleichzeitig: \(what)") }
        defer { lock.withLock { busy -= 1 } }
        return f()
    }
    public override init() { super.init(); Self.current = self }
    public var automaticallyConfiguresApplicationAudioSession = true
    public var isRunning: Bool { lock.withLock { running } }
    public var isInterrupted: Bool { lock.withLock { broken } }
    public var inputs: [AVCaptureInput] { ins }
    public var outputs: [AVCaptureOutput] { outs }
    public func beginConfiguration() { alone("Umbau") { lock.withLock { depth += 1 } } }
    public func commitConfiguration() { alone("Umbau") { lock.withLock { depth -= 1 } } }
    public func canSetSessionPreset(_ p: Preset) -> Bool { true }
    public var sessionPreset: Preset { get { lock.withLock { size } } set { alone("Format") { lock.withLock { size = newValue }; World.shared.change { $0.preset = newValue.name; $0.zoom = 1 } } } }
    public func canAddInput(_ i: AVCaptureInput) -> Bool { ins.isEmpty }
    public func addInput(_ i: AVCaptureInput) { alone("Eingang") { ins.append(i) } }
    public func removeInput(_ i: AVCaptureInput) { alone("Eingang") { ins.removeAll { $0 === i } } }
    public func canAddOutput(_ o: AVCaptureOutput) -> Bool { !outs.contains { $0 === o } }
    public func addOutput(_ o: AVCaptureOutput) { alone("Ausgang") { outs.append(o); (o as? AVCaptureMetadataOutput)?.plugged = true } }
    public func removeOutput(_ o: AVCaptureOutput) { alone("Ausgang") { outs.removeAll { $0 === o } } }

    public func startRunning() {
        alone("Start") {
            if lock.withLock({ depth }) != 0 { World.shared.problem("Absturz: Start mitten im Umbau") }
            guard !isRunning else { return }
            usleep(70_000)
            lock.withLock { running = true }
            World.shared.change { $0.starts += 1; $0.running = true }
            let t = DispatchSource.makeTimerSource(queue: clock)
            t.schedule(deadline: .now() + 0.05, repeating: 1.0 / 30)
            t.setEventHandler { [weak self] in self?.shoot() }
            t.resume()
            timer = t
        }
    }
    public func stopRunning() {
        alone("Stopp") {
            guard isRunning else { return }
            usleep(40_000)
            timer?.cancel(); timer = nil
            lock.withLock { running = false }
            World.shared.change { $0.stops += 1; $0.running = false; $0.torch = 0 }
        }
    }
    private func shoot() {
        let w = World.shared.now
        guard isRunning, !isInterrupted, !w.mute else { return }
        World.shared.change { $0.frames += 1 }
        let b = w.preset == "photo" ? CVPixelBuffer(270, 360, w.light, w.pants) : CVPixelBuffer(270, 480, w.light, w.pants)
        for o in lock.withLock({ outs }) {
            (o as? AVCaptureVideoDataOutput)?.send(CMSampleBuffer(b))
            (o as? AVCaptureMetadataOutput)?.send(w.codes)
        }
    }
    /// Ein Anruf kommt oder ist vorbei
    public func interrupt(_ on: Bool, why: InterruptionReason = .videoDeviceInUseByAnotherClient) {
        lock.withLock { broken = on }
        NotificationCenter.default.post(name: on ? Self.wasInterruptedNotification : Self.interruptionEndedNotification, object: self, userInfo: [AVCaptureSessionInterruptionReasonKey: NSNumber(value: why.rawValue)])
    }
}
public final class AVCaptureVideoPreviewLayer: NSObject { public let session: AVCaptureSession; public var videoGravity = AVLayerVideoGravity(); public init(session: AVCaptureSession) { self.session = session } }
