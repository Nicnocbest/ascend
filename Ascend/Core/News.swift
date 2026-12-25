import Foundation

/// Eine Mitteilung, so wie iOS sie bekommt. Ohne iOS, damit sich Texte und Zeiten testen lassen.
struct Note: Equatable {
    enum When: Equatable {
        case now
        case at(Date)
        /// Jede Woche an diesem Wochentag, 1 ist Sonntag
        case weekly(Int, hour: Int, minute: Int)
    }

    var id: String
    var title: String
    var body: String
    var when = When.now
    /// Das lässt sich direkt in der Mitteilung abhaken
    var buttons: [News.Todo] = []
    /// Ohne Ton, und der Bildschirm bleibt aus
    var quiet = false
}

/// Was Ascend von selbst meldet, wann und mit welchen Worten.
/// Morgens gibt es genau eine Mitteilung mit Ton: deine Nacht und was noch offen ist. Alles andere kommt leise dazu oder ersetzt sie.
enum News {
    /// Was morgens dran ist, in deiner Reihenfolge
    enum Todo: String, CaseIterable { case photo, care, creatine, perfume }

    static let night = "night", sick = "sick"
    /// So viele Minuten nach der Morgen-Mitteilung kommt Parfüm nochmal allein
    static let later = 25
    /// In diesen Stunden ist die letzte Nacht noch eine Nachricht
    private static let morningHours = 5..<13

    // MARK: Wann

    /// Ferien in NRW und die Feiertage dazwischen, jeweils erster und letzter Tag
    private static let holidays = [
        (Day(2026, 12, 23), Day(2027, 1, 6)), (Day(2027, 3, 22), Day(2027, 4, 3)), (Day(2027, 5, 6), Day(2027, 5, 6)),
        (Day(2027, 5, 17), Day(2027, 5, 18)), (Day(2027, 5, 27), Day(2027, 5, 27)), (Day(2027, 7, 19), Day(2027, 8, 31)),
        (Day(2027, 10, 23), Day(2027, 11, 6)), (Day(2027, 12, 24), Day(2028, 1, 8)),
    ]

    /// Wochenende, Ferien oder Feiertag: Da darfst du ausschlafen
    static func free(_ day: Day) -> Bool { day.weekday >= 5 || holidays.contains { day >= $0.0 && day <= $0.1 } }

    /// Wann die Mitteilung am Morgen kommt. Hast du für freie Tage nichts eingestellt, eine Viertelstunde nachdem du da meist aufwachst.
    static func time(_ d: AppData, free: Bool, today: Day) -> (hour: Int, minute: Int) {
        let s = d.settings
        guard free else { return (s.reminderHour, s.reminderMinute) }
        if let h = s.weekendHour { return (h, s.weekendMinute ?? 0) }
        // Zählt nur Nächte vor heute. So bleibt die Zeit den ganzen Tag gleich, und keine Mitteilung kommt zweimal.
        let next = (0..<7).map { today + $0 }.first(where: Self.free) ?? today
        let h = Bedtime.habit(d, on: next).map { min(12, max(8, (($0 + 0.25) * 4).rounded() / 4)) } ?? 9.5
        return (Int(h), Int((h * 60).rounded()) % 60)
    }

    private static func date(_ day: Day, _ t: (hour: Int, minute: Int), _ cal: Calendar) -> Date {
        let c = day.ymd
        return cal.date(from: DateComponents(year: c.y, month: c.m, day: c.d, hour: t.hour, minute: t.minute)) ?? day.date
    }

    /// Zwischen 22 und 6 Uhr bleibt alles still
    static func asleep(_ at: Date, _ cal: Calendar = .current) -> Bool { !(6..<22).contains(cal.component(.hour, from: at)) }

    /// Vor deiner Morgenzeit auch, da schläfst du vielleicht noch
    private static func early(_ d: AppData, _ now: Date, _ cal: Calendar) -> Bool {
        let day = Day(now, calendar: cal)
        return asleep(now, cal) || now < date(day, time(d, free: free(day), today: day), cal)
    }

    // MARK: Was noch offen ist

    /// Gehört an diesem Tag dazu
    static func due(_ d: AppData, _ day: Day) -> [Todo] {
        Todo.allCases.filter { t in
            switch t {
            case .photo, .creatine: return true
            case .care: return Ascent.cares(d, day)
            case .perfume: return d.settings.perfume != false
            }
        }
    }

    static func done(_ d: AppData, _ t: Todo, _ day: Day) -> Bool {
        let c = d.checks[day.iso]
        switch t {
        case .photo: return day.weekday == 6 ? Angle.allCases.allSatisfy { d.hasFace(on: day, $0) } : d.hasFace(on: day)
        case .care: return c?.care?.contains(.morning) == true
        case .creatine: return c?.creatine == true
        case .perfume: return c?.perfume == true
        }
    }

    /// Direkt in der Mitteilung abgehakt. Setzt nur, nimmt nie etwas zurück.
    static func tick(_ d: inout AppData, _ t: Todo, on day: Day) {
        var c = d.checks[day.iso] ?? DayChecks()
        switch t {
        case .creatine: c.creatine = true
        case .perfume: c.perfume = true
        case .photo, .care: return
        }
        d.checks[day.iso] = c
        // Nach Mitternacht zählt der Haken noch für gestern, auch für den Stern
        if Ascent.full(d, day) { d.checks[day.iso]?.star = true }
    }

    private static func word(_ t: Todo, _ day: Day) -> String {
        switch t {
        case .photo: return day.weekday == 6 ? "Fotos" : "Foto"
        case .care: return "Gesicht"
        case .creatine: return "Kreatin"
        case .perfume: return "Parfüm"
        }
    }

    /// Alles, woran die Mitteilung morgens erinnert, an einem ganz normalen Tag
    static func words(_ d: AppData, _ today: Day) -> String {
        let day = today + (today.weekday == 5 ? 2 : 1)
        return list(due(d, day).map { word($0, day) })
    }

    /// "Foto, Gesicht, Kreatin und Parfüm"
    private static func list(_ l: [String]) -> String {
        guard let last = l.last, l.count > 1 else { return l.first ?? "" }
        return l.dropLast().joined(separator: ", ") + " und " + last
    }

    // MARK: Texte

    /// "7:42 h geschlafen" und was das für heute heißt. nil, solange die Nacht fehlt oder du es nicht wissen willst.
    static func night(_ d: AppData, on day: Day) -> (title: String, body: String)? {
        guard d.settings.nightNews != false, let h = d.health[day.iso]?.sleep else { return nil }
        return ("\(Num.hours(h))\(Num.gap)h geschlafen", advice(d, day, h))
    }

    /// "Tagesform 78, heute normal trainieren."
    private static func advice(_ d: AppData, _ day: Day, _ h: Double) -> String {
        let f = Readiness.of(d, on: day), p = Planner.plan(d, on: day, today: day)
        let what: String
        if f.sick {
            what = "heute lieber Pause"
        } else if p.done {
            what = "dein Training ist schon geschafft"
        } else if !p.kind.trains {
            what = p.kind.plays ? "heute ist Fußball" : "heute ist Pause"
        } else {
            switch f.form {
            case .strong: what = "heute ist viel drin"
            case .normal: what = f.steady ? "trotzdem nach Plan" : "heute normal trainieren"
            case .easy: what = "heute wird es lockerer"
            }
            if f.form == .easy, h < 7 { return "Kurze Nacht, \(what)." }
        }
        return (f.score.map { "Tagesform \($0), \(what)" } ?? what.prefix(1).uppercased() + what.dropFirst()) + "."
    }

    /// Die eine Mitteilung am Morgen. nil heißt: Es ist nichts mehr offen.
    static func morning(_ d: AppData, on day: Day) -> (title: String, body: String, buttons: [Todo])? {
        let all = due(d, day), open = all.filter { !done(d, $0, day) }
        guard !open.isEmpty else { return nil }
        // Zur Haut nur etwas, solange die Pflege noch offen ist und alles kurz bleibt
        let skin = done(d, .care, day) ? nil : SkinTips.morning(d, day)
        func body(_ t: String) -> String { skin.map { t.count + $0.count < 150 ? "\(t) \($0)" : t } ?? t }
        let words = open.map { word($0, day) }, buttons = [Todo.perfume, .creatine, .photo].filter(open.contains)
        if let n = night(d, on: day) {
            return (n.title, body("\(n.body) \(open == all ? "" : "Noch ")\(list(words))."), buttons)
        }
        guard open == all else { return ("Noch offen", body(list(words) + "."), buttons) }
        // Erst das Foto, denn Creme verändert, wie die Haut darauf aussieht
        return ("Guten Morgen", body("Erst \(day.weekday == 6 ? "die" : "das") \(words[0]), dann \(list(Array(words.dropFirst())))."), buttons)
    }

    // MARK: Was regelmäßig kommt

    /// Alle Kennungen, die `plan` vergibt
    static let ids = ["morning", "perfume", "care-evening", "bedtime"].flatMap { id in (1...7).map { "\(id)-\($0)" } } + ["sunday"]

    /// Für jeden Wochentag der nächste Termin. Was an dem Tag schon erledigt ist, fehlt.
    /// Hat ein Tag seinen eigenen Text oder seine eigene Zeit, kommt er nur einmal. Sonst wiederholt er sich, auch wenn du die App länger nicht öffnest.
    static func plan(_ d: AppData, now: Date, _ cal: Calendar = .current) -> [Note] {
        let s = d.settings, today = Day(now, calendar: cal), school = time(d, free: false, today: today)
        var out: [Note] = []
        /// An diesen Abenden steht das Waschen schon in der Erinnerung ans Schlafengehen
        var nights: Set<Day> = []
        // Wann du ins Bett solltest, ist jeden Tag etwas anders. Deshalb ist jeder Abend einzeln eingetragen.
        for c in s.bedtime == true ? Bedtime.calls(d, now: now, cal) : [] {
            let day = Day(c.at, calendar: cal)
            // Auch wenn sie heute schon kam, sonst ginge es um 21 Uhr nochmal ums Waschen
            nights.insert(day)
            if c.at > now { out.append(Note(id: "bedtime-\((day.weekday + 1) % 7 + 1)", title: c.title, body: c.text, when: .at(c.at))) }
        }
        for i in 0..<7 {
            let first = today + i, w = (first.weekday + 1) % 7 + 1
            /// late: so viele Minuten nach der Morgenzeit. own: Dieser Tag hat seinen eigenen Text.
            func next(late: Int = 0, _ own: (Day) -> Bool = { _ in false }) -> (day: Day, when: Note.When) {
                // Jeder freie Tag hat seine eigene Zeit. Sonst rückt die Nacht von gestern eine Mitteilung weiter, die heute schon kam.
                func clock(_ day: Day, _ free: Bool) -> (hour: Int, minute: Int) {
                    let t = free ? time(d, free: true, today: day) : school, m = min(1439, t.hour * 60 + t.minute + late)
                    return (m / 60, m % 60)
                }
                let day = date(first, clock(first, free(first)), cal) > now ? first : first + 7, t = clock(day, free(day))
                // Jede Woche heißt für iOS: beim nächsten Treffer, und der kann noch heute sein
                let weekly = t == clock(day, day.weekday >= 5) && !own(day) && (day == first || date(first, t, cal) <= now)
                return (day, weekly ? .weekly(w, hour: t.hour, minute: t.minute) : .at(date(day, t, cal)))
            }
            if s.morningReminder {
                let a = next { day in night(d, on: day) != nil || due(d, day).contains { done(d, $0, day) } }
                if let m = morning(d, on: a.day) { out.append(Note(id: "morning-\(w)", title: m.title, body: m.body, when: a.when, buttons: m.buttons)) }
                let b = next(late: later)
                if s.perfume != false, !done(d, .perfume, b.day) {
                    out.append(Note(id: "perfume-\(w)", title: "Parfüm drauf?", body: "Ein, zwei Sprüher, dann los.", when: b.when, buttons: [.perfume]))
                }
            }
            if d.care?.evening == true, !nights.contains(first), date(first, (21, 0), cal) <= now || d.checks[first.iso]?.care?.contains(.evening) != true {
                out.append(Note(id: "care-evening-\(w)", title: "Noch kurz ans Waschbecken", body: "Gesicht waschen und eincremen, dann schlafen.", when: .weekly(w, hour: 21, minute: 0)))
            }
        }
        if s.sundayReminder { out.append(Note(id: "sunday", title: "Dein Wochenreport", body: "Heute auch beide Seiten fotografieren.", when: .weekly(1, hour: 11, minute: 0))) }
        return out
    }

    // MARK: Wenn neue Werte da sind

    /// Eine Mitteilung, die gerade in der Mitteilungszentrale liegt
    struct Card: Equatable {
        var id: String
        /// An diesem Tag kam sie
        var day: Day
        var title = ""
        var body = ""
    }

    /// Was nach neuen Werten oder einem Haken zu tun ist
    struct Update: Equatable {
        /// Gleich zustellen
        var post: [Note] = []
        /// Aus der Mitteilungszentrale nehmen
        var drop: [String] = []
        /// Die Nacht von heute ist gemeldet
        var told = false
        /// Vor dem Krankwerden ist gewarnt
        var warned = false
    }

    /// open: Die App ist offen, du siehst also alles selbst. cards: was von Ascend in der Mitteilungszentrale liegt.
    static func update(_ d: AppData, now: Date, open: Bool, cards: [Card] = [], _ cal: Calendar = .current) -> Update {
        let today = Day(now, calendar: cal), s = d.settings, perfumed = s.perfume == false || done(d, .perfume, today)
        let alarm = HealthBaseline.level(d, on: today) == .alert && unwarned(d, on: today)
        var out = Update()
        // Parfüm bleibt liegen, bis es abgehakt ist, alles andere, bis du die App öffnest. Vom Tag davor gilt nur noch die Warnung.
        out.drop = cards.filter { c in
            if c.id.hasPrefix("perfume") { return c.day < today || perfumed }
            if c.id.hasPrefix("morning") || c.id == night || c.id.hasPrefix("bedtime") { return c.day < today || open }
            return c.id == sick && open
        }
        .map(\.id)
        if open {
            out.told = d.health[today.iso]?.sleep != nil
            out.warned = alarm
            return out
        }
        // Die Mitteilung vom Morgen liegt noch da: Sie sagt immer, was jetzt stimmt
        let new = morning(d, on: today), lies = cards.last { $0.day == today && $0.id.hasPrefix("morning") }
        if let c = lies {
            if let m = new, !same(c, m.title, m.body) { out.post.append(Note(id: "morning", title: m.title, body: m.body, buttons: m.buttons, quiet: true)) }
            if new == nil || c.id != "morning" && !out.post.isEmpty { out.drop.append(c.id) }
        }
        if alarm, s.sickNews != false {
            let r = HealthBaseline.reading(d, today: today)
            out.post.append(Note(id: sick, title: r.title, body: r.detail, quiet: early(d, now, cal)))
            out.warned = true
        }
        if let n = night(d, on: today), morningHours.contains(cal.component(.hour, from: now)) {
            if d.told != today {
                out.told = true
                // Sie kommt gleich mit der Erinnerung, steht schon in ihr, oder die Warnung sagt es
                let soon = s.morningReminder && now < date(today, time(d, free: free(today), today: today), cal)
                if new == nil || !soon && lies == nil, !out.warned {
                    // Der eine Ton am Morgen gehört der Erinnerung
                    out.post.append(Note(id: night, title: n.title, body: n.body, quiet: s.morningReminder || early(d, now, cal)))
                }
            } else if let c = cards.last(where: { $0.day == today && $0.id == night }), !same(c, n.title, n.body) {
                out.post.append(Note(id: night, title: n.title, body: n.body, quiet: true))
            }
        }
        out.drop.removeAll { id in out.post.contains { $0.id == id } }
        return out
    }

    /// Der Ruhepuls wird den ganzen Tag nachgerechnet. Ändert sich deshalb nur eine Zahl ein bisschen, bleibt die Mitteilung einfach liegen.
    private static func same(_ c: Card, _ title: String, _ body: String) -> Bool {
        func words(_ s: String) -> String { s.filter { !$0.isNumber } }
        /// "7:42 h geschlafen" → 462
        func minutes(_ s: String) -> Int { s.split { !$0.isNumber }.prefix(2).reduce(0) { $0 * 60 + (Int($1) ?? 0) } }
        return words(c.title) == words(title) && words(c.body) == words(body) && abs(minutes(c.title) - minutes(title)) < 20
    }

    /// Vor derselben Krankheit wird nur einmal gewarnt. Ein einzelner ruhiger Tag dazwischen macht noch keine neue daraus.
    static func unwarned(_ d: AppData, on day: Day) -> Bool {
        guard let last = d.warned else { return true }
        var first = day
        while first - last > 2, let gap = [1, 2].first(where: { HealthBaseline.level(d, on: first - $0) == .alert }) { first = first - gap }
        return first - last > 2
    }

    // MARK: Für die Fitbit-Seite

    /// "Heute, 7:12", "Gestern, 23:40", "21. Dezember, 8:05"
    static func when(_ at: Date, now: Date, _ cal: Calendar = .current) -> String {
        let day = Day(at, calendar: cal), today = Day(now, calendar: cal), c = cal.dateComponents([.hour, .minute], from: at)
        let name = day == today ? "Heute" : day == today - 1 ? "Gestern" : day.dayMonth
        return "\(name), \(c.hour ?? 0):" + String(format: "%02d", c.minute ?? 0)
    }
}
