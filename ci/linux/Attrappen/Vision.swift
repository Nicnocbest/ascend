@_exported import ImageIO
open class VNRequest {}
open class VNObservation {}
open class VNFaceObservation: VNObservation { public var boundingBox: CGRect { .zero }; public var roll: NSNumber? { nil }; public var yaw: NSNumber? { nil }; public var pitch: NSNumber? { nil }; public var landmarks: VNFaceLandmarks2D? { nil } }
public final class VNFaceLandmarkRegion2D { public func pointsInImage(imageSize: CGSize) -> [CGPoint] { [] } }
public final class VNFaceLandmarks2D { public var leftEye: VNFaceLandmarkRegion2D? { nil }; public var rightEye: VNFaceLandmarkRegion2D? { nil }; public var leftEyebrow: VNFaceLandmarkRegion2D? { nil }; public var rightEyebrow: VNFaceLandmarkRegion2D? { nil }; public var outerLips: VNFaceLandmarkRegion2D? { nil }; public var faceContour: VNFaceLandmarkRegion2D? { nil } }
public final class VNDetectFaceRectanglesRequest: VNRequest { public override init() {}; public var results: [VNFaceObservation]? { nil } }
public final class VNDetectFaceLandmarksRequest: VNRequest { public override init() {}; public var results: [VNFaceObservation]? { nil }; public var inputFaceObservations: [VNFaceObservation]? }
public class VNRecognizedPoint { public var location: CGPoint { .zero }; public var confidence: Float { 0 } }
public final class VNHumanBodyPoseObservation: VNObservation {
  public struct JointName: Hashable { let n: String; public static let leftEar = JointName(n: "a"), rightEar = JointName(n: "b"), leftEye = JointName(n: "c"), rightEye = JointName(n: "d"), nose = JointName(n: "e"), neck = JointName(n: "f"), leftShoulder = JointName(n: "g"), rightShoulder = JointName(n: "h"), leftElbow = JointName(n: "i"), rightElbow = JointName(n: "j"), leftHip = JointName(n: "k"), rightHip = JointName(n: "l"), leftAnkle = JointName(n: "m"), rightAnkle = JointName(n: "n") }
  public struct JointsGroupName: Hashable { public static let all = JointsGroupName() }
  public func recognizedPoints(_ g: JointsGroupName) throws -> [JointName: VNRecognizedPoint] { [:] } }
public final class VNDetectHumanBodyPoseRequest: VNRequest { public override init() {}; public var results: [VNHumanBodyPoseObservation]? { nil } }
public final class VNPixelBufferObservation: VNObservation { public var pixelBuffer: CVPixelBuffer { CVPixelBuffer() } }
public final class VNGeneratePersonSegmentationRequest: VNRequest { public enum QualityLevel { case accurate, balanced, fast }; public override init() {}; public var qualityLevel = QualityLevel.fast; public var outputPixelFormat: OSType = 0; public var results: [VNPixelBufferObservation]? { nil } }
public struct VNImageOption: Hashable {}
public final class VNImageRequestHandler { public init(cvPixelBuffer: CVPixelBuffer, orientation: CGImagePropertyOrientation, options: [VNImageOption: Any]) {}; public init(cgImage: CGImage, orientation: CGImagePropertyOrientation, options: [VNImageOption: Any]) {}; public init(cgImage: CGImage, options: [VNImageOption: Any]) {}
  public func perform(_ r: [VNRequest]) throws {} }
