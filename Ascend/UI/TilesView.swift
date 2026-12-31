import Photos
import SwiftUI

/// Ganz oben in der Statistik: jeden Tag ein Kästchen, trainierte in Rot. Monat oder Jahr, mit einem Tipp in Fotos.
struct TilesCard: View {
    @Environment(AppStore.self) private var store
    @State private var span: Tiles.Span?
    @State private var saved: Bool?
    @State private var busy = false

    private var now: Tiles.Span {
        if let v = Demo.value("-tiles"), span == nil { return v == "year" ? .year(store.today.ymd.y) : .month(Month(store.today)) }
        return span ?? Tiles.start(store.today)
    }

    var body: some View {
        let t = Tiles.of(store.data, now, today: store.today)
        VStack(alignment: .leading, spacing: 0) {
            Segments(options: [false, true], selected: now.isYear, name: { $0 ? "Jahr" : "Monat" }) { y in go(other(y)) }
            HStack(spacing: 8) {
                Text(t.span.title).font(.title3.weight(.semibold))
                Spacer()
                arrow("chevron.left", now.isYear ? "Jahr davor" : "Monat davor", -1)
                arrow("chevron.right", now.isYear ? "Jahr danach" : "Monat danach", 1)
            }
            .padding(.top, 18)
            TilesBody(tiles: t).padding(.top, 6)
            Button { save(t) } label: {
                Label(saved == true ? "In Fotos gespeichert" : "Als Bild speichern", systemImage: saved == true ? "checkmark" : "arrow.down.to.line")
            }
            .buttonStyle(SolidButton(quiet: true))
            .disabled(busy)
            .padding(.top, 22)
            if saved == false {
                Text("Das ging nicht. Erlaub Ascend in den iPhone-Einstellungen unter Apps, Ascend, Fotos das Hinzufügen.")
                    .font(.footnote).foregroundStyle(Ink.soft).padding(.top, 10).fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(.snappy, value: now)
        .sensoryFeedback(.success, trigger: saved) { _, v in v == true }
    }

    private func go(_ s: Tiles.Span) { span = s; saved = nil }

    /// Beim Umschalten in derselben Zeit bleiben
    private func other(_ year: Bool) -> Tiles.Span {
        switch now {
        case let .month(m): return year ? .year(m.year) : now
        case let .year(y): return year ? now : .month(y == store.today.ymd.y ? Month(store.today) : Month(Day(y, 12, 1)))
        }
    }

    private func arrow(_ icon: String, _ name: String, _ by: Int) -> some View {
        let to = now.moved(by), on = Tiles.exists(to, store.data, today: store.today)
        return Button { go(to) } label: {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).frame(width: 44, height: 44)
                .glassEffect(.regular.interactive(), in: .circle).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .disabled(!on)
        .opacity(on ? 1 : 0.3)
        .accessibilityLabel(name)
    }

    /// Nur Kästchen und Zahlen: keine Fotos, kein Name
    private func save(_ t: Tiles) {
        let card = VStack(alignment: .leading, spacing: 0) {
            Text(t.span.title).font(.system(size: 20, weight: .semibold))
            TilesBody(tiles: t).padding(.top, 6)
            Text("Ascend").font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.faint).padding(.top, 26)
        }
        .foregroundStyle(.white)
        .padding(28)
        .frame(width: 400)
        .background(.black)
        let maker = ImageRenderer(content: card)
        maker.scale = 3
        guard let png = maker.uiImage?.pngData() else { saved = false; return }
        busy = true
        Task {
            let ok = await Album.add(png)
            busy = false
            withAnimation(.snappy) { saved = ok }
        }
    }
}

/// Legt ein Bild in Fotos ab. Ascend darf dort nur hinzufügen, nichts ansehen.
enum Album {
    static func add(_ png: Data) async -> Bool {
        let may = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard may == .authorized || may == .limited else { return false }
        do {
            try await PHPhotoLibrary.shared().performChanges { PHAssetCreationRequest.forAsset().addResource(with: .photo, data: png, options: nil) }
            return true
        } catch { return false }
    }
}

/// Zahl, Kästchen und Fakten. In der App und auf dem Bild gleich.
struct TilesBody: View {
    var tiles: Tiles

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(tiles.days)").font(.tall(104)).lineLimit(1).contentTransition(.numericText())
                Text(tiles.word).font(.title3.weight(.semibold))
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityElement(children: .combine)
            Group {
                if tiles.span.isYear { year } else { month }
            }
            .dynamicTypeSize(...DynamicTypeSize.large)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
            if !tiles.facts.isEmpty { facts.padding(.top, 26) }
        }
    }

    static func color(_ c: Tiles.Cell) -> Color {
        switch c.heat {
        case 1: return Color(red: 0.62, green: 0.11, blue: 0.13)
        case 2: return Color(red: 0.86, green: 0.16, blue: 0.17)
        case 3: return Color(red: 1.0, green: 0.29, blue: 0.26)
        default: return .white.opacity(c.blank ? 0.05 : 0.13)
        }
    }

    // MARK: Monat

    private var month: some View {
        let weeks = Tiles.columns(tiles.cells)
        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    Text(["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"][i]).font(.caption.weight(.semibold)).foregroundStyle(Ink.soft).frame(maxWidth: .infinity)
                }
            }
            ForEach(weeks.indices, id: \.self) { w in
                HStack(spacing: 6) {
                    ForEach(0..<7, id: \.self) { i in big(weeks[w][i]) }
                }
            }
        }
        .padding(.top, 8)
    }

    @ViewBuilder private func big(_ c: Tiles.Cell?) -> some View {
        if let c {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Self.color(c))
                .overlay { Text("\(c.day.ymd.d)").font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(.white.opacity(c.heat > 0 ? 1 : c.blank ? 0.3 : 0.6)) }
                .frame(maxWidth: .infinity).frame(height: 40)
        } else {
            Color.clear.frame(maxWidth: .infinity).frame(height: 40)
        }
    }

    // MARK: Jahr

    private var year: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(0..<2, id: \.self) { h in HalfYear(cells: tiles.halves[h]) }
        }
        .padding(.top, 10)
    }

    // MARK: Fakten

    private var facts: some View {
        let rows = stride(from: 0, to: tiles.facts.count, by: 2).map { Array(tiles.facts[$0..<min($0 + 2, tiles.facts.count)]) }
        return VStack(alignment: .leading, spacing: 18) {
            ForEach(rows.indices, id: \.self) { r in
                HStack(alignment: .top, spacing: 16) {
                    ForEach(rows[r]) { f in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.value).font(.tall(40)).lineLimit(1).minimumScaleFactor(0.6)
                            Text(f.label).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                    if rows[r].count == 1 { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                }
            }
        }
    }

    private var spoken: String {
        let d = tiles.cells.filter { $0.heat > 0 }.map(\.day)
        if d.isEmpty { return "Noch kein Training" }
        if tiles.span.isYear {
            return Dictionary(grouping: d) { $0.ymd.m }.sorted { $0.key < $1.key }.map { "\(Day.months[$0.key - 1]) \($0.value.count)" }.joined(separator: ", ")
        }
        return "Trainiert am " + d.map { "\($0.ymd.d)." }.joined(separator: ", ")
    }
}

/// Sechs Monate, eine Spalte pro Woche
private struct HalfYear: View {
    var cells: [Tiles.Cell]
    private let gap = 2.5

    var body: some View {
        let cols = Tiles.columns(cells)
        // Beide Hälften gleich groß, auch wenn eine nur 26 Wochen hat
        Canvas { c, size in
            let a = (Double(size.width) - 26 * gap) / 27, top = 18.0
            for (x, col) in cols.enumerated() {
                let left = Double(x) * (a + gap)
                if let d = col.compactMap({ $0 }).first(where: { $0.day.ymd.d == 1 })?.day {
                    c.draw(Text(String(Day.months[d.ymd.m - 1].prefix(3))).font(.system(size: 11, weight: .semibold)).foregroundStyle(Ink.soft), at: CGPoint(x: left, y: 0), anchor: .topLeading)
                }
                for (y, cell) in col.enumerated() {
                    guard let cell else { continue }
                    c.fill(Path(roundedRect: CGRect(x: left, y: top + Double(y) * (a + gap), width: a, height: a), cornerRadius: 2.6, style: .continuous), with: .color(TilesBody.color(cell)))
                }
            }
        }
        // 27 Spalten, 7 Zeilen und die Monatsnamen
        .aspectRatio(342 / 104, contentMode: .fit)
    }
}
