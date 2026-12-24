import Foundation

/// Prüft Gerichte, Tagesplan und Einkaufszettel
func testFood() {
    let day = Day(2026, 12, 24)
    let big: [Meal] = [.breakfast, .lunch, .dinner]
    /// Alle Kombinationen aus dem, was jemand weglässt
    let sets: [[FoodKind]] = (0..<128).map { n in FoodKind.allCases.enumerated().filter { n >> $0.offset & 1 == 1 }.map(\.element) }
    let few = sets.filter { $0.count <= 2 }
    check(sets.count == 128 && few.count == 29, "Kombinationen")

    // Eiweiß je 100 g gegen die Tabellen (Verbraucherzentrale, SBK, REWE, Open Food Facts), von … bis …
    let table: [(Food, ClosedRange<Double>)] = [
        (Foods.quark, 11...13.5), (Foods.skyr, 10...11.5), (Foods.milk, 3.2...3.5), (Foods.yogurt, 3.2...4), (Foods.gouda, 23...26), (Foods.feta, 14...17), (Foods.mozzarella, 17...20),
        (Foods.egg, 12...13.5), (Foods.chicken, 22...24.5), (Foods.turkey, 18...22), (Foods.mince, 19...22.5), (Foods.tuna, 21...26), (Foods.salmon, 19...21), (Foods.tofu, 12...15.5),
        (Foods.oats, 12.5...14), (Foods.bread, 6.5...8), (Foods.pasta, 12...13.5), (Foods.rice, 6.5...7.5), (Foods.potato, 1.9...2.5), (Foods.redLentils, 23...25), (Foods.lentils, 5.5...9),
        (Foods.kidney, 6.5...8), (Foods.chickpeas, 4.3...9), (Foods.beans, 4.5...5.5), (Foods.peanutButter, 24...30), (Foods.seeds, 24...37), (Foods.peas, 5...6.5), (Foods.soyDrink, 3...3.7),
    ]
    for (f, r) in table { check(r.contains(f.protein), "Eiweiß in \(f.name): \(f.protein)") }

    // Jedes Gericht: gerechnetes Eiweiß, Kohlenhydrate, Schritte
    let carbs: Set<Food> = [Foods.bread, Foods.roll, Foods.wrap, Foods.flatbread, Foods.oats, Foods.pasta, Foods.couscous, Foods.rice, Foods.riceCake, Foods.potato, Foods.banana, Foods.apple]
    let green: Set<Food> = [Foods.banana, Foods.apple, Foods.berries, Foods.tomato, Foods.tomatoes, Foods.pepper, Foods.cucumber, Foods.carrot, Foods.onion, Foods.salad, Foods.spinach, Foods.broccoli, Foods.peas, Foods.corn, Foods.applesauce]
    /// Wörter in Name und Schritten, die eine Zutat verraten. Steht eins da, muss die Zutat auch in der Liste stehen.
    let words: [(String, FoodKind)] = [
        ("Milch|Quark|Käse|Skyr|Joghurt|Mozzarella|quark|käse|\\bButter|Sahne|Parmesan", .milk), ("\\bEi\\b|\\bEier|Rührei|Spiegelei|Omelett", .egg), ("Hähnchen|Hack|Pute|Fleisch|fleisch|Schinken|Carne", .meat),
        ("Thunfisch|Lachs|Fisch", .fish), ("Nuss|Nüsse|Erdnuss|Mandel", .nuts), ("Brot|brot|Brötchen|Nudel|Wrap|Couscous|Haferflocken|Oats|Porridge|Mehl|Toast", .gluten), ("Soja|Tofu", .soy),
    ]
    check((32...40).contains(Dishes.all.count), "Zahl der Gerichte: \(Dishes.all.count)")
    check(Set(Dishes.all.map(\.id)).count == Dishes.all.count && Set(Dishes.all.map(\.name)).count == Dishes.all.count, "Jedes Gericht einmal")
    for d in Dishes.all {
        var sum = 0.0
        for p in d.parts { sum += p.grams / 100 * p.food.protein }
        check(abs(Double(d.protein) - sum) <= 0.501, "Eiweiß nachgerechnet \(d.id): \(d.protein) statt \(sum)")
        for m in d.meals { check(m.protein.contains(d.protein), "\(d.name): \(d.protein) g passt nicht zu \(m.label)") }
        check(d.parts.contains { carbs.contains($0.food) }, "Kohlenhydrate \(d.id)")
        check((2...4).contains(d.steps.count) && d.minutes >= 5 && d.minutes <= 45 && !d.meals.isEmpty, "Schritte und Zeit \(d.id)")
        check(!d.meals.contains(.breakfast) || d.minutes <= 15, "Frühstück geht schnell \(d.id)")
        check(Set(d.parts.map(\.food)).count == d.parts.count, "Jede Zutat einmal \(d.id)")
        let text = ([d.name] + d.steps).joined(separator: " ")
        for (w, k) in words where text.range(of: w, options: .regularExpression) != nil { check(d.kinds.contains(k), "\(d.id) nennt \(k.label), aber die Zutat fehlt") }
        check(!d.toGo || d.meals != [.dinner], "Mitnehmen nur, wo es passt \(d.id)")
    }
    let fresh = Dishes.all.filter { d in d.parts.contains { green.contains($0.food) } }.count
    check(fresh * 10 >= Dishes.all.count * 9, "Fast immer Gemüse oder Obst: \(fresh) von \(Dishes.all.count)")

    // Mengen so, wie man sie sagt
    check(Foods.quark(250).name == "250\u{00A0}g Magerquark" && Foods.egg(1).name == "1\u{00A0}Ei" && Foods.egg(3).name == "3\u{00A0}Eier", "Mengen: \(Foods.quark(250).name)")
    check(Foods.kidney(0.5).name == "½\u{00A0}Dose Kidneybohnen" && Foods.cucumber(0.25).name == "¼\u{00A0}Gurke" && Foods.kidney(1.5).name == "1½\u{00A0}Dosen Kidneybohnen", "Halbe Dosen: \(Foods.kidney(1.5).name)")
    check(Foods.potato(1250).name == "1,25\u{00A0}kg Kartoffeln" && Foods.milk(1000).name == "1\u{00A0}l Milch", "Kilo und Liter: \(Foods.potato(1250).name)")
    check(Foods.kidney(1.5).shopping == "2\u{00A0}Dosen Kidneybohnen" && Foods.peanutButter(6).shopping == "1\u{00A0}Glas Erdnussbutter" && Foods.oats(120).shopping == "120\u{00A0}g Haferflocken", "Einkaufen in ganzen Stücken")
    check(near(Foods.egg(2).grams, 104, 0.01) && near(Foods.milk(300).grams, 300, 0.01), "Gramm")

    // Auswahl: genug, ohne das Weggelassene, mittags nie dasselbe wie abends
    for a in sets {
        let bad = Set(a)
        for m in Meal.allCases {
            let c = FoodPlan.choices(m, avoid: a)
            check(c.allSatisfy { $0.meals.contains(m) && $0.kinds.isDisjoint(with: bad) }, "\(m.label) ohne \(a.map(\.label))")
            check(c.count >= (a.count <= 2 ? 4 : 2), "\(m.label) ohne \(a.map(\.label)): nur \(c.count)")
        }
        check(Set(FoodPlan.choices(.lunch, avoid: a)).isDisjoint(with: FoodPlan.choices(.dinner, avoid: a)), "Mittag und Abend getrennt ohne \(a.map(\.label))")
    }
    for m in Meal.allCases {
        check(Dishes.all.filter { $0.meals.contains(m) && $0.kinds.isDisjoint(with: [.meat, .fish]) }.count >= 3, "\(m.label) ohne Fleisch und Fisch")
        check(FoodPlan.choices(m).allSatisfy { !$0.spare } && FoodPlan.choices(m).count >= 8, "\(m.label) ohne Einschränkung: \(FoodPlan.choices(m).count)")
    }

    // Tagesplan: vier Mahlzeiten, drei Tage lang nichts doppelt, genug Eiweiß
    func plain(_ a: [FoodKind]? = nil) -> AppData { var d = AppData(startDay: day - 10); d.avoid = a; return d }
    check(FoodPlan.slots(plain(), on: day) == FoodPlan.slots(plain(), on: day), "Gleicher Tag, gleicher Plan")
    var least = 999, most = 0
    for a in few {
        let d = plain(a)
        let days = (0..<40).map { FoodPlan.slots(d, on: day + $0) }
        for (i, s) in days.enumerated() {
            check(s.map(\.meal) == Meal.allCases, "Vier Mahlzeiten")
            for k in 1...3 where i >= k { for (x, y) in zip(s, days[i - k]) { check(x.dish.id != y.dish.id, "\(x.dish.name) schon nach \(k) Tagen, ohne \(a.map(\.label))") } }
            let sum = s.reduce(0) { $0 + $1.dish.protein }
            least = min(least, sum); most = max(most, sum)
        }
    }
    check(least >= 100 && most <= 145, "Eiweiß am Tag von \(least) bis \(most)")
    for a in sets where a.count > 2 { check(FoodPlan.slots(plain(a), on: day).count == 4 && FoodPlan.slots(plain(a), on: day).allSatisfy { $0.dish.kinds.isDisjoint(with: Set(a)) }, "Immer ein Vorschlag, ohne \(a.map(\.label))") }

    // Andere Idee
    var t = plain()
    let first = FoodPlan.slots(t, on: day), morning = FoodPlan.slots(t, on: day + 1)
    FoodPlan.swap(&t, .lunch, on: day)
    let second = FoodPlan.slots(t, on: day)
    check(t.foodTurn == ["2026-12-24-lunch": 1], "Gezählt: \(String(describing: t.foodTurn))")
    check(second[1].dish != first[1].dish && second[0] == first[0] && second[2] == first[2] && second[3] == first[3], "Nur diese Mahlzeit ändert sich")
    check(FoodPlan.slots(t, on: day + 1) == morning, "Morgen bleibt, wie es war")
    var seen: Set<String> = [first[1].dish.id, second[1].dish.id]
    for _ in 0..<8 { FoodPlan.swap(&t, .lunch, on: day); seen.insert(FoodPlan.slots(t, on: day)[1].dish.id) }
    check(seen.count >= 6, "Durchtippen zeigt \(seen.count) Gerichte")
    var g = Rng(s: 5)
    for a in few {
        var d = plain(a)
        var past: [[Slot_]] = []
        for i in 0..<40 {
            for m in Meal.allCases {
                for _ in 0..<Int.random(in: 0...3, using: &g) {
                    let old = FoodPlan.slots(d, on: day + i).first { $0.meal == m }?.dish.id
                    FoodPlan.swap(&d, m, on: day + i)
                    check(FoodPlan.slots(d, on: day + i).first { $0.meal == m }?.dish.id != old, "Jedes Tippen bringt etwas anderes, ohne \(a.map(\.label))")
                }
            }
            let now = FoodPlan.slots(d, on: day + i).map { Slot_(meal: $0.meal, dish: $0.dish.id) }
            // Bleiben nur wenige Gerichte übrig, geht es beim Tauschen nicht ganz ohne Wiederholung
            let wide = now.filter { FoodPlan.choices($0.meal, avoid: a).count >= 8 }
            for k in 1...2 where i >= k { check(Set(wide).isDisjoint(with: past[i - k]), "Nach dem Tippen drei Tage nichts doppelt, ohne \(a.map(\.label)), Tag \(i)") }
            check(Set(now.map(\.dish)).count == 4, "Vier verschiedene Gerichte")
            past.append(now)
        }
        check((d.foodTurn ?? [:]).count <= 10 * 4, "Alte Einträge fallen weg: \((d.foodTurn ?? [:]).count)")
    }

    // Nächste Mahlzeit
    let s = FoodPlan.slots(plain(), on: day)
    for (h, m) in [(0, Meal.breakfast), (7, .breakfast), (9, .breakfast), (10, .lunch), (14, .lunch), (15, .snack), (17, .snack), (18, .dinner), (23, .dinner)] {
        check(FoodPlan.current(s, hour: h)?.meal == m, "Um \(h) Uhr ist \(m.label) dran")
    }
    check(FoodPlan.current([], hour: 8) == nil, "Ohne Mahlzeiten nichts")

    // Nach dem Training
    func trained(_ hour: Int, _ minute: Int = 0, on when: Day = Day(2026, 12, 25)) -> AppData {
        var d = plain()
        d.care = Care(from: day)
        let c = when.ymd
        d.care?.sweat = Calendar.current.date(from: DateComponents(year: c.y, month: c.m, day: c.d, hour: hour, minute: minute))
        d.sessions = [Session(day: when, focus: .push, place: .home, minutes: 45, logs: [])]
        return d
    }
    let friday = Day(2026, 12, 25), rest = Day(2026, 12, 24), monday = Day(2026, 12, 28)
    check(plain().week[friday.weekday].trains && !plain().week[rest.weekday].trains, "Freitag ist Training, Donnerstag nicht")
    for (h, min, m) in [(6, 45, Meal.breakfast), (9, 45, .snack), (11, 30, .lunch), (14, 0, .lunch), (15, 10, .snack), (17, 0, .snack), (17, 40, .dinner), (20, 15, .dinner), (23, 50, .snack)] {
        check(FoodPlan.after(trained(h, min), on: friday) == m, "Training bis \(h):\(min), dann \(m.label): \(String(describing: FoodPlan.after(trained(h, min), on: friday)))")
    }
    check(FoodPlan.after(plain(), on: friday) == .dinner, "Ohne Uhrzeit das Abendessen")
    check(FoodPlan.after(plain(), on: rest) == nil && FoodPlan.slots(plain(), on: rest).allSatisfy { !$0.after }, "Am freien Tag nichts markiert")
    check(FoodPlan.after(trained(15, 10, on: rest), on: rest) == .snack, "Auch wenn das Training nicht geplant war")
    check(FoodPlan.after(trained(8, 0), on: friday + 1) == .dinner, "Die Uhrzeit von gestern zählt nicht")
    check(FoodPlan.slots(plain(), on: friday).filter(\.after).count == 1, "Genau eine Mahlzeit markiert")

    // Fußball
    check(FoodPlan.hint(plain(), on: monday)?.contains("zwei bis drei Stunden") == true && FoodPlan.hint(plain(), on: friday) == nil, "Hinweis nur an Fußballtagen")
    check(FoodPlan.hint(plain([.gluten]), on: monday)?.contains("Nudeln") == false, "Hinweis ohne Gluten")
    var both = plain(); both.week[friday.weekday] = .both
    check(FoodPlan.hint(both, on: friday) != nil && FoodPlan.after(both, on: friday) == .dinner, "Beides am selben Tag")

    // Einkaufszettel
    for a in few {
        let d = plain(a), list = FoodPlan.shopping(d, from: day)
        check(Set(list.map(\.id)).count == list.count && !list.isEmpty, "Jede Zutat einmal")
        let want = (0..<3).flatMap { FoodPlan.slots(d, on: day + $0) }.flatMap(\.dish.parts)
        check(Set(want.map(\.food)) == Set(list.map(\.food)), "Nichts fehlt auf dem Zettel")
        for p in list { check(near(want.filter { $0.food == p.food }.reduce(0) { $0 + $1.amount }, p.amount, 0.001), "Menge \(p.food.name)") }
        check(list.allSatisfy { $0.kinds.isDisjoint(with: Set(a)) }, "Zettel ohne \(a.map(\.label))")
        check(zip(list, list.dropFirst()).allSatisfy { $0.food.shelf.rawValue <= $1.food.shelf.rawValue }, "Wie im Laden sortiert")
    }
    let late = Set(FoodPlan.shopping(plain(), from: day, hour: 20, days: 1).map(\.food)), dinner = Set(s[3].dish.parts.map(\.food))
    check(late == dinner, "Abends steht nur noch das Abendessen drauf")

    // Alte Daten ohne das neue Feld lassen sich laden
    var raw = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(t))) as? [String: Any] ?? [:]
    check(raw["foodTurn"] != nil, "Wird gespeichert")
    raw["foodTurn"] = nil; raw["avoid"] = nil
    let old = (try? JSONSerialization.data(withJSONObject: raw)).flatMap { try? JSONDecoder().decode(AppData.self, from: $0) }
    check(old != nil && old?.foodTurn == nil && old.map { FoodPlan.slots($0, on: day) == first } == true, "Alte Daten ohne Essen laden")

    // Texte: geschütztes Leerzeichen, keine Gedankenstriche, keine Zeichen aus dem Emoji-Bereich
    let food = Science.food
    check((6...8).contains(food.count) && Set(food.map(\.id)).count == food.count && Set(food.map(\.url)).count == food.count, "Studien zum Essen: \(food.count)")
    check(food.allSatisfy { $0.url.hasPrefix("https://doi.org/10.") && URL(string: $0.url) != nil && $0.source.range(of: "^.+ [0-9]{4}, .+$", options: .regularExpression) != nil }, "Quellen mit Jahr und DOI")
    var texts = food.flatMap { [$0.topic, $0.claim, $0.meaning, $0.source] } + Dishes.all.flatMap { [$0.name] + $0.steps + $0.parts.flatMap { [$0.name, $0.shopping] } }
    texts += FoodKind.allCases.flatMap { [$0.label, $0.note] } + Meal.allCases.map(\.label) + [FoodPlan.hint(plain(), on: monday) ?? ""]
    for x in texts {
        check(x.range(of: "[0-9½¼¾] (g|kg|ml|l|%|°C|Minuten|Stunden|Jahre|EL)\\b", options: .regularExpression) == nil, "Geschütztes Leerzeichen fehlt: \(x)")
        check(!x.contains("–") && !x.contains("—") && !x.contains(" - ") && !x.unicodeScalars.contains { $0.value > 0x2100 }, "Zeichen: \(x)")
        check(x.range(of: "Kalorien|kcal|abnehm|Diät|Cheat|schlank|Fett\\b", options: .regularExpression) == nil || x.contains("zählt keine Kalorien"), "Keine Kalorien und kein Abnehmen: \(x)")
    }
    if let i = CommandLine.arguments.firstIndex(of: "essen") { show(plain(), day, CommandLine.arguments.dropFirst(i + 1).compactMap(FoodKind.init(rawValue:))) }

    /// Zum Lesen: „… essen gluten milk“ druckt zehn Tage und den Zettel
    func show(_ data: AppData, _ day: Day, _ avoid: [FoodKind]) {
        var d = data; d.avoid = avoid
        for i in 0..<10 { print((day + i).short, FoodPlan.slots(d, on: day + i).map { "\($0.dish.name) \($0.dish.protein)" }.joined(separator: " | ")) }
        print(FoodPlan.shopping(d, from: day).map(\.shopping).joined(separator: "\n"))
        print("Am Tag \(least) bis \(most) g")
    }
}

private struct Slot_: Hashable { var meal: Meal; var dish: String }
