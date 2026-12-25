import SwiftUI

/// Was über Wochen für ein definierteres Gesicht sorgt. Liegt in der Navigation von „Haut“, bringt deshalb keine eigene mit.
struct ContourView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(Contour.lead).font(.title.weight(.bold)).fixedSize(horizontal: false, vertical: true).padding(.top, 12).accessibilityAddTraits(.isHeader)
                Text(Contour.rest).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 8).padding(.bottom, 26)
                ForEach(Contour.rows(store.data, store.today)) { r in
                    Hairline()
                    ContourRow(row: r).padding(.top, 22).padding(.bottom, 24)
                }
                Hairline()
                Text(Contour.legend).font(.footnote).foregroundStyle(Ink.soft).padding(.top, 14)
                Section_(title: "Was nichts bringt").padding(.top, 34)
                Text(Contour.myth).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 8).padding(.bottom, 22)
                studies
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .modifier(DemoScroll())
        .background(.black)
        .navigationTitle("Definierteres Gesicht")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { Demo.evenings(store) }
    }

    private var studies: some View {
        VStack(spacing: 0) {
            Hairline()
            NavigationLink { ScienceView(groups: [.skin]) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Was die Studien sagen").font(.body.weight(.semibold))
                        Text("Auch zu Schwellungen und Schlaf").font(.subheadline).foregroundStyle(Ink.soft)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 12)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
                }
                .frame(minHeight: 72)
            }
            .buttonStyle(RowButton())
            Hairline()
        }
    }
}

/// Ein Punkt: wo du gerade stehst, die letzten Tage als Striche und ein Satz dazu
private struct ContourRow: View {
    var row: Contour.Row
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .lastTextBaseline, spacing: 12) {
                Text(row.title).font(.body.weight(.semibold))
                Spacer(minLength: 0)
                // Noch keine Zahl, aber schon ein paar Tage
                if row.value.isEmpty, row.marks.contains(where: { $0 != .none }) { marks }
            }
            if !row.value.isEmpty { figures.padding(.top, 8) }
            Text(row.text).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, row.value.isEmpty ? 5 : 9)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([row.title, row.spoken, row.text].filter { !$0.isEmpty }.joined(separator: ", "))
    }

    private var figures: some View {
        // Bei sehr großer Schrift stehen die Striche darunter
        let line = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: 12))
        return line {
            HStack(alignment: .lastTextBaseline, spacing: 9) {
                Text(row.value).font(.tall(64)).lineLimit(1).fixedSize().contentTransition(.numericText()).padding(.leading, -2).frame(height: 58)
                Text(row.unit).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            }
            if !type.isAccessibilitySize { Spacer(minLength: 0) }
            marks
        }
    }

    private var marks: some View {
        HStack(alignment: .bottom, spacing: 7) {
            ForEach(row.marks.indices, id: \.self) { i in
                let m = row.marks[i]
                Capsule().fill(Color.white.opacity(m == .good ? 1 : m == .less ? 0.26 : 0.34)).frame(width: 3, height: m == .none ? 3 : 24)
            }
        }
    }
}

/// Nur für Screenshots: -open contour
struct ContourDemo: ViewModifier {
    @State private var open = Demo.value("-open") == "contour"

    func body(content: Content) -> some View {
        content.sheet(isPresented: $open) {
            NavigationStack {
                ContourView().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { open = false } } }
            }
        }
    }
}
