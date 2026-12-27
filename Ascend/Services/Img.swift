import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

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

    /// Links und rechts vertauschen
    static func flip(_ image: CGImage) -> CGImage? {
        draw(image, width: image.width, height: image.height, CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: CGFloat(image.width), ty: 0))
    }

    /// Dreht ein Bild, das auf der Seite liegt
    static func turn(_ image: CGImage, _ way: CGImagePropertyOrientation) -> CGImage? {
        let i = CIImage(cgImage: image).oriented(way)
        return context.createCGImage(i, from: i.extent, format: .RGBA8, colorSpace: rgb)
    }

    /// Verkleinert auf höchstens side Pixel
    static func fit(_ image: CGImage, _ side: Int) -> CGImage? {
        let k = CGFloat(side) / CGFloat(max(image.width, image.height, 1))
        return draw(image, width: max(1, Int(CGFloat(image.width) * k)), height: max(1, Int(CGFloat(image.height) * k)), CGAffineTransform(scaleX: k, y: k))
    }

    static func cg(_ p: PixelImage) -> CGImage? {
        guard let d = CGDataProvider(data: Data(p.px) as CFData) else { return nil }
        return CGImage(width: p.w, height: p.h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: p.w * 4, space: rgb,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: d, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    static func cg(_ buffer: CVPixelBuffer) -> CGImage? {
        let i = CIImage(cvPixelBuffer: buffer)
        return context.createCGImage(i, from: i.extent)
    }

    static func jpeg(_ image: CGImage, _ quality: CGFloat) -> Data? {
        let out = NSMutableData()
        guard let d = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(d, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(d) ? out as Data : nil
    }

    /// Stellt frei, was im Vordergrund steht, direkt auf dem iPhone. Klappt es nicht, bleibt das Foto, wie es ist.
    static func lift(_ image: CGImage) -> CGImage? {
        let ask = VNGenerateForegroundInstanceMaskRequest(), h = VNImageRequestHandler(cgImage: image)
        guard (try? h.perform([ask])) != nil, let found = ask.results?.first, !found.allInstances.isEmpty,
              let cut = try? found.generateMaskedImage(ofInstances: found.allInstances, from: h, croppedToInstancesExtent: true) else { return nil }
        let i = CIImage(cvPixelBuffer: cut)
        // Ein winziger Rest ist kein Produkt
        guard i.extent.width * i.extent.height > CGFloat(image.width * image.height) * 0.02 else { return nil }
        return context.createCGImage(i, from: i.extent, format: .RGBA8, colorSpace: rgb)
    }

    /// Verkleinert auf höchstens side Pixel. Was durchsichtig ist, bleibt es auch.
    static func small(_ image: CGImage, _ side: Int) -> CGImage? {
        let k = min(1, CGFloat(side) / CGFloat(max(image.width, image.height, 1))), w = max(1, Int(CGFloat(image.width) * k)), h = max(1, Int(CGFloat(image.height) * k))
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.interpolationQuality = .high
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return c.makeImage()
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

    /// Maske aus einem Graustufenpuffer von Vision, auf die gewünschte Größe gebracht.
    /// Vision liefert ein festes Seitenverhältnis. Ohne das Umrechnen wären alle Breiten verzerrt.
    static func mask(_ buffer: CVPixelBuffer, width: Int, height: Int) -> Mask? {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: UInt8.self), width > 1, height > 1 else { return nil }
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer), row = CVPixelBufferGetBytesPerRow(buffer)
        var out = [UInt8](repeating: 0, count: width * height)
        let fx = Double(w) / Double(width), fy = Double(h) / Double(height)
        for y in 0..<height {
            let sy = min(Double(h - 1), max(0, (Double(y) + 0.5) * fy - 0.5)), y0 = Int(sy), y1 = min(h - 1, y0 + 1), ty = sy - Double(y0)
            for x in 0..<width {
                let sx = min(Double(w - 1), max(0, (Double(x) + 0.5) * fx - 0.5)), x0 = Int(sx), x1 = min(w - 1, x0 + 1), tx = sx - Double(x0)
                let a = Double(base[y0 * row + x0]) * (1 - tx) + Double(base[y0 * row + x1]) * tx
                let b = Double(base[y1 * row + x0]) * (1 - tx) + Double(base[y1 * row + x1]) * tx
                out[y * width + x] = UInt8(min(255, a * (1 - ty) + b * ty))
            }
        }
        return Mask(w: width, h: height, px: out)
    }
}
