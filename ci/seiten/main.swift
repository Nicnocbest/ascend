// Prüft auf einem Mac an freien Fotos, ob Kopf und Blickrichtung gefunden werden
import CoreGraphics
import Foundation
let out = CommandLine.arguments[1]
for path in CommandLine.arguments.dropFirst(2) {
    guard let d = FileManager.default.contents(atPath: path), let i = Img.upright(d, maxSide: 1600) else { print(path, "nicht lesbar"); continue }
    let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent, f = ProfileFinder.find(i)
    print(name, i.width, i.height, f.map { "\($0.side?.rawValue ?? "?") \(Int($0.x)) \(Int($0.y)) \(Int($0.wide))" } ?? "nichts")
    guard let f else { continue }
    let k = 384 / f.wide
    if let c = Img.draw(i, width: 384, height: 510, CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: -f.x * k, ty: -f.y * k)), let j = Img.jpeg(c, 0.8) {
        try? j.write(to: URL(fileURLWithPath: "\(out)/\(name)-\(f.side?.rawValue ?? "unklar").jpg"))
    }
}
