import ActivityKit
import AlarmKit
import AppIntents
import Observation
import SwiftUI

/// Trägt den Wecker bei iOS ein. Klingeln tut das iPhone selbst, auch wenn Ascend gar nicht läuft.
@MainActor
@Observable
final class AlarmService {
    static let shared = AlarmService()

    enum Access { case unasked, allowed, denied }

    private(set) var access = Access.unasked
    /// Was wirklich bei iOS steht, das Nächste zuerst
    private(set) var rings: [Wake.Ring] = []
    /// iOS hat einen Wecker nicht angenommen
    private(set) var trouble = false
    /// Offene Aufgabe, auch beim Ausprobieren. Sie liegt über allem, bis sie geschafft ist.
    private(set) var duty: Wake.Duty?
    /// Geschafft, aber noch zu sehen
    @ObservationIgnored private var leaving = false
    @ObservationIgnored private var job: Task<Void, Never>?
    @ObservationIgnored private var dirty = false
    /// Klingelt gerade, soweit Ascend es mitbekommt
    @ObservationIgnored private var loud = false

    /// Für die Bilder steht alles so da, als hätte iOS es angenommen. Mit -alarm läuft es auch im Simulator echt.
    private static let real = !Demo.isOn || Demo.value("-alarm") != nil

    /// Sagt iOS Bescheid, wenn du ihn ausmachst? nil: noch nicht ausprobiert
    private var heard: Bool? {
        get { UserDefaults.standard.object(forKey: "wakeHeard") as? Bool }
        set { UserDefaults.standard.set(newValue, forKey: "wakeHeard") }
    }
    /// Wann iOS zuletzt Bescheid gesagt hat
    private var said: Date {
        get { UserDefaults.standard.object(forKey: "wakeSaid") as? Date ?? .distantPast }
        set { UserDefaults.standard.set(newValue, forKey: "wakeSaid"); heard = true }
    }
    /// Wann die Probe mit der Aufgabe klingelt
    private var drill: Date? {
        get { UserDefaults.standard.object(forKey: "wakeDrill") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "wakeDrill") }
    }

    // MARK: Erlaubnis

    private func look() {
        guard Self.real else { access = .allowed; return }
        switch AlarmManager.shared.authorizationState {
        case .authorized: access = .allowed
        case .denied: access = .denied
        default: access = .unasked
        }
    }

    /// Fragt nur beim ersten Mal
    func allow() async -> Bool {
        if Self.real { _ = try? await AlarmManager.shared.requestAuthorization() }
        look()
        // Was schon eingestellt war, kommt jetzt gleich dazu
        if access == .allowed { sync() }
        return access == .allowed
    }

    // MARK: Abgleich

    /// Nach jeder Änderung und bei jeder Gelegenheit im Hintergrund. Was schon stimmt, bleibt unangetastet.
    func sync() {
        dirty = true
        guard job == nil else { return }
        job = Task {
            while dirty {
                dirty = false
                await match()
            }
            job = nil
        }
    }

    /// Im Hintergrund kann die App gleich wieder schlafen. Vorher muss alles bei iOS stehen.
    func settled() async { await job?.value }

    private func match() async {
        let app = AppStore.shared
        // Sind die Daten noch nicht lesbar, würde das alle Wecker löschen
        guard app.loaded else { return }
        look()
        let want = Wake.rings(app.data, now: Demo.now, heard: heard)
        guard Self.real else { rings = want.filter { $0.kind != .again }; return }
        // Die Sonne geht vor dem nächsten Klingeln auf
        defer { LampService.shared.plan(Wake.next(app.data, now: Date()).flatMap { n in Wake.steps(app.data, on: n.day).contains(.light) ? Bedtime.date(n.hour, n.day) : nil }) }
        let w = app.data.settings.wake, on = w.map { $0.work || $0.free || $0.once != nil } ?? false
        // Eingeschaltet, aber nie gefragt: zum Beispiel aus einer Sicherung auf einem neuen iPhone
        if on, access == .unasked, UIApplication.shared.applicationState == .active {
            _ = try? await AlarmManager.shared.requestAuthorization()
            look()
        }
        guard access == .allowed, let all = try? AlarmManager.shared.alarms else { rings = []; return }
        verify(all)
        let now = Date(), have = all.compactMap { Wake.Ring($0.id) }, loud = all.filter { $0.state == .alerting }.compactMap { Wake.Ring($0.id) }
        let open = Wake.duty(app.data, now: now)
        // Eben fällig heißt: iOS setzt gerade an. Das darf der Abgleich nicht wegnehmen.
        // Was erst noch kommt, schon. Sonst klingelt er auch dann, wenn du ihn eine halbe Minute vorher ausgeschaltet hast.
        let c = Wake.change(want: want, have: have, ringing: loud + have.filter { (-1..<60).contains(now.timeIntervalSince($0.at)) }, open: open != nil)
        for r in c.drop { try? AlarmManager.shared.cancel(id: r.id) }
        var failed = false
        for r in c.add where !(await plan(r)) { failed = true }
        // Die Aufgabe ist offen, aber nichts weckt dich mehr
        if open != nil, loud.isEmpty, !have.contains(where: { $0.kind != .test && $0.at.timeIntervalSince(now) > -60 && $0.at < open!.ends }) {
            _ = await plan(Wake.Ring(.again, now.addingTimeInterval(Wake.again)))
        }
        trouble = failed
        read()
    }

    /// Ist er aus, ohne dass iOS etwas gesagt hat? Dann muss künftig alles vorher feststehen.
    private func verify(_ all: [Alarm]) {
        let now = Date(), last = [drill, Wake.duty(AppStore.shared.data, now: now)?.since].compactMap { $0 }.filter { now.timeIntervalSince($0) > 8 }.max()
        guard let at = last, said < at, !all.contains(where: { a in Wake.Ring(a.id).map { $0.at == at } ?? false }), heard != false else { return }
        PostureLog.shared.add("Wecker: iOS sagt beim Ausmachen nicht Bescheid")
        heard = false
        dirty = true
    }

    private func read() {
        guard Self.real else { return }
        rings = ((try? AlarmManager.shared.alarms) ?? []).compactMap { Wake.Ring($0.id) }.filter { $0.kind != .test && $0.kind != .again }.sorted { $0.at < $1.at }
    }

    /// Solange Ascend läuft, auch im Hintergrund: Klingelt er, geht das Licht an. Verstummt er, ohne dass iOS etwas sagt, klingelt er trotzdem gleich wieder.
    func follow() async {
        guard Self.real else { return }
        for await all in AlarmManager.shared.alarmUpdates {
            read()
            check()
            let now = all.contains { $0.state == .alerting && Wake.Ring($0.id) != nil }
            guard now != loud else { continue }
            loud = now
            if now { Task { await light() } } else { Task { await hushed() } }
        }
    }

    /// Ist er aus, ohne dass iOS es über den Knopf gemeldet hat?
    private func hushed() async {
        // Meistens kommt die Meldung einen Moment später
        try? await Task.sleep(for: .seconds(1.5))
        guard !loud, Date().timeIntervalSince(said) > 5, let u = duty, !leaving, Date().timeIntervalSince(held) > 5 else { return }
        PostureLog.shared.add("Wecker verstummt, ohne dass iOS Bescheid sagt")
        await rearm(Wake.again)
        if u.easy { await light() }
    }

    /// Lampe an. Mehr als Licht ist nicht zu tun? Dann ist damit alles geschafft.
    private func light() async {
        let real = duty?.kind != .early
        guard real, await LampService.shared.wake(), let u = duty, u.easy, !loud else { return }
        await finish()
        close()
    }

    // MARK: Klingeln

    private func plan(_ r: Wake.Ring) async -> Bool {
        do {
            _ = try await AlarmManager.shared.schedule(id: r.id, configuration: Self.setup(r))
            return true
        } catch {
            PostureLog.shared.add("Wecker nicht angenommen: \(error)")
            return false
        }
    }

    private static func setup(_ r: Wake.Ring) -> AlarmManager.AlarmConfiguration<WakeInfo> {
        // Die Probe läuft ab wie an einem Morgen zuhause oder bei Papa, je nachdem, wo du gerade bist
        let steps = Wake.steps(AppStore.shared.data, on: Day(r.at)), b = Wake.banner(r.kind, r.kind == .wake ? [] : steps)
        // Schlummern gibt es nicht. Der zweite Knopf führt direkt zur Aufgabe.
        let more = b.button.map { AlarmButton(text: LocalizedStringResource(stringLiteral: $0), textColor: .white, systemImageName: b.icon) }
        let title = LocalizedStringResource(stringLiteral: b.title), alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: title, secondaryButton: more, secondaryButtonBehavior: more == nil ? nil : .custom)
        } else {
            alert = AlarmPresentation.Alert(title: title, stopButton: AlarmButton(text: "Aus", textColor: .white, systemImageName: "stop.fill"), secondaryButton: more, secondaryButtonBehavior: more == nil ? nil : .custom)
        }
        let second: (any LiveActivityIntent)? = more == nil ? nil : DoTask(r)
        return AlarmManager.AlarmConfiguration(
            countdownDuration: nil, schedule: .fixed(r.at),
            attributes: AlarmAttributes(presentation: AlarmPresentation(alert: alert), metadata: WakeInfo(), tintColor: Ink.gain),
            stopIntent: StopWake(r), secondaryIntent: second, sound: .default)
    }

    /// Klingelt in ein paar Sekunden zur Probe. Mit Aufgabe läuft alles ab wie am Morgen, nur schneller.
    func test(after seconds: Double) async -> Bool {
        guard await allow() else { return false }
        guard Self.real else { return true }
        let r = Wake.Ring(.test, Date().addingTimeInterval(seconds))
        if !Wake.steps(AppStore.shared.data, on: Day(r.at)).isEmpty {
            drill = r.at
            // Falls iOS beim Ausmachen nichts sagt, klingelt es trotzdem nochmal
            if heard != true { _ = await plan(Wake.Ring(.test, r.at.addingTimeInterval(60))) }
            Task {
                try? await Task.sleep(for: .seconds(seconds + 12))
                sync()
            }
        }
        return await plan(r)
    }

    /// Ausgemacht heißt: Du bist wach. Die Mitteilung vom Morgen kommt sofort, ohne auf die Fitbit zu warten.
    /// Mit Aufgabe gilt das erst, wenn sie geschafft ist.
    func stopped(_ id: UUID) async {
        let test = Wake.Ring(id)?.kind == .test
        said = Date()
        PostureLog.shared.add(test ? "Probe ausgemacht" : "Wecker ausgemacht")
        try? AlarmManager.shared.stop(id: id)
        check()
        guard let u = duty else {
            if !test { await up() }
            return
        }
        // Erst steht das nächste Klingeln, dann kommt die Lampe dran. So bleibt es auch dann nicht still, wenn sie nicht antwortet.
        await rearm(Wake.again)
        if !u.easy { Notifier.duty(u) }
        loud = false
        await light()
        if u.easy, let still = duty { Notifier.duty(still) }
    }

    // MARK: Aufgabe

    /// Ist gerade eine offen? Bei jedem Öffnen, bei jedem Klingeln und solange sie zu sehen ist
    func check() {
        guard !leaving, !Demo.isOn || Self.real else { return }
        look()
        let app = AppStore.shared, now = Date()
        var u: Wake.Duty?
        if let at = drill {
            let d = Wake.Duty(steps: Wake.steps(app.data, on: Day(at)), since: at, kind: .drill)
            if now >= d.ends || d.steps.isEmpty { drill = nil } else if now >= at { u = d }
        }
        if u == nil, app.loaded, access == .allowed { u = Wake.duty(app.data, now: now) }
        // Selbst angefangen: Das endet auch nur von selbst
        if u == nil, let mine = duty, mine.kind != .real, now < mine.ends, drill == nil { return }
        if u != duty { duty = u }
    }

    /// Von Hand: nur zum Ausprobieren, oder kurz vor dem Wecker schon richtig
    func start(_ u: Wake.Duty) { duty = u }

    /// Den Knopf für die Aufgabe auf dem Wecker angetippt, Ascend geht gerade auf
    func begin(_ id: UUID) async {
        (said, held) = (Date(), Date())
        try? AlarmManager.shared.stop(id: id)
        check()
        await rearm(Wake.calm)
        await light()
    }

    /// Zuletzt dabei gewesen
    @ObservationIgnored private var held = Date.distantPast

    /// Solange du dabei bist, klingelt iOS nicht dazwischen. Schläfst du dabei ein oder gehst weg, kommt es wieder.
    func hold() async {
        guard Self.real, duty != nil else { return }
        held = Date()
        await rearm(Wake.calm)
        for a in (try? AlarmManager.shared.alarms) ?? [] where a.state == .alerting && Wake.Ring(a.id) != nil { try? AlarmManager.shared.stop(id: a.id) }
    }

    /// Verschiebt das nächste Klingeln. Erst steht das neue, dann geht das alte weg, so ist immer eins da.
    private func rearm(_ seconds: Double) async {
        guard Self.real, let u = duty, u.kind != .early, u.kind == .real || drill != nil, let all = try? AlarmManager.shared.alarms else { return }
        let new = Wake.Ring(u.kind == .drill ? .test : .again, Date().addingTimeInterval(seconds))
        if new.at < u.ends, !(await plan(new)) { return }
        for r in waiting(all, u) where r != new { try? AlarmManager.shared.cancel(id: r.id) }
    }

    /// Was für diese Aufgabe noch klingeln würde
    private func waiting(_ all: [Alarm], _ u: Wake.Duty) -> [Wake.Ring] {
        all.filter { $0.state != .alerting }.compactMap { Wake.Ring($0.id) }.filter { $0.kind == (u.kind == .drill ? .test : .again) && $0.at < u.ends }
    }

    /// Geschafft oder für heute ausgelassen. Zu sehen ist sie noch, bis `close` kommt.
    func finish(skipped: Bool = false) async {
        guard let u = duty, !leaving else { return }
        leaving = true
        Notifier.undone()
        if Self.real, let all = try? AlarmManager.shared.alarms {
            for r in waiting(all, u) { try? AlarmManager.shared.cancel(id: r.id) }
            for a in all where a.state == .alerting && Wake.Ring(a.id) != nil { try? AlarmManager.shared.stop(id: a.id) }
        }
        drill = nil
        guard u.kind != .drill else { return }
        PostureLog.shared.add(skipped ? "Aufgabe ausgelassen" : "Aufgabe geschafft")
        AppStore.shared.update { $0.tasked = Day(Demo.now) }
        AppStore.shared.save()
        await up()
    }

    func close() {
        (leaving, duty) = (false, nil)
        if drill != nil { drill = nil }
        check()
    }

    /// Der Wecker von heute ist aus, aber iOS hat nichts gesagt. Das passiert, wenn du ihn wegwischst, statt auf den Knopf zu tippen.
    func over() -> Bool {
        let now = Date()
        guard Self.real, access == .allowed, Wake.duty(AppStore.shared.data, now: now) == nil, let h = Wake.hour(AppStore.shared.data, on: Day(now)), let all = try? AlarmManager.shared.alarms else { return false }
        let since = now.timeIntervalSince(Bedtime.date(h, Day(now)))
        return since > 0 && since < 3 * 3600 && !all.contains { a in Wake.Ring(a.id).map { $0.kind != .test && $0.at <= now } ?? false }
    }

    /// Wach: Der Morgen fängt an
    func up() async {
        read()
        await AppStore.shared.tell(rose: true)
        sync()
        await settled()
    }
}

/// Mehr als Titel und Knöpfe braucht die Anzeige nicht
struct WakeInfo: AlarmMetadata {}

struct StopWake: LiveActivityIntent {
    static let title: LocalizedStringResource = "Wecker aus"
    static let isDiscoverable = false
    /// Läuft im Hintergrund, auch bei gesperrtem iPhone, ohne dass Ascend aufgeht
    static let supportedModes: IntentModes = .background
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Kennung") var ring: String

    init() {}
    init(_ r: Wake.Ring) { ring = r.id.uuidString }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: ring) { await AlarmService.shared.stopped(id) }
        return .result()
    }
}

/// Der zweite Knopf auf dem Wecker öffnet Ascend gleich bei der Aufgabe
struct DoTask: LiveActivityIntent {
    static let title: LocalizedStringResource = "Aufgabe vom Wecker"
    static let isDiscoverable = false
    static let openAppWhenRun = true

    @Parameter(title: "Kennung") var ring: String

    init() {}
    init(_ r: Wake.Ring) { ring = r.id.uuidString }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: ring) { await AlarmService.shared.begin(id) }
        return .result()
    }
}
