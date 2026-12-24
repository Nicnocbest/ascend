import Foundation
import Observation
import UIKit

/// Misst über die AirPods, wie weit dein Kopf nach vorn kippt, und warnt dich im Ohr. Läuft weiter, wenn du das iPhone sperrst oder andere Apps nutzt.
@MainActor
@Observable
final class PostureService {
    enum Phase: Equatable {
        case off
        /// Die AirPods senden noch nichts
        case waiting
        case on
        case paused(Date)
    }

    static let shared = PostureService()

    private(set) var phase = Phase.off
    private(set) var state = PostureGuard.State.good
    /// Neigung nach vorn in Grad
    private(set) var angle = 0
    /// Sekunden bis zur Warnung
    private(set) var left = 0
    /// So lange bist du schon am Stück gerade, in Sekunden. Kurz nach unten schauen zählt nicht als Unterbrechung.
    private(set) var streak = 0.0
    /// Gemessen, aber noch nicht gespeichert
    private(set) var fresh = PostureDay()
    /// Beim Trainieren kippt der Kopf ständig nach vorn. Das ist nicht krumm, deshalb wird so lange nicht gemessen.
    private(set) var held = false
    /// iOS lässt Ascend die Bewegung der AirPods nicht lesen
    private(set) var denied = false

    /// Bewegt die Figur, solange die Seite offen ist: nach vorn, zur Seite, Blick
    @ObservationIgnored var onPose: ((Double, Double, Double) -> Void)?
    @ObservationIgnored let tone = EarTone()
    @ObservationIgnored private let sensor: HeadSensor
    @ObservationIgnored private var watch = PostureGuard()
    @ObservationIgnored private var fit = PostureFit()
    @ObservationIgnored private var clock: Timer?
    @ObservationIgnored private var beats = 0
    @ObservationIgnored private var heard = Date.distantPast
    @ObservationIgnored private var since = Date()
    /// Seit der letzten Sekunde gemessen
    @ObservationIgnored private var drops = PostureDay()
    /// Wie `streak`, aber bei jeder Messung. Angezeigt wird nur einmal pro Sekunde.
    @ObservationIgnored private var run = 0.0
    /// Zu diesem Tag gehört, was noch nicht gespeichert ist
    @ObservationIgnored private var day = Day.today
    @ObservationIgnored private var lastYaw: Double?
    @ObservationIgnored private var gaze = 0.0
    // Einmessen
    @ObservationIgnored private var fitting = false
    @ObservationIgnored private var trial: PostureFit?
    @ObservationIgnored private var bag: [Vec]?
    /// Gerade ist Krummsitzen dran. Danach richtet sich im Simulator die gespielte Bewegung.
    @ObservationIgnored var slump = false

    private var store: AppStore { .shared }
    var rules: PostureRules { store.data.settings.posture ?? PostureRules() }
    var active: Bool { phase != .off }
    /// Ab so viel Grad wird gewarnt
    var limit: Double { (store.data.fit ?? PostureFit()).limit(rules.strict) }

    private init() {
        sensor = Demo.head ?? AirPods()
        sensor.onSample = { [weak self] in self?.take($0) }
        // Im Hintergrund kann iOS die App jederzeit beenden, deshalb nicht erst auf die nächste Minute warten
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { _ in
            MainActor.assumeIsolated { PostureService.shared.keep() }
        }
    }

    /// Gespeichertes und das, was gerade dazukommt
    func today(_ data: AppData, _ today: Day) -> PostureDay {
        var x = Posture.day(data, today)
        x.add(fresh)
        return x
    }

    // MARK: Ablauf

    func start() {
        denied = sensor.denied
        guard !denied else { return }
        load()
        watch.reset()
        (state, streak, angle, left, run) = (.good, 0, 0, 0, 0)
        phase = .waiting
        since = Date()
        tone.start()
        tick(true)
        if !held { sensor.start() }
        if rules.notice, !Demo.isOn { Task { _ = await Notifier.allow() } }
    }

    func stop() {
        settle()
        keep()
        phase = .off
        rest()
        sensor.stop()
        tone.stop()
        tick(false)
    }

    func pause(_ minutes: Int) {
        settle()
        keep()
        sensor.stop()
        phase = .paused(Date().addingTimeInterval(Double(minutes) * 60))
        rest()
    }

    /// Training oder Übungen fangen an oder sind vorbei
    func hold(_ on: Bool) {
        guard held != on else { return }
        held = on
        guard phase == .on || phase == .waiting else { return }
        if on {
            settle()
            keep()
            sensor.stop()
            rest()
        } else {
            phase = .waiting
            since = Date()
            watch.reset()
            sensor.start()
        }
    }

    /// Einstellungen oder Einmessung haben sich geändert
    func load() {
        fit = store.data.fit ?? PostureFit()
        watch.limit = limit
        watch.delay = Double(rules.delay)
    }

    /// Die Figur setzt sich gerade hin
    private func rest() {
        (state, streak, angle, left, run) = (.good, 0, 0, 0, 0)
        lastYaw = nil
        gaze = 0
        onPose?(0, 0, 0)
        Notifier.unslouch()
    }

    private func tick(_ on: Bool) {
        if !on { clock?.invalidate(); clock = nil }
        guard on, clock == nil else { return }
        clock = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in MainActor.assumeIsolated { PostureService.shared.second() } }
        clock?.tolerance = 0.1
    }

    private func second() {
        beats += 1
        tone.check()
        switch phase {
        case .off: break
        case let .paused(until):
            if Date() >= until { tone.good(); start() }
        case .waiting:
            if sensor.denied {
                // Gerade erst abgelehnt
                denied = true
                stop()
            } else if held {
                since = Date()
            } else if Date().timeIntervalSince(since) > 600 {
                // Zehn Minuten ohne AirPods: Schluss, damit der Akku hält
                stop()
            }
        case .on:
            guard !held else { break }
            settle()
            if Date().timeIntervalSince(heard) > 2.5 {
                phase = .waiting
                since = Date()
                watch.reset()
                rest()
            }
        }
        if beats % 60 == 0 { keep() }
    }

    // MARK: Messen

    private func take(_ s: HeadSample) {
        heard = Date()
        bag?.append(s.gravity)
        let a = (trial ?? fit).angle(s.gravity)
        if let l = lastYaw {
            // Kehrt langsam zur Mitte zurück, denn die Blickrichtung wandert mit der Zeit
            gaze = max(-60, min(60, (gaze + atan2(sin(s.yaw - l), cos(s.yaw - l)) * 180 / .pi) * 0.997))
        }
        lastYaw = s.yaw
        if fitting {
            // Vor der ersten Messung ist noch nicht klar, was bei dir gerade ist
            onPose?(trial == nil && store.data.fit == nil ? 0 : a.front, a.side, gaze)
            return
        }
        guard !held else { return }
        if phase == .waiting { phase = .on }
        guard phase == .on else { return }
        let r = watch.add(s.t, a.front)
        if watch.state == .good { drops.good += r.seconds; run += r.seconds } else { drops.bent += r.seconds }
        if state != watch.state { state = watch.state }
        let d = Int(watch.angle.rounded()), n = Int(watch.left.rounded(.up))
        if d != angle { angle = d }
        if n != left { left = n }
        if let e = r.event { tell(e) }
        onPose?(watch.angle, a.side, gaze)
    }

    private func tell(_ e: PostureGuard.Event) {
        let r = rules
        switch e {
        case .warn, .again:
            if e == .warn {
                settle()
                fresh.warnings += 1
                (run, streak) = (0, 0)
            }
            if r.sound { tone.warn() }
            if r.buzz { tone.buzz() }
            if r.notice, UIApplication.shared.applicationState == .background { Notifier.slouch() }
        case .back:
            if r.praise { tone.good() }
            Notifier.unslouch()
        }
    }

    /// Was seit der letzten Sekunde dazukam. Um Mitternacht fängt ein neuer Tag an.
    private func settle() {
        guard drops.total > 0 else { return }
        if day != Day.today { keep() }
        streak = run
        drops.best = run
        fresh.add(drops)
        drops = PostureDay()
    }

    /// Einmal pro Minute und bei jedem Halt speichern
    private func keep() {
        if fresh != PostureDay() {
            guard store.loaded else { return }
            let mine = fresh, when = Demo.today ?? day
            fresh = PostureDay()
            store.update { Posture.add(mine, on: when, to: &$0) }
            if UIApplication.shared.applicationState == .background { store.save() }
        }
        day = Day.today
    }

    // MARK: Einmessen

    /// Läuft gerade eine Messung, wartet sie so lange
    func beginFit() {
        denied = sensor.denied
        settle()
        fitting = true
        heard = .distantPast
        if !denied { tone.start(); sensor.start() }
    }

    func endFit() {
        (fitting, trial, bag, slump) = (false, nil, nil, false)
        tone.hush()
        load()
        watch.reset()
        rest()
        switch phase {
        case .off: sensor.stop(); tone.stop()
        case .paused: sensor.stop()
        default: since = Date(); if held { sensor.stop() }
        }
    }

    /// Kommen gerade Werte an?
    var feels: Bool { Date().timeIntervalSince(heard) < 1.5 }

    func collect() { bag = [] }

    /// Mittelwert seit `collect`. nil, wenn zu wenig ankam.
    func collected() -> Vec? {
        defer { bag = nil }
        guard let b = bag, b.count >= 15 else { return nil }
        return b.reduce(Vec()) { $0 + $1 }.times(1 / Double(b.count))
    }

    /// Nach der ersten Messung macht die Figur beim Krummsitzen schon richtig mit
    func assume(_ straight: Vec) { trial = PostureFit(straight: straight, bent: straight) }

    func finishFit(_ straight: Vec, _ bent: Vec) {
        trial = nil
        store.update { $0.fit = PostureFit(straight: straight, bent: bent) }
        load()
    }
}

extension AppStore {
    /// Drei Minuten gegen das Krummsitzen sind geschafft
    func drilled() {
        let day = today
        update { Posture.add(PostureDay(drill: true), on: day, to: &$0) }
    }

    func setPosture(_ r: PostureRules) {
        update { $0.settings.posture = r }
        PostureService.shared.load()
    }
}
