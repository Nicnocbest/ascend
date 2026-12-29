import SwiftUI
import UIKit

/// Der Weg zum Haarziel, steht in Journey. Wer zur Seite wischt, geht durch die Zeit.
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
    @State private var wash = false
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
            Button("Routine für Waschtage") { wash = true }.buttonStyle(SolidButton(quiet: true)).padding(.top, 18)
            if p.phase != .ready { show(p).padding(.top, 10) }
            Button("Ich war beim Friseur") { asking = true }
                .font(.subheadline.weight(.semibold)).foregroundStyle(Ink.soft).frame(maxWidth: .infinity, minHeight: 48).buttonStyle(RowButton())
                .padding(.top, 4)
        }
        .onChange(of: now) { _, n in if grown { glide(to: n, 1.1) } }
        .sensoryFeedback(.impact(weight: .medium), trigger: p.passed(p.day(at))) { _, _ in hold != nil }
        .sensoryFeedback(.success, trigger: visits)
        .fullScreenCover(isPresented: $card) { BarberCard() }
        .fullScreenCover(isPresented: $wash) { WashDayCard() }
        .confirmationDialog("Was gemacht wurde", isPresented: $asking, titleVisibility: .visible) {
            if p.phase == .cut {
                Button("Alles nachgeschnitten") { visit(.mod) }
                Button("Nur der Nacken") { visit(.tidy) }
            } else {
                if p.close { Button("Der ganze Schnitt") { visit(.mod) } }
                if p.opens { Button("Pony, Stufen und Nacken") { visit(.front) } }
                Button("Nur Nacken und Pony") { visit(.tidy) }
            }
            Button("Alles kürzer") { visit(.shorter) }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Bei „Alles kürzer“ fängt der Weg heute neu an.")
        }
        .onAppear {
            switch Demo.value("-open") {
            case "friseur": card = true
            case "waschtag": wash = true
            case "geschnitten": asking = true
            default: break
            }
        }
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

    // MARK: Zeitleiste

    private func stages(_ p: ModCut) -> some View {
        let list = p.stages
        return VStack(spacing: 0) {
            ForEach(list) { s in
                let i = list.firstIndex(of: s) ?? 0
                // Die Linie ist bis heute hell
                let mark = StageMark(done: s.done, on: !s.done && s.day <= p.today, above: i == 0 ? nil : s.day <= p.today, below: i + 1 < list.count ? list[i + 1].day <= p.today : nil)
                if s.yours {
                    Button { tick(s) } label: { row(s, mark, p) }.buttonStyle(RowButton()).sensoryFeedback(.success, trigger: s.done) { _, n in n }
                } else {
                    row(s, mark, p)
                }
            }
        }
    }

    /// Bei sehr großer Schrift steht das Datum unter dem Namen
    private var line: AnyLayout {
        type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 12))
    }

    private func row(_ s: ModCut.Stage, _ mark: StageMark, _ p: ModCut) -> some View {
        let due = !s.done && s.day <= p.today, on = due, when = due ? "jetzt" : s.label
        return HStack(spacing: 14) {
            mark
            line {
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.title).font(on ? .body.weight(.semibold) : .body).foregroundStyle(on ? .white : Ink.soft)
                    // Was erledigt ist, braucht nur noch seinen Namen
                    if let note = s.note, !s.done { Text(note).font(.subheadline).foregroundStyle(Ink.soft) }
                }
                .multilineTextAlignment(.leading)
                .padding(.vertical, 9)
                if !type.isAccessibilitySize { Spacer(minLength: 0) }
                Text(when).font(.subheadline.weight(on ? .semibold : .regular)).monospacedDigit().foregroundStyle(on ? .white : Ink.soft).lineLimit(1)
            }
            .fixedSize(horizontal: false, vertical: true)
            if type.isAccessibilitySize { Spacer(minLength: 0) }
        }
        .frame(minHeight: 52)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([s.title, s.note].compactMap(\.self).joined(separator: ", "))
        .accessibilityValue(s.done ? "erledigt" : due ? "jetzt dran" : when)
        .accessibilityAddTraits(s.yours ? .isButton : [])
    }

    private func tick(_ s: ModCut.Stage) {
        let day = store.today
        withAnimation(.snappy) {
            store.hair { d in
                switch s.kind {
                case .front: if s.done { ModCut.unfronted(&d) } else { ModCut.visit(.front, &d, today: day) }
                case .neck: if s.done { ModCut.untrimmed(&d, today: day) } else { ModCut.trimmed(&d, on: day) }
                case .ears: d.earsChecked = s.done ? nil : day
                case .sides, .cut: break
                }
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
        withAnimation(.snappy) { store.hair { ModCut.visit(v, &$0, today: day) } }
        visits += 1
    }
}

/// Haken oder Ring auf der Zeitleiste. above und below: ob die Linie dort schon hinter dir liegt, nil heißt: keine Linie.
private struct StageMark: View {
    var done: Bool
    var on: Bool
    var above: Bool?
    var below: Bool?

    private func way(_ passed: Bool?) -> some View {
        Rectangle().fill(.white.opacity(passed.map { $0 ? 0.9 : 0.2 } ?? 0)).frame(width: 1.6).frame(maxHeight: .infinity)
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                way(above)
                Color.clear.frame(width: 24, height: 24)
                way(below)
            }
            Circle().strokeBorder(Color.white.opacity(done ? 0 : on ? 0.9 : 0.34), lineWidth: 1.6)
            Circle().fill(.white).scaleEffect(done ? 1 : 0.2).opacity(done ? 1 : 0)
            Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(.black).frame(width: 24, height: 24).opacity(done ? 1 : 0)
        }
        .frame(width: 24)
        .frame(minHeight: 24, maxHeight: .infinity)
        .animation(.spring(duration: 0.35, bounce: 0.4), value: done)
        .accessibilityHidden(true)
    }
}

/// Überschrift, Beschreibung, Kopf, Maßband und Satz. Alles hängt an derselben Stelle in der Zeit und läuft gemeinsam mit.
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
                Section_(title: ModCut.lines).lineLimit(type.isAccessibilitySize ? 4 : 2).minimumScaleFactor(0.75).accessibilityLabel(ModCut.name)
                count(day)
            }
            GoalLook().padding(.top, 14).padding(.bottom, 8)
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
        type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: 12))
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
    /// Gestrichelte Linie, bis zu der die Seiten wachsen sollen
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
        // Bis hier sollen die Seiten reichen. Je näher sie kommen, desto blasser.
        if aim, t < 1 { c.stroke(f.path(Hair.mark, closed: false), with: .color(.white.opacity(0.55 * (1 - t))), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [3, 4])) }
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

    /// Eine Linie im Gesicht. still: so viele Zentimeter fehlen noch. Je kürzer die Seiten, desto mehr ist vom Ohr zu sehen.
    private func line(_ l: Head.Line, _ c: GraphicsContext, _ f: Scale, _ still: Double) {
        let color = Color(white: l.tone), top: Double
        switch l.under {
        case .nothing:
            c.fill(f.path(l.shape), with: .color(color))
            return
        case .fringe: top = -7.2
        case .nape: top = 3.0
        case .ear: top = -3.2 - 0.3 * still
        }
        let fade = Gradient(colors: [color.opacity(0), color])
        c.fill(f.path(l.shape), with: .linearGradient(fade, startPoint: f.at(Pt(x: 0, y: top)), endPoint: f.at(Pt(x: 0, y: top + 0.9))))
    }
}

// MARK: Karten

/// Eine Seite zum Hinzeigen oder Danebenlegen: großer Name, Kreuz, und das iPhone wird dabei nicht dunkel
private struct BigCard<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack(alignment: .top) {
                Text(title).font(.title.weight(.bold)).lineLimit(type.isAccessibilitySize ? 3 : 2).minimumScaleFactor(0.6).padding(.top, 4)
                    .accessibilityLabel(title.replacing("\n", with: " ")).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 12)
                Button { dismiss() } label: { GlassIcon(name: "xmark") }.buttonStyle(.plain).accessibilityLabel("Schließen")
            }
            .padding(.horizontal, 24).padding(.vertical, 8)
            .background(.black)
        }
        .background(.black)
        .preferredColorScheme(.dark)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}

/// Karte für den Friseur. Wachsen die Seiten noch, steht da nur, was heute dran ist. Zum Schluss die ganze Beschreibung.
struct BarberCard: View {
    @Environment(AppStore.self) private var store
    @State private var pictures = Pictures.shared

    var body: some View {
        let p = ModCut(store.data.settings, today: store.today)
        if p.phase == .growing, !p.close {
            BigCard(title: "Heute beim Friseur") {
                list(p.job)
                box(ModCut.hands.what, ModCut.hands.why)
                Text("So soll es \(ModCut.when(p.goal)) aussehen").font(.subheadline).foregroundStyle(Ink.soft).padding(.top, 26).padding(.bottom, 10)
                picture
            }
        } else {
            BigCard(title: ModCut.lines) {
                picture.padding(.top, 4).padding(.bottom, 14)
                list(ModCut.look)
                box(ModCut.never)
            }
        }
    }

    @ViewBuilder private var picture: some View {
        if let i = pictures.own(Pictures.goal) {
            Image(uiImage: i).resizable().scaledToFit().clipShape(.rect(cornerRadius: 24)).frame(maxWidth: .infinity, maxHeight: 340).accessibilityLabel("Vorlage")
        } else {
            HairHead(t: 1, warm: false, aim: false).padding(.horizontal, 22)
        }
    }

    private func list(_ l: [(String, String)]) -> some View {
        ForEach(l, id: \.0) { name, text in
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.subheadline).foregroundStyle(Ink.soft)
                Text(ModCut.plain(text)).font(.title3.weight(.semibold))
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
            .accessibilityElement(children: .combine)
        }
    }

    /// Was nicht passieren darf, weiß unterlegt
    private func box(_ what: String, _ why: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(what).font(.title2.weight(.semibold))
            if let why { Text(why).font(.body) }
        }
        .foregroundStyle(.black)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20).padding(.vertical, 18)
        .background(.white, in: .rect(cornerRadius: 26))
        .padding(.top, 12)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Vorlage

/// Links die Vorlage, rechts, wie der Schnitt werden soll. Das Bild liegt nur auf diesem iPhone.
private struct GoalLook: View {
    @Environment(\.dynamicTypeSize) private var type
    @State private var pictures = Pictures.shared
    @State private var open = false

    private var line: AnyLayout {
        type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
    }

    var body: some View {
        line {
            if let i = pictures.own(Pictures.goal) {
                Button { open = true } label: {
                    // Die Fläche gibt die Größe vor, das Bild füllt sie nur
                    Color.clear.overlay { Image(uiImage: i).resizable().scaledToFill() }.clipShape(.rect(cornerRadius: 22)).contentShape(.rect(cornerRadius: 22))
                }
                .buttonStyle(RowButton())
                .modifier(Tile())
                .accessibilityLabel("Vorlage ansehen")
            } else {
                PictureMenu(key: Pictures.goal, lift: false, name: "Vorlage") { empty }.modifier(Tile())
            }
            VStack(alignment: .leading, spacing: 9) {
                ForEach(ModCut.look, id: \.0) { name, text in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(name).font(.footnote).foregroundStyle(Ink.soft)
                        Text(text).font(.footnote.weight(.medium))
                    }
                    .accessibilityElement(children: .combine)
                }
                Text(ModCut.never).font(.footnote.weight(.bold))
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fullScreenCover(isPresented: $open) { GoalPicture() }
        .onAppear { if Demo.value("-open") == "vorlage" { open = true } }
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Image(systemName: "photo.badge.plus").font(.system(size: 26, weight: .medium))
            Text("Vorlage wählen").font(.subheadline.weight(.semibold))
            Text("Bleibt nur auf deinem iPhone").font(.caption).foregroundStyle(Ink.soft)
        }
        .multilineTextAlignment(.center)
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Ink.fill, in: .rect(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.3), style: StrokeStyle(lineWidth: 1.2, dash: [5, 5])) }
    }

    /// So hoch wie die Beschreibung daneben
    private struct Tile: ViewModifier {
        @Environment(\.dynamicTypeSize) private var type
        func body(content: Content) -> some View {
            if type.isAccessibilitySize { content.frame(maxWidth: .infinity).frame(height: 300) } else { content.frame(width: 148).frame(minHeight: 232, maxHeight: .infinity) }
        }
    }
}

/// Die Vorlage ganz groß, hier lässt sie sich auch austauschen
private struct GoalPicture: View {
    @Environment(\.dismiss) private var dismiss
    @State private var pictures = Pictures.shared

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let i = pictures.own(Pictures.goal) { Image(uiImage: i).resizable().scaledToFit().accessibilityLabel("Vorlage") }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Spacer()
                Button { dismiss() } label: { GlassIcon(name: "xmark") }.buttonStyle(.plain).accessibilityLabel("Schließen")
            }
            .padding(.horizontal, 24).padding(.vertical, 8)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PictureMenu(key: Pictures.goal, lift: false, name: "Vorlage") {
                Text("Bild ändern").font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 56).modifier(Pill()).contentShape(.capsule)
            }
            .padding(.horizontal, 24).padding(.vertical, 10)
        }
        .preferredColorScheme(.dark)
        .onChange(of: pictures.version) { if pictures.own(Pictures.goal) == nil { dismiss() } }
    }
}

// MARK: Waschtag

/// Die Routine an Waschtagen zum Abhaken, zu jedem Schritt das Bild von dem, was du brauchst
struct WashDayCard: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    private var line: AnyLayout {
        type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 14))
    }

    var body: some View {
        let ticked = store.data.checks[store.today.iso]?.hair ?? [], all = ModCut.washed(store.data, store.today)
        BigCard(title: "Routine für Waschtage") {
            Text(ModCut.often(store.data, store.today)).foregroundStyle(Ink.soft).contentTransition(.opacity).padding(.bottom, 10)
            ForEach(ModCut.wash) { s in
                if s.id > 1 { Hairline() }
                line {
                    HStack(spacing: 6) { ForEach(s.with) { ProductButton(product: $0).frame(maxWidth: .infinity) } }.frame(width: 100, height: 70)
                    Button { withAnimation(.snappy) { store.tickWash(s.id) } } label: { step(s, ticked.contains(s.id)) }
                        .buttonStyle(RowButton())
                        .sensoryFeedback(.success, trigger: ticked.contains(s.id)) { _, n in n }
                        .accessibilityAddTraits(ticked.contains(s.id) ? .isSelected : [])
                }
                .padding(.vertical, 13)
            }
        }
        .sensoryFeedback(.success, trigger: all) { _, n in n }
    }

    private func step(_ s: ModCut.Wash, _ done: Bool) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(s.id)").font(.footnote.weight(.semibold)).foregroundStyle(Ink.soft).accessibilityHidden(true)
                Text(s.what).font(.body.weight(.semibold))
                if let how = s.how { Text(how).font(.subheadline).foregroundStyle(Ink.soft) }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .opacity(done ? 0.55 : 1)
            Spacer(minLength: 0)
            Tick(done: done)
        }
        .frame(minHeight: 70)
    }
}
