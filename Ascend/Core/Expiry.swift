import Foundation

/// Bis wann diese Installation läuft. Mit einer kostenlosen Apple-ID sind das sieben Tage.
enum Expiry {
    /// Das Profil ist eine signierte Hülle. Darin liegt lesbar eine Liste, und in der steht das Ablaufdatum.
    static func date(in profile: Data) -> Date? {
        guard let head = profile.range(of: Data("<?xml".utf8)),
              let tail = profile.range(of: Data("</plist>".utf8), options: [], in: head.lowerBound..<profile.endIndex) else { return nil }
        let text = profile.subdata(in: head.lowerBound..<tail.upperBound)
        guard let list = try? PropertyListSerialization.propertyList(from: text, options: [], format: nil) as? [String: Any] else { return nil }
        return list["ExpirationDate"] as? Date
    }

    /// Am Tag davor um 17 Uhr. Ist das schon vorbei, kommt keine Mitteilung mehr.
    static func reminder(for end: Date, now: Date, calendar: Calendar = .current) -> Date? {
        guard let before = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: end)),
              let at = calendar.date(bySettingHour: 17, minute: 0, second: 0, of: before), at > now else { return nil }
        return at
    }

    /// "Läuft bis 30. Dezember"
    static func text(_ end: Date, now: Date, calendar: Calendar = .current) -> String {
        let last = Day(end, calendar: calendar), left = last - Day(now, calendar: calendar)
        if left <= 0 { return "Läuft heute ab" }
        return left == 1 ? "Läuft morgen ab" : "Läuft bis \(last.dayMonth)"
    }

    /// Heute oder morgen ist Schluss
    static func soon(_ end: Date, now: Date, calendar: Calendar = .current) -> Bool {
        Day(end, calendar: calendar) - Day(now, calendar: calendar) <= 1
    }
}
