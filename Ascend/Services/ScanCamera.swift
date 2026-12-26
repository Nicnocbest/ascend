import AVFoundation
import CoreMotion
import Observation
import UIKit
import Vision

/// Die Rückkamera zum Scannen: sucht eine Hose oder liest einen Strichcode. Es wird nie ein Bild gespeichert.
/// Es gibt sie nur einmal. So läuft sie vom einen Schritt zum nächsten weiter, statt jedes Mal neu zu starten.
/// Umgestellt wird sie nur auf work, geprüft wird auf frames, und was herauskommt, kommt auf dem Hauptthread an.
final class ScanCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureMetadataOutputObjectsDelegate, @unchecked Sendable {
    static let shared = ScanCamera()

    enum Goal { case pants, code }

    /// Warum gerade nichts zu sehen ist
    enum Trouble { case denied, broken, taken, hot }

    enum News {
        /// Ab jetzt kommen Bilder. torch: Hat sie eine Taschenlampe?
        case live(torch: Bool)
        /// Wie hell das Bild ist (0 bis 255) und wie sehr es nach Hose aussieht. Über 0 heißt Hose, nil: nicht geprüft
        case look(light: Double, score: Double?, at: Double)
        /// Was gerade zu lesen ist, die Nummern von Waren zuerst
        case codes([String], at: Double)
        case torch(Bool)
        case trouble(Trouble)
    }

    /// Hängt von Anfang an fest an der Kamera. Hätte jede Ansicht ihre eigene, baute der Hauptthread mitten im Starten daran herum, und das lässt die App abstürzen.
    let preview: AVCaptureVideoPreviewLayer
    private let session = AVCaptureSession()
    private let work = DispatchQueue(label: "ascend.scan", qos: .userInitiated)
    private let frames = DispatchQueue(label: "ascend.scan.frames", qos: .userInitiated)
    private let video = AVCaptureVideoDataOutput(), codes = AVCaptureMetadataOutput()

    // Wer zuletzt aufgemacht hat, bekommt alles. Seine Nummer gilt sofort überall, nicht erst, wenn work so weit ist.
    private let lock = NSLock()
    private var turn = 0
    @MainActor private var hear: (@MainActor (News) -> Void)?

    // Nur auf work
    private var device: AVCaptureDevice?
    private var ready = false
    private var lit = false
    private var near = false
    private var restarts = 0
    private var watchers: [NSObjectProtocol] = []
    // Nur auf frames
    private var goal: Goal?
    private var mine = 0
    private var fresh = false
    private var lamp = false
    private var last = 0.0
    /// So oft kam aus einem Bild nichts Brauchbares
    private var blank = 0
    /// Breite durch Höhe von dem Feld, in dem das Bild zu sehen ist
    private var shape = 0.75

    /// Höchstens etwa sieben Bilder pro Sekunde
    private static let pace = 0.14
    /// Das Gelernte für die Hose. Fehlt es, wird es wie eine kaputte Kamera behandelt, dann geht es auch ohne weiter.
    private static let model = Bundle.main.url(forResource: "Hose", withExtension: "bin").flatMap { try? Data(contentsOf: $0) }.flatMap(PantsModel.load)

    private override init() {
        preview = AVCaptureVideoPreviewLayer(session: session)
        super.init()
        preview.videoGravity = .resizeAspectFill
    }

    // MARK: Auf und zu

    /// Gibt eine Nummer zurück, die braucht es zum Zumachen
    @MainActor
    func open(_ goal: Goal, _ hear: @escaping @MainActor (News) -> Void) -> Int {
        let n = lock.withLock { turn += 1; return turn }
        self.hear = hear
        Task {
            // Fragt nur beim ersten Mal
            guard await AVCaptureDevice.requestAccess(for: .video) else { tell(.trouble(.denied), n); return }
            work.async { self.run(goal, n) }
        }
        return n
    }

    /// soon: Gleich kommt vielleicht der nächste Schritt, dann bleibt sie noch einen Moment an. Hat inzwischen jemand anders aufgemacht, passiert nichts.
    func close(_ n: Int, soon: Bool = false) {
        let idle: Int? = lock.withLock {
            guard turn == n else { return nil }
            turn += 1
            return turn
        }
        guard let idle else { return }
        work.asyncAfter(deadline: .now() + (soon ? 0.6 : 0)) { if self.holds(idle) { self.halt() } }
    }

    private func holds(_ n: Int) -> Bool { lock.withLock { turn == n } }

    private func tell(_ news: News, _ n: Int? = nil) {
        let n = n ?? lock.withLock { turn }
        DispatchQueue.main.async { MainActor.assumeIsolated { if self.holds(n) { self.hear?(news) } } }
    }

    /// Welcher Ausschnitt zu sehen ist. Nur der wird geprüft.
    func fit(_ ratio: Double) { frames.async { self.shape = ratio } }

    /// Taschenlampe an oder aus. Geht die Kamera aus, geht sie mit aus.
    func light(_ on: Bool) { work.async { self.lit = on; self.glow() } }

    // MARK: Ab hier auf work

    private func run(_ goal: Goal, _ n: Int) {
        // Schon wieder zu, bevor sie an war
        guard holds(n) else { return }
        if !ready { ready = configure() }
        guard ready, let d = device else { tell(.trouble(.broken), n); return }
        watch()
        aim(goal, d)
        restarts = 0
        let torch = d.hasTorch
        frames.async { (self.goal, self.mine, self.lamp, self.fresh, self.last, self.blank) = (goal, n, torch, true, 0, 0) }
        if !session.isRunning { session.startRunning() }
        if lit { glow() }
        check(n, last: false)
    }

    private func halt() {
        frames.async { self.goal = nil }
        lit = false
        if session.isRunning { session.stopRunning() }
    }

    private func configure() -> Bool {
        guard let d = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back), let input = try? AVCaptureDeviceInput(device: d) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        // Reste von einem missglückten Versuch
        for i in session.inputs { session.removeInput(i) }
        for o in session.outputs { session.removeOutput(o) }
        // Der Wecker klingelt dabei weiter, also Finger weg vom Ton
        session.automaticallyConfiguresApplicationAudioSession = false
        guard session.canAddInput(input) else { return false }
        session.addInput(input)
        video.alwaysDiscardsLateVideoFrames = true
        video.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        video.setSampleBufferDelegate(self, queue: frames)
        guard session.canAddOutput(video) else { return false }
        session.addOutput(video)
        guard session.canAddOutput(codes) else { return false }
        session.addOutput(codes)
        codes.setMetadataObjectsDelegate(self, queue: frames)
        device = d
        return true
    }

    /// Nummern von Waren gibt es auf jeder Packung nur eine, die anderen Codes führen oft nur auf eine Webseite
    private static let kinds: [(AVMetadataObject.ObjectType, Int)] = [(.ean13, 0), (.ean8, 0), (.upce, 0), (.itf14, 1), (.code128, 1), (.code39, 1), (.dataMatrix, 2), (.qr, 2)]

    /// Stellt sie auf Hose oder Strichcode ein
    private func aim(_ goal: Goal, _ d: AVCaptureDevice) {
        near = goal == .code
        // Für die Hose das ganze Bild vom Sensor, dann muss man nicht so weit weg. Für die Striche das schärfere Video.
        let size: AVCaptureSession.Preset = near ? .hd1920x1080 : .photo
        session.beginConfiguration()
        if session.sessionPreset != size, session.canSetSessionPreset(size) { session.sessionPreset = size }
        let can = codes.availableMetadataObjectTypes
        codes.metadataObjectTypes = near ? Self.kinds.map { $0.0 }.filter(can.contains) : []
        // Hinten sind es auf jedem iPhone 90 Grad, damit das Bild aufrecht steht
        if let c = video.connection(with: .video), c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
        session.commitConfiguration()

        // Erst danach, denn mit einem neuen Bildformat springt die Vergrößerung zurück auf 1
        guard (try? d.lockForConfiguration()) != nil else { return }
        defer { d.unlockForConfiguration() }
        let s = CMVideoFormatDescriptionGetDimensions(d.activeFormat.formatDescription), wide = Double(max(s.width, s.height, 1))
        let zoom = BarCode.zoom(nearest: d.minimumFocusDistance, field: Double(d.activeFormat.videoFieldOfView), ratio: Double(min(s.width, s.height)) / wide, most: Double(d.maxAvailableVideoZoomFactor))
        d.videoZoomFactor = near ? CGFloat(zoom) : 1
        let mid = CGPoint(x: 0.5, y: 0.5)
        if d.isAutoFocusRangeRestrictionSupported { d.autoFocusRangeRestriction = near ? .near : .none }
        if d.isFocusPointOfInterestSupported { d.focusPointOfInterest = mid }
        if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
        if d.isExposurePointOfInterestSupported { d.exposurePointOfInterest = mid }
        if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
    }

    private func glow() {
        guard let d = device, d.hasTorch else { return }
        if session.isRunning, d.isTorchAvailable, (try? d.lockForConfiguration()) != nil {
            // Nah dran schwächer, sonst spiegelt die Flasche
            if lit { try? d.setTorchModeOn(level: near ? 0.3 : 0.8) } else { d.torchMode = .off }
            d.unlockForConfiguration()
        }
        // Ist das iPhone zu warm, bleibt sie aus. Der Knopf zeigt, was wirklich ist.
        lit = d.torchMode == .on
        tell(.torch(lit))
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
                self?.tell(.trouble(why == .videoDeviceNotAvailableDueToSystemPressure ? .hot : .taken))
            },
            c.addObserver(forName: AVCaptureSession.interruptionEndedNotification, object: session, queue: nil) { [weak self] _ in self?.revive(after: 0.3, failed: false) },
            c.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: nil) { [weak self] _ in self?.revive(after: 0.5, failed: true) },
        ]
    }

    /// Nach einer Störung wieder anschalten, aber nur, wenn sie noch jemand braucht. Nach dem vierten Fehler ist Schluss.
    private func revive(after wait: Double, failed: Bool) {
        work.asyncAfter(deadline: .now() + wait) {
            self.frames.async {
                guard self.goal != nil else { return }
                let n = self.mine
                // Das nächste Bild sagt Bescheid, dass es weitergeht
                self.fresh = true
                self.work.async {
                    guard self.holds(n) else { return }
                    if failed { self.restarts += 1 }
                    guard self.restarts <= 4 else { self.tell(.trouble(.broken), n); return }
                    if !self.session.isInterrupted, !self.session.isRunning { self.session.startRunning() }
                }
            }
        }
    }

    /// Kommt nach dem Start kein Bild, einmal aus- und wieder anschalten. Hilft das nicht, sag Bescheid.
    private func check(_ n: Int, last: Bool) {
        frames.asyncAfter(deadline: .now() + 4) {
            guard self.fresh, self.holds(n) else { return }
            self.work.async {
                guard self.holds(n), !self.session.isInterrupted else { return }
                if last { self.tell(.trouble(.broken), n); return }
                self.session.stopRunning()
                self.session.startRunning()
                self.check(n, last: true)
            }
        }
    }

    // MARK: Ab hier auf frames

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let goal, let b = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        if fresh { fresh = false; tell(.live(torch: lamp), mine) }
        let now = CACurrentMediaTime()
        guard now - last >= Self.pace else { return }
        last = now
        let light = brightness(b)
        guard goal == .pants else { tell(.look(light: light, score: nil, at: now), mine); return }
        // Fast schwarz: Die Kamera liegt auf der Decke. Daraus wird keine Hose, egal was das Gelernte dazu sagt.
        let s = light < ScanFrame.black ? -1 : score(b)
        blank = s == nil ? blank + 1 : 0
        if blank == 20 { tell(.trouble(.broken), mine) }
        tell(.look(light: light, score: s ?? -1, at: now), mine)
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard goal == .code else { return }
        // Stehen mehrere da, zählt zuerst die Art und dann, was näher an der Mitte ist
        func far(_ o: AVMetadataObject) -> Double {
            let rank = Self.kinds.first { $0.0 == o.type }?.1 ?? 3
            return Double(rank) * 10 + hypot(Double(o.bounds.midX) - 0.5, Double(o.bounds.midY) - 0.5)
        }
        let all = metadataObjects.compactMap { $0 as? AVMetadataMachineReadableCodeObject }.sorted { far($0) < far($1) }.compactMap(\.stringValue)
        if !all.isEmpty { tell(.codes(all, at: CACurrentMediaTime()), mine) }
    }

    /// nil heißt: Aus diesem Bild kam nichts Brauchbares
    private func score(_ b: CVPixelBuffer) -> Double? {
        guard let model = Self.model else { return nil }
        let w = Double(CVPixelBufferGetWidth(b)), h = Double(CVPixelBufferGetHeight(b)), flat = w > h
        let r = VNGenerateImageFeaturePrintRequest()
        // Fest, denn nur dazu passt das Gelernte
        r.revision = VNGenerateImageFeaturePrintRequestRevision2
        r.regionOfInterest = ScanFrame.seen(image: flat ? h / w : w / h, box: shape)
        try? VNImageRequestHandler(cvPixelBuffer: b, orientation: flat ? .right : .up, options: [:]).perform([r])
        guard let o = r.results?.first, o.elementType == .float else { return nil }
        return model.score(o.data.withUnsafeBytes { raw in (0..<raw.count / 4).map { raw.loadUnaligned(fromByteOffset: $0 * 4, as: Float.self) } })
    }

    /// Mittlere Helligkeit, 0 bis 255
    private func brightness(_ b: CVPixelBuffer) -> Double {
        CVPixelBufferLockBaseAddress(b, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        // Lässt es sich nicht messen, soll es daran nicht scheitern
        guard let base = CVPixelBufferGetBaseAddressOfPlane(b, 0) else { return 128 }
        let w = CVPixelBufferGetWidthOfPlane(b, 0), h = CVPixelBufferGetHeightOfPlane(b, 0), row = CVPixelBufferGetBytesPerRowOfPlane(b, 0)
        let p = base.assumingMemoryBound(to: UInt8.self)
        var sum = 0, n = 0
        for y in stride(from: 8, to: h, by: 24) {
            for x in stride(from: 8, to: w, by: 24) { sum += Int(p[y * row + x]); n += 1 }
        }
        return n == 0 ? 128 : Double(sum) / Double(n)
    }
}

/// Was beim Scannen zu sehen ist, solange der Schritt läuft
@MainActor
@Observable
final class ScanModel {
    /// Gefunden. Beim Strichcode steht drin, welcher es war.
    struct Hit: Equatable { var code: String? = nil }

    let target: ScanStep.Target
    private(set) var hit: Hit?
    /// So voll ist der Rahmen, 0 bis 1
    private(set) var sure = 0.0
    /// Es kommt ein Bild
    private(set) var live = false
    private(set) var trouble: ScanCamera.Trouble?
    /// nil heißt: Es gibt keine Taschenlampe
    private(set) var torch: Bool?
    private(set) var dark = false
    /// Eben kam ein anderer Strichcode
    private(set) var wrong = false
    /// Es dauert schon länger
    private(set) var late = false
    /// Die Kamera geht schon länger nicht. Dann soll es auch ohne sie weitergehen.
    private(set) var stuck = false
    /// Zählt hoch, solange du dabei bist, höchstens alle paar Sekunden
    private(set) var pulse = 0

    @ObservationIgnored private var pass: Int?
    @ObservationIgnored private var motion: CMMotionManager?
    @ObservationIgnored private var beat: Task<Void, Never>?
    @ObservationIgnored private var hose = PantsWatch()
    @ObservationIgnored private var reader: CodeWatch
    @ObservationIgnored private var hand = HandWatch()
    @ObservationIgnored private var light: Double?
    // Sekunden: wie lange schon gesucht wird, wie lange es schon nicht geht
    @ObservationIgnored private var seeking = 0.0
    @ObservationIgnored private var waiting = 0.0
    // Zeitpunkte auf der Uhr der Kamera
    @ObservationIgnored private var ticked = 0.0
    @ObservationIgnored private var stayed = 0.0
    @ObservationIgnored private var missed = 0.0

    /// So viele Sekunden, bis ein Tipp kommt. Ins Bad muss er erst noch gehen.
    private var patience: Double { target == .pants ? 20 : 35 }
    /// So lange geht es ohne Kamera nicht weiter. Sonst wäre das Ausschalten der bequemste Weg.
    private static let fallback = 20.0

    init(_ target: ScanStep.Target) {
        self.target = target
        if case let .code(want) = target { reader = CodeWatch(want: want) } else { reader = CodeWatch() }
    }

    // Verschwindet die Ansicht, ohne sich zu melden, geht die Kamera trotzdem aus
    deinit { if let pass { ScanCamera.shared.close(pass) } }

    func begin() {
        guard pass == nil, beat == nil, hit == nil else { return }
        if Demo.isOn { beat = Task { await play() }; return }
        pass = ScanCamera.shared.open(target == .pants ? .pants : .code) { [weak self] in self?.take($0) }
        // Läuft auch ohne Erlaubnis für die Kamera
        let m = motion ?? CMMotionManager()
        motion = m
        m.deviceMotionUpdateInterval = 0.1
        if m.isDeviceMotionAvailable { m.startDeviceMotionUpdates() }
        ticked = CACurrentMediaTime()
        beat = Task { [weak self] in
            while !Task.isCancelled {
                guard self?.tick() != nil else { return }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    /// soon: Gleich kommt der nächste Schritt, die Kamera bleibt noch einen Moment an
    func end(soon: Bool = false) {
        if let pass { ScanCamera.shared.close(pass, soon: soon) }
        pass = nil
        beat?.cancel()
        beat = nil
        motion?.stopDeviceMotionUpdates()
        guard hit == nil else { return }
        (live, trouble, torch, wrong, sure) = (false, nil, nil, false, 0)
        hose = PantsWatch()
    }

    /// Breite durch Höhe vom Bild auf dem Display
    func fit(_ size: CGSize) {
        if size.width > 0, size.height > 0 { ScanCamera.shared.fit(Double(size.width / size.height)) }
    }

    func shine() {
        guard let on = torch else { return }
        torch = !on
        dark = false
        if !Demo.isOn { ScanCamera.shared.light(!on) }
    }

    /// Zehnmal pro Sekunde
    private func tick() {
        let t = CACurrentMediaTime(), dt = min(0.5, max(0, t - ticked))
        ticked = t
        if let g = motion?.deviceMotion?.gravity, hand.add(Vec(x: g.x, y: g.y, z: g.z), at: t) { stay(t) }
        guard hit == nil else { return }
        if wrong, t - missed > 2.5 { wrong = false }
        if trouble == nil {
            waiting = 0
            if live { seeking += dt }
            if seeking > patience, !late { late = true }
        } else {
            waiting += dt
        }
        let s = waiting > Self.fallback
        if s != stuck { stuck = s }
    }

    private func stay(_ t: Double) {
        guard t - stayed > 4 else { return }
        stayed = t
        pulse += 1
    }

    private func take(_ n: ScanCamera.News) {
        guard hit == nil else { return }
        switch n {
        case let .live(t): (live, trouble, torch) = (true, nil, t ? torch ?? false : nil)
        case let .torch(on): torch = on
        case let .trouble(why): (live, trouble, sure, hose) = (false, why, 0, PantsWatch())
        case let .look(l, score, t):
            shade(l)
            guard let score else { return }
            let done = hose.add(score, at: t)
            sure = hose.sure
            // Ein einzelner Treffer zählt nicht als dabei. Den gibt es auch auf der Bettdecke.
            if sure > 0.4 { stay(t) }
            if done { finish(Hit()) }
        case let .codes(all, t):
            guard let c = reader.add(all, at: t) else { return }
            stay(t)
            if case let .code(want?) = target, !BarCode.same(want, c) { (wrong, missed) = (true, t); return }
            finish(Hit(code: c))
        }
    }

    /// Zu dunkel erst, wenn es eine Weile so ist. An der Grenze soll es nicht flackern.
    private func shade(_ l: Double) {
        let m = light.map { $0 + (l - $0) * 0.12 } ?? max(l, ScanFrame.dim + 8)
        light = m
        let d = torch == false && m < ScanFrame.dim + (dark ? 8 : 0)
        if d != dark { dark = d }
    }

    private func finish(_ h: Hit) {
        (sure, wrong, dark, hit) = (1, false, false, h)
    }

    /// Für die Bilder: -sure 0.6 ist so voll, -sure 1 gefunden. -scan late, dark, wrong oder denied zeigt, was dann dasteht. -scan go macht alles von allein.
    private func play() async {
        (live, torch) = (true, false)
        sure = min(1, max(0, Demo.value("-sure").flatMap(Double.init) ?? 0))
        switch Demo.value("-scan") {
        case "late": late = true
        case "dark": dark = true
        case "wrong": wrong = true
        case "denied": (live, torch, trouble, stuck) = (false, nil, .denied, true)
        case "go":
            for i in 1...24 {
                try? await Task.sleep(for: .milliseconds(80))
                if Task.isCancelled { return }
                if target == .pants { sure = Double(i) / 24 }
            }
            var code: String?
            if case let .code(want) = target { code = want ?? ScanDrawing.number }
            finish(Hit(code: code))
        default: if sure >= 1 { finish(Hit()) }
        }
    }
}
