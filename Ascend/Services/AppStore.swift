import Foundation
import Observation

/// Hält alle Daten und speichert sie auf dem Gerät. Nichts verlässt das iPhone.
@MainActor
@Observable
final class AppStore {
    static let shared = AppStore()

    private(set) var data: AppData
    private(set) var today: Day
    /// Kurze Meldung, wenn Speichern oder Laden schiefgeht
    var problem: String?

    @ObservationIgnored private var pending: Task<Void, Never>?

    nonisolated static let folder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var url = base.appendingPathComponent("Ascend", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? url.setResourceValues(v)
        return url
    }()

    private static var file: URL { folder.appendingPathComponent("data.json") }

    private init() {
        let now = Day.today
        today = now
        if Demo.isOn {
            data = Demo.data(today: now)
            return
        }
        if let raw = try? Data(contentsOf: Self.file) {
            do {
                data = try JSONDecoder().decode(AppData.self, from: raw)
            } catch {
                // Kaputte Datei nicht überschreiben, sondern beiseitelegen
                let aside = Self.folder.appendingPathComponent("data-\(Int(Date().timeIntervalSince1970)).json")
                try? FileManager.default.moveItem(at: Self.file, to: aside)
                data = AppData(startDay: now)
                problem = "Deine Daten ließen sich nicht lesen. Die alte Datei liegt noch auf dem iPhone."
            }
        } else {
            data = AppData(startDay: now)
        }
    }

    func refreshDay() {
        let d = Demo.isOn ? today : Day.today
        if d != today { today = d }
    }

    func update(_ change: (inout AppData) -> Void) {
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
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    func save() {
        guard !Demo.isOn else { return }
        do {
            let raw = try JSONEncoder().encode(data)
            try raw.write(to: Self.file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            problem = "Speichern hat nicht geklappt. Ist auf dem iPhone noch Platz?"
        }
    }

    func replace(with new: AppData) {
        data = new
        save()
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

    /// Einrichten und Ändern. Wann du zuletzt trainiert und dich gewaschen hast, bleibt dabei stehen.
    func setCare(_ c: Care?) {
        update { d in
            let old = d.care
            d.care = c
            if let old {
                d.care?.sweat = old.sweat
                d.care?.washed = old.washed
            }
        }
        if data.care?.afterWorkout == true { remindToWash(late: false) } else { Notifier.cancelWash() }
        Notifier.schedule(data)
    }

    func finishCare(_ m: CareMoment) {
        let now = Date()
        let all = CarePlan.covers(m, now: now)
        let washes = CarePlan.steps(m, data, now: now).contains { $0.item == .wash }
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
        let now = Date()
        guard let c = data.care, c.afterWorkout, let s = c.sweat, CarePlan.due(data, now: now) == .workout, let at = CarePlan.remind(s, now: now) else { return }
        if late || now.timeIntervalSince(s) < 600 { Notifier.wash(at) }
    }

    /// Das Augenserum ist angekommen
    func serumHere() {
        let day = CarePlan.serumStart(data)
        update { $0.care?.serumFrom = day }
    }

    /// Noch nicht da: morgen nochmal fragen
    func serumLater() {
        let day = today + 1
        update { $0.care?.serumDue = day }
    }

    /// Serum weglassen, zum Beispiel weil es brennt
    func serumOff() {
        update { d in
            d.care?.serumDue = nil
            d.care?.serumFrom = nil
        }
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
        update { d in
            d.sessions.append(s)
            for (k, v) in states { d.states[k] = v }
            d.draft = nil
        }
        if CarePlan.counts(s) { sweated(Date()) }
    }

    func add(_ face: FaceEntry) {
        update { d in
            // Pro Tag und Blickwinkel zählt das letzte Foto
            for old in d.faces where old.day == face.day && old.angle == face.angle && old.guided == face.guided {
                PhotoVault.delete(old.file)
            }
            d.faces.removeAll { $0.day == face.day && $0.angle == face.angle && $0.guided == face.guided }
            d.faces.append(face)
        }
    }

    /// Dreht ein gespiegeltes Foto um
    func flip(_ face: FaceEntry) {
        guard let i = PhotoVault.image(face.file)?.cgImage, let f = Img.flip(i), let name = try? PhotoVault.save(f) else {
            problem = "Das Foto ließ sich nicht umdrehen."
            return
        }
        update { d in if let k = d.faces.firstIndex(where: { $0.id == face.id }) { d.faces[k].file = name } }
        PhotoVault.delete(face.file)
    }

    func remove(_ face: FaceEntry) {
        PhotoVault.delete(face.file)
        update { d in d.faces.removeAll { $0.id == face.id } }
    }
}
