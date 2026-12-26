import CoreGraphics
import CoreVideo
import Foundation
import Vision

// Prüft auf dem Mac, ob Apples Bilderkennung mit unserer Messung zusammenpasst.
func load(_ p: String, _ n: Int) -> CGImage { Img.upright(try! Data(contentsOf: URL(fileURLWithPath: p)), maxSide: n)! }
func save(_ i: CGImage, _ p: String) { try! Img.jpeg(i, 0.92)!.write(to: URL(fileURLWithPath: p)) }
func buffer(_ i: CGImage) -> CVPixelBuffer {
    var b: CVPixelBuffer?
    CVPixelBufferCreate(nil, i.width, i.height, kCVPixelFormatType_32BGRA, [kCVPixelBufferCGBitmapContextCompatibilityKey: true] as CFDictionary, &b)
    CVPixelBufferLockBaseAddress(b!, [])
    let c = CGContext(data: CVPixelBufferGetBaseAddress(b!), width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b!), space: Img.rgb,
                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
    c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height))
    CVPixelBufferUnlockBaseAddress(b!, [])
    return b!
}
let a = CommandLine.arguments
do {
    let r = try await FaceAnalyzer.process(load(a[1], 2000), angle: .front)
    save(r.aligned, "out/face-aligned.jpg")
    save(Img.flip(r.aligned)!, "out/face-flip.jpg")
    print("Gesicht: Augen \(r.metrics.eyes.map { Num.de($0) } ?? "nil"), Haut \(r.metrics.skin.map { Num.de($0) } ?? "nil"), Haare \(r.metrics.hair.map { Num.de($0) } ?? "nil") cm, Licht \(r.metrics.light.map { Num.de($0) } ?? "nil"), \(r.aligned.width)x\(r.aligned.height)")
} catch { print("Gesicht FEHLER:", error) }
do {
    let r = try await SkinAnalyzer.process(load(a[1], 4032))
    save(r.aligned, "out/skin-aligned.jpg")
    print("Haut: Rötung \(Num.de(r.scan.red, 1)) (\(r.scan.tone.label)), gleichmäßig \(r.scan.even), scharf \(r.scan.sharp), Pickel \(r.scan.count(.pimple)), Bereiche \(r.scan.count(.patch)), Mitesser \(r.scan.clogged) (dunkel \(r.scan.count(.pore)), hell \(r.scan.count(.bump))), Stirn frei \(Num.de(r.scan.forehead ?? -1, 2)), Stellen \(r.scan.zones.mapValues { Num.de($0, 1) })")
} catch { print("Haut FEHLER:", error) }
for p in a.dropFirst(2) {
    let i = load(p, 1920), b = buffer(i)
    let q = VNDetectHumanBodyPoseRequest()
    do { try VNImageRequestHandler(cvPixelBuffer: b, orientation: .up, options: [:]).perform([q]) } catch { print("Körper FEHLER:", error); continue }
    guard let o = q.results?.first else { print("Körper: niemand erkannt", p); continue }
    let j = BodyAnalyzer.joints(o, width: Double(i.width), height: Double(i.height))
    print(p, "\(i.width)x\(i.height)", "Augen", j.eyes.map { "\(Int($0.x)),\(Int($0.y))" } ?? "-", "Schultern", j.shoulders.map { "\(Int($0.x)),\(Int($0.y))" } ?? "-", "Hüfte", j.hips.map { "\(Int($0.x)),\(Int($0.y))" } ?? "-", "Knöchel", j.ankles.map { "\(Int($0.x)),\(Int($0.y))" } ?? "-")
    if let f = BodyAnalyzer.measure(b, height: 170, side: false) {
        print("  Körper: Schultern \(f.metrics?.shoulders.map { Num.de($0, 1) } ?? "-"), Brust \(f.metrics?.chest.map { Num.de($0, 1) } ?? "-"), Oberarm \(f.metrics?.arm.map { Num.de($0, 1) } ?? "-"), Umriss \(f.outline.count / 2) Punkte")
        try? JSONEncoder().encode(f.outline).write(to: URL(fileURLWithPath: "out/" + URL(fileURLWithPath: p).deletingPathExtension().lastPathComponent + "-outline.json"))
    } else { print("  Körper: keine Messung") }
}
