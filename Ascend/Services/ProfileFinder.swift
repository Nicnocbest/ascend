import CoreGraphics
import Foundation
import Vision

/// Sucht auf einem Foto von der Seite den Kopf und die Blickrichtung. Läuft komplett auf dem iPhone.
enum ProfileFinder {
    static func find(_ image: CGImage) -> Profile.Found? {
        let w = Double(image.width), h = Double(image.height), look = VNImageRequestHandler(cgImage: image, options: [:])
        let pose = VNDetectHumanBodyPoseRequest(), face = VNDetectFaceRectanglesRequest(), person = VNGeneratePersonSegmentationRequest()
        person.qualityLevel = .accurate
        person.outputPixelFormat = kCVPixelFormatType_OneComponent8
        // Einzeln, damit eins nicht das andere mitreißt
        for r in [pose, face, person] as [VNRequest] { try? look.perform([r]) }
        let box = face.results?.max { $0.boundingBox.height < $1.boundingBox.height }?.boundingBox

        if let p = try? pose.results?.first?.recognizedPoints(.all) {
            func at(_ n: VNHumanBodyPoseObservation.JointName) -> (Pt, Float)? {
                guard let q = p[n], q.confidence > 0.3 else { return nil }
                return (Pt(x: Double(q.location.x) * w, y: (1 - Double(q.location.y)) * h), q.confidence)
            }
            let ear = [at(.leftEar), at(.rightEar)].compactMap { $0 }.max { $0.1 < $1.1 }
            if let n = at(.nose)?.0, let e = ear?.0, abs(n.x - e.x) > 0.05 * w, let f = Profile.find(nose: n, ear: e) { return f }
        }
        let mw = 384, mh = Int((384 * h / w).rounded()), k = Double(mw) / w
        guard let box, let b = person.results?.first?.pixelBuffer, let mask = Img.mask(b, width: mw, height: mh) else { return nil }
        let r = CGRect(x: Double(box.minX) * w * k, y: (1 - Double(box.maxY)) * h * k, width: Double(box.width) * w * k, height: Double(box.height) * h * k)
        guard var f = Profile.find(mask, face: r) else { return nil }
        f.x /= k; f.y /= k; f.wide /= k
        return f
    }
}

/// Schaut einmal alle Fotos von der Seite durch: Kopf suchen und falsch einsortierte auf ihre Seite legen. Die Dateien bleiben, wie sie sind.
@MainActor
enum SideRepair {
    private static var busy = false

    static func run(_ app: AppStore) async {
        guard !Demo.isOn, !busy, app.loaded else { return }
        busy = true
        defer { busy = false }
        var seen: [UUID: (view: [Double]?, side: Angle?)] = [:]
        for e in app.data.faces where e.angle != .front && e.view == nil && (!e.guided || e.day >= Story.sides) {
            let url = PhotoVault.url(e.file)
            // Nicht lesbar heißt gesperrt, dann kommt es beim nächsten Öffnen dran
            let got = await Task.detached(priority: .utility) { () -> (Bool, Profile.Found?, Double) in
                guard let d = try? Data(contentsOf: url), let i = Img.upright(d, maxSide: 1600) else { return (false, nil, 1) }
                return (true, ProfileFinder.find(i), Double(i.width))
            }.value
            guard got.0 else { continue }
            seen[e.id] = (got.1.flatMap { Profile.view($0, width: got.2) }, got.1?.side)
        }
        guard !seen.isEmpty else { return }
        app.update { Profile.sort(seen, in: &$0) }
        app.save()
    }
}
