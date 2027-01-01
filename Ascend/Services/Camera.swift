import AVFoundation
import CoreGraphics
import Observation
import SwiftUI
import UIKit
import Vision

/// Gemeinsamer Unterbau: eine Kamera, die laufend Bilder zur Prüfung liefert.
/// Alles, was die Kamera umstellt, läuft nacheinander auf work. Geprüft wird auf frames, angezeigt auf dem Hauptthread.
class CameraCore: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    /// Warum gerade kein Bild kommt
    enum Trouble { case denied, broken, taken, hot }

    /// Rückkamera statt der Selfie-Kamera
    let back: Bool
    /// Hinten zweimal heran. Fürs Gesicht ja, für den ganzen Oberkörper nicht.
    var twice: Bool { true }
    let session = AVCaptureSession()
    let video = AVCaptureVideoDataOutput()
    let photo = AVCapturePhotoOutput()
    /// Eine Schlange für alle Kameras. So ist die alte immer ganz aus, bevor die nächste angeht, auch wenn du schnell zu- und wieder aufmachst.
    private static let line = DispatchQueue(label: "ascend.camera", qos: .userInitiated)
    let work = CameraCore.line
    let frames = DispatchQueue(label: "ascend.frames", qos: .userInitiated)
    private(set) var device: AVCaptureDevice?
    /// Sekunden zwischen zwei Prüfungen
    var pace = 0.09

    private let lock = NSLock()
    private var shut = false
    /// Zu, und zwar endgültig. Gilt sofort überall, nicht erst, wenn work so weit ist.
    var over: Bool { lock.withLock { shut } }

    // Nur auf work
    private var ready = false
    private var restarts = 0
    /// Vierteldrehungen, die in dieser Aufnahme dazugekommen sind
    private var turned = 0
    private var watchers: [NSObjectProtocol] = []
    // Nur auf frames
    private var lastFrame = 0.0
    private var seen = false

    init(back: Bool = false) {
        self.back = back
        super.init()
    }

    deinit { watchers.forEach { NotificationCenter.default.removeObserver($0) } }

    /// Gibt zurück, was nicht geklappt hat. nil heißt: Die Kamera läuft.
    func start(photo wantsPhoto: Bool) async -> Trouble? {
        let allowed = await AVCaptureDevice.requestAccess(for: .video)
        guard allowed else { return .denied }
        return await withCheckedContinuation { (done: CheckedContinuation<Trouble?, Never>) in
            work.async {
                // Schon wieder zugemacht, bevor die Kamera an war: Dann bleibt sie aus
                guard !self.over else { done.resume(returning: nil); return }
                if !self.ready {
                    self.ready = self.configure(wantsPhoto)
                    if self.ready, self.back, self.twice { self.magnify() }
                }
                guard self.ready else { done.resume(returning: Trouble.broken); return }
                self.watch()
                self.run()
                self.check(last: false)
                done.resume(returning: nil)
            }
        }
    }

    /// Läuft auf work. Direkt vor dem Anschalten nochmal nachsehen: Ist die Ansicht schon weg, hängt iOS vielleicht gerade die Vorschau ab,
    /// und startRunning mitten in so einem Umbau lässt die App abstürzen.
    private func run() {
        guard !over, !session.isRunning else { return }
        session.startRunning()
    }

    /// Endgültig aus. Danach geht diese Kamera nicht mehr an, auch nicht von selbst nach einem Anruf.
    func stop() {
        lock.withLock { shut = true }
        work.async { self.session.stopRunning() }
    }

    /// Zweimal heran wie in der Kamera-App. Beim iPhone 15 ist das der scharfe Ausschnitt aus der Mitte des großen Sensors.
    /// Erst nach dem Einrichten, denn mit einem neuen Bildformat springt die Vergrößerung wieder auf 1.
    private func magnify() {
        guard let d = device, d.maxAvailableVideoZoomFactor >= 2, (try? d.lockForConfiguration()) != nil else { return }
        d.videoZoomFactor = 2
        d.unlockForConfiguration()
    }

    private func configure(_ wantsPhoto: Bool) -> Bool {
        let selfie = AVCaptureDevice.default(.builtInTrueDepthCamera, for: .video, position: .front) ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        let lens = back ? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) : selfie
        guard let d = lens, let input = try? AVCaptureDeviceInput(device: d) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        // Reste von einem missglückten Versuch
        for i in session.inputs { session.removeInput(i) }
        for o in session.outputs { session.removeOutput(o) }
        let size: AVCaptureSession.Preset = wantsPhoto ? .photo : .hd1920x1080
        if session.canSetSessionPreset(size) { session.sessionPreset = size }
        guard session.canAddInput(input) else { return false }
        session.addInput(input)
        device = d

        video.alwaysDiscardsLateVideoFrames = true
        video.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        video.setSampleBufferDelegate(self, queue: frames)
        guard session.canAddOutput(video) else { return false }
        session.addOutput(video)
        if let c = video.connection(with: .video) {
            plain(c)
            // Bis zum iPhone 16 steht hier 0, und mit 90 Grad steht das Bild aufrecht.
            // Beim iPhone 17 ist der Sensor anders eingebaut, und iOS dreht die Bilder schon vor.
            // Deshalb zählt die Vierteldrehung ab dem, was eingestellt ist, und nicht ab null. Hinten sind es auf jedem iPhone 90 Grad.
            turn(c, to: back ? 90 : c.videoRotationAngle + CGFloat(Self.quarter))
        }

        if wantsPhoto {
            guard session.canAddOutput(photo) else { return false }
            session.addOutput(photo)
            // Beim Foto gleicht iOS den Einbau selbst aus, da sind es auf jedem iPhone 90 Grad
            if let c = photo.connection(with: .video) { plain(c); turn(c, to: 90) }
            photo.maxPhotoQualityPrioritization = .quality
            if photo.isDepthDataDeliverySupported { photo.isDepthDataDeliveryEnabled = true }
            if photo.isPortraitEffectsMatteDeliverySupported { photo.isPortraitEffectsMatteDeliveryEnabled = true }
            let mattes = photo.availableSemanticSegmentationMatteTypes.filter { $0 == .hair }
            if !mattes.isEmpty { photo.enabledSemanticSegmentationMatteTypes = mattes }
        }
        return true
    }

    private func turn(_ c: AVCaptureConnection, to angle: CGFloat) {
        let a = angle.truncatingRemainder(dividingBy: 360)
        if c.isVideoRotationAngleSupported(a) { c.videoRotationAngle = a }
    }

    /// Nicht gespiegelt, so wie andere dich sehen
    private func plain(_ c: AVCaptureConnection) {
        guard c.isVideoMirroringSupported else { return }
        c.automaticallyAdjustsVideoMirroring = false
        c.isVideoMirrored = false
    }

    /// Liegt das Gesicht im Bild auf der Seite, eine Vierteldrehung weiter
    func rotate() {
        work.async {
            guard !self.over, !self.back, let c = self.video.connection(with: .video) else { return }
            self.turned += 1
            self.turn(c, to: c.videoRotationAngle + 90)
        }
    }

    /// Das fertige Foto zeigt, warum gedreht werden musste, denn dort stimmt die Lage auf jedem iPhone.
    /// right: Auch im Foto stand das Gesicht aufrecht. Dann ist der Sensor anders eingebaut als gedacht, und die Drehung gilt ab jetzt
    /// auch für Seitenprofil und Körper-Scan. Sonst war nur das iPhone gekippt, und es geht zurück auf Anfang.
    func settle(_ right: Bool) {
        guard !back else { return }
        work.async {
            let n = self.turned % 4
            self.turned = 0
            guard n > 0 else { return }
            if right {
                Self.quarter = (Self.quarter + Double(n) * 90).truncatingRemainder(dividingBy: 360)
            } else if let c = self.video.connection(with: .video) {
                self.turn(c, to: c.videoRotationAngle + CGFloat(4 - n) * 90)
            }
        }
    }

    private static var quarter: Double {
        get { UserDefaults.standard.object(forKey: "camera.quarter") as? Double ?? 90 }
        set { UserDefaults.standard.set(newValue, forKey: "camera.quarter") }
    }

    /// Brennweite in Bildpunkten, aus dem Blickwinkel der Kamera. Breite und Höhe vom aufrechten Bild.
    func focal(_ width: Double, _ height: Double) -> Double {
        let near = Double(device?.videoZoomFactor ?? 1)
        guard let f = device?.activeFormat, f.videoFieldOfView > 20 else { return (back ? 0.75 : 0.68) * max(width, height) * near }
        let d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
        // Der Blickwinkel gilt für die Breite des Sensors, und das ist meistens die lange Seite
        let side = d.width >= d.height ? max(width, height) : min(width, height)
        return side / 2 / tan(Double(f.videoFieldOfView) * .pi / 360) * near
    }

    // MARK: Störungen

    private func watch() {
        guard watchers.isEmpty else { return }
        let c = NotificationCenter.default
        watchers = [
            c.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: session, queue: nil) { [weak self] n in
                let raw = (n.userInfo?[AVCaptureSessionInterruptionReasonKey] as? NSNumber)?.intValue ?? 0
                let why = AVCaptureSession.InterruptionReason(rawValue: raw)
                // Nur im Hintergrund: Machst du die App wieder auf, geht es von selbst weiter
                if why == .videoDeviceNotAvailableInBackground { return }
                self?.tell(why == .videoDeviceNotAvailableDueToSystemPressure ? .hot : .taken)
            },
            c.addObserver(forName: AVCaptureSession.interruptionEndedNotification, object: session, queue: nil) { [weak self] _ in self?.revive(after: 0.3, failed: false) },
            c.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: nil) { [weak self] _ in self?.revive(after: 0.5, failed: true) },
        ]
    }

    /// Nach einer Störung wieder anschalten. Nach dem vierten Fehler ist Schluss.
    private func revive(after wait: Double, failed: Bool) {
        work.asyncAfter(deadline: .now() + wait) { [weak self] in
            guard let self, !self.over else { return }
            if failed { self.restarts += 1 }
            guard self.restarts <= 4 else { self.tell(.broken); return }
            if !self.session.isInterrupted { self.run() }
        }
    }

    /// Kommt nach dem Start kein Bild, einmal aus- und wieder anschalten. Hilft das nicht, sag Bescheid.
    private func check(last: Bool) {
        frames.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self, !self.seen else { return }
            self.work.async {
                guard !self.over, !self.session.isInterrupted else { return }
                if last { self.tell(.broken); return }
                self.session.stopRunning()
                self.run()
                self.check(last: true)
            }
        }
    }

    private func tell(_ t: Trouble) { DispatchQueue.main.async { self.trouble(t) } }

    /// Kommt auf dem Hauptthread an, wenn die Kamera gerade nicht kann
    func trouble(_ t: Trouble) {}

    // MARK: Bilder

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CACurrentMediaTime()
        guard now - lastFrame >= pace, let b = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastFrame = now
        seen = true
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

    func updateUIView(_ v: Layer, context: Context) {
        if v.preview.session !== session { v.preview.session = session }
    }
}

/// Führt dich zum immer gleichen Gesichtsfoto und löst selbst aus.
@Observable
final class FaceCamera: CameraCore, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    enum Hint: Equatable {
        case starting, denied, broken, taken, hot, noFace, closer, farther, center, straight, level, dark, bright, uneven, turn, hold, saving
        /// Mit der Rückkamera kommt dasselbe auch als Stimme
        case call(Rear.Call)

        /// Bei diesen kommt gerade kein Bild von der Kamera
        var stuck: Bool { [.starting, .denied, .broken, .taken, .hot].contains(self) }

        /// near: Von ganz nah gelten andere Abstände. back: Rückkamera, dann siehst du den Bildschirm nur am Anfang.
        func text(_ a: Angle, near: Bool = false, back: Bool = false) -> String {
            switch self {
            case .noFace where back: return "Dreh das iPhone um und halt es mit gestrecktem Arm.\nEine Stimme sagt dir, wohin."
            case let .call(c): return c.text
            case .closer where near: return "Jetzt nah ran"
            case .farther where near: return "Etwas weiter weg"
            case .dark where near: return "Mehr Licht, dreh dich zum Fenster"
            case .starting: return "Kamera startet"
            case .denied: return "Ohne Kamera geht es nicht. Erlaub sie in den Einstellungen."
            case .broken: return "Von der Kamera kommt kein Bild. Schließ das hier und öffne es nochmal."
            case .taken: return "Gerade benutzt etwas anderes die Kamera. Beende den Anruf oder die andere App, dann geht es weiter."
            case .hot: return "Dein iPhone ist zu warm. Leg es kurz weg, dann geht es weiter."
            case .noFace: return a == .front ? "Schau in die Kamera" : "Dreh den Kopf langsam zur Seite"
            case .closer: return "Etwas näher"
            case .farther: return "Weiter weg, streck den Arm aus"
            case .center: return "Gesicht in die Mitte"
            case .straight: return "Schau gerade in die Kamera"
            case .level: return "Halt den Kopf gerade"
            case .dark: return "Zu dunkel. Geh ans Fenster oder unter eine Lampe."
            case .bright: return "Zu hell. Dreh dich etwas vom Licht weg."
            case .uneven: return "Licht nur von einer Seite. Dreh dich zum Fenster."
            case .turn: return a == .left ? "Dreh den Kopf nach rechts, bis der Ton kommt" : "Dreh den Kopf nach links, bis der Ton kommt"
            case .hold: return "Stillhalten"
            case .saving: return "Passt, einen Moment"
            }
        }
    }

    private(set) var hint: Hint = .starting
    /// 0…1, bis automatisch ausgelöst wird
    private(set) var hold = 0.0
    /// Die Automatik will schon länger nicht, also auf den Auslöser hinweisen
    private(set) var nudge = false
    /// So stark ist die Vorschau vergrößert. Dadurch füllst du das Oval erst mit ausgestrecktem Arm, und die Nase wirkt nicht zu groß.
    private(set) var zoom = 1.6
    /// Dasselbe für das Foto von ganz nah: So füllt dein Gesicht das Oval aus gut 30 cm
    private(set) var closeZoom = 1.17

    struct Shot {
        var image: CGImage
        var hair: CGImage?
        /// Für diesen Blickwinkel wurde ausgelöst
        var angle: Angle
        /// Stand das Gesicht direkt davor im Kamerabild aufrecht? nil heißt: Es war keins von vorne zu sehen.
        var upright: Bool?
        /// Von ganz nah, für die Haut
        var near = false
    }

    /// Erlaubter Abstand in cm
    private static let reach = 42.0...70.0

    /// Hauptthread
    @ObservationIgnored var onPhoto: ((Shot) -> Void)?
    /// Sagt mit der Rückkamera, wohin das iPhone soll
    @ObservationIgnored var voice: Voice?
    @ObservationIgnored private let tone = ToneGuide()
    // Ab hier nur auf frames
    @ObservationIgnored private var mode: Angle = .front
    /// Gerade ist das Foto von ganz nah dran
    @ObservationIgnored private var close = false
    /// Seit wann dafür das Licht fehlt
    @ObservationIgnored private var dimSince: Double?
    @ObservationIgnored private var speaker = Rear.Speaker()
    @ObservationIgnored private var steadySince: Double?
    @ObservationIgnored private var lastCenter: CGPoint?
    /// Nummer des Fotos, das gerade unterwegs ist. Es ist immer nur eins.
    @ObservationIgnored private var waiting: Int64?
    @ObservationIgnored private var upright: Bool?
    @ObservationIgnored private var shotAt = 0.0
    @ObservationIgnored private var paused = false
    @ObservationIgnored private var openedAt: Double?
    @ObservationIgnored private var farSince: Double?
    @ObservationIgnored private var sideways = 0

    func begin() async {
        if Demo.isOn { await MainActor.run { hint = back ? .noFace : .hold; hold = back ? 0 : 0.62 }; return }
        let t = await start(photo: true)
        await MainActor.run {
            if let t { trouble(t); return }
            // Kameras mit breiterem Blick zeigen dein Gesicht kleiner, das gleicht die Vorschau aus
            let wide = 0.676 / focal(0.75, 1)
            // Hinten holt schon die Kamera heran
            zoom = back ? 1 : min(2.4, max(1.15, 1.6 * wide))
            closeZoom = min(1.8, max(0.95, 1.17 * wide))
            if hint == .starting { hint = .noFace }
        }
        // Vor dem Start gab es noch keine Kamera zum Einstellen
        frames.async { self.focus(self.close) }
    }

    func end() {
        onPhoto = nil
        // Hinten spricht vielleicht noch die Stimme, dann bleibt der Ton an
        tone.stop(release: !back)
        stop()
    }

    /// Diesen Blickwinkel als Nächstes, oder denselben nochmal von vorn. near: von ganz nah, für die Haut
    func aim(_ a: Angle, near: Bool = false) {
        hold = 0
        nudge = false
        if !hint.stuck { hint = .noFace }
        frames.async {
            self.mode = a
            self.close = near
            self.steadySince = nil; self.lastCenter = nil; self.upright = nil
            self.openedAt = nil; self.farSince = nil; self.dimSince = nil; self.sideways = 0
        }
        focus(near)
        tone.quiet()
    }

    /// Fortlaufend auf die Mitte scharfstellen und belichten, denn da ist dein Gesicht. Die Frontkamera kann das ab dem iPhone 14, und dort zählt es nur von ganz nah.
    private func focus(_ near: Bool) {
        guard near || back else { return }
        work.async {
            guard !self.over, let d = self.device, (try? d.lockForConfiguration()) != nil else { return }
            defer { d.unlockForConfiguration() }
            let mid = CGPoint(x: 0.5, y: 0.5)
            if d.isFocusPointOfInterestSupported { d.focusPointOfInterest = mid }
            if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
            if d.isExposurePointOfInterestSupported { d.exposurePointOfInterest = mid }
            if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
        }
    }

    func pause(_ on: Bool) {
        frames.async { self.paused = on; self.steadySince = nil }
        if on { tone.quiet() }
    }

    override func trouble(_ t: Trouble) {
        hold = 0
        switch t {
        case .denied: hint = .denied
        case .broken: hint = .broken
        case .taken: hint = .taken
        case .hot: hint = .hot
        }
        tone.quiet()
    }

    private func show(_ h: Hint, _ progress: Double = 0) {
        DispatchQueue.main.async {
            if self.hint != h { self.hint = h }
            if self.hold != progress { self.hold = progress }
        }
    }

    override func look(_ buffer: CVPixelBuffer, at time: Double) {
        guard !paused else { return }
        if waiting != nil {
            // Kommt auf ein Foto nie eine Antwort, geht es einfach weiter
            if time - shotAt > 8 { waiting = nil; steadySince = nil }
            return
        }
        let opened = openedAt ?? time
        openedAt = opened
        if time - opened > 14 { DispatchQueue.main.async { if !self.nudge { self.nudge = true } } }

        let verdict = mode == .front ? checkFront(buffer, time) : checkSide(buffer)
        if back {
            speak(verdict, time)
            // Solange du das iPhone noch umdrehst, läuft keine Zeit
            if verdict == .noFace { openedAt = nil }
        }
        guard verdict == .hold else {
            steadySince = nil
            show(verdict)
            return
        }
        // Solange die Kamera noch scharfstellt, zählt es nicht. Hört sie damit nicht auf, geht es trotzdem weiter.
        if close || back, device?.isAdjustingFocus == true, time - opened < 10 { steadySince = nil; show(.hold); return }
        let since = steadySince ?? time
        steadySince = since
        let p = min(1, (time - since) / (close ? 1.0 : mode == .front ? 0.9 : 0.7))
        show(.hold, p)
        if p >= 1 { fire() }
    }

    /// Rückkamera: dasselbe wie auf dem Bildschirm, nur gesprochen
    private func speak(_ h: Hint, _ time: Double) {
        let c: Rear.Call
        switch h {
        case let .call(x): c = x
        case .noFace: c = .seek
        case .turn: c = .turn(mode)
        case .level: c = .level
        case .hold: c = .hold
        default: return
        }
        guard speaker.hear(c, at: time) else { return }
        DispatchQueue.main.async { MainActor.assumeIsolated { self.voice?.say(c.text) } }
    }

    private func checkFront(_ buffer: CVPixelBuffer, _ time: Double) -> Hint {
        let r = VNDetectFaceRectanglesRequest(), look = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:])
        try? look.perform([r])
        guard let f = r.results?.max(by: { $0.boundingBox.height < $1.boundingBox.height }) else { lastCenter = nil; upright = nil; return .noFace }
        let deg = 180 / Double.pi
        let roll = (f.roll?.doubleValue ?? 0) * deg
        upright = abs(roll) < 45
        if abs(roll) > 55 {
            // Hinten sitzt der Sensor überall gleich, da hältst du nur das iPhone quer
            guard !back else { return .level }
            // Liegt das Gesicht im Bild auf der Seite, ist der Sensor anders eingebaut als gedacht
            sideways += 1
            if sideways >= 5 { sideways = 0; rotate() }
            return .level
        }
        sideways = 0
        let b = f.boundingBox
        let marks = VNDetectFaceLandmarksRequest()
        marks.inputFaceObservations = [f]
        try? look.perform([marks])
        let far = distance(marks.results?.first?.landmarks, b, buffer)
        if close { return checkNear(buffer, f, far, time) }
        if back { return checkRear(buffer, f, far, time) }
        if far > Self.reach.upperBound { return .closer }
        // Kommst du mit gestrecktem Arm nicht weiter weg, reicht nach ein paar Sekunden auch etwas weniger
        if far < Self.reach.lowerBound {
            let since = farSince ?? time
            farSince = since
            if time - since < 5 || far < 31 { return .farther }
        } else {
            farSince = nil
        }
        if abs(b.midX - 0.5) > 0.07 || abs(b.midY - 0.53) > 0.10 { return .center }
        if abs((f.yaw?.doubleValue ?? 0) * deg) > 7 || abs((f.pitch?.doubleValue ?? 0) * deg) > 14 { return .straight }
        if abs(roll) > 6 { return .level }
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

    private func read(_ buffer: CVPixelBuffer, _ f: VNFaceObservation, _ far: Double) -> CloseUp.Look {
        let b = f.boundingBox, deg = 180 / Double.pi, l = light(buffer, b)
        var look = CloseUp.Look(distance: far, x: Double(b.midX), y: Double(b.midY))
        look.yaw = (f.yaw?.doubleValue ?? 0) * deg
        look.pitch = (f.pitch?.doubleValue ?? 0) * deg
        look.roll = (f.roll?.doubleValue ?? 0) * deg
        look.light = l?.mean
        look.tilt = l?.tilt ?? 0
        return look
    }

    /// Mit der Rückkamera aus Armlänge
    private func checkRear(_ buffer: CVPixelBuffer, _ f: VNFaceObservation, _ far: Double, _ time: Double) -> Hint {
        let w = Double(CVPixelBufferGetWidth(buffer)), h = Double(CVPixelBufferGetHeight(buffer)), lens = focal(w, h)
        let c = CGPoint(x: f.boundingBox.midX, y: f.boundingBox.midY), last = lastCenter
        lastCenter = c
        let call = Rear.check(read(buffer, f, far), wide: w / lens * far, high: h / lens * far, held: steadySince != nil, waited: time - (openedAt ?? time))
        guard call == .hold else { return .call(call) }
        if let o = last, hypot(o.x - c.x, o.y - c.y) > 0.018 { steadySince = nil }
        return .hold
    }

    /// Von ganz nah: näher dran, mehr Licht und noch ruhiger halten
    private func checkNear(_ buffer: CVPixelBuffer, _ f: VNFaceObservation, _ far: Double, _ time: Double) -> Hint {
        let b = f.boundingBox
        var look = read(buffer, f, far)
        if let d = device { look.lux = CloseUp.lux(iso: Double(d.iso), seconds: d.exposureDuration.seconds, aperture: Double(d.lensAperture)) }
        let reach = CloseUp.reach(nearest: device?.minimumFocusDistance ?? -1)
        let c = CGPoint(x: b.midX, y: b.midY), last = lastCenter
        lastCenter = c
        switch CloseUp.check(look, in: reach, held: steadySince != nil, waited: dimSince.map { time - $0 } ?? 0) {
        case .closer: return .closer
        case .farther: return .farther
        case .center: return .center
        case .straight: return .straight
        case .level: return .level
        case .dark:
            dimSince = dimSince ?? time
            return .dark
        case .bright: return .bright
        case .uneven: return .uneven
        case .good:
            if let o = last, hypot(o.x - c.x, o.y - c.y) > 0.014 { steadySince = nil }
            return .hold
        }
    }

    /// Abstand in cm, aus dem Augenabstand im Bild und dem Blickwinkel der Kamera
    private func distance(_ m: VNFaceLandmarks2D?, _ box: CGRect, _ buffer: CVPixelBuffer) -> Double {
        let w = Double(CVPixelBufferGetWidth(buffer)), h = Double(CVPixelBufferGetHeight(buffer))
        let size = CGSize(width: w, height: h), f = focal(w, h)
        func mid(_ r: VNFaceLandmarkRegion2D?) -> CGPoint? {
            guard let p = r?.pointsInImage(imageSize: size), p.count > 3 else { return nil }
            var x = 0.0, y = 0.0
            for q in p { x += Double(q.x); y += Double(q.y) }
            return CGPoint(x: x / Double(p.count), y: y / Double(p.count))
        }
        if let a = mid(m?.leftEye), let b = mid(m?.rightEye), hypot(a.x - b.x, a.y - b.y) > 10 {
            return CloseUp.distance(eyes: Double(hypot(a.x - b.x, a.y - b.y)), focal: f)
        }
        // Der Gesichtsrahmen ist ungefähr 2,6 Augenabstände hoch
        return CloseUp.distance(eyes: Double(box.height) * h / 2.6, focal: f)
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
        let near = mode == .left ? at(.leftEar) : at(.rightEar)
        let farEye = mode == .left ? at(.rightEye) : at(.leftEye)
        let nearEye = mode == .left ? at(.leftEye) : at(.rightEye)
        // Welche Seite man sieht, sagt die Nase: Bei deiner linken zeigt sie im Bild nach links
        if let n = at(.nose), let e = [at(.leftEar), at(.rightEar)].compactMap({ $0 }).max(by: { $0.confidence < $1.confidence }), abs(n.location.x - e.location.x) > 0.05,
           (n.location.x < e.location.x) != (mode == .left) { tone.far(0); return .turn }
        guard let nose = at(.nose), let ear = near else { tone.far(yaw / 85); return yaw >= 70 ? .hold : .turn }
        // Rückkamera: Erst muss dein Kopf überhaupt richtig im Bild sein
        if back, let c = Rear.shift(x: Double(nose.location.x + ear.location.x) / 2, y: Double(nose.location.y + ear.location.y) / 2, slack: (0.12, 0.12)) { tone.quiet(); return .call(c) }
        let w = abs(nose.location.x - ear.location.x)
        // Je weiter gedreht, desto weiter liegen Nase und Ohr auseinander und desto näher rückt das hintere Auge an die Nase
        var turned = 1.0
        if let e = farEye {
            let gap = Double(abs(e.location.x - nose.location.x)), full = Double(max(0.01, w))
            turned = max(0, 1 - 2 * gap / full)
        }
        if turned < 0.82 || w < 0.05 { tone.far(turned); return .turn }
        if back, let c = Rear.profile(gap: Double(w)) { tone.quiet(); return .call(c) }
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
    func shoot() { frames.async { self.fire() } }

    /// Läuft auf frames
    private func fire() {
        guard waiting == nil, !paused else { return }
        let s = AVCapturePhotoSettings()
        waiting = s.uniqueID
        shotAt = CACurrentMediaTime()
        // Bis das Foto da ist, vergeht ein Moment
        show(.hold, 1)
        let extras = !close
        work.async { self.capture(s, extras) }
    }

    /// Läuft auf work, damit die Kamera nicht mittendrin ausgeht. Ohne aktive Verbindung würde die App sonst abstürzen.
    /// extras: Tiefe und Haarmaske dazu. Für die Haut braucht es beides nicht, dann ist das Foto schneller da.
    private func capture(_ s: AVCapturePhotoSettings, _ extras: Bool) {
        guard session.isRunning, !session.isInterrupted, let c = photo.connection(with: .video), c.isEnabled, c.isActive else { free(s.uniqueID); return }
        s.photoQualityPrioritization = .quality
        s.flashMode = .off
        s.isDepthDataDeliveryEnabled = extras && photo.isDepthDataDeliveryEnabled
        s.isPortraitEffectsMatteDeliveryEnabled = extras && photo.isPortraitEffectsMatteDeliveryEnabled
        s.embedsDepthDataInPhoto = false
        s.embedsPortraitEffectsMatteInPhoto = false
        s.embedsSemanticSegmentationMattesInPhoto = false
        s.enabledSemanticSegmentationMatteTypes = extras ? photo.enabledSemanticSegmentationMatteTypes : []
        photo.capturePhoto(with: s, delegate: self)
    }

    /// Aus diesem Foto wird nichts: weiter wie vorher
    private func free(_ id: Int64) {
        frames.async {
            guard self.waiting == id else { return }
            self.waiting = nil
            self.steadySince = nil
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let id = photo.resolvedSettings.uniqueID
        guard error == nil, let d = photo.fileDataRepresentation(), let image = Img.upright(d, maxSide: 4032) else { free(id); return }
        let hair = matte(photo, like: image)
        frames.async {
            // Kommt ein Foto viel zu spät, wartet niemand mehr darauf
            guard self.waiting == id else { return }
            self.waiting = nil
            // Erst wieder schauen, wenn dieses Foto ausgewertet ist
            self.paused = true
            let shot = Shot(image: image, hair: hair, angle: self.mode, upright: self.upright, near: self.close)
            self.tone.done()
            DispatchQueue.main.async {
                self.hold = 1
                self.hint = .saving
                self.onPhoto?(shot)
            }
        }
    }

    /// Haarmaske der Kamera, genauso herum wie das Foto. Liegt sie anders, passt sie nicht dazu.
    private func matte(_ photo: AVCapturePhoto, like image: CGImage) -> CGImage? {
        guard let m = photo.semanticSegmentationMatte(for: .hair) else { return nil }
        let raw = (photo.metadata[kCGImagePropertyOrientation as String] as? NSNumber)?.uint32Value ?? 1
        let way = CGImagePropertyOrientation(rawValue: raw) ?? .up
        guard let h = Img.cg(m.applyingExifOrientation(way).mattingImage) else { return nil }
        return (h.width > h.height) == (image.width > image.height) ? h : nil
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        // Kommt immer als Letztes, bei einem Abbruch manchmal auch als Einziges
        if error != nil { free(resolvedSettings.uniqueID) }
    }
}

/// Spricht kurze Ansagen, wenn du den Bildschirm nicht siehst
@MainActor
final class Voice {
    private var mouth: AVSpeechSynthesizer?

    func say(_ t: String) {
        if mouth == nil {
            // Auch bei stummgeschaltetem iPhone, sonst hörst du nichts. Deine Musik wird dabei nur leiser.
            try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.duckOthers])
            mouth = AVSpeechSynthesizer()
        }
        guard let v = mouth else { return }
        let u = AVSpeechUtterance(string: t)
        u.voice = AVSpeechSynthesisVoice(language: "de-DE")
        if v.isSpeaking { v.stopSpeaking(at: .immediate) }
        v.speak(u)
    }

    /// Der letzte Satz klingt noch aus, danach wird deine Musik wieder laut. now: sofort still
    func close(now: Bool = false) {
        guard let v = mouth else { return }
        mouth = nil
        Task {
            for _ in 0..<30 where v.isSpeaking && !now { try? await Task.sleep(for: .milliseconds(100)) }
            if v.isSpeaking { v.stopSpeaking(at: .immediate) }
            // Das kann kurz dauern, deshalb nicht auf dem Hauptthread
            DispatchQueue.global(qos: .utility).async { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        }
    }
}

/// Der Bildschirm als Lampe fürs Foto von ganz nah: ganz hell, danach genau wie vorher.
@MainActor
final class Lamp {
    private var screen: UIScreen?
    private var before: CGFloat = 0.5
    private var rise: Task<Void, Never>?

    func on() {
        guard screen == nil, !Demo.isOn else { return }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let s = (scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)?.screen else { return }
        screen = s
        before = s.brightness
        // Nicht schlagartig, morgens ist es noch dunkel
        let from = before
        rise = Task {
            for i in 1...14 {
                s.brightness = from + (1 - from) * CGFloat(i) / 14
                try? await Task.sleep(for: .milliseconds(35))
                if Task.isCancelled { return }
            }
        }
    }

    func off() {
        rise?.cancel()
        rise = nil
        screen?.brightness = before
        screen = nil
    }
}

/// Misst Schultern, Brust und Arme. Speichert kein Bild, nur Zentimeter und Umriss.
@Observable
final class BodyCamera: CameraCore, @unchecked Sendable {
    enum Step: Equatable { case front, side, done }
    enum Hint: Equatable {
        case starting, denied, broken, taken, hot, nobody, straight, back, closer, feet, arms, turn, still(Int), measuring, wall

        var text: String {
            switch self {
            case .starting: return "Kamera startet"
            case .denied: return "Ohne Kamera geht es nicht. Erlaub sie in den Einstellungen."
            case .broken: return "Von der Kamera kommt kein Bild. Schließ das hier und öffne es nochmal."
            case .taken: return "Gerade benutzt etwas anderes die Kamera. Beende den Anruf oder die andere App."
            case .hot: return "Dein iPhone ist zu warm. Leg es kurz weg."
            case .nobody: return "Stell dich ganz ins Bild"
            case .straight: return "Schau gerade in die Kamera"
            case .back: return "Noch einen Schritt zurück"
            case .closer: return "Einen Schritt näher"
            case .feet: return "Man muss Kopf und Füße sehen"
            case .arms: return "Arme ein Stück vom Körper weg"
            case .turn: return "Dreh dich zur Seite, Arme locker hängen lassen"
            case .still: return "Stillhalten"
            case .measuring: return "Bleib so, es misst"
            case .wall: return "Mehr Licht, und stell dich vor eine freie Wand"
            }
        }
    }

    private(set) var hint: Hint = .starting
    private(set) var step: Step = .front
    private(set) var points: [CGPoint] = []

    @ObservationIgnored var height = 175.0
    /// Hauptthread
    @ObservationIgnored var onDone: ((BodyMetrics, Double, [Double], [Double]) -> Void)?
    @ObservationIgnored private var voice: AVSpeechSynthesizer?
    @ObservationIgnored private var silent = false
    // Ab hier nur auf frames
    @ObservationIgnored private var spoken: (text: String, time: Double) = ("", 0)
    @ObservationIgnored private var goodSince: Double?
    @ObservationIgnored private var shots: [BodyAnalyzer.Frame] = []
    @ObservationIgnored private var fronts: [BodyAnalyzer.Frame] = []
    @ObservationIgnored private var stage: Step = .front
    @ObservationIgnored private var restUntil = 0.0
    @ObservationIgnored private var lastGood = 0.0

    func begin() async {
        if Demo.isOn { await MainActor.run { hint = .still(2) }; return }
        pace = 0.12
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.duckOthers])
        let t = await start(photo: false)
        await MainActor.run {
            if let t { trouble(t) } else if hint == .starting { hint = .nobody }
        }
        if t == nil { frames.async { self.say("Geh etwa zwei Meter zurück, bis man dich ganz sieht.", at: CACurrentMediaTime(), urgent: true) } }
    }

    func end() {
        silent = true
        onDone = nil
        voice?.stopSpeaking(at: .immediate)
        stop()
        // Das kann kurz dauern, deshalb nicht auf dem Hauptthread
        guard !Demo.isOn else { return }
        work.async { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }

    override func trouble(_ t: Trouble) {
        switch t {
        case .denied: hint = .denied
        case .broken: hint = .broken
        case .taken: hint = .taken
        case .hot: hint = .hot
        }
        points = []
    }

    /// Hinweise lassen einander ausreden. urgent darf unterbrechen.
    private func say(_ t: String, at time: Double, urgent: Bool = false) {
        // So lange dauert der letzte Satz ungefähr
        let talk = 1 + 0.07 * Double(spoken.text.count)
        let gap = spoken.text == t ? 6 : max(2.6, talk)
        guard urgent || time - spoken.time > gap else { return }
        spoken = (t, time)
        DispatchQueue.main.async {
            guard !self.silent else { return }
            let v = self.voice ?? AVSpeechSynthesizer()
            self.voice = v
            let u = AVSpeechUtterance(string: t)
            u.voice = AVSpeechSynthesisVoice(language: "de-DE")
            if v.isSpeaking { v.stopSpeaking(at: .immediate) }
            v.speak(u)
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
        guard let o = r.results?.first else { slip(time); show(.nobody, []); return }
        let w = Double(CVPixelBufferGetWidth(buffer)), h = Double(CVPixelBufferGetHeight(buffer))
        let j = BodyAnalyzer.joints(o, width: 1, height: 1)
        let seen = [j.eyes, j.shoulderL, j.shoulderR, j.elbowL, j.elbowR, j.hipL, j.hipR, j.ankleL, j.ankleR].compactMap { $0 }
        let dots = seen.map { CGPoint(x: $0.x, y: $0.y) }

        guard let eye = j.eyes, let ankle = j.ankles, let sl = j.shoulders else {
            slip(time)
            show(.feet, dots); say("Ich sehe dich nicht ganz. Geh noch ein Stück zurück.", at: time)
            return
        }
        let tall = ankle.y - eye.y
        if tall > 0.88 || ankle.y > 0.97 || eye.y < 0.05 {
            slip(time)
            show(.back, dots); say("Noch einen Schritt zurück.", at: time)
            return
        }
        if tall < 0.34 {
            slip(time)
            show(.closer, dots); say("Komm einen Schritt näher.", at: time)
            return
        }
        let wide = abs((j.shoulderL?.x ?? sl.x) - (j.shoulderR?.x ?? sl.x)) * w / (tall * h)
        if stage == .front {
            if wide < 0.15 { slip(time); show(.straight, dots); say("Schau gerade in die Kamera.", at: time); return }
            let lean = [(j.shoulderL, j.elbowL), (j.shoulderR, j.elbowR)].compactMap { a, b -> Double? in
                guard let a, let b, b.y > a.y else { return nil }
                return abs(b.x - a.x) * w / ((b.y - a.y) * h)
            }
            if lean.count < 2 || (lean.min() ?? 0) < 0.20 { slip(time); show(.arms, dots); say("Nimm die Arme ein Stück vom Körper weg.", at: time); return }
        } else if wide > 0.09 {
            slip(time)
            show(.turn, dots); say("Jetzt dreh dich zur Seite.", at: time)
            return
        }

        lastGood = time
        if goodSince == nil { shots = []; say("Stillhalten.", at: time, urgent: true) }
        let since = goodSince ?? time
        goodSince = since
        let t = time - since
        if t < 2 { show(.still(2 - Int(t)), dots); return }
        show(.measuring, dots)
        if let f = BodyAnalyzer.measure(buffer, height: height, side: stage == .side) { shots.append(f) }
        if shots.count >= 7 { advance(time); return }
        // Erkennt die Kamera deinen Umriss nicht, nicht ewig warten
        if t > 9 { again("Ich erkenne deinen Umriss nicht. Mach mehr Licht an und stell dich vor eine freie Wand.", time) }
    }

    /// Ein einzelnes schlechtes Bild wirft dich nicht gleich raus
    private func slip(_ time: Double) { if time - lastGood > 0.5 { goodSince = nil } }

    /// Diesen Schritt nochmal von vorn, mit einem Tipp und etwas Zeit
    private func again(_ why: String, _ time: Double) {
        shots = []
        goodSince = nil
        restUntil = time + 4
        show(.wall)
        say(why, at: time, urgent: true)
    }

    private func advance(_ time: Double) {
        if stage == .front {
            guard BodyMeasure.combine(shots.compactMap(\.metrics)) != nil else {
                again("Das hat nicht geklappt. Zieh etwas Enges an, mach mehr Licht an und bleib kurz so stehen.", time)
                return
            }
            fronts = shots; shots = []; goodSince = nil; stage = .side; restUntil = time + 3
            DispatchQueue.main.async { self.step = .side; self.hint = .turn }
            say("Super. Jetzt dreh dich zur Seite und lass die Arme locker hängen.", at: time, urgent: true)
            return
        }
        guard let (front, spread) = BodyMeasure.combine(fronts.compactMap(\.metrics)) else { return }
        stage = .done
        var m = front
        m.chestDepth = HealthBaseline.median(shots.compactMap(\.depth))
        let a = fronts[fronts.count / 2].outline, b = shots[shots.count / 2].outline
        say("Fertig.", at: time, urgent: true)
        DispatchQueue.main.async { self.step = .done; self.onDone?(m, spread, a, b) }
    }
}

/// Töne für das Seitenprofil: schneller heißt näher dran, durchgehend heißt stillhalten.
/// Eigene Warteschlange, damit ein Anruf oder neue Kopfhörer nichts durcheinanderbringen. Kommt kein Ton, geht alles andere trotzdem.
final class ToneGuide: @unchecked Sendable {
    private let queue = DispatchQueue(label: "ascend.tone", qos: .userInitiated)
    private var players: [Int: AVAudioPlayer] = [:]
    private var awake = false
    private var closed = false
    private var last = 0.0

    /// Tonhöhe für „Foto ist da“
    private static let finish = 1520

    func far(_ near: Double) { play(760, 0.05, every: 0.75 - 0.6 * min(1, max(0, near))) }
    func locked() { play(1140, 0.14, every: 0.15) }
    func done() { play(Self.finish, 0.35, every: 0) }

    /// Die Führung verstummt, der Ton fürs fertige Foto klingt noch aus
    func quiet() {
        queue.async { for (hz, p) in self.players where hz != Self.finish { p.pause() } }
    }

    /// release: Danach darf andere Musik wieder normal weiterspielen
    func stop(release: Bool = true) {
        queue.async { self.closed = true }
        queue.asyncAfter(deadline: .now() + 0.4) {
            guard self.awake else { return }
            self.players.values.forEach { $0.stop() }
            self.players = [:]
            guard release else { return }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    private func play(_ hz: Int, _ seconds: Double, every gap: Double) {
        queue.async {
            let now = CACurrentMediaTime()
            guard !self.closed, now - self.last >= gap else { return }
            self.last = now
            if !self.awake {
                self.awake = true
                // Spielt auch bei stummgeschaltetem iPhone, sonst hörst du mit weggedrehtem Kopf nichts
                try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
                try? AVAudioSession.sharedInstance().setActive(true)
            }
            guard let p = self.players[hz] ?? (try? AVAudioPlayer(data: Beep.wave(hz, seconds))) else { return }
            self.players[hz] = p
            p.currentTime = 0
            p.play()
        }
    }
}

enum Beep {
    /// Kurzer Sinuston, an den Enden weich, damit nichts knackt
    static func wave(_ hz: Int, _ seconds: Double) -> Data {
        wave(seconds) { t in sin(2 * .pi * Double(hz) * t) * 0.35 * min(1, min(t, seconds - t) / 0.008) }
    }

    /// Beliebiger Klang als WAV: f gibt zu jeder Sekunde einen Wert zwischen −1 und 1
    static func wave(_ seconds: Double, _ f: (Double) -> Double) -> Data {
        let rate = 44_100, n = Int(Double(rate) * seconds)
        var d = Data()
        func put(_ text: String) { d.append(contentsOf: Array(text.utf8)) }
        func put32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }
        func put16(_ v: Int) { withUnsafeBytes(of: Int16(v).littleEndian) { d.append(contentsOf: $0) } }
        put("RIFF"); put32(36 + n * 2); put("WAVE")
        put("fmt "); put32(16); put16(1); put16(1); put32(rate); put32(rate * 2); put16(2); put16(16)
        put("data"); put32(n * 2)
        for i in 0..<n { put16(Int(max(-1, min(1, f(Double(i) / Double(rate)))) * 32_767)) }
        return d
    }
}
