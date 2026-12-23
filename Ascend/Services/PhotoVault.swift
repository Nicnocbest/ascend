import CoreGraphics
import Foundation
import UIKit

/// Fotos liegen verschlüsselt im App-Ordner und sind nur bei entsperrtem iPhone lesbar.
enum PhotoVault {
    static var folder: URL {
        let u = AppStore.folder.appendingPathComponent("faces", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 40
        return c
    }()

    static func url(_ file: String) -> URL { folder.appendingPathComponent(file + ".jpg") }

    @discardableResult
    static func save(_ image: CGImage) throws -> String {
        let name = UUID().uuidString
        guard let d = Img.jpeg(image, 0.88) else { throw CocoaError(.fileWriteUnknown) }
        try d.write(to: url(name), options: [.atomic, .completeFileProtection])
        return name
    }

    static func image(_ file: String) -> UIImage? {
        if let c = cache.object(forKey: file as NSString) { return c }
        if Demo.isOn, let d = Demo.portrait(file) { cache.setObject(d, forKey: file as NSString); return d }
        guard let i = UIImage(contentsOfFile: url(file).path) else { return nil }
        cache.setObject(i, forKey: file as NSString)
        return i
    }

    static func delete(_ file: String) {
        cache.removeObject(forKey: file as NSString)
        try? FileManager.default.removeItem(at: url(file))
    }
}
