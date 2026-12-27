import Foundation

/// Laden, Speichern und angefangene Trainings, ohne Oberfläche und ohne echte Dateien
@MainActor
func testStorage() {
    let today = Day(2026, 12, 24)

    // Dateien, die der echte Code der alten Versionen geschrieben hat. Ein neues Feld ohne Fragezeichen fällt hier auf.
    for (version, text) in [("1.0", old10), ("1.1 und 1.2", old12), ("1.3", old13)] {
        do {
            let d = try Storage.decode(Data(text.utf8))
            check(d.sessions.count == 1 && d.sessions[0].logs[0].sets[0].load == 18.75 && d.settings.onboarded && d.state("bench").load == 20, "Datei aus \(version): Trainings und Stand")
            check(!d.faces.isEmpty && d.checks["2026-12-03"]?.creatine == true && d.health["2026-12-03"]?.sleep == 7.5 && d.place(on: Day(2026, 12, 20)) == .dad, "Datei aus \(version): Fotos, Haken, Nächte")
            check(try Storage.decode(Storage.encode(d)) == d, "Datei aus \(version) übersteht Speichern und Laden")
            // Das neue Haarziel gilt, die alten Angaben bleiben trotzdem stehen
            check(d.settings.hairGoal == Day(2027, 3, 31) && d.settings.cutGoal == nil && d.settings.modCut == Day(2027, 2, 10) && d.settings.lastCut == Day(2026, 12, 9), "Datei aus \(version): Haarziel")
            check(String(decoding: try Storage.encode(d), as: UTF8.self).contains("2027-02-10"), "Datei aus \(version): Der alte Termin wird weiter mitgespeichert")
            // Damit muss auch jede Ansicht rechnen können
            _ = Report.week(d, monday: today.weekStart, today: today); _ = HealthBaseline.reading(d, today: today)
            check(Ascent.shape(d, today: today).ticks >= 2 && Planner.week(d, containing: today).count == 7 && Readiness.of(d, on: today).score == nil, "Datei aus \(version): Rechnen geht")
            let old = d.draft!, w = Workout(d, day: old.day, focus: old.focus, place: old.place)
            check(w.setsDone == 1 && w.started == old.started, "Datei aus \(version): Angefangenes Training geht weiter")
        } catch { check(false, "Datei aus \(version) lässt sich nicht laden: \(error)") }
    }
    check((try? Storage.decode(Data(old13.utf8)))?.formFor == ["2026-12-23": .strong], "Tagesform aus 1.3")

    // Was beim Start gilt
    func with(_ n: Int) -> AppData {
        var d = AppData(startDay: today - 30)
        for i in 0..<n { d.sessions.append(Session(day: today - 20 + i, focus: .push, place: .home, minutes: 40, logs: [])) }
        return d
    }
    func file(_ d: AppData) -> Storage.Found { .data(try! Storage.encode(d)) }
    var disk: [String: Storage.Found] = [:], asked: [String] = []
    func start(open: Bool) -> Storage.Start {
        asked = []
        return Storage.start(open: open) { name in
            asked.append(name)
            return disk[name] ?? .missing
        }
    }
    let now = with(3), before = with(2), older = with(1), junk = Storage.Found.data(Data("{\"halb".utf8))
    let main = Storage.file, a = Storage.older[0], b = Storage.older[1]
    check(start(open: false) == .fresh && start(open: true) == .fresh, "Frisch installiert")
    disk = [main: file(now), a: file(before)]
    check(start(open: false) == .ready(now) && asked == [main], "Normaler Start liest nur eine Datei")
    disk[main] = .closed
    check(start(open: false) == .wait, "Nach einem Neustart noch gesperrt: warten und nicht neu anfangen")
    check(start(open: true) == .older(before), "Entsperrt und trotzdem unlesbar: ältere Fassung")
    disk = [main: .closed]
    check(start(open: false) == .wait && start(open: true) == .wait, "Nur eine unlesbare Datei: nie neu anfangen")
    disk = [main: .closed, a: .closed, b: .closed]
    check(start(open: false) == .wait && start(open: true) == .wait, "Gar nichts lesbar: warten")
    disk = [a: .closed]
    check(start(open: false) == .wait, "Datei weg, Fassung gesperrt: warten")
    disk = [main: junk, a: file(before), b: file(older)]
    check(start(open: false) == .older(before), "Datei kaputt: Stand vom letzten Tag")
    disk[a] = junk
    check(start(open: false) == .older(older), "Auch die kaputt: Stand davor")
    disk = [a: file(before)]
    check(start(open: false) == .older(before), "Datei weg: ältere Fassung")
    disk = [main: junk, a: junk, b: junk]
    check(start(open: true) == .broken, "Alles kaputt")
    disk = [main: .data(Data())]
    check(start(open: false) == .broken, "Leere Datei")
    check(Storage.keeps(last: nil, today: today) && Storage.keeps(last: today - 1, today: today) && !Storage.keeps(last: today, today: today), "Eine ältere Fassung am Tag")
    let wait = Storage.waiting(today)
    check(wait.settings.onboarded && wait.settings.faceLock && wait.sessions.isEmpty, "Beim Warten: gesperrt und ohne Einführung")

    // Eine unmögliche Zahl kostet nur sich selbst
    var odd = with(2)
    odd.health[today.iso] = HealthDay(sleep: .nan, restingHR: .infinity, respiration: 15)
    let saved = (try? Storage.encode(odd)).flatMap { try? Storage.decode($0) }
    check(saved?.sessions.count == 2 && saved?.health[today.iso] == HealthDay(sleep: 0, restingHR: 0, respiration: 15), "Speichern geht trotz unmöglicher Zahl")

    // Liegen gebliebene Trainings
    let day = today - 1
    func begun(_ sets: Int, hours: Double) -> AppData {
        var d = AppData(startDay: today - 30)
        d.states["bench"] = ExerciseState(load: 20, target: 8)
        let w = Workout(d, day: day, focus: .push, place: .home, now: Date().addingTimeInterval(-hours * 3600))
        for _ in 0..<sets { w.completeSet(); w.endRest() }
        d.draft = w.draft
        return d
    }
    let total = Workout(begun(0, hours: 0), day: day, focus: .push, place: .home).doses.reduce(0) { $0 + $1.sets }
    var d = begun(total, hours: 20)
    if let w = Workout.leftover(d, today: today) {
        check(w.day == day && w.setsDone == total, "Fertig, aber nie gespeichert: gefunden")
        Workout.add(w.session(pain: []), w.next(pain: []), to: &d)
        check(d.session(on: day)?.logs.count == w.list.count && d.draft == nil && d.state("bench").target == 9, "Zählt für gestern, und es geht weiter hoch")
        check((20...60).contains(d.sessions[0].minutes) && Planner.nextFocus(d, before: today) == .pull, "Übliche Dauer, heute ist der andere Bereich dran")
    } else { check(false, "Fertiges Training von gestern geht verloren") }
    check(Workout.leftover(d, today: today) == nil, "Nur einmal")
    check(Workout.leftover(begun((total + 1) / 2, hours: 20), today: today) != nil && Workout.leftover(begun((total - 1) / 2, hours: 20), today: today) == nil, "Erst ab der Hälfte der Sätze")
    check(Workout.leftover(begun(0, hours: 20), today: today) == nil, "Ohne Sätze gibt es nichts zu speichern")
    check(Workout.leftover(begun(total, hours: 20), today: day) == nil && begun(3, hours: 20).draft!.runs(on: day), "Am selben Tag bleibt es offen")
    check(begun(3, hours: 3).draft!.runs(on: today) && Workout.leftover(begun(total, hours: 3), today: today) == nil, "Kurz nach Mitternacht geht es weiter")
    check(!begun(3, hours: 7).draft!.runs(on: today) && !begun(3, hours: 3).draft!.runs(on: today + 1), "Danach nicht mehr")
    d = begun(total, hours: 20); d.draft!.logs[0].id = "gibtesnicht"
    check(Workout.leftover(d, today: today) == nil, "Unbekannte Übung: nichts erfinden")

    // Nach Mitternacht fertig: Der Stern gehört zu gestern
    d = begun(total, hours: 2)
    d.week[day.weekday] = .training
    d.faces = [FaceEntry(day: day, angle: .front, guided: true, file: "a")]
    d.checks[day.iso] = DayChecks(creatine: true)
    check(!Ascent.full(d, day), "Noch fehlt das Training")
    let late = Workout(d, day: day, focus: .push, place: .home), one = late.session(pain: [])
    Workout.add(one, late.next(pain: []), to: &d)
    check(d.checks[day.iso]?.star == true && d.checks[today.iso] == nil && Ascent.stars(d) == [day.index], "Stern für gestern")
    // Zweimal getippt, dazwischen noch die Schulter angegeben
    Workout.add(late.session(pain: ["bench"]), late.next(pain: ["bench"]), to: &d)
    check(d.sessions.count == 1 && d.sessions[0].logs[0].pain == true && d.state("bench").load < 20, "Doppelt gespeichert ist ein Training mit dem letzten Stand")
    var second = one
    second.id = UUID(); second.logs[0].sets[0].reps = 3
    Workout.add(second, [:], to: &d)
    check(d.sessions.count == 2, "Ein anderes Training am selben Tag bleibt")

    // Null Sekunden halten: Die Uhr muss trotzdem ablaufen können
    let h = Workout(AppData(startDay: today), day: today, focus: .pull, place: .home)
    while h.exercise.kind != .hold, h.phase != .finish { h.skip() }
    h.reps = 0; h.startHold()
    if case let .holding(until) = h.phase { check(h.reps == 1 && until.timeIntervalSinceNow > 0.5, "Halten dauert mindestens eine Sekunde") } else { check(false, "Halten startet") }

    // Tauschen: nur, was es am Ort gibt, und immer am richtigen Platz
    d = AppData(startDay: today); d.swaps = ["bench": "pushUp", "flutter": "plank"]
    let home = Planner.swaps(d, "pushUp", .push, .home), dad = Planner.swaps(d, "pushUp", .push, .dad)
    check(home.slot == "bench" && home.choices.contains("bench"), "Zuhause geht es zurück zum Bankdrücken: \(home)")
    check(dad.slot == "pushUp" && !dad.choices.contains("bench"), "Bei Papa gibt es kein Bankdrücken: \(dad)")
    check(Planner.swaps(d, "plank", .push, .home).slot == "flutter" && Planner.swaps(d, "plank", .pull, .home).slot == "plank", "Dieselbe Übung in zwei Trainings")
    for f in Focus.allCases { for p in Place.allCases {
        let list = Planner.exercises(d, f, p).map(\.id)
        for id in list {
            let s = Planner.swaps(d, id, f, p)
            for c in s.choices {
                var n = d
                n.swaps[s.slot] = c == s.slot ? nil : c
                check(c != id && Planner.exercises(n, f, p).map(\.id) != list, "\(id) gegen \(c) tauschen tut etwas (\(f), \(p))")
            }
        }
    } }
}

private let old10 = #"{"bodies":[{"day":"2026-12-03","front":[1,2,3,4],"height":174,"id":"C77EC77B-1C15-4669-8B7D-5C4DF888299E","metrics":{"shoulders":42},"side":[],"spread":0.4}],"checks":{"2026-12-03":{"creatine":true}},"dadDays":[false,false,false,false,false,false,false],"draft":{"day":"2026-12-23","focus":"push","index":1,"logs":[{"id":"bench","pain":false,"sets":[{"level":0,"load":18.75,"reps":8}],"target":8}],"place":"home","started":821692800.25},"faces":[{"angle":"front","day":"2025-03-09","file":"a","guided":false,"id":"5C82E6A5-9D0E-4FD9-831D-9137EF67CD87","metrics":{"eyes":9,"skin":2}},{"angle":"left","day":"2026-12-03","file":"b","guided":true,"id":"81DAB16B-444B-489C-B1C8-DCD23B0EC2FF","metrics":{}}],"goalDay":"2027-08-02","health":{"2026-12-03":{"respiration":15.2,"restingHR":58,"sleep":7.5,"steps":9000}},"height":174.5,"heightDay":"2026-12-02","journeyStart":"2025-01-01","placeFor":{"2026-12-20":"dad"},"sessions":[{"day":"2026-12-03","focus":"push","id":"28E850B5-8A3A-4052-9FD3-299F192499BA","logs":[{"id":"bench","pain":false,"sets":[{"level":0,"load":18.75,"reps":8}],"target":8},{"id":"plank","sets":[{"level":0,"load":0,"reps":45}],"target":45}],"minutes":41,"place":"home"}],"settings":{"creatineGrams":4,"faceLock":true,"lastCut":"2026-12-09","modCut":"2027-02-10","morningReminder":false,"onboarded":true,"reminderHour":7,"reminderMinute":0,"sundayReminder":false},"startDay":"2026-12-01","states":{"bench":{"hold":1,"level":0,"load":20,"stall":1,"target":9},"plank":{"hold":0,"level":1,"load":0,"stall":0,"target":60}},"swaps":{"bench":"floorPress"},"version":1,"week":["football","training","training","rest","training","training","rest"]}"#
private let old12 = #"{"bodies":[{"day":"2026-12-03","front":[1,2,3,4],"height":174,"id":"DCEC4E92-18D1-458B-BBCB-54CD708C6C71","metrics":{"shoulders":42},"side":[],"spread":0.4}],"checks":{"2026-12-03":{"creatine":true}},"draft":{"day":"2026-12-23","focus":"push","index":1,"logs":[{"id":"bench","pain":false,"sets":[{"level":0,"load":18.75,"reps":8}],"target":8}],"place":"home","started":821692800.25},"faces":[{"angle":"front","day":"2025-03-09","file":"a","guided":false,"id":"A169ACA0-2FBD-4E62-80FB-A3BE1E9CE520","metrics":{"eyes":9,"skin":2}},{"angle":"left","day":"2026-12-03","file":"b","guided":true,"id":"1AA8E645-62C4-4D87-9E06-FE0F0D281A2E","metrics":{}}],"goalDay":"2027-08-02","health":{"2026-12-03":{"respiration":15.2,"restingHR":58,"sleep":7.5,"steps":9000}},"height":174.5,"heightDay":"2026-12-02","journeyStart":"2025-01-01","placeFor":{"2026-12-20":"dad"},"sessions":[{"day":"2026-12-03","focus":"push","id":"1A639B2C-239C-45AE-BBC9-26914C35F01D","logs":[{"id":"bench","pain":false,"sets":[{"level":0,"load":18.75,"reps":8}],"target":8},{"id":"plank","sets":[{"level":0,"load":0,"reps":45}],"target":45}],"minutes":41,"place":"home"}],"settings":{"creatineGrams":4,"faceLock":true,"lastCut":"2026-12-09","modCut":"2027-02-10","morningReminder":false,"onboarded":true,"reminderHour":7,"reminderMinute":0,"sundayReminder":false},"startDay":"2026-12-01","states":{"bench":{"hold":1,"level":0,"load":20,"stall":1,"target":9},"plank":{"hold":0,"level":1,"load":0,"stall":0,"target":60}},"swaps":{"bench":"floorPress"},"version":1,"week":["football","training","training","rest","training","training","rest"]}"#
private let old13 = #"{"bodies":[],"checks":{"2026-12-03":{"creatine":true,"star":true}},"dadWeek":"2026-12-21","draft":{"day":"2026-12-23","doses":[{"light":false,"load":0,"open":true,"sets":5},{"light":false,"load":12.5,"open":false,"sets":4}],"focus":"pull","index":0,"logs":[{"id":"pullUp","sets":[{"level":0,"load":0,"reps":6}],"target":6},{"id":"row","sets":[],"target":8}],"place":"home","started":819692800.25},"faces":[{"angle":"front","day":"2026-12-03","file":"a","guided":true,"id":"0B83A312-6F41-4B11-9191-550670478362","metrics":{"eyes":9,"hair":1.5,"skin":2}}],"formFor":{"2026-12-23":"strong"},"goalDay":"2027-08-02","health":{"2026-12-03":{"hrv":61,"respiration":15.2,"restingHR":58,"sleep":7.5,"steps":9000}},"height":174.5,"heightDay":"2026-12-02","journeyStart":"2025-01-01","placeFor":{"2026-12-20":"dad"},"sessions":[{"day":"2026-12-03","focus":"push","id":"2923072E-76D0-4468-BFC6-1B605DC8590A","light":true,"logs":[{"id":"bench","light":true,"pain":false,"planned":3,"sets":[{"level":0,"load":18.75,"reps":8}],"target":8}],"minutes":41,"place":"home"}],"settings":{"creatineGrams":4,"faceLock":true,"lastCut":"2026-12-09","modCut":"2027-02-10","morningReminder":false,"onboarded":true,"reminderHour":7,"reminderMinute":0,"sundayReminder":false},"startDay":"2026-12-01","states":{"bench":{"hold":1,"level":0,"load":20,"stall":1,"target":9}},"swaps":{"bench":"floorPress"},"version":1,"week":["both","training","training","rest","training","training","rest"]}"#
