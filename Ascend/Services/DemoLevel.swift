import Foundation

extension Demo {
    /// Nur für Screenshots: Was ist schon gefeiert? -feast berg: alles bis auf den letzten Berg. -feast abzeichen: alles bis auf das neueste Abzeichen. -feast alles: noch nie nachgesehen
    static func feats(_ d: AppData, _ today: Day) -> [String]? {
        let way = value("-feast"), level = Level(d, today: today)
        guard way != "alles", var all = Feast(d, level) else { return nil }
        if way == "berg" { all.summits = all.summits.dropLast() } else { all.medals = all.medals.filter { $0.id != newest(all.medals)?.id } }
        return all.ids
    }

    private static func newest(_ l: [Medal]) -> Medal? { l.last { $0.day == l.compactMap(\.day).max() } }
}
