import SwiftUI
import UIKit

/// Der Weg zum Mod Cut, steht in Journey. Wer zur Seite wischt, geht durch die Zeit.
struct ModCutCard: View {
    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.dynamicTypeSize) private var type
    /// Gezeigte Stelle zwischen letztem Schnitt und Ziel, 0…1
    @State private var at = 0.0
    /// Einmal gewachsen, seit Journey offen ist
    @State private var grown = false
    /// Wo der Finger aufgesetzt hat und welche Stelle da zu sehen war
    @State private var hold: (x: Double, at: Double)?
    @State private var width = 345.0
    @State private var card = false
    @State private var asking = false
    @State private var visits = 0

    var body: some View {
        let p = ModCut(store.data.settings, today: store.today), now = p.share(p.today)
        VStack(alignment: .leading, spacing: 0) {
            GrowingHead(t: at, plan: p, step: { step($0, p) }, reset: { at = now })
                .contentShape(.rect)
                .gesture(SidePan(changed: { q in if p.phase != .cut { pull(Double(q.x)) } }, ended: { hold = nil; glide(to: now, 0.8) }))
                .onGeometryChange(for: Double.self) { Double($0.size.width) } action: { width = max(1, $0) }
                .onScrollVisibilityChange(threshold: 0.4) { v in
                    guard v, !grown else { return }
                    grown = true
                    glide(to: now, 1.9)
                }
            if p.phase == .ready { show(p).padding(.top, 20) }
            if p.phase != .cut { stages(p).padding(.top, 14) }
            if p.phase != .ready { show(p).padding(.top, 18) }
            Button("Ich war beim Friseur") { asking = true }
                .font(.subheadline.weight(.semibold)).foregroundStyle(Ink.soft).frame(maxWidth: .infinity, minHeight: 48).buttonStyle(RowButton())
                .padding(.top, 4)
        }
        .onChange(of: now) { _, n in if grown { glide(to: n, 1.1) } }
        .sensoryFeedback(.impact(weight: .medium), trigger: p.passed(p.day(at))) { _, _ in hold != nil }
        .sensoryFeedback(.success, trigger: visits)
        .fullScreenCover(isPresented: $card) { BarberCard() }
        .confirmationDialog("Was gemacht wurde", isPresented: $asking, titleVisibility: .visible) {
            if p.phase == .cut {
                Button("Nachgeschnitten") { visit(.mod) }
            } else {
                if p.close { Button("Mod Cut geschnitten") { visit(.mod) } }
                Button("Nur Nacken und Konturen") { visit(.tidy) }
            }
            Button("Alles kürzer") { visit(.shorter) }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Bei „Alles kürzer“ fängt der Weg heute neu an.")
        }
        .onAppear { if Demo.value("-open") == "friseur" { card = true } }
    }

    // MARK: Durch die Zeit

    /// Die Stelle folgt dem Finger, springt aber beim Aufsetzen nicht zu ihm hin
    private func pull(_ x: Double) {
        guard let h = hold else { hold = (x, at); return }
        at = min(1, max(0, h.at + (x - h.x) / width))
    }

    private func glide(to t: Double, _ time: Double) {
        if calm { at = t } else { withAnimation(.smooth(duration: time)) { at = t } }
    }

    /// Mit VoiceOver geht es wochenweise
    private func step(_ days: Int, _ p: ModCut) {
        guard p.phase != .cut else { return }
        at = p.share(p.day(at) + days)
    }

    // MARK: Etappen

    private func stages(_ p: ModCut) -> some View {
        let list = p.stages, next = p.next
        return VStack(spacing: 0) {
            ForEach(list) { s in
                if s.yours {
                    Button { tick(s.kind) } label: { row(s, on: s == next, p) }.buttonStyle(RowButton()).sensoryFeedback(.success, trigger: s.done) { _, n in n }
                } else {
                    row(s, on: s == next, p)
                }
                if s != list.last { Hairline(inset: type.isAccessibilitySize ? 0 : 38) }
            }
        }
    }

    /// Bei sehr großer Schrift steht das Datum unter dem Namen
    private var line: AnyLayout {
        type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 12))
    }

    private func row(_ s: ModCut.Stage, on: Bool, _ p: ModCut) -> some View {
        let due = !s.done && s.day <= p.today, when = due ? "jetzt" : s.when.dayMonth
        return HStack(spacing: 14) {
            StageMark(done: s.done, on: on)
            line {
                Text(s.title).font(on ? .body.weight(.semibold) : .body).foregroundStyle(on ? .white : Ink.soft).multilineTextAlignment(.leading)
                if !type.isAccessibilitySize { Spacer(minLength: 0) }
                Text(when).font(.subheadline.weight(on ? .semibold : .regular)).monospacedDigit().foregroundStyle(on ? .white : Ink.soft).lineLimit(1)
            }
            .fixedSize(horizontal: false, vertical: true)
            if type.isAccessibilitySize { Spacer(minLength: 0) }
        }
        .frame(minHeight: 52)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(s.title)
        .accessibilityValue(s.done ? "erledigt" : due ? "jetzt dran" : "am \(when)")
        .accessibilityAddTraits(s.yours ? .isButton : [])
    }

    private func tick(_ k: ModCut.Stage.Kind) {
        let day = store.today
        withAnimation(.snappy) {
            store.update { d in
                if k == .neck { d.settings.neckCut = ModCut(d.settings, today: day).neck == nil ? day : nil }
                if k == .book { d.settings.cutBooked = ModCut(d.settings, today: day).booked == nil ? day : nil }
            }
        }
    }

    // MARK: Beim Friseur

    /// Ist die Länge erreicht, ist die Karte das Wichtigste
    private func show(_ p: ModCut) -> some View {
        Button("Karte für den Friseur") { card = true }.buttonStyle(SolidButton(quiet: p.phase != .ready))
    }

    private func visit(_ v: ModCut.Visit) {
        let day = store.today
        withAnimation(.snappy) { store.update { ModCut.visit(v, &$0.settings, today: day) } }
        visits += 1
    }
}

/// Haken oder Ring vor einer Etappe
private struct StageMark: View {
    var done: Bool
    var on: Bool
    var body: some View {
        ZStack {
            Circle().strokeBorder(Color.white.opacity(done ? 0 : on ? 0.9 : 0.34), lineWidth: 1.6)
            Circle().fill(.white).scaleEffect(done ? 1 : 0.2).opacity(done ? 1 : 0)
            Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(.black).opacity(done ? 1 : 0)
        }
        .frame(width: 24, height: 24)
        .animation(.spring(duration: 0.35, bounce: 0.4), value: done)
        .accessibilityHidden(true)
    }
}

/// Überschrift, Kopf, Maßband und Satz. Alles hängt an derselben Stelle in der Zeit und läuft gemeinsam mit.
private struct GrowingHead: View, Animatable {
    var t: Double
    var plan: ModCut
    /// Für VoiceOver: so viele Tage weiter oder zurück, und wieder auf heute
    var step: (Int) -> Void
    var reset: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var animatableData: Double {
        get { t }
        set { t = newValue }
    }

    /// Der gezeigte Tag. Steht alles auf heute, ist es genau heute, auch nach dem Ziel.
    private var day: Day { abs(t - plan.share(plan.today)) < 1e-6 ? plan.today : plan.day(t) }

    var body: some View {
        let day = day
        VStack(alignment: .leading, spacing: 0) {
            head {
                Section_(title: "Mod Cut")
                count(day)
            }
            VStack(alignment: .leading, spacing: 0) {
                HairHead(t: plan.phase == .cut ? 1 : t, grow: plan.grow, warm: plan.phase != .cut, aim: plan.phase != .cut).padding(.top, 4)
                if plan.phase != .cut { tape(day).padding(.top, 2) }
                words(day).padding(.top, 14)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Deine Haare \(day == plan.today ? "heute" : "am \(day.dayMonth)")")
            .accessibilityValue(plan.words(on: day))
            .accessibilityAdjustableAction { d in step(d == .increment ? 7 : -7) }
            .accessibilityAction(named: "Zurück auf heute", reset)
        }
    }

    // MARK: Zahl

    /// Bei sehr großer Schrift steht die Zahl unter der Überschrift
    private var head: AnyLayout {
        type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
    }

    @ViewBuilder private func count(_ day: Day) -> some View {
        let left = max(0, plan.goal - day)
        if plan.phase == .cut {
            Text("Fertig").font(.title3.weight(.semibold)).fixedSize()
        } else if plan.phase == .ready, day == plan.today {
            Text("Lang genug").font(.title3.weight(.semibold)).fixedSize()
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(left)").font(.tall(44))
                Text(left == 1 ? "Tag" : "Tage").font(.subheadline).foregroundStyle(Ink.soft)
            }
            .lineLimit(1).fixedSize()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(left == 1 ? "Noch 1 Tag" : "Noch \(left) Tage")
        }
    }

    // MARK: Maßband

    /// Ein Strich je Tag, jede Woche ein langer. Darunter ein Punkt je Etappe.
    private func tape(_ day: Day) -> some View {
        let per = max(1, Int((Double(plan.span) / 84).rounded(.up)))
        return VStack(spacing: 6) {
            Above(t: t) {
                Text(day == plan.today ? "Heute" : day.dayMonth).font(.footnote.weight(.semibold)).monospacedDigit().lineLimit(1)
            }
            Ruler(value: t, ticks: max(1, plan.span / per), every: 7)
            Canvas { c, size in
                for s in plan.stages {
                    let x = 2 + (Double(size.width) - 4) * plan.share(s.day), past = s.day <= day
                    c.fill(Path(ellipseIn: CGRect(x: x - 2, y: 0, width: 4, height: 4)), with: .color(.white.opacity(past ? 1 : 0.4)))
                }
            }
            .frame(height: 4)
            HStack {
                Text(plan.last.dayMonth)
                Spacer(minLength: 8)
                Text(plan.goal.dayMonth)
            }
            .font(.footnote).monospacedDigit().foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.7)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    // MARK: Satz

    private func words(_ day: Day) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topLeading) {
                // Hält den Platz, damit beim Wischen nichts springt
                Text(plan.words).hidden()
                Text(plan.words(on: day))
            }
            .font(.subheadline).foregroundStyle(Ink.soft)
            if plan.guessed, plan.phase != .cut {
                Text("Dein eingestelltes Ziel lag vor dem letzten Schnitt. Dieses hier ist geschätzt.").font(.footnote).foregroundStyle(Ink.faint)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Hält eine Schrift über dem Zeiger, ohne dass sie am Rand übersteht
private struct Above: Layout {
    var t: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let s = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        return CGSize(width: proposal.width ?? s.width, height: s.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let v = subviews.first else { return }
        let w = Double(v.sizeThatFits(.unspecified).width), all = Double(bounds.width)
        let x = min(max(0, all - w), max(0, all * t - w / 2))
        v.place(at: CGPoint(x: Double(bounds.minX) + x, y: Double(bounds.minY)), proposal: .unspecified)
    }
}

// MARK: Zeichnung

/// Der gezeichnete Kopf mit den Haaren. Was seit dem letzten Schnitt gewachsen ist, fängt das Licht.
struct HairHead: View {
    /// 0 frisch geschnitten, 1 am Ziel
    var t: Double
    /// So viele Zentimeter wachsen dazwischen
    var grow = ModCut.need
    /// Was gewachsen ist, leuchtet
    var warm = true
    /// Gestrichelter Umriss des fertigen Schnitts
    var aim = true

    /// Seitenverhältnis und wie viele Zentimeter in die Breite passen
    static let wide = 345.0, high = 330.0
    private static let across = 30.26
    private static let inks: [Color] = (0..<(HairView.grays + 1) * (HairView.warms + 1)).map { let c = HairView.color($0); return Color(red: c.r, green: c.g, blue: c.b) }
    /// Dunkles Haar zwischen den Strähnen
    private static let deep = Color(white: 0.07)

    var body: some View {
        Canvas { c, size in draw(c, size) }
            .aspectRatio(CGFloat(Self.wide / Self.high), contentMode: .fit)
            .accessibilityHidden(true)
    }

    /// Von Zentimetern auf den Bildschirm
    private struct Scale {
        var k: Double, x: Double, y: Double
        init(_ size: CGSize) {
            k = Double(size.width) / HairHead.across
            x = 14.04 * k
            y = 16.67 * k
        }
        func at(_ p: Pt) -> CGPoint { CGPoint(x: x + p.x * k, y: y + p.y * k) }
        func path(_ p: ArraySlice<Pt>, closed: Bool, to out: inout Path) {
            guard let first = p.first else { return }
            out.move(to: at(first))
            for q in p.dropFirst() { out.addLine(to: at(q)) }
            if closed { out.closeSubpath() }
        }
        func path(_ s: Shapes, closed: Bool = true) -> Path {
            var out = Path(), from = 0
            for e in s.ends { path(s.points[from..<e], closed: closed, to: &out); from = e }
            return out
        }
        func path(_ p: [Pt], closed: Bool = true) -> Path { var out = Path(); path(p[...], closed: closed, to: &out); return out }
    }

    private func draw(_ c: GraphicsContext, _ size: CGSize) {
        let f = Scale(size), t = min(1, max(0, t)), unit = f.k / 11.4
        if aim { c.stroke(f.path(Head.goal, closed: false), with: .color(.white.opacity(0.4)), style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [3, 4])) }
        let still = (1 - t) * grow
        for l in Head.profile where l.under != .ear { line(l, c, f, still) }

        let p = HairView.side.paint(t, grow: grow, warm: warm)
        // Dunkle, weiche Masse. Sie deckt Stirn und Ohr ab, wo Haare darüber liegen.
        var soft = c
        soft.addFilter(.blur(radius: 3.5 * unit))
        soft.stroke(f.path(p.mass, closed: false), with: .color(Self.deep), style: StrokeStyle(lineWidth: 0.95 * f.k, lineCap: .round, lineJoin: .round))
        // Das Ohr liegt vor der Masse. Verdecken dürfen es nur echte Strähnen.
        for l in Head.profile where l.under == .ear { line(l, c, f, still) }
        for floor in p.floors {
            c.fill(f.path(floor.gap), with: .color(Self.deep))
            for (i, s) in floor.inks.enumerated() where !s.ends.isEmpty { c.fill(f.path(s), with: .color(Self.inks[i])) }
        }
        if !p.glow.ends.isEmpty {
            var light = c
            light.addFilter(.blur(radius: 5 * unit))
            light.blendMode = .plusLighter
            light.fill(f.path(p.glow), with: .color(Ink.glow.opacity(0.42)))
        }
        // Der Hals läuft nach unten aus
        let foot = 40 * unit, low = Double(size.height)
        let out = Gradient(colors: [.black.opacity(0), .black])
        c.fill(Path(CGRect(x: 0, y: low - foot, width: Double(size.width), height: foot + 1)), with: .linearGradient(out, startPoint: CGPoint(x: 0, y: low - foot), endPoint: CGPoint(x: 0, y: low)))
    }

    /// Eine Linie im Gesicht. still: so viele Zentimeter fehlen noch. Je kürzer das Haar, desto höher beginnen Stirn, Nacken und Ohr.
    private func line(_ l: Head.Line, _ c: GraphicsContext, _ f: Scale, _ still: Double) {
        let color = Color(white: l.tone), top: Double
        switch l.under {
        case .nothing:
            c.fill(f.path(l.shape), with: .color(color))
            return
        case .fringe: top = -5.8 - 1.04 * still
        case .nape: top = 5.7 - 0.91 * still
        case .ear: top = -1.7 - 0.9 * still
        }
        let fade = Gradient(colors: [color.opacity(0), color])
        c.fill(f.path(l.shape), with: .linearGradient(fade, startPoint: f.at(Pt(x: 0, y: top)), endPoint: f.at(Pt(x: 0, y: top + 0.9))))
    }
}

// MARK: Karte für den Friseur

/// Zum Hinzeigen: der fertige Schnitt und das Wichtigste in großer Schrift
struct BarberCard: View {
    @Environment(\.dismiss) private var dismiss

    private static let lines = [
        ("Oben", "Etwa 7 cm, leicht durchgestuft"),
        ("Pony", "Nach vorn, bis an die Augenbrauen"),
        ("Seiten", "Etwa 4 cm, bis über das Ohr"),
        ("Koteletten", "Lang lassen"),
        ("Nacken", "Länger, weich auslaufend"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HairHead(t: 1, warm: false, aim: false).padding(.horizontal, 22).padding(.bottom, 4)
                ForEach(Self.lines, id: \.0) { name, text in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(name).font(.subheadline).foregroundStyle(Ink.soft)
                        Text(text).font(.title2.weight(.semibold))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
                    .accessibilityElement(children: .combine)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bitte nur mit der Schere").font(.title2.weight(.semibold))
                    Text("Kein Übergang mit der Maschine").font(.title3)
                }
                .foregroundStyle(.black)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.vertical, 16)
                .background(.white, in: .rect(cornerRadius: 26))
                .padding(.top, 12)
                .accessibilityElement(children: .combine)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Text("Mod Cut").font(.largeTitle.weight(.bold)).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 12)
                Button { dismiss() } label: { GlassIcon(name: "xmark") }.buttonStyle(.plain).accessibilityLabel("Schließen")
            }
            .padding(.horizontal, 24).padding(.vertical, 8)
            .background(.black)
        }
        .background(.black)
        .preferredColorScheme(.dark)
        // Beim Zeigen soll das iPhone nicht dunkel werden
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}
