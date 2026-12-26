import ARKit
import AVFoundation
import Observation

/// Scannt den Kopf mit der Face-ID-Kamera. Es entsteht nur die Form aus Punkten, kein Foto und kein Video, und nichts verlässt das iPhone.
@MainActor
@Observable
final class HeadScanner {
    enum Trouble {
        case denied, broken, unfit
        /// Zu wenig gesehen
        case thin
    }

    /// Was gerade dazwischenkommt
    enum Snag { case none, face, near, far, fast, mouth }

    private(set) var step = HeadGuide.Step.look
    /// Wie weit der Kopf schon war: links, rechts, runter, hoch
    private(set) var part: [Float] = [0, 0, 0, 0]
    private(set) var share: Float = 0
    private(set) var snag = Snag.none
    private(set) var trouble: Trouble?
    /// Der fertige Kopf
    private(set) var result: HeadMap?
    /// Genug beisammen, um selbst aufzuhören
    var enough: Bool { share >= 0.6 && step != .done && trouble == nil }

    /// Was schon da ist, als Punkte
    @ObservationIgnored let model = HoloModel()
    @ObservationIgnored private var eye: (any HeadSource)?
    @ObservationIgnored private var guide = HeadGuide()
    @ObservationIgnored private let voice: Voice
    @ObservationIgnored private let before: HeadMap?
    @ObservationIgnored private var over = false
    @ObservationIgnored private var bad = 0

    /// Welche Seite beim letzten Mal links war. Dann steht das Spiegelbild von Anfang an richtig.
    private static let key = "head.sign"
    private var sign: Float { guide.sign ?? (UserDefaults.standard.integer(forKey: Self.key) < 0 ? -1 : 1) }

    /// before: der erste Scan. Auf den wird der neue gelegt.
    init(before: HeadMap?, voice: Voice) {
        (self.before, self.voice) = (before, voice)
        (model.turns, model.tall) = (false, 440)
        model.stand(0, 0)
    }

    func begin() async {
        guard eye == nil, !over else { return }
        guard DemoHead.plays || ARFaceTrackingConfiguration.isSupported else { trouble = .unfit; return }
        if !DemoHead.plays, !(await AVCaptureDevice.requestAccess(for: .video)) { trouble = .denied; return }
        guard !over, eye == nil else { return }
        let e: any HeadSource = DemoHead.plays ? DemoHead() : HeadEye()
        eye = e
        e.news = { [weak self] n in self?.take(n) }
        e.start()
        say("Halt das iPhone auf Augenhöhe und schau geradeaus.")
    }

    func end() {
        over = true
        eye?.stop()
        eye = nil
    }

    /// Reicht so
    func enoughNow() { finish() }

    // MARK: Neues von der Kamera

    private func take(_ n: HeadNews) {
        guard !over, result == nil, step != .done else { return }
        if let t = n.trouble {
            trouble = t
            eye?.stop()
            return
        }
        model.now = n.time
        if let l = n.look { model.look = l; return }
        if let v = n.view {
            // Das iPhone ist beim Scannen ein Spiegel: Drehst du dich nach links, geht auch der Kopf auf dem Display nach links
            model.mirror = sign > 0
            model.aim(v.yaw, v.pitch, v.roll)
        }
        tell(n.snag)
        let news: Bool
        if let v = n.view { news = n.snag == .none && guide.add(yaw: v.yaw, pitch: v.pitch, Double(n.time)) } else { news = guide.lost(Double(n.time)) }
        if part != guide.part { part = guide.part }
        if abs(share - guide.share) > 0.004 { share = guide.share }
        if news { next() }
    }

    /// Erst melden, wenn es ein paar Bilder lang so ist. Ganz zur Seite gedreht sieht dich die Kamera kurz nicht, das ist in Ordnung.
    private func tell(_ s: Snag) {
        bad = s == .none ? 0 : bad + 1
        let now = bad >= (s == .face && step != .look ? 60 : 8) ? s : .none
        guard now != snag else { return }
        snag = now
        switch now {
        case .face: say(step == .look ? "Ich sehe dein Gesicht nicht." : "Dreh den Kopf etwas zurück.")
        case .near: say("Etwas weiter weg.")
        case .far: say("Etwas näher ran.")
        case .fast: say("Langsamer.")
        case .mouth: say("Mund zu.")
        case .none: break
        }
    }

    private func next() {
        guard guide.step != .done else { finish(); return }
        step = guide.step
        switch step {
        case .first: say("Dreh den Kopf langsam nach links.")
        case .second: say("Und jetzt langsam nach rechts.")
        case .down: say("Schau langsam nach unten.")
        case .up: say("Und langsam nach oben.")
        case .look, .done: break
        }
    }

    private func finish() {
        guard step != .done, result == nil, let e = eye else { return }
        (step, share, snag, part) = (.done, 1, .none, [1, 1, 1, 1])
        let side = sign, before = before
        if !Demo.isOn, guide.sign != nil { UserDefaults.standard.set(Int(side), forKey: Self.key) }
        Task {
            let m = await e.finish(HeadVault.neutral, onto: before, mirrored: side < 0)
            e.stop()
            guard !over else { return }
            guard let m else { trouble = .thin; return }
            result = m
            say("Fertig. Das bist du.")
        }
    }

    private func say(_ t: String) { if Demo.hears { voice.say(t) } }
}

/// Eine Meldung der Kamera: entweder, wie der Kopf gerade steht, oder neue Punkte
struct HeadNews {
    /// Sekunden seit dem Anfang
    var time: Float
    /// Wie der Kopf von der Kamera aus steht, in Grad. nil: kein Gesicht
    var view: (yaw: Float, pitch: Float, roll: Float)?
    var snag = HeadScanner.Snag.none
    /// Die Punkte bis hierher
    var look: HoloModel.Look?
    var trouble: HeadScanner.Trouble?
}

/// Woher die Bilder kommen: von der Kamera, im Simulator gespielt
@MainActor
protocol HeadSource: AnyObject {
    var news: ((HeadNews) -> Void)? { get set }
    func start()
    func stop()
    /// nil: zu wenig gesehen
    func finish(_ neutral: HeadMap, onto before: HeadMap?, mirrored: Bool) async -> HeadMap?
}

/// Die Face-ID-Kamera über ARKit
@MainActor
final class HeadEye: HeadSource {
    var news: ((HeadNews) -> Void)?
    private let session = ARSession()
    private let work = HeadWork()

    init() {
        work.tell = { [weak self] n in DispatchQueue.main.async { MainActor.assumeIsolated { self?.news?(n) } } }
        session.delegate = work
        session.delegateQueue = work.frames
    }

    func start() {
        let c = ARFaceTrackingConfiguration()
        c.isLightEstimationEnabled = false
        c.worldAlignment = .gravity
        session.run(c, options: [.resetTracking, .removeExistingAnchors])
    }

    func stop() {
        news = nil
        session.delegate = nil
        session.pause()
    }

    func finish(_ neutral: HeadMap, onto before: HeadMap?, mirrored: Bool) async -> HeadMap? {
        session.pause()
        return await work.finish(neutral, onto: before, mirrored: mirrored)
    }
}

/// Rechnet neben der Oberfläche, und nur so viel, wie das iPhone schafft. Was zu spät kommt, fällt weg.
final class HeadWork: NSObject, ARSessionDelegate, @unchecked Sendable {
    let frames = DispatchQueue(label: "de.nicnocc.ascend.kopf.bilder", qos: .userInitiated)
    private let maths = DispatchQueue(label: "de.nicnocc.ascend.kopf.rechnen", qos: .userInitiated)
    var tell: (HeadNews) -> Void = { _ in }

    // Nur auf frames
    private var first: Double?, told = 0.0, taken = 0.0
    private var before: (at: Double, front: P3)?
    // Nur auf maths
    private static let key = "head.way"
    private let builder = HeadBuilder(way: UserDefaults.standard.integer(forKey: key))
    private lazy var grid = HoloGrid(HeadVault.neutral.roomy, every: 2, gap: 3)
    private var drawn: Float = -1
    // Beide
    private let lock = NSLock()
    private var busy = false

    private func free() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if busy { return false }
        busy = true
        return true
    }

    private func done() {
        lock.lock()
        busy = false
        lock.unlock()
    }

    func session(_ session: ARSession, didFailWithError error: any Error) {
        tell(HeadNews(time: 0, trouble: (error as? ARError)?.code == .cameraUnauthorized ? .denied : .broken))
    }

    /// Anruf, oder Ascend ist nicht mehr vorn. Danach geht es von allein weiter, denn jedes Bild wird neu eingepasst.
    func sessionWasInterrupted(_ session: ARSession) { before = nil }

    /// ARKit liefert 60 Bilder pro Sekunde, Tiefe nur in jedem zweiten bis vierten. Das Bild selbst darf niemand festhalten, sonst stockt die Kamera.
    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let at = frame.timestamp, start = first ?? at
        first = start
        let now = Float(at - start)
        guard let face = frame.anchors.lazy.compactMap({ $0 as? ARFaceAnchor }).first, face.isTracked else {
            before = nil
            if at - told > 0.03 { told = at; tell(HeadNews(time: now, snag: .face)) }
            return
        }
        let world = HeadPose(face.transform), camera = HeadPose(frame.camera.transform)
        let snag = snag(world, camera, at, open: face.blendShapes[.jawOpen]?.floatValue ?? 0)
        if at - told > 0.03 {
            told = at
            tell(HeadNews(time: now, view: HeadPose.facing(world, from: camera.t), snag: snag))
        }
        guard snag == .none, at - taken >= 0.06, let depth = frame.capturedDepthData, free() else { return }
        taken = at
        guard let map = Self.copy(depth) else { done(); return }
        // Die Brennweite gilt für das Farbbild, die Tiefenkarte ist kleiner und vielleicht oben und unten beschnitten
        let k = frame.camera.intrinsics.columns, size = frame.camera.imageResolution, s = Float(map.width) / Float(size.width)
        let cx = (k.2.x - Float(size.width) / 2) * s + Float(map.width) / 2, cy = (k.2.y - Float(size.height) / 2) * s + Float(map.height) / 2
        let lens = HeadLens(fx: k.0.x * s, fy: k.1.y * s, cx: cx, cy: cy, width: map.width, height: map.height)
        let shot = HeadShot(depth: map.values, lens: lens, pose: camera.inverse.after(world), mesh: face.geometry.vertices.map { $0 * 1000 }, time: now)
        maths.async { [self] in
            defer { done() }
            guard builder.add(shot) != .lost, now - drawn > 0.12 else { return }
            // Alle Punkte neu zu setzen kostet mehr, als ein Bild einzurechnen. Achtmal pro Sekunde reicht.
            drawn = now
            let l = grid.live(builder)
            tell(HeadNews(time: now, look: HoloModel.Look(grid: grid, forms: [l.form], born: l.born)))
        }
    }

    /// Was gerade nicht passt
    private func snag(_ face: HeadPose, _ camera: HeadPose, _ at: Double, open: Float) -> HeadScanner.Snag {
        defer { before = (at, face.z) }
        // Dreht er sich zu schnell, passen Tiefe und Lage nicht zusammen
        if let b = before, at > b.at, acos(max(-1, min(1, b.front.dot(face.z)))) * 180 / .pi / Float(at - b.at) > 130 { return .fast }
        let away = (camera.t - face.t).size
        return away < 200 ? .near : away > 600 ? .far : open > 0.3 ? .mouth : .none
    }

    private static func copy(_ d: AVDepthData) -> (values: [Float], width: Int, height: Int)? {
        let b = (d.depthDataType == kCVPixelFormatType_DepthFloat32 ? d : d.converting(toDepthDataType: kCVPixelFormatType_DepthFloat32)).depthDataMap
        CVPixelBufferLockBaseAddress(b, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        let w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b), line = CVPixelBufferGetBytesPerRow(b)
        guard let p = CVPixelBufferGetBaseAddress(b), w > 100, h > 100 else { return nil }
        var out = [Float](repeating: 0, count: w * h)
        out.withUnsafeMutableBytes { o in
            guard let to = o.baseAddress else { return }
            for y in 0..<h { (to + y * w * 4).copyMemory(from: p + y * line, byteCount: w * 4) }
        }
        return (out, w, h)
    }

    func finish(_ neutral: HeadMap, onto before: HeadMap?, mirrored: Bool) async -> HeadMap? {
        await withCheckedContinuation { c in
            maths.async { [self] in
                guard builder.share(.face) > 0.6 else { c.resume(returning: nil); return }
                UserDefaults.standard.set(builder.way, forKey: Self.key)
                c.resume(returning: builder.finish(neutral, onto: before, mirrored: mirrored))
            }
        }
    }
}

extension HeadPose {
    /// ARKit rechnet in Metern
    init(_ m: simd_float4x4) {
        let c = m.columns
        func three(_ v: SIMD4<Float>) -> P3 { P3(v.x, v.y, v.z) }
        self.init(x: three(c.0).unit, y: three(c.1).unit, z: three(c.2).unit, t: three(c.3) * 1000)
    }
}
