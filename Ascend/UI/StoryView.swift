import SwiftUI
import UniformTypeIdentifiers

/// Das Gesicht in Journey: links für immer dein Start, rechts immer das neueste Foto
struct StoryView: View {
    var angle: Angle
    /// Rollt die Seite hoch, bis der Vergleich ganz zu sehen ist
    var up: () -> Void
    @Environment(AppStore.self) private var store
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.dynamicTypeSize) private var type

    /// Nebeneinander? Vorne liegen die Fotos sonst übereinander, Profile sieht man nebeneinander besser. Gemerkt wird beides einzeln.
    @State private var pairs: [String: Bool] = UserDefaults.standard.dictionary(forKey: "journey.pair") as? [String: Bool] ?? [:]

    /// Im Streifen gewähltes Foto. Gilt nur, solange du hinschaust, danach steht rechts wieder das neueste.
    @State private var picked: UUID?
    /// Hier sind beide Bilder herangefahren
    @State private var near = Demo.value("-near").flatMap(FaceTrend.Kind.init)
    @State private var camera: Shoot?
    @State private var importing = false
    /// Soll gelöscht werden, wartet auf dein Ja
    @State private var doomed: FaceEntry?

    /// Das neueste Foto, das du hier schon gesehen hast. Kommt eins dazu, wechselt es vor deinen Augen.
    @State private var seen: [String: String] = Demo.isOn ? [:] : UserDefaults.standard.dictionary(forKey: "journey.seen") as? [String: String] ?? [:]
    /// Blendet gerade aus, darunter liegt schon das neue
    @State private var past: FaceEntry?
    @State private var fresh = 1.0
    @State private var turn: Task<Void, Never>?
    @State private var visible = false

    /// Was die Kamera gleich aufnimmt. Steht beim Öffnen fest, denn mit jedem Foto fehlt eins weniger.
    private struct Shoot: Identifiable { var id = UUID(); var angles: [Angle] }

    private var today: Day { store.today }
    private var kind: String { angle == .front ? "front" : "side" }
    private var pair: Bool { pairs[kind] ?? (angle != .front) }

    var body: some View {
        let shots = Story.shots(store.data, angle), now = Story.now(store.data, angle), start = Story.start(store.data, angle)
        VStack(alignment: .leading, spacing: 0) {
            if let start {
                full(start, now, shots)
            } else {
                EmptyStage(angle: angle, list: due.isEmpty ? [.left, .right] : due, choose: { importing = true }) { camera = Shoot(angles: $0) }.padding(.top, 16)
            }
        }
        .sheet(isPresented: $importing) { ImportView(angle: angle) }
        .fullScreenCover(item: $camera, onDismiss: { settle(0.3) }) { FaceCaptureView(angles: $0.angles) }
        .alert("Foto löschen?", isPresented: Binding(get: { doomed != nil }, set: { if !$0 { doomed = nil } }), presenting: doomed) { f in
            Button("Löschen", role: .destructive) { withAnimation(.snappy) { drop(f) } }
            Button("Abbrechen", role: .cancel) {}
        } message: { f in
            Text(f.id == start?.id ? "Das ist dein Startfoto vom \(f.day.full). Links steht danach ein anderes." : "Das Foto vom \(f.day.full) ist dann weg.")
        }
        .onAppear {
            visible = true
            if Demo.value("-pair") != nil { pairs = ["front": true] }
            if Demo.value("-open") == "import" { importing = true }
            settle(0.5)
        }
        .onDisappear { visible = false; near = nil; latest() }
        .onChange(of: now?.id) { if camera == nil { settle(0.1) } }
        .onChange(of: angle) { past = nil; fresh = 1; near = nil; picked = nil; settle(0.5) }
        .onChange(of: today) { latest() }
        .onChange(of: phase) { _, p in if p == .background { latest() } }
    }

    @ViewBuilder private func full(_ start: FaceEntry, _ now: FaceEntry?, _ shots: [FaceEntry]) -> some View {
        // Zwei gleiche Bilder gibt es nur, wenn du im Streifen selbst beim Start angekommen bist
        let right = facing(shots, now), other = older(shots, now) ?? (right?.id == start.id ? nil : right)
        CompareView(start: start, now: other, past: past, fresh: fresh, pair: pair, near: other == nil ? nil : near, today: today, note: Story.soon(store.data, angle, today))
            .overlay(alignment: .top) { if other != nil { knobs } }
            .id(angle)
            .padding(.top, 16)
            .id(Self.top)
        action(start, now)
        if shots.count > 1 {
            Filmstrip(faces: shots, now: now?.id, start: start.id, picked: $picked, choose: choose, delete: { doomed = $0 }, swap: { f in withAnimation(.snappy) { store.swapSide(f); picked = nil } })
                .id(angle).padding(.horizontal, -24).padding(.top, 10)
        }
        // Mit großer Schrift untereinander
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                menu(start)
                Spacer(minLength: 0)
                save(start, other)
            }
            VStack(alignment: .leading, spacing: 0) {
                menu(start)
                save(start, other)
            }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Ink.soft)
        .padding(.top, 4)
        if angle == .front { changes(shots).padding(.top, 14) }
    }

    /// Hierhin rollt die Seite beim Heranfahren
    static let top = "story"

    // MARK: Was rechts steht

    /// Im Streifen steht gerade ein anderes als das neueste
    private func older(_ shots: [FaceEntry], _ now: FaceEntry?) -> FaceEntry? { picked == now?.id ? nil : shots.first { $0.id == picked } }

    /// Ein neues Foto wechselt erst, wenn du es auch siehst. Bis dahin steht rechts noch das von davor, oder nichts, wenn es noch keins gab.
    private func facing(_ shots: [FaceEntry], _ now: FaceEntry?) -> FaceEntry? {
        if let f = older(shots, now) { return f }
        guard let last = seen[angle.rawValue] else { return now }
        return last.isEmpty ? nil : shots.first { $0.guided && $0.id.uuidString == last } ?? now
    }

    /// Zurück zum neuesten
    private func latest() { if picked != nil { picked = Story.now(store.data, angle)?.id } }

    /// Bringt rechts das neueste Foto hin. War vorher ein anderes zu sehen, blendet es sichtbar über.
    private func settle(_ wait: Double) {
        turn?.cancel()
        let shots = Story.shots(store.data, angle), start = Story.start(store.data, angle)
        guard let now = Story.now(store.data, angle) else { mark(nil); return }
        let old = facing(shots, now), alone = older(shots, now) == nil && (old == nil || old?.id == start?.id)
        guard old?.id != now.id, !(alone && now.id == start?.id), !calm else { mark(now); return }
        turn = Task {
            // Erst laden, sonst blendet nur Grau ein
            _ = await PhotoVault.full(now.file)
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, visible, camera == nil else { return }
            if alone {
                // Das erste zum Vergleichen: Die Linie kommt von rechts und gibt es frei
                withAnimation(.smooth(duration: 0.9)) { mark(now) }
                return
            }
            past = old
            fresh = 0
            mark(now)
            try? await Task.sleep(for: .milliseconds(40))
            withAnimation(.easeInOut(duration: 1.1)) { fresh = 1 }
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { past = nil }
        }
    }

    /// Bis hierhin hast du es gesehen. Leer heißt: Es gab noch kein Foto aus der Kamera.
    private func mark(_ now: FaceEntry?) {
        if picked != nil { picked = now?.id }
        let last = now?.id.uuidString ?? ""
        guard seen[angle.rawValue] != last else { return }
        seen[angle.rawValue] = last
        if !Demo.isOn { UserDefaults.standard.set(seen, forKey: "journey.seen") }
    }

    // MARK: Knöpfe

    /// Auf dem Bild: links zurück aus der Nähe, rechts Schieben oder nebeneinander
    private var knobs: some View {
        HStack(alignment: .top) {
            if let near {
                Button { look(near) } label: {
                    HStack(spacing: 7) {
                        Text(near.title)
                        Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                    }
                    .font(.footnote.weight(.semibold)).padding(.horizontal, 14).frame(minHeight: 40).glassEffect(.regular.tint(.black.opacity(0.45)).interactive(), in: .capsule)
                    .frame(minHeight: 44).contentShape(.rect)
                }
                .accessibilityLabel("\(near.title), wieder ganzes Bild")
                .transition(.opacity)
            }
            Spacer(minLength: 0)
            Button(action: swap) {
                Image(systemName: pair ? "square.lefthalf.filled" : "square.split.2x1").font(.system(size: 16, weight: .medium)).contentTransition(.symbolEffect(.replace))
                    .frame(width: 40, height: 40).glassEffect(.regular.interactive(), in: .circle)
                    .frame(width: 44, height: 44).contentShape(.circle)
            }
            .accessibilityLabel(pair ? "Übereinander zeigen" : "Nebeneinander zeigen")
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(10)
        .sensoryFeedback(.selection, trigger: pair)
    }

    /// Übereinander oder nebeneinander, und das merken
    private func swap() {
        let on = !pair
        withAnimation(calm ? nil : .smooth(duration: 0.55)) { pairs[kind] = on }
        if !Demo.isOn { UserDefaults.standard.set(pairs, forKey: "journey.pair") }
    }

    private var due: [Angle] { Story.due(store.data, angle, today) }

    /// Direkt unter dem Vergleich: das Foto, das heute noch fehlt. Ist der Start von heute, darfst du ihn nochmal machen.
    @ViewBuilder private func action(_ start: FaceEntry, _ now: FaceEntry?) -> some View {
        if !due.isEmpty {
            Button(Story.button(due)) { camera = Shoot(angles: due) }.buttonStyle(SolidButton(quiet: now != nil)).padding(.top, 12)
        } else if start.id == now?.id, start.day == today {
            Button("Nochmal aufnehmen") { camera = Shoot(angles: [angle]) }.buttonStyle(SolidButton(quiet: true)).padding(.top, 12)
        }
    }

    private func choose(_ f: FaceEntry) {
        withAnimation(calm ? nil : .smooth(duration: 0.5)) {
            near = nil
            store.choose(f)
        }
    }

    private func drop(_ f: FaceEntry) {
        near = nil
        store.remove(f)
        picked = Story.now(store.data, angle)?.id
    }

    @ViewBuilder private func save(_ start: FaceEntry, _ other: FaceEntry?) -> some View {
        if let other, other.id != start.id {
            let both = Versus(before: start, after: other)
            ShareLink(item: both, preview: SharePreview("Dein Vergleich", image: both)) { Label("Sichern", systemImage: "square.and.arrow.up").frame(minHeight: 44).contentShape(.rect) }
                .accessibilityLabel("Vergleich sichern")
        }
    }

    private func menu(_ start: FaceEntry) -> some View {
        let old = Story.old(store.data, angle)
        return Menu {
            ForEach(Story.choices(store.data, angle, picked: picked)) { c in
                Toggle(c.name, isOn: Binding(get: { c.face.id == start.id }, set: { _ in choose(c.face) }))
            }
            Divider()
            Button(old == nil ? "Altes Foto wählen" : "Anderes altes Foto wählen", systemImage: "photo") { importing = true }
            if let old { Button("Altes Foto spiegeln", systemImage: "arrow.left.and.right") { store.flip(old) } }
        } label: {
            HStack(spacing: 5) {
                Text("Start: \(Story.name(start.day, today))").lineLimit(1).minimumScaleFactor(0.8)
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .accessibilityLabel("Startfoto")
        .accessibilityValue(Story.name(start.day, today))
    }

    // MARK: Was sich getan hat

    /// Fährt beide Bilder an die Stelle heran, nochmal tippen fährt zurück
    private func look(_ k: FaceTrend.Kind) {
        withAnimation(calm ? nil : .smooth(duration: 0.65)) {
            near = near == k ? nil : k
            if near != nil { up() }
        }
    }

    @ViewBuilder private func changes(_ shots: [FaceEntry]) -> some View {
        let list = FaceTrend.Kind.allCases.compactMap { FaceTrend.change($0, faces: shots) }
        if list.isEmpty {
            if angle == .front, let t = wait(shots) { small(t) }
        } else {
            VStack(spacing: 0) {
                ForEach(list, id: \.kind) { c in
                    row(c, shots)
                    if c.kind != list.last?.kind { Hairline() }
                }
            }
            .sensoryFeedback(.selection, trigger: near)
            if let t = sinceSerum(shots) { small(t) }
            if list.contains(where: { $0.sure && $0.value < 0 && $0.kind != .hair }) {
                small("Haut und Augen schwanken, zum Beispiel nach kurzen Nächten. Entscheidend ist die Linie über Wochen.")
            }
            small("Verglichen werden deine ersten App-Fotos mit den letzten, und nur die mit gleichmäßigem Licht.")
        }
    }

    /// Was noch fehlt, bis sich etwas vergleichen lässt
    private func wait(_ shots: [FaceEntry]) -> String? {
        let n = FaceTrend.missing(shots)
        guard shots.contains(where: \.guided) else { return nil }
        if n == 0 { return "In ein paar Tagen siehst du hier, was sich verändert hat." }
        return "Noch \(n == 1 ? "ein Foto" : "\(n) Fotos") mit gleichmäßigem Licht, dann siehst du hier, was sich verändert. Schau dafür direkt zum Fenster."
    }

    private func small(_ t: String) -> some View {
        Text(t).font(.footnote).foregroundStyle(Ink.soft).padding(.top, 10).fixedSize(horizontal: false, vertical: true)
    }

    private func row(_ c: FaceTrend.Change, _ shots: [FaceEntry]) -> some View {
        let on = near == c.kind, tone = c.sure && c.value > 0 ? Ink.gain : Color.white, big = type.isAccessibilitySize
        return Button { look(c.kind) } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 7) {
                        Text(c.kind.title).font(.body.weight(.semibold))
                        Image(systemName: on ? "minus.magnifyingglass" : "plus.magnifyingglass").font(.system(size: 13, weight: .semibold)).foregroundStyle(on ? Color.white : Ink.faint)
                    }
                    Text(c.words).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(big ? 3 : 1).minimumScaleFactor(0.85).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                if !big { Spark(values: series(c.kind, shots), color: tone).frame(width: 64, height: 30) }
                Text(c.text).font(.tall(34)).foregroundStyle(tone).lineLimit(1).frame(minWidth: 74, alignment: .trailing)
            }
            .frame(minHeight: 72)
        }
        .buttonStyle(RowButton())
        // Das gewählte bleibt hell, die anderen treten zurück
        .opacity(near == nil || on ? 1 : 0.45)
        .accessibilityLabel("\(c.kind.title), \(c.words), \(c.text)")
        .accessibilityHint(on ? "Zeigt wieder das ganze Bild" : "Fährt beide Bilder heran")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Hat das Augenserum etwas gebracht? Ehrlich, auch wenn nichts zu sehen ist.
    private func sinceSerum(_ shots: [FaceEntry]) -> String? {
        guard let from = store.data.care?.serumFrom, let c = FaceTrend.around(from, .eyes, faces: shots) else { return nil }
        let what = !c.sure ? "kein klarer Unterschied." : "\(c.text), \(c.value > 0 ? "heller" : "dunkler"). Das kann auch am Schlaf liegen."
        return "Augenringe seit dem Serum am \(from.dayMonth): " + what
    }

    /// Werte so gedreht, dass nach oben immer besser heißt
    private func series(_ k: FaceTrend.Kind, _ shots: [FaceEntry]) -> [Double] {
        let a = Array(shots.filter { $0.guided && $0.metrics.fair }.compactMap { $0.metrics[keyPath: k.key] }.suffix(45)), sign = k == .hair ? 1.0 : -1.0
        return a.indices.map { i in a[max(0, i - 3)...i].reduce(0, +) / Double(min(4, i + 1)) * sign }
    }
}

/// Start und neuestes Foto: übereinander zum Schieben oder nebeneinander. Gibt es noch nichts zu vergleichen, steht nur der Start da.
struct CompareView: View {
    var start: FaceEntry
    var now: FaceEntry?
    /// Lag eben noch rechts und blendet gerade aus
    var past: FaceEntry?
    var fresh = 1.0
    var pair: Bool
    var near: FaceTrend.Kind?
    var today: Day
    /// Steht auf dem Startfoto, solange es allein ist
    var note: String
    @State private var x = 0.5
    @State private var grab = false

    private var mode: Stage.Mode { now == nil ? .alone : pair ? .pair : .slide }
    /// Wo der Griff steht: linker Rand, linke Hälfte, rechte Hälfte, rechter Rand
    private var zone: Int { x <= 0 ? 0 : x < 0.5 ? 1 : x < 1 ? 2 : 3 }

    var body: some View {
        GeometryReader { g in
            let w = Double(g.size.width), s = Stage(width: w, mode, cut: x, near: near)
            ZStack(alignment: .topLeading) {
                if let now {
                    ZStack(alignment: .topLeading) {
                        picture(now, s.after)
                        if let past { picture(past, s.after).opacity(1 - fresh) }
                    }
                    .transition(.opacity)
                }
                picture(start, s.before).id(start.id).transition(.opacity)
                line(w, Double(s.size.height))
                alone.opacity(mode == .alone ? 1 : 0)
                if let now { dates(now) }
            }
            .frame(width: w, height: s.size.height, alignment: .topLeading)
            .contentShape(.rect)
            .gesture(SidePan(changed: { p in slide(Double(p.x) / max(1, w)) }, ended: { grab = false }))
        }
        .aspectRatio(Stage.aspect(mode), contentMode: .fit)
        .background(.black)
        .clipShape(.rect(cornerRadius: 28))
        .sensoryFeedback(.impact(weight: .medium), trigger: zone) { a, b in
            // Ein Tick an der Mitte und an den Enden, nicht beim Weglaufen vom Rand
            !(a == 0 && b == 1) && !(a == 3 && b == 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(now.map { "Vergleich \(Story.name(start.day, today)) und \(Story.name($0.day, today))" } ?? "Dein Startfoto, \(Story.name(start.day, today)). \(note)")
        .accessibilityAdjustableAction { d in if mode == .slide { x = min(1, max(0, x + (d == .increment ? 0.1 : -0.1))) } }
    }

    private func picture(_ f: FaceEntry, _ s: Stage.Spot) -> some View {
        Photo(f)
            .frame(width: s.photo.width, height: s.photo.height)
            .offset(x: s.photo.minX - s.window.minX, y: s.photo.minY - s.window.minY)
            .frame(width: s.window.width, height: s.window.height, alignment: .topLeading)
            .clipped()
            .offset(x: s.window.minX, y: s.window.minY)
    }

    private func slide(_ t: Double) {
        guard mode == .slide else { return }
        let v = min(1, max(0, t))
        // Die Mitte hält kurz fest
        x = abs(v - 0.5) < 0.012 ? 0.5 : v
        if !grab { grab = true }
    }

    /// Trennlinie mit Griff. Kommt das erste Foto zum Vergleichen dazu, läuft sie von rechts herein.
    private func line(_ w: Double, _ h: Double) -> some View {
        let at = mode == .alone ? w : mode == .pair ? w / 2 : w * x
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(.white).frame(width: 2, height: h).offset(x: at - 1).shadow(color: .black.opacity(0.3), radius: 3)
            grip.position(x: at, y: h * 0.76)
        }
        .opacity(mode == .slide ? 1 : 0)
        .allowsHitTesting(false)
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
    }

    /// Dein Start, und wann daneben etwas dazukommt
    private var alone: some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer(minLength: 0)
            Text("Dein Start").font(.title3.weight(.semibold))
            Text(note).font(.subheadline).foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(20)
        .background {
            LinearGradient(stops: [.init(color: .black.opacity(0), location: 0.6), .init(color: .black.opacity(0.82), location: 0.94)], startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
    }

    private func dates(_ now: FaceEntry) -> some View {
        let slide = mode == .slide, l = !slide || x > 0.26, r = !slide || x < 0.74
        return HStack(alignment: .bottom, spacing: 13) {
            date(start.day).opacity(l ? 1 : 0).frame(maxWidth: .infinity, alignment: .leading)
            // Beim Überblenden wechselt das Schild mit dem Bild
            date(fresh < 1 ? past?.day ?? now.day : now.day).opacity(r ? 1 : 0).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
        .padding(slide ? 14 : 10)
        .animation(.easeOut(duration: 0.15), value: l)
        .animation(.easeOut(duration: 0.15), value: r)
        .allowsHitTesting(false)
    }

    private func date(_ d: Day) -> some View {
        Text(Story.name(d, today)).font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            .contentTransition(.opacity).padding(.horizontal, 12).frame(minHeight: 32)
            .glassEffect(.regular.tint(.black.opacity(0.45)), in: .capsule)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// Noch kein Foto: ein gezeichneter Kopf, wie es aussehen soll, und was du tun kannst
private struct EmptyStage: View {
    var angle: Angle
    /// Diese Seiten nimmt der Knopf auf
    var list: [Angle]
    var choose: () -> Void
    var shoot: ([Angle]) -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            // Mindestens so groß wie ein Foto, mit großer Schrift auch höher
            Color.clear.aspectRatio(Stage.whole, contentMode: .fit)
            VStack(spacing: 4) {
                Text(angle == .front ? "Dein Startfoto" : "Dein Profil").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text(text).font(.subheadline).foregroundStyle(.white.opacity(0.76)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Group {
                    if angle == .front {
                        Button("Foto wählen", action: choose).buttonStyle(SolidButton()).padding(.top, 14)
                        Button("Erst ein neues machen") { shoot([.front]) }
                            .font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.76)).frame(maxWidth: .infinity, minHeight: 44).buttonStyle(RowButton())
                    } else {
                        Button(Story.button(list)) { shoot(list) }.buttonStyle(SolidButton()).padding(.top, 14).padding(.bottom, 8)
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 150)
            .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity)
        .background(alignment: .top) { HeadCard(angle: angle) }
        .clipShape(.rect(cornerRadius: 28))
    }

    private var text: String {
        if angle == .front { return "Wähl ein Foto von 2025, auf dem du gerade in die Kamera schaust. Damit vergleicht die App jedes neue." }
        return (list.count > 1 ? "Die Fotos von heute sind dein Start." : "Das Foto von heute ist dein Start.") + " Danach kommt jeden Sonntag ein neues dazu."
    }
}

/// Dunkle Karte mit gezeichnetem Kopf. Unten wird sie schwarz, damit Schrift darauf gut zu lesen ist.
struct HeadCard: View {
    var angle: Angle

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(white: 0.14), Color(white: 0.05)], startPoint: .top, endPoint: .bottom)
            HeadLines(angle: angle).aspectRatio(Stage.whole, contentMode: .fit)
            LinearGradient(stops: [.init(color: .black.opacity(0), location: 0.38), .init(color: .black.opacity(0.88), location: 0.76)], startPoint: .top, endPoint: .bottom)
        }
    }
}

/// Feine Linien eines neutralen Kopfes, von vorne oder im Profil
struct HeadLines: View {
    var angle: Angle

    var body: some View {
        Canvas { c, size in
            let head = Bust(angle), unit = Double(size.width) / 345, k = 7.8 * unit
            func at(_ p: Pt) -> CGPoint { CGPoint(x: Double(size.width) / 2 + (p.x - head.middle) * k, y: 28 * unit + (p.y - head.top) * k) }
            let fade = Gradient(colors: [.white.opacity(0.92), .white.opacity(0)])
            for l in head.layers {
                let p = Path { p in
                    for line in l.lines {
                        p.move(to: at(line.start))
                        for b in line.bows { p.addCurve(to: at(b.end), control1: at(b.a), control2: at(b.b)) }
                    }
                }
                let ink: GraphicsContext.Shading = l.outline
                    ? .linearGradient(fade, startPoint: at(Pt(x: head.middle, y: head.fade.from)), endPoint: at(Pt(x: head.middle, y: head.fade.to))) : .color(.white.opacity(l.light))
                c.stroke(p, with: ink, style: StrokeStyle(lineWidth: l.width * unit, lineCap: .round, lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Alle Fotos zum Durchwischen. Das Bild in der Mitte steht rechts im Vergleich, ein Punkt zeigt den Start.
struct Filmstrip: View {
    var faces: [FaceEntry]
    var now: UUID?
    var start: UUID
    @Binding var picked: UUID?
    var choose: (FaceEntry) -> Void
    var delete: (FaceEntry) -> Void
    var swap: (FaceEntry) -> Void
    private let wide: CGFloat = 42, high: CGFloat = 56

    /// Ein Foto im Streifen. Tippen zeigt es rechts, lange tippen öffnet das Menü.
    private func cell(_ f: FaceEntry, on: Bool) -> some View {
        Thumb(file: f.file, view: f.view)
            .frame(width: wide, height: high)
            .overlay(alignment: .bottom) { if f.id == start { mark } }
            .clipShape(.rect(cornerRadius: 9))
            .opacity(on ? 1 : 0.5)
            .contentShape(.rect)
            .onTapGesture { withAnimation(.snappy) { picked = f.id } }
            .contextMenu { options(f) } preview: { Photo(f).frame(width: 240, height: 240 / Stage.whole).clipped() }
    }

    private var mark: some View { Circle().fill(.white).frame(width: 5, height: 5).padding(.bottom, 5).shadow(color: .black.opacity(0.6), radius: 2) }

    @ViewBuilder private func options(_ f: FaceEntry) -> some View {
        if f.id != start { Button("Als Startfoto nehmen", systemImage: "arrow.left.to.line") { choose(f) } }
        if f.angle != .front { Button("Gehört nach \(f.angle == .left ? "rechts" : "links")", systemImage: "arrow.left.and.right") { swap(f) } }
        Button("Löschen", systemImage: "trash", role: .destructive) { delete(f) }
    }

    private var here: FaceEntry? { faces.first { $0.id == picked } ?? faces.first { $0.id == now } ?? faces.last }

    var body: some View {
        let on = here?.id
        GeometryReader { g in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 5) {
                    ForEach(faces) { f in cell(f, on: f.id == on) }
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
        .sensoryFeedback(.selection, trigger: on)
        .accessibilityElement()
        .accessibilityLabel("Fotos durchblättern")
        .accessibilityValue(here.map { $0.day.full + ($0.id == start ? ", Startfoto" : "") } ?? "")
        .accessibilityAdjustableAction { d in
            guard !faces.isEmpty else { return }
            let i = faces.firstIndex { $0.id == on } ?? faces.count - 1
            picked = faces[min(faces.count - 1, max(0, i + (d == .increment ? 1 : -1)))].id
        }
        .accessibilityAction(named: "Als Startfoto nehmen") { if let here { choose(here) } }
        .accessibilityAction(named: "Löschen") { if let here { delete(here) } }
    }
}

/// Start und neuestes Foto als ein Bild. Es entsteht erst, wenn du es teilst, und liegt nirgends herum.
struct Versus: Transferable {
    var before: FaceEntry
    var after: FaceEntry

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { (v: Versus) in try await v.jpeg() }
            .suggestedFileName("Vergleich.jpg")
    }

    /// Nebeneinander auf Schwarz, das Datum klein darunter
    @MainActor func jpeg() throws -> Data {
        let card = HStack(spacing: 24) {
            side(before)
            side(after)
        }
        .padding(56)
        .background(.black)
        let maker = ImageRenderer(content: card)
        maker.scale = 1
        guard let cg = maker.uiImage?.cgImage, let d = Img.jpeg(cg, 0.92) else { throw CocoaError(.fileWriteUnknown) }
        return d
    }

    @MainActor private func side(_ f: FaceEntry) -> some View {
        VStack(alignment: .leading, spacing: 30) {
            ZStack {
                Rectangle().fill(Color(white: 0.11))
                if let i = PhotoVault.image(f.file) { Image(uiImage: i).resizable().scaledToFill().modifier(Closer(view: f.view)) }
            }
            .frame(width: 1024, height: 1360)
            .clipShape(.rect(cornerRadius: 40))
            Text(f.day.full).font(.system(size: 42, weight: .medium)).foregroundStyle(.white.opacity(0.75)).padding(.leading, 8)
        }
    }
}
