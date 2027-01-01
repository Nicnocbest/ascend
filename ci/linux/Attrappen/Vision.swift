@_exported import ImageIO
open class VNRequest { public var revision = 0 }
open class VNObservation {}
open class VNFaceObservation: VNObservation { public var boundingBox: CGRect { .zero }; public var roll: NSNumber? { nil }; public var yaw: NSNumber? { nil }; public var pitch: NSNumber? { nil }; public var landmarks: VNFaceLandmarks2D? { nil } }
public final class VNFaceLandmarkRegion2D { public func pointsInImage(imageSize: CGSize) -> [CGPoint] { [] } }
public final class VNFaceLandmarks2D { public var leftEye: VNFaceLandmarkRegion2D? { nil }; public var rightEye: VNFaceLandmarkRegion2D? { nil }; public var leftEyebrow: VNFaceLandmarkRegion2D? { nil }; public var rightEyebrow: VNFaceLandmarkRegion2D? { nil }; public var outerLips: VNFaceLandmarkRegion2D? { nil }; public var faceContour: VNFaceLandmarkRegion2D? { nil } }
public final class VNDetectFaceRectanglesRequest: VNRequest { public override init() {}; public var results: [VNFaceObservation]? { nil } }
public final class VNDetectFaceLandmarksRequest: VNRequest { public override init() {}; public var results: [VNFaceObservation]? { nil }; public var inputFaceObservations: [VNFaceObservation]? }
public class VNRecognizedPoint { public var location: CGPoint { .zero }; public var confidence: Float { 0 } }
public final class VNHumanBodyPoseObservation: VNObservation {
  public struct JointName: Hashable { let n: String; public static let leftEar = JointName(n: "a"), rightEar = JointName(n: "b"), leftEye = JointName(n: "c"), rightEye = JointName(n: "d"), nose = JointName(n: "e"), neck = JointName(n: "f"), leftShoulder = JointName(n: "g"), rightShoulder = JointName(n: "h"), leftElbow = JointName(n: "i"), rightElbow = JointName(n: "j"), leftHip = JointName(n: "k"), rightHip = JointName(n: "l"), leftAnkle = JointName(n: "m"), rightAnkle = JointName(n: "n"), leftWrist = JointName(n: "o"), rightWrist = JointName(n: "p") }
  public struct JointsGroupName: Hashable { public static let all = JointsGroupName() }
  public func recognizedPoints(_ g: JointsGroupName) throws -> [JointName: VNRecognizedPoint] { [:] } }
public final class VNDetectHumanBodyPoseRequest: VNRequest { public override init() {}; public var results: [VNHumanBodyPoseObservation]? { nil } }
public final class VNPixelBufferObservation: VNObservation { public var pixelBuffer: CVPixelBuffer { CVPixelBuffer() } }
public final class VNGeneratePersonSegmentationRequest: VNRequest { public enum QualityLevel { case accurate, balanced, fast }; public override init() {}; public var qualityLevel = QualityLevel.fast; public var outputPixelFormat: OSType = 0; public var results: [VNPixelBufferObservation]? { nil } }
public struct VNImageOption: Hashable {}
public final class VNImageRequestHandler { public init(cvPixelBuffer: CVPixelBuffer, orientation: CGImagePropertyOrientation, options: [VNImageOption: Any]) {}; public init(cgImage: CGImage, orientation: CGImagePropertyOrientation, options: [VNImageOption: Any]) {}; public init(cgImage: CGImage, options: [VNImageOption: Any]) {}
  public func perform(_ r: [VNRequest]) throws {} }

// Ein Bild als Zahlen. Revision 2 gibt es ab iOS 17
open class VNImageBasedRequest: VNRequest { public var regionOfInterest = CGRect(x: 0, y: 0, width: 1, height: 1) }
public let VNGenerateImageFeaturePrintRequestRevision1 = 1, VNGenerateImageFeaturePrintRequestRevision2 = 2
public enum VNElementType: UInt, Sendable { case unknown, float, double }
open class VNFeaturePrintObservation: VNObservation { public var elementType: VNElementType { .unknown }; public var elementCount: Int { 0 }; public var data: Data { Data() } }
public final class VNGenerateImageFeaturePrintRequest: VNImageBasedRequest { public override init() {}; public var results: [VNFeaturePrintObservation]? { nil } }
public enum VNBarcodeSymbology { case ean13, ean8, upce }
public class VNBarcodeObservation: VNObservation { public var payloadStringValue: String? { nil } }
public final class VNDetectBarcodesRequest: VNImageBasedRequest { public override init() {}; public var symbologies: [VNBarcodeSymbology] = []; public var results: [VNBarcodeObservation]? { nil } }
public class VNRecognizedText { public var string: String { "" } }
public class VNRecognizedTextObservation: VNObservation { public var boundingBox: CGRect { .zero }; public func topCandidates(_ n: Int) -> [VNRecognizedText] { [] } }
public enum VNRequestTextRecognitionLevel { case accurate, fast }
public final class VNRecognizeTextRequest: VNImageBasedRequest { public override init() {}; public var recognitionLevel = VNRequestTextRecognitionLevel.accurate; public var recognitionLanguages: [String] = []; public var results: [VNRecognizedTextObservation]? { nil } }
public class VNClassificationObservation: VNObservation { public var identifier: String { "" }; public var confidence: Float { 0 } }
public final class VNClassifyImageRequest: VNImageBasedRequest { public override init() {}; public var results: [VNClassificationObservation]? { nil } }
