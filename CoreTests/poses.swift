import Foundation

/// Körperbilder: Termine, Ändern, Ausschnitt und ob die Pose passt
func testPoses() {
    let day = Day(2027, 1, 1)
    func shot(_ d: Day, _ pose: String = "") -> PoseShot { PoseShot(pose: pose, day: d, file: UUID().uuidString) }
    check(Poses.month(after: day) == Day(2027, 2, 1) && Poses.month(after: Day(2027, 1, 31)) == Day(2027, 2, 28) && Poses.month(after: Day(2027, 12, 15)) == Day(2028, 1, 15) && Poses.month(after: Day(2028, 1, 30)) == Day(2028, 2, 29), "Ein Monat später")

    var d = AppData(startDay: day)
    check(Poses.next(d) == nil && Poses.due(d, day).isEmpty && News.poses(d, now: day.date).isEmpty, "Ohne Startbilder ist nichts dran")
    _ = Poses.begin((0..<6).map { _ in shot(day) }, in: &d)
    check(Poses.list(d).map(\.name) == Poses.names && Poses.list(d).allSatisfy { Poses.start(d, $0.id) != nil && Poses.now(d, $0.id) == nil }, "Sechs Posen in der Reihenfolge")
    _ = Poses.begin([shot(day)], in: &d)
    check(Poses.list(d).last?.name == "Pose 7", "Die siebte heißt erst mal so")
    let ids = Poses.list(d).map(\.id)
    Poses.name(ids[0], "Bizeps", in: &d)
    check(Poses.list(d)[0].name == "Bizeps" && Poses.list(d)[1].name == "Rücken", "Namen tauschen")
    Poses.name(ids[0], "Rücken", in: &d)

    check(Poses.next(d) == Day(2027, 2, 1) && Poses.due(d, Day(2027, 1, 31)).isEmpty && Poses.due(d, Day(2027, 2, 1)).count == 7, "Nach einem Monat alle")
    // Abgebrochen nach dreien: Der Rest bleibt dran
    let feb = Day(2027, 2, 3)
    for id in ids.prefix(3) { check(Poses.add(shot(feb, id), to: &d).isEmpty, "Nichts verschwindet") }
    check(Poses.due(d, feb).map(\.id) == Array(ids.dropFirst(3)) && Poses.due(d, feb + 1).count == 4, "Nur der Rest")
    for id in ids.dropFirst(3) { _ = Poses.add(shot(feb + 1, id), to: &d) }
    check(Poses.due(d, feb + 1).isEmpty && Poses.next(d) == Day(2027, 3, 3) && Poses.due(d, Day(2027, 3, 3)).count == 7, "Einen Tag versetzt kommt trotzdem alles zusammen")
    // Am selben Tag nochmal: das alte weg, der Start bleibt
    let again = shot(feb, ids[0])
    check(Poses.add(again, to: &d).count == 1 && Poses.now(d, ids[0])?.id == again.id && Poses.shots(d, ids[0]).count == 2, "Pro Tag zählt das letzte")
    let start = Poses.start(d, ids[0])!
    check(Poses.replace(ids[0], with: shot(Day(2027, 5, 1)), in: &d) == [start.file] && Poses.start(d, ids[0])!.day <= feb && Poses.now(d, ids[0])?.id == again.id, "Anderer Start bleibt der Start")
    check(Poses.remove(ids[6], from: &d).count == 2 && Poses.list(d).count == 6 && Poses.shots(d, ids[6]).isEmpty, "Pose löschen")
    let back = try! Storage.decode(Storage.encode(d))
    check(back.poses == d.poses && back.poseShots == d.poseShots, "Speichern und laden")

    // Mitteilung
    let cal = Calendar.current, n = News.poses(d, now: cal.date(bySettingHour: 12, minute: 0, second: 0, of: feb.date)!)
    check(n.count == 1 && n[0].when == .at(cal.date(bySettingHour: 16, minute: 30, second: 0, of: Poses.next(d)!.date)!), "Meldet sich am Termin: \(n)")
    let late = Poses.next(d)! + 4, m = News.poses(d, now: cal.date(bySettingHour: 20, minute: 0, second: 0, of: late.date)!)
    check(m.first?.when == .at(cal.date(bySettingHour: 16, minute: 30, second: 0, of: (late + 1).date)!), "Verpasst: morgen nochmal")
    d.settings.poseNews = false
    check(News.poses(d, now: feb.date).isEmpty, "Ausgeschaltet")

    // Ausschnitt: immer 3 zu 4, immer im Bild, und die Person passt hinein
    var g = SystemRandomNumberGenerator()
    for _ in 0..<2000 {
        let w = Double.random(in: 800...4000, using: &g), h = Double.random(in: 800...4000, using: &g)
        let bw = Double.random(in: 50...w, using: &g), bh = Double.random(in: 50...h, using: &g)
        let b = (x: Double.random(in: 0...(w - bw), using: &g), y: Double.random(in: 0...(h - bh), using: &g), w: bw, h: bh), c = Poses.crop(w, h, around: b)
        let inside = c.x >= -0.001 && c.y >= -0.001 && c.x + c.w <= w + 0.001 && c.y + c.h <= h + 0.001
        let fits = c.h >= min(h, w / 0.75) - 0.001 || (c.x <= b.x + 0.001 && c.y <= b.y + 0.001 && c.x + c.w >= b.x + b.w - 0.001 && c.y + c.h >= b.y + b.h - 0.001)
        if !inside || !fits || abs(c.w / c.h - 0.75) > 0.0001 { check(false, "Ausschnitt \(w) \(h) \(b) \(c)"); break }
    }

    // Pose
    let want: [String: [Double]] = ["hd": [0.38, 0.2], "sl": [0.28, 0.34], "sr": [0.48, 0.34], "el": [0.2, 0.5], "er": [0.58, 0.5], "wl": [0.18, 0.64], "wr": [0.5, 0.38], "hl": [0.31, 0.68], "hr": [0.45, 0.68]]
    func moved(_ s: Double, _ x: Double, _ y: Double) -> [String: [Double]] { want.mapValues { [($0[0] - 0.38) * s + 0.38 + x, ($0[1] - 0.51) * s + 0.51 + y] } }
    check(PoseMatch.look(want, want) == .good && PoseMatch.look(want, moved(1.05, 0.02, -0.02)) == .good, "Passt")
    check(PoseMatch.look(want, moved(0.8, 0, 0)) == .closer && PoseMatch.look(want, moved(1.3, 0, 0)) == .back, "Abstand")
    check(PoseMatch.look(want, moved(1, 0.1, 0)) == .right && PoseMatch.look(want, moved(1, -0.1, 0)) == .left && PoseMatch.look(want, moved(1, 0, 0.1)) == .down && PoseMatch.look(want, moved(1, 0, -0.1)) == .up, "Lage")
    var arm = want; arm["el"] = [0.12, 0.3]; arm["wl"] = [0.12, 0.16]; arm["er"] = [0.64, 0.3]; arm["wr"] = [0.64, 0.16]
    check(PoseMatch.look(want, arm) == .pose, "Arme anders: \(PoseMatch.fit(want, arm)!)")
    let turned = Dictionary(uniqueKeysWithValues: want.map { k, v in (k == "hd" ? k : String(k.first!) + (k.last! == "l" ? "r" : "l"), v) })
    check(PoseMatch.look(want, turned) == .good, "Links und rechts verwechselt zählt trotzdem")
    check(PoseMatch.look(want, [:]) == .nobody && PoseMatch.look(want, ["hd": [0.3, 0.2], "sl": [0.2, 0.3]]) == .nobody, "Niemand da")
    var cut = want; cut["hd"] = nil; cut["wl"] = nil; cut["hl"] = nil
    check(PoseMatch.look(cut, want) == .good, "Auch ohne Kopf im Bild")

    // Ohne tägliches Gesichtsfoto
    var e = AppData(startDay: day)
    e.week = Array(repeating: .rest, count: 7)
    e.checks[day.iso] = DayChecks(creatine: true)
    check(!Ascent.full(e, day), "Früher gehörte das Foto dazu")
    e.settings.dailyFace = false
    check(Ascent.full(e, day) && News.photo(e, on: day) == nil && !News.due(e, day).contains(.photo), "Jetzt ist der Tag auch ohne voll")
    e.week = Array(repeating: .training, count: 7)
    e.faces = [FaceEntry(day: day, angle: .front, guided: true, file: "x", metrics: FaceMetrics())]
    check(!Ascent.full(e, day), "Ein Foto ersetzt kein Training")
}
