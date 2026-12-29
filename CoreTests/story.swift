import Foundation

/// Journey: links der Start, rechts immer das neueste Foto
func testStory() {
    let day = Day(2026, 12, 24), key = Angle.left.rawValue
    var n = 0
    func shot(_ d: Day, _ a: Angle = .front, guided: Bool = true) -> FaceEntry {
        n += 1
        return FaceEntry(day: d, angle: a, guided: guided, file: "f\(n)")
    }
    func files(_ d: AppData, _ a: Angle = .front) -> [String] { Story.shots(d, a).map(\.file) }

    // Vorne ohne alles, nur mit altem Foto, mit einem und mit mehreren aus der App
    var d = AppData(startDay: day - 2)
    check(Story.start(d, .front) == nil && Story.now(d, .front) == nil && Story.shots(d, .front).isEmpty, "Noch kein Foto")
    let old = shot(Day(2025, 3, 9), guided: false)
    d.faces = [old]
    check(Story.start(d, .front) == old && Story.now(d, .front) == nil, "Nur das alte Foto: Start, aber noch nichts daneben")
    let one = shot(day - 1), two = shot(day)
    d.faces = [two, old, one]
    check(Story.start(d, .front) == old && Story.now(d, .front) == two && Story.first(d, .front) == one, "Links bleibt 2025, rechts steht das neueste")
    check(Story.shots(d, .front) == [old, one, two], "Im Streifen nach Datum")
    d.faces = [two, one]
    check(Story.start(d, .front) == one && Story.now(d, .front) == two, "Ohne altes Foto ist das erste App-Foto der Start")
    d.faces = [one]
    check(Story.start(d, .front) == one && Story.now(d, .front) == one, "Ein einziges Foto ist Start und neuestes zugleich")

    // Ein altes Foto ist nie das neueste, auch mit falschem Datum
    let wrong = shot(day + 3, guided: false)
    d.faces = [one, two]
    _ = Story.bring(wrong, to: &d)
    check(Story.start(d, .front) == wrong && Story.now(d, .front) == two, "Altes Foto mit Datum von übermorgen steht trotzdem links")

    // Seiten: alles vor dem 24.12.2026 zählt nirgends
    d = AppData(startDay: day - 2)
    let flipped = shot(day - 1, .left), import25 = shot(Day(2025, 5, 1), .left, guided: false)
    d.faces = [flipped, import25, old, one]
    check(Story.start(d, .left) == nil && Story.now(d, .left) == nil && Story.shots(d, .left).isEmpty, "Seitenfotos aus Version 1.0 zählen nicht")
    check(d.faces.contains(flipped), "Gelöscht werden sie nicht")
    let left = shot(day, .left), left2 = shot(day + 3, .left), right = shot(day, .right)
    d.faces += [left, right]
    check(Story.start(d, .left) == left && Story.now(d, .left) == left && Story.start(d, .right) == right, "Die Seiten von heute sind der Start")
    d.faces.append(left2)
    check(Story.start(d, .left) == left && Story.now(d, .left) == left2 && Story.shots(d, .left) == [left, left2], "Danach kommt rechts das neueste")

    // Selbst gewählter Start
    Story.choose(left2, in: &d)
    check(Story.start(d, .left) == left2 && Story.now(d, .left) == left2 && Story.start(d, .right) == right, "Gewählt gilt nur für diese Seite")
    let again = shot(day + 3, .left)
    check(Story.add(again, to: &d) == [left2.file], "Zweites Foto am selben Tag ersetzt das erste")
    check(Story.start(d, .left) == again && d.anchor?[key] == again.id, "Die Wahl zieht auf das neue Foto mit")
    let later = shot(day + 10, .left)
    check(Story.add(later, to: &d).isEmpty && Story.start(d, .left) == again && Story.now(d, .left) == later, "Ein Foto an einem anderen Tag ändert den Start nie")
    check(Story.remove(again, from: &d) == [again.file] && Story.start(d, .left) == left && d.anchor?[key] == nil, "Startfoto gelöscht: wieder das erste")
    check(Story.remove(later, from: &d) == [later.file] && Story.remove(left, from: &d) == [left.file] && Story.start(d, .left) == nil && Story.start(d, .right) == right, "Alle weg: diese Seite ist wieder leer")
    check(Story.remove(left, from: &d).isEmpty, "Zweimal löschen macht nichts kaputt")

    // Am Starttag nochmal, ohne eigene Wahl
    d = AppData(startDay: day)
    _ = Story.add(left, to: &d)
    let better = shot(day, .left)
    check(Story.add(better, to: &d) == [left.file] && Story.start(d, .left) == better && files(d, .left) == [better.file] && d.anchor == nil, "Am Starttag nochmal: Das neue ist der Start")
    let sunday = shot(day + 3, .left), sunday2 = shot(day + 3, .left)
    _ = Story.add(sunday, to: &d); _ = Story.add(sunday2, to: &d)
    check(Story.start(d, .left) == better && Story.now(d, .left) == sunday2 && files(d, .left).count == 2, "Sonntag zweimal: Start bleibt, rechts das letzte")

    // Foto aus der Mediathek
    let oldLeft = shot(Day(2025, 6, 1), .left, guided: false), oldLeft2 = shot(Day(2025, 7, 1), .left, guided: false)
    check(Story.bring(oldLeft, to: &d).isEmpty && Story.start(d, .left) == oldLeft && files(d, .left).first == oldLeft.file, "Aus der Mediathek ist ab dann der Start, auch an der Seite")
    check(Story.bring(oldLeft2, to: &d) == [oldLeft.file] && Story.start(d, .left) == oldLeft2 && Story.old(d, .left) == oldLeft2, "Es gibt nur ein altes pro Blickwinkel")
    Story.choose(better, in: &d)
    check(Story.start(d, .left) == better && !files(d, .left).contains(oldLeft2.file) && Story.old(d, .left) == oldLeft2, "Zurück zum App-Foto: Das alte liegt nur noch im Menü")
    d.anchor?[key] = UUID()
    check(Story.start(d, .left) == better, "Gewähltes Foto gibt es nicht mehr: wieder die Regel")

    // Vorne: altes Foto neu gewählt, danach gelöscht
    d.faces = [old, one, two]; d.anchor = nil
    Story.choose(one, in: &d)
    check(Story.start(d, .front) == one && files(d) == [old.file, one.file, two.file], "Vorne auch das erste App-Foto als Start")
    let newer = shot(Day(2025, 8, 1), guided: false)
    check(Story.bring(newer, to: &d) == [old.file] && Story.start(d, .front) == newer, "Neues altes Foto gewinnt")
    check(Story.remove(newer, from: &d) == [newer.file] && Story.start(d, .front) == one, "Altes weg: erstes App-Foto")
    check((try? JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(d))) == d, "Die Wahl wird gespeichert")

    // Was im Menü zur Wahl steht
    d.faces = [old, one, two]; d.anchor = nil
    func names(_ picked: FaceEntry? = nil) -> [String] { Story.choices(d, .front, picked: picked?.id).map(\.name) }
    check(names() == ["Foto von 2025", "Erstes App-Foto"] && names(old) == names() && names(one) == names(), "Altes und erstes App-Foto")
    check(names(two) == ["Foto von 2025", "Erstes App-Foto", "Foto vom 24. Dezember"], "Dazu das aus dem Streifen")
    Story.choose(two, in: &d)
    check(names() == ["Foto von 2025", "Erstes App-Foto", "Foto vom 24. Dezember"] && names(two) == names(), "Das gewählte steht immer dabei, aber nur einmal")
    check(Story.choices(d, .front, picked: nil).contains { $0.face == Story.start(d, .front) }, "Eins hat immer den Haken")
    check(Story.choices(d, .left, picked: nil).isEmpty, "Seite ohne Fotos: keine Wahl")

    // Was heute dran ist. Der 24.12.2026 ist ein Donnerstag, der 27. ein Sonntag.
    d = AppData(startDay: day - 2)
    check(Story.wanted(d, day - 1) == [.front] && Story.line(d, day - 1) == "Foto von vorne", "Vor dem 24. bleibt alles wie bisher")
    check(Story.missing(d, day) == [.front, .left, .right] && Story.line(d, day) == "Vorne und beide Seiten", "Ab dem 24. fehlen die Seiten")
    check(Story.due(d, .front, day) == [.front] && Story.due(d, .left, day) == [.left, .right] && Story.due(d, .right, day) == [.left, .right], "Erst links, dann rechts")
    d.faces = [shot(day)]
    check(Story.missing(d, day) == [.left, .right] && Story.line(d, day) == "Beide Seiten fehlen noch" && Story.due(d, .front, day).isEmpty, "Vorne ist da")
    d.faces.append(shot(day, .left))
    check(Story.line(d, day) == "Rechte Seite fehlt noch" && Story.due(d, .right, day) == [.right] && Story.due(d, .left, day).isEmpty, "Eine Seite fehlt")
    check(Story.line(d, day + 1) == "Vorne und rechte Seite", "Am nächsten Tag fehlt sie immer noch")
    d.faces.append(shot(day, .right))
    check(Story.missing(d, day).isEmpty && Story.line(d, day) == "Vorne und beide Seiten", "Alles da")
    check(Story.wanted(d, day + 1) == [.front] && Story.line(d, day + 1) == "Foto von vorne" && Story.wanted(d, day + 3) == Angle.allCases, "Danach nur sonntags alle drei")
    check(Story.line(d, day + 3) == "Vorne und beide Seiten" && Story.due(d, .left, day + 3) == [.left, .right], "Sonntag")

    // Wann das nächste kommt
    check(Story.next(d, .front, day) == day + 1 && Story.next(d, .front, day + 1) == day + 1, "Vorne jeden Tag")
    check(Story.next(d, .left, day) == day + 3 && Story.next(d, .left, day + 2) == day + 3 && Story.next(d, .left, day + 3) == day + 3, "Seiten am Sonntag")
    d.faces.append(shot(day + 3, .left))
    check(Story.next(d, .left, day + 3) == day + 10 && Story.next(d, .right, day + 3) == day + 3, "Sonntag erledigt: nächster Sonntag")
    check(Story.soon(d, .front, day).hasPrefix("Ab morgen") && Story.soon(d, .left, day).hasPrefix("Ab Sonntag") && Story.soon(d, .left, day + 2).hasPrefix("Ab morgen")
        && Story.soon(d, .left, day + 3).hasPrefix("Ab nächstem Sonntag") && Story.soon(d, .front, day + 1).hasPrefix("Mach das Foto von heute"), "Sagt, wann es weitergeht")
    check(Story.button([.front]) == "Foto von heute machen" && Story.button([.left, .right]) == "Beide Seiten aufnehmen" && Story.button([.right]) == "Rechte Seite aufnehmen", "Knöpfe")

    // Datumsschilder
    check(Story.name(day, day) == "Heute" && Story.name(day - 1, day) == "Gestern" && Story.name(day - 2, day) == "22. Dezember", "Heute und gestern")
    check(Story.name(Day(2025, 3, 9), day) == "9. März 2025" && Story.name(day, Day(2027, 1, 3)) == "24. Dezember 2026" && Story.name(Day(2026, 12, 31), Day(2027, 1, 1)) == "Gestern", "Mit Jahr nur, wenn es ein anderes ist")

    // Report und Journey reden über dasselbe erste App-Foto
    d = AppData(startDay: day - 40)
    d.faces = [old] + (0..<30).map { i in FaceEntry(day: day - 30 + i, angle: .front, guided: true, file: "h\(i)", metrics: FaceMetrics(eyes: 9, skin: 3, hair: 2 + Double(i) * 0.04, light: 0.2)) }
    let hair = FaceTrend.change(.hair, faces: Story.shots(d, .front))
    let line = Report.week(d, monday: day.weekStart, today: day).changed.first { $0.title == "Seit deinen ersten App-Fotos" }?.lines.first { $0.text == "Haare" }
    check(hair != nil && hair?.text == line?.value && abs((hair?.value ?? 0) - 1) < 0.01, "Haare: gleiche Zahl im Report")

    // 200 Fotos
    d.faces = (0..<200).map { shot(day + $0) }
    check(Story.start(d, .front) == d.faces[0] && Story.now(d, .front) == d.faces[199], "200 Tage")

    // Wo die Fotos liegen
    func near(_ a: CGFloat, _ b: Double) -> Bool { abs(Double(a) - b) < 0.001 }
    func covers(_ s: Stage.Spot) -> Bool {
        let p = s.photo, w = s.window, e = CGFloat(0.001)
        return p.minX < w.minX + e && p.minY < w.minY + e && p.maxX > w.maxX - e && p.maxY > w.maxY - e
    }
    /// Wo ein Punkt des Fotos im Fenster landet
    func seen(_ x: Double, _ y: Double, _ s: Stage.Spot) -> (x: Double, y: Double) {
        (Double(s.photo.minX - s.window.minX) + x / 512 * Double(s.photo.width), Double(s.photo.minY - s.window.minY) + y / 680 * Double(s.photo.height))
    }
    for w in [272.0, 345, 382] {
        let slide = Stage(width: w, .slide, cut: 0.3), alone = Stage(width: w, .alone, cut: 0.3), pair = Stage(width: w, .pair)
        check(near(slide.before.window.width, w * 0.3) && near(slide.after.window.width, w) && slide.before.photo == slide.after.photo, "Schieben: gleiche Lage, links bis zur Linie")
        check(near(alone.before.window.width, w) && alone.size == slide.size, "Allein: das Startfoto füllt alles")
        check(near(pair.before.window.width + pair.after.window.width, w - 3) && near(pair.after.window.maxX, w) && pair.size.height < slide.size.height, "Nebeneinander passen beide genau rein")
        for k in FaceTrend.Kind.allCases + [nil] {
            for m in [Stage.Mode.slide, .pair] {
                let s = Stage(width: w, m, near: k)
                check(s.size == (m == .pair ? pair : slide).size, "Beim Heranfahren bleibt die Fläche gleich")
                check(covers(s.before) && covers(s.after), "Foto füllt sein Fenster (\(m), \(k?.rawValue ?? "ganz"))")
                let a = seen(176, 280, s.before), b = seen(176, 280, s.after)
                check(abs(a.x - b.x) < 0.001 && abs(a.y - b.y) < 0.001, "Augen liegen in beiden Fenstern gleich")
            }
        }
        // Was gemessen wird, ist auch zu sehen
        func visible(_ k: FaceTrend.Kind, _ m: Stage.Mode, _ x: ClosedRange<Double>, _ y: ClosedRange<Double>) -> Bool {
            let s = Stage(width: w, m, near: k).after, a = seen(x.lowerBound, y.lowerBound, s), b = seen(x.upperBound, y.upperBound, s)
            return a.x >= -0.001 && a.y >= -0.001 && b.x <= Double(s.window.width) + 0.001 && b.y <= Double(s.window.height) + 0.001
        }
        check(visible(.eyes, .slide, 149...363, 300...335) && visible(.eyes, .pair, 149...203, 300...335), "Augenringe im Bild")
        check(visible(.skin, .slide, 124...388, 352...413) && visible(.skin, .pair, 325...388, 352...413), "Wangen im Bild")
        check(visible(.hair, .slide, 413...474, 222...440) && visible(.hair, .pair, 413...474, 222...440), "Haare an der Seite im Bild")
        check(Stage(width: w, .slide, near: .eyes).before.photo.width > slide.before.photo.width * 1.6 && Stage(width: w, .pair, near: .eyes).before.photo.width > pair.before.photo.width * 2, "Richtig nah dran")
    }
    check(Stage(width: 345, .slide, cut: 1.4).before.window.width == 345 && Stage(width: 345, .slide, cut: -1).before.window.width == 0, "Die Linie bleibt im Bild")

    // Gezeichneter Kopf
    for a in Angle.allCases {
        let h = Bust(a), all = h.layers.flatMap(\.lines).flatMap { [$0.start] + $0.bows.flatMap { [$0.a, $0.b, $0.end] } }
        check(all.allSatisfy { abs($0.x - h.middle) < 16 && $0.y > h.top - 0.01 && $0.y < 19.5 }, "Kopf \(a.rawValue) passt ins Bild")
        check(h.layers.contains(where: \.outline) && h.fade.from < h.fade.to, "Umriss läuft unten aus")
    }
    let nose = Bust(.left).layers[0].lines.flatMap(\.bows).map(\.end.x)
    check(nose.min()! < -12 && Bust(.right).layers[0].lines.flatMap(\.bows).map(\.end.x).max()! > 12, "Links schaut nach links, rechts nach rechts")
}

func testProfile() {
    // Ein Kopf als Ellipse, das Gesicht sitzt vorne. Dazu Hals und Schultern.
    func head(left: Bool, w: Int = 384, h: Int = 510, x: Double = 200, y: Double = 200, r: Double = 60) -> (Mask, CGRect) {
        var px = [UInt8](repeating: 0, count: w * h)
        for j in 0..<h { for i in 0..<w {
            let u = (Double(i) - x) / r, v = (Double(j) - y) / (r * 1.15)
            if u * u + v * v < 1 || (abs(u) < 0.45 && v > 0 && v < 1.6) || (v > 1.5 && abs(u) < 2.4) { px[j * w + i] = 255 }
        } }
        let fx = left ? x - r : x + r * 0.05
        return (Mask(w: w, h: h, px: px), CGRect(x: fx, y: y - r * 0.35, width: r * 0.95, height: r * 1.45))
    }
    for left in [true, false] {
        let (m, f) = head(left: left), p = Profile.find(m, face: f), want: Angle = left ? .left : .right
        check(p?.side == want, "Umriss: Blick nach \(want.label), war \(String(describing: p?.side))")
        if let p {
            check(p.x < 146 && p.x + p.wide > 254, "Der Kopf ist drin: \(p)")
            check(p.wide > 125 && p.wide < 200, "Und groß: \(p.wide)")
            check(p.y < 135 && p.y + p.wide * 680 / 512 > 265, "Von den Haaren bis zum Kinn: \(p)")
            let v = Profile.view(p, width: 384)
            check(v != nil && v![2] < 0.55 && v!.allSatisfy { $0 >= 0 } && v![0] + v![2] <= 1.0001 && v![1] + v![2] <= 1.0001, "Ausschnitt im Bild: \(String(describing: v))")
        }
        let n = Pt(x: left ? 300 : 700, y: 500), e = Pt(x: left ? 700 : 300, y: 460), q = Profile.find(nose: n, ear: e)
        check(q?.side == want && abs((n.x - q!.x) / q!.wide - (left ? 0.18 : 0.82)) < 0.001, "Nase und Ohr: \(want.label)")
    }
    check(Profile.find(nose: Pt(x: 300, y: 500), ear: Pt(x: 303, y: 480)) == nil, "Von vorne zählt nicht")
    check(Profile.view(.init(x: 0, y: 0, wide: 1010, side: .left), width: 1024) == nil, "Passt schon")

    let day = Day(2026, 12, 28)
    func shot(_ a: Angle, _ f: String, guided: Bool = true) -> FaceEntry { FaceEntry(day: day, angle: a, guided: guided, file: f) }
    var d = AppData(startDay: day)
    let a = shot(.left, "a"), b = shot(.right, "b"), c = shot(.left, "c", guided: false), v = shot(.front, "v")
    d.faces = [a, b, c, v]
    d.anchor = ["left": a.id, "front": v.id]
    Profile.sort([a.id: ([0.1, 0.1, 0.5], .right), b.id: (nil, .left), c.id: (nil, .right)], in: &d)
    check(d.faces.map(\.angle) == [.right, .left, .left, .front], "Vertauschte tauschen zurück, Mediathek bleibt: \(d.faces.map(\.angle))")
    check(d.anchor?["left"] == nil && d.anchor?["front"] == v.id, "Start links ist wieder das erste")
    check(d.faces[0].view == [0.1, 0.1, 0.5] && d.faces[1].view == [0, 0, 1] && d.faces[3].view == nil, "Ausschnitt eingetragen")
    check(d.faces.map(\.file) == ["a", "b", "c", "v"], "Keine Datei angefasst")
    check(Story.now(d, .left)?.id == b.id && Story.now(d, .right)?.id == a.id, "Journey zeigt die richtigen")
    Profile.swap(d.faces[0], in: &d)
    check(d.faces[0].angle == .left, "Von Hand zurück")
    Profile.swap(d.faces[3], in: &d)
    check(d.faces[3].angle == .front, "Vorne bleibt vorne")
}
