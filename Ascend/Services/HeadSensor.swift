import CoreMotion
import Foundation

/// Eine Messung: Zeit in Sekunden, wohin die Schwerkraft zieht und wohin du schaust
struct HeadSample {
    var t: Double
    var gravity: Vec
    var yaw: Double
}

@MainActor
protocol HeadSensor: AnyObject {
    var onSample: ((HeadSample) -> Void)? { get set }
    /// AirPods da oder weg, sobald iOS es weiß
    var onLink: ((Bool) -> Void)? { get set }
    /// In den iPhone-Einstellungen ausgeschaltet
    var denied: Bool { get }
    func start()
    func stop()
    /// Ganz neu anfangen, wenn nichts mehr kommt
    func renew()
}

extension HeadSensor {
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

    func start() {
        guard !manager.isDeviceMotionActive else { return }
        manager.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let m else { return }
            let s = HeadSample(t: m.timestamp, gravity: Vec(x: m.gravity.x, y: m.gravity.y, z: m.gravity.z), yaw: m.attitude.yaw)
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

/// Für den Simulator: spielt eine Bewegung vor. angle gibt die Neigung nach so vielen Sekunden.
@MainActor
final class FakeHead: HeadSensor {
    var onSample: ((HeadSample) -> Void)?
    var onLink: ((Bool) -> Void)?
    let denied: Bool
    private let angle: (Double) -> Double?
    private var clock: Timer?
    private var first: Double?

    init(denied: Bool = false, _ angle: @escaping (Double) -> Double?) {
        self.denied = denied
        self.angle = angle
    }

    func start() {
        guard clock == nil else { return }
        clock = Timer.scheduledTimer(withTimeInterval: 0.04, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.beat() } }
    }

    private func beat() {
        let t = ProcessInfo.processInfo.systemUptime, from = first ?? t
        first = from
        guard let degrees = angle(t - from) else { return }
        let a = degrees * .pi / 180
        onSample?(HeadSample(t: t, gravity: Vec(y: sin(a), z: -cos(a)), yaw: 0.12 * sin(t * 0.5)))
    }

    func stop() {
        clock?.invalidate()
        clock = nil
    }
}
