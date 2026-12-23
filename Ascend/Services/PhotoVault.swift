import CoreGraphics
import Foundation
import ImageIO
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

    private static let small: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 400
        return c
    }()

    /// Kleines Vorschaubild für den Filmstreifen
    static func thumb(_ file: String) async -> UIImage? {
        if let c = small.object(forKey: file as NSString) { return c }
        let full = Demo.isOn ? Demo.portrait(file)?.cgImage : nil
        let path = url(file)
        let cut = await Task.detached(priority: .userInitiated) { () -> CGImage? in
            if let full { return Img.fit(full, 170) }
            guard let s = CGImageSourceCreateWithURL(path as CFURL, nil) else { return nil }
            let o = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 180] as [CFString: Any]
            return CGImageSourceCreateThumbnailAtIndex(s, 0, o as CFDictionary)
        }.value
        guard let cut else { return nil }
        let i = UIImage(cgImage: cut)
        small.setObject(i, forKey: file as NSString)
        return i
    }

    static func delete(_ file: String) {
        cache.removeObject(forKey: file as NSString)
        small.removeObject(forKey: file as NSString)
        try? FileManager.default.removeItem(at: url(file))
    }
}
