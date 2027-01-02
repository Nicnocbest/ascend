import Foundation
import Observation
import UIKit

/// Hält alle Daten und speichert sie auf dem Gerät. Nichts verlässt das iPhone.
@MainActor
@Observable
final class AppStore {
    static let shared = AppStore()

    private(set) var data: AppData
    private(set) var today: Day
    /// Kurze Meldung, wenn Speichern oder Laden schiefgeht
    var problem: String?
    /// Der Trainingsbildschirm ist offen. Dann entscheidest du dort, was mit dem Training passiert.
    @ObservationIgnored var training = false

    @ObservationIgnored private var pending: Task<Void, Never>?
    /// Die Datei ist gelesen, oder es gab noch keine. Vorher wird nichts geschrieben, sonst wären alle Daten weg.
    @ObservationIgnored private(set) var loaded = false
    /// Es gibt Änderungen, die noch nicht in der Datei stehen
    @ObservationIgnored private var dirty = false
    /// An diesem Tag kam zuletzt eine ältere Fassung zur Seite
    @ObservationIgnored private var kept: Day?

    nonisolated static let folder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var url = base.appendingPathComponent("Ascend", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? url.setResourceValues(v)
        return url
    }()

    private static let safe: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]

    nonisolated private static func url(_ name: String) -> URL { folder.appendingPathComponent(name) }

    private init() {
        let now = Demo.today ?? Day.today
        today = now
        data = Demo.isOn ? Demo.data(today: now) : Storage.waiting(now)
        loaded = Demo.isOn
        guard !Demo.isOn else { return }
        load(open: false)
        watch()
    }

    // MARK: Laden

    nonisolated private static func read(_ name: String) -> Storage.Found {
        do { return .data(try Data(contentsOf: url(name))) } catch {
            return (error as? CocoaError)?.code == .fileReadNoSuchFile ? .missing : .closed
        }
    }

    /// open: Das iPhone ist sicher entsperrt. Direkt beim Start weiß man das noch nicht.
    private func load(open: Bool) {
        switch Storage.start(open: open, Self.read) {
        case .wait:
            if open { problem = "Deine Daten lassen sich gerade nicht lesen. Starte das iPhone einmal neu." }
            return
        case .fresh: data = AppData(startDay: today)
        case let .ready(d): data = d
        case let .older(d):
            setAside()
            data = d
            dirty = true
            problem = "Die letzten Änderungen ließen sich nicht lesen. Ascend hat den Stand davor geladen."
        case .broken:
            setAside()
            data = AppData(startDay: today)
            dirty = true
            problem = "Deine Daten ließen sich nicht lesen. Die alte Datei liegt noch auf dem iPhone."
        }
        loaded = true
        // Seit 1.9 gehören Zähne und Mundspülung dazu. Wer das nicht will, schaltet es bei der Pflege aus.
        if data.care != nil, data.care?.teeth == nil {
            data.care?.teeth = true
            data.care?.rinse = true
        }
        // Seit 1.14 gehört abends die Zahnseide dazu
        if data.care != nil, data.care?.floss == nil { data.care?.floss = true }
        // Seit 1.16 gehört die Nasensalbe dazu
        if data.care != nil, data.care?.balm == nil { data.care?.balm = .init(from: today) }
        // Seit 1.13 ist das Gesichtsfoto freiwillig
        if data.settings.dailyFace == nil { data.settings.dailyFace = false }
        Progression.stock = Rack.half(data.settings.plates)
        Rack.dad = Rack.half(data.settings.dadPlates ?? [:])
        let copy = try? FileManager.default.attributesOfItem(atPath: Self.url(Storage.older[0]).path)
        kept = (copy?[.modificationDate] as? Date).map { Day($0) }
        save()
        settle()
    }

    /// Kaputte Datei nicht überschreiben, sondern beiseitelegen
    private func setAside() {
        try? FileManager.default.moveItem(at: Self.url(Storage.file), to: Self.url("data-\(Int(Date().timeIntervalSince1970)).json"))
    }

    /// War die Datei beim Start noch gesperrt: jetzt nochmal versuchen
    private func wake() {
        if !loaded { load(open: UIApplication.shared.isProtectedDataAvailable) }
    }

    private func watch() {
        let c = NotificationCenter.default
        for n in [UIApplication.protectedDataDidBecomeAvailableNotification, UIScene.willEnterForegroundNotification, UIApplication.didBecomeActiveNotification] {
            c.addObserver(forName: n, object: nil, queue: nil) { _ in MainActor.assumeIsolated { AppStore.shared.wake() } }
        }
        // Im Hintergrund kann iOS die App jederzeit beenden, deshalb nicht erst warten
        c.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { _ in MainActor.assumeIsolated { _ = AppStore.shared.save() } }
    }

    /// Für diesen Tag wird ein Training eingetragen, das du jetzt machst
    var trainDay: Day { Demo.isOn ? today : min(today, Day.trained(Date())) }

    func refreshDay() {
        wake()
        let d = Demo.isOn ? today : Day.today
        if d != today { today = d }
        settle()
    }

    /// Ein Training, das an einem anderen Tag liegen geblieben ist, zählt trotzdem
    private func settle() {
        guard loaded, !training, !Demo.isOn, let w = Workout.leftover(data, today: today) else { return }
        update { Workout.add(w.session(pain: []), w.next(pain: []), to: &$0) }
        save()
        let when = w.day == today - 1 ? "von gestern" : "vom \(w.day.dayMonth)"
        if problem == nil { problem = "Dein Training \(when) war noch offen. Ascend hat es gespeichert." }
    }

    // MARK: Ändern und speichern

    func update(_ change: (inout AppData) -> Void) {
        wake()
        // Vor dem ersten Entsperren kommen höchstens Messwerte an, und die holt der nächste Abgleich nach
        guard loaded else { return }
        var next = data
        change(&next)
        // Ist heute alles drin, geht ein Stern auf
        let full = Ascent.full(next, today)
        if (next.checks[today.iso]?.star == true) != full {
            var c = next.checks[today.iso] ?? DayChecks()
            c.star = full ? true : nil
            next.checks[today.iso] = c
        }
        if next.settings.plates != data.settings.plates { Progression.stock = Rack.half(next.settings.plates) }
        if next.settings.dadPlates != data.settings.dadPlates { Rack.dad = Rack.half(next.settings.dadPlates ?? [:]) }
        data = next
        dirty = true
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    /// Schreibt sofort. false heißt: Die Datei ist nicht auf dem neuesten Stand.
    @discardableResult
    func save() -> Bool {
        guard !Demo.isOn else { return true }
        guard loaded else { return false }
        guard dirty else { return true }
        pending?.cancel()
        do {
            let raw = try Storage.encode(data)
            keep()
            try raw.write(to: Self.url(Storage.file), options: Self.safe)
            dirty = false
            return true
        } catch {
            problem = "Speichern hat nicht geklappt. Ist auf dem iPhone noch Platz?"
            return false
        }
    }

    /// Einmal am Tag den bisherigen Stand zur Seite legen, bevor er überschrieben wird
    private func keep() {
        let now = Day.today
        guard Storage.keeps(last: kept, today: now), let raw = try? Data(contentsOf: Self.url(Storage.file)) else { return }
        kept = now
        if let old = try? Data(contentsOf: Self.url(Storage.older[0])) { try? old.write(to: Self.url(Storage.older[1]), options: Self.safe) }
        try? raw.write(to: Self.url(Storage.older[0]), options: Self.safe)
    }

    /// Alles ersetzen, zum Beispiel aus einer Sicherung. Der Stand davor bleibt als ältere Fassung liegen.
    func replace(with new: AppData) -> Bool {
        guard loaded, save() else { return false }
        let before = data
        kept = nil
        data = new
        dirty = true
        let ok = save()
        if !ok { data = before }
        Progression.stock = Rack.half(data.settings.plates)
        Rack.dad = Rack.half(data.settings.dadPlates ?? [:])
        return ok
    }

    /// Fotos erst löschen, wenn sicher gespeichert ist, dass sie niemand mehr braucht
    private func drop(_ files: [String]) {
        if save() { files.forEach(PhotoVault.delete) }
    }

    // MARK: Kurze Wege

    var plan: DayPlan { Planner.plan(data, on: today, today: today) }
    var form: DayForm { Readiness.of(data, on: today) }
    var phase: Block.Phase { Block.phase(data, on: today) }

    /// Sätze Rudern extra, weil du viel krumm sitzt
    var rows: Int { Posture.rows(data, on: today) }

    func doses(_ list: [Exercise]) -> [Dose] { Dosing.doses(data, list, form: form.form, phase: phase, rows: rows) }

    /// Selbst wählen, wie hart es heute wird. Das Gleiche wie vorgeschlagen heißt wieder automatisch.
    func choose(_ f: Form) {
        let advice = form.advice, known = form.score != nil
        update { d in
            var m = d.formFor ?? [:]
            m[today.iso] = known && f == advice ? nil : f
            d.formFor = m
        }
    }

    func toggleCreatine() {
        update { d in
            var c = d.checks[d.key(self.today)] ?? DayChecks()
            c.creatine.toggle()
            d.checks[d.key(self.today)] = c
        }
        Notifier.schedule(data)
    }

    func togglePerfume() {
        update { d in
            var c = d.checks[d.key(self.today)] ?? DayChecks()
            c.perfume = c.perfume == true ? nil : true
            d.checks[d.key(self.today)] = c
        }
        Notifier.schedule(data)
    }

    func togglePillow() {
        update { d in
            var c = d.checks[d.key(self.today)] ?? DayChecks()
            c.pillow = c.pillow == true ? nil : true
            d.checks[d.key(self.today)] = c
        }
    }

    func toggleDad(_ day: Day) {
        update { $0.placeFor[day.iso] = $0.place(on: day) == .dad ? nil : .dad }
    }

    var creatineDone: Bool { data.checks[today.iso]?.creatine == true }
    var perfumeDone: Bool { data.checks[today.iso]?.perfume == true }

    /// So viele Scheiben einer Größe gibt es dort
    func setPlates(_ kg: Double, _ count: Int, at place: Place = .home) {
        update { d in
            var p = place == .dad ? d.settings.dadPlates ?? [:] : d.settings.plates ?? Rack.home
            p[Rack.key(kg)] = max(0, min(20, count))
            if place == .dad { d.settings.dadPlates = p } else { d.settings.plates = p }
        }
    }

    // MARK: Pflege

    func cared(_ m: CareMoment) -> Bool { data.checks[today.iso]?.care?.contains(m) == true }

    /// Einrichten und Ändern. Wann du zuletzt trainiert und dich gewaschen hast, bleibt dabei stehen.
    func setCare(_ c: Care?) {
        update { d in
            let old = d.care
            d.care = c
            if let old {
                d.care?.sweat = old.sweat
                d.care?.washed = old.washed
                d.care?.acid?.used = old.acid?.used
            }
        }
        if data.care?.afterWorkout == true { remindToWash(late: false) } else { Notifier.cancelWash() }
        Notifier.schedule(data)
    }

    func finishCare(_ m: CareMoment) {
        let now = Demo.now
        let all = CarePlan.ticks(m, data, now: now)
        let items = CarePlan.steps(m, data, now: now).map(\.item), washes = items.contains(.wash)
        update { d in
            for x in all {
                let day = CarePlan.day(x, now: now)
                var c = d.checks[day.iso] ?? DayChecks()
                var l = c.care ?? []
                if !l.contains(x) { l.append(x) }
                c.care = l
                d.checks[day.iso] = c
                // Nach Mitternacht zählt der Abend noch zu gestern, auch für den Stern
                if day != self.today, Ascent.full(d, day) { d.checks[day.iso]?.star = true }
            }
            if washes { d.care?.washed = now }
            if items.contains(.acid) {
                let night = CarePlan.day(.evening, now: now), used = d.care?.acid?.used ?? []
                let more = used.contains(night) ? used : used + [night]
                d.care?.acid?.used = more
            }
        }
        if washes || m == .workout { Notifier.cancelWash() }
        Notifier.clear(all)
        Notifier.schedule(data)
    }

    /// Ein sicher erkanntes Krafttraining ist vorbei, von der Fitbit gemeldet
    func strengthFound(ended: Date, minutes: Int) {
        guard minutes >= 15, ended <= Date().addingTimeInterval(60), Date().timeIntervalSince(ended) < CarePlan.fresh else { return }
        sweated(ended)
    }

    /// Dasselbe Training kommt oft zweimal an, aus Ascend und von der Fitbit. Erinnert wird nur einmal.
    private func sweated(_ ended: Date) {
        guard let c = data.care, !CarePlan.same(c.sweat, ended) else { return }
        update { $0.care?.sweat = ended }
        // Im Hintergrund bleibt keine Zeit, um später zu speichern
        save()
        remindToWash()
    }

    /// Plant die Erinnerung nach dem Training, solange du noch nicht gewaschen hast.
    /// late: auch dann, wenn die zehn Minuten schon um sind
    private func remindToWash(late: Bool = true) {
        let now = Demo.now
        guard let c = data.care, c.afterWorkout, let s = c.sweat, !CarePlan.done(data, .workout, now: now), CarePlan.due(data, now: now) != nil, let at = CarePlan.remind(s, now: now) else { return }
        if late || now.timeIntervalSince(s) < 600 { Notifier.wash(at) }
    }

    /// Das Augenserum ist angekommen
    func serumHere() {
        let day = CarePlan.serumStart(data, now: Demo.now)
        update { $0.care?.serumFrom = day }
    }

    /// Noch nicht da: morgen nochmal fragen
    func serumLater() {
        let day = today + 1
        update { $0.care?.serumDue = day }
    }

    /// Das gibt es bei Papa nicht, also kommt es dort auch nicht mehr dran
    func lack(_ i: CareItem) {
        update { $0.care?.miss(i, true) }
        Notifier.schedule(data)
    }

    /// Serum weglassen, zum Beispiel weil es brennt
    func serumOff() {
        update { d in
            d.care?.serumDue = nil
            d.care?.serumFrom = nil
        }
    }

    /// Das Serum mit Salicylsäure ist da: heute Abend geht der Test los
    func acidHere() {
        let day = CarePlan.day(.evening, now: Demo.now)
        update { d in
            var a = d.care?.acid ?? .init()
            (a.from, a.off) = (day, nil)
            d.care?.acid = a
        }
        Notifier.schedule(data)
    }

    func acidLater() {
        let day = today + 1
        update { d in
            var a = d.care?.acid ?? .init()
            a.due = day
            d.care?.acid = a
        }
    }

    /// Die Haut verträgt es, der Test ist damit vorbei. face: Heute oder gestern war es schon im Gesicht
    func acidFine(face: Bool) {
        let night = CarePlan.day(.evening, now: Demo.now)
        update { $0.care?.acid?.fine(night, face: face) }
        Notifier.schedule(data)
    }

    /// Lieber erst testen, und nicht nochmal fragen
    func acidTest() { update { $0.care?.acid?.tests = CarePlan.tests } }

    func acidOff() {
        update { d in
            var a = d.care?.acid ?? .init()
            a.off = true
            d.care?.acid = a
        }
        Notifier.schedule(data)
    }

    // MARK: Essen

    func eat(_ items: [Bite]) {
        let e = Eaten(day: today, at: Date(), items: items.map { var b = $0; b.id = UUID(); return b })
        update { d in
            // Ein halbes Jahr reicht, sonst wächst die Datei ewig
            d.eaten = (d.eaten ?? []).filter { $0.day >= self.today - 183 } + [e]
        }
        save()
    }

    func uneat(_ e: Eaten) {
        update { $0.eaten?.removeAll { $0.id == e.id } }
        save()
    }

    /// Merkt sich, wie dein Becher aussieht oder was nur so aussah. Die letzten zwölf genügen.
    func learn(_ print: [Float], cup: Bool) {
        let p = Cup.pack(print)
        update { d in
            if cup { d.cups = Array(((d.cups ?? []) + [p]).suffix(12)) } else { d.notCups = Array(((d.notCups ?? []) + [p]).suffix(12)) }
        }
        save()
    }

    // MARK: Handstand

    /// Was heute dran ist. Ohne eigenen Stand fängt es bei der ersten Stufe an.
    var skill: SkillState { data.skill ?? SkillState(start: today) }
    var skillToday: Skill.Today { Skill.today(skill, on: today, focus: plan.focus, light: phase.light || form.form == .easy) }

    func skill(_ change: (inout SkillState) -> Void) {
        update { d in
            var s = d.skill ?? SkillState(start: self.today)
            change(&s)
            d.skill = s
        }
        save()
    }

    // MARK: Haare

    /// Haken auf der Zeitleiste und Besuche beim Friseur. Die Erinnerungen richten sich danach.
    func hair(_ change: (inout Settings) -> Void) {
        update { change(&$0.settings) }
        Notifier.clearHair()
        Notifier.schedule(data)
    }

    func tickWash(_ step: Int) {
        update { ModCut.tick(&$0, step, on: self.today) }
    }

    func mergeHealth(_ days: [Day: HealthDay]) {
        guard !days.isEmpty else { return }
        update { d in
            for (day, value) in days {
                var h = d.health[day.iso] ?? HealthDay()
                h.merge(value)
                d.health[day.iso] = h
            }
        }
    }

    func finish(_ s: Session, _ states: [String: ExerciseState]) {
        update { Workout.add(s, states, to: &$0) }
        save()
        if CarePlan.counts(s) { sweated(Date()) }
    }

    // MARK: Fotos

    /// Neues Foto aus der Kamera. Pro Tag und Blickwinkel zählt das letzte.
    func add(_ face: FaceEntry) { change { Story.add(face, to: &$0) } }

    /// Foto von ganz nah. Pro Tag zählt das letzte.
    func add(_ skin: SkinEntry) { change { SkinTrend.add(skin, to: &$0) } }

    func remove(_ skin: SkinEntry) { change { SkinTrend.remove(skin, from: &$0) } }

    /// Altes Foto aus der Mediathek. Damit wird ab jetzt verglichen.
    func bring(_ face: FaceEntry) { change { Story.bring(face, to: &$0) } }

    /// Dieses Foto steht ab jetzt links im Vergleich
    func choose(_ face: FaceEntry) { update { Story.choose(face, in: &$0) } }

    /// Foto liegt auf der falschen Seite
    func swapSide(_ face: FaceEntry) { update { Profile.swap(face, in: &$0) } }

    /// Körperbilder
    func begin(_ shots: [PoseShot]) { change { Poses.begin(shots, in: &$0) } }
    func add(_ shot: PoseShot) { change { Poses.add(shot, to: &$0) } }
    func replace(_ pose: String, with shot: PoseShot) { change { Poses.replace(pose, with: shot, in: &$0) } }
    func removePose(_ pose: String) { change { Poses.remove(pose, from: &$0) } }

    func remove(_ face: FaceEntry) { change { Story.remove(face, from: &$0) } }

    /// Dreht ein gespiegeltes Foto um
    func flip(_ face: FaceEntry) {
        guard let i = PhotoVault.image(face.file)?.cgImage, let f = Img.flip(i), let name = try? PhotoVault.save(f) else {
            problem = "Das Foto ließ sich nicht umdrehen."
            return
        }
        update { d in if let k = d.faces.firstIndex(where: { $0.id == face.id }) { d.faces[k].file = name } }
        drop([face.file])
    }

    /// Ändern und die Dateien löschen, die danach niemand mehr braucht
    private func change(_ run: (inout AppData) -> [String]) {
        var gone: [String] = []
        update { gone = run(&$0) }
        if !gone.isEmpty { drop(gone) }
    }
}
