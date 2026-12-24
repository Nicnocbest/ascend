import SwiftUI

/// Geführtes Gesichtsfoto. Nimmt die Blickwinkel nacheinander auf.
struct FaceCaptureView: View {
    var angles: [Angle]
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var cam = FaceCamera()
    @State private var step = 0
    @State private var flash = false
    @State private var problem: String?
    @State private var saved: [FaceEntry] = []
    @State private var finished = false
    /// Zugemacht, während noch ein Foto ausgewertet wird
    @State private var left = false

    private var angle: Angle { angles.isEmpty ? .front : angles[min(step, angles.count - 1)] }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if finished { result.transition(.opacity) } else { live.transition(.opacity) }
        }
        .task { await open() }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { left = true; cam.end(); UIApplication.shared.isIdleTimerDisabled = false }
        .sensoryFeedback(.impact(weight: .heavy), trigger: saved.count) { a, b in b > a }
        .statusBarHidden()
    }

    private func open() async {
        cam.angle = angle
        cam.onPhoto = { s in Task { await take(s) } }
        await cam.begin()
    }

    /// Neue Aufnahme, das Foto von eben wird dabei ersetzt
    private func again() {
        cam.end()
        cam = FaceCamera()
        step = 0
        saved = []
        withAnimation(.snappy) { finished = false }
        Task { await open() }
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
            if Demo.isOn, let i = Demo.portrait("demo-40") { Image(uiImage: i).resizable().scaledToFit().offset(y: -40) }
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
        GeometryReader { g in
            let w = g.size.width * (angle == .front ? 0.66 : 0.74), h = w * 1.36
            let oval = CGRect(x: (g.size.width - w) / 2, y: g.size.height * 0.44 - h / 2, width: w, height: h)
            // Außen abdunkeln, damit klar ist, wo das Gesicht hingehört
            Path { p in p.addRect(CGRect(origin: .zero, size: g.size).insetBy(dx: -200, dy: -200)); p.addEllipse(in: oval) }
                .fill(.black.opacity(0.5), style: FillStyle(eoFill: true))
            Ellipse().path(in: oval).stroke(.white.opacity(cam.hint.stuck ? 0.25 : good ? 0.35 : 0.8), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: good ? [] : [7, 8]))
            Ring(rect: oval, amount: cam.hold).stroke(Ink.gain, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .shadow(color: Ink.glow.opacity(0.9), radius: 10).animation(.linear(duration: 0.1), value: cam.hold)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
        cam.pause(true)
        blink()
        let a = angle
        do {
            let r = try await FaceAnalyzer.process(shot.image, hair: shot.hair, angle: a, lens: shot.lens, zoom: cam.zoom)
            guard !left else { return }
            let f = try PhotoVault.save(r.aligned)
            let entry = FaceEntry(day: store.today, angle: a, guided: true, file: f, metrics: r.metrics)
            store.add(entry)
            saved.append(entry)
            if step + 1 < angles.count {
                step += 1
                cam.angle = angle
                try? await Task.sleep(for: .milliseconds(900))
                cam.pause(false)
            } else {
                cam.end()
                withAnimation(.snappy) { finished = true }
            }
        } catch {
            guard !left else { return }
            problem = error is FaceAnalyzer.Failure
                ? "Dein Gesicht war nicht richtig zu erkennen. Halt das iPhone gerade vor dich, dann klappt es."
                : "Das Foto ließ sich nicht speichern. Ist auf dem iPhone noch Platz?"
            try? await Task.sleep(for: .seconds(2.5))
            problem = nil
            cam.angle = a
            cam.pause(false)
        }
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
        let front = store.data.faces(.front)
        let first = front.first(where: \.guided)
        let list = first.map { f in FaceTrend.Kind.allCases.compactMap { FaceTrend.change($0, from: f, faces: front) } } ?? []
        return VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            if let s = saved.first(where: { $0.angle == .front }) ?? saved.last {
                Photo(file: s.file).aspectRatio(512 / 680, contentMode: .fit).clipShape(.rect(cornerRadius: 28)).frame(maxWidth: .infinity, maxHeight: 440)
            }
            Text("Gespeichert").font(.title.weight(.bold)).padding(.top, 24)
            if front.filter(\.guided).count < 3 || list.isEmpty {
                Text("Nach ein paar Tagen siehst du hier, was sich verändert.").foregroundStyle(Ink.soft).padding(.top, 4)
            } else {
                HStack(spacing: 34) {
                    ForEach(list, id: \.kind) { c in Figures(value: c.text, label: c.kind.title, size: 38, color: c.sure && c.value > 0 ? Ink.gain : .white) }
                }
                .padding(.top, 16)
            }
            Spacer(minLength: 20)
            HStack(spacing: 12) {
                Button("Nochmal", action: again).buttonStyle(SolidButton(quiet: true))
                Button("Fertig") { dismiss() }.buttonStyle(SolidButton())
            }
        }
        .padding(24)
    }
}

/// Oval, das sich oben beginnend füllt
private struct Ring: Shape {
    var rect: CGRect
    var amount: Double
    var animatableData: Double { get { amount } set { amount = newValue } }
    func path(in _: CGRect) -> Path {
        Path { p in
            let n = max(1, Int(120 * amount))
            guard amount > 0.01 else { return }
            for i in 0...n {
                let a = -Double.pi / 2 + 2 * .pi * amount * Double(i) / Double(n)
                let q = CGPoint(x: rect.midX + rect.width / 2 * cos(a), y: rect.midY + rect.height / 2 * sin(a))
                if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
            }
        }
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
            case 1: live
            default: result
            }
        }
        .onAppear { height = min(205, max(140, store.data.height ?? 170)); if Demo.value("-stage") == "live" { stage = 1; Task { await cam.begin() } } }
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
                Task { await cam.begin() }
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
