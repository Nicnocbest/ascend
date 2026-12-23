import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

/// Bilder umwandeln
enum Img {
    static let context = CIContext(options: [.cacheIntermediates: false])
    static let rgb = CGColorSpace(name: CGColorSpace.sRGB)!

    /// Lädt ein Foto richtig herum gedreht, höchstens maxSide Pixel lang
    static func upright(_ data: Data, maxSide: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let o: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide,
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, o as CFDictionary)
    }

    /// Aufnahmetag aus den Fotodaten
    static func day(_ data: Data) -> Day? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else { return nil }
        let exif = p[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let tiff = p[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        guard let s = (exif?[kCGImagePropertyExifDateTimeOriginal] ?? tiff?[kCGImagePropertyTIFFDateTime]) as? String else { return nil }
        let n = s.prefix(10).split(separator: ":").compactMap { Int($0) }
        return n.count == 3 && n[0] > 1990 ? Day(n[0], n[1], n[2]) : nil
    }

    static func cg(_ buffer: CVPixelBuffer) -> CGImage? {
        let i = CIImage(cvPixelBuffer: buffer)
        return context.createCGImage(i, from: i.extent)
    }

    static func jpeg(_ image: CGImage, _ quality: CGFloat) -> Data? {
        UIImage(cgImage: image).jpegData(compressionQuality: quality)
    }

    /// Zeichnet ein Bild in eine neue Fläche. transform rechnet Bildpixel in Zielpixel um, beide mit y nach unten.
    static func draw(_ image: CGImage, width: Int, height: Int, _ transform: CGAffineTransform) -> CGImage? {
        guard let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.interpolationQuality = .high
        c.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        c.translateBy(x: 0, y: CGFloat(height))
        c.scaleBy(x: 1, y: -1)
        c.concatenate(transform)
        c.translateBy(x: 0, y: CGFloat(image.height))
        c.scaleBy(x: 1, y: -1)
        c.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return c.makeImage()
    }

    static func pixels(_ image: CGImage, width: Int, height: Int) -> PixelImage? {
        var px = [UInt8](repeating: 0, count: width * height * 4)
        let ok = px.withUnsafeMutableBytes { raw -> Bool in
            guard let c = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: rgb,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.interpolationQuality = .high
            c.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return ok ? PixelImage(w: width, h: height, px: px) : nil
    }

    static func mask(_ image: CGImage, width: Int, height: Int) -> Mask? {
        guard let p = pixels(image, width: width, height: height) else { return nil }
        var out = [UInt8](repeating: 0, count: width * height)
        for i in out.indices { out[i] = p.px[i * 4] }
        return Mask(w: width, h: height, px: out)
    }

    /// Maske direkt aus einem Graustufenpuffer von Vision
    static func mask(_ buffer: CVPixelBuffer) -> Mask? {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer), row = CVPixelBufferGetBytesPerRow(buffer)
        var out = [UInt8](repeating: 0, count: w * h)
        out.withUnsafeMutableBytes { dst in
            for y in 0..<h { memcpy(dst.baseAddress! + y * w, base + y * row, w) }
        }
        return Mask(w: w, h: h, px: out)
    }
}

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
