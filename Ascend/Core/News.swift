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
    /// Dringend: soll auch bei „Nicht stören“ durchkommen
    var urgent = false
}

/// Was Ascend von selbst meldet, wann und mit welchen Worten.
/// Morgens gibt es genau eine Mitteilung mit Ton: deine Nacht und was noch offen ist. Sie kommt, sobald du wach bist, siehe `Rise`.
/// Das Foto meldet sich erst später, denn direkt nach dem Aufstehen ist das Gesicht oft noch geschwollen.
enum News {
    /// Was morgens dran ist, in deiner Reihenfolge
    enum Todo: String, CaseIterable { case photo, care, creatine, perfume }

    static let night = "night", sick = "sick"
    /// So viele Minuten nach der Morgen-Mitteilung kommt Parfüm nochmal allein
    static let later = 25
    /// So viele Minuten nach dem Aufstehen kommt an freien Tagen das Foto
    static let fresh = 60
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

    /// Die Fitbit entscheidet, wann es losgeht. Sonst eine feste Uhrzeit.
    static func waits(_ d: AppData) -> Bool { d.settings.whenAwake != false }

    /// Wann sie an diesem Tag spätestens kommt. Nie, bevor dein Wecker geklingelt hat, und nicht, solange die Aufgabe dazu offen ist.
    static func clock(_ d: AppData, on day: Day) -> (hour: Int, minute: Int) {
        let t = time(d, free: free(day), today: day)
        guard waits(d), let w = Wake.hour(d, on: day) else { return t }
        let m = min(1439, max(t.hour * 60 + t.minute, Int((w * 60).rounded()) + (d.settings.wake?.job == nil ? Wake.after : Wake.patience)))
        return (m / 60, m % 60)
    }

    /// Wann an Schultagen das Foto dran ist
    static func photoTime(_ s: Settings) -> (hour: Int, minute: Int) {
        let m = Int(((s.photoWork ?? 16) * 60).rounded())
        return (m / 60, m % 60)
    }

    private static func date(_ day: Day, _ t: (hour: Int, minute: Int), _ cal: Calendar) -> Date {
        let c = day.ymd
        return cal.date(from: DateComponents(year: c.y, month: c.m, day: c.d, hour: t.hour, minute: t.minute)) ?? day.date
    }

    /// Zwischen 22 und 6 Uhr bleibt alles still
    static func asleep(_ at: Date, _ cal: Calendar = .current) -> Bool { !(6..<22).contains(cal.component(.hour, from: at)) }

    /// Vor deiner Morgenzeit auch, da schläfst du vielleicht noch. Bist du nachweislich wach, zählt das mehr.
    private static func early(_ d: AppData, _ now: Date, _ cal: Calendar) -> Bool {
        let day = Day(now, calendar: cal)
        if asleep(now, cal) { return true }
        return Rise.known(d, day) == nil && now < date(day, clock(d, on: day), cal)
    }

    // MARK: Was noch offen ist

    /// Gehört an diesem Tag dazu
    static func due(_ d: AppData, _ day: Day) -> [Todo] {
        Todo.allCases.filter { t in
            switch t {
            case .photo: return d.settings.dailyFace != false
            case .creatine: return true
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
        return list(soon(d, day).map { word($0, day) })
    }

    /// Was gleich nach dem Aufstehen dran ist. Das Foto hat seine eigene Mitteilung.
    private static func soon(_ d: AppData, _ day: Day) -> [Todo] { due(d, day).filter { $0 != .photo } }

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
        let all = soon(d, day), open = all.filter { !done(d, $0, day) }
        guard !open.isEmpty else { return nil }
        // Zur Haut nur etwas, solange die Pflege noch offen ist und alles kurz bleibt
        let skin = done(d, .care, day) ? nil : SkinTips.morning(d, day)
        func body(_ t: String) -> String { skin.map { t.count + $0.count < 150 ? "\(t) \($0)" : t } ?? t }
        let words = list(open.map { word($0, day) }), buttons = [Todo.perfume, .creatine].filter(open.contains)
        if let n = night(d, on: day) { return (n.title, body("\(n.body) \(open == all ? "" : "Noch ")\(words)."), buttons) }
        return (open == all ? "Guten Morgen" : "Noch offen", body("\(words)."), buttons)
    }

    /// Erinnert später ans Foto. nil heißt: Es ist schon gemacht.
    static func photo(_ d: AppData, on day: Day) -> (title: String, body: String)? {
        guard d.settings.dailyFace != false, !done(d, .photo, day) else { return nil }
        let sides = day.weekday == 6
        return (sides ? "Zeit für die Fotos" : "Zeit für dein Foto", sides ? "Heute auch beide Seiten. Stell dich ans Fenster, das Licht von vorn." : "Stell dich ans Fenster, das Licht von vorn.")
    }

    // MARK: Was regelmäßig kommt

    /// Alle Kennungen, die `plan` vergibt
    static let ids = ["morning", "perfume", "photo", "care-evening", "bedtime"].flatMap { id in (1...7).map { "\(id)-\($0)" } } + ["sunday"]

    /// Für jeden Wochentag der nächste Termin. Was an dem Tag schon erledigt ist, fehlt.
    /// Hat ein Tag seinen eigenen Text oder seine eigene Zeit, kommt er nur einmal. Sonst wiederholt er sich, auch wenn du die App länger nicht öffnest.
    ///
    /// Wartet Ascend darauf, dass du wach bist, steht hier nur der Ersatz, falls von der Fitbit nichts kommt: an Schultagen mit Ton zur
    /// eingestellten Zeit, an freien Tagen ohne Ton. So liegt die Mitteilung da, wenn du das iPhone nimmst, aber geweckt wirst du nie.
    static func plan(_ d: AppData, now: Date, _ cal: Calendar = .current) -> [Note] {
        let s = d.settings, today = Day(now, calendar: cal), waits = waits(d), up = Rise.known(d, today)
        var out: [Note] = []
        /// An diesen Abenden steht das Waschen schon in der Erinnerung ans Schlafengehen
        var nights: Set<Day> = []
        // Wann du ins Bett solltest, ist jeden Tag etwas anders. Deshalb ist jeder Abend einzeln eingetragen.
        for c in s.bedtime == true ? Bedtime.calls(d, now: now, cal) : [] {
            let day = Day(c.at, calendar: cal)
            // Auch wenn sie heute schon kam, sonst ginge es um 21 Uhr nochmal ums Waschen
            nights.insert(day)
            if c.at > now { out.append(Note(id: "bedtime-\((day.weekday + 1) % 7 + 1)", title: c.title, body: c.text, when: .at(c.at), urgent: true)) }
        }
        /// Uhrzeit an diesem Tag, so viele Minuten nach der Morgenzeit. Jeder freie Tag hat seine eigene, sonst rückt die Nacht von gestern eine Mitteilung weiter, die heute schon kam.
        func clock(_ day: Day, _ late: Int = 0) -> (hour: Int, minute: Int) {
            let t = Self.clock(d, on: day), m = min(1439, t.hour * 60 + t.minute + late)
            return (m / 60, m % 60)
        }
        for i in 0..<7 {
            let first = today + i, w = (first.weekday + 1) % 7 + 1
            /// Der nächste Termin für diesen Wochentag. over: Heute kommt er nicht mehr. own: Dieser Tag hat seinen eigenen Text.
            func next(_ t: (Day) -> (hour: Int, minute: Int), over: Bool = false, own: (Day) -> Bool = { _ in false }) -> (day: Day, when: Note.When) {
                let day = date(first, t(first), cal) > now && !(over && i == 0) ? first : first + 7, c = t(day)
                // Jede Woche heißt für iOS: beim nächsten Treffer, und der kann noch heute sein. Ferientage unter der Woche haben ihre eigene Zeit.
                // Klingelt der Wecker nur diesmal anders, darf sich das auch nicht wiederholen.
                let weekly = free(day) == (day.weekday >= 5) && !own(day) && s.wake?.once?.day != day && (day == first || date(first, c, cal) <= now)
                return (day, weekly ? .weekly(w, hour: c.hour, minute: c.minute) : .at(date(day, c, cal)))
            }
            if s.morningReminder {
                let a = next({ clock($0) }, over: waits && up != nil) { day in night(d, on: day) != nil || SkinTips.morning(d, day) != nil || Self.soon(d, day).contains { done(d, $0, day) } }
                if let m = morning(d, on: a.day) { out.append(Note(id: "morning-\(w)", title: m.title, body: m.body, when: a.when, buttons: m.buttons, quiet: waits && free(a.day))) }

                func perfume(_ day: Day, _ when: Note.When) {
                    guard s.perfume != false, !done(d, .perfume, day) else { return }
                    out.append(Note(id: "perfume-\(w)", title: "Parfüm drauf?", body: "Ein, zwei Sprüher, dann los.", when: when, buttons: [.perfume], urgent: true))
                }
                // An Schultagen nie später als sonst, da musst du los
                let soon = up.map { a in let at = a.addingTimeInterval(Double(later) * 60); return free(first) ? at : min(at, date(first, clock(first, later), cal)) }
                if waits, i == 0, let soon, soon > now {
                    perfume(first, .at(soon))
                } else {
                    // An freien Tagen weiß vorher niemand, wann du aufstehst. Dann kommt sie erst dazu, wenn du wach bist.
                    let b = next({ clock($0, later) }, over: waits && up != nil)
                    if !waits || !free(b.day) { perfume(b.day, b.when) }
                }

                func shoot(_ day: Day, _ when: Note.When, quiet: Bool = false) {
                    if let p = photo(d, on: day) { out.append(Note(id: "photo-\(w)", title: p.title, body: p.body, when: when, buttons: [.photo], quiet: quiet)) }
                }
                let fit = up.map { $0.addingTimeInterval(Double(fresh) * 60) }
                if waits, i == 0, free(first), let fit, fit > now {
                    shoot(first, .at(fit))
                } else {
                    let p = next({ free($0) ? clock($0, fresh) : photoTime(s) }, over: free(first) && waits && up != nil)
                    shoot(p.day, p.when, quiet: waits && free(p.day))
                }
            }
            let open = d.checks[first.iso]?.care?.contains(.evening) != true, late = date(first, (21, 0), cal)
            if let extra = CarePlan.acidCall(d, on: first), !nights.contains(first), open, late > now {
                out.append(Note(id: "care-evening-\(w)", title: "Noch kurz ans Waschbecken", body: extra, when: .at(late), urgent: true))
            } else if d.care?.evening == true, !nights.contains(first), late <= now || open {
                out.append(Note(id: "care-evening-\(w)", title: "Noch kurz ans Waschbecken", body: "Gesicht waschen und eincremen, dann schlafen.", when: .weekly(w, hour: 21, minute: 0), urgent: true))
            }
        }
        // Mittags bist du auch sonntags auf
        if s.sundayReminder { out.append(Note(id: "sunday", title: "Dein Wochenreport", body: "So war deine Woche, und das steht als Nächstes an.", when: .weekly(1, hour: 12, minute: 0))) }
        return out
    }

    // MARK: Körperbilder

    static let poseID = "poses"

    /// Einmal im Monat, am Nachmittag. War der Termin schon, kommt sie am nächsten Tag nochmal.
    static func poses(_ d: AppData, now: Date, _ cal: Calendar = .current) -> [Note] {
        guard d.settings.poseNews != false, let n = Poses.next(d) else { return [] }
        let today = Day(now, calendar: cal)
        guard let day = [n, today, today + 1].first(where: { $0 >= n && date($0, (16, 30), cal) > now }) else { return [] }
        return [Note(id: poseID, title: "Ein Monat ist rum", body: "Zeit für deine Körperbilder. Danach kommt der Grand Reveal.", when: .at(date(day, (16, 30), cal)))]
    }

    // MARK: Haare

    /// Alle Kennungen, die `hair` vergibt
    static let hairIDs = ["hair-front", "hair-neck-1", "hair-neck-2", "hair-neck-3", "hair-ears", "hair-book", "hair-cut"]

    /// Der Nacken alle vier Wochen, Ende Februar der Blick auf die Seiten, dann der Friseur. Was erledigt ist, meldet sich nicht mehr.
    static func hair(_ d: AppData, now: Date, _ cal: Calendar = .current) -> [Note] {
        guard d.settings.hairNews != false else { return [] }
        let p = ModCut(d.settings, today: Day(now, calendar: cal)), open = p.phase != .cut
        var out: [Note] = []
        func add(_ id: String, _ day: Day, _ hour: Int, _ title: String, _ body: String) {
            let at = date(day, (hour, 0), cal)
            if at > now { out.append(Note(id: "hair-" + id, title: title, body: body, when: .at(at))) }
        }
        // Drei Tage vorher, dann ist noch Zeit für einen Termin. Steht der ganze Schnitt an, wird der Nacken dabei mitgemacht.
        let trims = (0..<8).map { p.neckDue + ModCut.trim * $0 }.filter { date($0 - 3, (17, 0), cal) > now && !(open && abs($0 - p.goal) <= 17) }
        for (i, t) in trims.prefix(3).enumerated() {
            add("neck-\(i + 1)", t - 3, 17, "Nacken und Pony kürzen lassen", "Um den \(t.dayMonth) sind sie dran. Die Seiten \(open && t < p.goal ? "wachsen weiter" : "bleiben, wie sie sind").")
        }
        guard open else { return out }
        // Der erste Besuch steht noch aus: am nächsten Samstag, da haben die meisten offen
        if p.opens, let day = (0...7).map({ p.today + $0 }).first(where: { $0.weekday == 5 && date($0, (10, 0), cal) > now }), day < p.neckDue - 3 {
            add("front", day, 10, "Heute zum Friseur?", "Pony über die Augenbrauen, Stufen und Nacken. Die Seiten bleiben dran, zeig dafür die Karte in Journey.")
        }
        if p.ears == nil, p.look > p.start, p.look < p.goal {
            add("ears", p.look, 11, "Reichen die Seiten bis ans Ohr?", "Kämm sie glatt nach unten und schau auch auf die untere Schicht. Dann hak es in Ascend ab.")
        }
        add("book", p.goal - 14, 17, "Friseurtermin machen", "Spätestens \(ModCut.when(p.goal)): Stufen und Textur, kein Fade. Der Nacken wird gleich mitgemacht.")
        add("cut", p.goal - 1, 18, "Spätestens morgen zum Friseur", "Zeig dort die Vorlage in Ascend. Stufen und Textur, kein Fade, kein Undercut.")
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
        /// Ab jetzt giltst du heute als wach
        var up: Date? = nil
    }

    /// open: Die App ist offen, du siehst also alles selbst. awake: Fitbit und iPhone sagen, dass du wach bist. cards: was von Ascend in der Mitteilungszentrale liegt.
    static func update(_ data: AppData, now: Date, open: Bool, awake: Bool = false, cards: [Card] = [], _ cal: Calendar = .current) -> Update {
        var d = data, out = Update()
        let today = Day(now, calendar: cal), s = d.settings, waits = waits(d) && s.morningReminder
        // Gerade aufgewacht. Das passiert einmal am Tag.
        if Rise.known(d, today) == nil, open ? Rise.opened(d, now: now, cal) : awake {
            d.up = Up(day: today, at: now)
            out.up = now
        }
        let rose = out.up != nil, perfumed = s.perfume == false || done(d, .perfume, today)
        let alarm = HealthBaseline.level(d, on: today) == .alert && unwarned(d, on: today)
        // Parfüm und Foto bleiben liegen, bis sie abgehakt sind, alles andere, bis du die App öffnest. Vom Tag davor gilt nur noch die Warnung.
        out.drop = cards.filter { c in
            if c.id.hasPrefix("perfume") { return c.day < today || perfumed }
            if c.id.hasPrefix("photo") { return c.day < today || done(d, .photo, today) }
            if c.id.hasPrefix("morning") || c.id == night || c.id.hasPrefix("bedtime") { return c.day < today || open }
            return c.id == sick && open
        }
        .map(\.id)
        if open {
            out.told = d.health[today.iso]?.sleep != nil
            out.warned = alarm
            return out
        }
        let new = morning(d, on: today), lies = cards.last { $0.day == today && $0.id.hasPrefix("morning") }
        /// Die eine Mitteilung mit Ton geht jetzt raus. An Schultagen war sie nach deiner Morgenzeit schon da, auch ohne die Fitbit.
        let greets = waits && rose && new != nil && (free(today) || now < date(today, clock(d, on: today), cal))
        if greets, let m = new {
            out.post.append(Note(id: "morning", title: m.title, body: m.body, buttons: m.buttons, urgent: true))
            // Die leise von vorhin ist damit ersetzt
            if let c = lies, c.id != "morning" { out.drop.append(c.id) }
        } else if let c = lies {
            // Die Mitteilung vom Morgen liegt noch da: Sie sagt immer, was jetzt stimmt
            if let m = new, !same(c, m.title, m.body) { out.post.append(Note(id: "morning", title: m.title, body: m.body, buttons: m.buttons, quiet: true)) }
            if new == nil || c.id != "morning" && !out.post.isEmpty { out.drop.append(c.id) }
        }
        if alarm, s.sickNews != false {
            let r = HealthBaseline.reading(d, today: today)
            // Ein Ton reicht, auch wenn beides im selben Moment kommt
            out.post.append(Note(id: sick, title: r.title, body: r.detail, quiet: greets || early(d, now, cal)))
            out.warned = true
        }
        if let n = night(d, on: today), morningHours.contains(cal.component(.hour, from: now)) {
            if d.told != today {
                if waits, Rise.known(d, today) == nil {
                    // Die Nacht ist da, aber du schläfst vielleicht noch. Sie kommt mit der Mitteilung, wenn du wach bist.
                } else {
                    out.told = true
                    // Sie kommt gleich mit der Erinnerung, steht schon in ihr, oder die Warnung sagt es
                    let ahead = !waits && s.morningReminder && now < date(today, clock(d, on: today), cal)
                    if new == nil || !ahead && lies == nil && !greets, !out.warned {
                        // Der eine Ton am Morgen gehört der Erinnerung
                        out.post.append(Note(id: night, title: n.title, body: n.body, quiet: s.morningReminder && !(rose && new == nil) || early(d, now, cal)))
                    }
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
