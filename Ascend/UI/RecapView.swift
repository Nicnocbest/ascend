import SwiftUI

/// Der Einstieg im Report: erst wächst das Sternbild, ab dem letzten Tag geht der Rückblick auf
struct RecapCard: View {
    @Environment(AppStore.self) private var store
    @State private var shown: Month?

    var body: some View {
        let entry = RecapEntry.on(store.today, start: store.data.startDay)
        VStack(alignment: .leading, spacing: 0) {
            if entry.open { open(entry) } else { growing(entry) }
            if !entry.earlier.isEmpty { older(entry.earlier) }
        }
        .fullScreenCover(item: $shown) { RecapView(month: $0) }
        .onAppear { if Demo.value("-open") == "recap" { shown = Month(store.today) } }
    }

    /// Ruhige Zeile, solange der Monat läuft
    private func growing(_ e: RecapEntry) -> some View {
        let note = e.left == 1 ? "noch 1 Tag" : "noch \(e.left) Tage"
        return VStack(spacing: 0) {
            Hairline()
            HStack(spacing: 16) {
                words("Dein \(e.month.name)", note)
                preview(e.month, 62)
            }
            .padding(.vertical, 12)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Dein \(e.month.name), \(note). Dein Sternbild hat bisher \(stars(e.month).count == 1 ? "einen Stern" : "\(stars(e.month).count) Sterne").")
            Hairline()
        }
    }

    /// Fertig: größer, mit dem ganzen Sternbild
    private func open(_ e: RecapEntry) -> some View {
        Button { shown = e.month } label: {
            HStack(spacing: 16) {
                words("Dein \(e.month.name)", "Dein Rückblick ist da.")
                preview(e.month, 108)
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(Ink.soft)
            }
            .padding(20)
            .background(Ink.fill, in: .rect(cornerRadius: 26))
        }
        .buttonStyle(RowButton())
        .accessibilityLabel("Dein \(e.month.name). Dein Rückblick ist da.")
    }

    private func words(_ title: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.title3.weight(.semibold))
            Text(note).font(.subheadline).foregroundStyle(Ink.soft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stars(_ month: Month) -> [Day] {
        Recap.of(store.data, month, today: store.today).stars
    }

    private func preview(_ month: Month, _ width: CGFloat) -> some View {
        ConstellationView(month: month, days: stars(month), small: true)
            .frame(width: width, height: width * Asterism.height)
    }

    private func older(_ months: [Month]) -> some View {
        Menu {
            ForEach(months) { m in Button("\(m.name) \(String(m.year))") { shown = m } }
        } label: {
            Text("Frühere Monate").font(.subheadline.weight(.semibold)).foregroundStyle(Ink.soft).frame(minHeight: 44).contentShape(.rect)
        }
        .padding(.top, 4)
    }
}

/// Der Rückblick: wenige ruhige Seiten, weiter geht es nur, wenn du tippst oder wischst
struct RecapView: View {
    var month: Month
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var at = 0
    @State private var reveal = 0.0
    @State private var picture: Image?

    var body: some View {
        let r = Recap.of(store.data, month, today: store.today)
        let pages = r.pages
        let index = min(at, pages.count - 1)
        let page = pages[index]
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            content(r, page)
                .id(index)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Seite \(index + 1) von \(pages.count). \(r.spoken(page, start: store.data.startDay))")
                .accessibilityAdjustableAction { d in turn(d == .increment ? 1 : -1, pages.count) }
                .transition(.opacity)
            touch(pages.count)
            top(index, pages.count)
        }
        .overlay(alignment: .bottom) { if page == .stars, !r.stars.isEmpty { share } }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .preferredColorScheme(.dark)
        .sensoryFeedback(.selection, trigger: at)
        .onAppear {
            if let p = Demo.value("-page").flatMap(Int.init) { at = max(0, min(p, pages.count - 1)) }
            withAnimation(calm ? nil : .easeOut(duration: 1.6)) { reveal = 1 }
        }
        .task { picture = render(r) }
    }

    private func turn(_ by: Int, _ count: Int) {
        let next = max(0, min(count - 1, at + by))
        guard next != at else { return }
        withAnimation(calm ? nil : .easeInOut(duration: 0.3)) { at = next }
    }

    /// Links tippen geht zurück, sonst weiter. Wischen geht in beide Richtungen.
    private func touch(_ count: Int) -> some View {
        GeometryReader { g in
            Color.clear
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onEnded { v in
                    let dx = v.translation.width
                    if dx < -40 { turn(1, count) } else if dx > 40 { turn(-1, count) } else if abs(dx) < 12, abs(v.translation.height) < 12 {
                        turn(v.startLocation.x < g.size.width * 0.3 ? -1 : 1, count)
                    }
                })
        }
        .accessibilityHidden(true)
    }

    private func top(_ index: Int, _ count: Int) -> some View {
        VStack(alignment: .trailing, spacing: 8) {
            HStack(spacing: 5) {
                ForEach(0..<count, id: \.self) { i in
                    Capsule().fill(Color.white.opacity(i <= index ? 0.95 : 0.22)).frame(height: 3)
                }
            }
            .accessibilityHidden(true)
            Button { dismiss() } label: { GlassIcon(name: "xmark", size: 15) }
                .buttonStyle(.plain)
                .accessibilityLabel("Schließen")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    // MARK: Seiten

    @ViewBuilder private func content(_ r: Recap, _ page: Recap.Page) -> some View {
        switch page {
        case .cover: cover(r)
        case .training: sheet("Training") { training(r) }
        case .face: sheet("Dein Gesicht") { face(r) }
        case .sleep: sheet("Schlaf") { sleep(r) }
        case .habits: sheet("Drangeblieben") { habits(r) }
        case .stars: sky(r)
        }
    }

    private func sheet<C: View>(_ title: String, @ViewBuilder _ inside: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.largeTitle.weight(.bold)).padding(.top, 76)
            Spacer(minLength: 16)
            inside()
            Spacer(minLength: 16)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func cover(_ r: Recap) -> some View {
        let last = min(store.today, month.last)
        return GeometryReader { g in
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    DawnView(shape: Ascent.shape(store.data, today: last), stars: r.stars.map(\.index), top: Double(g.size.height) * 0.30, reveal: reveal,
                             quiet: [CGRect(x: 0, y: 0, width: Double(g.size.width), height: Double(g.size.height) * 0.17)])
                        .frame(height: g.size.height * 0.84)
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(r.title).font(.tall(76)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(r.span(start: store.data.startDay)).font(.body).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 24)
                .padding(.top, 72)
            }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private func training(_ r: Recap) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(r.trainings)").font(.tall(190)).lineLimit(1).minimumScaleFactor(0.5)
            Text(r.trainingWord).font(.title2.weight(.semibold))
            Text(r.setLine).foregroundStyle(Ink.soft).padding(.top, 4)
            if let c = r.trainingCompare { Text(c).foregroundStyle(Ink.soft).padding(.top, 2) }
            if let g = r.gain {
                Hairline().padding(.vertical, 28)
                Text("Am stärksten zugelegt").font(.subheadline).foregroundStyle(Ink.soft)
                Text(Num.change(g.percent)).font(.tall(76)).foregroundStyle(Ink.gain)
                Text(g.name).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func face(_ r: Recap) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(r.faces) { f in
                VStack(spacing: 10) {
                    Color.clear.aspectRatio(0.66, contentMode: .fit)
                        .overlay { Photo(file: f.file) }
                        .clipShape(.rect(cornerRadius: 22))
                    Text(f.day.dayMonth).font(.subheadline).foregroundStyle(Ink.soft)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, -8)
    }

    private func sleep(_ r: Recap) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Num.hours(r.sleep ?? 0)).font(.tall(170)).lineLimit(1).minimumScaleFactor(0.5)
            Text("Stunden im Schnitt pro Nacht").font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            if let c = r.sleepCompare { Text(c).foregroundStyle(Ink.soft).padding(.top, 4) }
            if let b = r.best {
                Hairline().padding(.vertical, 28)
                Text("Beste Nacht").font(.subheadline).foregroundStyle(Ink.soft)
                Text(Num.hours(b.hours)).font(.tall(76))
                Text("zum \(b.day.longName), \(b.day.dayMonth)").font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func habits(_ r: Recap) -> some View {
        VStack(spacing: 0) {
            ForEach(r.habits, id: \.name) { h in
                Hairline()
                HStack {
                    Text(h.name).font(.body.weight(.semibold))
                    Spacer()
                    Text("\(h.value)").font(.tall(52))
                }
                .frame(minHeight: 84)
            }
            Hairline()
        }
    }

    // MARK: Sternbild

    private func sky(_ r: Recap) -> some View {
        VStack(spacing: 0) {
            Text(r.title).font(.title2.weight(.semibold)).padding(.top, 64)
            ConstellationView(month: month, days: r.stars)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 12)
            Text(r.starLine).font(.title3.weight(.semibold)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, r.stars.isEmpty ? 40 : 96)
        }
        .padding(.horizontal, 24)
    }

    @ViewBuilder private var share: some View {
        if let picture {
            ShareLink(item: picture, preview: SharePreview("Sternbild \(month.name)", image: picture)) { Text("Als Bild sichern") }
                .buttonStyle(SolidButton(quiet: true))
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
        }
    }

    /// Nur Sterne und Monat: keine Fotos, kein Name
    private func render(_ r: Recap) -> Image? {
        guard !r.stars.isEmpty else { return nil }
        let card = VStack(spacing: 16) {
            ConstellationView(month: month, days: r.stars, moving: false).frame(width: 340, height: 340 * Asterism.height)
            Text("\(month.name) \(String(month.year))").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
        }
        .padding(.vertical, 40)
        .frame(width: 390)
        .background(.black)
        let maker = ImageRenderer(content: card)
        maker.scale = 3
        return maker.uiImage.map { Image(uiImage: $0) }
    }
}

/// Zeichnet ein Sternbild: erst gehen die Sterne nacheinander auf, dann ziehen sich die Linien
struct ConstellationView: View {
    var month: Month
    var days: [Day]
    var small = false
    var moving = true
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var t = 0.0

    var body: some View {
        let still = small || !moving || calm
        Sketch(figure: Asterism(month, days), dust: small ? [] : Asterism.dust(month), small: small, t: still ? 1 : t)
            .onAppear {
                guard !still else { return }
                withAnimation(.linear(duration: min(3.4, 1.6 + 0.07 * Double(days.count)))) { t = 1 }
            }
            .accessibilityHidden(true)
    }

    private struct Sketch: View, Animatable {
        var figure: Asterism
        var dust: [Asterism.Speck]
        var small: Bool
        var t: Double

        var animatableData: Double {
            get { t }
            set { t = newValue }
        }

        var body: some View {
            Canvas { c, size in
                let unit = min(Double(size.width), Double(size.height) / Asterism.height)
                let left = (Double(size.width) - unit) / 2, top = (Double(size.height) - unit * Asterism.height) / 2
                // Maße gelten für 340 Punkte Breite
                let k = small ? max(0.55, unit / 160) : unit / 340
                func spot(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: left + x * unit, y: top + y * unit) }
                for d in dust { c.fill(disc(spot(d.x, d.y), d.size * k), with: .color(.white.opacity(d.light))) }
                if figure.stars.isEmpty {
                    // Noch leer: ein Platz für den ersten Stern
                    c.stroke(disc(spot(0.5, Asterism.height / 2), 4), with: .color(.white.opacity(0.34)), style: StrokeStyle(lineWidth: 1, dash: [2, 2.5]))
                }
                lines(c, k, spot)
                for (i, s) in figure.stars.enumerated() {
                    let part = min(1, max(0, (t - 0.5 * Double(i) / Double(figure.stars.count)) / 0.1))
                    if part > 0 { star(c, spot(s.x, s.y), s.rank, k, part) }
                }
            }
        }

        private func disc(_ p: CGPoint, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: Double(p.x) - r, y: Double(p.y) - r, width: 2 * r, height: 2 * r)) }

        private func radius(_ rank: Int) -> Double { rank == 2 ? 4 : rank == 1 ? 2.6 : 1.5 }

        /// Die Linien enden vor den Sternen, wie auf einer Sternkarte
        private func lines(_ c: GraphicsContext, _ k: Double, _ spot: (Double, Double) -> CGPoint) {
            let n = Double(max(1, figure.lines.count))
            for (j, l) in figure.lines.enumerated() {
                let part = min(1, max(0, (t - 0.58 - 0.34 * Double(j) / n) / 0.08))
                guard part > 0 else { continue }
                let s = figure.stars[l.a], e = figure.stars[l.b]
                let a = spot(s.x, s.y), b = spot(e.x, e.y)
                let dx = Double(b.x - a.x), dy = Double(b.y - a.y), long = max(0.001, hypot(dx, dy))
                let gap = small ? 1.6 : 5.0
                let from = (radius(s.rank) + gap) * k, to = long - (radius(e.rank) + gap) * k
                guard to > from else { continue }
                let end = from + (to - from) * part
                var path = Path()
                path.move(to: CGPoint(x: Double(a.x) + dx * from / long, y: Double(a.y) + dy * from / long))
                path.addLine(to: CGPoint(x: Double(a.x) + dx * end / long, y: Double(a.y) + dy * end / long))
                c.stroke(path, with: .color(.white.opacity(l.main ? 0.44 : 0.24)), style: StrokeStyle(lineWidth: max(0.6, 0.9 * k), lineCap: .round))
            }
        }

        private func star(_ c: GraphicsContext, _ p: CGPoint, _ rank: Int, _ k: Double, _ part: Double) {
            let r = radius(rank) * k * (0.5 + 0.5 * part)
            if rank == 2 {
                let halo = 18 * k
                c.fill(disc(p, halo), with: .radialGradient(Gradient(colors: [Ink.core.opacity(0.42 * part), Ink.core.opacity(0)]), center: p, startRadius: 0, endRadius: CGFloat(halo)))
                if !small {
                    let arm = 11 * k * part, x = Double(p.x), y = Double(p.y)
                    var cross = Path()
                    cross.move(to: CGPoint(x: x - arm, y: y))
                    cross.addLine(to: CGPoint(x: x + arm, y: y))
                    cross.move(to: CGPoint(x: x, y: y - arm))
                    cross.addLine(to: CGPoint(x: x, y: y + arm))
                    c.stroke(cross, with: .color(Ink.core.opacity(0.45 * part)), style: StrokeStyle(lineWidth: 0.7 * k, lineCap: .round))
                }
            }
            c.fill(disc(p, r), with: .color(.white.opacity((rank == 2 ? 1 : rank == 1 ? 0.9 : 0.7) * part)))
        }
    }
}
