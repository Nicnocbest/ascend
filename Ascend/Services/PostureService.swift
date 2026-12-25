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
    /// Du liegst, dann zählt nichts
    private(set) var flat = false
    /// iOS lässt Ascend die Bewegung der AirPods nicht lesen
    private(set) var denied = false

    /// Bewegt die Figur, solange die Seite offen ist: nach vorn, zur Seite, Blick
    @ObservationIgnored var onPose: ((Double, Double, Double) -> Void)?
    @ObservationIgnored let tone = EarTone.shared
    @ObservationIgnored private let sensor: HeadSensor
    @ObservationIgnored private var watch = PostureGuard()
    @ObservationIgnored private var fit = PostureFit()
    @ObservationIgnored private var clock: Timer?
    @ObservationIgnored private var beats = 0
    @ObservationIgnored private var heard = Date.distantPast
    /// Zuletzt um Werte gebeten
    @ObservationIgnored private var asked = Date.distantPast
    @ObservationIgnored private var since = Date()
    /// Seit dem letzten `settle` gemessen
    @ObservationIgnored private var drops = PostureDay()
    /// Wie `streak`, aber bei jeder Messung. Angezeigt wird nur einmal pro Sekunde.
    @ObservationIgnored private var run = 0.0
    /// Zu diesem Tag gehört, was noch nicht gespeichert ist
    @ObservationIgnored private var day = Day.today
    /// Ascend ist nicht zu sehen. Dann wird weiter gemessen und gewarnt, aber nichts gezeichnet, das spart Akku.
    @ObservationIgnored private var hidden = UIApplication.shared.applicationState == .background
    @ObservationIgnored private var lastYaw: Double?
    @ObservationIgnored private var gaze = 0.0
    // Einmessen
    @ObservationIgnored private var fitting = false
    @ObservationIgnored private var trial: PostureFit?
    @ObservationIgnored private var bag: [Vec]?
    /// Gerade ist Krummsitzen dran. Danach richtet sich im Simulator die gespielte Bewegung.
    @ObservationIgnored var slump = false
    /// Dann verschwindet die Mitteilung wieder
    @ObservationIgnored private var tidy: Date?
    /// Seit wann Ascend nicht zu sehen ist, und wie viel seitdem ankam
    @ObservationIgnored private var away: Date?
    @ObservationIgnored private var got = 0.0
    @ObservationIgnored private var grace = UIBackgroundTaskIdentifier.invalid
    /// Lange nichts von den AirPods gehört: Dann reicht ein Blick alle fünf Sekunden
    @ObservationIgnored private var idle = false
    @ObservationIgnored private let log = PostureLog.shared

    /// So lange bleibt die Mitteilung noch liegen, nachdem du dich aufgerichtet hast. Sonst ist sie weg, bevor du hinschaust.
    private static let stay = 20.0

    private var store: AppStore { .shared }
    var rules: PostureRules { store.data.settings.posture ?? PostureRules() }
    /// Misst von allein, sobald die AirPods drin sind
    var always: Bool { rules.always != false }
    /// Der Tag, für den du es selbst ausgemacht hast
    private(set) var skipped: Day? = UserDefaults.standard.string(forKey: "postureOff").flatMap { Day(iso: $0) } {
        didSet { UserDefaults.standard.set(skipped?.iso, forKey: "postureOff") }
    }
    var active: Bool { phase != .off }
    /// Läuft und ist nicht in der Pause
    private var measuring: Bool { phase == .on || phase == .waiting }
    /// Ab so viel Grad wird gewarnt
    var limit: Double { (store.data.fit ?? PostureFit()).limit(rules.strict) }
    /// Welches Licht auf der Figur liegt
    var look: BustStage.Look {
        guard phase == .on, !held, !flat else { return .idle }
        return state == .good ? .good : state == .bent ? .bent : .warned
    }

    private init() {
        sensor = Demo.head ?? AirPods()
        sensor.onSample = { [weak self] in self?.take($0) }
        sensor.onLink = { [weak self] in self?.linked($0) }
        tone.note = { [log] in log.add($0) }
        tone.moved = { [weak self] in self?.routed() }
        // Steht das noch da, hat iOS Ascend mittendrin beendet
        if UserDefaults.standard.bool(forKey: Self.live) { log.add("Ascend wurde beendet, während es gemessen hat") }
        UserDefaults.standard.set(false, forKey: Self.live)
        // Steht noch vom letzten Mal bereit, falls iOS Ascend beendet hat. Jetzt bist du ja wieder hier.
        Notifier.lost(false)
        let c = NotificationCenter.default
        // Noch ist Ascend vorn und darf Ton starten, im Hintergrund nicht mehr
        c.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: nil) { _ in MainActor.assumeIsolated { PostureService.shared.brace() } }
        c.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { _ in MainActor.assumeIsolated { PostureService.shared.hide() } }
        c.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: nil) { _ in MainActor.assumeIsolated { PostureService.shared.back() } }
        c.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: nil) { _ in MainActor.assumeIsolated { PostureService.shared.hide() } }
    }

    private static let live = "postureLive"

    private func brace() { if active, !held { tone.start() } }

    /// Ab hier kann iOS die App jederzeit beenden, deshalb gleich speichern
    private func hide() {
        hidden = true
        if active, !held {
            (away, got) = (Date(), 0)
            log.add("Ascend zu, Ton \(tone.runs ? "läuft" : "steht"), \(tone.inEar ? "Kopfhörer" : "keine Kopfhörer")")
            // Eine halbe Minute gibt iOS immer. Bis dahin muss der Ton sicher laufen.
            if grace == .invalid { grace = UIApplication.shared.beginBackgroundTask(withName: "Haltung") { MainActor.assumeIsolated { PostureService.shared.letGo() } } }
        }
        settle()
        keep()
        if active, held {
            // Bei offenem Training wird nichts gemessen, dafür muss Ascend nicht wach bleiben
            tone.stop()
        } else if active {
            // Die Kamera kann die Spur angehalten haben. Ohne sie würde iOS Ascend jetzt schlafen legen.
            tone.start()
        }
        leash()
        guard fitting else { return }
        // Mitten im Einmessen weggegangen: Eine laufende Messung geht mit den alten Werten weiter, sonst läuft nichts
        if measuring { resume() } else { sensor.stop() }
        if !active { tone.stop() }
    }

    /// Beendet iOS Ascend im Hintergrund, etwa nach einem langen Anruf, merkt das hier niemand mehr. Deshalb steht immer eine Mitteilung bereit, die alle zwei Minuten nach hinten rückt.
    /// Nur solange wirklich gemessen wird. Ohne AirPods im Ohr stört es niemanden.
    private func leash() { Notifier.lost(hidden && phase == .on && !held && rules.notice) }

    private func letGo() {
        guard grace != .invalid else { return }
        UIApplication.shared.endBackgroundTask(grace)
        grace = .invalid
    }

    private func back() {
        hidden = false
        letGo()
        if let a = away {
            let gone = Date().timeIntervalSince(a)
            log.add("Ascend wieder offen nach \(Int(gone)) s, davon \(Int(got)) s gemessen, Ton \(tone.runs ? "läuft" : "steht")")
            away = nil
        }
        leash()
        if fitting, !denied {
            tone.start()
            listen()
        }
        guard phase == .on, !held else { return }
        settle()
        show()
    }

    /// Gespeichertes und das, was gerade dazukommt
    func today(_ data: AppData, _ today: Day) -> PostureDay {
        var x = Posture.day(data, today)
        x.add(fresh)
        return x
    }

    // MARK: Ablauf

    /// Bei jedem Öffnen. iOS erlaubt den Start nur bei offener App, danach läuft es im Hintergrund weiter, auch wenn die AirPods erst später kommen.
    func auto() {
        guard always, phase == .off, !fitting, store.loaded, store.data.fit != nil, skipped != Day.today, !sensor.denied, !Demo.isOn || Demo.value("-always") != nil else { return }
        start()
    }

    /// Selbst beendet. Misst es sonst von allein, dann erst morgen wieder.
    func finish() {
        if always { skipped = Day.today }
        stop()
    }

    func start() {
        denied = sensor.denied
        guard !denied else { return }
        skipped = nil
        UserDefaults.standard.set(true, forKey: Self.live)
        log.add("Start\(tone.inEar ? "" : ", noch keine Kopfhörer")")
        keep()
        load()
        watch.reset()
        (state, streak, angle, left, run) = (.good, 0, 0, 0, 0)
        phase = .waiting
        since = Date()
        Notifier.unslouch()
        tone.start()
        tick(true)
        if !held { listen() }
        if rules.notice, !Demo.isOn { Task { _ = await Notifier.allow() } }
    }

    func stop() {
        if active { log.add("Beendet") }
        UserDefaults.standard.set(false, forKey: Self.live)
        settle()
        keep()
        phase = .off
        rest()
        sensor.stop()
        tone.stop()
        tick(false)
        leash()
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
        if !on, active { tone.start() }
        guard measuring else { return }
        if on {
            settle()
            keep()
            sensor.stop()
            rest()
        } else {
            phase = .waiting
            since = Date()
            watch.reset()
            listen()
        }
    }

    private func listen() {
        asked = Date()
        sensor.start()
    }

    /// Kommt länger nichts an, neu anfragen, falls iOS nach der ersten Erlaubnis oder nach dem Verbinden nicht von allein weitermacht
    private func nudge() {
        guard Date().timeIntervalSince(max(heard, asked)) > (tone.inEar ? 10 : 60) else { return }
        asked = Date()
        sensor.renew()
    }

    /// Die AirPods sind gerade gekommen oder gegangen
    private func linked(_ on: Bool) {
        guard active else { return }
        log.add(on ? "AirPods da" : "AirPods weg")
        if on { wake() }
    }

    /// Andere Ausgabe: Sind Kopfhörer dazugekommen, gleich nachsehen
    private func routed() {
        guard phase == .waiting, tone.inEar, Date().timeIntervalSince(asked) > 2 else { return }
        wake()
    }

    private func wake() {
        guard phase == .waiting, !held else { return }
        since = Date()
        asked = Date()
        tick(true)
        sensor.renew()
    }

    /// Einstellungen oder Einmessung haben sich geändert
    func load() {
        fit = store.data.fit ?? PostureFit()
        watch.limit = limit
        watch.delay = Double(rules.delay)
    }

    /// Die Figur setzt sich gerade hin
    private func rest() {
        (state, streak, angle, left, run, flat) = (.good, 0, 0, 0, 0, false)
        lastYaw = nil
        gaze = 0
        onPose?(0, 0, 0)
        tidy = nil
        Notifier.unslouch()
    }

    /// slow: Seit zehn Minuten sind keine AirPods da, dann reicht es seltener. Das spart Akku.
    private func tick(_ on: Bool, slow: Bool = false) {
        if !on || slow != idle { clock?.invalidate(); clock = nil }
        idle = on && slow
        guard on, clock == nil else { return }
        clock = Timer.scheduledTimer(withTimeInterval: slow ? 5 : 1, repeats: true) { _ in MainActor.assumeIsolated { PostureService.shared.second() } }
        clock?.tolerance = slow ? 1 : 0.1
    }

    private func second() {
        beats += 1
        tone.check()
        if let t = tidy, Date() >= t {
            tidy = nil
            Notifier.unslouch()
        }
        if let a = away, grace != .invalid, Date().timeIntervalSince(a) > 20 { letGo() }
        switch phase {
        case .off: break
        case let .paused(until):
            if Date() >= until {
                start()
                if denied { stop() } else { tone.good() }
            }
        case .waiting:
            if sensor.denied {
                // Gerade erst abgelehnt
                denied = true
                stop()
            } else if held {
                since = Date()
            } else if Date().timeIntervalSince(since) > 600, !always {
                // Zehn Minuten ohne AirPods: Schluss, damit der Akku hält
                stop()
                if rules.notice, hidden { Notifier.gone() }
            } else if Date().timeIntervalSince(since) > 600, ProcessInfo.processInfo.isLowPowerModeEnabled {
                log.add("Stromsparmodus und keine AirPods, Schluss bis zum nächsten Öffnen")
                stop()
            } else {
                if Date().timeIntervalSince(since) > 600, !idle { tick(true, slow: true) }
                nudge()
            }
        case .on:
            guard !held else { break }
            if !hidden { settle() }
            if Date().timeIntervalSince(heard) > 2.5 {
                log.add("Keine Werte mehr\(hidden ? ", Ascend ist zu" : "")")
                settle()
                phase = .waiting
                since = Date()
                watch.reset()
                rest()
                leash()
            }
        }
        let midnight = day != Day.today
        if midnight || beats % 120 == 0 {
            settle()
            keep()
            leash()
        }
        // Der neue Tag fängt auch bei der längsten Strecke von vorn an
        if midnight { (run, streak) = (0, 0) }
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
        if phase == .waiting {
            phase = .on
            tick(true)
            leash()
            log.add("Werte kommen an\(hidden ? ", Ascend ist zu" : "")")
        }
        guard phase == .on else { return }
        let r = watch.add(s.t, a.front, a.side)
        if hidden { got += r.seconds }
        if watch.flat {
            if !flat {
                flat = true
                show()
                Notifier.unslouch()
            }
            if !hidden { onPose?(a.front, a.side, gaze) }
            return
        }
        if flat { flat = false }
        if watch.state == .good { drops.good += r.seconds; run += r.seconds } else { drops.bent += r.seconds }
        if let e = r.event { tell(e) }
        guard !hidden else { return }
        show()
        onPose?(watch.angle, a.side, gaze)
    }

    /// Nur setzen, was sich geändert hat, sonst zeichnet die Seite bei jeder Messung neu
    private func show() {
        let a = Int(watch.angle.rounded()), n = Int(watch.left.rounded(.up))
        if state != watch.state { state = watch.state }
        if a != angle { angle = a }
        if n != left { left = n }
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
            // Auch in der offenen App, wenn gerade eine andere Seite zu sehen ist
            let card = r.notice && (hidden || onPose == nil)
            tidy = nil
            if card { Notifier.slouch(watch.angle, buzz: r.buzz) }
            // Bei „Nicht stören“ kommt die Mitteilung vielleicht nicht durch, dann vibriert Ascend selbst. Kommt sie doch, fällt beides zusammen.
            if r.buzz, !card || hidden { tone.buzz() }
            log.add("Warnung bei \(Int(watch.angle.rounded()))°\(card ? ", mit Mitteilung" : "")\(r.sound && !tone.inEar ? ", ohne Ton, keine Kopfhörer" : "")")
        case .back:
            if r.praise { tone.good() }
            tidy = Date().addingTimeInterval(Self.stay)
        }
    }

    /// Was seit dem letzten Mal dazukam
    private func settle() {
        guard drops.total > 0 else { return }
        streak = run
        drops.best = run
        fresh.add(drops)
        drops = PostureDay()
    }

    /// Alle zwei Minuten und bei jedem Halt speichern
    private func keep() {
        if fresh != PostureDay() {
            guard store.loaded else { return }
            let mine = fresh, when = Demo.today ?? day
            fresh = PostureDay()
            store.update { Posture.add(mine, on: when, to: &$0) }
            if hidden { store.save() }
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
        if !denied { tone.start(); listen() }
    }

    /// Nochmal von vorn. Bis das fertig ist, zählt nichts.
    func refit() {
        settle()
        fitting = true
    }

    /// Eine laufende Messung geht weiter, auch wenn die Seite zum Einmessen noch offen ist
    private func resume() {
        (fitting, trial, bag) = (false, nil, nil)
        load()
        watch.reset()
    }

    func endFit() {
        settle()
        (fitting, trial, bag, slump) = (false, nil, nil, false)
        tone.hush()
        load()
        watch.reset()
        rest()
        switch phase {
        case .off:
            sensor.stop()
            tone.stop()
            auto()
        case .paused: sensor.stop()
        default: since = Date(); if held { sensor.stop() }
        }
    }

    /// Kommen gerade Werte an? Vielleicht hast du die Frage nach der Bewegung auch gerade abgelehnt.
    func feels() -> Bool {
        if denied != sensor.denied { denied = sensor.denied }
        if !denied { nudge() }
        return Date().timeIntervalSince(heard) < 1.5
    }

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
        if measuring { resume() } else { load() }
    }
}

extension AppStore {
    /// Drei Minuten gegen das Krummsitzen sind geschafft
    func drilled() {
        let day = today
        update { Posture.add(PostureDay(drill: true), on: day, to: &$0) }
    }

    func setPosture(_ r: PostureRules) {
        let s = PostureService.shared, was = s.always
        update { $0.settings.posture = r }
        s.load()
        // Gerade ein- oder ausgeschaltet
        if s.always, !was { s.auto() } else if was, !s.always, s.phase == .waiting { s.stop() }
    }
}
