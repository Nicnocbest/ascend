import Foundation

/// Handyzeit: Konto, Zahlen und dass sich nichts einfach lockern lässt
func testPhone() {
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
    func at(_ d: Day, _ h: Double) -> Date { Bedtime.date(h, d, cal) }
    let day = Day(2027, 1, 20)
    var d = AppData(startDay: Day(2026, 12, 23))
    let tik = Phone.App(name: "TikTok", link: "tiktok://"), you = Phone.App(name: "YouTube", link: "youtube://")
    var p = Phone(rules: .init(apps: [tik]), since: at(day - 3, 12))
    func work(_ sets: Int, _ on: Day) -> Session { Session(day: on, focus: .push, place: .home, minutes: 40, logs: [ExerciseLog(id: "x", target: 8, sets: Array(repeating: SetLog(reps: 8, load: 10, level: 0), count: sets))]) }

    // Konto
    check(p.balance(d, on: day, cal) == .init(total: 90, used: 0, trained: false), "Jeden Tag anderthalb Stunden")
    check(p.open(at(day, 15)) == nil, "Ohne Zahlen zu")
    check(p.pay(15, "TikTok", d, now: at(day, 15), cal) && p.balance(d, on: day, cal).left == 75, "Bezahlt ist weg")
    check(p.open(at(day, 15.1)) == at(day, 15.25) && p.open(at(day, 15.25)) == nil && p.open(at(day, 14.9)) == nil, "Genau eine Viertelstunde offen")
    check(!p.pay(0, nil, d, now: at(day, 16), cal) && !p.pay(-5, nil, d, now: at(day, 16), cal) && !p.pay(76, nil, d, now: at(day, 16), cal), "Nichts, weniger als nichts und mehr als da ist")
    check(p.pay(75, nil, d, now: at(day, 16), cal) && p.balance(d, on: day, cal).left == 0 && !p.pay(1, nil, d, now: at(day, 18), cal), "Leer ist leer")
    d.sessions = [work(5, day)]
    check(p.balance(d, on: day, cal).left == 0, "Nur kurz aufgemacht zählt nicht als Training")
    d.sessions = [work(6, day)]
    check(p.balance(d, on: day, cal) == .init(total: 150, used: 90, trained: true) && p.pay(60, nil, d, now: at(day, 18), cal) && !p.pay(1, nil, d, now: at(day, 20), cal), "Nach dem Training eine Stunde mehr, und nur eine")
    d.sessions += [work(20, day)]
    check(p.balance(d, on: day, cal).total == 150, "Zweimal trainieren bringt nicht zweimal")
    // Nachzahlen hängt hinten dran
    var q = Phone(rules: .init(apps: [tik]), since: at(day - 3, 12))
    q.pay(10, nil, d, now: at(day, 15), cal); q.pay(20, nil, d, now: at(day, 15.1), cal)
    check(q.open(at(day, 15.2)) == at(day, 15.5), "Zehn und zwanzig sind eine halbe Stunde: \(String(describing: q.open(at(day, 15.2))))")
    // Der Tag geht bis 4 Uhr
    check(Phone.day(at(day + 1, 1), cal) == day && Phone.day(at(day + 1, 3.99), cal) == day && Phone.day(at(day + 1, 4), cal) == day + 1, "Um Mitternacht gibt es nichts Neues")
    check(!p.pay(5, nil, d, now: at(day + 1, 0.5), cal) && p.pay(5, nil, d, now: at(day + 1, 7), cal), "Aber um sieben")
    check(Phone.fresh(at(day, 15), cal) == at(day + 1, 4) && Phone.fresh(at(day + 1, 1), cal) == at(day + 1, 4), "Wann es wieder voll ist")
    let w = p.week(d, day, cal)
    check(w.count == 7 && w.last?.day == day && w.last?.balance.used == 150 && w.first?.balance.used == 0, "Die Woche")
    for k in 1...40 { p.pay(1, nil, d, now: at(day + k, 12), cal) }
    check(p.paid.count <= 23 && p.balance(d, on: day + 40, cal).used == 1, "Alte Zahlungen verschwinden: \(p.paid.count)")
    // Uhr zurückgestellt: Aus der Zukunft gezahlt öffnet nichts, und es ist trotzdem weg
    var z = Phone(rules: .init(apps: [tik]), since: at(day - 3, 12)); z.pay(90, nil, d, now: at(day, 20), cal)
    check(z.open(at(day, 12)) == nil && z.balance(AppData(startDay: day), on: day, cal).left == 0, "Uhr zurückstellen bringt nichts")

    // Regeln
    let r = Phone.Rules(apps: [tik, you], daily: 90, bonus: 60, toll: .push, count: 10)
    var s = Phone(rules: r, since: at(day, 12))
    var loose = r; loose.daily = 120
    s.set(loose, now: at(day, 12.4))
    check(s.rules.daily == 120 && s.change == nil, "In der ersten halben Stunde geht alles sofort")
    s = Phone(rules: r, since: at(day, 12))
    s.set(loose, now: at(day, 13))
    check(s.rules.daily == 90 && s.wish.daily == 120 && s.change?.from == at(day + 1, 13), "Mehr Minuten erst morgen")
    s.set(loose, now: at(day, 20))
    check(s.change?.from == at(day + 1, 13), "Nochmal dasselbe fängt nicht von vorn an")
    s.settle(at(day + 1, 12.9)); check(s.rules.daily == 90, "Noch nicht")
    s.settle(at(day + 1, 13)); check(s.rules.daily == 120 && s.change == nil, "Jetzt gilt es")
    // Strenger sofort, lockerer später, auch beides auf einmal
    var mix = r; mix.daily = 60; mix.apps = [you, Phone.App(name: "Reddit")]; mix.toll = nil
    s = Phone(rules: r, since: at(day, 12)); s.set(mix, now: at(day, 15))
    check(s.rules.daily == 60 && Set(s.rules.apps.map(\.name)) == ["TikTok", "YouTube", "Reddit"] && s.rules.toll == .push, "Weniger Minuten und eine App mehr sofort, eine App weniger und ohne Liegestütze erst morgen")
    s.set(s.rules, now: at(day, 16)); check(s.change == nil && s.rules.daily == 60, "Zurückgenommen")
    // Die Art der Aufgabe wechseln: Leichter erst morgen
    check(Phone.split(r, { var x = r; x.toll = .math; x.count = 2; return x }()).later != nil && Phone.split(r, { var x = r; x.toll = .math; x.count = 4; return x }()).later == nil, "Zwei Aufgaben sind leichter als zehn Liegestütze, vier nicht")
    check(Phone.split(r, r).later == nil && Phone.split(r, { var x = r; x.apps = [you, tik]; return x }()).later == nil, "Andere Reihenfolge ist keine Änderung")
    // Nie wird etwas sofort lockerer
    var g = SystemRandomNumberGenerator()
    func any() -> Phone.Rules { .init(apps: [tik, you, .init(name: "X")].filter { _ in Bool.random(using: &g) }, daily: Int.random(in: 1...20, using: &g) * 10, bonus: Int.random(in: 0...6, using: &g) * 15, toll: [nil, .push, .math].randomElement(using: &g)!, count: [2, 4, 5, 10, 20].randomElement(using: &g)!) }
    for _ in 0..<3000 {
        let a = any(), b = any(), c = Phone.split(a, b)
        check(Set(c.now.apps).isSuperset(of: a.apps) && c.now.daily <= a.daily && c.now.bonus <= a.bonus && c.now.weight >= a.weight, "Sofort nur strenger: \(a) zu \(b)")
        check((c.later == nil) == c.now.same(b), "Und der Rest kommt später")
    }

    // Ausschalten
    s = Phone(rules: r, since: at(day, 12))
    s.leave(now: at(day, 12.2)); check(s.ready(at(day, 12.2)), "Direkt nach dem Einrichten geht es noch")
    s = Phone(rules: r, since: at(day, 12)); s.leave(now: at(day, 18))
    check(!s.ready(at(day, 18)) && !s.ready(at(day + 1, 17.9)) && s.ready(at(day + 1, 18)) && s.ready(at(day + 1, 20.9)) && !s.ready(at(day + 1, 21)), "Erst nach einem Tag, und nur drei Stunden lang")
    s.set(loose, now: at(day, 19)); check(s.change?.rules?.daily == 120, "Doch lieber mehr Minuten: Dann ist das Ausschalten abgesagt")
    s = Phone(rules: r, since: at(day, 12)); s.leave(now: at(day, 18)); var hard = r; hard.daily = 30; s.set(hard, now: at(day, 19))
    check(s.rules.daily == 30 && s.change?.rules == nil && s.change != nil, "Strenger geht immer, das Ausschalten bleibt angemeldet")
    s.settle(at(day + 1, 20)); check(s.change != nil, "Noch im Fenster")
    s.settle(at(day + 1, 21)); check(s.change == nil, "Verpasst: von vorn")

    // Eingabe
    var a = PhoneAmount(); a.press(0); check(a.typed.isEmpty, "Keine führende Null")
    for n in [1, 5, 0, 9] { a.press(n) }
    check(a.minutes == 150, "Drei Ziffern: \(a.typed)"); a.back(); check(a.minutes == 15, "Löschen")
    a.back(); a.back(); a.back(); check(a.minutes == 0 && PhoneAmount(30).minutes == 30, "Leer")

    // Worte
    check(Phone.text(45) == "45 Min." && Phone.text(60) == "1 Std." && Phone.text(90) == "1 Std. 30 Min." && Phone.words(45) == "45 Minuten" && Phone.words(60) == "1 Stunde" && Phone.words(61) == "1 Stunde und 1 Minute" && Phone.words(150) == "2 Stunden und 30 Minuten" && Phone.words(0) == "0 Minuten" && Phone.left(751) == "12:31" && Phone.left(3900) == "1:05:00" && Phone.left(-3) == "0:00" && Phone.left(59.2) == "1:00", "Zeiten")
    check(Phone.names([tik]) == "TikTok" && Phone.names([tik, you]) == "TikTok und YouTube" && Phone.names(Array(Phone.known.prefix(5))) == "TikTok, Instagram und 3 weitere", "Namen")
    check(Phone.when(at(day + 1, 17.0), now: at(day, 18), cal) == "morgen, 17:00 Uhr", Phone.when(at(day + 1, 17.0), now: at(day, 18), cal))
    check(Set(Phone.known.map(\.name)).count == Phone.known.count && Phone.known.allSatisfy { $0.link.flatMap(URL.init) != nil }, "Jede App nur einmal, jede mit Adresse")

    // Speichern und laden
    s.asked = at(day, 12); s.bolted = true; s.pay(7, "TikTok", d, now: at(day, 14), cal)
    d.phone = s
    let back = (try? JSONEncoder().encode(d)).flatMap { try? JSONDecoder().decode(AppData.self, from: $0) }
    check(back?.phone == s, "Kommt aus dem Speicher genauso zurück")
}
