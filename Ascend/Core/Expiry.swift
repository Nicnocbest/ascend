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

    /// Ist die Sicherung frisch genug? Sie zählt ab dem Tag vor dem Ablauf, denn danach kommt kaum noch etwas dazu.
    static func safe(_ saved: Date?, for end: Date, calendar: Calendar = .current) -> Bool {
        guard let saved else { return false }
        return Day(end, calendar: calendar) - Day(saved, calendar: calendar) <= 1
    }

    /// Zeit zu sichern: Heute oder morgen läuft es ab, und eine frische Sicherung gibt es noch nicht
    static func due(_ end: Date?, saved: Date?, now: Date, calendar: Calendar = .current) -> Bool {
        guard let end else { return false }
        return soon(end, now: now, calendar: calendar) && !safe(saved, for: end, calendar: calendar)
    }

    /// Was am Tag davor in der Mitteilung steht
    static func note(saved: Bool) -> (title: String, body: String) {
        ("Ascend läuft morgen ab", saved ? "Deine Sicherung ist gespeichert. Jetzt am PC neu aufspielen." : "Tippe hier und speichere deine Sicherung. Danach am PC neu aufspielen.")
    }

    /// Heute oder morgen ist Schluss
    static func soon(_ end: Date, now: Date, calendar: Calendar = .current) -> Bool {
        Day(end, calendar: calendar) - Day(now, calendar: calendar) <= 1
    }
}
