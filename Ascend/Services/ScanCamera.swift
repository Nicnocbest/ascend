import AVFoundation
import CoreMotion
import Observation
import Vision

/// Die Rückkamera zum Scannen: sucht eine Hose oder liest einen Strichcode. Es wird nie ein Bild gespeichert.
/// Es gibt sie nur einmal. So läuft sie vom einen Schritt zum nächsten weiter, statt jedes Mal neu zu starten.
/// Umgestellt wird sie nur auf work, geprüft wird auf frames, und was herauskommt, kommt auf dem Hauptthread an.
final class ScanCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureMetadataOutputObjectsDelegate, @unchecked Sendable {
    static let shared = ScanCamera()

    enum News {
        /// Ab jetzt kommen Bilder. torch: Hat sie eine Taschenlampe?
        case live(torch: Bool)
        /// Wie hell das Bild ist und wie sehr es nach Hose aussieht, siehe `ScanFlow.look`
        case look(light: Double, score: Double?, at: Double)
        /// Was gerade zu lesen ist, das Wichtigste zuerst
        case codes([String], at: Double)
        case torch(Bool)
        case trouble(ScanFlow.Trouble)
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
    private var goal: ScanGoal?
    private var mine = 0
    private var fresh = false
    private var lamp = false
    private var last = 0.0
    /// So oft kam aus einem Bild nichts Brauchbares
    private var blank = 0
    /// Breite durch Höhe von dem Feld, in dem das Bild zu sehen ist
    private var shape = 0.75

    /// Von dreißig Bildern pro Sekunde jedes vierte, also gut sieben
    private static let pace = 0.125
    /// Nach so vielen Bildern ohne Antwort ist es kein Zufall mehr
    private static let enough = 20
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
    func open(_ goal: ScanGoal, _ hear: @escaping @MainActor (News) -> Void) -> Int {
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
        DispatchQueue.main.async { MainActor.assumeIsolated { if self.holds(idle) { self.hear = nil } } }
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

    private func run(_ goal: ScanGoal, _ n: Int) {
        // Schon wieder zu, bevor sie an war
        guard holds(n) else { return }
        if !ready { ready = configure() }
        guard ready, let d = device else { tell(.trouble(.broken), n); return }
        watch()
        aim(goal, d)
        restarts = 0
        let torch = d.hasTorch
        frames.async { (self.goal, self.mine, self.lamp, self.fresh, self.last, self.blank) = (goal, n, torch, true, 0, 0) }
        start()
        check(n, last: false)
    }

    private func start() {
        if !session.isRunning { session.startRunning() }
        // Mit der Kamera war auch die Taschenlampe aus
        if lit { glow() }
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
    private func aim(_ goal: ScanGoal, _ d: AVCaptureDevice) {
        near = goal != .pants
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
                    if !self.session.isInterrupted { self.start() }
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
                self.start()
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
        guard let s = light < ScanFrame.black ? -1 : score(b) else {
            blank += 1
            if blank == Self.enough { tell(.trouble(.broken), mine) }
            return
        }
        if blank >= Self.enough { tell(.live(torch: lamp), mine) }
        blank = 0
        tell(.look(light: light, score: s, at: now), mine)
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard let goal, goal != .pants else { return }
        // Stehen mehrere da, zählt zuerst die Art und dann, was näher an der Mitte ist
        func far(_ o: AVMetadataObject) -> Double {
            let rank = Self.kinds.first { $0.0 == o.type }?.1 ?? 3
            return Double(rank) * 10 + hypot(Double(o.bounds.midX) - 0.5, Double(o.bounds.midY) - 0.5)
        }
        let seen = metadataObjects.compactMap { $0 as? AVMetadataMachineReadableCodeObject }.filter { ScanFrame.aimed(Double($0.bounds.midX), Double($0.bounds.midY)) }
        let all = seen.sorted { far($0) < far($1) }.compactMap(\.stringValue)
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

/// Hält Kamera, Bewegung und `ScanFlow` zusammen, solange etwas gescannt wird
@MainActor
@Observable
final class ScanModel {
    let goal: ScanGoal
    private(set) var now = ScanFlow.Look()

    @ObservationIgnored private var flow: ScanFlow
    @ObservationIgnored private var pass: Int?
    @ObservationIgnored private var motion: CMMotionManager?
    @ObservationIgnored private var beat: Task<Void, Never>?

    init(_ goal: ScanGoal) {
        self.goal = goal
        flow = ScanFlow(goal)
    }

    // Verschwindet die Ansicht, ohne sich zu melden, geht die Kamera trotzdem aus
    deinit { if let pass { ScanCamera.shared.close(pass) } }

    func words(setup: Bool = false) -> (title: String, note: String?) { flow.words(setup: setup) }

    func begin() {
        guard beat == nil, now.hit == nil else { return }
        if Demo.isOn { beat = Task { await play() }; return }
        pass = ScanCamera.shared.open(goal) { [weak self] in self?.take($0) }
        // Ob du dabei bist, zählt auch ohne Erlaubnis für die Kamera
        let m = motion ?? CMMotionManager()
        motion = m
        m.deviceMotionUpdateInterval = 0.1
        if m.isDeviceMotionAvailable { m.startDeviceMotionUpdates() }
        beat = Task { [weak self] in
            while !Task.isCancelled {
                guard self?.tick() != nil else { return }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    /// soon: Gleich kommt der nächste Schritt, dann bleibt die Kamera noch einen Moment an
    func end(soon: Bool = false) {
        if let pass { ScanCamera.shared.close(pass, soon: soon) }
        pass = nil
        beat?.cancel()
        beat = nil
        motion?.stopDeviceMotionUpdates()
        change { $0.pause() }
    }

    /// So groß ist das Bild auf dem Display
    func fit(_ size: CGSize) {
        if !Demo.isOn, size.width > 0, size.height > 0 { ScanCamera.shared.fit(Double(size.width / size.height)) }
    }

    /// Taschenlampe an oder aus. Klappt es nicht, meldet sich die Kamera.
    func shine() {
        guard let on = now.torch else { return }
        change { $0.shine(!on) }
        if !Demo.isOn { ScanCamera.shared.light(!on) }
    }

    /// Nur neu zeichnen, wenn sich wirklich etwas geändert hat
    private func change(_ run: (inout ScanFlow) -> Void) {
        run(&flow)
        if flow.now != now { now = flow.now }
    }

    private func tick() {
        let g = motion?.deviceMotion?.gravity
        change { $0.tick(down: g.map { Vec(x: $0.x, y: $0.y, z: $0.z) }, at: CACurrentMediaTime()) }
    }

    private func take(_ n: ScanCamera.News) {
        change { f in
            switch n {
            case let .live(torch): f.open(torch: torch)
            case let .look(light, score, t): f.look(light: light, score: score, at: t)
            case let .codes(all, t): f.read(all, at: t)
            case let .torch(on): f.shine(on)
            case let .trouble(why): f.fail(why)
            }
        }
    }

    /// Für die Bilder: -sure 0.6 ist so voll, -sure 1 gefunden. -scan late, dark, wrong oder denied zeigt, was dann dasteht. -scan go macht alles von allein.
    private func play() async {
        let sure = Demo.value("-sure").flatMap(Double.init) ?? 0, way = Demo.value("-scan")
        change { f in
            f.open(torch: true)
            f.pose { l in
                l.sure = min(1, max(0, sure))
                switch way {
                case "late": l.late = true
                case "dark": l.dark = true
                case "wrong": l.wrong = true
                case "denied": (l.live, l.trouble, l.stuck) = (false, .denied, true)
                default: break
                }
            }
        }
        if sure >= 1 { change { $0.finish(ScanFlow.Hit()) } }
        guard way == "go" else { return }
        for i in 1...24 {
            try? await Task.sleep(for: .milliseconds(80))
            if Task.isCancelled { return }
            if goal == .pants { change { $0.pose { $0.sure = Double(i) / 24 } } }
        }
        var code: String?
        if case let .code(want) = goal { code = want ?? ScanDrawing.number }
        change { $0.finish(ScanFlow.Hit(code: code)) }
    }
}
