import Foundation

/// Ein Stück Schlaf aus Apple Health. Ohne HealthKit, damit sich alles testen lässt.
struct SleepPart: Equatable {
    enum Kind: Equatable {
        /// Im Bett und wach zählen nie als Schlaf
        case bed, awake
        /// Schlaf ohne genauere Angabe
        case asleep
        /// Leichter, tiefer oder Traumschlaf
        case stage
    }

    var start: Date
    var end: Date
    var kind = Kind.asleep
    /// Kennung der App, die es geschrieben hat
    var source = ""
}

/// Ein Messwert aus Apple Health
struct HealthSample: Equatable {
    var start: Date
    var end: Date
    var value: Double
    var source = ""

    var middle: Date { start.addingTimeInterval(end.timeIntervalSince(start) / 2) }
}

/// Ein Training aus Apple Health
struct HealthWorkout: Equatable {
    var end: Date
    var minutes: Int
    /// Eindeutig Krafttraining, nichts Geratenes
    var strength: Bool
    var source = ""
}

struct Night: Equatable {
    /// Geschlafene Stunden, ohne Wachzeiten
    var hours: Double
    /// Letzte Minute Schlaf
    var end: Date
    var source: String
}

/// Macht aus vielen Schlafabschnitten eine Nacht pro Tag
enum SleepMath {
    typealias Span = (a: Date, b: Date)

    /// Google Health zuerst, dann andere Apps, das iPhone selbst zuletzt
    static func rank(_ source: String) -> Int {
        let s = source.lowercased()
        return s.contains("fitbit") || s.hasPrefix("com.google.") ? 2 : s.hasPrefix("com.apple.") ? 0 : 1
    }

    /// Legt Überlappendes zusammen, damit nichts doppelt zählt
    static func merge(_ l: [Span]) -> [Span] {
        var out: [Span] = []
        for s in l.filter({ $0.b > $0.a }).sorted(by: { $0.a < $1.a }) {
            if let e = out.last, s.a <= e.b { out[out.count - 1].b = max(e.b, s.b) } else { out.append(s) }
        }
        return out
    }

    /// Schneidet off aus l heraus. Beide sind schon zusammengelegt.
    static func cut(_ l: [Span], _ off: [Span]) -> [Span] {
        var out: [Span] = [], i = 0
        for s in l {
            var a = s.a
            while i < off.count, off[i].b <= a { i += 1 }
            for o in off[i...] {
                if o.a >= s.b { break }
                if o.a > a { out.append((a, o.a)) }
                a = max(a, o.b)
            }
            if a < s.b { out.append((a, s.b)) }
        }
        return out
    }

    /// Jede Nacht steht an dem Tag, an dem du aufgewacht bist, und kommt immer nur aus einer Quelle
    static func nights(_ parts: [SleepPart], _ cal: Calendar = .current) -> [Day: Night] {
        var best: [Day: Night] = [:]
        for (source, p) in Dictionary(grouping: parts, by: \.source) {
            for (day, n) in nights(p, from: source, cal) {
                if let b = best[day], (rank(b.source), b.hours, b.source) >= (rank(source), n.hours, source) { continue }
                best[day] = n
            }
        }
        return best
    }

    private static func nights(_ p: [SleepPart], from source: String, _ cal: Calendar) -> [Day: Night] {
        func spans(_ k: SleepPart.Kind) -> [Span] { merge(p.filter { $0.kind == k }.map { ($0.start, $0.end) }) }
        // Manche Apps schreiben „schläft“ über die ganze Nacht und „wach“ obendrauf. Dann gilt „wach“.
        let asleep = merge(spans(.stage) + cut(spans(.asleep), spans(.awake)))
        // Bis anderthalb Stunden wach bleibt es ein Block
        var blocks: [(span: Span, hours: Double)] = []
        for s in asleep {
            let h = s.b.timeIntervalSince(s.a) / 3600
            if let l = blocks.last, s.a.timeIntervalSince(l.span.b) <= 90 * 60 {
                blocks[blocks.count - 1] = ((l.span.a, s.b), l.hours + h)
            } else {
                blocks.append((s, h))
            }
        }
        var out: [Day: Night] = [:]
        for b in blocks {
            // Liegt die Mitte zwischen 21 und 11 Uhr, ist es Nachtschlaf, sonst ein Nickerchen
            let middle = b.span.a.addingTimeInterval(b.span.b.timeIntervalSince(b.span.a) / 2)
            let h = cal.component(.hour, from: middle)
            guard h >= 21 || h < 11 else { continue }
            let day = Day(middle, calendar: cal) + (h >= 21 ? 1 : 0)
            out[day] = Night(hours: (out[day]?.hours ?? 0) + b.hours, end: b.span.b, source: source)
        }
        // Unter drei Stunden war das Band meist nur kurz dran, auch Google wertet das nicht als Nacht
        return out.filter { (3...16).contains($0.value.hours) }
    }

    /// Ist die Nacht von heute schon ganz da? Google Health bringt manchmal erst die halbe, und um fünf schläfst du vielleicht noch weiter.
    /// known: was für heute schon eingetragen ist. moves: wann du dich seitdem bewegt hast, laut Fitbit oder iPhone.
    static func whole(_ n: Night, known: Double?, moves: [Date], now: Date, _ cal: Calendar = .current) -> Bool {
        // Ab sieben Stunden ändert ein fehlender Rest nichts am Training, und mehr als bisher ist nie ein Rückschritt
        if n.hours >= 7 || known.map({ $0 <= n.hours + 0.01 }) == true { return true }
        guard cal.component(.hour, from: now) >= 6 else { return false }
        // Wer wach ist, läuft auch mal. Eine lange Lücke am Morgen heißt, dass noch Schlaf fehlt.
        let signs = [n.end] + moves.filter { $0 > n.end && $0 < now }.sorted() + [now]
        let ten = cal.startOfDay(for: now).addingTimeInterval(10 * 3600)
        return !zip(signs, signs.dropFirst()).enumerated().contains { i, g in
            g.0 < ten && g.1.timeIntervalSince(g.0) > (i == 0 ? 60 : 100) * 60
        }
    }
}

/// Setzt die Werte aus Apple Health zu Tagen zusammen
enum HealthDays {
    /// Pro Tag nur eine Quelle, die beste
    private static func best(_ l: [HealthSample], _ day: (HealthSample) -> Day) -> [Day: [HealthSample]] {
        Dictionary(grouping: l, by: day).mapValues { v in
            let one = v.map(\.source).max { (SleepMath.rank($0), $0) < (SleepMath.rank($1), $1) }
            return v.filter { $0.source == one }
        }
    }

    /// Ruhepuls: Der letzte Wert des Tages zählt, weil er über den Tag genauer wird.
    /// Die Mitte des Zeitraums trifft den Tag auch dann, wenn der Wert über die ganze Nacht oder den ganzen Tag geht.
    static func pulse(_ l: [HealthSample], _ cal: Calendar = .current) -> [Day: Double] {
        best(l) { Day($0.middle, calendar: cal) }.mapValues { v in
            var last = v[0]
            for s in v where s.end >= last.end { last = s }
            return last.value
        }
    }

    /// Atmung und HRV: Mittel der Nacht. Was abends ab 18 Uhr liegt, gehört schon zum nächsten Morgen.
    static func night(_ l: [HealthSample], _ cal: Calendar = .current) -> [Day: Double] {
        func hour(_ s: HealthSample) -> Int { cal.component(.hour, from: s.middle) }
        return best(l) { Day($0.middle, calendar: cal) + (hour($0) >= 18 ? 1 : 0) }.mapValues { v in
            // Ein Wert vom Nickerchen zählt nur, wenn es sonst keinen gibt
            let asleep = v.filter { hour($0) >= 18 || hour($0) < 12 }, use = asleep.isEmpty ? v : asleep
            return use.reduce(0) { $0 + $1.value } / Double(use.count)
        }
    }

    /// Alles zusammen, ab dem Tag first. whole: Die Nacht von heute ist schon ganz da.
    static func build(nights: [Day: Night], whole: Bool, pulse: [HealthSample], breath: [HealthSample], hrv: [HealthSample],
                      first: Day, now: Date, _ cal: Calendar = .current) -> [Day: HealthDay] {
        var out: [Day: HealthDay] = [:]
        for (d, n) in nights { out[d, default: HealthDay()].sleep = n.hours }
        for (d, v) in self.pulse(pulse, cal) { out[d, default: HealthDay()].restingHR = v }
        for (d, v) in night(breath, cal) { out[d, default: HealthDay()].respiration = v }
        for (d, v) in night(hrv, cal) { out[d, default: HealthDay()].hrv = v }
        // Fehlt noch Schlaf, stimmen auch Puls und Atmung nicht. Ohne Nacht wartet der Puls bis zum Mittag.
        let today = Day(now, calendar: cal)
        if nights[today] == nil ? cal.component(.hour, from: now) < 12 : !whole { out[today] = nil }
        return out.filter { $0.key >= first && $0.key <= today }
    }

    /// Das letzte Krafttraining der letzten drei Stunden. own ist Ascend selbst und zählt nicht.
    static func strength(_ l: [HealthWorkout], own: String, now: Date) -> HealthWorkout? {
        l.filter { w in
            let ago = now.timeIntervalSince(w.end)
            return w.strength && w.minutes >= 15 && w.source != own && ago > -60 && ago < 3 * 3600
        }
        .max { $0.end < $1.end }
    }
}

/// Apple Health antwortet manchmal gar nicht. Dann geht es nach einer Weile ohne weiter.
enum Patience {
    struct Late: Error {}

    /// Weckt den Wartenden genau einmal, egal wer zuerst kommt
    private final class Gate<T>: @unchecked Sendable {
        private let lock = NSLock()
        private var waiting: CheckedContinuation<T, Error>?

        init(_ c: CheckedContinuation<T, Error>) { waiting = c }

        func open(_ r: Result<T, Error>) {
            lock.lock()
            let c = waiting
            waiting = nil
            lock.unlock()
            c?.resume(with: r)
        }
    }

    /// Eine Gruppe von Aufgaben würde hier nicht reichen: Sie wartet auch auf die, die hängt.
    static func wait<T>(_ seconds: Double, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<T, Error>) in
            let gate = Gate(c)
            let job = Task.detached {
                do { gate.open(.success(try await work())) } catch { gate.open(.failure(error)) }
            }
            Task.detached {
                try? await Task.sleep(for: .seconds(seconds))
                gate.open(.failure(Late()))
                job.cancel()
            }
        }
    }
}
