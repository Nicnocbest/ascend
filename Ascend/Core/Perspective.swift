import Foundation

/// Abstand und Verzerrung bei Fotos aus der Hand.
/// Bis 1.5 hat Ascend jedes Selfie so umgerechnet, als käme es aus 1,5 m Entfernung. Damit wurde das Gesicht breiter, als man sich kennt.
/// Neue Fotos bleiben, wie die Kamera sie macht. Bei den alten nimmt `restore` das Umrechnen zurück.
enum Perspective {
    /// Entfernung, auf die umgerechnet wurde, in cm
    static let target = 150.0
    /// Näher hat die App nicht gerechnet, sonst hätten am Rand Bildteile gefehlt
    static let nearest = 28.0
    /// Pixel pro cm auf Höhe der Augen, auf der Messfläche
    static let px = FaceMeasure.ipd / FaceMeasure.ipdCm
    /// Punkt, auf den die Kamera schaut: zwischen Augen und Nasenspitze, cm unter der Augenlinie
    static let aim = 2.5

    /// Brennweite in Pixeln. equivalent: "Brennweite bei Kleinbild" aus den Fotodaten
    static func focal(width: Double, height: Double, equivalent: Double?) -> Double {
        if let e = equivalent, e > 10, e < 300 { return e / 43.27 * (width * width + height * height).squareRoot() }
        // Ohne Angabe: übliche Frontkamera
        return 0.68 * max(width, height)
    }

    /// Wie weit das Gesicht von der Kamera weg war, geschätzt aus dem Augenabstand im Bild
    static func distance(eyes pixels: Double, focal: Double) -> Double {
        max(nearest, focal * FaceMeasure.ipdCm / max(1, pixels))
    }

    /// Durchschnittlicher Kopf: wie viele Millimeter ein Punkt hinter den Augen liegt, im Raster von 1 cm.
    /// Spalten: 0 bis 12 cm neben der Nasenmitte. Zeilen: 14 cm über bis 18 cm unter der Augenlinie.
    /// Gesicht aus dem 3D-Durchschnittsgesicht von MediaPipe, Ohren, Haare und Hals ergänzt.
    private static let head: [Double] = [
        79, 78, 79, 80, 81, 82, 83, 84, 85, 85, 86, 87, 88,
        65, 66, 68, 70, 74, 78, 81, 84, 86, 87, 87, 88, 88,
        50, 52, 54, 58, 64, 71, 78, 82, 86, 88, 88, 88, 88,
        36, 37, 40, 45, 52, 61, 70, 78, 84, 88, 89, 89, 88,
        24, 25, 27, 32, 41, 51, 62, 73, 82, 87, 89, 89, 88,
        13, 14, 16, 21, 30, 41, 54, 68, 79, 85, 88, 89, 88,
        5, 5, 8, 12, 21, 32, 46, 62, 75, 83, 87, 88, 88,
        -1, -1, 1, 6, 14, 25, 39, 55, 70, 80, 85, 88, 88,
        -6, -5, -3, 1, 8, 18, 33, 49, 65, 77, 84, 87, 88,
        -10, -9, -7, -4, 2, 12, 27, 44, 62, 76, 85, 88, 88,
        -13, -13, -11, -8, -2, 7, 21, 41, 62, 78, 86, 89, 88,
        -16, -16, -14, -11, -6, 4, 18, 39, 62, 81, 89, 90, 88,
        -17, -16, -14, -11, -7, 1, 17, 38, 63, 83, 90, 90, 88,
        -15, -11, -7, -7, -4, 3, 17, 38, 65, 85, 90, 90, 89,
        -19, -9, -1, -1, 2, 9, 18, 38, 67, 87, 90, 90, 88,
        -26, -15, -4, -1, 2, 8, 17, 39, 70, 89, 90, 90, 89,
        -34, -22, -7, -3, 0, 5, 15, 40, 72, 90, 90, 90, 88,
        -39, -30, -11, -6, -2, 3, 15, 42, 73, 90, 90, 90, 89,
        -31, -20, -11, -7, -3, 4, 18, 46, 75, 89, 90, 90, 88,
        -22, -19, -13, -7, -2, 7, 22, 50, 75, 88, 90, 90, 88,
        -21, -18, -12, -6, 0, 9, 26, 54, 75, 86, 90, 90, 88,
        -18, -15, -8, -4, 2, 13, 34, 60, 76, 84, 88, 89, 88,
        -17, -14, -8, -2, 5, 18, 42, 64, 78, 85, 88, 89, 88,
        -14, -12, -8, -2, 8, 26, 50, 69, 81, 87, 89, 89, 88,
        -15, -13, -8, 1, 16, 36, 57, 74, 84, 88, 89, 89, 88,
        -12, -10, -4, 8, 25, 45, 65, 78, 86, 89, 90, 89, 88,
        0, 2, 8, 18, 33, 51, 68, 79, 86, 89, 90, 89, 88,
        18, 18, 22, 29, 41, 54, 67, 77, 84, 88, 89, 89, 88,
        35, 35, 37, 42, 50, 59, 69, 78, 84, 88, 89, 89, 88,
        49, 49, 50, 54, 59, 66, 74, 80, 85, 88, 89, 89, 88,
        60, 60, 61, 63, 68, 73, 78, 82, 85, 87, 88, 88, 88,
        69, 69, 69, 71, 74, 78, 82, 84, 85, 86, 87, 88, 88,
        76, 76, 75, 76, 78, 81, 84, 84, 84, 84, 85, 87, 88,
    ]

    /// Wie viele cm ein Punkt hinter den Augen liegt. x: von der Nasenmitte zur Seite, y: von der Augenlinie nach unten
    static func depth(_ x: Double, _ y: Double) -> Double {
        let cx = min(11.999, abs(x)), cy = min(31.999, max(0, y + 14))
        let i = Int(cx), j = Int(cy), a = weights(Float(cx - Double(i))), b = weights(Float(cy - Double(j)))
        func row(_ r: Int) -> Double {
            let k = min(32, max(0, r)) * 13
            var sum: Double = Double(a.0) * head[k + abs(i - 1)]
            sum += Double(a.1) * head[k + i]
            sum += Double(a.2) * head[k + min(12, i + 1)]
            sum += Double(a.3) * head[k + min(12, i + 2)]
            return sum
        }
        var sum: Double = Double(b.0) * row(j - 1)
        sum += Double(b.1) * row(j)
        sum += Double(b.2) * row(j + 1)
        sum += Double(b.3) * row(j + 2)
        return sum / 10
    }

    /// Wo ein Punkt des fertigen Bildes im Originalbild liegt. Alles in cm auf Höhe der Augen.
    static func source(_ x: Double, _ y: Double, from near: Double) -> (x: Double, y: Double) {
        guard near < target else { return (x, y) }
        let u = x, v = y - aim
        // Erst der echte Punkt am Kopf, gesehen aus 1,5 m, dann sein Platz im nahen Bild
        var z = 0.0
        for _ in 0..<12 { z = depth(u * (target + z) / target, v * (target + z) / target + aim) }
        let k = (target + z) / target * near / (near + z)
        return (u * k, v * k + aim)
    }

    /// Umgekehrt: Wo ein Punkt des Originals im umgerechneten Bild gelandet ist
    static func target(_ x: Double, _ y: Double, from near: Double) -> (x: Double, y: Double) {
        var p = (x: x, y: y)
        for _ in 0..<14 { let s = source(p.x, p.y, from: near); p = (p.x + x - s.x, p.y + y - s.y) }
        return p
    }

    /// Zuordnung der Bildpunkte, grob gerastert und dazwischen gleichmäßig verteilt
    private struct Grid {
        let step = 8, cols: Int, rows: Int
        var x: [Float], y: [Float]

        /// map: Woher ein Punkt kommt, in cm auf Höhe der Augen
        init(width: Int, height: Int, _ map: (Double, Double) -> (x: Double, y: Double)) {
            cols = width / step + 2; rows = height / step + 2
            x = []; y = []
            let k = Double(width) / Double(FaceMeasure.width) * Perspective.px
            let cx = Double(width) / 2, cy = FaceMeasure.eyeL.y * Double(width) / Double(FaceMeasure.width)
            for j in 0..<rows { for i in 0..<cols {
                let p = map((Double(i * step) - cx) / k, (Double(j * step) - cy) / k)
                x.append(Float(p.x * k + cx)); y.append(Float(p.y * k + cy))
            } }
        }

        @inline(__always) func at(_ px: Int, _ py: Int) -> (Float, Float) {
            let i = px / step, j = py / step
            let fx = Float(px % step) / Float(step), fy = Float(py % step) / Float(step)
            let a = j * cols + i, b = a + cols
            func mix(_ v: [Float]) -> Float {
                let top: Float = v[a] * (1 - fx) + v[a + 1] * fx
                let low: Float = v[b] * (1 - fx) + v[b + 1] * fx
                return top * (1 - fy) + low * fy
            }
            return (mix(x), mix(y))
        }
    }

    @inline(__always) private static func weights(_ t: Float) -> (Float, Float, Float, Float) {
        let t2 = t * t, t3 = t2 * t
        let a: Float = -0.5 * t3 + t2 - 0.5 * t
        let b: Float = 1.5 * t3 - 2.5 * t2 + 1
        let c: Float = -1.5 * t3 + 2 * t2 + 0.5 * t
        let d: Float = 0.5 * t3 - 0.5 * t2
        return (a, b, c, d)
    }

    /// Macht ein umgerechnetes Foto wieder so, wie es aus der Kamera kam. Die Augen bleiben, wo sie sind.
    static func restore(_ img: PixelImage, from near: Double) -> PixelImage { warp(img) { target($0, $1, from: near) } }

    /// Verschiebt ein ausgerichtetes Gesicht nach einer Karte
    static func warp(_ img: PixelImage, _ map: (Double, Double) -> (x: Double, y: Double)) -> PixelImage {
        let w = img.w, h = img.h, g = Grid(width: w, height: h, map)
        var out = [UInt8](repeating: 255, count: img.px.count)
        img.px.withUnsafeBufferPointer { s in
            out.withUnsafeMutableBufferPointer { o in
                for y in 0..<h { for x in 0..<w {
                    let (sx, sy) = g.at(x, y)
                    let fx = sx.rounded(.down), fy = sy.rounded(.down)
                    let a = weights(sx - fx), b = weights(sy - fy)
                    let ix = Int(fx), iy = Int(fy)
                    var r: Float = 0, gr: Float = 0, bl: Float = 0
                    for j in -1...2 {
                        let wy = j == -1 ? b.0 : j == 0 ? b.1 : j == 1 ? b.2 : b.3
                        let row = min(h - 1, max(0, iy + j)) * w
                        for i in -1...2 {
                            let k = wy * (i == -1 ? a.0 : i == 0 ? a.1 : i == 1 ? a.2 : a.3)
                            let q = (row + min(w - 1, max(0, ix + i))) * 4
                            r += k * Float(s[q]); gr += k * Float(s[q + 1]); bl += k * Float(s[q + 2])
                        }
                    }
                    let q = (y * w + x) * 4
                    o[q] = UInt8(min(255, max(0, r + 0.5))); o[q + 1] = UInt8(min(255, max(0, gr + 0.5))); o[q + 2] = UInt8(min(255, max(0, bl + 0.5)))
                } }
            }
        }
        return PixelImage(w: w, h: h, px: out)
    }

    /// Halbe Größe, jeweils vier Punkte gemittelt
    static func half(_ img: PixelImage) -> PixelImage {
        let w = img.w / 2, h = img.h / 2
        var out = [UInt8](repeating: 255, count: w * h * 4)
        for y in 0..<h { for x in 0..<w {
            let to: Int = (y * w + x) * 4
            let up: Int = (2 * y * img.w + 2 * x) * 4
            let down: Int = up + img.w * 4
            for c in 0..<3 {
                var sum: Int = 2
                sum += Int(img.px[up + c])
                sum += Int(img.px[up + 4 + c])
                sum += Int(img.px[down + c])
                sum += Int(img.px[down + 4 + c])
                out[to + c] = UInt8(sum / 4)
            }
        } }
        return PixelImage(w: w, h: h, px: out)
    }
}
