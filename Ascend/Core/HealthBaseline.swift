import Foundation

/// Vergleicht die letzte Nacht mit deinen eigenen Normalwerten.
enum HealthBaseline {
    struct Range: Equatable {
        var mid: Double
        var spread: Double
        var low: Double { mid - 2 * spread }
        var high: Double { mid + 2 * spread }
    }

    enum Level: Int, Equatable { case learning, calm, watch, alert }

    struct Reading: Equatable {
        var level: Level
        var title: String
        var detail: String
        /// Wie viele Nächte noch fehlen, bis die Normalwerte stehen
        var missing = 0
    }

    static let window = 42
    static let needed = 14

    static func median(_ v: [Double]) -> Double? {
        guard !v.isEmpty else { return nil }
        let s = v.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    /// Mitte und typische Schwankung, unempfindlich gegen einzelne Ausreißer
    static func range(_ v: [Double], floor: Double) -> Range? {
        guard v.count >= needed, let m = median(v), let mad = median(v.map { abs($0 - m) }) else { return nil }
        return Range(mid: m, spread: max(floor, mad * 1.4826))
    }

    private static func values(_ data: AppData, before day: Day, _ key: KeyPath<HealthDay, Double?>) -> [Double] {
        // Die letzten zwei Tage zählen nicht mit, sonst verschiebt eine beginnende Erkältung den Normalwert
        data.healthDays.filter { $0.day < day - 1 && $0.day >= day - 1 - window }.compactMap { $0.value[keyPath: key] }
    }

    static func restingRange(_ data: AppData, before day: Day) -> Range? { range(values(data, before: day, \.restingHR), floor: 1.5) }
    static func respirationRange(_ data: AppData, before day: Day) -> Range? { range(values(data, before: day, \.respiration), floor: 0.4) }
    static func hrvRange(_ data: AppData, before day: Day) -> Range? { range(values(data, before: day, \.hrv), floor: 5) }
    static func sleepRange(_ data: AppData, before day: Day) -> Range? { range(values(data, before: day, \.sleep), floor: 0.5) }

    /// Wie stark ein Tag abweicht, in typischen Schwankungen. Positiv heißt: der Körper arbeitet mehr als sonst.
    static func strain(_ data: AppData, on day: Day) -> (pulse: Double?, breath: Double?, hrv: Double?) {
        guard let h = data.health[day.iso] else { return (nil, nil, nil) }
        func z(_ v: Double?, _ r: Range?) -> Double? {
            guard let v, let r else { return nil }
            return (v - r.mid) / r.spread
        }
        return (z(h.restingHR, restingRange(data, before: day)),
                z(h.respiration, respirationRange(data, before: day)),
                z(h.hrv, hrvRange(data, before: day)).map { -$0 })
    }

    static func level(_ data: AppData, on day: Day) -> Level {
        let t = strain(data, on: day)
        guard let p = t.pulse else { return .learning }
        let b = t.breath ?? 0
        let v = t.hrv ?? 0
        let y = strain(data, on: day - 1).pulse ?? 0
        if p >= 3.5 || (p >= 2.5 && (b >= 2 || v >= 2)) || (p >= 2.5 && y >= 2.5) { return .alert }
        if p >= 2.5 || b >= 3 { return .watch }
        return .calm
    }

    static func reading(_ data: AppData, today: Day) -> Reading {
        let day = data.health[today.iso]?.restingHR != nil ? today : today - 1
        guard let h = data.health[day.iso], let hr = h.restingHR else {
            let have = data.healthDays.filter { $0.value.restingHR != nil }.count
            return Reading(level: .learning, title: have == 0 ? "Noch keine Werte" : "Heute noch keine Werte",
                           detail: have == 0 ? "Verbinde deine Fitbit, dann lernt die App deine Normalwerte." : "Öffne kurz Google Health, damit deine Nacht ankommt.",
                           missing: max(0, needed - have))
        }
        guard let r = restingRange(data, before: day) else {
            let have = values(data, before: day, \.restingHR).count
            let miss = max(1, needed - have)
            return Reading(level: .learning, title: "Lernt noch", detail: "Noch \(miss) \(miss == 1 ? "Nacht" : "Nächte"), dann kennt die App deine Normalwerte.", missing: miss)
        }
        let pulse = "Ruhepuls \(Num.de(hr, 0)), sonst \(Num.de(r.mid, 0))"
        var also: [String] = []
        if let b = h.respiration, let br = respirationRange(data, before: day), (b - br.mid) / br.spread >= 2 { also.append("du atmest schneller") }
        if let s = h.sleep, let sr = sleepRange(data, before: day), s < sr.mid - 1 { also.append("du hast weniger geschlafen") }
        let why = data.week[(day - 1).weekday] == .football ? " Gestern war Fußball, das kann der Grund sein." : ""
        let extra = also.isEmpty ? "" : " Außerdem: \(also.joined(separator: " und "))."
        switch level(data, on: day) {
        case .alert:
            return Reading(level: .alert, title: "Du könntest krank werden",
                           detail: "\(pulse).\(extra)\(why) Mach heute locker, trink viel und geh früh ins Bett. Das ist eine Schätzung, keine Diagnose.")
        case .watch:
            return Reading(level: .watch, title: "Etwas ist anders als sonst",
                           detail: "\(pulse).\(extra)\(why) Beobachte, wie es morgen aussieht.")
        default:
            return Reading(level: .calm, title: "Alles wie immer", detail: "\(pulse).")
        }
    }
}
