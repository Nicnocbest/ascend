@_exported import AVFoundation
import Foundation

open class VNRequest { public var revision = 0 }
open class VNImageBasedRequest: VNRequest { public var regionOfInterest = CGRect(x: 0, y: 0, width: 1, height: 1) }
public let VNGenerateImageFeaturePrintRequestRevision2 = 2
public enum VNElementType: UInt { case unknown, float, double }
public final class VNFeaturePrintObservation { public let elementType = VNElementType.float, data: Data; init(_ d: Data) { data = d } }
public final class VNGenerateImageFeaturePrintRequest: VNImageBasedRequest { public override init() {}; public fileprivate(set) var results: [VNFeaturePrintObservation]? }
public struct VNImageOption: Hashable {}
public final class VNImageRequestHandler {
    private let b: CVPixelBuffer
    public init(cvPixelBuffer: CVPixelBuffer, orientation: CGImagePropertyOrientation, options: [VNImageOption: Any]) { b = cvPixelBuffer }
    /// Hosen zeigen in die eine Richtung, alles andere in die andere. Dazu passt Hose.bin aus test.sh.
    public func perform(_ r: [VNRequest]) throws {
        if Thread.isMainThread { World.shared.problem("Vision auf dem Hauptthread") }
        World.shared.change { $0.looks += 1 }
        usleep(12_000)
        for case let q as VNGenerateImageFeaturePrintRequest in r where !World.shared.now.blind {
            let i = q.regionOfInterest
            if q.revision != 2 || i.minX < 0 || i.maxX > 1.0001 || i.minY < 0 || i.maxY > 1.0001 { World.shared.problem("Vision falsch gefragt: \(q.revision) \(i)") }
            var d = Data()
            for k in 0..<768 { withUnsafeBytes(of: (k == 5 ? (b.pants ? Float(1) : -1) : 0).bitPattern.littleEndian) { d.append(contentsOf: $0) } }
            q.results = [VNFeaturePrintObservation(d)]
        }
    }
}
