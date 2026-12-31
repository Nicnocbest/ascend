import CoreGraphics
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import UIKit
import Vision

/// Schaut sich ein Foto vom Essen an: Strichcode, Nährwerttabelle, dein Kreatin-Becher oder das Essen selbst. Läuft auf dem iPhone, das Foto wird nicht gespeichert.
enum FoodEye {
    struct Seen {
        var code: String?
        var label: (protein: Double, carbs: Double)?
        var foods: [Known] = []
        var cup = false
        /// Damit lernt Ascend deinen Becher
        var print: [Float]?
    }

    static func look(_ data: Data, yes: [Data], no: [Data]) async -> Seen? {
        await Task.detached(priority: .userInitiated) { () -> Seen? in
            guard let i = Img.upright(data, maxSide: 1600) else { return nil }
            let see = VNImageRequestHandler(cgImage: i, options: [:])
            let codes = VNDetectBarcodesRequest(), text = VNRecognizeTextRequest(), what = VNClassifyImageRequest()
            codes.symbologies = [.ean13, .ean8, .upce]
            text.recognitionLevel = .accurate
            text.recognitionLanguages = ["de-DE", "en-US"]
            // Einzeln, damit eins nicht das andere mitreißt
            for r in [codes, text, what] as [VNRequest] { try? see.perform([r]) }
            var out = Seen()
            out.code = codes.results?.compactMap(\.payloadStringValue).first
            let lines = (text.results ?? []).sorted { $0.boundingBox.midY > $1.boundingBox.midY }.compactMap { $0.topCandidates(1).first?.string }
            out.label = FoodText.label(lines)
            let names = (what.results ?? []).filter { $0.confidence > 0.12 }.sorted { $0.confidence > $1.confidence }.map(\.identifier)
            out.foods = Array(Known.seen(names).prefix(4))
            out.print = self.print(i)
            var mine = yes.map(Cup.open)
            if let r = reference { mine.append(r) }
            if let p = out.print { out.cup = Cup.looks(p, yes: mine, no: no.map(Cup.open)) }
            return out
        }.value
    }

    /// Der Becher von dem Foto, das in der App liegt. Es steht nicht im Repo, ohne es lernt Ascend beim ersten Mal.
    private static let reference: [Float]? = Bundle.main.url(forResource: "creatine", withExtension: "jpg", subdirectory: "Produkte")
        .flatMap { try? Data(contentsOf: $0) }.flatMap { Img.upright($0, maxSide: 1600) }.flatMap(print)

    /// Das mittlere Quadrat als Zahlenreihe. Ähnliche Bilder ergeben ähnliche Zahlen.
    private static func print(_ i: CGImage) -> [Float]? {
        let side = Int(Double(min(i.width, i.height)) * 0.8)
        guard let c = i.cropping(to: CGRect(x: (i.width - side) / 2, y: (i.height - side) / 2, width: side, height: side)) else { return nil }
        let r = VNGenerateImageFeaturePrintRequest()
        r.revision = VNGenerateImageFeaturePrintRequestRevision2
        try? VNImageRequestHandler(cgImage: c, options: [:]).perform([r])
        guard let o = r.results?.first, o.elementType == .float else { return nil }
        return Cup.open(o.data)
    }
}

/// Produkte nach Strichcode aus der freien Datenbank Open Food Facts. Dorthin geht nur die Nummer.
enum FoodShop {
    private struct Answer: Decodable {
        struct Product: Decodable {
            struct Nutriments: Decodable {
                var proteins_100g: Double?
                var carbohydrates_100g: Double?
            }
            var product_name: String?
            var product_name_de: String?
            var serving_quantity: Loose?
            var nutriments: Nutriments?
        }
        var product: Product?
    }

    /// Mal als Zahl, mal als Text
    private struct Loose: Decodable {
        var value: Double?
        init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            value = (try? c.decode(Double.self)) ?? (try? c.decode(String.self)).flatMap(Double.init)
        }
    }

    enum Find { case found(Bite), unknown, offline }

    static func find(_ code: String) async -> Find {
        guard code.allSatisfy(\.isNumber), let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(code).json?fields=product_name,product_name_de,serving_quantity,nutriments") else { return .unknown }
        var q = URLRequest(url: url, timeoutInterval: 10)
        q.setValue("Ascend/1.12 (private iOS app)", forHTTPHeaderField: "User-Agent")
        guard let (data, answer) = try? await URLSession.shared.data(for: q) else { return .offline }
        if (answer as? HTTPURLResponse)?.statusCode == 404 { return .unknown }
        guard let p = (try? JSONDecoder().decode(Answer.self, from: data))?.product, let protein = p.nutriments?.proteins_100g, (0...100).contains(protein) else { return .unknown }
        let name = [p.product_name_de, p.product_name].compactMap { $0 }.first { !$0.isEmpty } ?? "Produkt"
        let serving = p.serving_quantity?.value.flatMap { (5...1000).contains($0) ? $0 : nil } ?? 100
        return .found(Bite(name: String(name.prefix(40)), grams: serving, protein100: protein, carbs100: min(100, max(0, p.nutriments?.carbohydrates_100g ?? 0)), step: max(5, (serving / 2).rounded())))
    }
}
