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
    @ObservationIgnored private var loaded = false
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
        let now = Day.today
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
        if save() { return true }
        data = before
        return false
    }

    /// Fotos erst löschen, wenn sicher gespeichert ist, dass sie niemand mehr braucht
    private func drop(_ files: [String]) {
        if save() { files.forEach(PhotoVault.delete) }
    }

    // MARK: Kurze Wege

    var plan: DayPlan { Planner.plan(data, on: today, today: today) }
    var form: DayForm { Readiness.of(data, on: today) }
    var phase: Block.Phase { Block.phase(data, on: today) }

    func doses(_ list: [Exercise]) -> [Dose] { Dosing.doses(data, list, form: form.form, phase: phase) }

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
    }

    func toggleDad(_ day: Day) {
        update { $0.placeFor[day.iso] = $0.place(on: day) == .dad ? nil : .dad }
    }

    var creatineDone: Bool { data.checks[today.iso]?.creatine == true }

    // MARK: Pflege

    func cared(_ m: CareMoment) -> Bool { data.checks[today.iso]?.care?.contains(m) == true }

    func finishCare(_ m: CareMoment) {
        update { d in
            var c = d.checks[self.today.iso] ?? DayChecks()
            var l = c.care ?? []
            if !l.contains(m) { l.append(m) }
            c.care = l
            d.checks[self.today.iso] = c
        }
    }

    /// Ein sicher erkanntes Krafttraining ist vorbei, in Ascend oder von der Fitbit gemeldet
    func strengthFound(ended: Date, minutes: Int) {
        guard minutes >= 15, let c = data.care, ended <= Date().addingTimeInterval(60), Date().timeIntervalSince(ended) < 3 * 3600 else { return }
        if let old = c.sweat, ended.timeIntervalSince(old) < 45 * 60 { return }
        update { $0.care?.sweat = ended }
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
    }

    func add(_ face: FaceEntry) {
        // Pro Tag und Blickwinkel zählt das letzte Foto
        let old = data.faces.filter { $0.day == face.day && $0.angle == face.angle && $0.guided == face.guided }
        update { d in
            d.faces.removeAll { f in old.contains { $0.id == f.id } }
            d.faces.append(face)
        }
        drop(old.map(\.file))
    }

    /// Dreht ein gespiegeltes Foto um
    func flip(_ face: FaceEntry) {
        guard let i = PhotoVault.image(face.file)?.cgImage, let f = Img.flip(i), let name = try? PhotoVault.save(f) else {
            problem = "Das Foto ließ sich nicht umdrehen."
            return
        }
        update { d in if let k = d.faces.firstIndex(where: { $0.id == face.id }) { d.faces[k].file = name } }
        drop([face.file])
    }

    func remove(_ face: FaceEntry) {
        update { d in d.faces.removeAll { $0.id == face.id } }
        drop([face.file])
    }
}
