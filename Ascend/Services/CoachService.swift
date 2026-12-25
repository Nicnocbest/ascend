import AVFoundation
import Observation
import UIKit

/// Die Stimme im Training. Spricht auch weiter, wenn du das iPhone sperrst: Eine unhörbar leise Spur hält Ascend dann wach, wie bei der Haltung.
@MainActor
@Observable
final class CoachService {
    static let shared = CoachService()

    /// Ein Satz, der noch kommt. set: Damit fängt dieser Satz im Training an.
    private struct Due {
        var at: Date
        var text: String
        var set: Coach.Beat.Place?
    }

    /// Training oder Übungen sind gerade offen
    private(set) var running = false
    private(set) var inEar = false
    /// Mit Kopfhörern von allein. Ohne sie nur, wenn du sie im Training selbst einschaltest, sonst wäre plötzlich eine Stimme im Raum.
    var speaks: Bool { AppStore.shared.data.settings.coach ?? inEar }

    @ObservationIgnored private let tone = EarTone.shared
    /// Das Nächste vorn
    @ObservationIgnored private var plan: [Due] = []
    @ObservationIgnored private var clock: Task<Void, Never>?
    /// Dieser Satz ist schon angesagt, zum Beispiel bei gesperrtem iPhone am Ende der Pause
    @ObservationIgnored private var told: Coach.Beat.Place?
    @ObservationIgnored private var greeted = false

    private init() {
        NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { CoachService.shared.plugged() }
        }
    }

    // MARK: An und aus

    func begin() {
        guard !running else { return }
        (running, greeted, told) = (true, false, nil)
        plugged()
    }

    func end() {
        guard running else { return }
        running = false
        plan = []
        clock?.cancel()
        tone.quiet()
        tone.stop(.coach)
    }

    /// Der Knopf oben im Training
    func toggle() {
        let on = !speaks
        AppStore.shared.update { $0.settings.coach = on }
        ready()
        if on { say("Stimme an.") } else { tone.quiet() }
    }

    private func plugged() {
        guard running else { return }
        let now = tone.inEar
        if now != inEar { inEar = now }
        ready()
    }

    /// Die leise Spur braucht es nur, solange auch jemand spricht
    private func ready() {
        if running, speaks { tone.start(.coach) } else { tone.stop(.coach) }
    }

    // MARK: Was gerade dran ist

    /// Bei jedem neuen Satz und jeder Pause
    func follow(_ w: Workout) {
        begin()
        ready()
        // Was genau jetzt fällig war, kommt noch. Alles andere gehört zu dem, was vorbei ist, auch wenn sie noch mitten im Satz steckt.
        if let d = plan.first, d.at.timeIntervalSinceNow < 1 { say(d.text, after: 0.4); told = d.set ?? told } else { tone.quiet() }
        plan = []
        clock?.cancel()
        let now = Date(), place = Coach.Beat(w).place
        switch w.phase {
        case .set:
            if told != place { say(greeted ? Coach.set(w) : Coach.hello(w)) }
            (greeted, told) = (true, place)
        case let .rest(until, total):
            let left = until.timeIntervalSince(now)
            if left > 0 { plan(Coach.rest(w, left, fresh: left > Double(total) - 2), now, place) }
        case let .holding(until):
            plan(Coach.hold(until.timeIntervalSince(now)), now)
        case .finish:
            say(Coach.done(w), after: 0.6)
        }
    }

    /// Beim Aufwärmen und bei den Übungen für die Haltung
    func step(_ s: Warmup.Step) {
        begin()
        tone.quiet()
        say(Coach.step(s), after: 0.3)
    }

    // MARK: Uhr

    /// set: Der letzte Satz davon sagt diesen Satz im Training an
    private func plan(_ lines: [Coach.Line], _ now: Date, _ set: Coach.Beat.Place? = nil) {
        plan = lines.enumerated().map { i, l in Due(at: now.addingTimeInterval(l.after), text: l.text, set: i == lines.count - 1 ? set : nil) }
        clock = Task {
            while let next = plan.first {
                try? await Task.sleep(for: .seconds(max(0, next.at.timeIntervalSinceNow)))
                guard !Task.isCancelled else { return }
                plan.removeFirst()
                // Hat iOS Ascend zwischendurch schlafen gelegt, ist der Satz längst vorbei
                if next.at.timeIntervalSinceNow > -3 { say(next.text); told = next.set ?? told }
            }
            // Training vergessen: Dann soll es nicht die ganze Nacht laufen
            try? await Task.sleep(for: .seconds(900))
            if !Task.isCancelled, UIApplication.shared.applicationState == .background { tone.stop(.coach) }
        }
    }

    private func say(_ text: String, after: Double = 0) {
        guard running, speaks, !text.isEmpty else { return }
        tone.coach(text, after: after)
    }
}
