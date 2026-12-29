import Foundation

/// Die Scans vom Kopf liegen verschlüsselt im App-Ordner, so wie die Fotos
enum HeadVault {
    static var folder: URL {
        let u = AppStore.folder.appendingPathComponent("heads", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    static func url(_ file: String) -> URL { folder.appendingPathComponent(file + ".kopf") }

    static func save(_ m: HeadMap) throws -> String {
        let name = UUID().uuidString
        try m.file().write(to: url(name), options: [.atomic, .completeFileProtection])
        return name
    }

    static func map(_ file: String) -> HeadMap? {
        if let d = DemoHead.map(file) { return d }
        return (try? Data(contentsOf: url(file))).flatMap(HeadMap.init)?.refilled(neutral)
    }

    static func delete(_ file: String) { try? FileManager.default.removeItem(at: url(file)) }

    /// Der neutrale Kopf liegt der App bei. Er füllt auf, was die Kamera nicht sieht.
    static let neutral: HeadMap = Bundle.main.url(forResource: "Kopf", withExtension: "bin").flatMap { try? Data(contentsOf: $0) }.flatMap(HeadMap.init) ?? HeadMap()
}

extension AppStore {
    /// Neuer Scan. Pro Tag zählt der letzte.
    func add(_ m: HeadMap) -> Bool {
        guard let file = try? HeadVault.save(m) else { problem = "Der Scan ließ sich nicht speichern. Ist auf dem iPhone noch Platz?"; return false }
        let s = HeadScan(day: today, file: file, back: m.behind > 0.35)
        var gone: [String] = []
        update { gone = HeadPlan.add(s, to: &$0) }
        if save() { gone.forEach(HeadVault.delete) }
        return true
    }

    func remove(_ s: HeadScan) {
        var gone: [String] = []
        update { gone = HeadPlan.remove(s, from: &$0) }
        if save() { gone.forEach(HeadVault.delete) }
    }
}
