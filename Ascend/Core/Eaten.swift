import Foundation

/// Etwas, das du gegessen hast. Gezählt wird nur Eiweiß, keine Kalorien.
struct Eaten: Codable, Equatable, Identifiable {
    var id = UUID()
    var day: Day
    var at: Date
    var items: [Bite]
    var protein: Double { items.reduce(0) { $0 + $1.protein } }
    var carbs: Double { items.reduce(0) { $0 + $1.carbs } }
    var name: String { items.map(\.name).joined(separator: ", ") }
}

/// Ein Teil davon mit seiner Menge
struct Bite: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var grams: Double
    /// Je 100 g
    var protein100: Double
    var carbs100: Double
    /// So viel ändert ein Tipp auf Plus oder Minus
    var step: Double
    var protein: Double { grams * protein100 / 100 }
    var carbs: Double { grams * carbs100 / 100 }
}

/// Übliche Lebensmittel, so wie man sie isst: Nudeln und Reis gekocht, Fleisch gebraten. Gerundete Durchschnittswerte.
struct Known: Equatable {
    var name: String
    /// Wörter, an denen es im Text zu erkennen ist, klein geschrieben
    var words: [String]
    /// Wörter, mit denen die Bilderkennung vom iPhone es benennt
    var seen: [String]
    var protein: Double
    var carbs: Double
    /// Gramm von einem Stück oder einer Portion
    var portion: Double
    /// Gramm einer Scheibe, falls man es so isst
    var slice: Double? = nil

    init(_ name: String, _ protein: Double, _ carbs: Double, _ portion: Double, slice: Double? = nil, _ words: [String], seen: [String] = []) {
        (self.name, self.protein, self.carbs, self.portion, self.slice, self.words, self.seen) = (name, protein, carbs, portion, slice, words, seen)
    }

    func bite(_ grams: Double? = nil) -> Bite { Bite(name: name, grams: grams ?? portion, protein100: protein, carbs100: carbs, step: max(5, portion / 2)) }

    static let all: [Known] = [
        Known("Ei", 13, 1, 55, ["ei", "eier", "spiegelei", "rührei", "ruehrei", "omelett", "omelette"], seen: ["scrambledeggs", "yolk", "souffle", "egg", "omelet", "omelette"]),
        Known("Hähnchen", 29, 0, 150, ["hähnchen", "haehnchen", "hühnchen", "huhn", "chicken", "hähnchenbrust", "nuggets"], seen: ["rotisserie", "teriyaki", "satay", "chicken", "poultry"]),
        Known("Pute", 28, 0, 150, ["pute", "putenbrust", "truthahn"], seen: ["turkey"]),
        Known("Steak", 28, 0, 180, ["steak", "rind", "rindfleisch", "rumpsteak"], seen: ["steak", "beef"]),
        Known("Hackfleisch", 25, 0, 125, ["hackfleisch", "hack", "bolognese", "frikadelle", "frikadellen"], seen: ["meatball"]),
        Known("Schwein", 26, 0, 150, ["schwein", "schnitzel", "kotelett"], seen: ["spareribs", "pork", "schnitzel"]),
        Known("Wurst", 13, 2, 100, slice: 15, ["wurst", "würstchen", "bratwurst", "salami", "currywurst"], seen: ["pepperoni", "sausage", "hotdog", "salami"]),
        Known("Schinken", 20, 1, 40, slice: 20, ["schinken", "aufschnitt", "putenaufschnitt"], seen: ["ham", "bacon"]),
        Known("Lachs", 22, 0, 130, ["lachs"], seen: ["salmon"]),
        Known("Thunfisch", 25, 0, 110, ["thunfisch", "tuna"], seen: ["tuna"]),
        Known("Fisch", 20, 0, 150, ["fisch", "forelle", "seelachs"], seen: ["trout", "seabass", "snapper", "sardine", "mackerel", "anchovy", "tempura", "fish", "seafood"]),
        Known("Fischstäbchen", 13, 18, 150, ["fischstäbchen"]),
        Known("Garnelen", 20, 0, 100, ["garnelen", "shrimps"], seen: ["shellfishprepared", "shellfish", "lobster", "shrimp", "prawn"]),
        Known("Tofu", 14, 2, 150, ["tofu"], seen: ["tofu"]),
        Known("Skyr", 11, 4, 200, ["skyr"]),
        Known("Magerquark", 12, 4, 250, ["quark", "magerquark"]),
        Known("Joghurt", 4, 5, 150, ["joghurt", "jogurt", "yoghurt", "yogurt"], seen: ["yogurt", "yoghurt"]),
        Known("Griechischer Joghurt", 6, 4, 150, ["griechischer joghurt"]),
        Known("Hüttenkäse", 12, 3, 200, ["hüttenkäse", "körniger frischkäse"]),
        Known("Frischkäse", 6, 4, 30, ["frischkäse"]),
        Known("Milch", 3.4, 5, 250, ["milch", "kakao"], seen: ["milkshake", "milk"]),
        Known("Käse", 25, 0, 60, slice: 30, ["käse", "gouda", "emmentaler", "cheddar"], seen: ["cheese"]),
        Known("Mozzarella", 18, 1, 125, ["mozzarella"], seen: ["caprese", "mozzarella"]),
        Known("Feta", 15, 1, 75, ["feta", "hirtenkäse"], seen: ["feta"]),
        Known("Proteinpulver", 78, 7, 30, ["proteinpulver", "whey", "eiweißpulver", "proteinshake", "eiweißshake", "protein shake"]),
        Known("Proteinriegel", 33, 35, 50, ["proteinriegel", "eiweißriegel"]),
        Known("Brot", 8, 45, 100, slice: 50, ["brot", "vollkornbrot", "toast", "toastbrot", "stulle"], seen: ["bruschetta", "matzo", "bakedgoods", "bread", "toast"]),
        Known("Brötchen", 9, 52, 60, ["brötchen", "semmel", "baguette"], seen: ["bagel", "scone", "baguette", "bun"]),
        Known("Brezel", 9, 52, 85, ["brezel", "laugenstange"], seen: ["pretzel"]),
        Known("Croissant", 8, 45, 60, ["croissant"], seen: ["croissant"]),
        Known("Nudeln", 5.5, 30, 250, ["nudeln", "pasta", "spaghetti", "penne", "makkaroni"], seen: ["ramen", "stirfry", "dumpling", "gyoza", "wonton", "pierogi", "pasta", "spaghetti", "noodle", "noodles", "macaroni"]),
        Known("Lasagne", 8, 13, 350, ["lasagne"], seen: ["lasagna"]),
        Known("Reis", 2.7, 28, 200, ["reis"], seen: ["risotto", "biryani", "paella", "quinoa", "rice"]),
        Known("Milchreis", 3.5, 18, 250, ["milchreis"]),
        Known("Kartoffeln", 2, 16, 250, ["kartoffel", "kartoffeln", "kartoffelbrei"], seen: ["casserole", "potato"]),
        Known("Pommes", 3.5, 38, 150, ["pommes", "fritten"], seen: ["fries"]),
        Known("Chips", 6, 50, 50, ["chips"], seen: ["nachos", "popcorn", "chip", "crisps"]),
        Known("Couscous", 4, 23, 200, ["couscous", "bulgur"], seen: ["couscous"]),
        Known("Haferflocken", 13, 59, 60, ["haferflocken", "porridge", "oats", "oatmeal", "haferbrei"], seen: ["oatmeal", "porridge"]),
        Known("Müsli", 10, 60, 70, ["müsli", "granola"], seen: ["granola", "muesli"]),
        Known("Cornflakes", 7, 84, 40, ["cornflakes", "cereals"], seen: ["cereal"]),
        Known("Linsen", 8, 16, 200, ["linsen", "linsensuppe"], seen: ["lentil"]),
        Known("Bohnen", 7, 14, 200, ["bohnen", "kidneybohnen", "chili"], seen: ["edamame", "bean", "beans"]),
        Known("Kichererbsen", 7, 17, 200, ["kichererbsen", "falafel"], seen: ["chickpea", "falafel"]),
        Known("Hummus", 7, 12, 60, ["hummus"], seen: ["hummus"]),
        Known("Erbsen", 5.5, 11, 100, ["erbsen"], seen: ["pea", "peas"]),
        Known("Mais", 3, 17, 100, ["mais"], seen: ["corn"]),
        Known("Brokkoli", 3, 3, 150, ["brokkoli", "broccoli"], seen: ["broccoli"]),
        Known("Gemüse", 2, 5, 150, ["gemüse", "möhre", "möhren", "karotte", "karotten", "paprika", "zucchini", "spinat", "blumenkohl"], seen: ["asparagus", "eggplant", "beet", "celery", "onion", "pumpkin", "artichoke", "leek", "pepperveggie", "bellpepper", "vegetable", "carrot", "zucchini", "cauliflower", "spinach"]),
        Known("Tomate", 1, 3, 80, ["tomate", "tomaten"], seen: ["tomato"]),
        Known("Gurke", 0.6, 2, 150, slice: 8, ["gurke"], seen: ["cucumber"]),
        Known("Salat", 1.3, 3, 120, ["salat"], seen: ["coleslaw", "arugula", "tabbouleh", "salad", "lettuce"]),
        Known("Pilze", 3, 1, 100, ["pilze", "champignons"], seen: ["mushroom"]),
        Known("Avocado", 2, 2, 80, ["avocado", "guacamole"], seen: ["avocado", "guacamole"]),
        Known("Banane", 1.1, 21, 120, ["banane", "bananen"], seen: ["banana"]),
        Known("Apfel", 0.3, 12, 150, ["apfel", "äpfel"], seen: ["apple"]),
        Known("Orange", 1, 9, 150, ["orange", "orangen", "mandarine", "mandarinen"], seen: ["oranges", "mandarine", "grapefruit", "orange", "tangerine", "mandarin"]),
        Known("Trauben", 0.7, 16, 125, ["trauben", "weintrauben"], seen: ["grape", "grapes"]),
        Known("Beeren", 1, 7, 125, ["beeren", "erdbeeren", "blaubeeren", "heidelbeeren", "himbeeren"], seen: ["berry", "strawberry", "blueberry", "raspberry", "blackberry"]),
        Known("Obst", 0.7, 12, 150, ["obst", "birne", "mango", "kiwi", "ananas", "melone", "pfirsich"], seen: ["cherry", "plum", "papaya", "nectarine", "apricot", "pomegranate", "cantaloupe", "honeydew", "passionfruit", "persimmon", "fruit", "pear", "mango", "kiwi", "pineapple", "watermelon", "melon", "peach"]),
        Known("Nüsse", 20, 12, 30, ["nüsse", "mandeln", "cashews", "walnüsse", "erdnüsse", "studentenfutter"], seen: ["pecan", "macadamia", "nut", "nuts", "almond", "cashew", "walnut", "peanut", "pistachio"]),
        Known("Erdnussbutter", 25, 13, 20, ["erdnussbutter", "erdnussmus"], seen: ["peanutbutter"]),
        Known("Pizza", 11, 30, 350, slice: 110, ["pizza"], seen: ["pizza"]),
        Known("Burger", 13, 20, 220, ["burger", "hamburger", "cheeseburger"], seen: ["hamburger", "burger", "cheeseburger"]),
        Known("Döner", 11, 19, 380, ["döner", "doener", "kebab", "dürüm"], seen: ["souvlaki", "kebab", "gyro", "shawarma"]),
        Known("Wrap", 9, 25, 250, ["wrap", "burrito", "taco"], seen: ["tortilla", "quesadilla", "pita", "naan", "burrito", "wrap", "taco"]),
        Known("Belegtes Brot", 11, 32, 150, ["sandwich", "belegtes brötchen", "belegtes brot"], seen: ["sandwich"]),
        Known("Sushi", 6, 28, 200, ["sushi"], seen: ["sushi"]),
        Known("Suppe", 3, 7, 350, ["suppe", "eintopf"], seen: ["soup", "stew"]),
        Known("Curry", 8, 8, 300, ["curry"], seen: ["curry"]),
        Known("Pfannkuchen", 7, 28, 150, ["pfannkuchen", "pancakes", "waffel", "waffeln"], seen: ["pancake", "waffle", "crepe"]),
        Known("Schokolade", 7, 54, 25, ["schokolade", "schoko", "nutella"], seen: ["chocolate"]),
        Known("Kuchen", 5, 48, 100, ["kuchen", "torte", "muffin", "donut", "berliner"], seen: ["cheesecake", "brownie", "tiramisu", "strudel", "fruitcake", "cake", "muffin", "donut", "doughnut", "pie", "cupcake", "pastry"]),
        Known("Kekse", 6, 66, 40, ["keks", "kekse", "plätzchen"], seen: ["biscotti", "gingerbread", "cookie", "biscuit"]),
        Known("Eis", 3.5, 24, 100, ["eis", "eiscreme"], seen: ["frozendessert", "popsicle", "icecream", "gelato"]),
        Known("Süßigkeiten", 4, 77, 40, ["süßigkeiten", "gummibärchen", "bonbons"], seen: ["lollipop", "marshmallow", "caramel", "taffy", "jello", "candy", "gummy"]),
        Known("Saft", 0.5, 10, 250, ["saft", "orangensaft", "apfelsaft", "smoothie"], seen: ["juice", "smoothie"]),
        Known("Limo", 0, 10, 330, ["cola", "limo", "fanta", "sprite", "eistee"], seen: ["soda", "cola"]),
    ]

    /// Was die Bilderkennung sagt, das Sicherste zuerst. „ice_cream“ und „bell_pepper“ stehen als ein Wort oder einzeln in der Liste.
    static func seen(_ labels: [String]) -> [Known] {
        var out: [Known] = []
        // Klingt nach Essen, ist aber keins
        let not: Set = ["coffee_bean", "easter_egg", "puffer_fish", "rice_field"]
        for l in labels.map({ $0.lowercased() }) where !not.contains(l) {
            let parts = l.split(whereSeparator: { "_ -".contains($0) }).map(String.init), whole = parts.joined()
            let k = all.first { $0.seen.contains(whole) } ?? all.first { k in k.seen.contains { parts.contains($0) } }
            if let k, !out.contains(k) { out.append(k) }
        }
        return out
    }
}

/// Versteht, was du schreibst: „2 Eier, 200 g Skyr und eine Banane“
enum FoodText {
    struct Read: Equatable {
        var bites: [Bite] = []
        var creatine = false
        /// Damit konnte Ascend nichts anfangen
        var unknown: [String] = []
    }

    private static let numbers = ["ein": 1.0, "eine": 1, "einen": 1, "einem": 1, "einer": 1, "zwei": 2, "drei": 3, "vier": 4, "fünf": 5, "sechs": 6, "halbe": 0.5, "halber": 0.5, "halbes": 0.5, "halben": 0.5, "½": 0.5, "¼": 0.25, "¾": 0.75]

    static func read(_ text: String) -> Read {
        var out = Read(), t = " " + text.lowercased().replacingOccurrences(of: "\n", with: ",") + " "
        // 1,5 ist eine Zahl und keine Aufzählung
        t = t.replacingOccurrences(of: "(\\d),(\\d)", with: "$1.$2", options: .regularExpression)
        for w in [" und ", " mit ", " dazu ", " plus ", " sowie "] { t = t.replacingOccurrences(of: w, with: ",") }
        for raw in t.split(whereSeparator: { ",;+&".contains($0) }) {
            let part = raw.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ".!?")))
            if part.isEmpty { continue }
            if part.contains("kreatin") || part.contains("creatin") { out.creatine = true; continue }
            if let b = bite(part) { out.bites.append(b) } else { out.unknown.append(part) }
        }
        return out
    }

    private static func bite(_ part: String) -> Bite? {
        // 200g heißt 200 g
        let spaced = part.replacingOccurrences(of: "(\\d)([a-zäöü½])", with: "$1 $2", options: .regularExpression).replacingOccurrences(of: "(\\d) ?x ", with: "$1 ", options: .regularExpression)
        let words = spaced.split(separator: " ").map(String.init)
        guard let k = food(words) else { return nil }
        var n: Double?, unit: Double?, exact = false
        for (i, w) in words.enumerated() {
            if n == nil, let v = Double(w) ?? numbers[w] { n = v; continue }
            guard unit == nil, !k.words.contains(w) else { continue }
            switch w {
            case "g", "gramm", "gr", "ml": if n != nil { unit = 1; exact = true }
            case "kg", "l", "liter", "kilo": if n != nil { unit = 1000; exact = true }
            case "el", "esslöffel": unit = 15
            case "tl", "teelöffel": unit = 5
            case "scheibe", "scheiben", "stück", "stücke", "stücken": unit = k.slice ?? k.portion
            case "glas", "tasse", "becher": unit = k.name == "Milch" || k.name == "Saft" || k.name == "Limo" ? 250 : k.portion
            case "handvoll": unit = min(30, k.portion)
            default: _ = i
            }
        }
        let grams = (n ?? 1) * (unit ?? k.portion)
        // Vertippt: 5 kg Reis isst niemand
        return k.bite(min(exact ? 2000 : 3000, max(1, grams)))
    }

    /// Das längste passende Wort gewinnt, damit aus Milchreis nicht Milch wird
    private static func food(_ words: [String]) -> Known? {
        let line = words.joined(separator: " ")
        var best: (Known, Int)?
        for k in Known.all {
            for w in k.words {
                let hit = w.contains(" ") ? line.contains(w) : w.count < 5 ? words.contains(w) : words.contains { $0.contains(w) }
                // Genau das Wort zählt mehr als ein Stück davon
                let worth = w.count * 2 + (words.contains(w) ? 1 : 0)
                if hit, worth > (best?.1 ?? 0) { best = (k, worth) }
            }
        }
        // Kurze Wörter am Ende: „Vollkornreis“, „Schafskäse“
        return best?.0 ?? Known.all.first { k in k.words.contains { w in (4...4).contains(w.count) && words.contains { $0.hasSuffix(w) } } }
    }

    // MARK: Packung

    /// Eiweiß und Kohlenhydrate je 100 g aus der Nährwerttabelle. lines: erkannte Zeilen von oben nach unten.
    static func label(_ lines: [String]) -> (protein: Double, carbs: Double)? {
        func value(_ names: [String]) -> Double? {
            for (i, l) in lines.enumerated() where names.contains(where: { l.lowercased().contains($0) }) {
                // Der Wert steht dahinter oder in der nächsten Zeile
                for s in [l, i + 1 < lines.count ? lines[i + 1] : ""] {
                    guard let r = s.range(of: "\\d{1,2}([.,]\\d{1,2})?\\s*g", options: [.regularExpression, .caseInsensitive]) else { continue }
                    let n = s[r].replacingOccurrences(of: ",", with: ".").filter { $0.isNumber || $0 == "." }
                    if let v = Double(n), v <= 100 { return v }
                }
            }
            return nil
        }
        guard let p = value(["eiweiß", "eiweiss", "protein"]) else { return nil }
        return (p, value(["kohlenhydrate", "carbohydrate"]) ?? 0)
    }
}

/// Was dir das Essen fürs Training bringt. Kein Essen ist hier schlecht.
enum FoodWorth {
    struct Word: Equatable { var title: String; var text: String; var strong: Bool }

    /// Ab so viel Eiweiß zählt eine Mahlzeit für die Muskeln
    static let enough = 20.0

    static func of(protein p: Double, carbs c: Double, trained: Bool, ahead: Bool, avoid: Set<FoodKind>) -> Word {
        if p >= enough {
            let t = trained ? "Genau richtig nach dem Training. Daraus bauen deine Muskeln auf." : ahead && c >= 30 ? "Eiweiß für die Muskeln und Energie fürs Training. Lass davor ein bis zwei Stunden Zeit." : "So viel Eiweiß in einer Mahlzeit bringt deinen Muskeln richtig was."
            return Word(title: "Stark für deine Muskeln", text: t, strong: true)
        }
        if p >= 10 { return Word(title: "Gut fürs Training", text: "Ein ordentliches Stück Eiweiß. Mit \(idea(avoid)) dazu wird eine volle Muskel-Mahlzeit daraus.", strong: true) }
        if c >= 20 {
            return Word(title: "Gute Energie", text: ahead ? "Passt gut vor dem Training. Für die Muskeln nimm danach \(idea(avoid)) dazu." : "Das füllt deine Speicher auf. Für die Muskeln passt \(idea(avoid)) dazu.", strong: false)
        }
        return Word(title: "Passt dazu", text: "Eiweiß ist hier kaum drin. Mit \(idea(avoid)) dazu haben auch deine Muskeln etwas davon.", strong: false)
    }

    private static func idea(_ avoid: Set<FoodKind>) -> String {
        let all: [(String, FoodKind?)] = [("Skyr", .milk), ("Eiern", .egg), ("Thunfisch", .fish), ("Tofu", .soy), ("Linsen", nil)]
        return all.first { $0.1.map { !avoid.contains($0) } ?? true }!.0
    }

    /// Mahlzeiten von heute mit genug Eiweiß. Was in derselben Stunde kommt, gehört zusammen.
    static func meals(_ e: [Eaten]) -> Int {
        var groups: [(Date, Double)] = []
        for x in e.sorted(by: { $0.at < $1.at }) {
            if let l = groups.last, x.at.timeIntervalSince(l.0) < 3600 { groups[groups.count - 1].1 += x.protein } else { groups.append((x.at, x.protein)) }
        }
        return groups.filter { $0.1 >= enough }.count
    }
}

/// Erkennt deinen Kreatin-Becher wieder. Jedes „Ja“ macht es sicherer.
enum Cup {
    /// Abstand zweier Bilder, 0 heißt gleich
    static func distance(_ a: [Float], _ b: [Float]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return .infinity }
        func long(_ v: [Float]) -> Float { v.reduce(Float(0)) { $0 + $1 * $1 }.squareRoot() }
        let la = max(long(a), 1e-9), lb = max(long(b), 1e-9)
        var sum: Float = 0
        for i in a.indices {
            let d = a[i] / la - b[i] / lb
            sum += d * d
        }
        return Double(sum.squareRoot())
    }

    static let close = 0.8

    /// Sieht es aus wie einer deiner Becher, und nicht noch mehr wie etwas, zu dem du Nein gesagt hast?
    static func looks(_ v: [Float], yes: [[Float]], no: [[Float]]) -> Bool {
        guard let y = yes.map({ distance(v, $0) }).min(), y < close else { return false }
        return y < (no.map { distance(v, $0) }.min() ?? .infinity)
    }

    static func pack(_ v: [Float]) -> Data { v.withUnsafeBufferPointer { Data(buffer: $0) } }
    static func open(_ d: Data) -> [Float] { d.withUnsafeBytes { r in (0..<r.count / 4).map { r.loadUnaligned(fromByteOffset: $0 * 4, as: Float.self) } } }
}
