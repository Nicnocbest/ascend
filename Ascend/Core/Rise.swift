import Foundation

/// Seit wann du heute nachweislich wach bist
struct Up: Codable, Equatable {
    var day: Day
    var at: Date
}

/// Bist du schon wach? Die Fitbit sagt, wann deine Nacht vorbei war. Das iPhone sagt, ob du es gerade in der Hand hast oder herumläufst.
/// Ohne beides bleibt alles still, damit dich nie etwas weckt.
enum Rise {
    /// Davor ist es noch Nacht, danach kein Morgen mehr
    static let hours = 5..<14

    /// So früh vor deiner üblichen Zeit gilt ein Blick aufs iPhone noch nicht als Aufstehen, eher als Gang zur Toilette
    static let doze = 1.0

    /// Wann du heute aufgewacht bist, laut Fitbit
    static func woke(_ d: AppData, _ day: Day, _ cal: Calendar = .current) -> Date? {
        guard let h = d.health[day.iso], h.sleep != nil, let w = h.wake else { return nil }
        return Bedtime.date(w, day, cal)
    }

    /// unlocked: Das iPhone ist gerade entsperrt, jemand hat es also in der Hand. moves: wann du dich seit dem Aufwachen bewegt hast.
    static func awake(_ d: AppData, now: Date, unlocked: Bool, moves: [Date] = [], _ cal: Calendar = .current) -> Bool {
        let day = Day(now, calendar: cal)
        guard hours.contains(cal.component(.hour, from: now)), let up = woke(d, day, cal), up <= now else { return false }
        let since = now.timeIntervalSince(up) / 60, usual = Bedtime.date(Bedtime.wake(d, on: day).hour - doze, day, cal)
        // Ungefähr deine Zeit: Ein Zeichen reicht
        if up >= usual { return unlocked || moves.contains { $0 > up && $0 <= now } }
        // Viel früher als sonst: erst, wenn du eine halbe Stunde auf bist und dich eben noch bewegt hast
        return since >= 30 && moves.contains { now.timeIntervalSince($0) < 20 * 60 && $0 <= now && $0.timeIntervalSince(up) > 10 * 60 }
    }

    /// Du hast Ascend morgens selbst geöffnet. Mitten in der Nacht oder lange vor deiner üblichen Zeit heißt das noch nichts,
    /// und am Nachmittag ist der Morgen vorbei.
    static func opened(_ d: AppData, now: Date, _ cal: Calendar = .current) -> Bool {
        let day = Day(now, calendar: cal)
        return hours.contains(cal.component(.hour, from: now)) && now >= Bedtime.date(Bedtime.wake(d, on: day).hour - doze, day, cal)
    }

    /// Heute schon wach gemeldet
    static func known(_ d: AppData, _ day: Day) -> Date? { d.up.flatMap { $0.day == day ? $0.at : nil } }
}
