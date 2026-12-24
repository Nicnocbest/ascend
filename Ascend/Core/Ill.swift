import Foundation

/// Einmal krank gemeldet: von wann bis wann
struct Ill: Codable, Equatable {
    /// Der erste Tag, an dem du krank warst
    var from: Day
    /// Der erste Tag, an dem du wieder fit warst. nil heißt: noch krank
    var until: Day? = nil

    /// So viele Tage warst du krank, Stand heute
    func days(_ today: Day) -> Int { max(1, (until ?? today + 1) - from) }
}

/// „Ich bin krank“: Solange ist Pause, und nichts davon gilt als verpasst.
enum Sick {
    /// So lange rechnet der Plan mindestens mit Pause, solange du noch krank bist
    static let guess = 3
    /// Ab so vielen Tagen am Stück fängt der Trainingsblock danach von vorn an
    static let long = 7

    /// Gerade krank gemeldet
    static func now(_ data: AppData) -> Ill? { data.ill?.last { $0.until == nil } }

    /// Zählt dieser Tag als krank? Wie lange es noch dauert, weiß niemand. Der Plan rechnet deshalb immer mit morgen, am Anfang mit drei Tagen.
    static func on(_ data: AppData, _ day: Day, today: Day) -> Bool {
        (data.ill ?? []).contains { i in day >= i.from && day < i.until ?? max(i.from + guess, today + 2) }
    }

    /// Die ersten zwei bis drei Tage danach geht es locker los
    static func back(_ data: AppData, _ day: Day) -> Bool {
        (data.ill ?? []).contains { i in i.until.map { day >= $0 && day < $0 + easy(i) } ?? false }
    }

    /// Je kürzer krank, desto schneller geht es wieder normal weiter
    static func easy(_ i: Ill) -> Int { min(3, max(2, i.until.map { $0 - i.from } ?? 0)) }

    /// Nächte rund um die Krankheit gehören nicht zum Normalbereich: Der Puls steigt schon vorher und braucht danach ein paar Tage.
    static func odd(_ data: AppData, _ day: Day) -> Bool {
        (data.ill ?? []).contains { i in day >= i.from - 2 && i.until.map { day < $0 + 3 } ?? true }
    }

    /// Warst du in dieser Woche krank, aber keine sieben Tage am Stück? Dann wartet der Trainingsblock auf dich.
    static func holds(_ data: AppData, week monday: Day, today: Day) -> Bool {
        (data.ill ?? []).contains { i in i.from < monday + 7 && i.until ?? today + 1 > monday && i.days(today) < long }
    }

    // MARK: Melden

    /// Krank seit diesem Tag. Bist du es schon, ändert das nur den Anfang.
    static func start(_ data: inout AppData, from day: Day) {
        var l = data.ill ?? []
        if let i = l.lastIndex(where: { $0.until == nil }) {
            l[i].from = day
        } else if let last = l.last, let end = last.until, end >= day {
            // Doch noch nicht fit: Es ist dieselbe Krankheit
            l[l.count - 1].until = nil
        } else {
            l.append(Ill(from: day))
        }
        data.ill = l
    }

    /// Ab heute wieder fit. Am selben Tag heißt das: war gar nicht krank, nur vertippt.
    static func end(_ data: inout AppData, today: Day) {
        guard var l = data.ill, let i = l.lastIndex(where: { $0.until == nil }) else { return }
        if l[i].from >= today { l.remove(at: i) } else { l[i].until = today }
        data.ill = l.isEmpty ? nil : l
    }

    /// "Krank seit gestern"
    static func since(_ i: Ill, _ today: Day) -> String {
        switch today - i.from {
        case ...0: return "Krank seit heute"
        case 1: return "Krank seit gestern"
        case 2...6: return "Krank seit \(i.from.longName)"
        default: return "Krank seit dem \(i.from.dayMonth)"
        }
    }
}
