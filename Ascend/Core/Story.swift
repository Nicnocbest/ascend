import Foundation

/// Der Vergleich in Journey: links für immer dein Start, rechts immer das neueste Foto.
enum Story {
    /// Ab hier zählen Fotos von der Seite. Davor hat Version 1.0 sie spiegelverkehrt gemacht:
    /// Sie bleiben gespeichert, tauchen aber nirgends mehr auf.
    static let sides = Day(2026, 12, 24)

    // MARK: Welches Foto wo steht

    /// Alle Fotos eines Blickwinkels, die zählen, vom ältesten zum neuesten
    static func shots(_ d: AppData, _ a: Angle) -> [FaceEntry] {
        let all = d.faces(a)
        guard a != .front else { return all }
        let own = d.anchor?[a.rawValue]
        return all.filter { ($0.guided && $0.day >= sides) || $0.id == own }
    }

    /// Das Foto aus der Mediathek, höchstens eins pro Blickwinkel
    static func old(_ d: AppData, _ a: Angle) -> FaceEntry? { d.faces(a).first { !$0.guided } }

    /// Dein erstes Foto mit der Kamera der App
    static func first(_ d: AppData, _ a: Angle) -> FaceEntry? { shots(d, a).first(where: \.guided) }

    /// Links: was du selbst gewählt hast, sonst vorne das alte Foto, sonst das erste aus der App
    static func start(_ d: AppData, _ a: Angle) -> FaceEntry? {
        if let own = d.anchor?[a.rawValue], let f = d.faces(a).first(where: { $0.id == own }) { return f }
        return (a == .front ? old(d, a) : nil) ?? first(d, a)
    }

    /// Rechts: das neueste aus der Kamera. Ein altes aus der Mediathek ist nie das neueste.
    static func now(_ d: AppData, _ a: Angle) -> FaceEntry? { shots(d, a).last(where: \.guided) }

    struct Choice: Identifiable, Equatable {
        var face: FaceEntry
        var name: String
        var id: UUID { face.id }
    }

    /// Welche Fotos als Start zur Wahl stehen: das alte, das erste aus der App und das, was gerade im Streifen steht
    static func choices(_ d: AppData, _ a: Angle, picked: UUID?) -> [Choice] {
        var out: [Choice] = []
        func offer(_ f: FaceEntry?, _ name: (FaceEntry) -> String) { if let f, !out.contains(where: { $0.id == f.id }) { out.append(Choice(face: f, name: name(f))) } }
        offer(old(d, a)) { "Foto von \($0.day.ymd.y)" }
        offer(first(d, a)) { _ in "Erstes App-Foto" }
        for f in [start(d, a), shots(d, a).first { $0.id == picked }] { offer(f) { "Foto vom \($0.day.dayMonth)" } }
        return out
    }

    // MARK: Ändern. Zurück kommen die Dateien, die danach niemand mehr braucht.

    /// Neues Foto aus der Kamera. Pro Tag und Blickwinkel zählt das letzte.
    static func add(_ f: FaceEntry, to d: inout AppData) -> [String] {
        swap(f, for: { $0.day == f.day && $0.angle == f.angle && $0.guided == f.guided }, in: &d)
    }

    /// Foto aus der Mediathek. Es ersetzt das alte und ist ab jetzt der Start.
    static func bring(_ f: FaceEntry, to d: inout AppData) -> [String] {
        let gone = swap(f, for: { $0.angle == f.angle && !$0.guided }, in: &d)
        choose(f, in: &d)
        return gone
    }

    /// War das ersetzte Foto der gewählte Start, ist es jetzt das neue
    private static func swap(_ f: FaceEntry, for same: (FaceEntry) -> Bool, in d: inout AppData) -> [String] {
        let gone = d.faces.filter(same)
        d.faces.removeAll(where: same)
        d.faces.append(f)
        if gone.contains(where: { $0.id == d.anchor?[f.angle.rawValue] }) { choose(f, in: &d) }
        return gone.map(\.file)
    }

    static func choose(_ f: FaceEntry, in d: inout AppData) {
        var all = d.anchor ?? [:]
        all[f.angle.rawValue] = f.id
        d.anchor = all
    }

    /// Löschen. War es der gewählte Start, gilt wieder die Regel von oben.
    static func remove(_ f: FaceEntry, from d: inout AppData) -> [String] {
        let gone = d.faces.filter { $0.id == f.id }
        d.faces.removeAll { $0.id == f.id }
        if d.anchor?[f.angle.rawValue] == f.id { d.anchor?[f.angle.rawValue] = nil }
        return gone.map(\.file)
    }

    // MARK: Was heute dran ist

    /// Vorne jeden Tag, die Seiten sonntags und so lange, bis es ihr erstes Foto gibt
    static func wanted(_ d: AppData, _ today: Day) -> [Angle] {
        Angle.allCases.filter { $0 == .front || today.weekday == 6 || (today >= sides && first(d, $0) == nil) }
    }

    /// Was davon heute noch fehlt
    static func missing(_ d: AppData, _ today: Day) -> [Angle] { wanted(d, today).filter { !d.hasFace(on: today, $0) } }

    /// Was der Knopf unter dem Vergleich aufnimmt: vorne nur vorne, sonst alle Seiten, die fehlen. Leer heißt, heute fehlt nichts.
    static func due(_ d: AppData, _ a: Angle, _ today: Day) -> [Angle] {
        let open = missing(d, today)
        guard open.contains(a) else { return [] }
        return a == .front ? [a] : open.filter { $0 != .front }
    }

    /// Der nächste Tag, an dem ein Foto dran ist
    static func next(_ d: AppData, _ a: Angle, _ today: Day) -> Day {
        if missing(d, today).contains(a) { return today }
        return a == .front ? today + 1 : today + (today.weekday == 6 ? 7 : 6 - today.weekday)
    }

    // MARK: Worte

    /// „Heute“, „Gestern“, sonst das Datum. Das Jahr steht nur dabei, wenn es nicht das laufende ist.
    static func name(_ day: Day, _ today: Day) -> String {
        if day == today { return "Heute" }
        if day == today - 1 { return "Gestern" }
        return day.ymd.y == today.ymd.y ? day.dayMonth : day.full
    }

    /// Unter „Gesicht“ auf der Startseite
    static func line(_ d: AppData, _ today: Day) -> String {
        let open = missing(d, today), left = open.filter { $0 != .front }
        if open.contains(.front) {
            guard let one = left.first else { return "Foto von vorne" }
            return left.count > 1 ? "Vorne und beide Seiten" : "Vorne und \(word(one).lowercased()) Seite"
        }
        if let one = left.first { return left.count > 1 ? "Beide Seiten fehlen noch" : "\(word(one)) Seite fehlt noch" }
        return Angle.allCases.allSatisfy { d.hasFace(on: today, $0) } ? "Vorne und beide Seiten" : "Foto von vorne"
    }

    private static func word(_ side: Angle) -> String { side == .left ? "Linke" : "Rechte" }

    /// Auf dem Knopf, der die Kamera öffnet
    static func button(_ list: [Angle]) -> String {
        guard let one = list.first, one != .front else { return "Foto von heute machen" }
        return list.count > 1 ? "Beide Seiten aufnehmen" : "\(word(one)) Seite aufnehmen"
    }

    /// Steht auf deinem Startfoto, solange es noch nichts zu vergleichen gibt
    static func soon(_ d: AppData, _ a: Angle, _ today: Day) -> String {
        let wait = next(d, a, today) - today
        if wait == 0 { return "Mach das Foto von heute, dann steht es daneben." }
        return (wait == 1 ? "Ab morgen" : wait == 7 ? "Ab nächstem Sonntag" : "Ab Sonntag") + " steht daneben immer dein neuestes Foto."
    }
}
