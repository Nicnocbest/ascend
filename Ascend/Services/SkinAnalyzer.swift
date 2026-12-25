import CoreGraphics
import Foundation
import ImageIO
import Vision

/// Richtet das Foto von ganz nah aus und sucht darauf Pickel, rote Bereiche und Mitesser. Läuft komplett auf dem iPhone.
enum SkinAnalyzer {
    enum Failure: LocalizedError {
        case dark
        var errorDescription: String? { "Auf dem Foto ist zu wenig Haut zu sehen. Geh ans Licht und streich die Haare zur Seite." }
    }

    struct Result {
        var aligned: CGImage
        var scan: SkinScan
    }

    static func process(_ image: CGImage) async throws -> Result {
        try await Task.detached(priority: .userInitiated) { try autoreleasepool { try look(image) } }.value
    }

    private static func look(_ original: CGImage) throws -> Result {
        let way = FaceAnalyzer.upright(original)
        let image = way == .up ? original : Img.turn(original, way) ?? original
        let size = CGSize(width: image.width, height: image.height), request = VNDetectFaceLandmarksRequest()
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        guard let lm = request.results?.max(by: { $0.boundingBox.height < $1.boundingBox.height })?.landmarks else { throw FaceAnalyzer.Failure.noFace }
        func points(_ r: VNFaceLandmarkRegion2D?) -> [CGPoint] { FaceAnalyzer.points(r, size) }
        let eyes = [points(lm.leftEye), points(lm.rightEye)].filter { $0.count > 3 }.sorted { FaceAnalyzer.center($0).x < FaceAnalyzer.center($1).x }
        guard eyes.count == 2 else { throw FaceAnalyzer.Failure.noFace }
        let l = FaceAnalyzer.center(eyes[0]), r = FaceAnalyzer.center(eyes[1])
        guard r.x - l.x > 60 else { throw FaceAnalyzer.Failure.noFace }

        let t = FaceAnalyzer.fit(l, r, to: CGPoint(x: SkinMeasure.eyeL.x, y: SkinMeasure.eyeL.y), CGPoint(x: SkinMeasure.eyeR.x, y: SkinMeasure.eyeR.y))
        guard let aligned = Img.draw(image, width: SkinMeasure.width, height: SkinMeasure.height, t),
              let px = Img.pixels(aligned, width: SkinMeasure.width, height: SkinMeasure.height) else { throw FaceAnalyzer.Failure.broken }
        func moved(_ p: [CGPoint]) -> [Pt] { p.map { let q = $0.applying(t); return Pt(x: Double(q.x), y: Double(q.y)) } }
        let face = SkinFace(eyes: eyes.map(moved), brows: [moved(points(lm.leftEyebrow)), moved(points(lm.rightEyebrow))],
                            lips: moved(points(lm.outerLips)), jaw: moved(points(lm.faceContour)))
        guard let scan = SkinMeasure.scan(px, face) else { throw Failure.dark }
        return Result(aligned: aligned, scan: scan)
    }
}
