import Foundation

/// Rechnet aus, was dasteht: Punkt vor Strich, Klammern, ² und √. Kennt nur den Text, nicht den Weg, auf dem die Aufgabe entstanden ist.
private struct Calc {
    private var s: [Character], i = 0
    /// Was x, a, b oder c gerade ist
    private let letter: Int

    /// nil heißt: Es geht nicht glatt auf, wird negativ oder ist gar keine Rechnung
    static func value(_ text: some StringProtocol, _ letter: Int = 0) -> Int? {
        var c = Calc(s: Array(text).filter { !$0.isWhitespace }, letter: letter)
        let v = c.sum()
        return c.i == c.s.count ? v : nil
    }

    private init(s: [Character], letter: Int) { (self.s, self.letter) = (s, letter) }

    private mutating func eat(_ l: Character...) -> Character? {
        guard i < s.count, l.contains(s[i]) else { return nil }
        i += 1
        return s[i - 1]
    }

    private mutating func sum() -> Int? {
        guard var v = product() else { return nil }
        while let sign = eat("+", "−") {
            guard let w = product() else { return nil }
            v = sign == "+" ? v + w : v - w
            if v < 0 { return nil }
        }
        return v
    }

    private mutating func product() -> Int? {
        guard var v = factor() else { return nil }
        while i < s.count {
            if eat("×") != nil {
                guard let w = factor() else { return nil }
                v *= w
            } else if eat(":") != nil {
                guard let w = factor(), w > 0, v % w == 0 else { return nil }
                v /= w
            } else if s[i] == "(" || s[i].isLowercase {
                // 4x und 6(x + 5)
                guard let w = factor() else { return nil }
                v *= w
            } else { break }
        }
        return v
    }

    private mutating func factor() -> Int? {
        guard i < s.count else { return nil }
        var v: Int
        if eat("√") != nil {
            guard let n = factor(), let r = (0...100).first(where: { $0 * $0 == n }) else { return nil }
            v = r
        } else if eat("(") != nil {
            guard let n = sum(), eat(")") != nil else { return nil }
            v = n
        } else if eat("x", "a", "b", "c") != nil {
            v = letter
        } else {
            var digits = ""
            while let d = eat("0", "1", "2", "3", "4", "5", "6", "7", "8", "9") { digits.append(d) }
            guard let n = Int(digits) else { return nil }
            v = n
        }
        return eat("²") != nil ? v * v : v
    }
}

/// Alle Zahlen, die in einem Text stehen
private func digits(_ t: String) -> [Int] { t.split { !$0.isASCII || !$0.isNumber }.compactMap { Int($0) } }

/// Stimmt die Antwort, wenn man nur den Text kennt?
private func proves(_ s: Sum) -> Bool {
    let n = digits(s.text), t = s.text.replacingOccurrences(of: "\u{00A0}", with: " "), a = s.answer
    switch s.kind {
    case .mixed, .bracket, .square: return Calc.value(t) == a
    case .right where t.hasSuffix(" cm\nrechter Winkel bei C"):
        // Zwei Seiten stehen da, die dritte ist gesucht. c liegt dem rechten Winkel gegenüber.
        var side = [String(s.lead.prefix(1)): a]
        for part in t.components(separatedBy: "\n")[0].components(separatedBy: ", ") { side[String(part.prefix(1))] = digits(part).first }
        guard n.count == 2, side.count == 3, let a = side["a"], let b = side["b"], let c = side["c"] else { return false }
        return a * a + b * b == c * c
    case .unknown, .right:
        let l = t.components(separatedBy: " = ")
        guard l.count == 2 else { return false }
        func fits(_ v: Int) -> Bool { Calc.value(l[0], v).map { $0 == Calc.value(l[1], v) } ?? false }
        // Die Lösung passt, die Zahlen daneben nicht
        return fits(a) && (max(0, a - 5)...a + 5).allSatisfy { $0 == a || !fits($0) }
    case .percent:
        if t.hasSuffix("%") { return n.count == 2 && t == "\(n[0]) € minus \(n[1]) %" && n[0] * (100 - n[1]) == 100 * a }
        if t.contains("x") { return n.count == 2 && t == "\(n[0]) % von x sind \(n[1])" && n[0] * a == 100 * n[1] }
        return n.count == 2 && t == "\(n[0]) % von \(n[1])" && n[0] * n[1] == 100 * a
    case .part:
        let top = ["Zwei": 2, "Drei": 3, "Vier": 4, "Fünf": 5, "Sieben": 7], low = ["Drittel": 3, "Viertel": 4, "Fünftel": 5, "Sechstel": 6, "Siebtel": 7, "Achtel": 8, "Neuntel": 9]
        let w = t.components(separatedBy: " ")
        guard w.count == 4, w[2] == "von", n.count == 1, let p = top[w[0]], let q = low[w[1]], p < q else { return false }
        return p * n[0] == q * a
    case .time:
        guard n.count == 4, n[0] < 24, n[2] < 24, n[1] < 60, n[3] < 60, t == String(format: "%d:%02d bis %d:%02d", n[0], n[1], n[2], n[3]) else { return false }
        return (n[2] * 60 + n[3] - n[0] * 60 - n[1] + 1440) % 1440 == a
    case .area:
        guard n.count == 2, let name = t.components(separatedBy: "\n").first else { return false }
        return name == "Fläche vom Rechteck" ? n[0] * n[1] == a : name == "Fläche vom Dreieck" && n[0] * n[1] == 2 * a
    }
}

/// Breite einer Zeile in der schmalen Schrift, bezogen auf ihre Größe. Gemessen an echten Bildern und überall etwas aufgerundet.
private func wide(_ line: String) -> Double {
    line.reduce(0) { $0 + ("mwW%".contains($1) ? 0.6 : " iltrfj:,.()²\u{00A0}".contains($1) ? 0.26 : 0.41) }
}

/// Rechnen zum Aufwachen
func testSums() {
    var g = Rng(s: 19)

    // Erst der Rechner selbst: Er darf keine falsche Aufgabe durchwinken
    check(Calc.value("17 × 6 + 23") == 125 && Calc.value("23 + 17 × 6") == 125 && Calc.value("200 − 4 × (3 + 2)²") == 100 && Calc.value("96 : 8 + √144") == 24, "Punkt vor Strich")
    check(Calc.value("4x + 7", 8) == 39 && Calc.value("6(x + 5)", 4) == 54 && Calc.value("a² + 9²", 12) == 225, "Mit Buchstaben")
    check(Calc.value("7 : 2") == nil && Calc.value("3 − 5") == nil && Calc.value("√15") == nil && Calc.value("3 +") == nil && Calc.value("(3") == nil && Calc.value("drei") == nil, "Was nicht aufgeht")
    check(!proves(Sum(kind: .mixed, text: "17 × 6 + 23", voice: "", answer: 126)) && !proves(Sum(kind: .time, text: "6:47 bis 8:12", voice: "", answer: 84)) && proves(Sum(kind: .time, text: "23:35 bis 7:45", voice: "", answer: 490)), "Falsches fällt auf")

    // Jede Art viele Male: stimmt, passt aufs Display und lässt sich vorlesen
    let words = Set("abcdefghijklmnopqrstuvwxyzäöüßABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 .?")
    var wrong: [String] = [], outside: [String] = [], long: [String] = [], mute: [String] = [], given: [String] = [], least = 99.0
    for k in Sum.Kind.allCases {
        var seen = Set<String>(), answers = Set<Int>()
        for _ in 0..<1200 {
            let s = Sum.make(k, using: &g), what = "\(s.text) \(s.lead) \(s.answer)"
            if s.kind != k || !proves(s) { wrong.append(what) }
            if !(2...999).contains(s.answer) || digits(s.text).contains(where: { $0 > 999 }) { outside.append(what) }
            if digits(s.text).contains(s.answer) { given.append(what) }
            let size = 340 / (s.lines.map(wide).max() ?? 99)
            least = min(least, size)
            if s.lines.count > 2 || s.lines.contains("") || size < 40 { long.append(what) }
            // Beim Vorlesen kommen dieselben Zahlen in derselben Reihenfolge, aber kein einziges Rechenzeichen
            if digits(s.voice) != digits(s.text).filter({ k != .time || $0 > 0 }) || !Set(s.voice).isSubset(of: words) || s.voice.contains("  ") { mute.append(s.voice) }
            // Was gesucht ist, steht vor oder hinter deiner Zahl
            if s.lead.isEmpty && s.unit.isEmpty || (s.lead.hasPrefix("x") && !s.text.contains("x")) { mute.append(what) }
            seen.insert(s.text)
            answers.insert(s.answer)
        }
        check(seen.count >= (k == .right ? 80 : 150) && answers.count >= (k == .right ? 12 : 25), "Abwechslung \(k): \(seen.count) Aufgaben, \(answers.count) Ergebnisse")
    }
    check(wrong.isEmpty, "Nachgerechnet: \(wrong.prefix(4))")
    check(outside.isEmpty, "Ergebnis zwischen 2 und 999: \(outside.prefix(4))")
    check(given.isEmpty, "Das Ergebnis steht nicht schon da: \(given.prefix(4))")
    check(long.isEmpty, "Höchstens zwei Zeilen und groß: \(long.prefix(4))")
    check(mute.isEmpty, "Vorgelesen: \(mute.prefix(4))")
    print("  Rechnen: kleinste Schrift bei 340 Punkt Breite etwa \(Num.de(least, 0))")

    // Runde Zahlen wären geschenkt
    var easy = 0
    for _ in 0..<400 { let n = digits(Sum.make(.mixed, using: &g).text); if n.dropFirst().contains(where: { $0 % 10 == 0 }) { easy += 1 } }
    check(easy < 60, "Selten runde Zahlen: \(easy)")

    // Gemischt: Alle neun Arten kommen dran, bevor sich eine wiederholt, und nie dieselbe zweimal hintereinander
    var deck = SumDeck()
    let kinds = (0..<900).map { _ in deck.next(using: &g).kind }
    check(zip(kinds, kinds.dropFirst()).allSatisfy { $0 != $1 }, "Nie zweimal dieselbe Art")
    check(stride(from: 0, to: 900, by: 9).allSatisfy { Set(kinds[$0..<$0 + 9]).count == 9 }, "In neun Aufgaben ist jede Art einmal dabei")
    check(Set((0..<60).map { Quiz(seed: $0).sum.kind }).count == 9, "Es fängt nicht immer gleich an")

    // Derselbe Startwert gibt dieselbe Runde
    func round(_ seed: UInt64) -> [Sum] { var q = Quiz(seed: seed); return (0..<20).map { _ in defer { q.next() }; return q.sum } }
    check(round(5) == round(5) && round(5) != round(6) && Set(round(5).map(\.text)).count == 20, "Mit festem Startwert immer gleich")
    check(Quiz().sum != Quiz().sum || Quiz().sum != Quiz().sum, "Ohne ist es jedes Mal anders")
    // Auf diese beiden verlassen sich die Bilder in ci/neu/rechnen.sh
    check(round(1168).prefix(3).map(\.answer) == [183, 106, 25] && round(1168)[0].text == "17 × 7 + 64" && round(358)[2].answer == 126, "Startwerte der Bilder: \(round(1168).prefix(3).map(\.text)), \(round(358)[2].text)")

    // Tippen
    var q = Quiz(seed: 3)
    func type(_ t: String) { t.compactMap(\.wholeNumberValue).forEach { q.press($0) } }
    check(q.typed.isEmpty && q.enter() == nil && !q.closed, "Ohne Zahl passiert nichts")
    q.back()
    type("0"); check(q.typed == "0", "Null geht")
    type("07"); check(q.typed == "7", "Vorne steht keine Null: \(q.typed)")
    type("12345"); check(q.typed == "7123", "Vier Stellen sind genug: \(q.typed)")
    q.back(); q.back(); check(q.typed == "71", "Löschen: \(q.typed)")
    q.back(); q.back(); q.back(); check(q.typed.isEmpty, "Bis nichts mehr da ist")

    // Falsch: neue Aufgabe, der Zähler bleibt. Richtig: einer mehr.
    let first = q.sum
    type("\(first.answer + 1)")
    check(q.enter() == false && q.closed && q.solved == 0 && q.missed == 1 && q.sum == first, "Falsch")
    type("5"); q.back()
    check(q.typed == "\(first.answer + 1)" && q.enter() == nil && q.missed == 1, "Solange sie wackelt, zählt nichts")
    q.next()
    check(q.sum != first && q.sum.kind != first.kind && q.typed.isEmpty && !q.closed && q.solved == 0 && q.turn == 1, "Dann eine andere")
    for n in 1...5 {
        type("\(q.sum.answer)")
        check(q.enter() == true && q.solved == n && q.missed == 1 && q.enter() == nil, "Richtig, \(n) geschafft")
        if n < 5 { q.next() }
    }
    type("1")
    check(q.closed && q.solved == 5 && q.turn == 5, "Danach ist Schluss")

    // Platz: Es geht immer genau auf, und die Tasten bleiben groß
    for h in stride(from: 380.0, through: 760, by: 0.5) {
        let r = SumRoom(h), used = r.pad + r.note + r.text + r.line + r.top + r.mid + r.low
        let fits = abs(used - h) < 0.001 && (1...3).allSatisfy { r.size($0) * 1.2 * Double($0) < r.text + 0.001 }
        guard fits, r.key >= 64, r.key <= 80, r.size(1) > 40, r.digits > 34, min(r.top, r.mid, r.low) >= 0 else { check(false, "Platz bei \(h): \(r)"); break }
    }
    let mine = SumRoom(584), small = SumRoom(485)
    check(mine.key > 70 && mine.size(1) == 76 && mine.size(2) > 46 && mine.digits > 80, "Auf dem iPhone 15: \(mine)")
    check(small.key == 64 && small.size(1) > 70, "Auf einem kleinen iPhone: \(small)")
    check(SumRoom(0).key == 64 && SumRoom(0).digits == 0, "Bevor der Platz feststeht")
}
