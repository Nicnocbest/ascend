import Foundation

/// Lebensmittel, die jemand vielleicht nicht isst oder nicht verträgt
enum FoodKind: String, Codable, CaseIterable, Identifiable {
    case meat, fish, milk, egg, nuts, gluten, soy
    var id: String { rawValue }

    var label: String {
        switch self {
        case .meat: return "Fleisch"
        case .fish: return "Fisch"
        case .milk: return "Milchprodukte"
        case .egg: return "Eier"
        case .nuts: return "Nüsse"
        case .gluten: return "Gluten"
        case .soy: return "Soja"
        }
    }

    /// Wo es in den Vorschlägen drinsteckt
    var note: String {
        switch self {
        case .meat: return "Rind, Hähnchen und Pute"
        case .fish: return "Auch Thunfisch aus der Dose"
        case .milk: return "Milch, Käse, Quark und Joghurt"
        case .egg: return "Rührei, Omelett und gekochte Eier"
        case .nuts: return "Auch Erdnüsse"
        case .gluten: return "Brot, Nudeln und Haferflocken"
        case .soy: return "Tofu und Sojadrink"
        }
    }
}

enum Meal: String, Codable, CaseIterable, Identifiable {
    case breakfast, lunch, snack, dinner
    var id: String { rawValue }

    var label: String {
        switch self {
        case .breakfast: return "Frühstück"
        case .lunch: return "Mittagessen"
        case .snack: return "Zwischendurch"
        case .dinner: return "Abendessen"
        }
    }

    /// Übliche Uhrzeit in Stunden
    var usual: Double {
        switch self {
        case .breakfast: return 7.5
        case .lunch: return 13
        case .snack: return 16
        case .dinner: return 19
        }
    }

    /// Bis zu dieser Stunde ist die Mahlzeit noch dran
    var until: Double {
        switch self {
        case .breakfast: return 10
        case .lunch: return 15
        case .snack: return 18
        case .dinner: return 24
        }
    }

    /// So viel Eiweiß soll ein Vorschlag haben, in Gramm
    var protein: ClosedRange<Int> { self == .snack ? 15...25 : 25...40 }
}

/// Eine Zutat. Das Eiweiß gilt so, wie man sie abmisst: Nudeln, Reis, Couscous und rote Linsen trocken, Fleisch und Fisch roh, Dosen abgetropft.
struct Food: Hashable {
    /// Was im Laden beieinandersteht, in dieser Reihenfolge auch auf dem Einkaufszettel
    enum Shelf: Int { case fresh, bread, cold, frozen, pantry }
    enum Measure: Hashable {
        case gram, milliliter
        /// Gramm pro Stück, dann Einzahl und Mehrzahl
        case piece(Double, String, String)
    }

    var name: String
    /// Eiweiß in Gramm je 100 g
    var protein: Double
    var kinds: Set<FoodKind>
    var shelf: Shelf
    var measure: Measure
    /// So kauft man es, wenn man es zuhause mit dem Löffel oder der Hand abmisst
    var pack: String?

    init(_ name: String, _ protein: Double, _ kinds: Set<FoodKind>, _ shelf: Shelf, _ measure: Measure = .gram, pack: String? = nil) {
        self.name = name
        self.protein = protein
        self.kinds = kinds
        self.shelf = shelf
        self.measure = measure
        self.pack = pack
    }

    /// Foods.quark(250) heißt „250 g Magerquark“
    func callAsFunction(_ amount: Double) -> Ingredient { Ingredient(food: self, amount: amount) }
}

/// Eine Zutat mit ihrer Menge
struct Ingredient: Hashable, Identifiable {
    var food: Food
    /// Gramm, Milliliter oder Stück, je nach Zutat
    var amount: Double
    var id: String { food.name }

    /// So, wie man es sagt: „250 g Magerquark“, „2 Eier“, „½ Dose Kidneybohnen“
    var name: String {
        switch food.measure {
        case .gram: return amount < 1000 ? "\(Num.de(amount, 0))\u{00A0}g \(food.name)" : "\(Num.de(amount / 1000))\u{00A0}kg \(food.name)"
        case .milliliter: return amount < 1000 ? "\(Num.de(amount, 0))\u{00A0}ml \(food.name)" : "\(Num.de(amount / 1000))\u{00A0}l \(food.name)"
        case let .piece(_, one, many): return "\(Ingredient.count(amount))\u{00A0}\(amount > 1 ? many : one)"
        }
    }

    /// Auf dem Einkaufszettel: nur ganze Stücke, Löffelweises als Glas oder Packung
    var shopping: String {
        if let p = food.pack { return p }
        guard case .piece = food.measure else { return name }
        return Ingredient(food: food, amount: amount.rounded(.up)).name
    }

    var grams: Double {
        if case let .piece(g, _, _) = food.measure { return amount * g }
        return amount
    }

    /// Eiweiß in Gramm je 100 g
    var protein: Double { food.protein }
    var kinds: Set<FoodKind> { food.kinds }

    private static func count(_ n: Double) -> String {
        let whole = Int(n), rest = n - Double(whole)
        let part = rest > 0.6 ? "¾" : rest > 0.4 ? "½" : rest > 0.1 ? "¼" : ""
        return whole == 0 && !part.isEmpty ? part : "\(whole)\(part)"
    }
}

/// Ein Gericht für eine Person
struct Dish: Identifiable, Hashable {
    var id: String
    var name: String
    var meals: [Meal]
    var minutes: Int
    /// Lässt sich in die Schule oder zum Fußball mitnehmen
    var toGo: Bool
    /// Kommt nur dran, wenn sonst zu wenig Auswahl bleibt, weil du etwas nicht isst
    var spare: Bool
    var parts: [Ingredient]
    var steps: [String]

    init(_ id: String, _ name: String, _ meals: [Meal], _ minutes: Int, toGo: Bool = false, spare: Bool = false, _ parts: [Ingredient], _ steps: [String]) {
        self.id = id
        self.name = name
        self.meals = meals
        self.minutes = minutes
        self.toGo = toGo
        self.spare = spare
        self.parts = parts
        self.steps = steps
    }

    /// Eiweiß in Gramm, aus den Zutaten gerechnet
    var protein: Int { Int(parts.reduce(0) { $0 + $1.grams * $1.protein / 100 }.rounded()) }
    var kinds: Set<FoodKind> { parts.reduce(into: Set<FoodKind>()) { $0.formUnion($1.kinds) } }
}

/// Werte nach den Tabellen der Verbraucherzentrale Baden-Württemberg (DEBInet), der SBK (DGE) und Packungsangaben, im Zweifel der kleinere
enum Foods {
    static let banana = Food("Bananen", 1.1, [], .fresh, .piece(120, "Banane", "Bananen"))
    static let apple = Food("Äpfel", 0.3, [], .fresh, .piece(150, "Apfel", "Äpfel"))
    static let tomato = Food("Tomaten", 1, [], .fresh, .piece(80, "Tomate", "Tomaten"))
    static let pepper = Food("Paprika", 1, [], .fresh, .piece(160, "Paprika", "Paprika"))
    static let cucumber = Food("Gurken", 0.5, [], .fresh, .piece(400, "Gurke", "Gurken"))
    static let carrot = Food("Möhren", 0.8, [], .fresh, .piece(80, "Möhre", "Möhren"))
    static let onion = Food("Zwiebeln", 1.2, [], .fresh, .piece(80, "Zwiebel", "Zwiebeln"))
    static let salad = Food("Salat", 1, [], .fresh, .piece(30, "Handvoll Salat", "Handvoll Salat"), pack: "1\u{00A0}Salat")
    static let potato = Food("Kartoffeln", 2, [], .fresh)

    static let bread = Food("Vollkornbrot", 7, [.gluten], .bread, .piece(50, "Scheibe Vollkornbrot", "Scheiben Vollkornbrot"))
    static let roll = Food("Vollkornbrötchen", 8, [.gluten], .bread, .piece(60, "Vollkornbrötchen", "Vollkornbrötchen"))
    static let wrap = Food("Wraps", 8, [.gluten], .bread, .piece(65, "großer Wrap", "große Wraps"))
    static let flatbread = Food("Fladenbrot", 8, [.gluten], .bread, .piece(440, "Fladenbrot", "Fladenbrote"))

    static let milk = Food("Milch", 3.3, [.milk], .cold, .milliliter)
    static let quark = Food("Magerquark", 12, [.milk], .cold)
    static let skyr = Food("Skyr", 11, [.milk], .cold)
    static let yogurt = Food("Naturjoghurt", 3.3, [.milk], .cold)
    static let gouda = Food("Gouda", 25, [.milk], .cold, .piece(30, "Scheibe Gouda", "Scheiben Gouda"))
    static let mozzarella = Food("Mozzarella", 18, [.milk], .cold, .piece(125, "Kugel Mozzarella", "Kugeln Mozzarella"))
    static let feta = Food("Hirtenkäse", 15, [.milk], .cold)
    static let egg = Food("Eier", 13, [.egg], .cold, .piece(52, "Ei", "Eier"))
    static let turkey = Food("Putenbrust in Scheiben", 20, [.meat], .cold)
    static let chicken = Food("Hähnchenbrust", 23, [.meat], .cold)
    static let mince = Food("Rinderhackfleisch", 20, [.meat], .cold)
    static let tofu = Food("Tofu", 14, [.soy], .cold)
    static let hummus = Food("Hummus", 6, [], .cold)

    static let salmon = Food("Lachsfilet", 20, [.fish], .frozen)
    static let berries = Food("Beeren", 1, [], .frozen)
    static let peas = Food("Erbsen", 5.5, [], .frozen)
    static let spinach = Food("Spinat", 2.7, [], .frozen)
    static let broccoli = Food("Brokkoli", 2.5, [], .frozen)

    static let oats = Food("Haferflocken", 13, [.gluten], .pantry)
    static let pasta = Food("Nudeln", 12.5, [.gluten], .pantry)
    static let couscous = Food("Couscous", 12, [.gluten], .pantry)
    static let rice = Food("Reis", 7, [], .pantry)
    static let redLentils = Food("rote Linsen", 23.5, [], .pantry)
    static let lentils = Food("Linsen aus der Dose", 5.8, [], .pantry, .piece(265, "Dose Linsen", "Dosen Linsen"))
    static let kidney = Food("Kidneybohnen", 7, [], .pantry, .piece(250, "Dose Kidneybohnen", "Dosen Kidneybohnen"))
    static let chickpeas = Food("Kichererbsen", 6.5, [], .pantry, .piece(265, "Dose Kichererbsen", "Dosen Kichererbsen"))
    static let beans = Food("Weiße Bohnen in Tomatensoße", 4.8, [], .pantry, .piece(400, "Dose weiße Bohnen in Tomatensoße", "Dosen weiße Bohnen in Tomatensoße"))
    static let corn = Food("Mais", 3, [], .pantry, .piece(140, "kleine Dose Mais", "kleine Dosen Mais"))
    static let tomatoes = Food("Tomaten aus der Dose", 1.2, [], .pantry, .piece(400, "Dose stückige Tomaten", "Dosen stückige Tomaten"))
    static let tuna = Food("Thunfisch", 23, [.fish], .pantry, .piece(110, "Dose Thunfisch", "Dosen Thunfisch"))
    static let peanutButter = Food("Erdnussbutter", 25, [.nuts], .pantry, .piece(15, "EL Erdnussbutter", "EL Erdnussbutter"), pack: "1\u{00A0}Glas Erdnussbutter")
    static let seeds = Food("Kürbiskerne", 30, [], .pantry, .piece(10, "EL Kürbiskerne", "EL Kürbiskerne"), pack: "1\u{00A0}Packung Kürbiskerne")
    static let riceCake = Food("Reiswaffeln", 7.5, [], .pantry, .piece(8, "Reiswaffel", "Reiswaffeln"), pack: "1\u{00A0}Packung Reiswaffeln")
    static let applesauce = Food("Apfelmus", 0.3, [], .pantry)
    static let soyDrink = Food("Sojadrink", 3.5, [.soy], .pantry, .milliliter)
}

/// Öl, Salz, Gewürze, Essig, Zitrone und Honig stehen nur in den Schritten, die hat man da.
/// Die Reihenfolge ist die des Wechsels: Jeden Tag kommt bei jeder Mahlzeit das nächste Gericht dran.
enum Dishes {
    static let all: [Dish] = breakfast + snack + main

    static let breakfast: [Dish] = [
        Dish("quarkoats", "Haferflocken mit Quark und Banane", [.breakfast], 5,
             [Foods.oats(60), Foods.quark(200), Foods.milk(100), Foods.banana(1)],
             ["Rühr Quark und Milch cremig.", "Misch die Haferflocken unter und schneid die Banane drüber."]),
        Dish("eggbread", "Rührei auf Vollkornbrot", [.breakfast], 10,
             [Foods.egg(3), Foods.bread(2), Foods.tomato(2)],
             ["Verquirl die Eier mit einer Prise Salz.", "Gib sie mit etwas Öl in die Pfanne und rühr bei mittlerer Hitze, bis nichts mehr flüssig ist.", "Leg das Rührei aufs Brot und iss die Tomaten dazu."]),
        Dish("turkeyroll", "Brötchen mit Putenbrust und Gurke", [.breakfast], 5, toGo: true,
             [Foods.roll(2), Foods.turkey(100), Foods.cucumber(0.25), Foods.apple(1)],
             ["Schneid die Brötchen auf und beleg sie mit Putenbrust und Gurke.", "Iss den Apfel dazu oder nimm ihn mit."]),
        Dish("overnight", "Overnight Oats mit Skyr und Beeren", [.breakfast], 5, toGo: true,
             [Foods.oats(60), Foods.skyr(200), Foods.milk(100), Foods.berries(100)],
             ["Rühr am Abend Haferflocken, Skyr und Milch in einem Glas mit Deckel zusammen.", "Gib die Beeren drauf und stell das Glas in den Kühlschrank.", "Morgens nur noch umrühren."]),
        Dish("beanbread", "Bohnen in Tomatensoße auf Brot", [.breakfast], 5,
             [Foods.beans(1), Foods.bread(2), Foods.apple(1)],
             ["Mach die Bohnen in einem kleinen Topf heiß.", "Toaste das Brot und gib die Bohnen drauf.", "Den Apfel gibt es danach."]),
        Dish("friedeggs", "Spiegeleier mit Bratkartoffeln", [.breakfast], 15,
             [Foods.potato(300), Foods.egg(3), Foods.pepper(1)],
             ["Schneid gekochte Kartoffeln vom Vortag in Scheiben.", "Brat sie in etwas Öl goldbraun.", "Schlag die Eier daneben auf und brat sie, bis das Weiße fest ist.", "Streu Salz drüber und iss die Paprika dazu."]),
        Dish("quarkfruit", "Quark mit Obst und Reiswaffeln", [.breakfast], 5,
             [Foods.quark(250), Foods.banana(1), Foods.berries(100), Foods.riceCake(4)],
             ["Rühr den Quark mit einem Schuss Wasser cremig.", "Gib Banane und Beeren drauf.", "Brich die Reiswaffeln hinein oder iss sie dazu."]),
        Dish("peanutbread", "Erdnussbutterbrot mit Banane und Milch", [.breakfast], 5,
             [Foods.bread(2), Foods.peanutButter(3), Foods.banana(1), Foods.milk(300)],
             ["Bestreich das Brot dick mit Erdnussbutter.", "Leg die Banane in Scheiben drauf.", "Trink die Milch dazu."]),

        Dish("soyporridge", "Porridge mit Apfel und Kürbiskernen", [.breakfast], 10, spare: true,
             [Foods.oats(80), Foods.soyDrink(350), Foods.apple(1), Foods.seeds(2)],
             ["Koch Haferflocken und Sojadrink unter Rühren auf und lass alles drei Minuten ziehen.", "Schneid den Apfel klein und gib ihn mit den Kürbiskernen drüber."]),
        Dish("potatobeans", "Kartoffelpfanne mit Bohnen und Mais", [.breakfast], 15, spare: true,
             [Foods.potato(300), Foods.kidney(1), Foods.corn(1), Foods.pepper(0.5)],
             ["Schneid gekochte Kartoffeln vom Vortag in Würfel und brat sie in etwas Öl an.", "Spül Bohnen und Mais ab und gib sie mit der Paprika dazu.", "Brat alles noch fünf Minuten und würz mit Salz und Paprikapulver."]),
        Dish("lentilpancakes", "Linsen-Pfannkuchen mit Banane", [.breakfast], 15, spare: true,
             [Foods.redLentils(110), Foods.banana(1), Foods.applesauce(100)],
             ["Weich die Linsen über Nacht in Wasser ein und gieß sie morgens ab.", "Mix sie mit 150\u{00A0}ml frischem Wasser und einer Prise Salz glatt.", "Back daraus in etwas Öl dünne Pfannkuchen, jede Seite drei Minuten.", "Iss sie mit Banane und Apfelmus."]),
        Dish("ricebeans", "Reis mit Bohnen und Paprika", [.breakfast], 10, spare: true,
             [Foods.rice(70), Foods.kidney(1), Foods.corn(1), Foods.pepper(1)],
             ["Koch den Reis am Abend und stell ihn gleich in den Kühlschrank.", "Brat ihn morgens mit Bohnen, Mais und Paprika in etwas Öl richtig heiß.", "Würz mit Salz und Paprikapulver."]),
    ]

    static let snack: [Dish] = [
        Dish("eggsnack", "Gekochte Eier mit Brot", [.snack], 10, toGo: true,
             [Foods.egg(2), Foods.bread(1), Foods.carrot(1)],
             ["Koch die Eier neun Minuten und schreck sie kalt ab.", "Iss Brot und Möhre dazu."]),
        Dish("peanutwaffles", "Reiswaffeln mit Erdnussbutter und Banane", [.snack], 5, toGo: true,
             [Foods.riceCake(5), Foods.peanutButter(3), Foods.banana(1)],
             ["Bestreich die Reiswaffeln mit Erdnussbutter.", "Leg die Banane in Scheiben drauf."]),
        Dish("sweetquark", "Süßer Quark mit Banane", [.snack], 5,
             [Foods.quark(150), Foods.banana(1)],
             ["Rühr den Quark mit einem Löffel Honig und etwas Wasser cremig.", "Schneid die Banane hinein."]),
        Dish("hummusbread", "Hummusbrot mit Möhren", [.snack], 5, toGo: true,
             [Foods.bread(3), Foods.hummus(100), Foods.carrot(2)],
             ["Bestreich das Brot mit Hummus.", "Schäl die Möhren und iss sie dazu."]),
        Dish("bananamilk", "Bananenmilch", [.snack], 5,
             [Foods.milk(500), Foods.banana(1)],
             ["Gib Milch und Banane in einen hohen Becher.", "Mix alles mit dem Stabmixer."]),
        Dish("cheesebread", "Käsebrot mit Apfel", [.snack], 5, toGo: true,
             [Foods.bread(2), Foods.gouda(2), Foods.apple(1)],
             ["Beleg das Brot mit dem Käse.", "Pack den Apfel dazu."]),
        Dish("turkeywrap", "Wrap mit Putenbrust", [.snack], 5, toGo: true,
             [Foods.wrap(1), Foods.turkey(70), Foods.pepper(0.5), Foods.salad(1)],
             ["Schneid die Paprika in Streifen und leg sie mit Putenbrust und Salat auf den Wrap.", "Roll ihn fest auf und schneid ihn durch."]),
        Dish("seedmix", "Kürbiskerne mit Banane", [.snack], 5, toGo: true,
             [Foods.seeds(5), Foods.banana(1)],
             ["Röste die Kürbiskerne ohne Öl kurz in der Pfanne, dann schmecken sie besser.", "Iss sie mit der Banane."]),

        Dish("lentilsalad", "Linsensalat im Glas", [.snack], 10, toGo: true, spare: true,
             [Foods.lentils(1), Foods.pepper(0.5), Foods.apple(0.5)],
             ["Spül die Linsen ab und lass sie abtropfen.", "Schneid Paprika und Apfel klein und misch alles.", "Gib Öl, Essig und Salz dazu."]),
        Dish("roastpeas", "Geröstete Kichererbsen mit Apfel", [.snack], 35, toGo: true, spare: true,
             [Foods.chickpeas(1), Foods.apple(1)],
             ["Spül die Kichererbsen ab und tupf sie gut trocken.", "Misch sie mit etwas Öl, Salz und Paprikapulver.", "Röste sie 25\u{00A0}Minuten bei 200\u{00A0}°C im Ofen, bis sie knusprig sind.", "Iss den Apfel dazu."]),
    ]

    /// Immer im Wechsel eins für mittags und eins für abends
    static let main: [Dish] = [
        Dish("chickenwraps", "Wraps mit Hähnchen und Paprika", [.lunch], 20, toGo: true,
             [Foods.wrap(2), Foods.chicken(110), Foods.pepper(0.5), Foods.salad(1)],
             ["Schneid das Hähnchen in Streifen und brat es in etwas Öl, bis es innen nicht mehr rosa ist.", "Würz es mit Salz, Pfeffer und Paprikapulver.", "Füll die Wraps mit Hähnchen, Paprika und Salat und roll sie fest auf.", "Zum Mitnehmen lässt du das Fleisch vorher abkühlen."]),
        Dish("lentilcurry", "Linsencurry mit Reis", [.lunch, .dinner], 25,
             [Foods.redLentils(80), Foods.rice(80), Foods.tomatoes(0.5), Foods.spinach(100)],
             ["Koch den Reis.", "Brat einen Löffel Currypulver kurz in etwas Öl an und gib Linsen, Tomaten und 250\u{00A0}ml Wasser dazu.", "Lass alles zwölf Minuten leise kochen.", "Rühr den Spinat unter, bis er heiß ist, und würz mit Salz."]),
        Dish("pastasalad", "Nudelsalat mit Mozzarella", [.lunch], 20, toGo: true,
             [Foods.pasta(100), Foods.mozzarella(1), Foods.tomato(3)],
             ["Koch die Nudeln und spül sie kalt ab.", "Schneid Mozzarella und Tomaten klein.", "Misch alles mit Öl, Essig, Salz und Pfeffer."]),
        Dish("chickenrice", "Hähnchen mit Reis und Brokkoli", [.lunch, .dinner], 25,
             [Foods.chicken(125), Foods.rice(80), Foods.broccoli(200)],
             ["Koch den Reis und in einem zweiten Topf den Brokkoli, der braucht nur sechs Minuten.", "Brat das Hähnchen in etwas Öl von jeder Seite etwa sechs Minuten, bis es innen nicht mehr rosa ist.", "Würz alles mit Salz, Pfeffer und etwas Zitrone."]),
        Dish("chili", "Chili con Carne mit Reis", [.lunch, .dinner], 30,
             [Foods.mince(100), Foods.kidney(0.5), Foods.tomatoes(0.5), Foods.corn(0.5), Foods.rice(70)],
             ["Koch den Reis.", "Brat das Hackfleisch krümelig, bis es ganz durch ist.", "Gib Tomaten, Bohnen und Mais dazu und lass alles 15\u{00A0}Minuten leise kochen.", "Würz mit Salz, Paprikapulver und etwas Chili."]),
        Dish("omelette", "Kartoffel-Omelett mit Erbsen", [.lunch, .dinner], 25,
             [Foods.potato(300), Foods.egg(3), Foods.peas(100), Foods.onion(0.5)],
             ["Schneid Kartoffeln und Zwiebel klein und brat sie zwölf Minuten in etwas Öl, bis sie weich sind.", "Gib die Erbsen dazu.", "Gieß die verquirlten Eier mit etwas Salz drüber und lass sie mit Deckel fünf Minuten fest werden."]),
        Dish("lentilpasta", "Nudeln mit Linsensoße", [.lunch, .dinner], 25,
             [Foods.pasta(100), Foods.redLentils(60), Foods.tomatoes(0.5), Foods.carrot(1), Foods.onion(0.5)],
             ["Schneid Zwiebel und Möhre klein und brat sie in etwas Öl an.", "Gib Linsen, Tomaten und 200\u{00A0}ml Wasser dazu und lass alles zwölf Minuten leise kochen.", "Koch die Nudeln.", "Würz die Soße mit Salz und Kräutern und gib sie über die Nudeln."]),
        Dish("salmon", "Lachs mit Kartoffeln und Spinat", [.lunch, .dinner], 30,
             [Foods.salmon(125), Foods.potato(300), Foods.spinach(150)],
             ["Koch die Kartoffeln 20\u{00A0}Minuten.", "Brat den aufgetauten Lachs in etwas Öl von jeder Seite vier Minuten, bis er innen hell ist.", "Mach den Spinat im Topf heiß.", "Würz alles mit Salz und etwas Zitrone."]),
        Dish("couscous", "Couscous-Salat mit Hirtenkäse", [.lunch], 15, toGo: true,
             [Foods.couscous(80), Foods.feta(100), Foods.chickpeas(0.5), Foods.tomato(2), Foods.cucumber(0.25)],
             ["Gieß 160\u{00A0}ml kochendes Wasser über den Couscous und lass ihn zugedeckt fünf Minuten stehen.", "Schneid Tomaten, Gurke und Käse klein.", "Misch alles mit Kichererbsen, Öl, Zitrone und Salz."]),
        Dish("bolognese", "Nudeln mit Hackfleischsoße", [.lunch, .dinner], 25,
             [Foods.pasta(100), Foods.mince(100), Foods.tomatoes(0.5), Foods.carrot(1), Foods.onion(0.5)],
             ["Schneid Zwiebel und Möhre klein und brat sie mit dem Hackfleisch, bis es krümelig und ganz durch ist.", "Gib die Tomaten dazu und lass die Soße zehn Minuten leise kochen.", "Koch die Nudeln.", "Würz die Soße mit Salz, Pfeffer und Kräutern."]),
        Dish("tunapasta", "Nudeln mit Thunfisch und Tomaten", [.lunch, .dinner], 15,
             [Foods.pasta(100), Foods.tuna(1), Foods.tomatoes(0.5)],
             ["Koch die Nudeln.", "Mach die Tomaten mit etwas Öl und Salz in einer Pfanne heiß.", "Rühr den abgetropften Thunfisch unter und gib alles über die Nudeln."]),
        Dish("beanchili", "Bohnen-Chili mit Reis", [.lunch, .dinner], 25,
             [Foods.kidney(1), Foods.corn(1), Foods.tomatoes(0.5), Foods.rice(80)],
             ["Koch den Reis.", "Mach Tomaten, Bohnen und Mais in einem Topf heiß und lass alles zehn Minuten leise kochen.", "Würz mit Salz, Paprikapulver und etwas Chili."]),
        Dish("friedrice", "Gebratener Reis mit Ei", [.lunch, .dinner], 20,
             [Foods.rice(80), Foods.egg(3), Foods.peas(100), Foods.carrot(1)],
             ["Koch den Reis.", "Schneid die Möhre klein und brat sie mit den Erbsen fünf Minuten in etwas Öl an.", "Schieb alles zur Seite, schlag die Eier dazu und rühr, bis sie fest sind.", "Misch den Reis unter und würz mit Salz."]),
        Dish("tray", "Kartoffeln und Kichererbsen vom Blech", [.lunch, .dinner], 45,
             [Foods.potato(350), Foods.chickpeas(1), Foods.broccoli(200)],
             ["Schneid die Kartoffeln in kleine Stücke und misch sie mit Öl und Salz.", "Back sie 20\u{00A0}Minuten bei 200\u{00A0}°C.", "Gib Kichererbsen und Brokkoli dazu und back alles noch 15\u{00A0}Minuten."]),
        Dish("potatoquark", "Pellkartoffeln mit Kräuterquark", [.lunch, .dinner], 30,
             [Foods.potato(400), Foods.quark(200), Foods.cucumber(0.25)],
             ["Koch die Kartoffeln mit Schale 25\u{00A0}Minuten.", "Schneid die Gurke klein und rühr sie mit Salz, Kräutern und etwas Wasser in den Quark.", "Pell die Kartoffeln und iss den Quark dazu."]),
        Dish("flatbread", "Fladenbrot mit Hähnchen", [.dinner], 20,
             [Foods.flatbread(0.25), Foods.chicken(110), Foods.yogurt(100), Foods.salad(1), Foods.tomato(1)],
             ["Schneid das Hähnchen in Streifen und brat es mit Salz und Paprikapulver, bis es innen nicht mehr rosa ist.", "Rühr den Joghurt mit Salz und etwas Knoblauch an.", "Füll das Fladenbrot mit Hähnchen, Salat, Tomate und Soße."]),

        Dish("tofurice", "Knuspriger Tofu mit Reis und Brokkoli", [.lunch, .dinner], 25, spare: true,
             [Foods.tofu(200), Foods.rice(80), Foods.broccoli(200)],
             ["Koch den Reis und in einem zweiten Topf den Brokkoli, der braucht nur sechs Minuten.", "Tupf den Tofu trocken, schneid ihn in Würfel und brat ihn in reichlich Öl goldbraun.", "Würz mit Salz, Pfeffer und Currypulver."]),
        Dish("lentilstew", "Linseneintopf mit Kartoffeln", [.lunch, .dinner], 30, spare: true,
             [Foods.redLentils(100), Foods.potato(200), Foods.carrot(2), Foods.onion(0.5)],
             ["Schneid Zwiebel, Möhren und Kartoffeln klein und brat die Zwiebel in etwas Öl an.", "Gib den Rest mit den Linsen und 500\u{00A0}ml Wasser dazu.", "Lass alles 20\u{00A0}Minuten leise kochen und würz mit Salz und Essig."]),
    ]
}

/// Sagt jeden Tag, was es geben kann. Nichts wird eingetragen und nichts bewertet.
enum FoodPlan {
    struct Slot: Identifiable, Hashable {
        var meal: Meal
        var dish: Dish
        /// Die Mahlzeit nach dem Training
        var after = false
        var id: String { meal.rawValue }
    }

    static func slots(_ data: AppData, on day: Day) -> [Slot] {
        let next = after(data, on: day)
        return Meal.allCases.compactMap { m in
            let list = choices(m, avoid: data.avoid ?? [])
            if list.isEmpty { return nil }
            return Slot(meal: m, dish: list[pick(data.foodTurn ?? [:], m, list.count, on: day)], after: m == next)
        }
    }

    /// Die Mahlzeit, die um diese Uhrzeit als Nächstes dran ist
    static func current(_ slots: [Slot], hour: Int) -> Slot? {
        slots.first { Double(hour) < $0.meal.until } ?? slots.last
    }

    // MARK: Auswahl

    /// Alles, was zu einer Mahlzeit passt, ohne das, was du nicht isst
    static func choices(_ meal: Meal, avoid: [FoodKind] = []) -> [Dish] {
        guard meal == .lunch || meal == .dinner else { return fitting([meal], avoid, enough: 6) }
        // Jedes große Gericht gehört entweder zum Mittag oder zum Abend, sonst gäbe es zweimal am Tag dasselbe
        var noon: [Dish] = [], night: [Dish] = []
        for d in fitting([.lunch, .dinner], avoid, enough: 12) {
            let free = d.meals.count > 1
            if free ? noon.count <= night.count : d.meals.contains(.lunch) { noon.append(d) } else { night.append(d) }
        }
        return meal == .lunch ? noon : night
    }

    private static func fitting(_ meals: [Meal], _ avoid: [FoodKind], enough: Int) -> [Dish] {
        let bad = Set(avoid)
        let all = Dishes.all.filter { d in d.meals.contains { meals.contains($0) } && d.kinds.isDisjoint(with: bad) }
        let usual = all.filter { !$0.spare }
        return usual.count >= enough ? usual : all
    }

    // MARK: Andere Idee

    static func key(_ day: Day, _ meal: Meal) -> String { "\(day.iso)-\(meal.rawValue)" }

    /// Die Ideen eines Tages als Plätze in einer Auswahl mit n Gerichten. Jeden Tag geht es eins weiter.
    /// Beim Tauschen kommt zuerst, was am weitesten weg ist, damit morgen bleibt, wie es ist.
    private static func ideas(_ n: Int, on day: Day) -> [Int] {
        let far = [0] + (1..<n).sorted { (-min($0, n - $0), $0) < (-min($1, n - $1), $1) }
        return far.map { ((day.index + $0) % n + n) % n }
    }

    private static func pick(_ turns: [String: Int], _ meal: Meal, _ n: Int, on day: Day) -> Int {
        ideas(n, on: day)[(turns[key(day, meal)] ?? 0) % n]
    }

    /// „Andere Idee“: das nächste Gericht für diese Mahlzeit, aber nichts von gestern und vorgestern
    static func swap(_ data: inout AppData, _ meal: Meal, on day: Day) {
        let n = choices(meal, avoid: data.avoid ?? []).count
        guard n > 1 else { return }
        let old = (day - 7).iso, now = key(day, meal)
        let turns = (data.foodTurn ?? [:]).filter { $0.key >= old }
        let shown = (turns[now] ?? 0) % n
        for step in 1..<n {
            var next = turns
            next[now] = (shown + step) % n
            let dish = pick(next, meal, n, on: day)
            guard dish != pick(next, meal, n, on: day - 1), dish != pick(next, meal, n, on: day - 2) else { continue }
            // Wäre das Gericht morgen oder übermorgen dran, bekommt der Tag dafür ein anderes
            var fits = true
            for d in [day + 1, day + 2] where pick(next, meal, n, on: d) == dish {
                let near = Set([d - 2, d - 1, d + 1, d + 2].map { pick(next, meal, n, on: $0) })
                if let free = ideas(n, on: d).firstIndex(where: { !near.contains($0) }) { next[key(d, meal)] = free } else { fits = false }
            }
            if fits {
                data.foodTurn = next
                return
            }
        }
        // Bei sehr kleiner Auswahl geht es nicht ohne Wiederholung
        data.foodTurn = turns.merging([now: (shown + 1) % n]) { $1 }
    }

    // MARK: Training und Fußball

    /// Die Mahlzeit, die am besten nach dem Training passt, möglichst in den nächsten zwei Stunden
    static func after(_ data: AppData, on day: Day) -> Meal? {
        guard data.week[day.weekday].trains && !Sick.on(data, day, today: day) || data.session(on: day) != nil else { return nil }
        guard let end = ended(data, on: day) else { return .dinner }
        let next = Meal.allCases.first { end + 0.5 < $0.until } ?? .snack
        // Ist es bis dahin noch lange hin, isst du etwas zwischendurch
        return next.usual - end > 2 ? .snack : next
    }

    /// Wann das Training an diesem Tag zu Ende war, in Stunden. nil heißt: noch nicht oder nicht bekannt
    static func ended(_ data: AppData, on day: Day) -> Double? {
        guard let end = data.care?.sweat, Day(end) == day else { return nil }
        let c = Calendar.current.dateComponents([.hour, .minute], from: end)
        return Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60
    }

    /// Hinweis für Fußballtage
    static func hint(_ data: AppData, on day: Day) -> String? {
        guard data.week[day.weekday].plays, !Sick.on(data, day, today: day) else { return nil }
        let what = data.avoid?.contains(.gluten) == true ? "Reis, Kartoffeln oder Obst" : "Nudeln, Brot oder Obst"
        return "Heute ist Fußball. Iss zwei bis drei Stunden vorher etwas mit Kohlenhydraten, zum Beispiel \(what)."
    }

    // MARK: Einkaufszettel

    /// Äpfel stehen bei A, nicht hinter Zwiebeln
    private static func plain(_ name: String) -> String {
        name.lowercased().replacingOccurrences(of: "ä", with: "a").replacingOccurrences(of: "ö", with: "o").replacingOccurrences(of: "ü", with: "u").replacingOccurrences(of: "ß", with: "ss")
    }

    /// Alles für die nächsten Tage, jede Zutat einmal. Was heute schon vorbei ist, fehlt.
    static func shopping(_ data: AppData, from day: Day, hour: Int = 0, days: Int = 3) -> [Ingredient] {
        var sum: [Food: Double] = [:]
        for i in 0..<max(1, days) {
            for s in slots(data, on: day + i) where i > 0 || Double(hour) < s.meal.until {
                for p in s.dish.parts { sum[p.food, default: 0] += p.amount }
            }
        }
        return sum.map { Ingredient(food: $0.key, amount: $0.value) }
            .sorted { ($0.food.shelf.rawValue, Self.plain($0.food.name)) < ($1.food.shelf.rawValue, Self.plain($1.food.name)) }
    }
}
