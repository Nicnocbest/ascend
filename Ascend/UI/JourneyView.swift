import PhotosUI
import SwiftUI
import UIKit

struct JourneyView: View {
    @Environment(AppStore.self) private var store
    @State private var angle = Demo.value("-angle").flatMap(Angle.init) ?? .front
    @State private var film = false
    @State private var scan = false
    @State private var allLifts = false
    /// Wo der Teil mit dem Gesicht gerade anfängt. Eine Klasse, damit beim Rollen nichts neu gezeichnet wird.
    private final class Place { var face = 1000.0 }
    @State private var place = Place()

    private var today: Day { store.today }

    var body: some View {
        ScrollViewReader { page in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenTitle("Journey")
                    PosesCard().padding(.top, 14)
                    body_.padding(.top, 38)
                    strength.padding(.top, 38)
                    ModCutCard().padding(.top, 38).id(ModCut.name)
                    // Das Gesicht ist freiwillig und steht deshalb ganz unten
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Section_(title: "Gesicht")
                            if Story.shots(store.data, angle).count > 2 {
                                Button { film = true } label: { GlassLabel(text: "Zeitraffer", icon: "play.fill") }.buttonStyle(.plain)
                            }
                        }
                        Segments(options: Angle.allCases, selected: angle, name: { $0.label }) { a in withAnimation(.snappy) { angle = a } }.padding(.top, 14)
                    }
                    .padding(.top, 38)
                    .id("face")
                    .onGeometryChange(for: Double.self) { Double($0.frame(in: .scrollView).maxY) } action: { place.face = $0 }
                    // Nur hochrollen, wenn der Vergleich oben angeschnitten ist
                    StoryView(angle: angle) { if place.face < -16 { page.scrollTo(StoryView.top, anchor: .top) } }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
            }
            .task {
                guard Demo.value("-to") == "face" else { return }
                try? await Task.sleep(for: .milliseconds(600))
                page.scrollTo("face", anchor: .top)
            }
            // Aus einer Mitteilung zum Haarziel. Kurz warten, bis die Seite steht.
            .task(id: Way.shared.hair) {
                guard Way.shared.hair else { return }
                try? await Task.sleep(for: .milliseconds(350))
                withAnimation(.smooth(duration: 0.6)) { page.scrollTo(ModCut.name, anchor: .top) }
                Way.shared.hair = false
            }
        }
        .scrollIndicators(.hidden)
        .modifier(DemoScroll())
        .modifier(TopEdge())
        .background(.black)
        .fullScreenCover(isPresented: $film) { FilmView(faces: Story.shots(store.data, angle)) }
        .fullScreenCover(isPresented: $scan) { BodyCaptureView() }
        .onAppear { if Demo.value("-open") == "film" { film = true } }
    }

    // MARK: Körper

    private var body_: some View {
        let b = store.data.bodiesSorted
        return VStack(alignment: .leading, spacing: 0) {
            Section_(title: "Körper in Zentimetern")
            if let first = b.first, let now = b.last {
                HStack(alignment: .top, spacing: 20) {
                    OutlineView(before: b.count > 1 ? first : nil, after: now).frame(width: 156, height: 330)
                    VStack(alignment: .leading, spacing: 19) {
                        size("Schultern", first, now, \.shoulders)
                        size("Brust, breit", first, now, \.chest)
                        size("Brust, tief", first, now, \.chestDepth)
                        size("Oberarm", first, now, \.arm)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.top, 16)
                Text(b.count > 1 ? "Verglichen mit dem \(first.day.dayMonth). Unter einem Zentimeter ist es noch Messungenauigkeit." : "Dein erster Scan. In einem Monat siehst du den Unterschied.")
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
            // Steht nur da, wenn es mehr ist als die Messungenauigkeit
            let c = a.id == b.id ? nil : BodyMeasure.change(a, b, k).flatMap { $0.sure ? $0.cm : nil }
            let words = "\(name): \(Num.de(v, 1)) cm" + spoken(c)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.subheadline).foregroundStyle(Ink.soft)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(Num.de(v, 1)) cm").font(.tall(34)).lineLimit(1)
                    if let c {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Image(systemName: c > 0 ? "arrow.up" : "arrow.down").font(.system(size: 13, weight: .bold))
                            Text(Num.de(abs(c), 1)).font(.tall(28)).lineLimit(1)
                        }
                        .foregroundStyle(c > 0 ? Ink.gain : Ink.soft)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(words)
        }
    }

    /// ", 1,2 cm mehr"
    private func spoken(_ change: Double?) -> String {
        guard let change else { return "" }
        let cm = Num.de(abs(change), 1)
        return change > 0 ? ", \(cm) cm mehr" : ", \(cm) cm weniger"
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

/// Großes Foto. Beim schnellen Durchwischen steht kurz die kleine Fassung da, damit nichts ruckelt.
struct Photo: View {
    var file: String
    /// Ausschnitt, siehe FaceEntry.view
    var view: [Double]? = nil
    @State private var image: UIImage?
    @State private var loaded = ""

    var body: some View {
        ZStack {
            Rectangle().fill(Color(white: 0.11))
            if let ready { Image(uiImage: ready).resizable().scaledToFill().modifier(Closer(view: view)) }
        }
        .task(id: file) { await load() }
    }

    private var ready: UIImage? {
        if loaded == file, let image { return image }
        return PhotoVault.cached(file) ?? PhotoVault.tiny(file) ?? image
    }

    private func load() async {
        if PhotoVault.cached(file) == nil {
            if PhotoVault.tiny(file) == nil { _ = await PhotoVault.thumb(file) }
            guard !Task.isCancelled else { return }
            image = PhotoVault.tiny(file)
            loaded = file
            // Das große Bild erst holen, wenn der Finger kurz ruht
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled else { return }
        }
        guard let big = await PhotoVault.full(file), !Task.isCancelled else { return }
        image = big
        loaded = file
    }
}

extension Photo {
    init(_ f: FaceEntry) { self.init(file: f.file, view: f.view) }
}

/// Fährt an den Kopf heran, ohne die Datei zu ändern
struct Closer: ViewModifier {
    var view: [Double]?

    func body(content: Content) -> some View {
        let v = view?.count == 3 ? view! : [0, 0, 1], k = 1 / max(0.2, v[2])
        return content.visualEffect { c, g in
            c.scaleEffect(k, anchor: .topLeading).offset(x: -v[0] * k * g.size.width, y: -v[1] * k * g.size.height)
        }
    }
}

/// Wischen zur Seite. Geht der Finger hoch oder runter, bleibt es beim normalen Scrollen.
struct SidePan: UIGestureRecognizerRepresentable {
    var changed: (CGPoint) -> Void
    var ended: () -> Void

    final class Pan: UIPanGestureRecognizer, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            let v = velocity(in: view)
            return abs(v.x) > abs(v.y)
        }
    }

    func makeUIGestureRecognizer(context: Context) -> Pan {
        let p = Pan()
        p.delegate = p
        p.maximumNumberOfTouches = 1
        return p
    }

    func handleUIGestureRecognizerAction(_ recognizer: Pan, context: Context) {
        switch recognizer.state {
        case .began, .changed: changed(context.converter.localLocation)
        case .ended, .cancelled, .failed: ended()
        default: break
        }
    }
}

/// Kleines Vorschaubild, lädt nebenbei
struct Thumb: View {
    var file: String
    var view: [Double]? = nil
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Rectangle().fill(Ink.fill)
            if let i = PhotoVault.tiny(file) ?? image { Image(uiImage: i).resizable().scaledToFill().modifier(Closer(view: view)) }
        }
        .task(id: file) { image = await PhotoVault.thumb(file) }
    }
}

/// Alter Umriss gestrichelt, neuer durchgezogen. Was sicher gewachsen ist, leuchtet.
struct OutlineView: View {
    var before: BodyEntry?
    var after: BodyEntry

    /// Nur ein sicherer Zuwachs darf leuchten, sonst wäre es bloß eine andere Haltung
    private var grown: Bool {
        guard let before else { return false }
        let keys: [KeyPath<BodyMetrics, Double?>] = [\.shoulders, \.chest, \.arm]
        return keys.contains { k in BodyMeasure.change(before, after, k).map { $0.sure && $0.cm > 0 } ?? false }
    }

    var body: some View {
        let old = Self.pairs(before?.front ?? []), new = Self.pairs(after.front), lit = grown
        Canvas { c, size in
            let all = old + new
            guard let top = all.map(\.y).max(), let wide = all.map({ abs($0.x) }).max(), top > 0, wide > 0, new.count > 3 else { return }
            let w = Double(size.width), h = Double(size.height)
            let s: Double = min((h - 6) / top, (w - 6) / (2 * wide))
            func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: w / 2 + x * s, y: h - 3 - y * s) }
            func path(_ v: [Pt]) -> Path { Self.smooth(v.map { at($0.x, $0.y) }) }

            let now = path(new)
            let skin = Gradient(colors: [.white.opacity(0.14), .white.opacity(0.03)])
            c.fill(now, with: .linearGradient(skin, startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            if old.count > 3 {
                let then = path(old)
                if lit {
                    // Zuwachs: neuer Umriss minus alter, nur an Schultern, Brust und Armen
                    let more = now.subtracting(then)
                    let reach = (after.metrics.shoulders ?? 40) / 2 + 9
                    let a = at(-reach, after.height * 0.86), b = at(reach, after.height * 0.56)
                    var warm = c
                    // Nach unten läuft das Licht weich aus
                    warm.clipToLayer { l in
                        let fade = Gradient(stops: [.init(color: .white, location: 0), .init(color: .white, location: 0.6), .init(color: .white.opacity(0), location: 1)])
                        l.fill(Path(CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y)), with: .linearGradient(fade, startPoint: CGPoint(x: 0, y: a.y), endPoint: CGPoint(x: 0, y: b.y)))
                    }
                    warm.addFilter(.shadow(color: Ink.glow, radius: 7))
                    for _ in 0..<2 { warm.fill(more, with: .color(Ink.gain)) }
                }
                c.stroke(then, with: .color(.white.opacity(0.42)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            c.stroke(now, with: .color(.white), style: StrokeStyle(lineWidth: 2, lineJoin: .round))

            // Hier wird gemessen
            func tape(_ width: Double?, _ height: Double) {
                guard let width else { return }
                let l = at(-width / 2, height), r = at(width / 2, height)
                let p = Path { p in
                    p.move(to: l); p.addLine(to: r)
                    for q in [l, r] { p.move(to: CGPoint(x: q.x, y: q.y - 4)); p.addLine(to: CGPoint(x: q.x, y: q.y + 4)) }
                }
                c.stroke(p, with: .color(.white.opacity(0.5)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            }
            tape(after.metrics.shoulders, after.height * 0.79)
            tape(after.metrics.chest, after.height * 0.71)
        }
        .accessibilityElement()
        .accessibilityLabel("Umriss deines Körpers")
    }

    private static func pairs(_ v: [Double]) -> [Pt] {
        stride(from: 0, to: v.count - 1, by: 2).map { Pt(x: v[$0], y: v[$0 + 1]) }
    }

    /// Weiche Linie: Aus jeder Ecke wird ein Bogen
    private static func smooth(_ p: [CGPoint]) -> Path {
        Path { path in
            guard p.count > 3 else { return }
            func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
            path.move(to: mid(p[p.count - 1], p[0]))
            for i in p.indices { path.addQuadCurve(to: mid(p[i], p[(i + 1) % p.count]), control: p[i]) }
            path.closeSubpath()
        }
    }
}

/// Altes Foto aus der Mediathek holen. Es wird nur in die App kopiert.
struct ImportView: View {
    @State var angle: Angle
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var pick: PhotosPickerItem?
    @State private var source: CGImage?
    @State private var result: FaceAnalyzer.Result?
    @State private var mirrored = false
    @State private var date = Day(2025, 1, 1).date
    @State private var working = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Segments(options: Angle.allCases, selected: angle, name: { $0.label }) { a in angle = a }
                Group {
                    if let r = result { shown(r) } else { choose }
                }
                .aspectRatio(512 / 680, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .layoutPriority(1)
                if let r = result { tools(r) }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .padding(.top, 14)
            .padding(.bottom, 16)
            .background(.black)
            .navigationTitle("Altes Foto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
        }
        .onChange(of: pick) { _, p in if let p { Task { await load(p) } } }
        .onChange(of: angle) { clear() }
        .onAppear { if Demo.value("-open") == "import", let i = Demo.portrait("demo-0")?.cgImage { result = .init(aligned: i, metrics: FaceMetrics()) } }
    }

    private func shown(_ r: FaceAnalyzer.Result) -> some View {
        Image(decorative: r.aligned, scale: 1).resizable().scaledToFit().clipShape(.rect(cornerRadius: 28))
            .scaleEffect(x: mirrored ? -1 : 1)
            .opacity(working ? 0.5 : 1)
            .overlay { if working { ProgressView().controlSize(.large).tint(.white) } }
    }

    private var choose: some View {
        PhotosPicker(selection: $pick, matching: .images) {
            ZStack {
                HeadCard(angle: angle)
                VStack(spacing: 10) {
                    Spacer(minLength: 0)
                    if working {
                        ProgressView().controlSize(.large).tint(.white)
                        Text("Sucht dein Gesicht").foregroundStyle(.white.opacity(0.76))
                    } else {
                        Text(advice).font(.subheadline).foregroundStyle(problem == nil ? Color.white.opacity(0.76) : Color.white)
                            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        Text(problem == nil ? "Foto wählen" : "Anderes Foto wählen").font(.body.weight(.semibold)).foregroundStyle(.black)
                            .frame(maxWidth: .infinity, minHeight: 56).background(.white, in: .capsule).padding(.top, 6)
                    }
                }
                .padding(22)
            }
            .clipShape(.rect(cornerRadius: 28))
        }
        .buttonStyle(RowButton())
        .disabled(working)
    }

    private var advice: String {
        if let problem { return problem }
        return angle == .front ? "Nimm eins, auf dem du gerade in die Kamera schaust und gut beleuchtet bist." : "Nimm eins, auf dem man dein Profil von der Seite sieht."
    }

    @ViewBuilder private func tools(_ r: FaceAnalyzer.Result) -> some View {
        chip("Spiegeln", "arrow.left.and.right", mirrored) { withAnimation(.snappy) { mirrored.toggle() } }
        Text("Viele Selfies sind gespiegelt. Liegt dein Scheitel auf der falschen Seite, tipp auf „Spiegeln“.")
            .font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
        DatePicker("Aufgenommen am", selection: $date, in: ...Date(), displayedComponents: .date)
        HStack(spacing: 12) {
            Button("Anderes") { clear() }.buttonStyle(SolidButton(quiet: true))
            Button("Übernehmen", action: save).buttonStyle(SolidButton()).disabled(working)
        }
    }

    private func chip(_ name: String, _ icon: String, _ on: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(name, systemImage: icon).font(.subheadline.weight(.semibold)).foregroundStyle(on ? .black : .white)
                .frame(maxWidth: .infinity, minHeight: 46).modifier(Pill(solid: on)).contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .disabled(working)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func clear() {
        result = nil; pick = nil; problem = nil; source = nil; mirrored = false
    }

    private func load(_ p: PhotosPickerItem) async {
        let side = angle
        working = true
        problem = nil
        defer { working = false }
        let data = try? await p.loadTransferable(type: Data.self)
        // Große Fotos nebenbei entpacken, damit nichts hängt
        let image = await Task.detached(priority: .userInitiated) { () -> CGImage? in
            guard let data else { return nil }
            return Img.upright(data, maxSide: 4032)
        }.value
        // Inzwischen auf eine andere Seite gewechselt
        guard side == angle else { return }
        guard let d = data, let i = image else {
            problem = "Das Foto ließ sich nicht laden. Liegt es noch in iCloud, öffne es kurz in der Fotos-App und probier es nochmal."
            pick = nil
            return
        }
        source = i
        if let day = Img.day(d) { date = day.date }
        await measure()
    }

    private func measure() async {
        guard let i = source else { return }
        let side = angle
        working = true
        defer { working = false }
        do {
            let r = try await FaceAnalyzer.process(i, angle: side)
            // Inzwischen auf eine andere Seite gewechselt: dann gehört das Ergebnis nicht mehr hierher
            guard side == angle, source != nil else { return }
            withAnimation(.snappy) { result = r }
        } catch {
            guard side == angle else { return }
            problem = (error as? FaceAnalyzer.Failure)?.errorDescription ?? "Das hat nicht geklappt. Probier ein anderes Foto."
            result = nil
            pick = nil
        }
    }

    private func save() {
        guard let r = result else { return }
        do {
            let f = try PhotoVault.save(mirrored ? Img.flip(r.aligned) ?? r.aligned : r.aligned)
            store.bring(FaceEntry(day: Day(date), angle: angle, guided: false, file: f, metrics: r.metrics, plain: true, view: angle == .front ? nil : [0, 0, 1]))
            dismiss()
        } catch {
            problem = "Speichern hat nicht geklappt. Ist auf dem iPhone noch Platz?"
            result = nil
            pick = nil
        }
    }
}

/// Maßband als Regler: ziehen, bis der Zeiger stimmt
struct RulerSlider: View {
    /// 0…1
    var value: Double
    var ticks = 60
    var every = 20
    var name: String
    var said: String
    var move: (Double) -> Void

    var body: some View {
        GeometryReader { g in
            Ruler(value: value, ticks: ticks, every: every)
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                    let t = Double((v.location.x - 2) / max(1, g.size.width - 4))
                    move(min(1, max(0, t)))
                })
        }
        .frame(height: 40)
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue(said)
        .accessibilityAdjustableAction { d in
            let step = 1 / Double(max(1, ticks))
            move(min(1, max(0, value + (d == .increment ? step : -step))))
        }
    }
}

/// Alle Fotos hintereinander, weich überblendet und als Film speicherbar
struct FilmView: View {
    var faces: [FaceEntry]
    @Environment(\.dismiss) private var dismiss
    /// Welches Foto gerade zu sehen ist. Dazwischen wird überblendet.
    @State private var at = 0.0
    @State private var playing = true
    @State private var video: URL?
    @State private var working = false
    @State private var problem = false

    private var end: Double { Double(max(0, faces.count - 1)) }
    private var base: Int { min(max(0, faces.count - 1), max(0, Int(at))) }
    private var near: Int { min(max(0, faces.count - 1), max(0, Int(at.rounded()))) }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                top
                Spacer(minLength: 14)
                picture
                if faces.indices.contains(near) {
                    // Links angeschlagen, damit das Datum beim Durchlaufen ruhig steht
                    Text(faces[near].day.full).font(.tall(46)).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 20)
                    Text("Foto \(near + 1) von \(faces.count)").font(.subheadline).monospacedDigit().foregroundStyle(Ink.soft)
                }
                Spacer(minLength: 14)
                RulerSlider(value: end > 0 ? at / end : 0, name: "Zeitpunkt", said: faces.indices.contains(near) ? faces[near].day.full : "") { t in
                    playing = false
                    at = (t * end).rounded()
                }
                .sensoryFeedback(.selection, trigger: near) { _, _ in !playing }
                Button { if at >= end { at = 0 }; playing.toggle() } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill").font(.system(size: 24)).contentTransition(.symbolEffect(.replace))
                        .frame(width: 66, height: 66).glassEffect(.regular.interactive(), in: .circle).contentShape(.circle)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .padding(.top, 14)
                .accessibilityLabel(playing ? "Anhalten" : "Abspielen")
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .alert("Der Film ließ sich nicht erstellen. Ist auf dem iPhone noch Platz?", isPresented: $problem) { Button("OK") {} }
        .task(id: playing) { await play() }
        .task(id: base) { await ahead() }
        .onAppear { if faces.count < 2 { playing = false } }
    }

    private var top: some View {
        HStack {
            Button { dismiss() } label: { GlassIcon(name: "xmark", size: 15) }.accessibilityLabel("Schließen")
            Spacer()
            if let v = video {
                ShareLink(item: v) { GlassLabel(text: "Video sichern", icon: "square.and.arrow.down") }
            } else if working {
                ProgressView().tint(.white).frame(width: 60, height: 44)
            } else {
                Button { Task { await export() } } label: { GlassLabel(text: "Als Video", icon: "film") }
            }
        }
        .buttonStyle(.plain)
    }

    private var picture: some View {
        ZStack {
            if faces.indices.contains(base) { Photo(faces[base]).clipped() }
            if faces.indices.contains(base + 1) { Photo(faces[base + 1]).clipped().opacity(blend) }
        }
        .aspectRatio(512 / 680, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 28))
        .frame(maxWidth: .infinity)
        .accessibilityElement()
        .accessibilityLabel("Dein Gesicht")
    }

    /// Jedes Foto steht kurz, dann geht es weich ins nächste über
    private var blend: Double {
        let t = min(1, max(0, (at - Double(base) - 0.4) / 0.6))
        return t * t * (3 - 2 * t)
    }

    private func play() async {
        guard playing, end > 0 else { return }
        // Wenige Fotos laufen langsamer, damit man etwas sieht
        let speed = min(8, max(1.4, end / 9))
        var then = Date()
        while !Task.isCancelled, playing, at < end {
            try? await Task.sleep(for: .milliseconds(16))
            let now = Date()
            // Nach einer Unterbrechung nicht springen
            at = min(end, at + min(0.1, now.timeIntervalSince(then)) * speed)
            then = now
        }
        if at >= end { playing = false }
    }

    /// Die nächsten Bilder schon mal entpacken
    private func ahead() async {
        for i in (base + 1)...(base + 5) where faces.indices.contains(i) {
            guard !Task.isCancelled else { return }
            _ = await PhotoVault.full(faces[i].file)
        }
    }

    private func export() async {
        playing = false
        at = at.rounded()
        working = true
        video = try? await Timelapse.export(faces)
        working = false
        if video == nil { problem = true }
    }
}
