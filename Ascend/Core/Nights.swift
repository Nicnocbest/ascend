import Foundation

/// Was deine letzten Nächte sagen. Verglichen wirst du nur mit dir selbst.
enum Nights {
    /// So viel sollte es mindestens sein
    static let enough = 8.0
    /// Ab so vielen Nächten mit Uhrzeit lässt sich sagen, wie regelmäßig du schläfst
    static let needed = 5

    struct Night: Equatable {
        var day: Day
        var value: HealthDay
        var sleep: Double

        /// "22:41 bis 6:52", leer ohne Uhrzeiten
        var span: String {
            guard let b = value.bed, let w = value.wake else { return "" }
            return "\(Bedtime.text(b)) bis \(Bedtime.text(w))"
        }
    }

    static func night(_ data: AppData, _ day: Day) -> Night? {
        guard let h = data.health[day.iso], let s = h.sleep else { return nil }
        return Night(day: day, value: h, sleep: s)
    }

    /// Die neueste Nacht, höchstens drei Tage alt
    static func latest(_ data: AppData, until last: Day) -> Night? {
        (0...3).lazy.compactMap { night(data, last - $0) }.first
    }

    /// Geschlafene Stunden, days zählt rückwärts ab last
    private static func hours(_ data: AppData, _ days: ClosedRange<Int>, until last: Day) -> [Double] {
        days.compactMap { data.health[(last - $0).iso]?.sleep }
    }

    // MARK: Eine Nacht

    /// Wie sich eine Nacht aufteilt
    struct Part: Equatable, Identifiable {
        enum Kind: String { case deep = "Tief", dream = "Traum", light = "Leicht", awake = "Wach" }
        var kind: Kind
        var hours: Double
        var id: String { kind.rawValue }
    }

    static func parts(_ h: HealthDay) -> [Part] {
        guard let s = h.sleep, let deep = h.deep, let dream = h.rem, deep + dream > 0, deep + dream < s else { return [] }
        let all = [Part(kind: .deep, hours: deep), Part(kind: .dream, hours: dream), Part(kind: .light, hours: s - deep - dream)]
        return all + (h.awake.map { [Part(kind: .awake, hours: $0)] } ?? [])
    }

    /// "18 Minuten", "eine Stunde", "etwa anderthalb Stunden"
    static func much(_ minutes: Int) -> String {
        guard minutes >= 55 else { return "\(minutes) \(minutes == 1 ? "Minute" : "Minuten")" }
        let half = (Double(minutes) / 30).rounded(), words = ["eine Stunde", "anderthalb Stunden", "zwei Stunden", "zweieinhalb Stunden", "drei Stunden", "dreieinhalb Stunden", "vier Stunden"]
        guard Int(half) - 2 < words.count else { return "über vier Stunden" }
        return (abs(Double(minutes) - half * 30) > 5 ? "etwa " : "") + words[Int(half) - 2]
    }

    private static func capital(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }

    /// Zählt als lang genug. Dieselbe Grenze färbt die Balken weiß, hier und im Report.
    static func full(_ h: Double) -> Bool { h >= enough - 0.05 }

    /// Was die Nacht heißt, in einem Satz
    static func verdict(_ data: AppData, _ n: Night) -> String {
        let miss = Int(((enough - n.sleep) * 60).rounded()), full = full(n.sleep), near = !full && miss < 10
        let past = hours(data, 1...28, until: n.day)
        guard past.count >= 5, let mid = HealthBaseline.median(past) else {
            if full || near { return "\(full ? "Genug" : "Fast genug"). Empfohlen sind in deinem Alter 8 bis 10 Stunden." }
            return "Empfohlen sind in deinem Alter 8 bis 10 Stunden, es fehlen also \(much(miss))."
        }
        let gap = Int(((n.sleep - mid) * 60).rounded()), change = capital(much(abs(gap)))
        // Weniger als eine Viertelstunde ist kein Unterschied
        if gap <= -15 {
            if full || near { return "\(change) weniger als sonst, aber immer noch \(full ? "genug" : "fast 8 Stunden")." }
            return "\(change) weniger als sonst, geh heute rechtzeitig ins Bett."
        }
        let first = gap < 15 ? "So viel wie sonst" : "\(change) mehr als sonst"
        return first + (full ? ", und das ist genug." : near ? ", fast 8 Stunden." : ", aber bis 8 Stunden fehlen \(much(miss)).")
    }

    /// Zum Vorlesen: "7 Stunden 16 Minuten"
    static func spoken(_ h: Double) -> String {
        let m = Int((h * 60).rounded())
        return "\(m / 60) Stunden" + (m % 60 == 0 ? "" : " \(m % 60) Minuten")
    }

    // MARK: Schnitt und Vergleich

    struct Trend: Equatable {
        /// Schnitt der letzten sieben Nächte
        var average: Double
        /// Unterschied zu den vier Wochen davor in Minuten. nil heißt: noch zu wenig Nächte
        var change: Int?

        var grown: Bool { (change ?? 0) >= 10 }

        /// "32 Minuten mehr als im Monat davor"
        var text: String {
            guard let c = change else { return "Den Vergleich gibt es nach zwei Wochen" }
            if abs(c) < 10 { return "So viel wie im Monat davor" }
            return "\(Nights.capital(Nights.much(abs(c)))) \(c > 0 ? "mehr" : "weniger") als im Monat davor"
        }
    }

    /// Ab drei Nächten in der letzten Woche
    static func trend(_ data: AppData, until last: Day) -> Trend? {
        func mean(_ v: [Double]) -> Double { v.reduce(0, +) / Double(max(1, v.count)) }
        let now = hours(data, 0...6, until: last), before = hours(data, 7...34, until: last)
        guard now.count >= 3 else { return nil }
        let average = mean(now)
        return Trend(average: average, change: before.count >= 7 ? Int(((average - mean(before)) * 60).rounded()) : nil)
    }

    // MARK: Regelmäßig?

    /// −1.5 → "halb elf"
    static func word(_ h: Double) -> String {
        let names = ["zwölf", "eins", "zwei", "drei", "vier", "fünf", "sechs", "sieben", "acht", "neun", "zehn", "elf"]
        let half = Int((h * 2).rounded()), hour = Int((Double(half) / 2).rounded(.down)), odd = half % 2 != 0
        let n = (((hour + (odd ? 1 : 0)) % 12) + 12) % 12
        return (odd ? "halb " : "") + names[n]
    }

    /// Wie regelmäßig du einschläfst, in einem Satz. Zählt die letzten zwei Wochen.
    static func rhythm(_ data: AppData, until last: Day) -> String {
        let l = (0...13).compactMap { i -> (day: Day, bed: Double)? in
            let d = last - i
            return data.health[d.iso]?.bed.map { (d, $0) }
        }
        guard l.count >= needed else {
            let miss = needed - l.count
            return "Noch \(miss == 1 ? "eine Nacht" : "\(Num.words(miss).lowercased()) Nächte"), dann steht hier, wie regelmäßig du schläfst."
        }
        // Ein Ausreißer an jedem Ende zählt nicht, sonst wäre nach einer Silvesternacht alles unregelmäßig
        let s = l.map(\.bed).sorted(), cut = s.count >= 8 ? 1 : 0, low = s[cut], high = s[s.count - 1 - cut]
        let mid = HealthBaseline.median(s) ?? low
        if high - low <= 0.75 { return "Du schläfst jeden Abend etwa um die gleiche Zeit ein, gegen \(word(mid))." }
        /// Wie weit die mittlere Hälfte auseinanderliegt. Ist das mehr als der Unterschied, sagen die beiden Mitten nichts.
        func wide(_ v: [Double]) -> Double { let s = v.sorted(); return s[s.count * 3 / 4] - s[s.count / 4] }
        let work = l.filter { !Bedtime.free($0.day) }.map(\.bed), off = l.filter { Bedtime.free($0.day) }.map(\.bed)
        if work.count >= 3, off.count >= 2, let a = HealthBaseline.median(work), let b = HealthBaseline.median(off), abs(a - b) >= 0.9, abs(a - b) > max(wide(work), wide(off)), word(a) != word(b) {
            return "Vor der Schule schläfst du gegen \(word(a)) ein, sonst gegen \(word(b))."
        }
        if high - low >= 1.75 { return "Du schläfst mal um \(word(low)), mal um \(word(high)) ein." }
        return "Du schläfst meist zwischen \(word(low)) und \(word(high)) ein."
    }
}

extension Science {
    /// Was es zum Schlaf gibt. Das meiste steht schon in den anderen Listen.
    static let sleep: [Finding] = ["food-sleep", "sleep", "skin-sleep"].compactMap { id in (food + training + skin).first { $0.id == id } } + [
        Finding(
            id: "sleep-band", topic: "Wie genau das Armband ist",
            claim: "39 Jugendliche schliefen eine Nacht im Schlaflabor, mit einer Fitbit Charge 3 am Arm. Bei denen ohne Schlafprobleme zeigte sie im Schnitt elf Minuten zu wenig Schlaf an und hielt etwa 40\u{00A0}% vom Tiefschlaf für leichten Schlaf.",
            meaning: "Wie lange und von wann bis wann du schläfst, stimmt also ganz gut, und nur damit rechnet Ascend. Tief und Traum sind grobe Schätzungen.",
            source: "Menghini 2021, Chronobiology International", url: "https://doi.org/10.1080/07420528.2021.1903481"),
    ]
}

/// Die letzten Nächte als schwebende Balken, vom Einschlafen bis zum Aufwachen. Nur Punkte und Flächen, gezeichnet wird in SleepView.
struct NightChart: Equatable {
    enum Look: Equatable {
        /// Mindestens acht Stunden
        case full
        case short
        /// Nur die Dauer ist bekannt. Der Balken steht unten, denn wann es war, weiß niemand.
        case loose
        /// Kommt erst noch
        case planned
        /// Keine Werte
        case none
    }

    struct Bar: Equatable, Identifiable {
        var day: Day
        var look: Look
        /// Mitte des Balkens
        var x: Double
        var top: Double
        var bottom: Double
        /// Darunter, leer wenn kein Platz ist
        var name = ""
        var id: Int { day.index }
    }

    struct Line: Equatable, Identifiable {
        /// Volle Stunde, damit eine Linie mitwandert, wenn sich der Ausschnitt ändert
        var id: Int
        var y: Double
        /// Leer, wenn dort schon dein Ziel steht
        var text: String
    }

    /// Breite eines Balkens
    var thick: Double
    var bars: [Bar]
    var lines: [Line]
    /// Dein Ziel für heute, vom Hinlegen bis zum Aufstehen
    var bed: Line
    var wake: Line
    /// Uhrzeiten sind bekannt. Sonst zeigen die Balken nur, wie lange du geschlafen hast, und bed ist die Linie bei neun Stunden.
    var timed: Bool
    /// Hier fangen die Spalten an
    var left: Double

    /// Platz für die Uhrzeiten links und für die Tage unten
    static let gutter = 44.0, foot = 26.0
    /// So viele Spalten hat das Bild mindestens. Am Anfang füllen es die nächsten Abende.
    static let least = 7

    /// So viele Nächte seit der ersten bekannten, höchstens limit
    static func span(_ data: AppData, until last: Day, limit: Int) -> Int {
        (0..<limit).last { data.health[(last - $0).iso]?.sleep != nil }.map { $0 + 1 } ?? 0
    }

    /// plans: heute und die nächsten Abende
    init(_ data: AppData, plans: [Bedtime.Plan], count: Int, width: Double, height: Double, margin: Double = 24) {
        let last = (plans.first?.day ?? .today) - 1, old = Self.span(data, until: last, limit: count)
        let days = (0..<old).map { last - (old - 1 - $0) }
        let past = days.map { d -> (day: Day, value: HealthDay?) in (d, data.health[d.iso]) }
        let ahead = Array(plans.prefix(max(0, Self.least - old)))
        var clear: [(bed: Double, wake: Double)] = []
        for n in past { if let h = n.value, h.sleep != nil, let b = h.bed, let w = h.wake, w > b { clear.append((b, w)) } }
        let timed = !clear.isEmpty || !past.contains { $0.value?.sleep != nil }

        // Etwas Luft an beiden Enden. Eine wilde Nacht soll aber nicht alles zusammendrücken.
        let beds = clear.map(\.bed) + plans.prefix(1).map(\.bed) + ahead.map(\.bed), wakes = clear.map(\.wake) + plans.prefix(1).map(\.wake) + ahead.map(\.wake)
        let low = timed ? max(-6, (beds.min() ?? -2) - 0.4) : 0
        let high = timed ? min(14, (wakes.max() ?? 8) + 0.4) : max(Bedtime.goal, past.compactMap { $0.value?.sleep }.max() ?? 0) + 0.6
        let floor = height - Self.foot, scale = floor / (high - low)
        func y(_ h: Double) -> Double { timed ? min(floor, max(0, (h - low) * scale)) : floor - h * scale }

        let columns = max(1, past.count + (timed ? ahead.count : 0)), start = margin + Self.gutter, pitch = (width - margin - start) / Double(columns)
        let wide = min(14, (pitch * 0.55).rounded())
        var bars = past.enumerated().map { i, n -> Bar in
            var b = Bar(day: n.day, look: .none, x: start + pitch * (Double(i) + 0.5), top: floor, bottom: floor)
            guard let s = n.value?.sleep else { return b }
            b.look = Nights.full(s) ? .full : .short
            if timed, let bed = n.value?.bed, let wake = n.value?.wake, wake > bed {
                b.top = y(bed)
                b.bottom = max(b.top + wide, y(wake))
            } else {
                if timed { b.look = .loose }
                b.top = max(0, floor - s * scale)
            }
            return b
        }
        if timed {
            bars += ahead.enumerated().map { i, p in
                Bar(day: p.day, look: .planned, x: start + pitch * (Double(past.count + i) + 0.5), top: y(p.bed + Bedtime.drift), bottom: y(p.wake))
            }
        }
        // Bei vielen Nächten stehen unten nur noch die Montage
        for i in bars.indices { bars[i].name = columns <= 14 ? bars[i].day.shortName : bars[i].day.weekday == 0 ? bars[i].day.short : "" }

        let bed = Line(id: 100, y: y(timed ? plans.first?.bed ?? -2 : Bedtime.goal), text: timed ? Bedtime.text(plans.first?.bed ?? -2) : "\(Int(Bedtime.goal))\(Num.gap)h")
        let wake = Line(id: 101, y: y(timed ? plans.first?.wake ?? 7 : 0), text: timed ? Bedtime.text(plans.first?.wake ?? 7) : "")
        let every = timed ? 2 : 3
        lines = stride(from: Int((low / Double(every)).rounded(.up)) * every, through: Int(high.rounded(.down)), by: every).map { h in
            let at = y(Double(h)), close = abs(at - bed.y) < 17 || timed && abs(at - wake.y) < 17
            return Line(id: h, y: at, text: close ? "" : timed ? Bedtime.text(Double(h)) : "\(h)\(Num.gap)h")
        }
        (thick, left, self.timed, self.bars, self.bed, self.wake) = (wide, start, timed, bars, bed, wake)
    }

    /// Welche Nacht liegt unter dem Finger?
    func day(at x: Double) -> Day? {
        bars.min { abs($0.x - x) < abs($1.x - x) }?.day
    }
}
