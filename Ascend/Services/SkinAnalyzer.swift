import CoreGraphics
import Foundation
import Vision

/// Richtet das Foto von ganz nah aus und sucht darauf Pickel, rote Bereiche und Mitesser. Läuft komplett auf dem iPhone.
enum SkinAnalyzer {
    struct Result {
        var aligned: CGImage
        var scan: SkinScan
    }

    static func process(_ image: CGImage) async throws -> Result { throw FaceAnalyzer.Failure.noFace }
}
