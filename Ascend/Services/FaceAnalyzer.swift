import CoreGraphics
import Foundation
import ImageIO
import Vision

/// Findet das Gesicht, richtet es aus und misst. Läuft komplett auf dem iPhone.
enum FaceAnalyzer {
    enum Failure: LocalizedError {
        case noFace
        case broken
        var errorDescription: String? {
            switch self {
            case .noFace: return "Auf dem Foto ist kein Gesicht zu erkennen. Nimm eins, auf dem du groß und gut beleuchtet drauf bist."
            case .broken: return "Das Foto ließ sich nicht öffnen."
            }
        }
    }

    struct Result {
        var aligned: CGImage
        var metrics: FaceMetrics
        /// Geschätzter Abstand der Kamera in cm
        var distance: Double? = nil
        /// Das Gesicht lag im Foto auf der Seite und wurde erst aufgerichtet
        var turned = false
    }

    /// Ausgabe doppelt so groß wie die Messfläche
    static let scale = 2

    /// lens: Brennweite bei Kleinbild, falls bekannt. straighten: Verzerrung durch den kurzen Abstand herausrechnen.
    /// zoom: Ausschnitt, den die Kamera gezeigt hat. Zählt nur, wenn im Seitenprofil nichts zu erkennen ist.
    static func process(_ image: CGImage, hair: CGImage? = nil, angle: Angle, lens: Double? = nil, straighten: Bool = true, zoom: Double = 1) async throws -> Result {
        try await Task.detached(priority: .userInitiated) {
            // Große Fotos gleich wieder freigeben, nicht erst irgendwann
            try autoreleasepool {
                angle == .front ? try front(image, hair: hair, lens: lens, straighten: straighten) : try profile(image, zoom: zoom)
            }
        }.value
    }

    /// Steht das Foto auf der Seite oder auf dem Kopf? Meistens nicht, dann bleibt es bei einem Versuch.
    private static func upright(_ image: CGImage, _ stands: (CGImage, CGImagePropertyOrientation) -> Bool) -> CGImagePropertyOrientation {
        let ways: [CGImagePropertyOrientation] = [.up, .right, .left, .down]
        return ways.first { stands(image, $0) } ?? .up
    }

    static func upright(_ image: CGImage) -> CGImagePropertyOrientation { upright(image, faceStands) }

    private static func faceStands(_ image: CGImage, _ way: CGImagePropertyOrientation) -> Bool {
        let r = VNDetectFaceRectanglesRequest()
        try? VNImageRequestHandler(cgImage: image, orientation: way, options: [:]).perform([r])
        guard let f = r.results?.max(by: { $0.boundingBox.height < $1.boundingBox.height }) else { return false }
        return abs(f.roll?.doubleValue ?? 0) < .pi / 4
    }

    /// Nase oder Ohr liegen über dem Hals
    private static func headStands(_ image: CGImage, _ way: CGImagePropertyOrientation) -> Bool {
        let r = VNDetectHumanBodyPoseRequest()
        try? VNImageRequestHandler(cgImage: image, orientation: way, options: [:]).perform([r])
        guard let o = r.results?.first, let p = try? o.recognizedPoints(.all) else { return false }
        func at(_ n: VNHumanBodyPoseObservation.JointName) -> CGPoint? {
            guard let q = p[n], q.confidence > 0.25 else { return nil }
            return q.location
        }
        guard let head = at(.leftEar) ?? at(.rightEar) ?? at(.nose) else { return false }
        // Kopf da, Hals nicht im Bild: nicht weiter raten, sondern lassen, wie es ist
        guard let neck = at(.neck) ?? at(.leftShoulder) ?? at(.rightShoulder) else { return way == .up }
        return head.y - neck.y > abs(head.x - neck.x) * 0.6
    }

    static func points(_ r: VNFaceLandmarkRegion2D?, _ size: CGSize) -> [CGPoint] {
        (r?.pointsInImage(imageSize: size) ?? []).map { CGPoint(x: $0.x, y: size.height - $0.y) }
    }

    static func center(_ p: [CGPoint]) -> CGPoint {
        let n = CGFloat(max(1, p.count))
        return CGPoint(x: p.reduce(0) { $0 + $1.x } / n, y: p.reduce(0) { $0 + $1.y } / n)
    }

    private static func front(_ original: CGImage, hair matte: CGImage?, lens: Double?, straighten: Bool) throws -> Result {
        let way = upright(original, faceStands)
        let image = way == .up ? original : Img.turn(original, way) ?? original
        let hair = way == .up ? matte : matte.flatMap { Img.turn($0, way) }
        let size = CGSize(width: image.width, height: image.height)
        let request = VNDetectFaceLandmarksRequest()
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let faces = (request.results ?? []).sorted { $0.boundingBox.height > $1.boundingBox.height }
        guard let lm = faces.first?.landmarks else { throw Failure.noFace }
        let eyes = [points(lm.leftEye, size), points(lm.rightEye, size)].filter { $0.count > 3 }.sorted { center($0).x < center($1).x }
        guard eyes.count == 2 else { throw Failure.noFace }
        let l = center(eyes[0]), r = center(eyes[1])
        guard r.x - l.x > 40 else { throw Failure.noFace }

        let k = CGFloat(scale)
        let W = FaceMeasure.width, H = FaceMeasure.height
        let big = fit(l, r, to: CGPoint(x: FaceMeasure.eyeL.x * k, y: FaceMeasure.eyeL.y * k), CGPoint(x: FaceMeasure.eyeR.x * k, y: FaceMeasure.eyeR.y * k))
        let small = fit(l, r, to: CGPoint(x: FaceMeasure.eyeL.x, y: FaceMeasure.eyeL.y), CGPoint(x: FaceMeasure.eyeR.x, y: FaceMeasure.eyeR.y))
        let near = Perspective.distance(eyes: hypot(r.x - l.x, r.y - l.y), focal: Perspective.focal(width: size.width, height: size.height, equivalent: lens))
        guard let raw = Img.draw(image, width: W * scale, height: H * scale, big),
              var full = Img.pixels(raw, width: W * scale, height: H * scale) else { throw Failure.broken }
        if straighten { full = Perspective.straighten(full, from: near) }
        let px = Perspective.half(full)
        guard let aligned = Img.cg(full), let flat = Img.cg(px) else { throw Failure.broken }

        let lids = eyes.map { e in Double(e.map { $0.applying(small).y }.max() ?? 0) }
        var m = FaceMetrics()
        m.eyes = FaceMeasure.eyes(px, lids: (lids[0], lids[1]))
        m.skin = FaceMeasure.skin(px)
        if let hair {
            // Die Haarmaske der Kamera ist kleiner als das Foto
            let f = CGAffineTransform(scaleX: CGFloat(image.width) / CGFloat(max(1, hair.width)), y: CGFloat(image.height) / CGFloat(max(1, hair.height)))
            if let h = Img.draw(hair, width: W, height: H, f.concatenating(small)), let mask = Img.mask(h, width: W, height: H), onTop(mask) {
                m.hair = FaceMeasure.hair(straighten ? Perspective.straighten(mask, from: near) : mask)
            }
        }
        // Keine oder eine unbrauchbare Haarmaske: aus dem Foto schätzen
        if m.hair == nil, let person = personMask(flat), let mask = FaceMeasure.guessHair(px, person: person) {
            m.hair = FaceMeasure.hair(mask)
        }
        return Result(aligned: aligned, metrics: m, distance: near, turned: way != .up)
    }

    /// Sitzen die Haare oben auf dem Kopf? Sonst ist die Maske verdreht.
    private static func onTop(_ m: Mask) -> Bool {
        let mid = Int((FaceMeasure.eyeL.x + FaceMeasure.eyeR.x) / 2), reach = Int(FaceMeasure.ipd * 0.5)
        func share(_ from: Double, _ to: Double) -> Double {
            var hit = 0, all = 0
            for y in stride(from: Int(FaceMeasure.eyeL.y + from * FaceMeasure.ipd), to: Int(FaceMeasure.eyeL.y + to * FaceMeasure.ipd), by: 4) {
                for x in stride(from: mid - reach, to: mid + reach, by: 4) { all += 1; if m.on(x, y) { hit += 1 } }
            }
            return Double(hit) / Double(max(1, all))
        }
        return share(-1.45, -0.95) > max(0.15, share(0.9, 1.8))
    }

    /// Bildet zwei Punkte auf zwei andere ab, nur mit Drehen, Schieben und Größe
    static func fit(_ a: CGPoint, _ b: CGPoint, to c: CGPoint, _ d: CGPoint) -> CGAffineTransform {
        let s = CGPoint(x: b.x - a.x, y: b.y - a.y), t = CGPoint(x: d.x - c.x, y: d.y - c.y)
        let k = hypot(t.x, t.y) / max(1, hypot(s.x, s.y))
        let w = atan2(t.y, t.x) - atan2(s.y, s.x)
        return CGAffineTransform(translationX: c.x, y: c.y).rotated(by: w).scaledBy(x: k, y: k).translatedBy(x: -a.x, y: -a.y)
    }

    private static func personMask(_ image: CGImage) -> Mask? {
        let r = VNGeneratePersonSegmentationRequest()
        r.qualityLevel = .balanced
        r.outputPixelFormat = kCVPixelFormatType_OneComponent8
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([r])
        guard let b = r.results?.first?.pixelBuffer, let cg = Img.cg(b) else { return nil }
        return Img.mask(cg, width: FaceMeasure.width, height: FaceMeasure.height)
    }

    /// Seitenprofil: Nase und Ohr landen immer an derselben Stelle
    private static func profile(_ original: CGImage, zoom: Double) throws -> Result {
        let way = upright(original, headStands)
        let image = way == .up ? original : Img.turn(original, way) ?? original
        let size = CGSize(width: image.width, height: image.height)
        let r = VNDetectHumanBodyPoseRequest()
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([r])
        let W = CGFloat(FaceMeasure.width * scale), H = CGFloat(FaceMeasure.height * scale)
        var t: CGAffineTransform?
        if let o = r.results?.first, let p = try? o.recognizedPoints(.all) {
            func at(_ n: VNHumanBodyPoseObservation.JointName) -> (CGPoint, Float)? {
                guard let q = p[n], q.confidence > 0.25 else { return nil }
                return (CGPoint(x: q.location.x * size.width, y: (1 - q.location.y) * size.height), q.confidence)
            }
            let ears = [at(.leftEar), at(.rightEar)].compactMap { $0 }.sorted { $0.1 > $1.1 }
            if let nose = at(.nose)?.0, let ear = ears.first?.0, abs(ear.x - nose.x) > 30 {
                let left = nose.x < ear.x // Nase zeigt im Bild nach links
                let n = CGPoint(x: left ? W * 0.18 : W * 0.82, y: H * 0.52)
                let e = CGPoint(x: left ? W * 0.67 : W * 0.33, y: H * 0.445)
                t = fit(nose, ear, to: n, e)
            }
        }
        // Nichts erkannt: den Ausschnitt nehmen, den du in der Vorschau gesehen hast
        let k = max(W / size.width, H / size.height) * CGFloat(max(1, zoom))
        let fallback = CGAffineTransform(translationX: W / 2 - size.width * 0.5 * k, y: H / 2 - size.height * (zoom > 1 ? 0.44 : 0.5) * k).scaledBy(x: k, y: k)
        guard let out = Img.draw(image, width: Int(W), height: Int(H), t ?? fallback) else { throw Failure.broken }
        return Result(aligned: out, metrics: FaceMetrics())
    }
}

/// Misst den Körper aus einem Kamerabild. Das Bild selbst wird danach verworfen.
enum BodyAnalyzer {
    static func joints(_ o: VNHumanBodyPoseObservation, width: Double, height: Double) -> Joints {
        guard let p = try? o.recognizedPoints(.all) else { return Joints() }
        func at(_ n: VNHumanBodyPoseObservation.JointName) -> Pt? {
            guard let q = p[n], q.confidence > 0.3 else { return nil }
            return Pt(x: Double(q.location.x) * width, y: (1 - Double(q.location.y)) * height)
        }
        return Joints(eyes: Joints.mid(at(.leftEye), at(.rightEye)) ?? at(.nose),
                      shoulderL: at(.leftShoulder), shoulderR: at(.rightShoulder), elbowL: at(.leftElbow), elbowR: at(.rightElbow),
                      hipL: at(.leftHip), hipR: at(.rightHip), ankleL: at(.leftAnkle), ankleR: at(.rightAnkle))
    }

    struct Frame {
        var metrics: BodyMetrics?
        var depth: Double?
        var outline: [Double]
    }

    static func measure(_ buffer: CVPixelBuffer, height: Double, side: Bool) -> Frame? {
        let pose = VNDetectHumanBodyPoseRequest()
        let seg = VNGeneratePersonSegmentationRequest()
        seg.qualityLevel = .accurate
        seg.outputPixelFormat = kCVPixelFormatType_OneComponent8
        try? VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:]).perform([pose, seg])
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer), k = min(1, 1600 / Double(max(w, h)))
        guard let o = pose.results?.first, let b = seg.results?.first?.pixelBuffer,
              let mask = Img.mask(b, width: Int(Double(w) * k), height: Int(Double(h) * k)) else { return nil }
        let j = joints(o, width: Double(mask.w), height: Double(mask.h))
        let line = BodyMeasure.outline(mask, j, height: height)
        if side { return Frame(metrics: nil, depth: BodyMeasure.side(mask, j, height: height), outline: line) }
        return Frame(metrics: BodyMeasure.front(mask, j, height: height), depth: nil, outline: line)
    }
}
