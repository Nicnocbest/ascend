import CoreMotion
import Foundation

@MainActor
protocol HeadSensor: AnyObject {
    var onSample: ((HeadSample) -> Void)? { get set }
    /// AirPods da oder weg, sobald iOS es weiß
    var onLink: ((Bool) -> Void)? { get set }
    /// In den iPhone-Einstellungen ausgeschaltet
    var denied: Bool { get }
    /// iOS hat schon einmal nach der Bewegung gefragt
    var asked: Bool { get }
    func start()
    func stop()
    /// Ganz neu anfangen, wenn nichts mehr kommt
    func renew()
}

extension HeadSensor {
    var asked: Bool { true }

    func renew() {
        stop()
        start()
    }
}

/// Lagesensor der AirPods. Es kommen nur Werte, solange sie im Ohr stecken und mit diesem iPhone verbunden sind.
@MainActor
final class AirPods: NSObject, HeadSensor, CMHeadphoneMotionManagerDelegate {
    private var manager = CMHeadphoneMotionManager()
    var onSample: ((HeadSample) -> Void)?
    var onLink: ((Bool) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
    }

    nonisolated func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) { Task { @MainActor in onLink?(true) } }
    nonisolated func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) { Task { @MainActor in onLink?(false) } }

    var denied: Bool { [.denied, .restricted].contains(CMHeadphoneMotionManager.authorizationStatus()) }
    var asked: Bool { CMHeadphoneMotionManager.authorizationStatus() != .notDetermined }

    func start() {
        guard !manager.isDeviceMotionActive else { return }
        manager.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let m else { return }
            let r = m.rotationRate, a = m.userAcceleration
            let s = HeadSample(t: m.timestamp, gravity: Vec(x: m.gravity.x, y: m.gravity.y, z: m.gravity.z), yaw: m.attitude.yaw,
                               spin: Vec(x: r.x, y: r.y, z: r.z), jolt: Vec(x: a.x, y: a.y, z: a.z).length)
            MainActor.assumeIsolated { self?.onSample?(s) }
        }
    }

    func stop() { manager.stopDeviceMotionUpdates() }

    /// Bleibt der Strom an Werten einmal hängen, hilft Anhalten und Starten nicht immer. Ein neuer Manager schon.
    func renew() {
        stop()
        manager.delegate = nil
        manager = CMHeadphoneMotionManager()
        manager.delegate = self
        start()
    }
}

/// Für den Simulator: spielt eine Bewegung vor. angle gibt die Neigung nach so vielen Sekunden, turn den Blick zur Seite.
@MainActor
final class FakeHead: HeadSensor {
    var onSample: ((HeadSample) -> Void)?
    var onLink: ((Bool) -> Void)?
    let denied: Bool
    private let angle: (Double) -> Double?
    private let turn: (Double) -> Double
    private var clock: Timer?
    private var first: Double?, next: Double?
    private var last: (t: Double, a: Double, yaw: Double)?

    init(denied: Bool = false, turn: @escaping (Double) -> Double = { _ in 0 }, _ angle: @escaping (Double) -> Double?) {
        self.denied = denied
        self.turn = turn
        self.angle = angle
    }

    func start() {
        guard clock == nil else { return }
        clock = Timer.scheduledTimer(withTimeInterval: 0.04, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.beat() } }
    }

    /// Hängt der Simulator kurz, kommt danach alles auf einmal, so wie bei echten AirPods
    private func beat() {
        let now = ProcessInfo.processInfo.systemUptime
        var t = max(next ?? now, now - 4)
        while clock != nil, t <= now { one(t); t += 0.04 }
        next = t
    }

    private func one(_ t: Double) {
        let from = first ?? t
        first = from
        guard let degrees = angle(t - from) else { return }
        let a = degrees * .pi / 180, yaw = 0.12 * sin(t * 0.5) + turn(t - from) * .pi / 180
        // Die Drehrate ergibt sich aus dem, was sich seit eben geändert hat
        let d = last.map { l in (t - l.t, a - l.a, yaw - l.yaw) } ?? (1, 0, 0), up = d.0 > 0 ? d.2 / d.0 : 0
        last = (t, a, yaw)
        onSample?(HeadSample(t: t, gravity: Vec(y: sin(a), z: -cos(a)), yaw: yaw, spin: Vec(x: d.0 > 0 ? -d.1 / d.0 : 0, y: -up * sin(a), z: up * cos(a))))
    }

    func stop() {
        clock?.invalidate()
        clock = nil
        (last, next) = (nil, nil)
    }
}
