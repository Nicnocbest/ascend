import AVFoundation
import CoreGraphics
import Observation
import SwiftUI
import UIKit
import Vision

/// Gemeinsamer Unterbau: Frontkamera, die laufend Bilder zur Prüfung liefert
class CameraCore: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    let video = AVCaptureVideoDataOutput()
    let photo = AVCapturePhotoOutput()
    let work = DispatchQueue(label: "ascend.camera", qos: .userInitiated)
    let frames = DispatchQueue(label: "ascend.frames", qos: .userInitiated)
    private(set) var device: AVCaptureDevice?
    private var ready = false
    private var lastFrame = 0.0
    /// Sekunden zwischen zwei Prüfungen
    var pace = 0.09

    func start(photo wantsPhoto: Bool) async -> Bool {
        let allowed = await AVCaptureDevice.requestAccess(for: .video)
        guard allowed else { return false }
        return await withCheckedContinuation { done in
            work.async {
                if !self.ready { self.ready = self.configure(wantsPhoto) }
                if self.ready, !self.session.isRunning { self.session.startRunning() }
                done.resume(returning: self.ready)
            }
        }
    }

    func stop() {
        work.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    private func configure(_ wantsPhoto: Bool) -> Bool {
        let front = AVCaptureDevice.default(.builtInTrueDepthCamera, for: .video, position: .front)
            ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        guard let d = front, let input = try? AVCaptureDeviceInput(device: d) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = wantsPhoto ? .photo : .hd1920x1080
        guard session.canAddInput(input) else { return false }
        session.addInput(input)
        device = d

        video.alwaysDiscardsLateVideoFrames = true
        video.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        video.setSampleBufferDelegate(self, queue: frames)
        guard session.canAddOutput(video) else { return false }
        session.addOutput(video)
        upright(video.connection(with: .video))

        if wantsPhoto, session.canAddOutput(photo) {
            session.addOutput(photo)
            upright(photo.connection(with: .video))
            photo.maxPhotoQualityPrioritization = .quality
            if photo.isDepthDataDeliverySupported { photo.isDepthDataDeliveryEnabled = true }
            if photo.isPortraitEffectsMatteDeliverySupported { photo.isPortraitEffectsMatteDeliveryEnabled = true }
            let mattes = photo.availableSemanticSegmentationMatteTypes.filter { $0 == .hair }
            if !mattes.isEmpty { photo.enabledSemanticSegmentationMatteTypes = mattes }
        }
        return true
    }

    private func upright(_ c: AVCaptureConnection?) {
        guard let c else { return }
        if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
        if c.isVideoMirroringSupported {
            c.automaticallyAdjustsVideoMirroring = false
            c.isVideoMirrored = false
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CACurrentMediaTime()
        guard now - lastFrame >= pace, let b = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastFrame = now
        look(b, at: now)
    }

    /// Wird für jedes geprüfte Bild aufgerufen
    func look(_ buffer: CVPixelBuffer, at time: Double) {}
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class Layer: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> Layer {
        let v = Layer()
        v.backgroundColor = .black
        v.preview.session = session
        v.preview.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ v: Layer, context: Context) {}
}

/// Führt dich zum immer gleichen Gesichtsfoto und löst selbst aus.
@Observable
final class FaceCamera: CameraCore, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    enum Hint: Equatable {
        case starting, denied, noFace, closer, farther, center, straight, level, dark, bright, uneven, turn, hold, saving

        func text(_ a: Angle) -> String {
            switch self {
            case .starting: return "Kamera startet"
            case .denied: return "Ohne Kamera geht es nicht. Erlaub sie in den Einstellungen."
            case .noFace: return a == .front ? "Schau in die Kamera" : "Dreh den Kopf langsam zur Seite"
            case .closer: return "Etwas näher"
            case .farther: return "Weiter weg, streck den Arm aus"
            case .center: return "Gesicht in die Mitte"
            case .straight: return "Schau gerade in die Kamera"
            case .level: return "Halt den Kopf gerade"
            case .dark: return "Zu dunkel. Geh ans Fenster oder unter eine Lampe."
            case .bright: return "Zu hell. Dreh dich etwas vom Licht weg."
            case .uneven: return "Das Licht kommt nur von einer Seite"
            case .turn: return a == .left ? "Dreh den Kopf nach rechts, bis der Ton kommt" : "Dreh den Kopf nach links, bis der Ton kommt"
            case .hold: return "Stillhalten"
            case .saving: return "Gespeichert"
            }
        }
    }

    private(set) var hint: Hint = .starting
    /// 0…1, bis automatisch ausgelöst wird
    private(set) var hold = 0.0
    var angle: Angle = .front { didSet { reset() } }

    struct Shot { var image: CGImage; var hair: CGImage?; var lens: Double? }

    /// So stark ist die Vorschau vergrößert. Dadurch füllst du das Oval erst mit ausgestrecktem Arm, und die Nase wirkt nicht zu groß.
    static let zoom = 1.6
    /// Erlaubter Abstand in cm
    private static let reach = 42.0...70.0

    @ObservationIgnored var onPhoto: ((Shot) -> Void)?
    @ObservationIgnored private let tone = ToneGuide()
    @ObservationIgnored private var steadySince: Double?
    @ObservationIgnored private var lastCenter: CGPoint?
    @ObservationIgnored private var busy = false
    @ObservationIgnored private var paused = false

    func begin() async {
        if Demo.isOn { await MainActor.run { hint = .hold; hold = 0.62 }; return }
        let ok = await start(photo: true)
        await MainActor.run { hint = ok ? .noFace : .denied }
    }

    func end() {
        tone.stop()
        stop()
    }

    func pause(_ on: Bool) {
        frames.async { self.paused = on; self.steadySince = nil }
        if on { tone.quiet() }
    }

    private func reset() {
        hold = 0
        if hint != .denied, hint != .starting { hint = .noFace }
        frames.async { self.steadySince = nil; self.lastCenter = nil; self.busy = false }
        tone.quiet()
    }

    private func show(_ h: Hint, _ progress: Double = 0) {
        DispatchQueue.main.async {
            if self.hint != h { self.hint = h }
            self.hold = progress
        }
    }

    override func look(_ buffer: CVPixelBuffer, at time: Double) {
        guard !busy, !paused else { return }
        let verdict = angle == .front ? checkFront(buffer) : checkSide(buffer)
        guard verdict == .hold else {
            steadySince = nil
            show(verdict)
            return
        }
        let since = steadySince ?? time
        steadySince = since
        let p = min(1, (time - since) / (angle == .front ? 0.9 : 0.7))
        show(.hold, p)
        if p >= 1 { shoot() }
    }

    private func checkFront(_ buffer: CVPixelBuffer) -> Hint {
        let r = VNDetectFaceRectanglesRequest(), look = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:])
        try? look.perform([r])
        guard let f = r.results?.max(by: { $0.boundingBox.height < $1.boundingBox.height }) else { lastCenter = nil; return .noFace }
        let b = f.boundingBox
        let marks = VNDetectFaceLandmarksRequest()
        marks.inputFaceObservations = [f]
        try? look.perform([marks])
        let far = distance(marks.results?.first?.landmarks, b, buffer)
        if far > Self.reach.upperBound { return .closer }
        if far < Self.reach.lowerBound { return .farther }
        if abs(b.midX - 0.5) > 0.07 || abs(b.midY - 0.53) > 0.10 { return .center }
        let deg = 180 / Double.pi
        if abs((f.yaw?.doubleValue ?? 0) * deg) > 7 || abs((f.pitch?.doubleValue ?? 0) * deg) > 14 { return .straight }
        if abs((f.roll?.doubleValue ?? 0) * deg) > 6 { return .level }
        if let l = light(buffer, b) {
            if l.mean < 62 { return .dark }
            if l.mean > 222 { return .bright }
            if l.tilt > 0.30 { return .uneven }
        }
        let c = CGPoint(x: b.midX, y: b.midY)
        defer { lastCenter = c }
        if let o = lastCenter, hypot(o.x - c.x, o.y - c.y) > 0.018 { steadySince = nil }
        return .hold
    }

    /// Abstand in cm, aus dem Augenabstand im Bild und dem Blickwinkel der Kamera
    private func distance(_ m: VNFaceLandmarks2D?, _ box: CGRect, _ buffer: CVPixelBuffer) -> Double {
        let size = CGSize(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
        let view = Double(device?.activeFormat.videoFieldOfView ?? 73) * .pi / 180
        let focal = Double(max(size.width, size.height)) / 2 / tan(view / 2)
        func mid(_ r: VNFaceLandmarkRegion2D?) -> CGPoint? {
            guard let p = r?.pointsInImage(imageSize: size), p.count > 3 else { return nil }
            return CGPoint(x: p.reduce(0) { $0 + $1.x } / CGFloat(p.count), y: p.reduce(0) { $0 + $1.y } / CGFloat(p.count))
        }
        if let a = mid(m?.leftEye), let b = mid(m?.rightEye), hypot(a.x - b.x, a.y - b.y) > 10 {
            return Perspective.distance(eyes: Double(hypot(a.x - b.x, a.y - b.y)), focal: focal)
        }
        // Der Gesichtsrahmen ist ungefähr 2,6 Augenabstände hoch
        return Perspective.distance(eyes: Double(box.height * size.height) / 2.6, focal: focal)
    }

    private func checkSide(_ buffer: CVPixelBuffer) -> Hint {
        let r = VNDetectHumanBodyPoseRequest(), face = VNDetectFaceRectanglesRequest()
        try? VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:]).perform([r, face])
        let yaw = abs(face.results?.max(by: { $0.boundingBox.height < $1.boundingBox.height })?.yaw?.doubleValue ?? 0) * 180 / .pi
        guard let o = r.results?.first, let p = try? o.recognizedPoints(.all) else {
            // Ohne Körpererkennung hilft wenigstens der Drehwinkel des Gesichts
            if yaw >= 70 { tone.locked(); return .hold }
            if yaw > 12 { tone.far(yaw / 85); return .turn }
            tone.quiet()
            return .noFace
        }
        func at(_ n: VNHumanBodyPoseObservation.JointName) -> VNRecognizedPoint? {
            guard let q = p[n], q.confidence > 0.3 else { return nil }
            return q
        }
        let near = angle == .left ? at(.leftEar) : at(.rightEar)
        let farEye = angle == .left ? at(.rightEye) : at(.leftEye)
        let nearEye = angle == .left ? at(.leftEye) : at(.rightEye)
        guard let nose = at(.nose), let ear = near else { tone.far(yaw / 85); return yaw >= 70 ? .hold : .turn }
        let w = abs(nose.location.x - ear.location.x)
        // Je weiter gedreht, desto weiter liegen Nase und Ohr auseinander und desto näher rückt das hintere Auge an die Nase
        var turned = 1.0
        if let e = farEye { turned = max(0, 1 - Double(abs(e.location.x - nose.location.x)) / Double(max(0.01, w)) * 2) }
        if turned < 0.82 || w < 0.05 { tone.far(turned); return .turn }
        if let e = nearEye, abs(e.location.y - ear.location.y) > w * 0.55 { tone.far(0.8); return .level }
        let c = CGPoint(x: nose.location.x, y: nose.location.y)
        defer { lastCenter = c }
        if let l = lastCenter, hypot(l.x - c.x, l.y - c.y) > 0.02 { steadySince = nil }
        tone.locked()
        return .hold
    }

    /// Helligkeit im Gesicht und wie schief sie verteilt ist
    private func light(_ buffer: CVPixelBuffer, _ box: CGRect) -> (mean: Double, tilt: Double)? {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else { return nil }
        let w = CVPixelBufferGetWidthOfPlane(buffer, 0), h = CVPixelBufferGetHeightOfPlane(buffer, 0), row = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        let p = base.assumingMemoryBound(to: UInt8.self)
        let x0 = max(0, Int(box.minX * CGFloat(w))), x1 = min(w - 1, Int(box.maxX * CGFloat(w)))
        let y0 = max(0, Int((1 - box.maxY) * CGFloat(h))), y1 = min(h - 1, Int((1 - box.minY) * CGFloat(h)))
        guard x1 - x0 > 20, y1 - y0 > 20 else { return nil }
        var left = 0.0, right = 0.0, nl = 0.0, nr = 0.0
        let mid = (x0 + x1) / 2
        for y in stride(from: y0, to: y1, by: 8) {
            for x in stride(from: x0, to: x1, by: 8) {
                let v = Double(p[y * row + x])
                if x < mid { left += v; nl += 1 } else { right += v; nr += 1 }
            }
        }
        let a = left / max(1, nl), b = right / max(1, nr), m = (a + b) / 2
        return (m, abs(a - b) / max(1, m))
    }

    // MARK: Auslösen

    /// Auch von Hand möglich, falls die Automatik nicht will
    func shoot() {
        frames.async {
            guard !self.busy, self.session.isRunning else { return }
            self.busy = true
            let s = AVCapturePhotoSettings()
            s.photoQualityPrioritization = .quality
            s.flashMode = .off
            s.isDepthDataDeliveryEnabled = self.photo.isDepthDataDeliveryEnabled
            s.isPortraitEffectsMatteDeliveryEnabled = self.photo.isPortraitEffectsMatteDeliveryEnabled
            s.embedsDepthDataInPhoto = false
            s.embedsPortraitEffectsMatteInPhoto = false
            s.embedsSemanticSegmentationMattesInPhoto = false
            s.enabledSemanticSegmentationMatteTypes = self.photo.enabledSemanticSegmentationMatteTypes
            self.photo.capturePhoto(with: s, delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let d = photo.fileDataRepresentation(), let image = Img.upright(d, maxSide: 4032) else {
            frames.async { self.busy = false; self.steadySince = nil }
            return
        }
        var hair: CGImage?
        if let m = photo.semanticSegmentationMatte(for: .hair) {
            let raw = (photo.metadata[kCGImagePropertyOrientation as String] as? NSNumber)?.uint32Value ?? 1
            hair = Img.cg(m.applyingExifOrientation(CGImagePropertyOrientation(rawValue: raw) ?? .up).mattingImage)
        }
        tone.done()
        let shot = Shot(image: image, hair: hair, lens: Img.lens(d))
        DispatchQueue.main.async {
            self.hold = 1
            self.hint = .saving
            self.onPhoto?(shot)
        }
    }
}

/// Misst Schultern, Brust und Arme. Speichert kein Bild, nur Zentimeter und Umriss.
@Observable
final class BodyCamera: CameraCore, @unchecked Sendable {
    enum Step: Equatable { case front, side, done }
    enum Hint: Equatable {
        case starting, denied, nobody, back, closer, feet, arms, turn, still(Int), measuring

        var text: String {
            switch self {
            case .starting: return "Kamera startet"
            case .denied: return "Ohne Kamera geht es nicht. Erlaub sie in den Einstellungen."
            case .nobody: return "Stell dich ganz ins Bild"
            case .back: return "Noch einen Schritt zurück"
            case .closer: return "Einen Schritt näher"
            case .feet: return "Man muss Kopf und Füße sehen"
            case .arms: return "Arme ein Stück vom Körper weg"
            case .turn: return "Dreh dich zur Seite, Arme locker hängen lassen"
            case let .still(n): return "Stillhalten, \(n)"
            case .measuring: return "Misst"
            }
        }
    }

    private(set) var hint: Hint = .starting
    private(set) var step: Step = .front
    private(set) var points: [CGPoint] = []

    @ObservationIgnored var height = 175.0
    @ObservationIgnored var onDone: ((BodyMetrics, Double, [Double], [Double]) -> Void)?
    @ObservationIgnored private let voice = AVSpeechSynthesizer()
    @ObservationIgnored private var spoken: (text: String, time: Double) = ("", 0)
    @ObservationIgnored private var goodSince: Double?
    @ObservationIgnored private var shots: [BodyAnalyzer.Frame] = []
    @ObservationIgnored private var fronts: [BodyAnalyzer.Frame] = []
    @ObservationIgnored private var stage: Step = .front
    @ObservationIgnored private var restUntil = 0.0

    func begin() async {
        if Demo.isOn { await MainActor.run { hint = .still(2) }; return }
        pace = 0.12
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.duckOthers])
        let ok = await start(photo: false)
        await MainActor.run { hint = ok ? .nobody : .denied }
        if ok { frames.async { self.say("Geh etwa zwei Meter zurück, bis man dich ganz sieht.", at: CACurrentMediaTime(), urgent: true) } }
    }

    func end() {
        voice.stopSpeaking(at: .immediate)
        stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Hinweise lassen einander ausreden. urgent darf unterbrechen.
    private func say(_ t: String, at time: Double, urgent: Bool = false) {
        guard urgent || time - spoken.time > (spoken.text == t ? 6 : 2.6) else { return }
        spoken = (t, time)
        let u = AVSpeechUtterance(string: t)
        u.voice = AVSpeechSynthesisVoice(language: "de-DE")
        DispatchQueue.main.async {
            if self.voice.isSpeaking { self.voice.stopSpeaking(at: .word) }
            self.voice.speak(u)
        }
    }

    private func show(_ h: Hint, _ pts: [CGPoint]? = nil) {
        DispatchQueue.main.async {
            if self.hint != h { self.hint = h }
            if let pts { self.points = pts }
        }
    }

    override func look(_ buffer: CVPixelBuffer, at time: Double) {
        guard stage != .done, time >= restUntil else { return }
        let r = VNDetectHumanBodyPoseRequest()
        try? VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:]).perform([r])
        guard let o = r.results?.first else { goodSince = nil; show(.nobody, []); return }
        let w = Double(CVPixelBufferGetWidth(buffer)), h = Double(CVPixelBufferGetHeight(buffer))
        let j = BodyAnalyzer.joints(o, width: 1, height: 1)
        let seen = [j.eyes, j.shoulderL, j.shoulderR, j.elbowL, j.elbowR, j.hipL, j.hipR, j.ankleL, j.ankleR].compactMap { $0 }
        let dots = seen.map { CGPoint(x: $0.x, y: $0.y) }

        guard let eye = j.eyes, let ankle = j.ankles, let sl = j.shoulders else {
            goodSince = nil
            show(.feet, dots); say("Ich sehe dich nicht ganz. Geh noch ein Stück zurück.", at: time)
            return
        }
        let tall = ankle.y - eye.y
        if tall > 0.88 || ankle.y > 0.97 || eye.y < 0.05 {
            goodSince = nil
            show(.back, dots); say("Noch einen Schritt zurück.", at: time)
            return
        }
        if tall < 0.34 {
            goodSince = nil
            show(.closer, dots); say("Komm einen Schritt näher.", at: time)
            return
        }
        let wide = abs((j.shoulderL?.x ?? sl.x) - (j.shoulderR?.x ?? sl.x)) * w / (tall * h)
        if stage == .front {
            if wide < 0.15 { goodSince = nil; show(.nobody, dots); say("Schau gerade in die Kamera.", at: time); return }
            let lean = [(j.shoulderL, j.elbowL), (j.shoulderR, j.elbowR)].compactMap { a, b -> Double? in
                guard let a, let b, b.y > a.y else { return nil }
                return abs(b.x - a.x) * w / ((b.y - a.y) * h)
            }
            if lean.count < 2 || lean.min()! < 0.20 { goodSince = nil; show(.arms, dots); say("Nimm die Arme ein Stück vom Körper weg.", at: time); return }
        } else if wide > 0.09 {
            goodSince = nil
            show(.turn, dots); say("Jetzt dreh dich zur Seite.", at: time)
            return
        }

        let since = goodSince ?? time
        if goodSince == nil { say("Stillhalten.", at: time, urgent: true) }
        goodSince = since
        let t = time - since
        if t < 2 { show(.still(2 - Int(t)), dots); return }
        show(.measuring, dots)
        if let f = BodyAnalyzer.measure(buffer, height: height, side: stage == .side) { shots.append(f) }
        if shots.count >= 7 { advance(time) }
    }

    private func advance(_ time: Double) {
        if stage == .front {
            guard BodyMeasure.combine(shots.compactMap(\.metrics)) != nil else {
                shots = []; goodSince = nil
                say("Das hat nicht geklappt. Bleib nochmal kurz so stehen.", at: time, urgent: true)
                return
            }
            fronts = shots; shots = []; goodSince = nil; stage = .side; restUntil = time + 3
            DispatchQueue.main.async { self.step = .side; self.hint = .turn }
            say("Super. Jetzt dreh dich zur Seite und lass die Arme locker hängen.", at: time, urgent: true)
            return
        }
        stage = .done
        guard let (front, spread) = BodyMeasure.combine(fronts.compactMap(\.metrics)) else { return }
        var m = front
        m.chestDepth = HealthBaseline.median(shots.compactMap(\.depth))
        let a = fronts[fronts.count / 2].outline, b = shots[shots.count / 2].outline
        say("Fertig.", at: time, urgent: true)
        DispatchQueue.main.async { self.step = .done; self.onDone?(m, spread, a, b) }
    }
}

/// Töne für das Seitenprofil: schneller heißt näher dran, durchgehend heißt stillhalten
final class ToneGuide {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var on = false
    private var last = 0.0
    private lazy var format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private lazy var tick = beep(760, 0.05)
    private lazy var lock = beep(1140, 0.14)
    private lazy var end = beep(1520, 0.35)

    private func beep(_ hz: Double, _ seconds: Double) -> AVAudioPCMBuffer {
        let n = AVAudioFrameCount(44_100 * seconds)
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: n)!
        b.frameLength = n
        let p = b.floatChannelData![0]
        for i in 0..<Int(n) {
            let t = Double(i) / 44_100, fade = min(1, min(t, seconds - t) / 0.008)
            p[i] = Float(sin(2 * .pi * hz * t) * 0.35 * fade)
        }
        return b
    }

    private func wake() {
        guard !on else { return }
        // Spielt auch bei stummgeschaltetem iPhone, sonst hörst du mit weggedrehtem Kopf nichts
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        guard (try? engine.start()) != nil else { return }
        player.play()
        on = true
    }

    private func play(_ b: AVAudioPCMBuffer, every gap: Double) {
        wake()
        let now = CACurrentMediaTime()
        guard on, now - last >= gap else { return }
        last = now
        player.scheduleBuffer(b, at: nil, options: [.interrupts])
    }

    func far(_ near: Double) { play(tick, every: 0.75 - 0.6 * min(1, max(0, near))) }
    func locked() { play(lock, every: 0.15) }
    func done() { last = 0; play(end, every: 0) }
    func quiet() { if on { player.stop(); player.play() } }
    func stop() {
        guard on else { return }
        player.stop(); engine.stop(); on = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
