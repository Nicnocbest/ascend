import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Vision

// Lernt auf dem Mac, woran man Hosen erkennt: Bildmerkmale von Apples Vision für ein paar tausend Ausschnitte aus Open Images. Es bleiben nur Zahlen, keine Bilder.
setbuf(stdout, nil)
struct Rng: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; let x = (s ^ (s >> 33)) &* 0xff51afd7ed558ccd; return x ^ (x >> 29) } }
struct Box { var id: String, set: String, cls: String, r: CGRect }
func get(_ s: String) async -> Data? {
    guard let u = URL(string: s) else { return nil }
    var r = URLRequest(url: u); r.timeoutInterval = 60
    for _ in 0..<3 { if let (d, a) = try? await URLSession.shared.data(for: r), (a as? HTTPURLResponse)?.statusCode == 200 { return d } }
    return nil
}
let start = Date()
let names = String(decoding: await get("https://storage.googleapis.com/openimages/v5/class-descriptions-boxable.csv") ?? Data(), as: UTF8.self).split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ",", maxSplits: 1).map(String.init) }.filter { $0.count == 2 }
let name = Dictionary(names.map { ($0[0], $0[1]) }, uniquingKeysWith: { a, _ in a })
print("Klassen:", name.count)
let good: Set<String> = ["Trousers", "Jeans"], near: Set<String> = ["Shorts", "Suit", "Human leg", "Sports uniform", "Clothing"]
let bad = ["Shirt", "Jacket", "Dress", "Skirt", "Miniskirt", "Coat", "Sock", "Boot", "Footwear", "High heels", "Towel", "Pillow", "Bed", "Infant bed", "Curtain", "Couch", "Studio couch", "Sofa bed", "Loveseat", "Backpack", "Handbag", "Suitcase", "Luggage and bags", "Plastic bag", "Toilet", "Bathtub", "Sink", "Shower", "Bathroom cabinet", "Toilet paper", "Chair", "Table", "Desk", "Door", "Window", "Cat", "Dog", "Human hand", "Human face", "Human hair", "Human arm", "Human foot", "Television", "Laptop", "Computer keyboard", "Computer mouse", "Bookcase", "Cupboard", "Chest of drawers", "Drawer", "Closet", "Shelf", "Lamp", "Mirror", "Teddy bear", "Hat", "Sun hat", "Fedora", "Scarf", "Glove", "Tie", "Belt", "Umbrella", "Swimwear", "Brassiere", "Mobile phone", "Book", "Houseplant", "Ceiling fan", "Dumbbell", "Bicycle", "Skateboard", "Football", "Tent", "Flag", "Window blind", "Tablecloth"]
var boxes: [Box] = []
for set in ["validation", "test"] {
    let csv = await get("https://storage.googleapis.com/openimages/v5/\(set)-annotations-bbox.csv") ?? Data()
    print(set, csv.count)
    for l in String(decoding: csv, as: UTF8.self).split(whereSeparator: \.isNewline).dropFirst() {
        let f = l.split(separator: ",", omittingEmptySubsequences: false)
        guard f.count >= 12, let c = name[String(f[2])], let a = Double(f[4]), let b = Double(f[5]), let t = Double(f[6]), let u = Double(f[7]) else { continue }
        // Gruppen und Zeichnungen taugen nicht zum Lernen
        if f[10] == "1" || f[11] == "1" { continue }
        boxes.append(Box(id: String(f[0]), set: set, cls: c, r: CGRect(x: a, y: t, width: b - a, height: u - t)))
    }
}
print("Kästen:", boxes.count, Int(Date().timeIntervalSince(start)), "s")
let legs = Dictionary(grouping: boxes.filter { good.contains($0.cls) || near.contains($0.cls) }, by: \.id)
var g = Rng(s: 11), jobs: [(Box, Bool)] = []
var seen = Set<String>()
for b in boxes.filter({ good.contains($0.cls) && $0.r.width * $0.r.height > 0.05 }).sorted(by: { $0.r.width * $0.r.height > $1.r.width * $1.r.height }) where seen.insert(b.id).inserted && jobs.count < 2600 { jobs.append((b, true)) }
print("Hosen:", jobs.count)
for c in bad {
    var n = 0
    for b in boxes.filter({ $0.cls == c && $0.r.width * $0.r.height > 0.05 }).shuffled(using: &g) where n < 60 {
        // Ist auf dem Ausschnitt eine Hose, wäre er falsch beschriftet
        guard !(legs[b.id] ?? []).contains(where: { let i = $0.r.intersection(b.r); return !i.isNull && i.width * i.height > 0.12 * b.r.width * b.r.height }), seen.insert(b.id + c).inserted else { continue }
        jobs.append((b, false)); n += 1
    }
}
print("Ausschnitte:", jobs.count)
let ci = CIContext()
/// Der Ausschnitt mit etwas drumherum, beliebig gedreht, wie man das iPhone eben hält
func cut(_ img: CGImage, _ r: CGRect, _ grow: Double, _ turn: Int, _ light: Double, _ warm: Double) -> CGImage? {
    let w = Double(img.width), h = Double(img.height), side = max(r.width * w, r.height * h) * grow, cx = r.midX * w, cy = r.midY * h
    // Wie der Kamerabildschirm, etwas höher als breit
    let a = side * (grow > 1.2 ? 0.8 : max(0.55, min(1.4, r.width * w / (r.height * h)))), box = CGRect(x: cx - a / 2, y: cy - side / 2, width: a, height: side).intersection(CGRect(x: 0, y: 0, width: w, height: h))
    guard box.width > 60, box.height > 60, let c = img.cropping(to: box) else { return nil }
    var i = CIImage(cgImage: c).oriented([.up, .right, .down, .left][turn])
    i = i.applyingFilter("CIColorControls", parameters: ["inputBrightness": light, "inputContrast": 1, "inputSaturation": 1]).applyingFilter("CITemperatureAndTint", parameters: ["inputNeutral": CIVector(x: 6500, y: 0), "inputTargetNeutral": CIVector(x: warm, y: 0)])
    return ci.createCGImage(i, from: i.extent)
}
struct Row { var hose: Bool, cls: String, id: String, v: [Float] }
// Vision wartet beim Rechnen auf eigene Fäden. In Tasks stehen sich dann alle im Weg, deshalb gewöhnliche Threads.
final class Bag: @unchecked Sendable {
    private let lock = NSLock()
    private var rows: [Row] = [], n = 0
    func add(_ r: [Row]) { lock.withLock { rows += r; n += 1; if n % 200 == 0 { print(n, rows.count, Int(Date().timeIntervalSince(start)), "s") } } }
    var all: [Row] { lock.withLock { rows } }
}
final class Box2: @unchecked Sendable { var d: Data? }
func fetch(_ s: String) -> Data? {
    guard let u = URL(string: s) else { return nil }
    var r = URLRequest(url: u); r.timeoutInterval = 20
    for _ in 0..<2 {
        let done = DispatchSemaphore(value: 0), b = Box2()
        URLSession.shared.dataTask(with: r) { d, a, _ in if (a as? HTTPURLResponse)?.statusCode == 200 { b.d = d }; done.signal() }.resume()
        _ = done.wait(timeout: .now() + 25)
        if let d = b.d { return d }
    }
    return nil
}
let bag = Bag(), queue = OperationQueue()
queue.maxConcurrentOperationCount = 6
// Bunt gemischt, damit auch ein halber Lauf etwas taugt
for (i, (b, hose)) in jobs.shuffled(using: &g).enumerated() {
    queue.addOperation {
        guard Date().timeIntervalSince(start) < 900 else { return }
        var g = Rng(s: UInt64(i) &* 977 &+ 5), out: [Row] = []
        guard let d = fetch("https://s3.amazonaws.com/open-images-dataset/\(b.set)/\(b.id).jpg") else { bag.add([]); return }
        autoreleasepool {
            guard let s = CGImageSourceCreateWithData(d as CFData, nil),
                  let img = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 900] as CFDictionary) else { return }
            for k in 0..<2 {
                guard let c = cut(img, b.r, k == 0 ? Double.random(in: 0.7...1.1, using: &g) : Double.random(in: 1.1...1.7, using: &g), k == 0 ? 0 : Int.random(in: 0...3, using: &g), Double.random(in: -0.12...0.08, using: &g), Double.random(in: 4300...7500, using: &g)) else { continue }
                let f = VNGenerateImageFeaturePrintRequest()
                f.revision = VNGenerateImageFeaturePrintRequestRevision2
                guard (try? VNImageRequestHandler(cgImage: c, options: [:]).perform([f])) != nil, let r = f.results?.first else { continue }
                out.append(Row(hose: hose, cls: b.cls, id: b.id, v: r.data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }))
            }
        }
        bag.add(out)
    }
}
while queue.operationCount > 0, Date().timeIntervalSince(start) < 960 { Thread.sleep(forTimeInterval: 1) }
let rows = bag.all
try FileManager.default.createDirectory(atPath: "out", withIntermediateDirectories: true)
var raw = Data()
for r in rows { r.v.map { Int16(max(-1, min(1, $0 * 4)) * 32767) }.withUnsafeBytes { raw.append(contentsOf: $0) } }
try raw.write(to: URL(fileURLWithPath: "out/x.i16"))
try rows.map { "\($0.hose ? 1 : 0)\t\($0.cls)\t\($0.id)" }.joined(separator: "\n").write(toFile: "out/y.tsv", atomically: true, encoding: .utf8)
print("Fertig:", rows.count, rows.first?.v.count ?? 0, rows.first.map { $0.v.map(abs).max()! } ?? 0, Int(Date().timeIntervalSince(start)), "s")
