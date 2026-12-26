import Foundation

/// Eine Rechenaufgabe zum Wachwerden: Sie geht im Kopf, aber nicht im Halbschlaf.
struct Sum: Equatable {
    enum Kind: CaseIterable {
        /// Punkt und Strich zusammen: 17 × 6 + 23
        case mixed
        /// 15 % von 240
        case percent
        /// Drei Viertel von 84
        case part
        /// (48 − 19) × 3
        case bracket
        /// 4x + 7 = 39
        case unknown
        /// 14² + 25 oder 7 × √169
        case square
        /// 6:47 bis 8:12
        case time
        /// Pythagoras: 6² + 8² = c², oder nur zwei Seiten und der rechte Winkel
        case right
        /// Fläche von Rechteck und Dreieck
        case area
    }

    var kind: Kind
    /// Steht groß da, höchstens zwei kurze Zeilen
    var text: String
    /// Steht vor deiner Zahl und sagt, was gesucht ist: "=" oder "x ="
    var lead = ""
    /// Steht dahinter: "Minuten", "cm²"
    var unit = ""
    /// So liest VoiceOver sie vor
    var voice: String
    var answer: Int

    var lines: [String] { text.components(separatedBy: "\n") }
}

// MARK: Würfeln

extension Sum {
    /// Eine Aufgabe dieser Art. Derselbe Zufall gibt immer dieselbe.
    static func make(_ kind: Kind, using g: inout some RandomNumberGenerator) -> Sum {
        var s = roll(kind, &g)
        // Steht das Ergebnis schon da, könnte man es einfach abtippen
        for _ in 0..<50 where s.numbers.contains(s.answer) { s = roll(kind, &g) }
        return s
    }

    /// Alle Zahlen, die in der Aufgabe stehen
    var numbers: [Int] { text.split { !("0"..."9").contains($0) }.compactMap { Int($0) } }

    private static func roll(_ kind: Kind, _ g: inout some RandomNumberGenerator) -> Sum {
        switch kind {
        case .mixed: return mixed(&g)
        case .percent: return percent(&g)
        case .part: return part(&g)
        case .bracket: return bracket(&g)
        case .unknown: return unknown(&g)
        case .square: return square(&g)
        case .time: return time(&g)
        case .right: return right(&g)
        case .area: return area(&g)
        }
    }

    private static func pick(_ r: ClosedRange<Int>, _ g: inout some RandomNumberGenerator) -> Int { Int.random(in: r, using: &g) }

    /// Wie `pick`, aber nie durch zehn teilbar. Mit runden Zahlen rechnet es sich von allein.
    private static func rough(_ r: ClosedRange<Int>, _ g: inout some RandomNumberGenerator) -> Int {
        let n = pick(r, &g)
        return n % 10 != 0 ? n : n < r.upperBound ? n + 1 : n - 1
    }

    /// Eine Rechnung, hinter der nur noch das Ergebnis fehlt
    private static func plain(_ kind: Kind, _ text: String, _ answer: Int) -> Sum { Sum(kind: kind, text: text, lead: "=", voice: say(text), answer: answer) }

    /// Eine Gleichung, in der ein Buchstabe gesucht ist
    private static func find(_ kind: Kind, _ name: String, _ text: String, _ answer: Int, spoken: String? = nil) -> Sum {
        Sum(kind: kind, text: text, lead: name + " =", voice: "\(say(spoken ?? text)). Wie \(kind == .right ? "lang" : "groß") ist \(name)?", answer: answer)
    }

    /// VoiceOver liest Rechenzeichen mal so, mal so und manche gar nicht. Deshalb stehen sie als Worte da.
    private static func say(_ text: String) -> String {
        let words = [(Num.gap, " "), ("(", "Klammer auf "), (")", " Klammer zu"), ("√", "Wurzel aus "), ("²", " zum Quadrat"), ("×", "mal"), (":", "geteilt durch"),
                     ("+", "plus"), ("−", "minus"), ("=", "gleich"), ("%", "Prozent"), ("€", "Euro"), ("x", " x"), ("  ", " ")]
        return words.reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }.trimmingCharacters(in: .whitespaces)
    }

    // MARK: Die einzelnen Arten

    private static func mixed(_ g: inout some RandomNumberGenerator) -> Sum {
        let a = rough(13...28, &g), b = pick(4...9, &g), p = a * b, c = rough(13...79, &g)
        switch pick(0...7, &g) {
        case 0: return plain(.mixed, "\(a) × \(b) + \(c)", p + c)
        case 1: return plain(.mixed, "\(c) + \(a) × \(b)", c + p)
        case 2:
            let less = rough(13...min(79, p - 11), &g)
            return plain(.mixed, "\(a) × \(b) − \(less)", p - less)
        case 3:
            // Von der nächsten runden Zahl weg, die weit genug darüber liegt
            let top = ((p + 12) / 50 + 1) * 50
            return plain(.mixed, "\(top) − \(a) × \(b)", top - p)
        case 4: return plain(.mixed, "\(p) : \(b) + \(c)", a + c)
        case 5: return plain(.mixed, "\(c) + \(p) : \(b)", c + a)
        case 6:
            let (d, e, f, h) = (pick(6...9, &g), pick(6...9, &g), pick(4...9, &g), pick(6...9, &g))
            return plain(.mixed, "\(d) × \(e) + \(f) × \(h)", d * e + f * h)
        default:
            let (d, e, f, h) = (pick(7...9, &g), pick(7...9, &g), pick(3...5, &g), pick(6...9, &g))
            return plain(.mixed, "\(d) × \(e) − \(f) × \(h)", d * e - f * h)
        }
    }

    private static func percent(_ g: inout some RandomNumberGenerator) -> Sum {
        /// Zwanziger, damit jeder Fünferschritt in Prozent glatt aufgeht. Volle Hunderter wären zu leicht.
        func base(_ r: ClosedRange<Int>) -> Int { let k = pick(r, &g); return 20 * (k % 5 == 0 ? k + 1 : k) }
        func share(_ l: [Int]) -> Int { l[pick(0...l.count - 1, &g)] }
        switch pick(0...4, &g) {
        case 0:
            let p = share([15, 20, 25, 30, 35, 40]), n = base(3...9)
            let text = "\(Num.with(Double(n), "€")) minus \(Num.with(Double(p), "%"))"
            return Sum(kind: .percent, text: text, lead: "=", unit: "€", voice: say(text), answer: n - n * p / 100)
        case 1:
            let p = share([5, 15, 20, 25, 30, 40, 60, 75]), n = base(3...12)
            return find(.percent, "x", "\(Num.with(Double(p), "%")) von x sind \(n * p / 100)", n)
        case 2:
            // Mit einem Griff zu machen, dafür sind die Zahlen größer
            let p = share([5, 20, 25]), n = base(13...24)
            return plain(.percent, "\(Num.with(Double(p), "%")) von \(n)", n * p / 100)
        default:
            let p = share([15, 30, 35, 40, 45, 60, 70, 75, 80, 90]), n = base(3...19)
            return plain(.percent, "\(Num.with(Double(p), "%")) von \(n)", n * p / 100)
        }
    }

    private static func part(_ g: inout some RandomNumberGenerator) -> Sum {
        let parts = [(2, 3), (3, 4), (2, 5), (3, 5), (4, 5), (5, 6), (2, 7), (3, 7), (4, 7), (5, 7), (3, 8), (5, 8), (7, 8), (2, 9), (4, 9), (5, 9)]
        let names = [3: "Drittel", 4: "Viertel", 5: "Fünftel", 6: "Sechstel", 7: "Siebtel", 8: "Achtel", 9: "Neuntel"]
        let (top, low) = parts[pick(0...parts.count - 1, &g)], one = low < 6 ? rough(12...29, &g) : rough(7...14, &g)
        return plain(.part, "\(Num.words(top)) \(names[low] ?? "") von \(low * one)", top * one)
    }

    private static func bracket(_ g: inout some RandomNumberGenerator) -> Sum {
        let k = pick(4...8, &g), a = rough(12...49, &g), b = rough(12...39, &g), c = rough(13...45, &g)
        switch pick(0...5, &g) {
        case 0:
            let gap = rough(12...29, &g)
            return plain(.bracket, "(\(a + gap) − \(a)) × \(k)", gap * k)
        case 1:
            let all = rough(17...36, &g), some = rough(7...all - 7, &g)
            return plain(.bracket, "\(k) × (\(some) + \(all - some))", k * all)
        case 2:
            let one = rough(11...19, &g), some = pick(12...k * one - 12, &g)
            return plain(.bracket, "(\(some) + \(k * one - some)) : \(k)", one)
        case 3:
            let one = rough(7...16, &g)
            return plain(.bracket, "(\(k * one + a) − \(a)) : \(k)", one)
        // Hier dreht die Klammer das Minus um
        case 4: return plain(.bracket, "\(c + a) − (\(c + b) − \(b))", a)
        default: return plain(.bracket, "\(a + b + c) − (\(b) + \(c))", a)
        }
    }

    private static func unknown(_ g: inout some RandomNumberGenerator) -> Sum {
        let x = pick(4...15, &g), k = pick(3...9, &g), c = rough(6...39, &g)
        switch pick(0...5, &g) {
        case 0: return find(.unknown, "x", "\(k)x + \(c) = \(k * x + c)", x)
        case 1:
            let less = rough(4...min(39, k * x - 3), &g)
            return find(.unknown, "x", "\(k)x − \(less) = \(k * x - less)", x)
        case 2: return find(.unknown, "x", "\(k * x + c) − \(k)x = \(c)", x)
        case 3: return find(.unknown, "x", "x : \(k) + \(c) = \(x + c)", x * k)
        case 4:
            // Auf beiden Seiten ein x
            let m = pick(1...k - 1, &g)
            return find(.unknown, "x", "\(k)x + \(c) = \(m == 1 ? "" : "\(m)")x + \((k - m) * x + c)", x)
        default:
            // Ohne Malzeichen, das sähe dem x zu ähnlich
            let more = pick(max(2, 12 - x)...14, &g), rest = "(x + \(more)) = \(k * (x + more))"
            return find(.unknown, "x", "\(k)\(rest)", x, spoken: "\(k) × \(rest)")
        }
    }

    private static func square(_ g: inout some RandomNumberGenerator) -> Sum {
        let a = pick(11...16, &g), b = pick(7...9, &g), c = rough(13...79, &g), root = pick(12...18, &g)
        switch pick(0...6, &g) {
        case 0: return plain(.square, "\(a)² + \(c)", a * a + c)
        case 1: return plain(.square, "\(a)² − \(c)", a * a - c)
        // Die Wurzel steht immer hinten, sonst sieht es aus, als gehöre der Rest mit darunter
        case 2: return plain(.square, "\(c) + √\(root * root)", c + root)
        case 3: return plain(.square, "\(b) × √\(root * root)", b * root)
        case 4: return plain(.square, "\(b)² + √\(root * root)", b * b + root)
        case 5:
            let d = pick(b + 1...13, &g)
            return plain(.square, "\(b)² + \(d)²", b * b + d * d)
        default: return plain(.square, "\(a)² − \(b)²", a * a - b * b)
        }
    }

    private static func time(_ g: inout some RandomNumberGenerator) -> Sum {
        var from = 0, long = 0
        if pick(0...3, &g) == 0 {
            // Eine ganze Nacht. Weil das länger dauert, gibt es da nur Fünferschritte.
            from = 5 * pick(258...287, &g)
            long = 5 * pick(77...101, &g)
        } else {
            // Die Minuten am Ende sind kleiner als am Anfang, sonst zieht man nur zwei Zahlen voneinander ab
            let end = rough(3...36, &g), start = rough(end + 9...58, &g)
            from = 60 * pick(5...10, &g) + start
            long = 60 * pick(1...3, &g) + end - start
            if long < 35 { long += 60 }
        }
        func clock(_ m: Int) -> String { Num.clock(m % 1440) }
        func voice(_ m: Int) -> String { let (h, r) = (m % 1440 / 60, m % 60); return "\(h) Uhr" + (r == 0 ? "" : " \(r)") }
        let to = from + long
        return Sum(kind: .time, text: "\(clock(from)) bis \(clock(to))", unit: "Minuten", voice: "Wie viele Minuten sind es von \(voice(from)) bis \(voice(to))?", answer: long)
    }

    private static func right(_ g: inout some RandomNumberGenerator) -> Sum {
        // Drei, vier, fünf selbst fehlt: Das kennt jeder auswendig. Mit den großen geht es nur in die eine Richtung im Kopf.
        let small = [(6, 8, 10), (5, 12, 13), (9, 12, 15), (8, 15, 17), (12, 16, 20), (15, 20, 25)], big = [(7, 24, 25), (10, 24, 26), (18, 24, 30), (30, 40, 50)]
        let way = pick(0...3, &g), all = way < 2 ? small + big : small, (p, q, c) = all[pick(0...all.count - 1, &g)], (a, b) = Bool.random(using: &g) ? (p, q) : (q, p)
        // Mal fehlt c, mal a oder b
        let sides = [("a", a), ("b", b), ("c", c)], (name, answer) = sides[way < 2 ? 2 : way - 2]
        guard Bool.random(using: &g) else {
            let t = sides.map { $0.0 == name ? "\(name)²" : "\($0.1)²" }
            return find(.right, name, "\(t[0]) + \(t[1]) = \(t[2])", answer)
        }
        // Als Dreieck muss man erst selbst auf die Formel kommen
        let given = sides.filter { $0.0 != name }, text = given.map { "\($0.0) = \(Num.with(Double($0.1), "cm"))" }.joined(separator: ", ")
        let voice = "Ein Dreieck hat bei C einen rechten Winkel. \(given[0].0) ist \(given[0].1) Zentimeter lang und \(given[1].0) \(given[1].1) Zentimeter. Wie lang ist \(name)?"
        return Sum(kind: .right, text: text + "\nrechter Winkel bei C", lead: name + " =", unit: "cm", voice: voice, answer: answer)
    }

    private static func area(_ g: inout some RandomNumberGenerator) -> Sum {
        let three = Bool.random(using: &g)
        var (w, h) = (rough(13...27, &g), pick(4...9, &g))
        if three {
            // Eine Seite ist gerade, dann geht die Hälfte glatt auf
            (w, h) = (2 * rough(6...12, &g), rough(6...16, &g))
            if Bool.random(using: &g) { (w, h) = (h, w) }
        }
        let name = three ? "Dreieck" : "Rechteck"
        return Sum(kind: .area, text: "Fläche vom \(name)\n\(Num.with(Double(w), "cm")) breit, \(Num.with(Double(h), "cm")) hoch", unit: "cm²",
                   voice: "Ein \(name) ist \(w) Zentimeter breit und \(h) Zentimeter hoch. Wie viele Quadratzentimeter sind das?", answer: three ? w * h / 2 : w * h)
    }
}

// MARK: Eine Runde

/// Mischt die Arten wie Karten: Jede kommt dran, bevor sich eine wiederholt, und nie dieselbe zweimal hintereinander.
struct SumDeck {
    private var left: [Sum.Kind] = []
    private var last: Sum.Kind?

    mutating func next(using g: inout some RandomNumberGenerator) -> Sum {
        if left.isEmpty {
            left = Sum.Kind.allCases.shuffled(using: &g)
            if left.last == last { left.swapAt(0, left.count - 1) }
        }
        let kind = left.removeLast()
        last = kind
        return Sum.make(kind, using: &g)
    }
}

/// Was gerade dasteht, was getippt ist und wie viele schon richtig sind
struct Quiz {
    private(set) var sum: Sum
    private(set) var typed = ""
    private(set) var solved = 0
    private(set) var missed = 0
    /// Zählt jede neue Aufgabe
    private(set) var turn = 0
    /// Schon beantwortet: Bis zur nächsten Aufgabe zählt kein Tippen mehr
    private(set) var closed = false
    private var deck = SumDeck()
    private var luck: Luck

    /// Ohne Startwert ist es jeden Morgen anders
    init(seed: UInt64 = .random(in: 0 ... .max)) {
        luck = Luck(s: seed)
        sum = deck.next(using: &luck)
    }

    /// Mehr als vier Stellen hat keine Antwort, und vorne steht keine Null
    mutating func press(_ digit: Int) {
        guard !closed, typed.count < 4 else { return }
        typed = typed == "0" ? "\(digit)" : typed + "\(digit)"
    }

    mutating func back() {
        if !closed { typed = String(typed.dropLast()) }
    }

    /// Stimmt es? nil heißt: Es steht noch nichts da
    mutating func enter() -> Bool? {
        guard !closed, let n = Int(typed) else { return nil }
        closed = true
        if n == sum.answer { solved += 1 } else { missed += 1 }
        return n == sum.answer
    }

    mutating func next() {
        (sum, typed, closed) = (deck.next(using: &luck), "", false)
        turn += 1
    }

    private struct Luck: RandomNumberGenerator {
        var s: UInt64
        mutating func next() -> UInt64 {
            s &+= 0x9E37_79B9_7F4A_7C15
            var z = s
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }
}

// MARK: Platz

/// Wie sich Aufgabe, getippte Zahl und Tasten die Höhe teilen. Die Tasten gehen vor: Morgens muss man sie ohne Zielen treffen.
struct SumRoom: Equatable {
    /// Höhe einer Taste
    var key: Double
    /// Luft zwischen zwei Tasten
    var gap: Double
    /// Zeile „Noch 2 Aufgaben“
    var note: Double
    /// Platz für die Aufgabe
    var text: Double
    /// Platz für die getippte Zahl
    var line: Double
    /// Luft über allem, zwischen Aufgabe und Zahl und über den Tasten
    var top: Double
    var mid: Double
    var low: Double

    init(_ height: Double) {
        key = min(80, max(64, height * 0.123))
        gap = height < 440 ? 4 : 8
        let rest = max(0, height - 4 * (key + gap))
        note = min(26, rest * 0.18)
        text = min(116, rest * 0.45)
        line = min(76, rest * 0.29)
        let air = rest - note - text - line
        (top, mid, low) = (air * 0.5, air * 0.3, air * 0.2)
    }

    /// Alle vier Reihen mit der Luft dazwischen
    var pad: Double { 4 * (key + gap) }
    /// Größte Schrift für eine Aufgabe mit so vielen Zeilen. Ist eine davon zu breit, wird sie noch kleiner.
    func size(_ lines: Int) -> Double { min(76, text / 1.2 / Double(max(1, lines))) }
    /// Schrift der getippten Zahl
    var digits: Double { line / 0.885 }
}
