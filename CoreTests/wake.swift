import Foundation

/// Der Wecker: wann er klingelt, was bei iOS steht und wie sich Morgen und Abend danach richten
func testWake() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
    func at(_ d: Day, _ h: Int, _ m: Int = 0, _ s: Int = 0) -> Date { cal.date(from: DateComponents(year: d.ymd.y, month: d.ymd.m, day: d.ymd.d, hour: h, minute: m, second: s))! }
    let wed = Day(2027, 1, 20)
    var d = AppData(startDay: wed - 30)
    d.settings.reminderHour = 7
    d.settings.morningReminder = true

    // Aus: nichts klingelt, und die alte Fassung bleibt lesbar
    check(Wake.rings(d, now: at(wed, 12), cal).isEmpty && Wake.next(d, now: at(wed, 12), cal) == nil, "Aus heißt aus")
    check(Wake.line(d, now: at(wed, 12), cal) == "Klingelt auch bei Stumm und „Nicht stören“", "Zeile, solange er aus ist")

    // Einschalten: Die Zeit steht danach fest, auch wenn du später aufwachst
    d.settings.wakeWork = 6.5
    Wake.set(&d, free: false, true, from: wed)
    check(d.settings.wake == Wake() && d.settings.wakeWork == 6.5 && d.settings.wakeFree == nil, "Eingeschaltet, nur für Schultage")
    var drift = AppData(startDay: wed)
    for i in 0..<20 { drift.health[(wed - i).iso] = HealthDay(sleep: 8, bed: -1, wake: 7.25, awake: 0.3) }
    Wake.set(&drift, free: false, true, from: wed + 1)
    let pinned = drift.settings.wakeWork
    for i in 1..<6 { drift.health[(wed + i).iso] = HealthDay(sleep: 8, bed: 0, wake: 9, awake: 0.3) }
    check(pinned == 7.25 && Wake.hour(drift, on: wed + 6) == 7.25, "Wandert nicht mit deinen Nächten mit")

    let noon = at(wed, 12)
    func times(_ d: AppData, _ now: Date) -> [String] { Wake.rings(d, now: now, cal).map { r in let c = cal.dateComponents([.day, .hour, .minute], from: r.at); return "\(c.day!) \(c.hour!):\(c.minute!)" } }
    check(times(d, noon) == ["21 6:30", "22 6:30", "25 6:30", "26 6:30", "27 6:30"], "Nur an Schultagen: \(times(d, noon))")
    check(times(d, at(wed, 6, 29)).first == "20 6:30" && times(d, at(wed, 6, 30)).first == "21 6:30", "Heute nur, solange es noch nicht so weit ist")
    Wake.set(&d, free: true, true, from: wed)
    check(d.settings.wakeFree == 9, "Und für freie Tage, wenn du ihn da einschaltest")
    check(times(d, noon) == ["21 6:30", "22 6:30", "23 9:0", "24 9:0", "25 6:30", "26 6:30", "27 6:30"], "Auch am Wochenende: \(times(d, noon))")
    Wake.set(&d, free: true, false, from: wed)
    check(d.settings.wake == Wake() && d.settings.wakeFree == 9, "Die Zeit bleibt für das nächste Mal")
    var none = d
    Wake.set(&none, free: false, false, from: wed)
    check(Wake.next(none, now: noon, cal) == nil && Wake.line(none, now: noon, cal) == "Klingelt auch bei Stumm und „Nicht stören“", "Beides aus")
    Wake.once(&none, wed + 1, 5)
    check(times(none, noon) == ["21 5:0"], "Einmal klingeln geht auch so: \(times(none, noon))")
    var holiday = AppData(startDay: Day(2026, 12, 1))
    Wake.set(&holiday, free: false, true, from: Day(2026, 12, 25))
    check(holiday.settings.wakeWork == 6.5, "Auch mitten in den Ferien: \(String(describing: holiday.settings.wakeWork))")

    // Ferien: Er schweigt, sagt aber, wann es wieder losgeht
    let xmas = Day(2026, 12, 25)
    check(times(d, at(xmas, 14)).isEmpty, "In den Ferien klingelt nichts")
    if let n = Wake.next(d, now: at(xmas, 14), cal) { check(n.day == Day(2027, 1, 7) && n.hour == 6.5, "Nach den Ferien: \(n)") } else { check(false, "Nach den Ferien") }
    check(Wake.line(d, now: at(xmas, 14), cal) == "Klingelt am 7. Januar um 6:30", Wake.line(d, now: at(xmas, 14), cal))
    check(Wake.line(d, now: noon, cal) == "Klingelt morgen um 6:30" && Wake.line(d, now: at(wed, 1), cal) == "Klingelt heute um 6:30", "Zeile: \(Wake.line(d, now: noon, cal))")
    check(Wake.line(d, now: at(wed + 2, 12), cal) == "Klingelt am Montag um 6:30", Wake.line(d, now: at(wed + 2, 12), cal))

    // Nur einmal anders
    check(Wake.morning(d, now: noon, cal) == wed + 1 && Wake.morning(d, now: at(wed, 2), cal) == wed && Wake.morning(d, now: at(wed, 6, 30), cal) == wed + 1, "Welcher Morgen gemeint ist")
    var off = d
    Wake.once(&off, wed + 1, nil)
    check(times(off, noon).first == "22 6:30" && off.settings.wake?.once == .init(day: wed + 1, hour: nil), "Morgen fällt aus: \(times(off, noon))")
    check(Wake.morning(off, now: noon, cal) == wed + 1 && Bedtime.wake(off, on: wed + 1).hour == 6.5, "Und bleibt trotzdem der Morgen, um den es geht")
    Wake.once(&off, wed + 1, 6.5)
    check(off.settings.wake?.once == nil, "Zurück auf normal braucht keine Ausnahme")
    var early = d
    Wake.once(&early, wed + 1, 5.25)
    check(times(early, noon).first == "21 5:15" && Bedtime.wake(early, on: wed + 1).hour == 5.25 && Bedtime.wake(early, on: wed + 2).hour == 6.5, "Morgen früher, danach wie immer")
    check(Bedtime.plan(early, for: wed + 1, cal).bed < Bedtime.plan(d, for: wed + 1, cal).bed, "Dann auch früher ins Bett")
    let sat = wed + 3
    var match = d
    Wake.once(&match, sat, 7)
    check(times(match, at(wed + 2, 12)).first == "23 7:0", "Auch an einem Tag, an dem er sonst aus ist")
    check(times(match, at(sat, 8)).first == "25 6:30", "Danach zählt es nicht mehr")

    // Kennungen: hin und zurück, fremde bleiben fremd
    for k in [Wake.Ring.Kind.wake, .test, .again, .must] {
        for l in [0, 1, 4, 300] {
            let r = Wake.Ring(k, at(wed, 6, 30, 12), look: l)
            check(Wake.Ring(r.id) == r, "Rundreise \(k): \(r.id)")
        }
    }
    check(Set(Wake.rings(d, now: noon, cal).map(\.id)).count == 5, "Jeder Tag hat seine eigene Kennung")
    check(Wake.Ring(UUID()) == nil && Wake.Ring(UUID(uuidString: "A5CE4D00-0000-4000-8009-0000676C1234")!) == nil, "Fremde Wecker bleiben, wo sie sind")
    check(Wake.Ring(.wake, at(wed, 6, 30)).id != Wake.Ring(.wake, at(wed, 6, 45)).id, "Andere Zeit, andere Kennung")

    // Abgleich mit iOS
    let want = Wake.rings(d, now: noon, cal), old = Wake.Ring(.wake, at(wed + 1, 7)), test = Wake.Ring(.test, at(wed, 12, 0, 10))
    var c = Wake.change(want: want, have: [])
    check(c.drop.isEmpty && c.add == want, "Alles neu")
    c = Wake.change(want: want, have: want)
    check(c.drop.isEmpty && c.add.isEmpty, "Nichts zu tun")
    c = Wake.change(want: want, have: [old, want[1], test])
    check(c.drop == [old] && c.add == want.filter { $0 != want[1] }, "Alte Zeit weg, Rest dazu, der Test bleibt")
    c = Wake.change(want: [], have: want + [test])
    check(c.drop == want && c.add.isEmpty, "Ganz aus")
    let now6 = Wake.Ring(.wake, at(wed, 6, 30))
    c = Wake.change(want: want, have: [now6], ringing: [now6])
    check(c.drop.isEmpty, "Was gerade klingelt, klingelt weiter")

    // Mitteilung am Morgen: nie, bevor der Wecker geklingelt hat
    check(News.clock(d, on: wed + 1) == (7, 0), "Der Wecker ist früher, alles bleibt")
    var late = d
    late.settings.wakeWork = 7.25
    check(News.clock(late, on: wed + 1) == (7, 25), "Zehn Minuten danach: \(News.clock(late, on: wed + 1))")
    late.settings.whenAwake = false
    check(News.clock(late, on: wed + 1) == (7, 0), "Wer eine feste Zeit will, bekommt sie")
    let once = { () -> AppData in var x = d; Wake.once(&x, wed + 1, 8); return x }()
    let notes = News.plan(once, now: noon, cal)
    check(notes.first { $0.id == "morning-5" }?.when == .at(at(wed + 1, 8, 10)), "Einmal später: \(String(describing: notes.first { $0.id == "morning-5" }?.when))")
    check(notes.first { $0.id == "morning-6" }?.when == .weekly(6, hour: 7, minute: 0), "Freitag wie immer")
    // Ausgemacht heißt wach: Die Mitteilung kommt sofort
    let u = News.update(d, now: at(wed + 1, 6, 31), open: false, awake: true, cal)
    check(u.up == at(wed + 1, 6, 31) && u.post.first?.id == "morning" && u.post.first?.quiet == false, "Ausgemacht: \(u)")

    // Die Aufgabe: Ausmachen reicht nicht
    var push = d
    push.settings.wake?.job = .push
    push.settings.wake?.goal = 10
    func tasks(_ d: AppData, _ now: Date, _ heard: Bool? = nil) -> [String] { Wake.rings(d, now: now, heard: heard, cal).filter { $0.kind == .again }.map { r in let c = cal.dateComponents([.day, .hour, .minute], from: r.at); return "\(c.day!) \(c.hour!):\(c.minute!)" } }
    check(tasks(d, noon).isEmpty && times(d, noon).count == 5 && Wake.rings(d, now: noon, cal).allSatisfy { $0.kind == .wake } && Wake.rings(push, now: noon, cal).first?.kind == .must, "Ohne Aufgabe bleibt alles wie vorher")
    check(tasks(push, noon) == ["21 6:35"] && tasks(push, noon, true) == ["21 6:35"], "Eine Reserve, nur für den nächsten Morgen: \(tasks(push, noon))")
    let dense = tasks(push, noon, false)
    check(dense.count == 10 && dense.first == "21 6:32" && dense.last == "21 7:0", "Sagt iOS nie Bescheid, steht mehr bereit: \(dense)")
    let ring = at(wed, 6, 30)
    check(Wake.duty(d, now: ring, cal) == nil && Wake.duty(push, now: at(wed, 6, 29, 59), cal) == nil && Wake.duty(push, now: at(wed, 7, 15), cal) == nil, "Vorher, danach und ohne Aufgabe ist nichts offen")
    check(Wake.duty(push, now: ring, cal) == Wake.Duty(steps: [.push(10)], since: ring) && Wake.duty(push, now: at(wed, 7, 14, 59), cal)?.since == ring, "Ab dem Klingeln eine Dreiviertelstunde lang")
    var fit = push
    fit.tasked = wed
    check(Wake.duty(fit, now: at(wed, 6, 40), cal) == nil && Wake.hour(fit, on: wed) == nil && Wake.hour(fit, on: wed + 1) == 6.5, "Geschafft")
    check(times(fit, at(wed, 5)).first == "21 6:30" && Wake.next(fit, now: at(wed, 5), cal)?.day == wed + 1, "Schon vorher gemacht: Heute klingelt nichts mehr")
    fit.settings.wake?.job = nil
    check(times(fit, at(wed, 5)).first == "20 6:30", "Ohne Aufgabe zählt das nicht")
    check(Wake.early(push, now: at(wed, 5), cal)?.steps == [.push(10)] && Wake.early(push, now: at(wed, 4, 20), cal) == nil && Wake.early(push, now: ring, cal) == nil && Wake.early(d, now: at(wed, 5), cal) == nil, "Kurz vorher geht es auch schon")
    var skip = push
    Wake.once(&skip, wed + 1, nil)
    check(Wake.duty(skip, now: at(wed + 1, 6, 31), cal) == nil && tasks(skip, noon) == ["22 6:35"], "Kein Wecker, keine Aufgabe: \(tasks(skip, noon))")
    // Abgleich: Solange sie offen ist, bleibt alles stehen, was noch wecken soll
    let soon = Wake.Ring(.again, at(wed, 6, 37)), spare = Wake.Ring(.again, at(wed, 6, 35))
    let after = Wake.rings(push, now: at(wed, 6, 34), cal)
    c = Wake.change(want: after, have: [soon, spare] + after, open: true)
    check(c.drop.isEmpty && c.add.isEmpty, "Offen: Alles bleibt")
    fit = push
    fit.tasked = wed
    c = Wake.change(want: Wake.rings(fit, now: at(wed, 6, 34), cal), have: [soon, spare] + after)
    check(c.drop == [soon, spare] && c.add.isEmpty, "Geschafft: Nur das von heute fällt weg")
    c = Wake.change(want: Wake.rings(d, now: noon, cal), have: Wake.rings(push, now: noon, cal))
    check(c.drop.count == 6 && c.add == Wake.rings(d, now: noon, cal), "Aufgabe ausgeschaltet: Jeder Morgen bekommt wieder den normalen Wecker, die Reserve geht mit")
    check(News.clock(push, on: wed + 1) == (7, 15) && News.clock(d, on: wed + 1) == (7, 0), "Die Mitteilung wartet auf die Aufgabe: \(News.clock(push, on: wed + 1))")
    check(Wake.Duty(steps: [.push(10)], since: ring, kind: .drill).ends == at(wed, 6, 40), "Beim Ausprobieren ist nach zehn Minuten Schluss")

    // Raus aus dem Bett, mit Lampe
    let bulb = Bulb(mac: "a8bb50000001", host: "192.168.1.20", kind: .color)
    var bed = d
    bed.settings.wake?.job = .bed
    bed.settings.lamps = [bulb]
    check(Wake.steps(bed, on: wed) == [.light, .pants, .code(nil)], "Licht, Hose, Strichcode: \(Wake.steps(bed, on: wed))")
    bed.settings.wake?.code = "3337875597197"
    check(Wake.steps(bed, on: wed) == [.light, .pants, .code("3337875597197")], "Danach nur noch dein Reiniger")
    bed.placeFor[(wed + 1).iso] = .dad
    check(Wake.steps(bed, on: wed + 1) == [.pants, .code(nil)], "Bei Papa ohne Lampe und mit irgendeinem Strichcode")
    // Nur die Lampe: Der Wecker gibt Ruhe, sobald sie leuchtet
    var glow = d
    glow.settings.lamps = [bulb]
    glow.placeFor[(wed + 1).iso] = .dad
    let kinds = Wake.rings(glow, now: at(wed, 5), cal).filter { $0.kind != .again }.map(\.kind)
    check(kinds.prefix(3) == [.must, .wake, .must], "Bei Papa klingelt es ganz normal: \(kinds)")
    check(tasks(glow, at(wed, 5)) == ["20 6:35"] && tasks(glow, noon).isEmpty, "Und braucht da auch keine Reserve: \(tasks(glow, noon))")
    check(Wake.duty(glow, now: ring, cal)?.easy == true && Wake.duty(bed, now: ring, cal)?.easy == false && Wake.early(glow, now: at(wed, 5), cal) == nil, "Dafür musst du nichts tun")
    glow.tasked = wed
    check(Wake.duty(glow, now: at(wed, 6, 31), cal) == nil && Wake.hour(glow, on: wed) == 6.5, "Einmal geleuchtet, dann ist Ruhe")
    glow.settings.lamps = []
    check(Wake.steps(glow, on: wed).isEmpty, "Ohne Lampe nichts zu tun")
    var sums = d
    sums.settings.wake?.job = .math
    check(Wake.steps(sums, on: wed) == [.math(3)] && Wake.Job.allCases.allSatisfy { $0.goals.isEmpty || $0.goals.count > 1 }, "Drei Aufgaben, wenn nichts anderes gewählt ist")

    // Andere Aufgabe gewählt: iOS bekommt alle neu, sonst stünde noch die alte darauf
    var other = push
    other.settings.wake?.job = .bed
    c = Wake.change(want: Wake.rings(other, now: noon, cal), have: Wake.rings(push, now: noon, cal))
    check(c.drop.count == 6 && c.add.count == 6, "Andere Aufgabe: \(c.drop.count), \(c.add.count)")

    // Was auf dem Wecker und in der Mitteilung steht
    check(Wake.banner(.must, [.light, .pants, .code(nil)]) == ("Guten Morgen", "Hose scannen", "viewfinder") && Wake.banner(.again, [.pants, .code(nil)]).title == "Raus aus dem Bett", "Raus aus dem Bett")
    check(Wake.banner(.wake, []).button == nil && Wake.banner(.wake, []).title == "Guten Morgen" && Wake.banner(.test, []).title == "So klingelt es", "Ohne Aufgabe gibt es keinen zweiten Knopf, auch kein Schlummern")
    check(Wake.banner(.again, [.light]).title == "Erst Licht, dann Ruhe" && Wake.banner(.again, [.push(5)]).title == "Erst Liegestütze, dann Ruhe" && Wake.banner(.test, [.math(3)]).title == "Erst rechnen, dann Ruhe", "Beim zweiten Mal steht da, was fehlt")
    for s in [[Wake.Step.light], [.pants, .code(nil)], [.light, .push(10)], [.math(5)]] {
        let t = Wake.call(s)
        check(t.title.count <= 32 && t.body.count <= 90 && t.body.hasSuffix("."), "Mitteilung: \(t)")
    }
    // Neue Felder: Was ältere Fassungen gespeichert haben, bleibt lesbar
    let old1 = try? JSONDecoder().decode(Wake.self, from: Data(#"{"work":true,"free":false}"#.utf8))
    check(old1 == Wake(), "Alter Stand lässt sich lesen")

    // Texte
    check(Wake.left(29_999) == "in 8\u{00A0}Stunden 20\u{00A0}Minuten" && Wake.left(3600) == "in 1\u{00A0}Stunde" && Wake.left(61) == "in 2\u{00A0}Minuten" && Wake.left(5) == "in 1\u{00A0}Minute", "Wie lange noch: \(Wake.left(29_999))")
    check(Wake.name(wed, today: wed) == "Heute" && Wake.name(wed + 1, today: wed) == "Morgen" && Wake.name(wed + 2, today: wed) == "Freitag" && Wake.name(wed + 7, today: wed) == "27. Januar", "Namen der Tage")

    // Zeitumstellung: Es zählt, was auf der Uhr steht
    let sun = Day(2027, 3, 28)
    var spring = d
    spring.settings.wake?.free = true
    let r = Wake.rings(spring, now: at(sun - 1, 20), cal).first!
    check(cal.dateComponents([.hour, .minute], from: r.at) == DateComponents(hour: 9, minute: 0), "In der Nacht der Zeitumstellung")

    // Speichern
    var old2 = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(d)) as! [String: Any]
    var s = old2["settings"] as! [String: Any]
    s["wake"] = nil
    old2["settings"] = s
    check((try? JSONDecoder().decode(AppData.self, from: JSONSerialization.data(withJSONObject: old2)))?.settings.wake == nil, "Daten von 1.6 bleiben lesbar")
    check((try? JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(early))) == early, "Rundreise")
}
