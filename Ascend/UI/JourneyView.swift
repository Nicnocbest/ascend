import PhotosUI
import SwiftUI

struct JourneyView: View {
    @Environment(AppStore.self) private var store
    @State private var angle = Demo.value("-angle").flatMap(Angle.init) ?? .front
    /// true: Vergleich mit deinem alten Foto, false: mit dem ersten Foto aus der App
    @State private var fromOld = true
    @State private var importing = false
    @State private var film = false
    @State private var scan = false
    @State private var allLifts = false
    /// Im Filmstreifen gewähltes Foto
    @State private var picked: UUID?

    private var today: Day { store.today }
    private var shots: [FaceEntry] { store.data.faces(angle) }
    private var old: FaceEntry? { shots.first { !$0.guided } }
    private var firstApp: FaceEntry? { shots.first(where: \.guided) }
    private var start: FaceEntry? { fromOld ? old ?? firstApp : firstApp ?? old }
    private var last: FaceEntry? { shots.last }
    private var after: FaceEntry? { shots.first { $0.id == picked } ?? last }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenTitle(text: "Journey") {
                    if shots.count > 2 {
                        Button { film = true } label: { GlassLabel(text: "Zeitraffer", icon: "play.fill") }.buttonStyle(.plain)
                    }
                }
                face
                if angle == .front { changes.padding(.top, 14) }
                hair.padding(.top, 38)
                body_.padding(.top, 38)
                strength.padding(.top, 38)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .modifier(DemoScroll())
        .modifier(TopEdge())
        .background(.black)
        .sheet(isPresented: $importing) { ImportView(angle: angle) }
        .fullScreenCover(isPresented: $film) { FilmView(faces: shots) }
        .fullScreenCover(isPresented: $scan) { BodyCaptureView() }
        .onAppear { if Demo.value("-open") == "film" { film = true }; if Demo.value("-open") == "import" { importing = true } }
    }

    // MARK: Gesicht

    @ViewBuilder private var face: some View {
        Segments(options: Angle.allCases, selected: angle, name: { $0.label }) { a in withAnimation(.snappy) { angle = a; picked = nil } }
            .padding(.top, 14)
        Group {
            if let a = start, let b = after, a.id != b.id || shots.count > 3 {
                CompareView(before: a, after: b)
            } else {
                empty
            }
        }
        .padding(.top, 16)
        if shots.count > 3 { Filmstrip(faces: shots, picked: $picked).id(angle).padding(.horizontal, -24).padding(.top, 10) }
        HStack {
            if old != nil, firstApp != nil {
                Menu {
                    Button("Seit \(String(old!.day.ymd.y))") { fromOld = true }
                    Button("Seit dem ersten App-Foto") { fromOld = false }
                } label: {
                    HStack(spacing: 5) {
                        Text(fromOld ? "Seit \(String(old!.day.ymd.y))" : "Seit dem ersten App-Foto")
                        Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
                    }
                    .frame(minHeight: 44)
                }
            }
            Spacer()
            if shots.count > 1 {
                if let o = old {
                    Menu {
                        Button("Spiegeln", systemImage: "arrow.left.and.right") { store.flip(o) }
                        Button("Anderes wählen", systemImage: "photo") { importing = true }
                    } label: { Text("Altes Foto").frame(minHeight: 44) }
                } else {
                    Button("Altes Foto wählen") { importing = true }.frame(minHeight: 44)
                }
            }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Ink.soft)
        .padding(.top, 4)
    }

    private var empty: some View {
        VStack(spacing: 14) {
            Image(systemName: "photo.on.rectangle.angled").font(.system(size: 30)).foregroundStyle(Ink.soft)
            Text(!shots.isEmpty ? "Ab dem zweiten Foto siehst du hier den Vergleich" : angle == .front ? "Wähl dein erstes Foto von 2025" : "Die Seiten macht die App sonntags. Hast du ein altes Bild, kannst du es hier wählen.").multilineTextAlignment(.center)
            if old == nil { Button("Foto wählen") { importing = true }.buttonStyle(SolidButton()).frame(width: 200) }
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .aspectRatio(512 / 680, contentMode: .fit)
        .background(Ink.fill, in: .rect(cornerRadius: 28))
    }

    // MARK: Was sich getan hat

    @ViewBuilder private var changes: some View {
        // Haare immer gegen das erste App-Foto, dort misst die Kamera sie genau
        let list = FaceTrend.Kind.allCases.compactMap { k in (k == .hair ? firstApp : start).flatMap { FaceTrend.change(k, from: $0, faces: shots) } }
        if !list.isEmpty {
            VStack(spacing: 0) {
                ForEach(list, id: \.kind) { c in
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(c.kind.title).font(.body.weight(.semibold))
                            Text(c.words).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.85)
                        }
                        Spacer(minLength: 8)
                        Spark(values: series(c.kind), color: c.sure && c.value > 0 ? Ink.gain : .white).frame(width: 64, height: 30)
                        Text(c.text).font(.tall(34)).foregroundStyle(c.sure && c.value > 0 ? Ink.gain : .white).frame(minWidth: 74, alignment: .trailing)
                    }
                    .frame(minHeight: 72)
                    .accessibilityElement(children: .combine)
                    if c.kind != list.last?.kind { Hairline() }
                }
            }
            if list.contains(where: { $0.sure && $0.value < 0 && $0.kind != .hair }) {
                Text("Haut und Augen schwanken, zum Beispiel nach kurzen Nächten. Entscheidend ist die Linie über Wochen.")
                    .font(.footnote).foregroundStyle(Ink.soft).padding(.top, 10).fixedSize(horizontal: false, vertical: true)
            }
            if fromOld, start?.guided == false {
                Text("Das Licht war auf dem alten Foto anders, deshalb ist dieser Vergleich nur grob. Genau wird er ab dem ersten App-Foto.")
                    .font(.footnote).foregroundStyle(Ink.soft).padding(.top, 10).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Werte so gedreht, dass nach oben immer besser heißt
    private func series(_ k: FaceTrend.Kind) -> [Double] {
        let v = shots.filter(\.guided).compactMap { $0.metrics[keyPath: k.key] }.suffix(45)
        let sign = k == .hair ? 1.0 : -1.0
        let a = Array(v)
        return a.indices.map { i in a[max(0, i - 3)...i].reduce(0, +) / Double(min(4, i + 1)) * sign }
    }

    // MARK: Mod Cut

    private var hair: some View {
        let s = store.data.settings, p = FaceTrend.modCut(s, today: today), left = s.modCut - today
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Section_(title: "Mod Cut")
                Text("\(Int((p * 100).rounded())) %").font(.tall(34))
            }
            Strands(length: p).frame(height: 118)
            Text(left > 0 ? "Seiten wachsen lassen. Ab dem \(s.modCut.dayMonth) reicht die Länge ungefähr für den Friseur." : "Lang genug. Du kannst zum Friseur.")
                .font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Körper

    private var body_: some View {
        let b = store.data.bodiesSorted
        return VStack(alignment: .leading, spacing: 0) {
            Section_(title: "Körper")
            if let first = b.first, let now = b.last {
                HStack(alignment: .top, spacing: 18) {
                    OutlineView(before: b.count > 1 ? first.front : [], after: now.front).frame(width: 150, height: 320)
                    VStack(alignment: .leading, spacing: 18) {
                        size("Schultern", first, now, \.shoulders)
                        size("Brust, breit", first, now, \.chest)
                        size("Brust, tief", first, now, \.chestDepth)
                        size("Oberarm", first, now, \.arm)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.top, 16)
                Text(b.count > 1 ? "Verglichen mit dem \(first.day.dayMonth). Unter einem Zentimeter ist es noch Messungenauigkeit." : "Dein erster Scan. In zwei Wochen siehst du den Unterschied.")
                    .font(.footnote).foregroundStyle(Ink.soft).padding(.top, 12).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Die App misst per Kamera, wie breit Schultern, Brust und Arme sind. Gespeichert werden nur Umriss und Zentimeter, kein Foto.")
                    .foregroundStyle(Ink.soft).padding(.top, 6).fixedSize(horizontal: false, vertical: true)
            }
            let next = store.data.nextBodyScan(from: today)
            Button(next == today ? "Körper-Scan starten" : "Nächster Scan am \(next.dayMonth)") { scan = true }
                .buttonStyle(SolidButton(quiet: next != today)).padding(.top, 18)
        }
    }

    @ViewBuilder private func size(_ name: String, _ a: BodyEntry, _ b: BodyEntry, _ k: KeyPath<BodyMetrics, Double?>) -> some View {
        if let v = b.metrics[keyPath: k] {
            let c = a.id == b.id ? nil : BodyMeasure.change(a, b, k)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.subheadline).foregroundStyle(Ink.soft)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(Num.de(v, 1)) cm").font(.tall(32))
                    if let c, c.sure { Text(Num.change(c.cm, digits: 1, unit: "")).font(.tall(24)).foregroundStyle(c.cm > 0 ? Ink.gain : Ink.soft) }
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: Kraft

    @ViewBuilder private var strength: some View {
        let list = Strength.changes(store.data).sorted { $0.change > $1.change }
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Section_(title: "Kraft")
                if let o = Strength.overall(store.data) { Text(Num.change(o)).font(.tall(34)).foregroundStyle(o > 0 ? Ink.gain : .white) }
            }
            if list.isEmpty {
                Text("Rechnet die App aus deinen Sätzen aus. Ab dem zweiten Training steht hier, um wie viel du stärker bist.")
                    .foregroundStyle(Ink.soft).padding(.top, 6).fixedSize(horizontal: false, vertical: true)
            } else {
                let few = allLifts ? list : Array(list.prefix(5))
                ForEach(few, id: \.exercise.id) { i in
                    HStack(spacing: 16) {
                        Text(i.exercise.name).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 8)
                        Spark(values: Strength.series(store.data, i.exercise.id).map(\.value), color: i.change > 0 ? Ink.gain : .white).frame(width: 64, height: 26)
                        Text(Num.change(i.change)).font(.tall(26)).frame(minWidth: 62, alignment: .trailing)
                    }
                    .frame(minHeight: 52)
                    .accessibilityElement(children: .combine)
                    if i.exercise != few.last?.exercise { Hairline() }
                }
                if list.count > 5 {
                    Button(allLifts ? "Weniger zeigen" : "Alle \(list.count) Übungen zeigen") { withAnimation(.snappy) { allLifts.toggle() } }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Ink.soft).frame(maxWidth: .infinity, minHeight: 48).buttonStyle(RowButton())
                }
            }
        }
    }
}

/// Vorher und nachher übereinander, mit dem Finger verschiebbar
struct CompareView: View {
    var before: FaceEntry
    var after: FaceEntry
    @State private var x = 0.5
    @State private var grab = false

    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .topLeading) {
                photo(after, g.size)
                photo(before, g.size).mask(alignment: .leading) { Rectangle().frame(width: w * x) }
                Rectangle().fill(.white).frame(width: 2).offset(x: w * x - 1)
                Capsule().fill(.white).frame(width: 6, height: 44)
                    .position(x: w * x, y: g.size.height / 2).scaleEffect(grab ? 1.15 : 1, anchor: .init(x: x, y: 0.5))
                VStack {
                    Spacer()
                    HStack {
                        date(before.day).opacity(x > 0.24 ? 1 : 0)
                        Spacer()
                        date(after.day).opacity(x < 0.76 ? 1 : 0)
                    }
                }
                .padding(14)
                .animation(.easeOut(duration: 0.15), value: x)
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 6).onChanged { v in
                grab = true
                x = min(1, max(0, v.location.x / w))
            }.onEnded { _ in grab = false })
        }
        .aspectRatio(512 / 680, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 26))
        .animation(.snappy(duration: 0.2), value: grab)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Vergleich \(before.day.full) mit \(after.day.full)")
        .accessibilityAdjustableAction { d in x = min(1, max(0, x + (d == .increment ? 0.1 : -0.1))) }
    }

    @ViewBuilder private func photo(_ f: FaceEntry, _ s: CGSize) -> some View {
        if let i = PhotoVault.image(f.file) {
            Image(uiImage: i).resizable().scaledToFill().frame(width: s.width, height: s.height).clipped()
        } else {
            Rectangle().fill(Ink.fill)
        }
    }

    private func date(_ d: Day) -> some View {
        Text(d.day2).font(.footnote.weight(.semibold)).padding(.horizontal, 11).frame(height: 30).background(.black.opacity(0.55), in: .capsule)
    }
}

/// Alle Fotos zum Durchwischen. Das Bild in der Mitte steht oben rechts im Vergleich.
struct Filmstrip: View {
    var faces: [FaceEntry]
    @Binding var picked: UUID?
    private let wide: CGFloat = 42, high: CGFloat = 56

    var body: some View {
        GeometryReader { g in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 5) {
                    ForEach(faces) { f in
                        Thumb(file: f.file).frame(width: wide, height: high).clipShape(.rect(cornerRadius: 9))
                            .opacity(f.id == (picked ?? faces.last?.id) ? 1 : 0.5)
                            .onTapGesture { withAnimation(.snappy) { picked = f.id } }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, max(0, (g.size.width - wide) / 2), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $picked, anchor: .center)
            .defaultScrollAnchor(.trailing)
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.white, lineWidth: 2.5).frame(width: wide + 8, height: high + 8).allowsHitTesting(false) }
        }
        .frame(height: high + 10)
        .sensoryFeedback(.selection, trigger: picked)
        .accessibilityElement()
        .accessibilityLabel("Fotos durchblättern")
        .accessibilityValue(faces.first { $0.id == picked }?.day.full ?? faces.last?.day.full ?? "")
        .accessibilityAdjustableAction { d in
            let now = faces.firstIndex { $0.id == picked } ?? faces.count - 1
            let next = min(faces.count - 1, max(0, now + (d == .increment ? 1 : -1)))
            picked = faces[next].id
        }
    }
}

/// Kleines Vorschaubild, lädt nebenbei
struct Thumb: View {
    var file: String
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Rectangle().fill(Ink.fill)
            if let image { Image(uiImage: image).resizable().scaledToFill() }
        }
        .task(id: file) { image = await PhotoVault.thumb(file) }
    }
}

/// Haare, die bis zur Ziellinie wachsen
struct Strands: View {
    /// 0…1
    var length: Double
    @State private var grown = 0.0
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        Field(length: grown)
            .onScrollVisibilityChange(threshold: 0.4) { v in
                guard v, grown != length else { return }
                if calm { grown = length } else { withAnimation(.easeOut(duration: 1.3)) { grown = length } }
            }
            .onChange(of: length) { _, n in withAnimation(.snappy) { grown = n } }
            .accessibilityHidden(true)
    }

    private struct Field: View, Animatable {
        var length: Double
        var animatableData: Double {
            get { length }
            set { length = newValue }
        }

        var body: some View {
            Canvas { c, size in
                let base = size.height - 1, full = size.height - 12, n = 88
                let goal = Path { p in p.move(to: CGPoint(x: 0, y: base - full)); p.addLine(to: CGPoint(x: size.width, y: base - full)) }
                c.stroke(goal, with: .color(.white.opacity(0.42)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                for i in 0..<n {
                    // Jedes Haar ist etwas anders, aber immer gleich
                    let r1 = Self.noise(i, 12.9), r2 = Self.noise(i, 78.2)
                    let h = full * max(0.03, length) * (0.86 + 0.18 * r1)
                    let sway = (4 + 20 * length) * (0.75 + 0.5 * r2)
                    let x = 2 + (size.width - 28) * Double(i) / Double(n - 1)
                    let hair = Path { p in
                        p.move(to: CGPoint(x: x, y: base))
                        p.addQuadCurve(to: CGPoint(x: x + sway, y: base - h), control: CGPoint(x: x + sway * 0.18, y: base - h * 0.62))
                    }
                    let tone = Gradient(stops: [.init(color: Ink.gain, location: 0), .init(color: .white.opacity(0.95), location: 0.34), .init(color: .white.opacity(0.16), location: 1)])
                    c.stroke(hair, with: .linearGradient(tone, startPoint: CGPoint(x: 0, y: base - h), endPoint: CGPoint(x: 0, y: base)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                }
            }
        }

        private static func noise(_ i: Int, _ k: Double) -> Double {
            let v = sin(Double(i) * k + 4.1) * 43_758.5453
            return v - v.rounded(.down)
        }
    }
}

extension Day {
    /// "9. März 2025"
    var day2: String { full }
}

/// Alter Umriss gestrichelt, neuer durchgezogen
struct OutlineView: View {
    var before: [Double]
    var after: [Double]

    var body: some View {
        Canvas { c, size in
            let all = before + after
            let ys = stride(from: 1, to: all.count, by: 2).map { all[$0] }, xs = stride(from: 0, to: all.count, by: 2).map { all[$0] }
            guard let top = ys.max(), let wide = xs.map(abs).max(), top > 0, wide > 0 else { return }
            let s = min((size.height - 6) / top, (size.width - 6) / (2 * wide))
            func path(_ v: [Double]) -> Path {
                Path { p in
                    for i in stride(from: 0, to: v.count - 1, by: 2) {
                        let q = CGPoint(x: size.width / 2 + v[i] * s, y: size.height - 3 - v[i + 1] * s)
                        if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
                    }
                    p.closeSubpath()
                }
            }
            if after.count > 4 {
                let now = path(after)
                let skin = Gradient(colors: [.white.opacity(0.13), .white.opacity(0.03)])
                c.fill(now, with: .linearGradient(skin, startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                if before.count > 4 {
                    // Zuwachs: neuer Umriss minus alter
                    var grown = now
                    grown.addPath(path(before))
                    var warm = c
                    warm.addFilter(.blur(radius: 5))
                    warm.fill(grown, with: .color(Ink.glow), style: FillStyle(eoFill: true))
                    c.fill(grown, with: .color(Ink.gain), style: FillStyle(eoFill: true))
                    c.stroke(path(before), with: .color(.white.opacity(0.45)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                c.stroke(now, with: .color(.white), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            }
        }
        .accessibilityLabel("Umriss deines Körpers")
    }
}

/// Altes Foto aus der Mediathek holen. Es wird nur in die App kopiert.
struct ImportView: View {
    @State var angle: Angle
    var done: (() -> Void)? = nil
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var pick: PhotosPickerItem?
    @State private var source: CGImage?
    @State private var lens: Double?
    @State private var result: FaceAnalyzer.Result?
    @State private var mirrored = false
    @State private var straight = true
    @State private var date = Day(2025, 1, 1).date
    @State private var working = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Blickwinkel", selection: $angle) { ForEach(Angle.allCases) { Text($0.label).tag($0) } }.pickerStyle(.segmented)
                Group {
                    if let r = result {
                        Image(decorative: r.aligned, scale: 1).resizable().scaledToFit().clipShape(.rect(cornerRadius: 26))
                            .scaleEffect(x: mirrored ? -1 : 1).opacity(working ? 0.5 : 1)
                    } else {
                        PhotosPicker(selection: $pick, matching: .images) {
                            VStack(spacing: 14) {
                                if working { ProgressView() } else { Image(systemName: "plus").font(.system(size: 30)) }
                                Text(problem ?? (angle == .front ? "Foto wählen, auf dem du gerade in die Kamera schaust" : "Foto von der Seite wählen")).multilineTextAlignment(.center)
                            }
                            .padding(28).frame(maxWidth: .infinity, maxHeight: .infinity).background(Ink.fill, in: .rect(cornerRadius: 26))
                        }
                        .buttonStyle(RowButton())
                    }
                }
                .aspectRatio(512 / 680, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .layoutPriority(1)
                if let r = result {
                    HStack(spacing: 10) {
                        chip("Spiegeln", "arrow.left.and.right", mirrored) { withAnimation(.snappy) { mirrored.toggle() } }
                        if angle == .front, (r.distance ?? 0) < 120 { chip("Entzerren", "perspective", straight) { straight.toggle(); Task { await measure() } } }
                    }
                    Text("Viele Selfies sind gespiegelt. Liegt dein Scheitel auf der falschen Seite, tipp auf „Spiegeln“.")
                        .font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                    DatePicker("Aufgenommen am", selection: $date, in: ...Date(), displayedComponents: .date)
                    HStack(spacing: 12) {
                        Button("Anderes") { clear() }.buttonStyle(SolidButton(quiet: true))
                        Button("Übernehmen", action: save).buttonStyle(SolidButton()).disabled(working)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(24)
            .background(.black)
            .navigationTitle("Altes Foto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
        }
        .onChange(of: pick) { _, p in if let p { Task { await load(p) } } }
        .onChange(of: angle) { clear() }
        .onAppear { if Demo.value("-open") == "import", let i = Demo.portrait("demo-0")?.cgImage { result = .init(aligned: i, metrics: FaceMetrics(), distance: 31) } }
    }

    private func chip(_ name: String, _ icon: String, _ on: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(name, systemImage: icon).font(.subheadline.weight(.semibold)).foregroundStyle(on ? .black : .white)
                .frame(maxWidth: .infinity, minHeight: 44).background(on ? Color.white : Ink.fill, in: .capsule)
        }
        .buttonStyle(RowButton())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func clear() {
        result = nil; pick = nil; problem = nil; source = nil; mirrored = false; straight = true
    }

    private func load(_ p: PhotosPickerItem) async {
        working = true
        problem = nil
        defer { working = false }
        guard let d = try? await p.loadTransferable(type: Data.self), let i = Img.upright(d, maxSide: 4032) else {
            problem = FaceAnalyzer.Failure.broken.errorDescription
            pick = nil
            return
        }
        source = i
        lens = Img.lens(d)
        if let day = Img.day(d) { date = day.date }
        await measure()
    }

    private func measure() async {
        guard let i = source else { return }
        working = true
        defer { working = false }
        do {
            let r = try await FaceAnalyzer.process(i, angle: angle, lens: lens, straighten: straight)
            withAnimation(.snappy) { result = r }
        } catch {
            problem = (error as? FaceAnalyzer.Failure)?.errorDescription ?? "Das hat nicht geklappt. Probier ein anderes Foto."
            result = nil
            pick = nil
        }
    }

    private func save() {
        guard let r = result else { return }
        do {
            let f = try PhotoVault.save(mirrored ? Img.flip(r.aligned) ?? r.aligned : r.aligned)
            // Es gibt pro Blickwinkel genau ein altes Foto
            for o in store.data.faces where o.angle == angle && !o.guided { store.remove(o) }
            store.add(FaceEntry(day: Day(date), angle: angle, guided: false, file: f, metrics: r.metrics))
            done?()
            dismiss()
        } catch { problem = "Speichern hat nicht geklappt."; result = nil }
    }
}

/// Alle Fotos hintereinander, als Film speicherbar
struct FilmView: View {
    var faces: [FaceEntry]
    @Environment(\.dismiss) private var dismiss
    @State private var i = 0.0
    @State private var playing = true
    @State private var video: URL?
    @State private var working = false

    var body: some View {
        let n = max(1, faces.count), k = min(n - 1, Int(i))
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 20) {
                HStack {
                    Button { dismiss() } label: { GlassIcon(name: "xmark", size: 15) }.accessibilityLabel("Schließen")
                    Spacer()
                    if let v = video {
                        ShareLink(item: v) { Text("Video sichern").font(.body.weight(.semibold)) }
                    } else {
                        Button { Task { working = true; video = try? await Timelapse.export(faces.map(\.file)); working = false } } label: {
                            if working { ProgressView() } else { Text("Als Video").font(.body.weight(.semibold)) }
                        }
                        .disabled(working)
                    }
                }
                Spacer(minLength: 0)
                if faces.indices.contains(k), let im = PhotoVault.image(faces[k].file) {
                    Image(uiImage: im).resizable().scaledToFit().clipShape(.rect(cornerRadius: 26))
                    Text(faces[k].day.full).font(.tall(40)).contentTransition(.numericText())
                }
                Spacer(minLength: 0)
                Slider(value: $i, in: 0...Double(max(1, n - 1))) { if $0 { playing = false } }
                Button { if Int(i) >= n - 1 { i = 0 }; playing.toggle() } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill").font(.system(size: 24)).contentTransition(.symbolEffect(.replace)).frame(width: 66, height: 66).glassEffect(.regular.interactive(), in: .circle)
                }
                .accessibilityLabel(playing ? "Anhalten" : "Abspielen")
            }
            .buttonStyle(RowButton())
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .task(id: playing) {
            while playing, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(140))
                if Int(i) >= n - 1 { playing = false } else { i = Double(Int(i) + 1) }
            }
        }
    }
}
