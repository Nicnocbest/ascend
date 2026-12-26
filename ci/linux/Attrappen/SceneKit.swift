// Attrappe: nur Signaturen, damit sich die App hier typprüfen lässt
@_exported import Foundation
@_exported import UIKit
@_exported import CoreGraphics
public struct SCNVector3: Sendable { public var x: Float, y: Float, z: Float; public init() { x = 0; y = 0; z = 0 }; public init(x: Float, y: Float, z: Float) { self.x = x; self.y = y; self.z = z }; public init(_ x: Float, _ y: Float, _ z: Float) { self.init(x: x, y: y, z: z) }; public init(_ x: Double, _ y: Double, _ z: Double) { self.init(x: Float(x), y: Float(y), z: Float(z)) }; public init(_ x: Int, _ y: Int, _ z: Int) { self.init(x: Float(x), y: Float(y), z: Float(z)) } }
public let SCNVector3Zero = SCNVector3()
public struct SCNMatrix4 { public init() {} }
public func SCNMatrix4MakeTranslation(_ x: Float, _ y: Float, _ z: Float) -> SCNMatrix4 { SCNMatrix4() }
extension NSValue { public convenience init(scnMatrix4: SCNMatrix4) { fatalError() } }
public class SCNLight: NSObject { public struct LightType { public static let directional = LightType(), ambient = LightType(), omni = LightType() }; public var type = LightType.omni; public var color: Any = 0; public var intensity: CGFloat = 1000 }
public enum SCNCameraProjectionDirection: Int { case vertical, horizontal }
public class SCNCamera: NSObject { public var fieldOfView: CGFloat = 60; public var projectionDirection = SCNCameraProjectionDirection.vertical; public var zNear = 1.0, zFar = 100.0 }
public class SCNMaterialProperty: NSObject { public var contents: Any? }
public class SCNMaterial: NSObject { public struct LightingModel { public static let physicallyBased = LightingModel(), constant = LightingModel() }; public var lightingModel = LightingModel(); public let diffuse = SCNMaterialProperty(), roughness = SCNMaterialProperty(), metalness = SCNMaterialProperty(), emission = SCNMaterialProperty(); public var isDoubleSided = false, writesToDepthBuffer = true, readsFromDepthBuffer = true; public var transparency: CGFloat = 1; public var blendMode = SCNBlendMode.alpha; public var shaderModifiers: [SCNShaderModifierEntryPoint: String]? }
public enum SCNBlendMode: Int { case alpha, add, subtract, multiply, screen, replace }
public struct SCNShaderModifierEntryPoint: Hashable, Sendable { let n: Int; public static let geometry = SCNShaderModifierEntryPoint(n: 0), surface = SCNShaderModifierEntryPoint(n: 1), lightingModel = SCNShaderModifierEntryPoint(n: 2), fragment = SCNShaderModifierEntryPoint(n: 3) }
public class SCNGeometrySource: NSObject { public struct Semantic { public static let vertex = Semantic(), normal = Semantic(), color = Semantic(), boneWeights = Semantic(), boneIndices = Semantic() }; public convenience init(data: Data, semantic: SCNGeometrySource.Semantic, vectorCount: Int, usesFloatComponents floatComponents: Bool, componentsPerVector: Int, bytesPerComponent: Int, dataOffset offset: Int, dataStride stride: Int) { self.init() } }
public enum SCNGeometryPrimitiveType: Int { case triangles, triangleStrip, line, point }
public class SCNGeometryElement: NSObject { public convenience init(data: Data?, primitiveType: SCNGeometryPrimitiveType, primitiveCount: Int, bytesPerIndex: Int) { self.init() }; public var pointSize: CGFloat = 1, minimumPointScreenSpaceRadius: CGFloat = 1, maximumPointScreenSpaceRadius: CGFloat = 1 }
public class SCNGeometry: NSObject { public convenience init(sources: [SCNGeometrySource], elements: [SCNGeometryElement]?) { self.init() }; public var materials: [SCNMaterial] = [] }
public class SCNSphere: SCNGeometry { public convenience init(radius: CGFloat) { self.init() }; public var segmentCount = 48 }
public class SCNCapsule: SCNGeometry { public convenience init(capRadius: CGFloat, height: CGFloat) { self.init() }; public var radialSegmentCount = 48 }
public class SCNSkinner: NSObject { public convenience init(baseGeometry: SCNGeometry?, bones: [SCNNode], boneInverseBindTransforms: [NSValue]?, boneWeights: SCNGeometrySource, boneIndices: SCNGeometrySource) { self.init() }; public weak var skeleton: SCNNode? }
public struct simd_quatf: Sendable { public init(angle: Float, axis: SIMD3<Float>) {}; public static func * (a: simd_quatf, b: simd_quatf) -> simd_quatf { a } }
public class SCNNode: NSObject { public override init() {}; public convenience init(geometry: SCNGeometry?) { self.init() }; public var camera: SCNCamera?; public var light: SCNLight?; public var position = SCNVector3(); public var scale = SCNVector3(); public var eulerAngles = SCNVector3(); public var simdOrientation = simd_quatf(angle: 0, axis: [0, 0, 1]); public var skinner: SCNSkinner?; public func addChildNode(_ n: SCNNode) {}; public func look(at worldTarget: SCNVector3) {} }
public class SCNScene: NSObject { public var rootNode: SCNNode { SCNNode() } }
public class SCNTransaction: NSObject { public class func begin() {}; public class func commit() {}; public class var animationDuration: CFTimeInterval { get { 0 } set {} }; public class var animationTimingFunction: CAMediaTimingFunction? { get { nil } set {} } }
public struct CAMediaTimingFunctionName { public static let linear = CAMediaTimingFunctionName(), easeOut = CAMediaTimingFunctionName() }
public class CAMediaTimingFunction: NSObject { public convenience init(name: CAMediaTimingFunctionName) { self.init() } }
public typealias CFTimeInterval = Double
public enum SCNAntialiasingMode: UInt { case none, multisampling2X, multisampling4X }
@MainActor public class SCNView: UIView { public var scene: SCNScene?; public var pointOfView: SCNNode?; public var antialiasingMode = SCNAntialiasingMode.none; public var preferredFramesPerSecond = 60 }
