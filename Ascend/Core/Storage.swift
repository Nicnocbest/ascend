import Foundation

/// Regeln fürs Laden und Speichern. Fasst selbst keine Dateien an, damit sich jeder Fall testen lässt.
enum Storage {
    /// Was beim Lesen einer Datei herauskam
    enum Found: Equatable {
        case missing
        /// Da, aber nicht lesbar. Nach einem Neustart ist das normal, bis das iPhone einmal entsperrt wurde.
        case closed
        case data(Data)
    }

    enum Start: Equatable {
        /// Noch nie etwas gespeichert
        case fresh
        /// Später nochmal versuchen. Bis dahin darf nichts geschrieben werden.
        case wait
        case ready(AppData)
        /// Die Datei ist kaputt oder weg, aber eine ältere Fassung geht noch
        case older(AppData)
        /// Da liegt etwas, aber nichts davon ist zu gebrauchen
        case broken
    }

    static let file = "data.json"
    /// Der Stand vom letzten und vom vorletzten Tag, an dem sich etwas geändert hat
    static let older = ["data-alt1.json", "data-alt2.json"]

    /// open: Das iPhone ist sicher entsperrt. read holt eine Datei, die älteren nur, wenn es ohne sie nicht geht.
    static func start(open: Bool, _ read: (String) -> Found) -> Start {
        var closed = false, bad = false
        for name in [file] + older {
            switch read(name) {
            case .missing: continue
            case .closed:
                if !open { return .wait }
                closed = true
            case let .data(raw):
                if let d = try? decode(raw) { return name == file ? .ready(d) : .older(d) }
                bad = true
            }
        }
        // Lässt sich gar nichts öffnen, liegt es nicht an der Datei. Dann lieber warten als neu anfangen.
        return closed ? .wait : bad ? .broken : .fresh
    }

    /// Vor dem ersten Speichern an einem Tag kommt der bisherige Stand als ältere Fassung zur Seite
    static func keeps(last: Day?, today: Day) -> Bool { last != today }

    /// Platzhalter, bis die Datei lesbar ist. Schon eingerichtet und gesperrt, sonst käme kurz die Einführung.
    static func waiting(_ today: Day) -> AppData {
        var d = AppData(startDay: today)
        d.settings.onboarded = true
        d.settings.faceLock = true
        return d
    }

    /// Eine einzige unmögliche Zahl darf nicht verhindern, dass alles andere gespeichert wird. Sie wird zur Null.
    static func encode(_ d: AppData) throws -> Data {
        if let raw = try? JSONEncoder().encode(d) { return raw }
        let e = JSONEncoder(), mark = "keine-zahl"
        e.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: mark, negativeInfinity: mark, nan: mark)
        return Data(String(decoding: try e.encode(d), as: UTF8.self).replacingOccurrences(of: "\"\(mark)\"", with: "0").utf8)
    }

    static func decode(_ raw: Data) throws -> AppData { try JSONDecoder().decode(AppData.self, from: raw) }
}
