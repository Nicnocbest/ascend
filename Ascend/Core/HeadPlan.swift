import Foundation

/// Wann der nächste Scan dran ist
enum HeadPlan {
    /// Einen Monat später am selben Tag, spätestens am letzten des Monats
    static func next(_ d: Day) -> Day {
        let c = d.ymd, y = c.m == 12 ? c.y + 1 : c.y, m = c.m == 12 ? 1 : c.m + 1
        let end = (m == 12 ? Day(y + 1, 1, 1) : Day(y, m + 1, 1)) - 1
        return min(Day(y, m, c.d), end)
    }

    static func sorted(_ d: AppData) -> [HeadScan] { (d.heads ?? []).sorted { $0.day < $1.day } }

    /// nil, solange es noch keinen gibt
    static func next(_ d: AppData) -> Day? { sorted(d).last.map { next($0.day) } }
    static func due(_ d: AppData, _ today: Day) -> Bool { next(d).map { $0 <= today } ?? true }

    /// Pro Tag zählt der letzte. Antwort: Dateien, die danach niemand mehr braucht
    static func add(_ s: HeadScan, to d: inout AppData) -> [String] {
        let old = (d.heads ?? []).filter { $0.day == s.day }
        d.heads = (d.heads ?? []).filter { $0.day != s.day } + [s]
        d.heads?.sort { $0.day < $1.day }
        return old.map(\.file)
    }

    static func remove(_ s: HeadScan, from d: inout AppData) -> [String] {
        d.heads?.removeAll { $0.id == s.id }
        if d.heads?.isEmpty == true { d.heads = nil }
        return [s.file]
    }
}
