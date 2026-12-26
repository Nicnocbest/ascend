import AVFoundation
import CoreMotion
import Observation

/// Misst mit der Face-ID-Kamera, wie weit du über dem iPhone bist, auch im Dunkeln. Es entsteht kein Bild, nur Abstände, und auch die bleiben nirgends liegen.
final class PushCamera: NSObject, AVCaptureDepthDataOutputDelegate, @unchecked Sendable {
    private let session = AVCaptureSession(), queue = DispatchQueue(label: "ascend.push"), motion = CMMotionManager()
    private let depth = AVCaptureDepthDataOutput()
    private let found: @MainActor (PushSample) -> Void
    private var ready = false
    private var last = 0.0

    init(_ found: @escaping @MainActor (PushSample) -> Void) { self.found = found }

    /// false: Es geht nicht, dann wird getippt
    func start() async -> Bool {
        guard await AVCaptureDevice.requestAccess(for: .video) else { return false }
        return await withCheckedContinuation { c in queue.async { c.resume(returning: self.run()) } }
    }

    func stop() {
        queue.async {
            self.motion.stopDeviceMotionUpdates()
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    private func run() -> Bool {
        if !ready {
            guard configure() else { return false }
            ready = true
        }
        if motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive {
            motion.deviceMotionUpdateInterval = 0.05
            motion.startDeviceMotionUpdates()
        }
        if !session.isRunning { session.startRunning() }
        return session.isRunning
    }

    private func configure() -> Bool {
        guard let d = AVCaptureDevice.default(.builtInTrueDepthCamera, for: .video, position: .front), let input = try? AVCaptureDeviceInput(device: d) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .vga640x480
        // Die Tiefe hängt bei iOS am Bild. Es läuft mit, wird aber nie angesehen.
        let video = AVCaptureVideoDataOutput()
        guard session.canAddInput(input), session.canAddOutput(video) else { return false }
        session.addInput(input)
        session.addOutput(video)
        guard session.canAddOutput(depth) else { return false }
        session.addOutput(depth)
        // Ungefiltert: Löcher sollen Löcher bleiben, sonst erfindet iOS dort Abstände
        depth.isFilteringEnabled = false
        depth.alwaysDiscardsLateDepthData = true
        depth.setDelegate(self, callbackQueue: queue)
        let kinds = [kCVPixelFormatType_DepthFloat32, kCVPixelFormatType_DepthFloat16]
        func wide(_ f: AVCaptureDevice.Format) -> Int32 { CMVideoFormatDescriptionGetDimensions(f.formatDescription).width }
        // Das kleinste reicht, gezählt wird mit ein paar tausend Punkten
        let best = d.activeFormat.supportedDepthDataFormats.filter { kinds.contains(CMFormatDescriptionGetMediaSubType($0.formatDescription)) && wide($0) >= 160 }.min { wide($0) < wide($1) }
        if let best, (try? d.lockForConfiguration()) != nil {
            d.activeDepthDataFormat = best
            d.unlockForConfiguration()
        }
        return true
    }

    func depthDataOutput(_ output: AVCaptureDepthDataOutput, didOutput depthData: AVDepthData, timestamp: CMTime, connection: AVCaptureConnection) {
        let now = CACurrentMediaTime()
        guard now - last > 0.045 else { return }
        last = now
        let kind = kCVPixelFormatType_DepthFloat32
        let map = (depthData.depthDataType == kind ? depthData : depthData.converting(toDepthDataType: kind)).depthDataMap
        CVPixelBufferLockBaseAddress(map, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(map, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(map) else { return }
        let w = CVPixelBufferGetWidth(map), h = CVPixelBufferGetHeight(map), row = CVPixelBufferGetBytesPerRow(map), step = max(1, w / 64)
        var all: [Float] = []
        all.reserveCapacity((w / step + 1) * (h / step + 1))
        for y in stride(from: step / 2, to: h, by: step) {
            let line = base.advanced(by: y * row).assumingMemoryBound(to: Float.self)
            for x in stride(from: step / 2, to: w, by: step) { all.append(line[x]) }
        }
        let s = PushSample(t: now, depths: all, flat: lies)
        DispatchQueue.main.async { MainActor.assumeIsolated { self.found(s) } }
    }

    /// Display nach oben und ruhig. In der Hand zählt nichts.
    private var lies: Bool {
        guard let m = motion.deviceMotion else { return true }
        let a = m.userAcceleration
        return m.gravity.z < -0.94 && (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot() < 0.4
    }
}

/// Zählt mit, solange die Aufgabe zu sehen ist
@MainActor
@Observable
final class PushModel {
    enum Step: Equatable {
        /// Die Kamera geht gerade an
        case wait
        /// Das iPhone liegt noch nicht
        case lay
        /// Es liegt, aber du bist noch nicht darüber
        case come
        case top, bottom
        /// Ohne Kamera: bei jedem einmal aufs Display tippen
        case touch
    }

    let goal: Int
    private(set) var step = Step.wait
    private(set) var count = 0
    /// Wie weit unten du bist, 0 bis 1
    private(set) var dip = 0.0
    var done: Bool { count >= goal }

    @ObservationIgnored private var counter = PushCounter()
    @ObservationIgnored private var camera: PushCamera?
    @ObservationIgnored private var act: Task<Void, Never>?
    @ObservationIgnored private var tapped = Date.distantPast
    @ObservationIgnored private var heard = Date.distantPast
    @ObservationIgnored private var running = false

    init(goal: Int) { self.goal = goal }

    func begin() {
        guard !running, !done else { return }
        running = true
        if Demo.isOn { act = Task { await play() }; return }
        let c = camera ?? PushCamera { [weak self] in self?.take($0) }
        camera = c
        act = Task {
            let ok = await c.start()
            guard running, !Task.isCancelled else { return }
            if !ok { step = .touch } else if step == .wait || step == .touch { step = .lay }
            // Läuft sie, liefert aber nichts, geht es auch ohne sie weiter
            while ok, running, !Task.isCancelled {
                heard = Date()
                try? await Task.sleep(for: .seconds(4))
                if running, !Task.isCancelled, Date().timeIntervalSince(heard) > 3.5 { step = .touch }
            }
        }
    }

    func end() {
        running = false
        act?.cancel()
        camera?.stop()
        if !done { step = .wait }
    }

    /// Ohne Kamera zählt die Nase auf dem Display
    func tap() {
        guard step == .touch, !done, Date().timeIntervalSince(tapped) > 0.7 else { return }
        tapped = Date()
        up(count + 1)
    }

    private func take(_ s: PushSample) {
        heard = Date()
        guard running, !done else { return }
        if counter.add(s) { up(counter.count) }
        guard !done else { return }
        let now: Step = counter.phase == .top ? .top : counter.phase == .bottom ? .bottom : s.flat ? .come : .lay
        if now != step { step = now }
        let d = (counter.dip * 40).rounded() / 40
        if d != dip { dip = d }
    }

    private func up(_ n: Int) {
        count = min(goal, n)
        if done {
            dip = 0
            camera?.stop()
            running = false
        }
    }

    /// Für die Bilder: -pushes 3 steht bei drei, -pushes go macht sie alle, -pushes touch geht ohne Kamera
    private func play() async {
        let v = Demo.value("-pushes") ?? "lay"
        if let n = Int(v) {
            counter = PushCounter(count: n)
            up(n)
            if !done { (step, dip) = (.bottom, 0.55) }
            return
        }
        guard v == "go" else { step = v == "touch" ? .touch : v == "come" ? .come : .lay; return }
        let from = Date()
        while running, !Task.isCancelled {
            let t = Date().timeIntervalSince(from), u = max(0, t - 1.5) / 1.3
            let d = 0.55 - 0.4 * (0.5 - 0.5 * cos(u * 2 * .pi))
            take(PushSample(t: t, near: t < 0.6 ? nil : d, fill: t < 0.6 ? 0 : 0.6, sees: 0.95))
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
}
