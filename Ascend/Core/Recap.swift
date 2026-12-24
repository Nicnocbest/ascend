import Foundation

/// Ein Kalendermonat, für den Rückblick
struct Month: Hashable, Comparable, Identifiable {
    /// Monate seit Januar im Jahr 0
    let index: Int

    init(index: Int) { self.index = index }
    init(_ day: Day) { let c = day.ymd; index = c.y * 12 + c.m - 1 }

    var id: Int { index }
    var year: Int { index / 12 }
    var name: String { Day.months[index % 12] }
    var first: Day { Day(year, index % 12 + 1, 1) }
    var last: Day { Month(index: index + 1).first - 1 }
    var previous: Month { Month(index: index - 1) }
    func contains(_ d: Day) -> Bool { d >= first && d <= last }
    static func < (l: Month, r: Month) -> Bool { l.index < r.index }
}

/// Was im Report steht: welcher Monat, ob er schon offen ist und welche es davor gab
struct RecapEntry: Equatable {
    var month: Month
    var open: Bool
    /// Tage bis zum letzten des Monats
    var left: Int
    /// Neuester zuerst
    var earlier: [Month]

    /// Offen ab dem letzten Tag, und in den ersten zehn Tagen danach steht der alte Monat noch vorne
    static func on(_ today: Day, start: Day) -> RecapEntry {
        let now = Month(today), begin = Month(start)
        let old = today.ymd.d <= 10 && now.previous >= begin
        let month = old ? now.previous : now
        let left = max(0, month.last - today)
        let earlier = stride(from: month.index - 1, through: begin.index, by: -1).map { Month(index: $0) }
        return RecapEntry(month: month, open: old || left == 0, left: left, earlier: earlier)
    }
}

/// Alles, was der Rückblick zeigt. Was es nicht gibt, ist nil oder 0 und bekommt keine Seite.
struct Recap: Equatable {
    struct Gain: Equatable { var name: String; var percent: Double }
    struct Night: Equatable { var day: Day; var hours: Double }
    enum Page: Equatable { case cover, training, face, sleep, habits, stars }

    var month: Month
    var trainings = 0
    var sets = 0
    var gain: Gain? = nil
    /// Schnitt ab drei Nächten
    var sleep: Double? = nil
    var best: Night? = nil
    /// Erstes und letztes Foto von vorne, nur wenn es zwei Tage gibt
    var faces: [FaceEntry] = []
    var photos = 0
    var care = 0
    var creatine = 0
    /// Die vollen Tage
    var stars: [Day] = []
    /// So viele Tage zählen: ab App-Start, heute nur, wenn er schon voll ist
    var days = 0
    var streak = 0
    /// Läuft der Monat noch?
    var running = false
    /// Werte aus dem Monat davor, nur wenn die App ihn ganz miterlebt hat
    var trainingsBefore: Int? = nil
    var sleepBefore: Double? = nil

    static func of(_ data: AppData, _ month: Month, today: Day) -> Recap {
        var r = base(data, month, today: today)
        let before = month.previous
        if data.startDay <= before.first {
            let p = base(data, before, today: today)
            if p.trainings > 0 { r.trainingsBefore = p.trainings }
            r.sleepBefore = p.sleep
        }
        return r
    }

    /// Die vollen Tage eines Monats, ab App-Start
    static func stars(_ data: AppData, _ month: Month, today: Day) -> [Day] {
        let from = max(month.first, data.startDay), to = min(month.last, today)
        guard from <= to else { return [] }
        return (0...(to - from)).map { from + $0 }.filter { data.checks[$0.iso]?.star == true }
    }

    private static func base(_ data: AppData, _ month: Month, today: Day) -> Recap {
        var r = Recap(month: month)
        r.running = today <= month.last
        let from = max(month.first, data.startDay), to = min(month.last, today)
        guard from <= to else { return r }
        let days = (0...(to - from)).map { from + $0 }

        let done = data.sessions.filter { $0.day >= from && $0.day <= to }
        r.trainings = done.count
        r.sets = done.flatMap(\.logs).reduce(0) { $0 + $1.sets.count }
        r.gain = gain(data, from, to)

        let nights = days.compactMap { d in data.health[d.iso]?.sleep.map { Night(day: d, hours: $0) } }
        if nights.count >= 3 {
            r.sleep = nights.reduce(0) { $0 + $1.hours } / Double(nights.count)
            r.best = nights.max { $0.hours < $1.hours }
        }

        let front = data.faces(.front).filter { $0.guided && $0.day >= from && $0.day <= to }
        if let a = front.first, let b = front.last, a.day < b.day { r.faces = [a, b] }
        r.photos = Set(front.map(\.day)).count
        r.care = data.care == nil ? 0 : days.filter { Ascent.cared(data, $0) }.count
        r.creatine = days.filter { data.checks[$0.iso]?.creatine == true }.count

        r.stars = stars(data, month, today: today)
        // Heute ist noch offen und damit nicht verpasst. An kranken Tagen fehlt auch nichts.
        let ill = { (d: Day) in Sick.on(data, d, today: today) }
        r.days = days.filter { r.stars.contains($0) || $0 != today && !ill($0) }.count
        var run = 0, last: Day?
        for d in r.stars {
            // Eine Reihe reißt nicht, nur weil du dazwischen krank warst
            run = last.map { l in (l.index + 1..<d.index).allSatisfy { ill(Day(index: $0)) } } == true ? run + 1 : 1
            last = d
            r.streak = max(r.streak, run)
        }
        return r
    }

    /// Die Übung, die in diesem Monat am meisten zugelegt hat: letztes Mal gegen den Stand davor, sonst gegen das erste Mal im Monat
    private static func gain(_ data: AppData, _ from: Day, _ to: Day) -> Gain? {
        var top: Gain?
        for e in Library.all where e.kind != .hold {
            let p = Strength.series(data, e.id)
            let inside = p.filter { $0.day >= from && $0.day <= to }
            guard let now = inside.last, let old = p.last(where: { $0.day < from }) ?? inside.first, old.day < now.day, old.value > 0 else { continue }
            let c = (now.value / old.value - 1) * 100
            if c >= 1.5, c > (top?.percent ?? 0) { top = Gain(name: e.name, percent: c) }
        }
        return top
    }

    var pages: [Page] {
        var out: [Page] = [.cover]
        if trainings > 0 { out.append(.training) }
        if !faces.isEmpty { out.append(.face) }
        if sleep != nil { out.append(.sleep) }
        if photos + care + creatine > 0 { out.append(.habits) }
        out.append(.stars)
        return out
    }

    // MARK: Sätze

    var title: String { "Dein \(month.name)" }

    /// Unter dem Titel: ab wann gezählt wird
    func span(start: Day) -> String {
        if start > month.first, month.contains(start) { return "Dein erster Monat, ab dem \(start.dayMonth)." }
        return "\(month.name) \(month.year)"
    }

    var trainingWord: String { trainings == 1 ? "Training" : "Trainings" }
    var setLine: String { sets == 1 ? "Zusammen 1 Satz." : "Zusammen \(sets) Sätze." }
    /// Nur wenn es mehr geworden ist, sonst wäre es ein Vorwurf
    var trainingCompare: String? { trainingsBefore.flatMap { $0 < trainings ? "Im \(month.previous.name) waren es \($0)." : nil } }
    var sleepCompare: String? { sleepBefore.map { "Im \(month.previous.name) waren es \(Num.hours($0))." } }

    var starLine: String {
        if stars.isEmpty { return running ? "Noch kein Stern. Der erste geht auf, wenn an einem Tag alles drin ist." : "In diesem Monat ging kein Stern auf. Der nächste Himmel ist noch frei." }
        if stars.count == days { return days == 1 ? "Ein Tag, und da war alles drin." : "An allen \(days) Tagen war alles drin." }
        return "An \(stars.count) von \(days) Tagen war alles drin."
    }

    /// Die Zeilen auf der Seite zum Drangebliebenen
    var habits: [(name: String, value: Int)] {
        [("Tage mit Foto", photos), ("Tage mit Pflege", care), ("Tage mit Kreatin", creatine), ("Volle Tage am Stück", streak > 1 ? streak : 0)].filter { $0.1 > 0 }
    }

    /// Für VoiceOver: jede Seite in einem Stück
    func spoken(_ page: Page, start: Day) -> String {
        switch page {
        case .cover: return "\(title). \(span(start: start))"
        case .training:
            var t = "\(trainings) \(trainingWord). \(setLine)"
            if let g = gain { t += " Am stärksten zugelegt: \(g.name), \(Num.change(g.percent))." }
            if let c = trainingCompare { t += " \(c)" }
            return t
        case .face: return "Dein Gesicht: links das Foto vom \(faces.first?.day.dayMonth ?? ""), rechts das vom \(faces.last?.day.dayMonth ?? "")."
        case .sleep:
            var t = "Schlaf: im Schnitt \(Num.hours(sleep ?? 0)) Stunden pro Nacht."
            if let b = best { t += " Beste Nacht zum \(b.day.dayMonth) mit \(Num.hours(b.hours)) Stunden." }
            if let c = sleepCompare { t += " \(c)" }
            return t
        case .habits: return "Drangeblieben. " + habits.map { "\($0.name): \($0.value)" }.joined(separator: ", ") + "."
        case .stars: return "Dein Sternbild. \(starLine)"
        }
    }
}

/// Das Sternbild eines Monats. Jeder volle Tag ist ein Stern; derselbe Monat mit denselben Tagen sieht immer gleich aus.
struct Asterism: Equatable {
    struct Star: Equatable {
        /// x von 0 bis 1, y von 0 bis height
        var x: Double
        var y: Double
        /// 2 hell, 1 mittel, 0 klein
        var rank: Int
        var day: Day
    }
    struct Line: Equatable {
        var a: Int
        var b: Int
        /// Gehört zum Rückgrat der Figur, nicht nur ein Seitenarm
        var main = false
    }

    static let height = 1.2

    struct Speck: Equatable { var x: Double; var y: Double; var size: Double; var light: Double }

    /// Ganz feiner Staub dahinter, damit auch drei Sterne in einem Himmel stehen
    static func dust(_ month: Month) -> [Speck] {
        var d = Dice(month.index &* 977 &+ 5)
        return (0..<70).map { _ in Speck(x: d.next(), y: d.next() * height, size: 0.5 + 0.35 * d.next(), light: 0.08 + 0.16 * d.next()) }
    }

    /// In der Reihenfolge der Tage
    var stars: [Star]
    /// In der Reihenfolge, in der sie sich ziehen: jede setzt an einer früheren an
    var lines: [Line]

    init(_ month: Month, _ days: [Day]) {
        stars = Self.place(month, days.sorted())
        lines = Self.grow(Self.spine(Self.connect(stars), stars), stars)
    }

    private struct Dice {
        var s: UInt64
        init(_ seed: Int) { s = UInt64(bitPattern: Int64(seed)) &* 0x9E37_79B9_7F4A_7C15 &+ 0x2545_F491_4F6C_DD1D }
        /// 0…1
        mutating func next() -> Double {
            s = s &+ 0x9E37_79B9_7F4A_7C15
            var x = s
            x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
            x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
            return Double((x ^ (x >> 31)) % 1_000_000) / 1_000_000
        }
    }

    /// Jeder Monat hat eine eigene geschwungene Achse, um die sich die Sterne sammeln. Ein neuer Stern verschiebt keinen alten.
    private static func place(_ month: Month, _ days: [Day]) -> [Star] {
        var d = Dice(month.index)
        // Schräg von unten nach oben, mal nach rechts, mal nach links
        let side = month.index % 2 == 0 ? 1.0 : -1.0
        let tilt = (0.20 + 0.20 * d.next()) * side, bend = (0.17 + 0.08 * d.next()) * (d.next() < 0.5 ? 1 : -1)
        let waves = 1.0 + 0.8 * d.next(), phase = d.next() * 0.8 - 0.4, begin = d.next()
        func spine(_ u: Double) -> (Double, Double) {
            (0.5 + tilt * (2 * u - 1) + bend * sin(.pi * (waves * u + phase)), height * (0.90 - 0.80 * u))
        }
        var out: [Star] = []
        for (k, day) in days.enumerated() {
            var r = Dice(day.index &* 31 &+ 7)
            // Der goldene Schnitt füllt die Achse gleichmäßig, egal wie viele Sterne es werden
            let at = (begin + Double(k) * 0.618_033_988_75).truncatingRemainder(dividingBy: 1)
            var best = (score: -Double.infinity, x: 0.5, y: height / 2)
            for _ in 0..<80 {
                let u = min(1, max(0, at + (r.next() - 0.5) * 0.22))
                let v = (r.next() + r.next() - 1) * 0.36
                let c = spine(u)
                let x = c.0 + v, y = c.1 + (r.next() - 0.5) * 0.12
                guard x > 0.07, x < 0.93, y > 0.07, y < height - 0.07 else { continue }
                let near = out.map { hypot($0.x - x, $0.y - y) }.min() ?? 1
                var score = min(near, 0.17) - 0.10 * abs(v)
                // Der dritte soll nicht auf der Geraden der ersten beiden liegen
                if out.count == 2 {
                    let a = out[0], b = out[1]
                    score += 0.7 * min(0.16, abs((b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x)) / max(1e-9, hypot(b.x - a.x, b.y - a.y)))
                }
                if score > best.score { best = (score, x, y) }
            }
            out.append(Star(x: best.x, y: best.y, rank: 0, day: day))
        }
        // Wenige helle, einige mittlere, der Rest klein
        var luck: [(Double, Int)] = out.indices.map { i in var r = Dice(out[i].day.index &* 101 &+ month.index); return (r.next(), i) }
        luck.sort { $0.0 > $1.0 }
        let bright = out.isEmpty ? 0 : max(1, (out.count + 3) / 7), middle = bright + max(1, out.count / 3)
        for (place, l) in luck.enumerated() { out[l.1].rank = place < bright ? 2 : place < middle ? 1 : 0 }
        return out
    }

    /// Kürzeste Verbindungen zuerst (so entsteht ein Baum ohne Kreuzungen), höchstens drei Linien je Stern, dazu eine geschlossene Form
    private static func connect(_ s: [Star]) -> [Line] {
        guard s.count > 1 else { return [] }
        var pairs: [(d: Double, a: Int, b: Int)] = []
        for a in s.indices { for b in s.indices where b > a { pairs.append((hypot(s[a].x - s[b].x, s[a].y - s[b].y), a, b)) } }
        pairs.sort { ($0.d, $0.a, $0.b) < ($1.d, $1.a, $1.b) }
        var lines: [Line] = [], group = Array(s.indices), degree = [Int](repeating: 0, count: s.count)
        // Erst streng, dann ohne Rücksicht auf Form, damit sicher alle dranhängen
        for strict in [true, false] {
            for p in pairs where group[p.a] != group[p.b] {
                let line = Line(a: p.a, b: p.b)
                guard !crosses(line, lines, s) else { continue }
                if strict, degree[p.a] > 2 || degree[p.b] > 2 || grazes(line, s) || sharp(line, lines, s, below: 0.5) { continue }
                lines.append(line)
                degree[p.a] += 1
                degree[p.b] += 1
                let old = group[p.b], new = group[p.a]
                for i in group.indices where group[i] == old { group[i] = new }
            }
        }
        if s.count >= 5 {
            // Eine Schlaufe wie der Kasten im Großen Wagen: vier oder fünf Sterne im Ring
            for p in pairs where p.d < 0.42 {
                let line = Line(a: p.a, b: p.b)
                guard degree[p.a] < 3, degree[p.b] < 3, let n = steps(p.a, p.b, lines), n == 3 || n == 4,
                      !crosses(line, lines, s), !grazes(line, s), !sharp(line, lines, s, below: 0.7) else { continue }
                lines.append(Line(a: p.a, b: p.b, main: true))
                break
            }
        }
        return lines
    }

    /// Der längste Weg durch die Figur und die Schlaufe werden heller, die Seitenarme bleiben leise
    private static func spine(_ lines: [Line], _ s: [Star]) -> [Line] {
        guard !lines.isEmpty else { return [] }
        /// Weiteste Stelle von einem Stern aus, mit den Linien dorthin
        func far(_ from: Int) -> (end: Int, path: [Int]) {
            var path: [Int: [Int]] = [from: []], reach = [from: 0.0], edge = [from]
            while let at = edge.popLast() {
                for (i, l) in lines.enumerated() where l.a == at || l.b == at {
                    let to = l.a == at ? l.b : l.a
                    guard path[to] == nil else { continue }
                    path[to] = (path[at] ?? []) + [i]
                    reach[to] = (reach[at] ?? 0) + hypot(s[at].x - s[to].x, s[at].y - s[to].y)
                    edge.append(to)
                }
            }
            let end = reach.max { ($0.value, $0.key) < ($1.value, $1.key) }?.key ?? from
            return (end, path[end] ?? [])
        }
        var out = lines
        for i in far(far(lines[0].a).end).path { out[i].main = true }
        return out
    }

    /// Von einem Ende aus, damit beim Zeichnen nichts in der Luft anfängt
    private static func grow(_ lines: [Line], _ s: [Star]) -> [Line] {
        var left = lines, out: [Line] = [], seen: [Int] = []
        let ends = s.indices.filter { i in lines.filter { $0.a == i || $0.b == i }.count == 1 }
        guard let start = (ends.isEmpty ? Array(s.indices) : ends).max(by: { s[$0].y < s[$1].y }) else { return [] }
        seen = [start]
        var next = 0
        while next < seen.count {
            let at = seen[next]
            next += 1
            for l in left where l.a == at || l.b == at {
                let to = l.a == at ? l.b : l.a
                out.append(Line(a: at, b: to, main: l.main))
                if !seen.contains(to) { seen.append(to) }
            }
            left.removeAll { $0.a == at || $0.b == at }
        }
        return out
    }

    static func crosses(_ l: Line, _ others: [Line], _ s: [Star]) -> Bool {
        func turn(_ a: Star, _ b: Star, _ c: Star) -> Double { (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x) }
        return others.contains { o in
            guard o.a != l.a, o.a != l.b, o.b != l.a, o.b != l.b else { return false }
            return turn(s[l.a], s[l.b], s[o.a]) * turn(s[l.a], s[l.b], s[o.b]) < 0 && turn(s[o.a], s[o.b], s[l.a]) * turn(s[o.a], s[o.b], s[l.b]) < 0
        }
    }

    /// Läuft die Linie so dicht an einem fremden Stern vorbei, dass man ihn für verbunden hält?
    private static func grazes(_ l: Line, _ s: [Star]) -> Bool {
        let a = s[l.a], b = s[l.b], dx = b.x - a.x, dy = b.y - a.y
        let len = max(1e-9, dx * dx + dy * dy)
        return s.indices.contains { i in
            guard i != l.a, i != l.b else { return false }
            let t = max(0, min(1, ((s[i].x - a.x) * dx + (s[i].y - a.y) * dy) / len))
            return hypot(a.x + t * dx - s[i].x, a.y + t * dy - s[i].y) < 0.035
        }
    }

    /// Zwei Linien aus einem Stern fast in dieselbe Richtung sehen wie ein Fehler aus
    private static func sharp(_ l: Line, _ others: [Line], _ s: [Star], below: Double) -> Bool {
        for o in others {
            for (hub, far) in [(l.a, l.b), (l.b, l.a)] where o.a == hub || o.b == hub {
                let other = o.a == hub ? o.b : o.a
                let ux = s[far].x - s[hub].x, uy = s[far].y - s[hub].y, vx = s[other].x - s[hub].x, vy = s[other].y - s[hub].y
                let cosine = (ux * vx + uy * vy) / max(1e-9, hypot(ux, uy) * hypot(vx, vy))
                if acos(max(-1, min(1, cosine))) < below { return true }
            }
        }
        return false
    }

    /// Wie viele Linien liegen zwischen zwei Sternen?
    private static func steps(_ a: Int, _ b: Int, _ lines: [Line]) -> Int? {
        var seen: Set<Int> = [a], edge = [a], n = 0
        while !edge.isEmpty {
            n += 1
            var next: [Int] = []
            for l in lines {
                for (x, y) in [(l.a, l.b), (l.b, l.a)] where edge.contains(x) && !seen.contains(y) {
                    if y == b { return n }
                    seen.insert(y)
                    next.append(y)
                }
            }
            edge = next
        }
        return nil
    }
}
