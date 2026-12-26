// Attrappe von ARKit, nur das Gesicht. Signaturen nach der Doku von Apple.
@_exported import AVFoundation
@_exported import UIKit
@_exported import simd
public class ARConfiguration: NSObject {
    public enum WorldAlignment: Int { case gravity, gravityAndHeading, camera }
    public class var isSupported: Bool { true }
    public var isLightEstimationEnabled = true
    public var worldAlignment = WorldAlignment.gravity
}
public class ARFaceTrackingConfiguration: ARConfiguration { public override init() {}; public var maximumNumberOfTrackedFaces = 1; public class var supportedNumberOfTrackedFaces: Int { 1 } }
public class ARAnchor: NSObject { public var identifier: UUID { UUID() }; public var transform: simd_float4x4 { simd_float4x4() } }
public class ARFaceGeometry: NSObject { public var vertices: [simd_float3] { [] }; public var triangleIndices: [Int16] { [] }; public var triangleCount: Int { 0 }; public var textureCoordinates: [simd_float2] { [] } }
public class ARFaceAnchor: ARAnchor { public var geometry: ARFaceGeometry { ARFaceGeometry() }; public var isTracked: Bool { true }; public struct BlendShapeLocation: Hashable, RawRepresentable, Sendable { public let rawValue: String; public init(rawValue: String) { self.rawValue = rawValue }; public static let jawOpen = BlendShapeLocation(rawValue: "jawOpen"), mouthSmileLeft = BlendShapeLocation(rawValue: "mouthSmile_L"), mouthSmileRight = BlendShapeLocation(rawValue: "mouthSmile_R"), eyeBlinkLeft = BlendShapeLocation(rawValue: "eyeBlink_L"), eyeBlinkRight = BlendShapeLocation(rawValue: "eyeBlink_R") }; public var blendShapes: [BlendShapeLocation: NSNumber] { [:] } }
public class ARCamera: NSObject {
    public enum TrackingState { case notAvailable, limited(Reason), normal; public enum Reason { case initializing, excessiveMotion, insufficientFeatures, relocalizing } }
    public var transform: simd_float4x4 { simd_float4x4() }; public var intrinsics: simd_float3x3 { simd_float3x3() }; public var imageResolution: CGSize { .zero }; public var trackingState: TrackingState { .normal }
    public func projectPoint(_ point: simd_float3, orientation: UIInterfaceOrientation, viewportSize: CGSize) -> CGPoint { .zero }
}
public class ARFrame: NSObject { public var timestamp: TimeInterval { 0 }; public var capturedImage: CVPixelBuffer { CVPixelBuffer() }; public var capturedDepthData: AVDepthData? { nil }; public var capturedDepthDataTimestamp: TimeInterval { 0 }; public var camera: ARCamera { ARCamera() }; public var anchors: [ARAnchor] { [] } }
public protocol ARSessionObserver: NSObjectProtocol { func session(_ session: ARSession, didFailWithError error: any Error); func sessionWasInterrupted(_ session: ARSession); func sessionInterruptionEnded(_ session: ARSession) }
extension ARSessionObserver { public func session(_ session: ARSession, didFailWithError error: any Error) {}; public func sessionWasInterrupted(_ session: ARSession) {}; public func sessionInterruptionEnded(_ session: ARSession) {} }
public protocol ARSessionDelegate: ARSessionObserver { func session(_ session: ARSession, didUpdate frame: ARFrame) }
extension ARSessionDelegate { public func session(_ session: ARSession, didUpdate frame: ARFrame) {} }
public class ARSession: NSObject {
    public struct RunOptions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }; public static let resetTracking = RunOptions(rawValue: 1), removeExistingAnchors = RunOptions(rawValue: 2) }
    public override init() {}
    public weak var delegate: (any ARSessionDelegate)?; public var delegateQueue: DispatchQueue?; public var currentFrame: ARFrame? { nil }
    public func run(_ configuration: ARConfiguration, options: RunOptions = []) {}; public func pause() {}
}
public struct ARError: Error { public enum Code: Int, Sendable { case unsupportedConfiguration = 100, sensorUnavailable, sensorFailed, cameraUnauthorized, microphoneUnauthorized }; public var code: Code { .sensorFailed } }
