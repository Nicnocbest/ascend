import AVFoundation
import CoreGraphics
import Observation
import UIKit
import Vision

/// Sucht auf einem Körperbild die Person: Ausschnitt, Gelenke und Umriss. Läuft komplett auf dem iPhone.
enum PoseFinder {
    /// Gelenke in Bildhöhen, damit sie auf dem alten und dem neuen Bild dasselbe bedeuten
    static func joints(_ o: VNHumanBodyPoseObservation, aspect: Double) -> [String: [Double]] {
        guard let p = try? o.recognizedPoints(.all) else { return [:] }
        let names: [(String, VNHumanBodyPoseObservation.JointName)] = [
            ("hd", .nose), ("sl", .leftShoulder), ("sr", .rightShoulder), ("el", .leftElbow), ("er", .rightElbow),
            ("wl", .leftWrist), ("wr", .rightWrist), ("hl", .leftHip), ("hr", .rightHip),
        ]
        var out: [String: [Double]] = [:]
        for (key, n) in names {
            guard let q = p[n], q.confidence > 0.3 else { continue }
            out[key] = [Double(q.location.x) * aspect, 1 - Double(q.location.y)]
        }
        return out
    }

    /// Das Startbild auf die Person zuschneiden. Dein Original in Fotos bleibt, wie es ist.
    static func cut(_ image: CGImage) -> CGImage {
        let w = Double(image.width), h = Double(image.height)
        var box: (x: Double, y: Double, w: Double, h: Double)?
        if let m = mask(image, 480) {
            let k = w / Double(m.w), p = BodyMeasure.trace(m)
            if let a = p.map(\.x).min(), let b = p.map(\.x).max(), let c = p.map(\.y).min(), let d = p.map(\.y).max() { box = (a * k, c * k, (b - a) * k, (d - c) * k) }
        }
        let c = Poses.crop(w, h, around: box)
        return image.cropping(to: CGRect(x: c.x, y: c.y, width: c.w, height: c.h).integral) ?? image
    }

    /// Gelenke und Umriss für die Schablone
    static func read(_ image: CGImage) -> (joints: [String: [Double]], line: [Double]) {
        let pose = VNDetectHumanBodyPoseRequest()
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([pose])
        let j = pose.results?.first.map { joints($0, aspect: Double(image.width) / Double(image.height)) } ?? [:]
        guard let m = mask(image, 480) else { return (j, []) }
        let h = Double(m.h), line = BodyMeasure.resample(BodyMeasure.trace(m), 220)
        return (j, line.flatMap { [($0.x / h * 10000).rounded() / 10000, ($0.y / h * 10000).rounded() / 10000] })
    }

    private static func mask(_ image: CGImage, _ side: Int) -> Mask? {
        let seg = VNGeneratePersonSegmentationRequest()
        seg.qualityLevel = .accurate
        seg.outputPixelFormat = kCVPixelFormatType_OneComponent8
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([seg])
        let k = Double(side) / Double(max(image.width, image.height))
        guard let b = seg.results?.first?.pixelBuffer, let m = Img.mask(b, width: max(2, Int(Double(image.width) * k)), height: max(2, Int(Double(image.height) * k))) else { return nil }
        let big = BodyMeasure.largest(m)
        // Ein winziger Rest ist keine Person
        return big.px.reduce(0) { $0 + ($1 > 127 ? 1 : 0) } > big.px.count / 50 ? big : nil
    }

    /// Ein Startbild fertig machen: zuschneiden, speichern, Schablone
    static func bring(_ data: Data, today: Day) async -> PoseShot? {
        await Task.detached(priority: .userInitiated) { () -> PoseShot? in
            guard let i = Img.upright(data, maxSide: 3600) else { return nil }
            return shot(cut(i), pose: "", day: min(today, Img.day(data) ?? today), lines: true)
        }.value
    }

    static func shot(_ image: CGImage, pose: String, day: Day, lines: Bool) -> PoseShot? {
        let small = max(image.width, image.height) > 2400 ? Img.fit(image, 2400) ?? image : image
        guard let file = try? PhotoVault.save(small) else { return nil }
        let r = lines ? read(small) : ([:], [])
        return PoseShot(pose: pose, day: day, file: file, joints: r.0.isEmpty ? nil : r.0, line: r.1.isEmpty ? nil : r.1)
    }
}

/// Zeigt die Schablone vom Start und löst aus, sobald du genauso dastehst. Immer die Rückkamera, denn die schaut in den Spiegel.
@Observable
final class PoseCamera: CameraCore, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    enum State: Equatable { case starting, denied, broken, taken, hot, look(PoseMatch.Look), free, saving }

    private(set) var state: State = .starting
    /// 0…1, bis das Foto kommt
    private(set) var hold = 0.0
    /// Es dauert schon länger
    private(set) var nudge = false

    var stuck: Bool { [.starting, .denied, .broken, .taken, .hot].contains(state) }

    /// Hauptthread
    @ObservationIgnored var onPhoto: ((CGImage) -> Void)?
    @ObservationIgnored var voice: Voice?
    // Ab hier nur auf frames
    @ObservationIgnored private var want: [String: [Double]]?
    @ObservationIgnored private var paused = true
    @ObservationIgnored private var goodSince: Double?
    @ObservationIgnored private var lastGood = 0.0
    @ObservationIgnored private var since: Double?
    @ObservationIgnored private var waiting: Int64?
    @ObservationIgnored private var spoken: (look: PoseMatch.Look, time: Double) = (.good, 0)
    @ObservationIgnored private var steady: (look: PoseMatch.Look, time: Double) = (.nobody, 0)

    init() { super.init(back: true) }

    /// Die alten Bilder sind auch nicht herangezoomt
    override var twice: Bool { false }

    /// So lange stillhalten
    private static let wait = 0.9

    func begin() async {
        if Demo.isOn { await MainActor.run { state = .look(.pose); hold = 0.4 }; return }
        pace = 0.12
        let t = await start(photo: true)
        await MainActor.run { if let t { trouble(t) } else if state == .starting { state = .look(.nobody) } }
    }

    func end() {
        onPhoto = nil
        stop()
    }

    /// Diese Pose als Nächstes. nil: Es gibt keine Schablone, dann löst du selbst aus.
    func aim(_ joints: [String: [Double]]?) {
        hold = 0
        nudge = false
        guard !Demo.isOn else { return }
        if !stuck { state = joints == nil ? .free : .look(.nobody) }
        frames.async {
            self.want = joints
            (self.goodSince, self.since, self.waiting) = (nil, nil, nil)
            self.paused = false
        }
    }

    func pause() { frames.async { self.paused = true; self.goodSince = nil } }

    override func trouble(_ t: Trouble) {
        hold = 0
        switch t {
        case .denied: state = .denied
        case .broken: state = .broken
        case .taken: state = .taken
        case .hot: state = .hot
        }
    }

    override func look(_ buffer: CVPixelBuffer, at time: Double) {
        guard !paused, waiting == nil else { return }
        guard let want else { show(.free, 0, false); return }
        let first = since ?? time
        since = first
        let r = VNDetectHumanBodyPoseRequest()
        try? VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:]).perform([r])
        let wide = Double(CVPixelBufferGetWidth(buffer)) / Double(CVPixelBufferGetHeight(buffer))
        let have = r.results?.first.map { PoseFinder.joints($0, aspect: wide) } ?? [:]
        // Nach zehn Sekunden darf es etwas ungenauer sein, sonst stehst du ewig da
        let late = time - first, l = PoseMatch.look(want, have, loose: late > 20 ? 1.7 : late > 10 ? 1.35 : 1)
        if l == .good {
            lastGood = time
            let s = goodSince ?? time
            goodSince = s
            if time - s >= Self.wait { fire(); return }
            show(.look(.good), (time - s) / Self.wait, late > 12)
            return
        }
        // Ein einzelnes schlechtes Bild wirft dich nicht gleich raus
        if time - lastGood < 0.35, goodSince != nil { return }
        goodSince = nil
        show(.look(l), 0, late > 12)
        speak(l, time)
    }

    /// Beim Rücken siehst du den Bildschirm schlecht, deshalb sagt es die Stimme
    private func speak(_ l: PoseMatch.Look, _ time: Double) {
        if steady.look != l { steady = (l, time) }
        guard time - steady.time > 1.4, time - spoken.time > (spoken.look == l ? 8 : 3.5), l != .nobody else { return }
        spoken = (l, time)
        DispatchQueue.main.async { self.voice?.say(PoseMatch.text(l)) }
    }

    private func show(_ s: State, _ h: Double, _ n: Bool) {
        DispatchQueue.main.async {
            guard self.state != .saving else { return }
            if self.state != s { self.state = s }
            if self.hold != h { self.hold = h }
            if self.nudge != n { self.nudge = n }
        }
    }

    // MARK: Auslösen

    func shoot() { frames.async { self.fire() } }

    /// Läuft auf frames
    private func fire() {
        guard waiting == nil, !paused else { return }
        let s = AVCapturePhotoSettings()
        waiting = s.uniqueID
        show(.look(.good), 1, false)
        work.async {
            guard self.session.isRunning, !self.session.isInterrupted, let c = self.photo.connection(with: .video), c.isEnabled, c.isActive else { self.free(s.uniqueID); return }
            s.photoQualityPrioritization = .quality
            s.flashMode = .off
            self.photo.capturePhoto(with: s, delegate: self)
        }
    }

    private func free(_ id: Int64) {
        frames.async {
            guard self.waiting == id else { return }
            self.waiting = nil
            self.goodSince = nil
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let id = photo.resolvedSettings.uniqueID
        guard error == nil, let d = photo.fileDataRepresentation(), let image = Img.upright(d, maxSide: 2400) else { free(id); return }
        frames.async {
            guard self.waiting == id else { return }
            self.waiting = nil
            self.paused = true
            DispatchQueue.main.async {
                self.hold = 1
                self.state = .saving
                self.onPhoto?(image)
            }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        if error != nil { free(resolvedSettings.uniqueID) }
    }
}
