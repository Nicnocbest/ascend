import CoreGraphics
import Foundation
import ImageIO
import Vision

// Einmaliger Versuch auf dem Mac: Erkennt Apples Bilderkennung Hosen, und wie sicher? Die Bilder kommen aus Wikimedia Commons und werden nicht gespeichert.
struct Shot: Codable { var group: String, title: String, labels: [String: Double], print: [Float] }
setbuf(stdout, nil)
let all = try VNClassifyImageRequest().supportedIdentifiers()
print("Begriffe:", all.count)
let words = ["jean", "pant", "trouser", "cloth", "denim", "short", "leg", "garment", "textile", "fabric", "skirt", "sweat", "sock", "towel", "bed", "pajama", "legging", "suit", "uniform", "wear", "shirt", "jacket", "coat", "shoe", "carpet", "rug", "curtain", "blanket", "laundry", "wardrobe", "closet", "dress"]
print(all.filter { l in words.contains { l.contains($0) } }.sorted().joined(separator: ", "))

func get(_ s: String) async -> Data? {
    guard let u = URL(string: s) else { return nil }
    var r = URLRequest(url: u); r.setValue("AscendTest/1.0 (github.com/Nicnocbest/ascend)", forHTTPHeaderField: "User-Agent"); r.timeoutInterval = 20
    return try? await URLSession.shared.data(for: r).0
}
let groups: [(String, [String])] = [
    ("hose", ["Jeans", "Trousers", "Blue jeans", "Sweatpants", "Cargo pants", "Black trousers", "Chinos", "Track pants", "Jogging pants", "Trousers for men", "Levi's jeans", "Denim trousers", "Pants", "People wearing jeans"]),
    ("shorts", ["Shorts", "Denim shorts", "Bermuda shorts"]),
    ("nichts", ["T-shirts", "Shirts", "Sweaters", "Hoodies", "Jackets", "Towels", "Blankets", "Unmade beds", "Beds", "Pillows", "Carpets", "Curtains", "Bathrooms", "Bedrooms", "Backpacks", "Socks", "Shoes", "Wardrobes", "Laminate flooring", "Wooden floors", "Walls", "Desks", "Hands", "Computer keyboards", "Dumbbells", "Bookcases", "Laundry", "Scarves", "Skirts"]),
]
var out: [Shot] = []
for (g, cats) in groups {
    for c in cats {
        let q = "https://commons.wikimedia.org/w/api.php?action=query&generator=categorymembers&gcmtitle=Category:\(c)&gcmtype=file&gcmlimit=30&prop=imageinfo&iiprop=url%7Cmime&iiurlwidth=640&format=json".replacingOccurrences(of: " ", with: "_")
        guard let d = await get(q), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let pages = (j["query"] as? [String: Any])?["pages"] as? [String: [String: Any]] else { print("nichts:", c); continue }
        var n = 0
        for p in pages.values.sorted(by: { ($0["title"] as? String ?? "") < ($1["title"] as? String ?? "") }) where n < (g == "hose" ? 16 : 8) {
            guard let i = (p["imageinfo"] as? [[String: Any]])?.first, i["mime"] as? String == "image/jpeg", let u = i["thumburl"] as? String, let data = await get(u),
                  let s = CGImageSourceCreateWithData(data as CFData, nil), let img = CGImageSourceCreateImageAtIndex(s, 0, nil) else { continue }
            let a = VNClassifyImageRequest(), f = VNGenerateImageFeaturePrintRequest()
            guard (try? VNImageRequestHandler(cgImage: img, options: [:]).perform([a, f])) != nil else { continue }
            var labels: [String: Double] = [:]
            for o in (a.results ?? []) where o.confidence > 0.02 { labels[o.identifier] = Double(o.confidence) }
            var v: [Float] = []
            if let r = f.results?.first { v = r.data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) } }
            out.append(Shot(group: g, title: c + " / " + (p["title"] as? String ?? ""), labels: labels, print: v)); n += 1
        }
        print(g, c, n)
    }
}
try FileManager.default.createDirectory(atPath: "out", withIntermediateDirectories: true)
try JSONEncoder().encode(out).write(to: URL(fileURLWithPath: "out/hose.json"))
print("Bilder:", out.count)
