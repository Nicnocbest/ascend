import Foundation

func testEaten() {
    func one(_ t: String) -> Bite? { let r = FoodText.read(t); return r.bites.count == 1 && r.unknown.isEmpty ? r.bites[0] : nil }
    func near(_ t: String, _ name: String, _ g: Double) { let b = one(t); check(b?.name == name && abs((b?.grams ?? 0) - g) < 0.01, "„\(t)“: \(b?.name ?? "nichts") \(b?.grams ?? 0)") }
    near("2 Eier", "Ei", 110); near("ein Ei", "Ei", 55); near("200g Skyr", "Skyr", 200); near("200 g skyr", "Skyr", 200); near("Skyr", "Skyr", 200)
    near("1,5 kg Kartoffeln", "Kartoffeln", 1500); near("halbe Avocado", "Avocado", 40); near("½ Avocado", "Avocado", 40)
    near("Milchreis", "Milchreis", 250); near("ein Glas Milch", "Milch", 250); near("2 Scheiben Brot", "Brot", 100); near("zwei Scheiben Käse", "Käse", 60)
    near("Hähnchenbrustfilet", "Hähnchen", 150); near("Hüttenkäse", "Hüttenkäse", 200); near("griechischer Joghurt", "Griechischer Joghurt", 150); near("2 EL Erdnussbutter", "Erdnussbutter", 30)
    near("3 x Fischstäbchen", "Fischstäbchen", 450); near("Reis", "Reis", 200); near("Vollkornreis", "Reis", 200); near("Schafskäse", "Käse", 60); near("5 Stück Pizza", "Pizza", 550)
    let r = FoodText.read("2 Eier, 200 g Skyr und eine Banane mit Kreatin")
    check(r.bites.map(\.name) == ["Ei", "Skyr", "Banane"] && r.creatine && r.unknown.isEmpty, "Satz: \(r)")
    check(FoodText.read("mein kreatin") == FoodText.Read(creatine: true), "Nur Kreatin")
    check(FoodText.read("Blubb und Eis").unknown == ["blubb"] && FoodText.read("Blubb und Eis").bites.first?.name == "Eis", "Unbekanntes sagen")
    check(FoodText.read("").bites.isEmpty && FoodText.read(" , und ").bites.isEmpty, "Leer")

    // Die Liste selbst
    check(Set(Known.all.map(\.name)).count == Known.all.count, "Kein Name doppelt")
    let words = Known.all.flatMap(\.words)
    check(Set(words).count == words.count, "Kein Wort doppelt: \(Dictionary(grouping: words) { $0 }.filter { $0.value.count > 1 }.keys)")
    for k in Known.all { check(k.protein + k.carbs <= 100 && k.portion > 0 && !k.words.isEmpty, k.name); for w in k.words { check(FoodText.read(w).bites.first?.name == k.name, "\(w) ist \(k.name), war \(FoodText.read(w).bites.first?.name ?? "nichts")") } }
    check(Known.seen(["wood", "avocado", "ice_cream", "food", "Avocado"]).map(\.name) == ["Avocado", "Eis"], "Bilderkennung")

    check(Known.seen(["scrambled_eggs", "rice_field", "coffee_bean", "bell", "bell_pepper", "stir_fry"]).map(\.name) == ["Ei", "Gemüse", "Nudeln"], "Echte Namen vom iPhone")
    let seen = Known.all.flatMap(\.seen)
    check(Set(seen).count == seen.count, "Kein Bildname doppelt")
    // Nährwerttabelle
    let l = FoodText.label(["Nährwerte je 100 g", "Fett 0,2 g", "Kohlenhydrate 4,0 g", "davon Zucker 4,0 g", "Eiweiß", "11 g", "Salz 0,1 g"])
    check(l?.protein == 11 && l?.carbs == 4, "Tabelle: \(String(describing: l))")
    check(FoodText.label(["Hallo", "12 g"]) == nil, "Keine Tabelle")

    // Einschätzung
    check(FoodWorth.of(protein: 30, carbs: 10, trained: true, ahead: false, avoid: []).strong, "Viel Eiweiß")
    check(FoodWorth.of(protein: 1, carbs: 25, trained: false, ahead: true, avoid: []).title == "Gute Energie", "Energie")
    check(!FoodWorth.of(protein: 1, carbs: 2, trained: false, ahead: false, avoid: [.milk]).text.contains("Skyr"), "Schlägt nichts vor, was du nicht isst")
    let day = Day(2026, 12, 31), t0 = Date(timeIntervalSince1970: 1_798_700_000)
    func e(_ h: Double, _ g: Double) -> Eaten { Eaten(day: day, at: t0.addingTimeInterval(h * 3600), items: [Known.all.first { $0.name == "Skyr" }!.bite(g)]) }
    check(FoodWorth.meals([e(0, 100), e(0.5, 100), e(5, 250), e(9, 50)]) == 2, "Was zusammen gegessen wird, zählt zusammen")

    // Becher
    let a: [Float] = [1, 0, 0.2], b: [Float] = [0.9, 0.1, 0.2], c: [Float] = [0, 1, 0]
    check(Cup.looks(b, yes: [a], no: [c]) && !Cup.looks(c, yes: [a], no: []) && !Cup.looks(b, yes: [a], no: [b]) && !Cup.looks(a, yes: [], no: []), "Becher")
    check(Cup.open(Cup.pack(a)) == a && Cup.distance(a, [1]) == .infinity, "Merken")
    var d = AppData(startDay: day)
    check((try? JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(d)))?.eaten == nil, "Alte Daten")
    d.eaten = [e(0, 200)]; d.cups = [Cup.pack(a)]
    check((try? JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(d))) == d, "Bleibt gespeichert")
}
