import Foundation

/// Ein Kalendertag ohne Uhrzeit. Wird als "2026-12-23" gespeichert.
struct Day: Hashable, Comparable, Codable, CustomStringConvertible {
    /// Tage seit dem 1.1.1970
    let index: Int

    init(index: Int) { self.index = index }

    init(_ y: Int, _ m: Int, _ d: Int) {
        let yy = m <= 2 ? y - 1 : y
        let era = (yy >= 0 ? yy : yy - 399) / 400
        let yoe = yy - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        index = era * 146_097 + doe - 719_468
    }

    init(_ date: Date, calendar: Calendar = .current) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    init?(iso: String) {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        self.init(p[0], p[1], p[2])
    }

    /// Der Tag, den du gerade lebst: Bis vier Uhr nachts ist noch gestern
    static var today: Day { lived(Date()) }

    static func lived(_ now: Date, calendar: Calendar = .current) -> Day { before(4, now, calendar) }

    /// Zu welchem Tag ein Training zählt: Was vor sieben Uhr morgens fertig wird, gehört noch zum Abend davor
    static func trained(_ now: Date, calendar: Calendar = .current) -> Day { before(7, now, calendar) }

    private static func before(_ hour: Int, _ now: Date, _ cal: Calendar) -> Day {
        let d = Day(now, calendar: cal)
        return cal.component(.hour, from: now) < hour ? d - 1 : d
    }

    var ymd: (y: Int, m: Int, d: Int) {
        let z = index + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp + (mp < 10 ? 3 : -9)
        return (yoe + era * 400 + (m <= 2 ? 1 : 0), m, d)
    }

    var iso: String {
        let c = ymd
        return String(format: "%04d-%02d-%02d", c.y, c.m, c.d)
    }

    /// 0 = Montag … 6 = Sonntag
    var weekday: Int { ((index + 3) % 7 + 7) % 7 }

    /// Mittag dieses Tages in der Zeitzone des Geräts
    var date: Date {
        let c = ymd
        return Calendar.current.date(from: DateComponents(year: c.y, month: c.m, day: c.d, hour: 12)) ?? Date()
    }

    static func + (l: Day, r: Int) -> Day { Day(index: l.index + r) }
    static func - (l: Day, r: Int) -> Day { Day(index: l.index - r) }
    static func - (l: Day, r: Day) -> Int { l.index - r.index }
    static func < (l: Day, r: Day) -> Bool { l.index < r.index }

    /// Montag derselben Woche
    var weekStart: Day { self - weekday }

    /// Kalenderwoche nach ISO 8601
    var isoWeek: Int {
        let thursday = self - weekday + 3
        let firstOfYear = Day(thursday.ymd.y, 1, 1)
        return (thursday - firstOfYear) / 7 + 1
    }

    static let shortNames = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
    static let longNames = ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]
    static let months = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"]

    var shortName: String { Day.shortNames[weekday] }
    var longName: String { Day.longNames[weekday] }
    /// "23. Dezember"
    var dayMonth: String { let c = ymd; return "\(c.d). \(Day.months[c.m - 1])" }
    /// "23.12."
    var short: String { let c = ymd; return "\(c.d).\(c.m)." }
    /// "23. Dezember 2026"
    var full: String { "\(dayMonth) \(ymd.y)" }

    var description: String { iso }

    init(from decoder: Decoder) throws {
        let s = try decoder.singleValueContainer().decode(String.self)
        guard let d = Day(iso: s) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Kein Tag: \(s)"))
        }
        self = d
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(iso)
    }
}

/// Zahlen so, wie man sie auf Deutsch schreibt.
enum Num {
    static func de(_ v: Double, _ maxDigits: Int = 2) -> String {
        guard v.isFinite else { return "–" }
        var s = String(format: "%.\(maxDigits)f", v)
        if s.contains(".") {
            while s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(".") { s.removeLast() }
        }
        if s == "-0" { s = "0" }
        return s.replacingOccurrences(of: ".", with: ",").replacingOccurrences(of: "-", with: "−")
    }

    /// Kleine Zahlen als Wort
    static func words(_ n: Int) -> String {
        let w = ["Null", "Ein", "Zwei", "Drei", "Vier", "Fünf", "Sechs", "Sieben", "Acht", "Neun", "Zehn"]
        return n >= 0 && n < w.count ? w[n] : "\(n)"
    }

    /// Geschütztes Leerzeichen: Zahl und Einheit bleiben in einer Zeile
    static let gap = "\u{00A0}"

    /// "20 kg", "4 g"
    static func with(_ v: Double, _ unit: String, _ maxDigits: Int = 2) -> String { de(v, maxDigits) + gap + unit }

    /// "+6 %" / "−3 %"
    static func change(_ v: Double, digits: Int = 0, unit: String = "%") -> String {
        let r = (v * pow(10, Double(digits))).rounded() / pow(10, Double(digits))
        return (r > 0 ? "+" : "") + de(r, digits) + (unit.isEmpty ? "" : gap + unit)
    }

    /// 7.7 → "7:42"
    static func hours(_ h: Double) -> String {
        guard h.isFinite else { return "–" }
        let m = Int((h * 60).rounded())
        return "\(m / 60):" + String(format: "%02d", m % 60)
    }

    /// 95 → "1:35"
    static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }
}
