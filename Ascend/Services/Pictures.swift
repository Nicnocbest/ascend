import Foundation
import Observation
import UIKit

/// Bilder, die nur auf diesem iPhone liegen: die Vorlage fürs Haarziel und Fotos deiner Produkte.
/// Sie stehen in keiner Cloud, kommen nicht in die Sicherung und nie ins Netz. Ohne Aufnahmeort, denn gespeichert werden nur die Bildpunkte.
@MainActor
@Observable
final class Pictures {
    static let shared = Pictures()
    /// Name der Vorlage. Fotos von Produkten heißen wie `Product.rawValue`.
    static let goal = "vorlage"

    /// Zählt hoch, sobald sich ein Bild ändert. Daran merken die Ansichten, dass sie neu zeichnen müssen.
    private(set) var version = 0
    @ObservationIgnored private var ready: [String: UIImage] = [:]

    private static let folder: URL = {
        let u = AppStore.folder.appendingPathComponent("bilder", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    /// Freigestellt liegt es als PNG da, sonst als JPEG
    private static func files(_ key: String) -> [URL] { ["png", "jpg"].map { folder.appendingPathComponent(key + "." + $0) } }

    // MARK: Holen

    /// Dein eigenes Bild. nil heißt: Es gibt noch keins.
    func own(_ key: String) -> UIImage? {
        _ = version
        if let i = ready[key] { return i }
        if Demo.isOn { return demo(key) }
        guard let i = Self.files(key).lazy.compactMap({ UIImage(contentsOfFile: $0.path) }).first else { return nil }
        ready[key] = i
        return i
    }

    /// Bild vom Produkt: dein Foto, sonst eins, das schon in der App liegt. nil heißt: Dann wird gezeichnet.
    func product(_ p: Product) -> UIImage? {
        if let i = own(p.rawValue) { return i }
        let key = "app-" + p.rawValue
        if let i = ready[key] { return i }
        guard let u = Bundle.main.url(forResource: p.rawValue, withExtension: "png", subdirectory: "Produkte"), let i = UIImage(contentsOfFile: u.path) else { return nil }
        ready[key] = i
        return i
    }

    /// Im Simulator gibt es keine echten Bilder
    private func demo(_ key: String) -> UIImage? {
        guard key == Self.goal, Demo.value("-vorlage") != nil else { return nil }
        ready[key] = Demo.portrait("demo-60")
        return ready[key]
    }

    // MARK: Ändern

    /// lift: das Ding im Bild freistellen, bei Produkten
    func save(_ data: Data, as key: String, lift: Bool) async -> Bool {
        let to = Self.files(key)
        let new = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let whole = Img.upright(data, maxSide: lift ? 1400 : 2400) else { return nil }
            if lift, let cut = Img.lift(whole), let small = Img.small(cut, 900), let png = UIImage(cgImage: small).pngData() {
                guard (try? png.write(to: to[0], options: [.atomic, .completeFileProtection])) != nil else { return nil }
                try? FileManager.default.removeItem(at: to[1])
                return UIImage(cgImage: small)
            }
            guard let jpeg = Img.jpeg(whole, 0.9), (try? jpeg.write(to: to[1], options: [.atomic, .completeFileProtection])) != nil else { return nil }
            try? FileManager.default.removeItem(at: to[0])
            return UIImage(cgImage: whole)
        }.value
        guard let new else { return false }
        ready[key] = new
        version += 1
        return true
    }

    func remove(_ key: String) {
        Self.files(key).forEach { try? FileManager.default.removeItem(at: $0) }
        ready[key] = nil
        version += 1
    }
}

extension UIImage {
    /// Hat durchsichtige Stellen, ist also freigestellt
    var cutOut: Bool {
        switch cgImage?.alphaInfo {
        case .premultipliedLast, .premultipliedFirst, .last, .first, .alphaOnly: return true
        default: return false
        }
    }
}
