import Foundation

func testPants() {
    pantsModel()
    pantsWatch()
    pantsFalse()
    scanFrame()
    barCode()
    barZoom()
    handWatch()
}

private func bytes(_ v: [Float]) -> Data {
    var d = Data()
    for x in v { withUnsafeBytes(of: x.bitPattern.littleEndian) { d.append(contentsOf: $0) } }
    return d
}

private func unit(_ v: [Double]) -> [Float] {
    let l = v.reduce(0) { $0 + $1 * $1 }.squareRoot()
    return v.map { Float($0 / l) }
}

// MARK: Das Gelernte

private func pantsModel() {
    var g = Rng(s: 21)
    let n = PantsModel.size, w = (0..<n).map { _ in Float(gauss(&g)) }
    let file = bytes(w + [-0.25])
    check(file.count == 3076, "769 Zahlen mit je vier Bytes")
    guard let m = PantsModel.load(file) else { check(false, "Lässt sich laden"); return }
    check(m.weights == w && m.bias == -0.25, "Kommt genauso wieder heraus")
    // Aus einem größeren Stück geschnitten liegen die Zahlen nicht mehr gerade im Speicher
    let cut = (Data([7]) + file).dropFirst()
    check(PantsModel.load(cut).map { $0.weights == w } == true, "Auch krumm im Speicher")
    check(PantsModel.load(Data()) == nil && PantsModel.load(file.dropLast()) == nil && PantsModel.load(file + Data([0])) == nil, "Falsche Länge: lieber gar nichts")
    check(PantsModel.load(Data(count: 3076)) == nil, "Lauter Nullen sind nichts Gelerntes")
    check(PantsModel.load(bytes([.nan] + w.dropFirst() + [0])) == nil, "Keine Zahl")

    let look = unit((0..<n).map { _ in gauss(&g) })
    let want = zip(look, w).reduce(-0.25) { $0 + Double($1.0) * Double($1.1) }
    check(near(m.score(look), want, 1e-6), "Punktprodukt und Achsenabschnitt")
    check(m.score([]) == nil && m.score(Array(look.dropLast())) == nil, "Passt die Länge nicht, gibt es keine Antwort")
    check(m.score([.infinity] + look.dropFirst()) == nil, "Auch nicht bei Unsinn")

    // Hosen liegen um eine Richtung herum, alles andere überall. Gelernt wird hier nur die Mitte.
    let way = (0..<n).map { _ in gauss(&g) }, size = way.reduce(0) { $0 + $1 * $1 }.squareRoot()
    let learned = PantsModel(weights: way.map { Float($0 / size) }, bias: -0.3)
    var right = 0, wrong = 0
    for _ in 0..<400 {
        let hose = unit(way.map { $0 + gauss(&g) * 1.6 }), rest = unit((0..<n).map { _ in gauss(&g) })
        if learned.score(hose)! > 0 { right += 1 }
        if learned.score(rest)! > 0 { wrong += 1 }
    }
    check(right > 395 && wrong < 5, "Trennt, was es gelernt hat: \(right) von 400, falsch \(wrong)")
}

// MARK: Der Rahmen

/// Spielt so viele Sekunden mit sieben Bildern pro Sekunde. Gibt zurück, wann es geschafft war.
private func play(_ w: inout PantsWatch, _ seconds: Double, pace: Double = 1 / 7, from: Double = 0, _ hose: (Double) -> Bool) -> Double? {
    var t = from
    while t < from + seconds {
        if w.add(hose(t) ? 0.8 : -0.8, at: t) { return t - from }
        t += pace
    }
    return nil
}

private func pantsWatch() {
    var w = PantsWatch()
    check(w.sure == 0 && !w.add(5, at: 100) && w.sure == 0, "Ein Bild allein sagt noch nichts, egal wie deutlich")
    w = PantsWatch()
    check(near(play(&w, 9) { _ in true }, 1.2, 0.16), "Gut eine Sekunde am Stück reicht")
    check(w.sure == 1 && w.add(-1, at: 20) && w.sure == 1, "Geschafft bleibt geschafft")
    // Langsamer oder schneller: Es zählt die Zeit, nicht die Zahl der Bilder
    w = PantsWatch(); check(near(play(&w, 9, pace: 1 / 30) { _ in true }, 1.2, 0.05), "Bei dreißig Bildern dauert es genauso lang")
    w = PantsWatch(); check(near(play(&w, 9, pace: 0.5) { _ in true }, 3, 0.01), "Ruckelt es, müssen es trotzdem sechs Bilder sein")
    // Die Kamera war eine Weile weg: Das zählt nicht als gesehen
    w = PantsWatch(); _ = w.add(1, at: 0); check(!w.add(1, at: 60) && w.sure < 0.25, "Pausen zählen nicht")
    check(!w.add(.nan, at: 60.1) && w.sure == 0, "Keine Zahl ist keine Hose")

    // Ein Aussetzer in der Mitte
    w = PantsWatch()
    let whole = play(&w, 9) { !(0.8..<0.92).contains($0) }
    check(whole.map { $0 > 1.6 && $0 < 2 } == true, "Ein Aussetzer kostet eine halbe Sekunde, nicht alles: \(whole ?? -1)")
    w = PantsWatch()
    for i in 0...6 { _ = w.add(1, at: Double(i) / 7) }
    let full = w.sure
    _ = w.add(-1, at: 1)
    check(full > 0.7 && w.sure > 0.3 && w.sure < full, "Er geht sichtbar zurück, aber nicht auf null: \(full) auf \(w.sure)")

    // Nur kurz falsch erkannt: Decke, dann wieder nichts
    w = PantsWatch()
    check(play(&w, 40) { $0.truncatingRemainder(dividingBy: 4) < 0.9 } == nil, "Eine Decke, die immer wieder kurz passt, reicht nie")
    // Danach die echte
    let late = play(&w, 9, from: 40) { _ in true }
    check(late.map { $0 < 2.3 } == true, "Die echte Hose danach schon: \(late ?? -1)")
}

/// Fehlalarme durchspielen: Wie oft kommt etwas durch, das keine Hose ist, und wie lange dauert eine echte?
private func pantsFalse() {
    var g = Rng(s: 5)
    func share(_ p: Double, _ seconds: Double, runs: Int = 600) -> (hit: Double, time: Double) {
        var hit = 0, sum = 0.0
        for _ in 0..<runs {
            var w = PantsWatch()
            if let t = play(&w, seconds, { _ in Double.random(in: 0..<1, using: &g) < p }) { hit += 1; sum += t }
        }
        return (Double(hit) / Double(runs), sum / Double(max(1, hit)))
    }
    let good = share(0.95, 5), soso = share(0.85, 10), rare = share(0.1, 60), some = share(0.3, 60), half = share(0.5, 20)
    print(String(format: "  Hose in 95 %% der Bilder: %.1f %% in 5 s, im Schnitt %.1f s. In 85 %%: %.1f %% in 10 s, %.1f s", good.hit * 100, good.time, soso.hit * 100, soso.time))
    print(String(format: "  Keine Hose, falsch in 10 %%: %.2f %% pro Minute, in 30 %%: %.2f %%, in 50 %%: %.1f %% in 20 s", rare.hit * 100, some.hit * 100, half.hit * 100))
    check(good.hit > 0.99 && good.time < 1.8, "Eine Hose ist schnell erkannt")
    check(soso.hit > 0.95, "Auch wenn es öfter aussetzt")
    check(rare.hit == 0 && some.hit < 0.01, "Ab und zu falsch reicht nicht")
    check(half.hit < 0.03, "Selbst wenn jedes zweite Bild falsch ist, kommt es selten durch")

    // Fehler kommen in Wirklichkeit in Schüben: Eine Falte sieht eine halbe Sekunde lang nach Hose aus
    var through = 0
    for _ in 0..<600 {
        var w = PantsWatch(), until = 0.0
        if play(&w, 60, { t in
            if t > until, Double.random(in: 0..<1, using: &g) < 0.04 { until = t + Double.random(in: 0.2...0.7, using: &g) }
            return t < until
        }) != nil { through += 1 }
    }
    check(through < 12, "Schübe bis 0,7 Sekunden reichen fast nie: \(through) von 600 in einer Minute")
}

// MARK: Bild

private func scanFrame() {
    let same = ScanFrame.seen(image: 0.75, box: 0.75)
    check(same == CGRect(x: 0, y: 0, width: 1, height: 1), "Passt es genau, ist alles zu sehen")
    let slim = ScanFrame.seen(image: 0.75, box: 0.6)
    check(near(Double(slim.width), 0.8, 1e-9) && near(Double(slim.minX), 0.1, 1e-9) && slim.height == 1 && slim.minY == 0, "Schmales Feld: links und rechts fehlt etwas")
    let wide = ScanFrame.seen(image: 0.5625, box: 0.75)
    check(near(Double(wide.height), 0.75, 1e-9) && near(Double(wide.minY), 0.125, 1e-9) && wide.width == 1, "Breites Feld: oben und unten fehlt etwas")
    for bad in [(0.0, 1.0), (1, 0), (.nan, 1), (1, .infinity)] { check(ScanFrame.seen(image: bad.0, box: bad.1).width == 1, "Ohne Maße alles") }
    check(ScanFrame.black < ScanFrame.dim, "Schwarz ist dunkler als dunkel")
}

// MARK: Strichcode

private func barCode() {
    // UPC-A und EAN-13 derselben Packung
    check(BarCode.same("036000291452", "0036000291452") && BarCode.same("0036000291452", "036000291452"), "Nur die Null vorne fehlt")
    check(BarCode.same("4012345678901", "4012345678901") && BarCode.same(" 4012345678901\n", "4012345678901"), "Gleich ist gleich")
    check(BarCode.same("04012345678901", "4012345678901"), "Auch mit Null auf dem Karton")
    check(!BarCode.same("4012345678901", "4012345678918") && !BarCode.same("4012345678901", "401234567890"), "Andere Nummer")
    check(!BarCode.same("96385074", "096385074") && !BarCode.same("00012345", "12345"), "Kurze Codes werden nicht aufgefüllt")
    check(!BarCode.same("", "") && !BarCode.same(" ", ""), "Nichts ist kein Code")
    check(BarCode.same("https://a.de/x", "https://a.de/x") && !BarCode.same("AB-0123456789", "AB-123456789"), "Text zählt genau")
    check(!BarCode.same("٣٦٠٠٠٢٩١٤٥٢٠", "0٣٦٠٠٠٢٩١٤٥٢٠"), "Nur normale Ziffern sind Nummern")

    var w = CodeWatch()
    check(w.add(["4012345678901"], at: 0) == nil, "Einmal reicht nicht")
    check(w.add(["4012345678901"], at: 0.03) == "4012345678901", "Zweimal schon")
    w = CodeWatch()
    check(w.add(["111"], at: 0) == nil && w.add(["222"], at: 0.1) == nil && w.add(["111"], at: 0.2) == nil, "Muss hintereinander derselbe sein")
    check(w.add([], at: 0.3) == nil && w.add(["111"], at: 0.5) == "111", "Kurz nichts gelesen macht nichts")
    w = CodeWatch(); _ = w.add(["111"], at: 0)
    check(w.add(["111"], at: 5) == nil && w.add(["111"], at: 5.1) == "111", "Was lange her ist, zählt nicht mehr")
    w = CodeWatch(); _ = w.add(["036000291452"], at: 0)
    check(w.add(["0036000291452"], at: 0.1) != nil, "Einmal mit und einmal ohne Null ist auch zweimal")

    // Auf der Flasche stehen zwei
    w = CodeWatch(want: "4012345678901")
    _ = w.add(["https://a.de", "4012345678901"], at: 0)
    check(w.add(["https://a.de", "4012345678901"], at: 0.1) == "4012345678901", "Der gesuchte geht vor")
    w = CodeWatch(want: "4012345678901"); _ = w.add(["999"], at: 0)
    check(w.add(["999"], at: 0.1) == "999", "Ein anderer kommt auch an, damit man es sagen kann")
    w = CodeWatch(); _ = w.add(["4012345678901", "https://a.de"], at: 0)
    check(w.add(["4012345678901", "https://a.de"], at: 0.1) == "4012345678901", "Sonst der erste")
}

private func barZoom() {
    // iPhone 15: scharf ab 20 cm, 67 Grad, Video in 16 zu 9
    let z = BarCode.zoom(nearest: 200, field: 67, ratio: 0.5625, most: 100)
    check(z > 2.4 && z < 3.2, "Holt so weit heran, dass du nicht zu nah gehst: \(z)")
    check(BarCode.zoom(nearest: 120, field: 67, ratio: 0.5625, most: 100) < z, "Stellt sie früher scharf, braucht es weniger")
    check(near(BarCode.zoom(nearest: -1, field: 0, ratio: 0, most: 100), z, 0.01), "Unbekannt: wie beim iPhone 15")
    check(BarCode.zoom(nearest: 200, field: 67, ratio: 0.5625, most: 1.5) == 1.5, "Nie mehr, als die Kamera kann")
    check(BarCode.zoom(nearest: 30, field: 67, ratio: 0.5625, most: 9) == 1 && BarCode.zoom(nearest: 900, field: 100, ratio: 0.75, most: 9) == 4, "Und immer in Grenzen")
}

// MARK: In der Hand

private func handWatch() {
    var g = Rng(s: 9)
    let rad = Double.pi / 180
    /// Wie oft es sich für bewegt hält, bei zehn Messungen pro Sekunde. pitch und roll in Grad
    func moved(_ seconds: Double, noise: Double = 0.02, _ pose: (Double) -> (Double, Double)) -> (share: Double, first: Double?) {
        var w = HandWatch(), n = 0, first: Double?
        let steps = Int(seconds * 10)
        for i in 0..<steps {
            let t = Double(i) / 10, p = pose(t), a = (p.0 + gauss(&g) * noise) * rad, b = (p.1 + gauss(&g) * noise) * rad
            if w.add(Vec(x: sin(b), y: -sin(a) * cos(b), z: -cos(a) * cos(b)), at: t) { n += 1; first = first ?? t }
        }
        return (Double(n) / Double(steps), first)
    }
    check(moved(600) { _ in (0, 0) }.share == 0, "Liegt es, ist es still")
    check(moved(600) { t in (20 + 2.5 * sin(2 * .pi * 0.25 * t), 1.2 * sin(2 * .pi * 0.25 * t + 1)) }.share == 0, "Auf dem Bauch hebt es nur der Atem")
    // Das Vibrieren schüttelt es alle zwei Sekunden kurz durch, kippt es aber kaum
    check(moved(600) { t in let on = t.truncatingRemainder(dividingBy: 2) < 0.4; return (on ? 0.12 * sin(t * 97) : 0, on ? 0.12 * sin(t * 131) : 0) }.share == 0, "Vom Vibrieren lässt es sich nicht täuschen")
    let walk = moved(30) { t in (45 + 2 * sin(2 * .pi * 1.9 * t), 1.5 * sin(2 * .pi * 0.95 * t)) }
    check(walk.share > 0.9 && walk.first! < 2, "Beim Gehen ist es wach: \(walk)")
    let aim = moved(6) { t in (t < 2 ? 45 : t < 2.6 ? 45 - 40 * (t - 2) / 0.6 : 5, 0) }
    check(aim.first.map { $0 < 2.7 } == true && aim.share < 0.8, "Hochnehmen zählt, danach beruhigt es sich: \(aim)")
    // Nach einer Pause zählt der Unterschied nicht als Bewegung
    var w = HandWatch()
    _ = w.add(Vec(z: -1), at: 0)
    check(!w.add(Vec(y: -1), at: 30) && w.pace == 0, "Nach einer Pause fängt es neu an")
    check(!w.add(Vec(), at: 30.1) || w.pace < 1000, "Ohne Messung kein Absturz")
}
