import SwiftUI

struct HomeView: View {
    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    var openTraining: () -> Void

    @State private var camera = false
    @State private var body_ = false
    @State private var settings = false
    @State private var dad = false

    private var today: Day { store.today }
    private var left: Int { max(0, store.data.goalDay - today) }
    private var sunday: Bool { today.weekday == 6 }

    private var faceDone: Bool {
        sunday ? Angle.allCases.allSatisfy { store.data.hasFace(on: today, $0) } : store.data.hasFace(on: today)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("\(today.longName), \(today.dayMonth)").font(.subheadline).foregroundStyle(Ink.soft)
                    Spacer()
                    Button { settings = true } label: {
                        Image(systemName: "slider.horizontal.3").font(.system(size: 19)).frame(width: 44, height: 44, alignment: .trailing).contentShape(.rect)
                    }
                    .accessibilityLabel("Einstellungen")
                }
                hero
                warning
                tasks.padding(.top, 20)
                night.padding(.top, 26)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .modifier(TopEdge())
        .background(.black)
        .fullScreenCover(isPresented: $camera) { FaceCaptureView(angles: sunday ? Angle.allCases.filter { !store.data.hasFace(on: today, $0) }.ifEmpty(Angle.allCases) : [.front]) }
        .fullScreenCover(isPresented: $body_) { BodyCaptureView() }
        .sheet(isPresented: $settings) { SettingsView() }
        .sheet(isPresented: $dad) { DadSheet().presentationDetents([.medium]) }
        .task { await health.refresh(store) }
        .sensoryFeedback(.success, trigger: store.creatineDone) { _, new in new }
        .onAppear { if Demo.value("-open") == "dad" { dad = true }; if Demo.value("-open") == "settings" { settings = true }; if Demo.value("-open") == "face" { camera = true }; if Demo.value("-open") == "body" { body_ = true } }
    }

    // MARK: Zahl und Linie

    private var hero: some View {
        let shape = Ascent.shape(store.data, today: today)
        return ZStack(alignment: .topLeading) {
            AscentLine(shape: shape).frame(height: 196).frame(maxHeight: .infinity, alignment: .bottom)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(left)").font(.tall(136)).tracking(-1).lineLimit(1).padding(.leading, -4).frame(height: 112)
                Text(left == 1 ? "Tag bis zum \(store.data.goalDay.dayMonth)" : "Tage bis zum \(store.data.goalDay.dayMonth)").foregroundStyle(Ink.soft)
            }
        }
        .frame(height: 270)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Noch \(left) Tage bis zum \(store.data.goalDay.dayMonth). \(shape.ticks) Haken gesammelt.")
    }

    // MARK: Heute

    @ViewBuilder private var warning: some View {
        let r = HealthBaseline.reading(store.data, today: today)
        if r.level == .alert || r.level == .watch {
            VStack(alignment: .leading, spacing: 6) {
                Text(r.title).font(.headline)
                Text(r.detail).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(r.level == .alert ? Color.black : Color.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(r.level == .alert ? Color.white : Ink.fill, in: .rect(cornerRadius: 22))
            .padding(.top, 18)
        }
    }

    private var tasks: some View {
        let p = store.plan
        return VStack(spacing: 0) {
            Hairline()
            // Die Papa-Tage sind jede Woche anders, deshalb einmal pro Woche fragen
            if store.data.dadWeek != today.weekStart {
                row("Papa-Tage", "Wann bist du diese Woche dort?", nil) { dad = true }
                Hairline()
            }
            row("Gesicht", sunday ? "Vorne und beide Seiten" : "Foto von vorne", faceDone) { camera = true }
            Hairline()
            if let f = p.focus {
                let list = Planner.exercises(store.data, f, p.place)
                row(f.title, p.done ? "Geschafft" : "\(p.place.label), etwa \(Planner.minutes(list, store.data)) Minuten\(p.kind == .both ? ", auch Fußball" : "")", p.done, openTraining)
            } else {
                row(p.kind == .football ? "Fußball" : "Pause", p.kind == .football ? "Heute kein Krafttraining" : "Heute wachsen die Muskeln", nil, openTraining)
            }
            Hairline()
            if store.data.nextBodyScan(from: today) == today, store.data.height != nil || store.data.bodies.isEmpty {
                row("Körper-Scan", "Alle zwei Wochen, dauert zwei Minuten", false) { body_ = true }
                Hairline()
            }
            row("Kreatin", "\(Num.de(store.data.settings.creatineGrams)) g", store.creatineDone) { store.toggleCreatine() }
            Hairline()
        }
    }

    private func row(_ title: String, _ detail: String, _ done: Bool?, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.body.weight(.semibold))
                    Text(detail).font(.subheadline).foregroundStyle(Ink.soft)
                }
                Spacer()
                if let done { Tick(done: done) }
            }
            .frame(minHeight: 68)
        }
        .buttonStyle(RowButton())
        .accessibilityValue(done.map { $0 ? "Erledigt" : "Offen" } ?? "")
    }

    // MARK: Nacht

    @ViewBuilder private var night: some View {
        let r = HealthBaseline.reading(store.data, today: today)
        let h = store.data.health[today.iso] ?? store.data.health[(today - 1).iso]
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(r.level == .alert || r.level == .watch ? "Letzte Nacht" : r.title).font(.body.weight(.semibold))
                if r.level == .learning { Text(r.detail).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true) }
            }
            if let h, !h.isEmpty {
                HStack(spacing: 34) {
                    if let v = h.sleep { Figures(value: Num.hours(v), label: "Schlaf") }
                    if let v = h.restingHR { Figures(value: Num.de(v, 0), label: "Ruhepuls") }
                    if let v = h.respiration { Figures(value: Num.de(v, 1), label: "Atemzüge") }
                }
            } else {
                Button("Fitbit verbinden") { settings = true }.buttonStyle(SolidButton(quiet: true)).padding(.top, 4)
            }
        }
    }
}

extension Array {
    func ifEmpty(_ other: [Element]) -> [Element] { isEmpty ? other : self }
}

/// Jeder Haken hebt die Linie. Die dünne Linie zeigt, wo du mit allen Haken wärst.
struct AscentLine: View {
    var shape: Ascent.Shape

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let at = { (x: Double, y: Double) in CGPoint(x: w * x, y: h - 8 - (h - 24) * y) }
            Path { p in p.move(to: at(0, 0)); p.addLine(to: at(1, 1)) }.stroke(Color.white.opacity(0.26), lineWidth: 1.5)
            Circle().strokeBorder(Color.white.opacity(0.55), lineWidth: 1.5).background(Circle().fill(.black)).frame(width: 9, height: 9).position(at(1, 1))
            let last = shape.done.last ?? (x: 0, y: 0)
            Rise(points: shape.done.dropLast().map { at($0.x, $0.y) }, tip: at(last.x, last.y))
                .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                .animation(.spring(duration: 0.6, bounce: 0.3), value: shape)
            Circle().fill(Ink.gain).frame(width: 12, height: 12).position(at(last.x, last.y)).animation(.spring(duration: 0.6, bounce: 0.3), value: shape)
        }
    }

    private struct Rise: SwiftUI.Shape {
        var points: [CGPoint]
        var tip: CGPoint
        var animatableData: AnimatablePair<CGFloat, CGFloat> {
            get { AnimatablePair(tip.x, tip.y) }
            set { tip = CGPoint(x: newValue.first, y: newValue.second) }
        }
        func path(in rect: CGRect) -> Path { Path { $0.addLines(points + [tip]) } }
    }
}
