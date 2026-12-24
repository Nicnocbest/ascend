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
    d = AppData(startDay: day - 2)
    d.faces = [old, one, two]
    for i in d.faces.indices { d.faces[i].metrics = FaceMetrics(eyes: 12 - 4 * Double(i), skin: 3, hair: d.faces[i].guided ? 2 + Double(i) : nil) }
    let hair = Story.first(d, .front).flatMap { FaceTrend.change(.hair, from: $0, faces: Story.shots(d, .front)) }
    let line = Report.week(d, monday: day.weekStart, today: day).changed.first { $0.title == "Seit deinem ersten App-Foto" }?.lines.first { $0.text == "Haare" }
    check(hair?.text == line?.value && hair?.value == 1, "Haare: gleiche Zahl im Report")

    // 200 Fotos
    d.faces = (0..<200).map { shot(day + $0) }
    check(Story.start(d, .front) == d.faces[0] && Story.now(d, .front) == d.faces[199], "200 Tage")
}
