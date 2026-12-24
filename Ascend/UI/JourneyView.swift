import PhotosUI
import SwiftUI
import UIKit

struct JourneyView: View {
    @Environment(AppStore.self) private var store
    @State private var angle = Demo.value("-angle").flatMap(Angle.init) ?? .front
    /// true: Vergleich mit deinem alten Foto, false: mit dem ersten Foto aus der App
    @State private var fromOld = true
    @State private var importing = false
    @State private var film = false
    @State private var scan = false
    @State private var camera = false
    @State private var allLifts = false
    /// Im Filmstreifen gewähltes Foto. nil heißt: das neueste
    @State private var picked: UUID?

    private var today: Day { store.today }
    private var shots: [FaceEntry] { store.data.faces(angle) }
    private var old: FaceEntry? { shots.first { !$0.guided } }
    private var firstApp: FaceEntry? { shots.first(where: \.guided) }
    private var start: FaceEntry? { fromOld ? old ?? firstApp : firstApp ?? old }
    private var after: FaceEntry? { shots.first { $0.id == picked } ?? shots.last }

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
        .fullScreenCover(isPresented: $camera) { FaceCaptureView(angles: [angle]) }
        .onChange(of: shots.map(\.id)) { before, now in
            // Ein neues Foto steht gleich da. Ist das gewählte gelöscht, zeigt der Streifen wieder das neueste.
            let gone = picked.map { !now.contains($0) } ?? false
            if gone || now.last != before.last { withAnimation(.snappy) { picked = now.last } }
        }
        .onAppear { if Demo.value("-open") == "film" { film = true }; if Demo.value("-open") == "import" { importing = true } }
    }

    // MARK: Gesicht

    @ViewBuilder private var face: some View {
        Segments(options: Angle.allCases, selected: angle, name: { $0.label }) { a in
            withAnimation(.snappy) { angle = a; picked = nil }
        }
        .padding(.top, 14)
        Group {
            if let a = start, let b = after, a.id != b.id || shots.count > 3 {
                CompareView(before: a, after: b)
            } else {
                WaitingView(angle: angle, old: old, app: firstApp, choose: { importing = true }, shoot: { camera = true })
            }
        }
        .padding(.top, 16)
        if shots.count > 3 { Filmstrip(faces: shots, picked: $picked).id(angle).padding(.horizontal, -24).padding(.top, 10) }
        HStack {
            if let o = old, firstApp != nil {
                let year = "Seit \(String(o.day.ymd.y))", app = "Seit dem ersten App-Foto"
                Menu {
                    Button(year) { fromOld = true }
                    Button(app) { fromOld = false }
                } label: {
                    HStack(spacing: 5) {
                        Text(fromOld ? year : app)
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
            if let t = sinceSerum {
                Text(t).font(.footnote).foregroundStyle(Ink.soft).padding(.top, 10).fixedSize(horizontal: false, vertical: true)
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

    /// Hat das Augenserum etwas gebracht? Ehrlich, auch wenn nichts zu sehen ist.
    private var sinceSerum: String? {
        guard let from = store.data.care?.serumFrom, let c = FaceTrend.around(from, .eyes, faces: shots) else { return nil }
        let what = !c.sure ? "kein klarer Unterschied." : "\(c.text), \(c.value > 0 ? "heller" : "dunkler"). Das kann auch am Schlaf liegen."
        return "Augenringe seit dem Serum am \(from.dayMonth): " + what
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
                Text("\(Int((p * 100).rounded()))\(Num.gap)%").font(.tall(34))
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
    @State private var image: UIImage?
    @State private var loaded = ""

    var body: some View {
        ZStack {
            Rectangle().fill(Color(white: 0.11))
            if let ready { Image(uiImage: ready).resizable().scaledToFill() }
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

/// Vorher und nachher übereinander, mit dem Finger verschiebbar
struct CompareView: View {
    var before: FaceEntry
    var after: FaceEntry
    @State private var x = 0.5
    @State private var grab = false

    /// Wo der Griff steht: linker Rand, linke Hälfte, rechte Hälfte, rechter Rand
    private var zone: Int { x <= 0 ? 0 : x < 0.5 ? 1 : x < 1 ? 2 : 3 }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack(alignment: .topLeading) {
                Photo(file: after.file).frame(width: w, height: h).clipped()
                Photo(file: before.file).frame(width: w, height: h).clipped().mask(alignment: .leading) { Rectangle().frame(width: w * x) }
                Rectangle().fill(.white).frame(width: 2, height: h).offset(x: w * x - 1).shadow(color: .black.opacity(0.3), radius: 3)
                dates
                grip.position(x: w * x, y: h * 0.76)
            }
            .contentShape(.rect)
            .gesture(SidePan(changed: { p in slide(Double(p.x / max(1, w))) }, ended: { grab = false }))
        }
        .aspectRatio(512 / 680, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 28))
        .sensoryFeedback(.impact(weight: .medium), trigger: zone) { a, b in
            // Ein Tick an der Mitte und an den Enden, nicht beim Weglaufen vom Rand
            !(a == 0 && b == 1) && !(a == 3 && b == 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Vergleich \(before.day.full) mit \(after.day.full)")
        .accessibilityAdjustableAction { d in x = min(1, max(0, x + (d == .increment ? 0.1 : -0.1))) }
    }

    private func slide(_ t: Double) {
        let v = min(1, max(0, t))
        // Die Mitte hält kurz fest
        x = abs(v - 0.5) < 0.012 ? 0.5 : v
        if !grab { grab = true }
    }

    private var grip: some View {
        HStack(spacing: grab ? 10 : 5) {
            Image(systemName: "chevron.left").opacity(x > 0 ? 1 : 0.25)
            Image(systemName: "chevron.right").opacity(x < 1 ? 1 : 0.25)
        }
        .font(.system(size: 14, weight: .bold))
        .foregroundStyle(.white)
        .frame(width: 54, height: 54)
        .glassEffect(.regular, in: .circle)
        .scaleEffect(grab ? 1.16 : 1)
        .shadow(color: .black.opacity(0.35), radius: grab ? 14 : 7)
        .animation(.spring(duration: 0.32, bounce: 0.42), value: grab)
        .allowsHitTesting(false)
    }

    private var dates: some View {
        VStack {
            Spacer()
            HStack {
                date(before.day).opacity(x > 0.26 ? 1 : 0)
                Spacer()
                date(after.day).opacity(x < 0.74 ? 1 : 0)
            }
        }
        .padding(14)
        .animation(.easeOut(duration: 0.15), value: x > 0.26)
        .animation(.easeOut(duration: 0.15), value: x < 0.74)
    }

    private func date(_ d: Day) -> some View {
        Text(d.full).font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(.white).padding(.horizontal, 12).frame(height: 32)
            .glassEffect(.regular.tint(.black.opacity(0.45)), in: .capsule)
    }
}

/// Noch kein Vergleich möglich: zeigt, was schon da ist und was als Nächstes dran ist
struct WaitingView: View {
    var angle: Angle
    var old: FaceEntry?
    var app: FaceEntry?
    var choose: () -> Void
    var shoot: () -> Void

    private var have: FaceEntry? { app ?? old }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.14), Color(white: 0.05)], startPoint: .top, endPoint: .bottom)
            if let have { half(have) } else { FaceGuide(wide: 0.42, middle: 0.25) }
            shade
            VStack(spacing: 6) {
                Spacer(minLength: 0)
                Text(title).font(.title3.weight(.semibold))
                Text(detail).font(.subheadline).foregroundStyle(.white.opacity(0.76)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                buttons.padding(.top, 12)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 20)
        }
        .aspectRatio(512 / 680, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 28))
    }

    /// Unten dunkler, damit die Schrift gut zu lesen ist
    private var shade: LinearGradient {
        let from: CGFloat = have == nil ? 0.3 : 0.46
        let top = Gradient.Stop(color: Color.black.opacity(0), location: from)
        let bottom = Gradient.Stop(color: Color.black.opacity(0.9), location: 0.8)
        return LinearGradient(stops: [top, bottom], startPoint: .top, endPoint: .bottom)
    }

    /// Das Foto, das es schon gibt, steht auf seiner Seite. Die andere ist noch frei.
    private func half(_ f: FaceEntry) -> some View {
        let left = app == nil
        return GeometryReader { g in
            let w = g.size.width, h = g.size.height
            Photo(file: f.file).frame(width: w, height: h).clipped().mask(alignment: left ? .leading : .trailing) { Rectangle().frame(width: w / 2) }
            FaceGuide(wide: 0.62, middle: 0.44).mask(alignment: left ? .trailing : .leading) { Rectangle().frame(width: w / 2) }
            Rectangle().fill(.white.opacity(0.6)).frame(width: 1.5, height: h).offset(x: w / 2 - 0.75)
        }
    }

    private var title: String {
        if old != nil, app != nil { return "Dein erstes App-Foto" }
        if old != nil { return "Jetzt fehlt nur noch heute" }
        if app != nil { return "Dein Anfang steht" }
        switch angle {
        case .front: return "Dein Startfoto"
        case .left: return "Dein Profil von links"
        case .right: return "Dein Profil von rechts"
        }
    }

    private var detail: String {
        if old != nil, app != nil { return "Ab dem zweiten siehst du hier, was sich seitdem verändert." }
        if old != nil { return "Mach dein erstes Foto mit der App, dann steht hier der Vergleich." }
        if app != nil { return "Ab dem zweiten Foto siehst du hier, was sich verändert. Mit einem alten Foto geht es sofort." }
        return angle == .front ? "Wähl ein Foto von 2025, auf dem du gerade in die Kamera schaust. Damit vergleicht die App jedes neue."
            : "Beide Seiten macht die App sonntags. Du kannst aber auch jetzt schon anfangen."
    }

    @ViewBuilder private var buttons: some View {
        if have == nil, angle != .front {
            Button("Jetzt aufnehmen", action: shoot).buttonStyle(SolidButton())
            second("Altes Foto wählen", choose)
        } else if have == nil {
            Button("Foto wählen", action: choose).buttonStyle(SolidButton())
            second("Erst ein neues machen", shoot)
        } else if app == nil {
            Button("Foto machen", action: shoot).buttonStyle(SolidButton())
            second("Anderes altes Foto", choose)
        } else if old == nil {
            Button("Altes Foto wählen", action: choose).buttonStyle(SolidButton(quiet: true))
        }
    }

    private func second(_ name: String, _ run: @escaping () -> Void) -> some View {
        Button(name, action: run).font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.76)).frame(maxWidth: .infinity, minHeight: 44).buttonStyle(RowButton())
    }
}

/// Gestricheltes Oval wie in der Kamera
struct FaceGuide: View {
    /// Breite und Höhe der Mitte, als Anteil der Fläche
    var wide: Double
    var middle: Double

    var body: some View {
        GeometryReader { g in
            let w = g.size.width * wide
            Ellipse().stroke(Color.white.opacity(0.42), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [6, 8]))
                .frame(width: w, height: w * 1.36)
                .position(x: g.size.width / 2, y: g.size.height * middle)
        }
        .accessibilityHidden(true)
    }
}

/// Alle Fotos zum Durchwischen. Das Bild in der Mitte steht oben rechts im Vergleich.
struct Filmstrip: View {
    var faces: [FaceEntry]
    @Binding var picked: UUID?
    private let wide: CGFloat = 42, high: CGFloat = 56

    private var now: UUID? { faces.contains { $0.id == picked } ? picked : faces.last?.id }

    var body: some View {
        GeometryReader { g in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 5) {
                    ForEach(faces) { f in
                        Thumb(file: f.file).frame(width: wide, height: high).clipShape(.rect(cornerRadius: 9))
                            .opacity(f.id == now ? 1 : 0.5)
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
        .sensoryFeedback(.selection, trigger: now)
        .accessibilityElement()
        .accessibilityLabel("Fotos durchblättern")
        .accessibilityValue(faces.first { $0.id == now }?.day.full ?? "")
        .accessibilityAdjustableAction { d in
            guard !faces.isEmpty else { return }
            let i = faces.firstIndex { $0.id == now } ?? faces.count - 1
            picked = faces[min(faces.count - 1, max(0, i + (d == .increment ? 1 : -1)))].id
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
            if let i = PhotoVault.tiny(file) ?? image { Image(uiImage: i).resizable().scaledToFill() }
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
        .onAppear { if Demo.value("-open") == "import", let i = Demo.portrait("demo-0")?.cgImage { result = .init(aligned: i, metrics: FaceMetrics(), distance: 31) } }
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
                LinearGradient(colors: [Color(white: 0.14), Color(white: 0.05)], startPoint: .top, endPoint: .bottom)
                FaceGuide(wide: 0.56, middle: 0.38)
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
        result = nil; pick = nil; problem = nil; source = nil; lens = nil; mirrored = false; straight = true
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
        lens = Img.lens(d)
        if let day = Img.day(d) { date = day.date }
        await measure()
    }

    private func measure() async {
        guard let i = source else { return }
        let side = angle
        working = true
        defer { working = false }
        do {
            let r = try await FaceAnalyzer.process(i, angle: side, lens: lens, straighten: straight)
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
            // Es gibt pro Blickwinkel genau ein altes Foto
            for o in store.data.faces where o.angle == angle && !o.guided { store.remove(o) }
            store.add(FaceEntry(day: Day(date), angle: angle, guided: false, file: f, metrics: r.metrics))
            done?()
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
            if faces.indices.contains(base) { Photo(file: faces[base].file) }
            if faces.indices.contains(base + 1) { Photo(file: faces[base + 1].file).opacity(blend) }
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
        video = try? await Timelapse.export(faces.map(\.file))
        working = false
        if video == nil { problem = true }
    }
}
