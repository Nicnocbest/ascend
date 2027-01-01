import PhotosUI
import SwiftUI

/// Körperbilder in Journey: links der Start, rechts das neueste, und der Knopf für den nächsten Monat
struct PosesCard: View {
    @Environment(AppStore.self) private var store
    @State private var picked: String?
    @State private var chosen: [PhotosPickerItem] = []
    @State private var open: Sheet?
    @State private var picking = false
    @State private var working = false
    @State private var problem: String?

    private enum Sheet: String, Identifiable {
        case run, reveal, edit
        var id: String { rawValue }
    }

    private var list: [BodyPose] { Poses.list(store.data) }
    private var pose: BodyPose? { list.first { $0.id == picked } ?? list.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Section_(title: "Körperbilder")
                if !list.isEmpty {
                    Button { open = .edit } label: { Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44).contentShape(.rect) }
                        .buttonStyle(RowButton()).accessibilityLabel("Startbilder ändern")
                }
            }
            if let pose, let start = Poses.start(store.data, pose.id) { full(pose, start) } else { empty }
            if let problem { Text(problem).font(.subheadline).foregroundStyle(Ink.soft).padding(.top, 10).fixedSize(horizontal: false, vertical: true) }
        }
        .photosPicker(isPresented: $picking, selection: $chosen, maxSelectionCount: 12, selectionBehavior: .ordered, matching: .images)
        .onChange(of: chosen) { _, c in if !c.isEmpty { Task { await bring(c) } } }
        .fullScreenCover(item: $open) { s in
            switch s {
            case .run: PoseRun()
            case .reveal: RevealView(poses: list)
            case .edit: PoseEdit()
            }
        }
        .onChange(of: Way.shared.poses, initial: true) { _, on in
            guard on else { return }
            Task {
                // Erst die Seite ankommen lassen
                try? await Task.sleep(for: .milliseconds(450))
                Way.shared.poses = false
                if !list.isEmpty, open == nil { open = .run }
            }
        }
        .onAppear { if let v = Demo.value("-open"), v.hasPrefix("pose-") { open = Sheet(rawValue: String(v.dropFirst(5))) } }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Wähl deine Startbilder aus Fotos. Ab dann machst du jeden Monat dieselben Posen und siehst beim Grand Reveal, was sich getan hat.")
                .foregroundStyle(Ink.soft).padding(.top, 6).fixedSize(horizontal: false, vertical: true)
            Text("Tipp sie in dieser Reihenfolge an: \(Poses.names.joined(separator: ", ")).").padding(.top, 12).fixedSize(horizontal: false, vertical: true)
            Button { problem = nil; picking = true } label: { if working { ProgressView().tint(.black) } else { Text("Startbilder wählen") } }
                .buttonStyle(SolidButton()).disabled(working).padding(.top, 18)
            Text("Sie bleiben nur auf diesem iPhone.").font(.footnote).foregroundStyle(Ink.soft).padding(.top, 10)
        }
    }

    @ViewBuilder private func full(_ pose: BodyPose, _ start: PoseShot) -> some View {
        let now = Poses.now(store.data, pose.id), due = !Poses.due(store.data, store.today).isEmpty
        PoseTabs(list: list, picked: pose.id) { p in withAnimation(.snappy) { picked = p } }.padding(.horizontal, -24).padding(.top, 10)
        Group {
            if let now { Wipe(old: start, new: now) } else { PosePhoto(file: start.file).clipShape(.rect(cornerRadius: 28)) }
        }
        .id(pose.id).padding(.top, 14)
        HStack {
            Text(Story.name(start.day, store.today))
            Spacer()
            if let now { Text(Story.name(now.day, store.today)) }
        }
        .font(.subheadline).foregroundStyle(Ink.soft).padding(.top, 10)
        if now == nil, !due, let n = Poses.next(store.data) {
            Text("Das ist dein Start. Am \(n.dayMonth) kommt das zweite Bild daneben.").font(.subheadline).foregroundStyle(Ink.soft).padding(.top, 4).fixedSize(horizontal: false, vertical: true)
        }
        if due {
            Button("Bilder für diesen Monat machen") { open = .run }.buttonStyle(SolidButton()).padding(.top, 18)
        }
        if list.contains(where: { Poses.now(store.data, $0.id) != nil }) {
            Button { open = .reveal } label: { Label("Grand Reveal ansehen", systemImage: "play.fill") }.buttonStyle(SolidButton(quiet: true)).padding(.top, due ? 10 : 18)
        }
    }

    private func bring(_ items: [PhotosPickerItem]) async {
        working = true
        defer { working = false; chosen = [] }
        var out: [PoseShot] = [], lost = 0
        for i in items {
            if let d = try? await i.loadTransferable(type: Data.self), let s = await PoseFinder.bring(d, today: store.today) { out.append(s) } else { lost += 1 }
        }
        withAnimation(.snappy) { store.begin(out) }
        Notifier.schedule(store.data)
        problem = lost == 0 ? nil : "\(lost == 1 ? "Ein Bild" : "\(lost) Bilder") ließ\(lost == 1 ? "" : "en") sich nicht laden. Öffne es kurz in der Fotos-App, dann hol es über die drei Punkte nach."
    }
}

/// Namen der Posen in einer Reihe, seitlich zu schieben
private struct PoseTabs: View {
    var list: [BodyPose]
    var picked: String
    var tap: (String) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(list) { p in
                    let on = p.id == picked
                    Button { tap(p.id) } label: {
                        Text(p.name).font(.subheadline.weight(.semibold)).foregroundStyle(on ? .black : .white).padding(.horizontal, 16).frame(minHeight: 40)
                            .background(on ? Color.white : Ink.fill, in: .capsule).contentShape(.capsule)
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, 24)
        }
        .scrollIndicators(.hidden)
        .sensoryFeedback(.selection, trigger: picked)
    }
}

/// Ein Körperbild im festen Format
struct PosePhoto: View {
    var file: String
    var body: some View {
        Color.clear.aspectRatio(Poses.aspect, contentMode: .fit).overlay { Photo(file: file) }.clipped()
    }
}

/// Altes und neues Bild übereinander. Die Linie lässt sich ziehen.
struct Wipe: View {
    var old: PoseShot
    var new: PoseShot
    /// Anteil, an dem die Linie steht. Rechts davon ist das neue Bild.
    @State private var at = 0.5
    /// Läuft beim Reveal einmal von rechts nach links
    var show = false
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        PosePhoto(file: old.file)
            .overlay {
                GeometryReader { g in
                    let w = g.size.width, x = w * at
                    PosePhoto(file: new.file).mask(alignment: .trailing) { Rectangle().frame(width: max(0, w - x)) }
                    Rectangle().fill(.white).frame(width: 2).shadow(color: .black.opacity(0.5), radius: 4).position(x: x, y: g.size.height / 2)
                    Circle().fill(.white).frame(width: 34, height: 34)
                        .overlay { Image(systemName: "arrow.left.and.right").font(.system(size: 13, weight: .bold)).foregroundStyle(.black) }
                        .position(x: x, y: g.size.height * 0.86)
                    SideTouch { p in at = min(1, max(0, Double(p / max(1, w)))) }
                }
            }
            .clipShape(.rect(cornerRadius: 28))
            .task {
                guard show, !calm, !Demo.isOn else { return }
                at = 1
                _ = await PhotoVault.full(new.file)
                try? await Task.sleep(for: .milliseconds(700))
                withAnimation(.smooth(duration: 1.5)) { at = 0 }
                try? await Task.sleep(for: .milliseconds(2300))
                withAnimation(.smooth(duration: 0.8)) { at = 0.5 }
            }
            .accessibilityElement()
            .accessibilityLabel("Vergleich, links der Start, rechts heute")
            .accessibilityAdjustableAction { d in at = min(1, max(0, at + (d == .increment ? 0.1 : -0.1))) }
    }
}

/// Nimmt das Wischen zur Seite, hoch und runter scrollt die Seite weiter
private struct SideTouch: View {
    var move: (CGFloat) -> Void
    var body: some View {
        Color.clear.contentShape(.rect).gesture(SidePan(changed: { move($0.x) }, ended: {}))
    }
}

// MARK: Aufnehmen

/// Macht alle Posen nacheinander. Die Linie vom Start liegt über dem Kamerabild, und sobald du passt, löst es von selbst aus.
struct PoseRun: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    /// Steht beim Öffnen fest, sonst würde die Liste mit jedem Bild kürzer
    @State private var list: [BodyPose] = []
    @State private var step = 0
    @State private var stage = Demo.value("-stage") == "live" ? 1 : 0
    @State private var cam = PoseCamera()
    @State private var voice = Voice()
    @State private var flash = false
    @State private var saved = 0
    @State private var problem: String?
    @State private var count: Int?

    private var pose: BodyPose? { list.indices.contains(step) ? list[step] : nil }
    private var start: PoseShot? { pose.flatMap { Poses.start(store.data, $0.id) } }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch stage {
            case 0: intro
            case 1: live.task { await open() }
            default: RevealView(poses: list)
            }
        }
        .onAppear {
            if list.isEmpty { list = Poses.due(store.data, store.today).ifEmpty(Poses.list(store.data)) }
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear { close(); UIApplication.shared.isIdleTimerDisabled = false }
        .sensoryFeedback(.success, trigger: saved)
        .statusBarHidden()
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { dismiss() } label: { GlassIcon(name: "xmark", size: 15) }.buttonStyle(.plain).accessibilityLabel("Abbrechen")
            Text("Körperbilder").font(.largeTitle.weight(.bold)).padding(.top, 12)
            VStack(alignment: .leading, spacing: 16) {
                line(1, "Stell dich vor denselben Spiegel wie beim Start, am besten zur gleichen Tageszeit.")
                line(2, "Halt das iPhone wie damals. Auf dem Bildschirm siehst du die Linie von deinem Startbild.")
                line(3, "Stell dich genau hinein. Passt es, macht Ascend das Foto von selbst.")
            }
            .padding(.top, 20)
            Text("\(list.count == 1 ? "Eine Pose" : "\(Num.words(list.count)) Posen"), etwa \(max(2, list.count / 2 + 1)) Minuten. Die Bilder bleiben nur auf diesem iPhone.")
                .foregroundStyle(Ink.soft).padding(.top, 22).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Los") { stage = 1 }.buttonStyle(SolidButton()).disabled(list.isEmpty)
        }
        .padding(24)
    }

    private func line(_ n: Int, _ t: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text("\(n)").font(.tall(24)).frame(width: 14, alignment: .leading)
            Text(t).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var live: some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: { GlassIcon(name: "xmark", size: 15) }.buttonStyle(.plain).accessibilityLabel("Abbrechen")
                Spacer()
                Text("\(pose?.name ?? ""), \(min(step + 1, list.count)) von \(list.count)").font(.subheadline.weight(.semibold)).padding(.horizontal, 16).frame(height: 44).glassEffect(.regular, in: .capsule)
                Spacer()
                Button("Auslassen") { next() }.font(.subheadline.weight(.semibold)).foregroundStyle(Ink.soft).frame(minWidth: 44, minHeight: 44).disabled(cam.state == .saving)
            }
            .padding(.horizontal, 20)
            Spacer(minLength: 8)
            frame
            Text(problem ?? words).font(.title3.weight(.semibold)).multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 60).padding(.horizontal, 20).padding(.top, 6)
            if cam.nudge, problem == nil { Text("Klappt es nicht? Tipp auf den Auslöser, dann hast du drei Sekunden.").font(.subheadline).foregroundStyle(Ink.soft).multilineTextAlignment(.center).padding(.horizontal, 20) }
            Spacer(minLength: 4)
            if cam.state == .denied {
                Button("Einstellungen öffnen") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(SolidButton()).padding(.horizontal, 20)
            } else {
                shutter
            }
        }
        .padding(.vertical, 12)
    }

    /// Genau das, was gespeichert wird: 3 zu 4, darüber die Linie vom Start
    private var frame: some View {
        let good = cam.state == .look(.good) || cam.state == .saving
        return Color.clear.aspectRatio(Poses.aspect, contentMode: .fit)
            .overlay { CameraPreview(session: cam.session) }
            .overlay { if Demo.isOn, let s = start { Photo(file: s.file).opacity(0.5) } }
            .overlay {
                if let l = start?.line, l.count > 20 {
                    GeometryReader { g in
                        let p = Self.path(l, g.size.height)
                        p.stroke(.black.opacity(0.45), style: StrokeStyle(lineWidth: 6, lineJoin: .round))
                        p.stroke(good ? Ink.gain : Color.white, style: StrokeStyle(lineWidth: 3, lineJoin: .round, dash: good ? [] : [9, 7]))
                    }
                }
            }
            // So sah es am Anfang aus
            .overlay(alignment: .topLeading) { if let s = start { PosePhoto(file: s.file).frame(width: 84).clipShape(.rect(cornerRadius: 12)).padding(12) } }
            .overlay(alignment: .bottom) { Capsule().fill(Ink.gain).frame(height: 5).scaleEffect(x: cam.hold, anchor: .leading).animation(.linear(duration: 0.12), value: cam.hold).padding(14) }
            .overlay { if let count { Text("\(count)").font(.tall(200)).contentTransition(.numericText(countsDown: true)).shadow(color: .black.opacity(0.5), radius: 12) } }
            .overlay { Color.white.opacity(flash ? 1 : 0) }
            .clipShape(.rect(cornerRadius: 24))
            .accessibilityHidden(true)
    }

    private static func path(_ l: [Double], _ high: CGFloat) -> Path {
        Path { p in
            var dots: [CGPoint] = []
            for i in stride(from: 0, to: l.count - 1, by: 2) { dots.append(CGPoint(x: CGFloat(l[i]) * high, y: CGFloat(l[i + 1]) * high)) }
            p.addLines(dots)
            p.closeSubpath()
        }
    }

    private var words: String {
        switch cam.state {
        case .starting: return "Kamera startet"
        case .denied: return "Ohne Kamera geht es nicht. Erlaub sie in den Einstellungen."
        case .broken: return "Von der Kamera kommt kein Bild. Schließ das hier und öffne es nochmal."
        case .taken: return "Gerade benutzt etwas anderes die Kamera."
        case .hot: return "Dein iPhone ist zu warm. Leg es kurz weg."
        case let .look(l): return PoseMatch.text(l)
        case .free: return "Hier gibt es keine Linie. Stell dich wie auf dem kleinen Bild hin und tipp auf den Auslöser."
        case .saving: return "Hab ich"
        }
    }

    private var shutter: some View {
        let off = cam.stuck || cam.state == .saving || count != nil
        return Button { Task { await timer() } } label: {
            ZStack {
                Circle().strokeBorder(.white, lineWidth: 4).frame(width: 72, height: 72)
                Circle().fill(.white).frame(width: 56, height: 56)
            }
            .contentShape(.circle)
        }
        .buttonStyle(RowButton()).disabled(off).opacity(off ? 0.35 : 1).accessibilityLabel("Selbst auslösen, nach drei Sekunden")
    }

    // MARK: Ablauf

    private func open() async {
        guard !cam.over else { return }
        cam.voice = voice
        cam.onPhoto = { i in Task { await take(i) } }
        aim()
        await cam.begin()
        // Erst mit laufender Kamera weiß sie, dass es keine Linie gibt
        aim()
    }

    private func aim() {
        guard let pose else { return }
        if !Demo.isOn { voice.say(pose.name) }
        cam.aim((start?.joints?.count ?? 0) >= 4 ? start?.joints : nil)
    }

    private func timer() async {
        for n in [3, 2, 1] {
            withAnimation(.snappy) { count = n }
            try? await Task.sleep(for: .seconds(1))
            guard !cam.over, cam.state != .saving else { count = nil; return }
        }
        count = nil
        cam.shoot()
    }

    private func take(_ image: CGImage) async {
        guard let pose else { return }
        flash = true
        withAnimation(.easeOut(duration: 0.4)) { flash = false }
        let day = store.today, id = pose.id
        let shot = await Task.detached(priority: .userInitiated) { PoseFinder.shot(image, pose: id, day: day, lines: false) }.value
        guard !cam.over else { if let shot { PhotoVault.delete(shot.file) }; return }
        guard let shot else {
            problem = "Das Bild ließ sich nicht speichern. Ist auf dem iPhone noch Platz?"
            try? await Task.sleep(for: .seconds(3))
            problem = nil
            aim()
            return
        }
        store.add(shot)
        saved += 1
        next()
    }

    private func next() {
        guard step + 1 < list.count else {
            voice.say(saved > 0 ? "Fertig" : "")
            close()
            Notifier.schedule(store.data)
            if saved > 0 { withAnimation(.smooth) { stage = 2 } } else { dismiss() }
            return
        }
        withAnimation(.snappy) { step += 1 }
        cam.pause()
        Task {
            // Kurz Zeit für die nächste Pose
            try? await Task.sleep(for: .milliseconds(1200))
            if !cam.over { aim() }
        }
    }

    private func close() {
        cam.end()
        voice.close(now: stage != 2 && saved < list.count)
    }
}

// MARK: Grand Reveal

/// Pose für Pose: erst der Start, dann fährt das neue Bild darüber. Am Ende steht, was du dafür getan hast.
struct RevealView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var page = Demo.value("-page").flatMap(Int.init) ?? 0
    @State private var scan = false
    private let pairs: [(pose: BodyPose, old: PoseShot, new: PoseShot)]

    init(poses: [BodyPose]) {
        let d = AppStore.shared.data
        pairs = poses.compactMap { p in
            guard let a = Poses.start(d, p.id), let b = Poses.now(d, p.id) else { return nil }
            return (p, a, b)
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Button { dismiss() } label: { GlassIcon(name: "xmark", size: 15) }.buttonStyle(.plain).accessibilityLabel("Schließen")
                    Spacer()
                    if page < pairs.count { Text("\(page + 1) von \(pairs.count)").font(.subheadline.weight(.semibold)).foregroundStyle(Ink.soft) }
                }
                if pairs.indices.contains(page) { shown(pairs[page]).id(page).transition(.opacity) } else { end.transition(.opacity) }
            }
            .padding(24)
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: page)
        .fullScreenCover(isPresented: $scan) { BodyCaptureView() }
    }

    private func shown(_ p: (pose: BodyPose, old: PoseShot, new: PoseShot)) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 8)
            Text(p.pose.name).font(.tall(56)).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
            Wipe(old: p.old, new: p.new, show: true).frame(maxWidth: .infinity).padding(.top, 12)
            HStack {
                Text(Story.name(p.old.day, store.today))
                Spacer()
                Text(Story.name(p.new.day, store.today))
            }
            .font(.subheadline).foregroundStyle(Ink.soft).padding(.top, 10)
            Spacer(minLength: 16)
            Button("Weiter") { withAnimation(.smooth) { page += 1 } }.buttonStyle(SolidButton())
        }
    }

    private var end: some View {
        let first = pairs.map(\.old.day).min() ?? store.today, days = Set(store.data.sessions.filter { $0.day >= first }.map(\.day)).count
        let gain = Strength.overall(store.data), due = store.data.nextBodyScan(from: store.today) == store.today
        return VStack(alignment: .leading, spacing: 0) {
            Spacer()
            Text("Das war Arbeit").font(.largeTitle.weight(.bold))
            HStack(alignment: .top, spacing: 36) {
                Figures(value: "\(days)", label: days == 1 ? "Training seit dem Start" : "Trainings seit dem Start", size: 76)
                if let gain, gain > 0 { Figures(value: Num.change(gain), label: "stärker", size: 76, color: Ink.gain) }
            }
            .padding(.top, 22)
            Text("Licht, Pumpe und Haltung ändern ein Bild mehr als ein Monat Training. Über drei, vier Monate siehst du es richtig.")
                .foregroundStyle(Ink.soft).padding(.top, 24).fixedSize(horizontal: false, vertical: true)
            if let n = Poses.next(store.data), n > store.today { Text("Die nächsten Bilder machst du am \(n.dayMonth).").padding(.top, 12) }
            Spacer()
            if due { Button("Körper-Scan dazu machen") { scan = true }.buttonStyle(SolidButton(quiet: true)).padding(.bottom, 10) }
            Button("Fertig") { dismiss() }.buttonStyle(SolidButton())
        }
    }
}

// MARK: Ändern

/// Startbilder: tauschen, umbenennen, löschen, eins dazu
struct PoseEdit: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var target: String?
    @State private var item: PhotosPickerItem?
    @State private var picking = false
    @State private var working = false
    @State private var doomed: BodyPose?

    private let grid = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Tipp auf ein Bild, um es zu tauschen oder umzubenennen.").foregroundStyle(Ink.soft)
                    LazyVGrid(columns: grid, spacing: 18) {
                        ForEach(Poses.list(store.data)) { p in tile(p) }
                    }
                    Button { target = nil; picking = true } label: { if working { ProgressView().tint(.white) } else { Label("Pose dazu", systemImage: "plus") } }
                        .buttonStyle(SolidButton(quiet: true)).disabled(working)
                    Toggle("Jeden Monat erinnern", isOn: Binding(get: { store.data.settings.poseNews != false }, set: { v in store.update { $0.settings.poseNews = v }; Notifier.schedule(store.data) }))
                    Text("Die Bilder liegen verschlüsselt nur auf diesem iPhone. Sie kommen nicht in deine Sicherung.").font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                }
                .padding(24)
            }
            .background(.black)
            .navigationTitle("Startbilder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
        .photosPicker(isPresented: $picking, selection: $item, matching: .images)
        .onChange(of: item) { _, i in if let i { Task { await bring(i) } } }
        .alert("Pose löschen?", isPresented: Binding(get: { doomed != nil }, set: { if !$0 { doomed = nil } }), presenting: doomed) { p in
            Button("Löschen", role: .destructive) { withAnimation(.snappy) { store.removePose(p.id) }; Notifier.schedule(store.data) }
            Button("Abbrechen", role: .cancel) {}
        } message: { p in
            Text("Alle Bilder von „\(p.name)“ sind dann aus Ascend weg.")
        }
    }

    private func tile(_ p: BodyPose) -> some View {
        Menu {
            Button("Anderes Startbild", systemImage: "photo") { target = p.id; picking = true }
            Menu("Umbenennen") { ForEach(Poses.names, id: \.self) { n in Button(n) { withAnimation(.snappy) { store.update { Poses.name(p.id, n, in: &$0) } } } } }
            Button("Löschen", systemImage: "trash", role: .destructive) { doomed = p }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                if let s = Poses.start(store.data, p.id) { PosePhoto(file: s.file).clipShape(.rect(cornerRadius: 18)) }
                Text(p.name).font(.body.weight(.semibold)).foregroundStyle(.white)
            }
        }
        .buttonStyle(RowButton())
    }

    private func bring(_ i: PhotosPickerItem) async {
        let id = target
        working = true
        defer { working = false; item = nil }
        guard let d = try? await i.loadTransferable(type: Data.self), let s = await PoseFinder.bring(d, today: store.today) else { return }
        withAnimation(.snappy) { if let id { store.replace(id, with: s) } else { store.begin([s]) } }
        Notifier.schedule(store.data)
    }
}
