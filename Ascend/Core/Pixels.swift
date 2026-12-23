import Foundation

struct Pt: Equatable, Codable {
    var x: Double
    var y: Double
    static func + (l: Pt, r: Pt) -> Pt { Pt(x: l.x + r.x, y: l.y + r.y) }
    static func - (l: Pt, r: Pt) -> Pt { Pt(x: l.x - r.x, y: l.y - r.y) }
    static func * (l: Pt, r: Double) -> Pt { Pt(x: l.x * r, y: l.y * r) }
    var length: Double { (x * x + y * y).squareRoot() }
}

/// RGBA, 8 Bit, y nach unten
struct PixelImage {
    let w: Int
    let h: Int
    var px: [UInt8]

    init(w: Int, h: Int, px: [UInt8]) {
        precondition(px.count == w * h * 4)
        self.w = w; self.h = h; self.px = px
    }
}

/// 0…255, y nach unten
struct Mask {
    let w: Int
    let h: Int
    var px: [UInt8]

    @inline(__always) func on(_ x: Int, _ y: Int) -> Bool {
        x >= 0 && y >= 0 && x < w && y < h && px[y * w + x] > 127
    }
}

enum Lab {
    private static let linear: [Float] = (0..<256).map { i in
        let c = Float(i) / 255
        return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    @inline(__always) private static func f(_ t: Float) -> Float {
        t > 0.008856 ? cbrtf(t) : 7.787 * t + 16 / 116
    }

    /// sRGB nach CIELAB (D65)
    @inline(__always) static func from(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> (l: Float, a: Float, b: Float) {
        let R = linear[Int(r)], G = linear[Int(g)], B = linear[Int(b)]
        let x = f((0.4124564 * R + 0.3575761 * G + 0.1804375 * B) / 0.95047)
        let y = f(0.2126729 * R + 0.7151522 * G + 0.0721750 * B)
        let z = f((0.0193339 * R + 0.1191920 * G + 0.9503041 * B) / 1.08883)
        return (116 * y - 16, 500 * (x - y), 200 * (y - z))
    }
}

/// Weichzeichner, der nur Pixel innerhalb der Maske mischt
enum Blur {
    static func box(_ v: [Float], _ w: Int, _ h: Int, radius r: Int) -> [Float] {
        guard r > 0 else { return v }
        var tmp = [Float](repeating: 0, count: w * h)
        var out = tmp
        var pre = [Float](repeating: 0, count: max(w, h) + 1)
        for y in 0..<h {
            for x in 0..<w { pre[x + 1] = pre[x] + v[y * w + x] }
            for x in 0..<w {
                let a = max(0, x - r), b = min(w, x + r + 1)
                tmp[y * w + x] = (pre[b] - pre[a]) / Float(2 * r + 1)
            }
        }
        for x in 0..<w {
            for y in 0..<h { pre[y + 1] = pre[y] + tmp[y * w + x] }
            for y in 0..<h {
                let a = max(0, y - r), b = min(h, y + r + 1)
                out[y * w + x] = (pre[b] - pre[a]) / Float(2 * r + 1)
            }
        }
        return out
    }

    static func masked(_ v: [Float], _ m: [Float], _ w: Int, _ h: Int, radius r: Int) -> [Float] {
        var vm = v
        for i in vm.indices { vm[i] *= m[i] }
        let a = box(box(vm, w, h, radius: r), w, h, radius: r)
        let b = box(box(m, w, h, radius: r), w, h, radius: r)
        var out = a
        for i in out.indices { out[i] = b[i] > 0.02 ? a[i] / b[i] : 0 }
        return out
    }
}
