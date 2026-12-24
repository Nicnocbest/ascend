import SwiftUI

// MARK: Startseite

/// Die Zeile auf Home: was es als Nächstes geben kann. Ohne Haken, denn hier wird nichts gezählt.
struct FoodRow: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    @State private var open = false

    var body: some View {
        // Jede Minute neu, denn welche Mahlzeit dran ist, hängt an der Uhrzeit
        TimelineView(.everyMinute) { _ in
            Button { open = true } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Essen").font(.body.weight(.semibold))
                        Text(text).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(type.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.85).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 12)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
                }
                .frame(minHeight: 72)
            }
            .buttonStyle(RowButton())
        }
        .sheet(isPresented: $open) { FoodView() }
        .onAppear { if Demo.value("-open")?.hasPrefix("food") == true { open = true } }
    }

    private var text: String {
        let hour = Calendar.current.component(.hour, from: Demo.now)
        guard let s = FoodPlan.current(FoodPlan.slots(store.data, on: store.today), hour: hour) else { return "Vorschläge für heute" }
        let trained = s.after && store.data.session(on: store.today) != nil
        return (trained ? "Nach dem Training: " : "\(s.meal.label): ") + s.dish.name
    }
}

// MARK: Heute

/// Was es heute geben kann, eine Mahlzeit nach der anderen auf dem Weg der Sonne
struct FoodView: View {
    enum Page: String, Hashable { case list, avoid, science }

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var pages: [Page] = []
    /// Selbst gewählt. nil heißt: die Mahlzeit, die gerade dran ist
    @State private var picked = Demo.value("-meal").flatMap(Meal.init)

    var body: some View {
        let slots = FoodPlan.slots(store.data, on: store.today)
        let now = FoodPlan.current(slots, hour: Calendar.current.component(.hour, from: Demo.now))
        let slot = slots.first { $0.meal == picked } ?? now
        NavigationStack(path: $pages) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let slot {
                        SunPath(meals: slots.map(\.meal), selected: slot.meal) { m in withAnimation(.smooth(duration: 0.55)) { picked = m } }
                            .padding(.horizontal, -24)
                        DishView(slot: slot) { swap(slot.meal) }.padding(.top, 14)
                    }
                    if let hint = FoodPlan.hint(store.data, on: store.today) { football(hint).padding(.top, 30) }
                    rules.padding(.top, 38)
                    more.padding(.top, 30)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 36)
            }
            .scrollIndicators(.hidden)
            .modifier(DemoScroll())
            .background(.black)
            .navigationTitle("Essen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { pages = [.list] } label: { Image(systemName: "cart") }.accessibilityLabel("Einkaufszettel")
                }
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } }
            }
            .navigationDestination(for: Page.self) { p in
                switch p {
                case .list: ShoppingView()
                case .avoid: AvoidView()
                case .science: ScienceView(groups: [.food])
                }
            }
        }
        .onAppear { if let o = Demo.value("-open"), o.hasPrefix("food-"), let p = Page(rawValue: String(o.dropFirst(5))) { pages = [p] } }
    }

    private func swap(_ m: Meal) {
        picked = m
        withAnimation(.snappy) { store.update { FoodPlan.swap(&$0, m, on: store.today) } }
    }

    private func football(_ hint: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "soccerball").font(.system(size: 22)).frame(width: 26)
            Text(hint).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(Ink.fill, in: .rect(cornerRadius: 22))
    }

    // MARK: Regeln

    private var rules: some View {
        VStack(alignment: .leading, spacing: 0) {
            Section_(title: "Mehr musst du dir nicht merken").padding(.bottom, 8)
            rule(1, "Viermal am Tag essen", "Mit Eiweiß bei jeder Mahlzeit, das steckt in jedem Vorschlag.")
            rule(2, "Satt essen", "Muskeln brauchen genug Energie. Lass nichts aus.")
            rule(3, "Nach dem Training essen", "In den nächsten zwei Stunden reicht.")
            rule(4, "Acht bis zehn Stunden schlafen", "Im Schlaf erholen sich deine Muskeln.")
        }
    }

    private func rule(_ n: Int, _ title: String, _ note: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text("\(n)").font(.tall(30)).frame(width: 16, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold))
                Text(note).font(.subheadline).foregroundStyle(Ink.soft)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .top) { Hairline() }
        .accessibilityElement(children: .combine)
    }

    // MARK: Weiter

    private var more: some View {
        VStack(alignment: .leading, spacing: 0) {
            Hairline()
            link("Einkaufszettel", "Für heute und die nächsten zwei Tage", .list)
            Hairline()
            link("Was du isst", AvoidView.words(store.data.avoid), .avoid)
            Hairline()
            link("Was die Studien sagen", "Warum Ascend dir das vorschlägt", .science)
            Hairline()
        }
    }

    private func link(_ title: String, _ note: String, _ page: Page) -> some View {
        Button { pages = [page] } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold))
                    Text(note).font(.subheadline).foregroundStyle(Ink.soft).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 12)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
            }
            .frame(minHeight: 72)
        }
        .buttonStyle(RowButton())
    }
}

// MARK: Sonne

/// Der Weg der Sonne über den Tag. Jede Mahlzeit ist ein Punkt, die Sonne steht über der gewählten.
private struct SunPath: View {
    var meals: [Meal]
    var selected: Meal
    var tap: (Meal) -> Void
    private let high: CGFloat = 132
    /// So weit darf das Licht nach oben über den Bogen hinaus
    private let air: CGFloat = 80

    var body: some View {
        let i = Double(meals.firstIndex(of: selected) ?? 0), n = Double(max(1, meals.count))
        ZStack(alignment: .top) {
            SunArc(at: (i + 0.5) / n, count: meals.count, air: air).frame(height: high + air).padding(.top, -air)
            HStack(alignment: .top, spacing: 0) {
                ForEach(meals) { m in
                    Button { tap(m) } label: {
                        Text(short(m)).font(.footnote.weight(m == selected ? .semibold : .regular)).foregroundStyle(m == selected ? Color.white : Ink.soft)
                            .lineLimit(1).minimumScaleFactor(0.7).padding(.top, high + 2)
                            .frame(maxWidth: .infinity, minHeight: high + 34, alignment: .top)
                    }
                    .buttonStyle(RowButton())
                    .accessibilityLabel(m.label)
                    .accessibilityAddTraits(m == selected ? .isSelected : [])
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sensoryFeedback(.selection, trigger: selected)
    }

    private func short(_ m: Meal) -> String {
        switch m {
        case .breakfast: return "Frühstück"
        case .lunch: return "Mittag"
        case .snack: return "Zwischendurch"
        case .dinner: return "Abend"
        }
    }
}

private struct SunArc: View, Animatable {
    /// 0…1, wo die Sonne gerade steht
    var at: Double
    var count: Int
    var air: Double

    var animatableData: Double {
        get { at }
        set { at = newValue }
    }

    var body: some View {
        Canvas { c, size in
            let w = Double(size.width), low = Double(size.height) - 14, top = air + 34
            // Eine flache Parabel, morgens und abends am Horizont
            func point(_ t: Double) -> CGPoint { CGPoint(x: t * w, y: low - (low - top) * 4 * t * (1 - t)) }
            func disc(_ p: CGPoint, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)) }
            func way(_ end: Double) -> Path { Path { p in p.addLines((0...80).map { point(end * Double($0) / 80) }) } }
            let sun = point(at), height = 4 * at * (1 - at)

            // Je höher die Sonne, desto heller ihr Licht, am Horizont glüht es
            var wide = c, near = c
            wide.addFilter(.blur(radius: 30))
            wide.fill(disc(sun, 44), with: .color((height < 0.6 ? Ink.ember : Ink.glow).opacity(0.75)))
            near.addFilter(.blur(radius: 13))
            near.fill(disc(sun, 21), with: .color(Ink.gain.opacity(0.95)))

            let edge = Gradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(0.3), location: 0.14), .init(color: .white.opacity(0.3), location: 0.86), .init(color: .white.opacity(0), location: 1)])
            c.stroke(way(1), with: .linearGradient(edge, startPoint: .zero, endPoint: CGPoint(x: w, y: 0)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            let trail = Gradient(colors: [Ink.gain.opacity(0), Ink.gain])
            c.stroke(way(at), with: .linearGradient(trail, startPoint: .zero, endPoint: CGPoint(x: sun.x, y: 0)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            for i in 0..<count {
                let p = point((Double(i) + 0.5) / Double(max(1, count)))
                c.fill(disc(p, 6), with: .color(.black))
                c.fill(disc(p, 3.4), with: .color(.white.opacity(p.x <= sun.x ? 0.9 : 0.5)))
            }
            c.fill(disc(sun, 11), with: .color(Ink.core))
        }
        .accessibilityHidden(true)
    }
}

// MARK: Gericht

/// Ein Gericht mit Zutaten und Schritten
private struct DishView: View {
    var slot: FoodPlan.Slot
    var swap: () -> Void
    @State private var turns = 0

    var body: some View {
        let d = slot.dish
        VStack(alignment: .leading, spacing: 0) {
            if slot.after { Text("Passt nach dem Training").font(.subheadline.weight(.semibold)).foregroundStyle(Ink.gain).padding(.bottom, 5) }
            VStack(alignment: .leading, spacing: 0) {
                // Immer Platz für zwei Zeilen, damit die Knöpfe beim Tauschen nicht springen
                Text(d.name).font(.title.weight(.bold)).lineLimit(3).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 72, alignment: .bottomLeading).accessibilityAddTraits(.isHeader)
                HStack(alignment: .top, spacing: 30) {
                    Figures(value: "\(d.minutes)", label: "Minuten")
                    Figures(value: "\(d.protein)\(Num.gap)g", label: "Eiweiß")
                    if d.toGo { away }
                }
                .padding(.top, 12)
            }
            .id(d.id)
            .transition(.blurReplace)
            Button {
                turns += 1
                swap()
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90").font(.system(size: 15, weight: .semibold)).rotationEffect(.degrees(Double(turns) * 180)).animation(.snappy(duration: 0.4), value: turns)
                    Text("Andere Idee")
                }
            }
            .buttonStyle(SolidButton(quiet: true))
            .padding(.top, 20)
            VStack(alignment: .leading, spacing: 0) {
                Section_(title: "Das brauchst du").padding(.bottom, 6)
                ForEach(d.parts) { p in
                    Text(p.name).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).overlay(alignment: .top) { Hairline() }
                }
                Section_(title: "So geht es").padding(.top, 28).padding(.bottom, 6)
                ForEach(Array(d.steps.enumerated()), id: \.offset) { i, t in
                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                        Text("\(i + 1)").font(.tall(30)).frame(width: 16, alignment: .leading)
                        Text(t).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 11)
                    .overlay(alignment: .top) { Hairline() }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, 30)
            .id("more" + d.id)
            .transition(.opacity)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: turns)
    }

    private var away: some View {
        VStack(alignment: .leading, spacing: 2) {
            Image(systemName: "takeoutbag.and.cup.and.straw").font(.system(size: 25)).frame(height: 50)
            Text("Zum Mitnehmen").font(.footnote).foregroundStyle(Ink.soft).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Einkaufszettel

struct ShoppingView: View {
    @Environment(AppStore.self) private var store
    /// Schon im Wagen. Gilt nur, solange der Zettel offen ist.
    @State private var got: Set<String> = []

    var body: some View {
        let items = FoodPlan.shopping(store.data, from: store.today, hour: Calendar.current.component(.hour, from: Demo.now))
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Für heute und die nächsten zwei Tage, für eine Person. Öl, Salz und Gewürze stehen nicht drauf.")
                    .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                ForEach(shelves(items), id: \.name) { s in
                    Section_(title: s.name).padding(.top, 26).padding(.bottom, 4)
                    ForEach(s.items) { i in row(i) }
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .background(.black)
        .navigationTitle("Einkaufszettel")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { ShareLink(item: items.map(\.shopping).joined(separator: "\n")) } }
    }

    private func row(_ i: Ingredient) -> some View {
        let done = got.contains(i.id)
        return Button { if done { got.remove(i.id) } else { got.insert(i.id) } } label: {
            HStack(spacing: 12) {
                Text(i.shopping).strikethrough(done, color: Ink.soft).foregroundStyle(done ? Ink.faint : .white).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Tick(done: done)
            }
            .frame(minHeight: 54)
            .overlay(alignment: .top) { Hairline() }
        }
        .buttonStyle(RowButton())
        .animation(.snappy, value: done)
        .sensoryFeedback(.selection, trigger: done)
        .accessibilityAddTraits(done ? .isSelected : [])
    }

    private struct Shelf { var name: String; var items: [Ingredient] }

    private func shelves(_ items: [Ingredient]) -> [Shelf] {
        let names: [(Food.Shelf, String)] = [(.fresh, "Obst und Gemüse"), (.bread, "Brot"), (.cold, "Kühlregal"), (.frozen, "Tiefkühltruhe"), (.pantry, "Vorrat")]
        return names.compactMap { s, name in
            let l = items.filter { $0.food.shelf == s }
            return l.isEmpty ? nil : Shelf(name: name, items: l)
        }
    }
}

// MARK: Was du isst

struct AvoidView: View {
    @Environment(AppStore.self) private var store

    /// "Alles" oder "Alles außer Fisch und Nüsse"
    static func words(_ avoid: [FoodKind]?) -> String {
        let l = FoodKind.allCases.filter { avoid?.contains($0) == true }.map(\.label)
        guard let last = l.last else { return "Alles" }
        return "Alles außer " + (l.count == 1 ? last : l.dropLast().joined(separator: ", ") + " und " + last)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Schalt aus, was du nicht isst oder nicht verträgst. Dann kommt kein Vorschlag mehr damit.")
                    .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 8).padding(.bottom, 18)
                ForEach(FoodKind.allCases) { k in
                    Toggle(isOn: eats(k)) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(k.label).font(.body.weight(.semibold))
                            Text(k.note).font(.subheadline).foregroundStyle(Ink.soft)
                        }
                    }
                    .frame(minHeight: 72)
                    .overlay(alignment: .top) { Hairline() }
                }
                Text("Bei einer Allergie lies trotzdem immer, was auf der Packung steht.")
                    .font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
            }
            .tint(Ink.gain)
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .background(.black)
        .navigationTitle("Was du isst")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func eats(_ k: FoodKind) -> Binding<Bool> {
        Binding(get: { store.data.avoid?.contains(k) != true }, set: { on in
            store.update { d in
                let l = (d.avoid ?? []).filter { $0 != k } + (on ? [] : [k])
                d.avoid = l.isEmpty ? nil : l
            }
        })
    }
}
