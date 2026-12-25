import SwiftUI

/// Geführtes Gesichtsfoto. Nimmt die Blickwinkel nacheinander auf.
struct FaceCaptureView: View {
    /// Steht ab dem Öffnen fest. Die Startseite zählt nur, was heute noch fehlt, und würde mittendrin eine Seite überspringen.
    @State private var angles: [Angle]
    /// Was nach dem Foto von vorne kommt. Läuft erst, wenn die Kamera ganz zu ist.
    var after: (() -> Void)?
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var cam = FaceCamera()
    @State private var step = 0
    @State private var flash = false
    @State private var problem: String?
    @State private var saved: [FaceEntry] = []
    @State private var finished = false
    /// Zählt mit „Nochmal“ hoch, dann geht die Kamera neu an
    @State private var round = 0
    /// „Weiter zur Pflege“ getippt
    @State private var onward = false

    init(angles: [Angle], after: (() -> Void)? = nil) {
        _angles = State(initialValue: angles)
        self.after = after
    }

    private var angle: Angle { angles.isEmpty ? .front : angles[min(step, angles.count - 1)] }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if finished { result.transition(.opacity) } else { live.transition(.opacity) }
        }
        // Startet erst, wenn die Vorschau schon an der Kamera hängt
        .task(id: round) { await open() }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { closed() }
        .sensoryFeedback(.impact(weight: .heavy), trigger: saved.count) { a, b in b > a }
        .statusBarHidden()
    }

    private func open() async {
        // Schon wieder zu, bevor es losging
        guard !cam.over else { return }
        if Demo.value("-stage") == "saved" {
            saved = angles.compactMap { Story.now(store.data, $0) }
            finished = true
            return
        }
        cam.aim(angle)
        cam.onPhoto = { s in Task { await take(s) } }
        await cam.begin()
    }

    private func closed() {
        cam.end()
        UIApplication.shared.isIdleTimerDisabled = false
        guard onward, let after else { return }
        onward = false
        // Einen Durchlauf später ist auch für iOS alles zu, dann darf sich das Nächste öffnen
        Task { after() }
    }

    /// Neue Aufnahme, das Foto von eben wird dabei ersetzt
    private func again() {
        cam.end()
        cam = FaceCamera()
        step = 0
        saved = []
        round += 1
        withAnimation(.snappy) { finished = false }
    }

    private var live: some View {
        let good = cam.hint == .hold || cam.hint == .saving
        return ZStack {
            GeometryReader { g in
                CameraPreview(session: cam.session).frame(width: g.size.width, height: g.size.height)
                    .scaleEffect(cam.zoom, anchor: UnitPoint(x: 0.5, y: 0.44))
            }
            .clipped()
            .ignoresSafeArea()
            if Demo.isOn, let i = Demo.portrait(angle == .front ? "demo-40" : "demo-\(angle.rawValue)-20") { Image(uiImage: i).resizable().scaledToFit().offset(y: -40) }
            guide(good)
            VStack(spacing: 0) {
                HStack {
                    Button { dismiss() } label: { GlassIcon(name: "xmark", size: 15) }.buttonStyle(.plain).accessibilityLabel("Abbrechen")
                    Spacer()
                    if angles.count > 1 {
                        Text("\(angle.label), \(step + 1) von \(angles.count)").font(.subheadline.weight(.semibold)).padding(.horizontal, 16).frame(height: 44).glassEffect(.regular, in: .capsule)
                    }
                }
                Spacer()
                words(good)
                if cam.hint == .denied {
                    Button("Einstellungen öffnen") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(SolidButton())
                } else {
                    shutter
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            Color.white.ignoresSafeArea().opacity(flash ? 1 : 0).allowsHitTesting(false)
        }
    }

    private func guide(_ good: Bool) -> some View {
        let clear: Double = cam.hint.stuck ? 0.25 : good ? 0.35 : 0.8
        let dash: [CGFloat] = good ? [] : [7, 8]
        return GeometryReader { g in
            let oval = place(in: g.size)
            // Außen abdunkeln, damit klar ist, wo das Gesicht hingehört
            Self.outside(oval, g.size).fill(Color.black.opacity(0.5), style: FillStyle(eoFill: true))
            Ellipse().path(in: oval).stroke(Color.white.opacity(clear), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: dash))
            Ring(rect: oval, amount: cam.hold).stroke(Ink.gain, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .shadow(color: Ink.glow.opacity(0.9), radius: 10)
                .animation(.linear(duration: 0.1), value: cam.hold)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Wo das Oval steht. Im Profil etwas breiter, damit Nase und Hinterkopf hineinpassen.
    private func place(in s: CGSize) -> CGRect {
        let share: CGFloat = angle == .front ? 0.66 : 0.74
        let w: CGFloat = s.width * share
        let h: CGFloat = w * 1.36
        let y: CGFloat = s.height * 0.44 - h / 2
        return CGRect(x: (s.width - w) / 2, y: y, width: w, height: h)
    }

    private static func outside(_ oval: CGRect, _ s: CGSize) -> Path {
        var p = Path(CGRect(origin: .zero, size: s).insetBy(dx: -200, dy: -200))
        p.addEllipse(in: oval)
        return p
    }

    private func words(_ good: Bool) -> some View {
        let note = problem ?? cam.hint.text(angle)
        return VStack(spacing: 4) {
            Text(note).font(.title3.weight(.semibold)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .id(note).transition(.opacity)
            if cam.nudge, !good, problem == nil, !cam.hint.stuck {
                Text("Klappt es nicht? Tipp selbst auf den Auslöser.").font(.subheadline).foregroundStyle(.white.opacity(0.75))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 66)
        .shadow(color: .black.opacity(0.6), radius: 6)
        .animation(.easeOut(duration: 0.15), value: note)
    }

    private var shutter: some View {
        let off = cam.hint.stuck || cam.hint == .saving || problem != nil
        return Button { cam.shoot() } label: {
            ZStack {
                Circle().strokeBorder(.white, lineWidth: 4).frame(width: 76, height: 76)
                Circle().fill(.white).frame(width: 60, height: 60)
            }
            .contentShape(.circle)
        }
        .buttonStyle(RowButton())
        .disabled(off)
        .opacity(off ? 0.35 : 1)
        .accessibilityLabel("Selbst auslösen")
        .padding(.top, 10)
    }

    private func take(_ shot: FaceCamera.Shot) async {
        let cam = self.cam
        cam.pause(true)
        blink()
        let r = try? await FaceAnalyzer.process(shot.image, hair: shot.hair, angle: shot.angle, lens: shot.lens, zoom: cam.zoom)
        // Zugemacht, während das Foto noch ausgewertet wurde: Dann zählt es nicht
        guard !cam.over else { return }
        guard let r else {
            await retry("Dein Gesicht war nicht richtig zu erkennen. Halt das iPhone gerade vor dich, dann klappt es.")
            return
        }
        if let upright = shot.upright { cam.settle(upright && !r.turned) }
        guard let file = try? PhotoVault.save(r.aligned) else {
            await retry("Das Foto ließ sich nicht speichern. Ist auf dem iPhone noch Platz?")
            return
        }
        let entry = FaceEntry(day: store.today, angle: shot.angle, guided: true, file: file, metrics: r.metrics, plain: true)
        store.add(entry)
        saved.append(entry)
        if step + 1 < angles.count {
            step += 1
            cam.aim(angle)
            try? await Task.sleep(for: .milliseconds(900))
            cam.pause(false)
        } else {
            cam.end()
            withAnimation(.snappy) { finished = true }
        }
    }

    /// Sagen, woran es lag, und dann denselben Blickwinkel nochmal
    private func retry(_ why: String) async {
        let cam = self.cam
        problem = why
        cam.aim(angle)
        try? await Task.sleep(for: .seconds(2.5))
        problem = nil
        cam.pause(false)
    }

    /// Kurz weiß, damit du merkst, dass ausgelöst wurde
    private func blink() {
        flash = true
        Task {
            try? await Task.sleep(for: .milliseconds(50))
            withAnimation(.easeOut(duration: 0.35)) { flash = false }
        }
    }

    // MARK: Danach

    private var result: some View {
        let front = store.data.faces(.front), list = FaceTrend.Kind.allCases.compactMap { FaceTrend.change($0, faces: front) }.filter(\.sure)
        return VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            pictures
            Text("Gespeichert").font(.title.weight(.bold)).padding(.top, 24).accessibilityAddTraits(.isHeader)
            if let news {
                Text(news).foregroundStyle(Ink.soft).padding(.top, 4).fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(spacing: 34) {
                    ForEach(list, id: \.kind) { c in Figures(value: c.text, label: c.kind.title, size: 38, color: c.sure && c.value > 0 ? Ink.gain : .white) }
                }
                .padding(.top, 16)
            }
            Spacer(minLength: 20)
            HStack(spacing: 12) {
                Button("Nochmal", action: again).buttonStyle(SolidButton(quiet: true)).frame(maxWidth: care ? 116 : .infinity)
                Button(care ? "Weiter zur Pflege" : "Fertig") { onward = care; dismiss() }.buttonStyle(SolidButton())
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .padding(24)
    }

    /// Ein Foto groß, mehrere nebeneinander
    private var pictures: some View {
        HStack(spacing: 8) {
            ForEach(saved) { s in
                Photo(file: s.file).aspectRatio(Stage.whole, contentMode: .fit).clipShape(.rect(cornerRadius: saved.count > 1 ? 18 : 28))
                    .accessibilityElement().accessibilityLabel(s.angle.label)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: saved.count > 1 ? nil : 440)
    }

    /// Ein Satz statt der Zahlen, solange es noch nichts zu vergleichen gibt oder du nur die Seiten gemacht hast
    private var news: String? {
        let start = saved.filter { $0.angle != .front && Story.start(store.data, $0.angle)?.id == $0.id }
        if let one = start.first {
            let what = start.count > 1 ? "Das ist dein Start für beide Seiten." : one.angle == .left ? "Das ist dein Start für links." : "Das ist dein Start für rechts."
            return what + " In Journey steht daneben immer das neueste."
        }
        guard let shot = saved.last(where: { $0.angle == .front }) else { return "In Journey siehst du beide neben deinem Start." }
        // Mit Sonne auf einer Seite misst man den Schatten statt der Haut
        if !shot.metrics.fair { return "Das Licht war auf beiden Seiten verschieden. Das Foto ist gespeichert, für die Werte zählt es nicht. Schau nächstes Mal direkt zum Fenster." }
        let front = store.data.faces(.front), n = FaceTrend.missing(front)
        if n > 0 { return "Gutes Licht. Noch \(n == 1 ? "ein Foto" : "\(n) Fotos") wie dieses, dann siehst du hier, was sich verändert." }
        return FaceTrend.Kind.allCases.contains { FaceTrend.change($0, faces: front)?.sure == true } ? nil : "Noch kein klarer Unterschied zu deinen ersten Fotos."
    }

    /// Nach einem Foto von vorne geht es mit der Pflege weiter, wenn die Ansicht darunter das möchte
    private var care: Bool { after != nil && saved.contains { $0.angle == .front } }
}

/// Oval, das sich oben beginnend füllt
private struct Ring: Shape {
    var rect: CGRect
    var amount: Double
    var animatableData: Double { get { amount } set { amount = newValue } }

    func path(in _: CGRect) -> Path {
        guard amount > 0.01 else { return Path() }
        let n = max(1, Int(120 * amount))
        let step: Double = 2 * Double.pi * amount / Double(n)
        let midX = Double(rect.midX), midY = Double(rect.midY)
        let wide = Double(rect.width) / 2, high = Double(rect.height) / 2
        var dots: [CGPoint] = []
        for i in 0...n {
            // Null ist oben, dann im Uhrzeigersinn
            let turn: Double = step * Double(i) - Double.pi / 2
            let x: Double = midX + wide * cos(turn)
            let y: Double = midY + high * sin(turn)
            dots.append(CGPoint(x: x, y: y))
        }
        var p = Path()
        p.addLines(dots)
        return p
    }
}

/// Körper-Scan: Handy hinstellen, zurückgehen, den Ansagen folgen
struct BodyCaptureView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var cam = BodyCamera()
    @State private var height = 175.0
    @State private var stage = 0
    @State private var entry: BodyEntry?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch stage {
            case 0: intro
            case 1: live.task { await cam.begin() }
            default: result
            }
        }
        .onAppear {
            height = min(205, max(140, store.data.height ?? 170))
            if Demo.value("-stage") == "live" { stage = 1 }
        }
        .onDisappear { cam.end(); UIApplication.shared.isIdleTimerDisabled = false }
        .sensoryFeedback(.success, trigger: stage) { _, n in n == 2 }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { dismiss() } label: { GlassIcon(name: "xmark", size: 15) }
                .buttonStyle(.plain).accessibilityLabel("Abbrechen")
            Text("Körper-Scan").font(.largeTitle.weight(.bold)).padding(.top, 12)
            VStack(alignment: .leading, spacing: 16) {
                step(1, "Stell das iPhone aufrecht hin, etwa auf Hüfthöhe, Bildschirm zu dir.")
                step(2, "Geh etwa zwei Meter zurück, bis man dich von Kopf bis Fuß sieht.")
                step(3, "Hör auf die Ansagen: erst von vorne, dann von der Seite.")
            }
            .padding(.top, 20)
            Text("Zieh jedes Mal das Gleiche an, am besten etwas Enges. Die App speichert kein Foto, nur deinen Umriss und die Zentimeter.")
                .foregroundStyle(Ink.soft).padding(.top, 22).fixedSize(horizontal: false, vertical: true)
            Spacer()
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Wie groß bist du gerade?").font(.body.weight(.semibold))
                    Text("Das ist der Maßstab.").font(.subheadline).foregroundStyle(Ink.soft)
                }
                Spacer()
                Text("\(Num.de(height, 0)) cm").font(.tall(52)).contentTransition(.numericText()).animation(.snappy(duration: 0.2), value: height)
            }
            RulerSlider(value: (height - 140) / 65, ticks: 65, every: 5, name: "Körpergröße", said: "\(Num.de(height, 0)) Zentimeter") { t in height = (140 + t * 65).rounded() }
                .sensoryFeedback(.selection, trigger: height).padding(.top, 6)
            Button("Los") {
                store.update { $0.height = height; $0.heightDay = store.today }
                cam.height = height
                cam.onDone = { m, spread, a, b in finish(m, spread, a, b) }
                stage = 1
                UIApplication.shared.isIdleTimerDisabled = true
            }
            .buttonStyle(SolidButton()).padding(.top, 18)
        }
        .padding(24)
    }

    private func step(_ n: Int, _ t: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text("\(n)").font(.tall(24)).frame(width: 14, alignment: .leading)
            Text(t).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var live: some View {
        ZStack {
            CameraPreview(session: cam.session).ignoresSafeArea()
            VStack {
                HStack {
                    Button { dismiss() } label: { GlassIcon(name: "xmark", size: 15) }
                        .buttonStyle(.plain).accessibilityLabel("Abbrechen")
                    Spacer()
                    Text(cam.step == .front ? "Von vorne" : "Von der Seite").font(.subheadline.weight(.semibold)).padding(.horizontal, 16).frame(height: 44).glassEffect(.regular, in: .capsule)
                }
                Spacer()
                // Groß, damit du es aus zwei Metern lesen kannst
                if case let .still(n) = cam.hint { Text("\(n)").font(.tall(240)).contentTransition(.numericText(countsDown: true)).animation(.snappy, value: n).shadow(color: .black.opacity(0.5), radius: 12) }
                Text(cam.hint.text).font(.system(size: 34, weight: .bold)).multilineTextAlignment(.center).minimumScaleFactor(0.6)
                    .padding(20).frame(maxWidth: .infinity).glassEffect(.regular.tint(.black.opacity(0.45)), in: .rect(cornerRadius: 28))
                if cam.hint == .denied {
                    Button("Einstellungen öffnen") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(SolidButton()).padding(.top, 12)
                }
            }
            .padding(20)
        }
    }

    private func finish(_ m: BodyMetrics, _ spread: Double, _ a: [Double], _ b: [Double]) {
        let e = BodyEntry(day: store.today, height: height, metrics: m, spread: spread, front: a, side: b)
        store.update { d in d.bodies.removeAll { $0.day == e.day }; d.bodies.append(e) }
        entry = e
        withAnimation(.snappy) { stage = 2 }
        cam.stop()
    }

    private var result: some View {
        let first = store.data.bodiesSorted.first
        return VStack(alignment: .leading, spacing: 0) {
            Text("Fertig").font(.largeTitle.weight(.bold)).padding(.top, 20)
            if let e = entry {
                OutlineView(before: first?.id == e.id ? nil : first, after: e).frame(maxWidth: .infinity, maxHeight: 420).padding(.vertical, 20)
                HStack(alignment: .top, spacing: 24) {
                    if let v = e.metrics.shoulders { Figures(value: Num.de(v, 1), label: "Schultern, cm") }
                    if let v = e.metrics.chest { Figures(value: Num.de(v, 1), label: "Brust, cm") }
                    if let v = e.metrics.arm { Figures(value: Num.de(v, 1), label: "Oberarm, cm") }
                }
                Text("Ein Scan ist etwa auf ein bis zwei Zentimeter genau. Aussagekräftig wird es über mehrere Scans.").font(.footnote).foregroundStyle(Ink.soft).padding(.top, 14).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Button("Fertig") { dismiss() }.buttonStyle(SolidButton())
        }
        .padding(24)
    }
}
