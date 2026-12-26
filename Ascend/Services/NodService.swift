import Foundation
import Observation
import UIKit

/// Das Training ohne die Hände: hört über die AirPods, ob du nickst, trägt den Satz ein und kürzt die Pause ab.
/// Läuft auch bei gesperrtem iPhone, dann führt es das Training selbst weiter. Tippen geht immer und hat Vorrang.
@MainActor
@Observable
final class NodService {
    static let shared = NodService()

    struct Noted: Equatable {
        var count: Int
        var at: Date
    }

    /// Es kommt Bewegung an, und die Stimme ist an. Nur dann fragt sie.
    private(set) var ready = false
    /// Die Frage, die gerade offen ist
    private(set) var ask: NodFlow.Ask?
    /// Gerade mit einem Nicken eingetragen
    private(set) var noted: Noted?
    /// iOS lässt Ascend die Bewegung der AirPods nicht lesen
    private(set) var denied = false

    /// Beim Ausprobieren: was erkannt wurde, und wie der Kopf gerade steht: nach vorn, zur Seite, Blick
    @ObservationIgnored var onMove: ((NodReader.Move) -> Void)?
    @ObservationIgnored var onPose: ((Double, Double, Double) -> Void)?
    /// Die Uhr für alle Fristen
    @ObservationIgnored var time: () -> Double = { ProcessInfo.processInfo.systemUptime }

    @ObservationIgnored private let sensor: HeadSensor
    @ObservationIgnored private var flow = NodFlow()
    @ObservationIgnored private var workout: Workout?
    @ObservationIgnored private var seen: Coach.Beat?
    @ObservationIgnored private var clock: Timer?
    /// Ein Training ist offen
    @ObservationIgnored private var running = false
    /// Die Seite zum Ausprobieren ist offen
    @ObservationIgnored private var trying = false
    @ObservationIgnored private var listening = false
    @ObservationIgnored private var reader = NodReader()
    /// Zuletzt etwas gehört, zuletzt darum gebeten, und wie viel seitdem ankam
    @ObservationIgnored private var last = (heard: -Double.infinity, asked: 0.0, count: 0)
    /// Die Zahl, die zuletzt am Bildschirm stand. Steht dort eine andere, hast du sie selbst verstellt.
    @ObservationIgnored private var shown = 0
    /// Was vor der Frage geplant war
    @ObservationIgnored private var planned: Int?
    @ObservationIgnored private var fit = PostureFit()
    @ObservationIgnored private var gaze = (last: Double?.none, now: 0.0)

    private var coach: CoachService { .shared }
    private var store: AppStore { .shared }

    private init() {
        sensor = Demo.nodder ?? AirPods()
        sensor.onSample = { [weak self] in self?.take($0) }
        EarTone.shared.talks = { [weak self] in self?.voice($0) }
        CoachService.shared.changed = { [weak self] in self?.check() }
    }

    // MARK: An und aus

    /// Das Training ist offen
    func begin() {
        guard !running else { return }
        running = true
        seen = nil
        noted = nil
        flow = NodFlow(store.data.fit)
        Demo.hurry(&flow)
        check()
    }

    func end() {
        running = false
        workout = nil
        check()
    }

    /// Nur mit Stimme und Kopfhörern. Nach der Bewegung fragt iOS nie mitten im Training, das macht die Seite zum Ausprobieren.
    private var wanted: Bool {
        running && store.data.settings.nod != false && coach.speaks && (EarTone.shared.inEar || Demo.isOn) && sensor.asked && !sensor.denied
    }

    private func check() {
        let on = trying || wanted
        if denied != sensor.denied { denied = sensor.denied }
        if on != listening {
            listening = on
            if on {
                last = (-.infinity, time(), 0)
                sensor.start()
            } else {
                sensor.stop()
            }
        }
        if !wanted { mute() }
        if on, clock == nil {
            clock = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in MainActor.assumeIsolated { NodService.shared.beat() } }
            clock?.tolerance = 0.05
        } else if !on {
            clock?.invalidate()
            clock = nil
        }
    }

    /// Ab jetzt zählt nur noch Tippen
    private func mute() {
        guard ready || ask != nil else { return }
        ready = false
        flow.stop(time())
        show()
    }

    // MARK: Was gerade dran ist

    /// Bei jedem neuen Satz und jeder Pause, nach dem Coach. Kommt dasselbe zweimal, passiert nichts.
    func follow(_ w: Workout) {
        workout = w
        let b = Coach.Beat(w)
        guard running, b != seen else { return }
        seen = b
        if ready { enter(w) }
    }

    private func enter(_ w: Workout) {
        let t = time()
        planned = nil
        shown = w.reps
        switch w.phase {
        case .set: run(flow.begin(.init(w), t), w)
        case let .rest(until, _): flow.rest(until: t + until.timeIntervalSinceNow, t)
        case .holding, .finish: flow.stop(t)
        }
        show()
    }

    private func run(_ list: [NodFlow.Out], _ w: Workout) {
        for o in list {
            switch o {
            case let .say(text): coach.tell(text)
            case let .log(n):
                guard w.phase == .set else { break }
                planned = nil
                w.reps = n
                w.completeSet(n)
                noted = Noted(count: n, at: Date())
                moved(w, Coach.noted(n))
            case .hold:
                w.startHold()
                moved(w)
            case .go:
                w.endRest()
                moved(w)
            }
        }
    }

    /// Hier ist das Training weitergegangen, ohne dass jemand getippt hat. Bei gesperrtem iPhone merkt die Ansicht das erst später.
    private func moved(_ w: Workout, _ first: String? = nil) {
        store.update { $0.draft = w.draft }
        if UIApplication.shared.applicationState == .background { store.save() }
        coach.follow(w, first: first)
        follow(w)
    }

    /// Die Zahl am Bildschirm zählt mit, wenn du den Kopf schüttelst. Ohne Antwort steht danach wieder die geplante da.
    private func show() {
        guard let w = workout else { if ask != nil { ask = nil }; return }
        if let a = flow.ask, a.kind != .go {
            if planned == nil { planned = w.reps }
            if w.reps != a.count { w.reps = a.count }
            shown = a.count
        } else if let p = planned {
            planned = nil
            if w.phase == .set { w.reps = p }
            shown = w.reps
        }
        if ask != flow.ask { ask = flow.ask }
    }

    /// Selbst am Bildschirm verstellt?
    private func touched(_ w: Workout) {
        guard w.reps != shown else { return }
        shown = w.reps
        if planned != nil { planned = w.reps }
        flow.set(count: w.reps)
    }

    // MARK: Bewegung

    private func take(_ s: HeadSample) {
        let t = time()
        last.heard = t
        last.count += 1
        if trying { play(s) }
        guard wanted, last.count > 8 else { return }
        if !ready {
            ready = true
            if let w = workout { enter(w) }
        }
        guard let w = workout else { return }
        touched(w)
        run(flow.add(s, t), w)
        show()
    }

    private func beat() {
        let t = time()
        if listening, t - max(last.heard, last.asked) > 10 {
            // Kommt lange nichts, hilft manchmal ein neuer Anlauf
            last.asked = t
            sensor.renew()
        }
        if denied != sensor.denied { check() }
        if ready, t - last.heard > 3 { mute(); last.count = 0 }
        guard ready, let w = workout else { return }
        // Bei gesperrtem iPhone zeichnet niemand die Uhr, dann zählt sie hier. Ist die Ansicht da, war sie schneller.
        switch w.phase {
        case let .rest(until, _) where until.timeIntervalSinceNow < -0.7:
            w.endRest()
            moved(w)
        case let .holding(until) where until.timeIntervalSinceNow < -0.7:
            w.completeSet()
            moved(w)
        default: break
        }
        touched(w)
        run(flow.tick(t), w)
        show()
    }

    private func voice(_ on: Bool) { flow.voice(on, time()) }

    // MARK: Ausprobieren

    /// Hier darf iOS nach der Bewegung fragen. Die Haltung macht so lange Pause.
    func attempt(_ on: Bool) {
        guard trying != on else { return }
        trying = on
        PostureService.shared.hold(on)
        // Die leise Spur holt die AirPods an dieses iPhone, und der Ton beim Haken stört deine Musik nicht
        if on { EarTone.shared.start(.coach) } else { EarTone.shared.stop(.coach) }
        fit = store.data.fit ?? PostureFit()
        reader = NodReader(store.data.fit)
        gaze = (nil, 0)
        check()
        if !on { (onMove, onPose) = (nil, nil) }
    }

    /// Kommen gerade Werte an?
    var feels: Bool { time() - last.heard < 1.5 }

    private func play(_ s: HeadSample) {
        for m in reader.add(s) { onMove?(m) }
        let a = fit.angle(s.gravity)
        // Kehrt langsam zur Mitte zurück, denn die Blickrichtung wandert mit der Zeit
        if let l = gaze.last { gaze.now = max(-60, min(60, (gaze.now + atan2(sin(s.yaw - l), cos(s.yaw - l)) * 180 / .pi) * 0.997)) }
        gaze.last = s.yaw
        onPose?(a.front, a.side, gaze.now)
    }
}
