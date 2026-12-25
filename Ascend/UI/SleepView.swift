import SwiftUI

// MARK: Startseite

/// Tagsüber die letzte Nacht, abends die Schlafenszeit
struct SleepRow: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        // Jede Minute neu, denn abends zählt die Uhrzeit
        TimelineView(.everyMinute) { _ in
            let card = Bedtime.card(store.data, now: Demo.now)
            Button { Way.shared.open = .sleep } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(card.title).font(.body.weight(.semibold))
                        Text(card.text).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(type.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.85)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 12)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
                }
                .frame(minHeight: 72)
            }
            .buttonStyle(RowButton())
        }
        // Neue Nacht da oder hart trainiert: Dann passt auch die Erinnerung von heute Abend nicht mehr
        .onChange(of: Bedtime.plan(store.data, for: Bedtime.morning(after: Demo.now))) { Notifier.schedule(store.data) }
    }
}

// MARK: Seite

extension ScienceGroup {
    static let sleep = ScienceGroup(id: "sleep", title: "Schlaf", list: Science.sleep)
}

/// Die letzte Nacht, heute Abend und die Wochen davor
struct SleepView: View {
    private enum Page: Hashable { case fitbit, wake, science }

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var pages: [Page] = []

    var body: some View {
        NavigationStack(path: $pages) {
            ScrollView {
                // Jede Minute neu, damit nach Mitternacht die richtige Nacht dasteht
                TimelineView(.everyMinute) { _ in content(Bedtime.next(store.data, now: Demo.now)) }
            }
            .scrollIndicators(.hidden)
            .modifier(DemoScroll())
            .background(.black)
            .navigationTitle("Schlaf")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .navigationDestination(for: Page.self) { p in
                switch p {
                case .fitbit: FitbitView()
                case .wake: WakeView()
                case .science: ScienceView(groups: [.sleep])
                }
            }
        }
    }

    /// plans: heute und die nächsten Abende
    @ViewBuilder private func content(_ plans: [Bedtime.Plan]) -> some View {
        if let tonight = plans.first {
            VStack(alignment: .leading, spacing: 0) {
                LastNight(last: tonight.day - 1) { pages = [.fitbit] }.padding(.horizontal, 24).padding(.top, 8)
                Tonight(plan: tonight) { pages = [.wake] }.padding(.horizontal, 24).padding(.top, 44)
                Weeks(plans: plans).padding(.top, 42)
                why.padding(.horizontal, 24).padding(.top, 42)
            }
            .padding(.bottom, 36)
        }
    }

    // MARK: Studien

    private var why: some View {
        VStack(alignment: .leading, spacing: 0) {
            Section_(title: "Warum Schlaf Muskeln macht")
            if let f = Science.sleep.first {
                Text(f.claim).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                if let u = URL(string: f.url) {
                    Link(destination: u) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(f.source).multilineTextAlignment(.leading)
                            Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .bold))
                        }
                        .font(.footnote).foregroundStyle(Ink.soft).frame(minHeight: 44, alignment: .leading)
                    }
                    .padding(.top, 2)
                }
            }
            Hairline().padding(.top, 8)
            Button { pages = [.science] } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Was die Studien sagen").font(.body.weight(.semibold))
                        Text("Auch zu Kraft, Augenringen und Armbändern").font(.subheadline).foregroundStyle(Ink.soft)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 12)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
                }
                .frame(minHeight: 72)
            }
            .buttonStyle(RowButton())
            Hairline()
        }
    }
}

// MARK: Letzte Nacht

/// Wie lange, von wann bis wann, wie aufgeteilt und was das heißt
private struct LastNight: View {
    /// Der Tag, an dem du zuletzt aufgewacht bist
    var last: Day
    var connect: () -> Void
    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if let n = Nights.latest(store.data, until: last) { known(n) } else { empty }
    }

    private func known(_ n: Nights.Night) -> some View {
        let parts = Nights.parts(n.value), name = n.day == last ? "Letzte Nacht" : "Nacht auf \(n.day.longName)"
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(name).font(.subheadline).foregroundStyle(Ink.soft)
                Text(Num.hours(n.sleep)).font(.tall(120)).tracking(-1).lineLimit(1).contentTransition(.numericText()).padding(.leading, -3).frame(height: 106)
                Text(n.span.isEmpty ? "Stunden geschlafen" : "Stunden, \(n.span)").font(.body.weight(.semibold)).padding(.top, 2)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(name): \(Nights.spoken(n.sleep))\(n.span.isEmpty ? "" : ", \(n.span) Uhr")")
            if !parts.isEmpty { split(parts).padding(.top, 22) }
            Text(n.day == last ? Nights.verdict(store.data, n) : missing).fixedSize(horizontal: false, vertical: true).padding(.top, 18)
            if !parts.isEmpty { Text("Tief und Traum schätzt das Armband nur grob.").font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6) }
        }
    }

    private var missing: String {
        health.status == .connected ? "Letzte Nacht ist noch nicht da. Öffne kurz Google Health, dann kommt sie nach." : "Von letzter Nacht ist nichts bekannt."
    }

    // MARK: Aufteilung

    /// Je tiefer der Schlaf, desto heller
    private func shade(_ k: Nights.Part.Kind) -> Color {
        switch k {
        case .deep: return .white
        case .dream: return .white.opacity(0.62)
        case .light: return .white.opacity(0.34)
        case .awake: return .white.opacity(0.15)
        }
    }

    private func split(_ parts: [Nights.Part]) -> some View {
        // Bei sehr großer Schrift stehen die Werte untereinander
        let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 0))
        return VStack(alignment: .leading, spacing: 12) {
            strip(parts)
            row { ForEach(parts) { p in part(p) } }
        }
    }

    private func strip(_ parts: [Nights.Part]) -> some View {
        let all = max(0.1, parts.reduce(0) { $0 + $1.hours }), gaps = 2 * Double(parts.count - 1)
        return GeometryReader { g in
            let wide = max(0, Double(g.size.width) - gaps)
            HStack(spacing: 2) {
                ForEach(parts) { p in
                    RoundedRectangle(cornerRadius: 3, style: .continuous).fill(shade(p.kind)).frame(width: max(2, wide * p.hours / all))
                }
            }
        }
        .frame(height: 12)
        .clipShape(.rect(cornerRadius: 6))
        .accessibilityHidden(true)
    }

    private func part(_ p: Nights.Part) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2.5, style: .continuous).fill(shade(p.kind)).frame(width: 8, height: 8)
                Text(p.kind.rawValue).font(.footnote).foregroundStyle(Ink.soft).lineLimit(1)
            }
            Text(Num.hours(p.hours)).font(.tall(28)).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(p.kind.rawValue): \(Nights.spoken(p.hours))")
    }

    // MARK: Noch keine Nacht

    private var empty: some View {
        let on = health.status == .connected
        return VStack(alignment: .leading, spacing: 0) {
            Text("Noch keine Nacht").font(.title.weight(.bold)).accessibilityAddTraits(.isHeader)
            Text(on ? "Trag deine Fitbit heute im Bett. Morgen früh steht hier, wie lange du geschlafen hast." : "Mit deiner Fitbit steht hier jeden Morgen, wie lange du geschlafen hast.")
                .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            if !on { Button("Fitbit verbinden", action: connect).buttonStyle(SolidButton(quiet: true)).padding(.top, 20) }
        }
        .padding(.top, 8)
    }
}

// MARK: Heute Abend

/// Wann ins Bett, wann aufstehen und ob das iPhone daran erinnert
private struct Tonight: View {
    var plan: Bedtime.Plan
    var wake: () -> Void
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var type
    @State private var blocked = false

    /// Nach Mitternacht ist der Morgen schon heute
    private var late: Bool { plan.day == Day(Demo.now) }
    /// Der Wecker klingelt an diesem Morgen
    private var rings: Bool { Wake.hour(store.data, on: plan.day) != nil }
    /// Und zwar nur diesmal um diese Zeit
    private var once: Bool { store.data.settings.wake?.once.map { $0.day == plan.day && $0.hour != nil } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Section_(title: late ? "Heute Nacht" : "Heute Abend")
            clock.padding(.top, 10)
            Text(plan.why).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).contentTransition(.opacity).padding(.top, 14)
            if plan.chosen { own }
            Hairline().padding(.top, 20)
            Toggle(isOn: remind) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Erinner mich").font(.body.weight(.semibold))
                    Text(note).font(.subheadline).foregroundStyle(Ink.soft)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            }
            .tint(Ink.gain)
            .frame(minHeight: 72)
            Hairline()
            Button(action: wake) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Wecker").font(.body.weight(.semibold))
                        Text(Wake.line(store.data, now: Demo.now)).font(.subheadline).foregroundStyle(Ink.soft)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 12)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
                }
                .frame(minHeight: 72)
            }
            .buttonStyle(RowButton())
            Hairline()
        }
        .animation(.snappy, value: plan)
        .onChange(of: plan) { Notifier.schedule(store.data) }
        .alert("Mitteilungen sind aus", isPresented: $blocked) {
            Button("Einstellungen öffnen") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Erlaub sie in den iPhone-Einstellungen unter Ascend, dann meldet sich dein iPhone abends.")
        }
    }

    // MARK: Uhrzeiten

    private var clock: some View {
        let line = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 18)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return line {
            VStack(alignment: .leading, spacing: 0) {
                Text(Bedtime.text(plan.bed)).font(.tall(96)).lineLimit(1).minimumScaleFactor(0.7).contentTransition(.numericText()).padding(.leading, -2).frame(height: 85)
                Text("ins Bett").font(.body.weight(.semibold)).padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Um \(Bedtime.text(plan.bed)) Uhr ins Bett")
            Stepper_(text: Bedtime.text(plan.wake), label: late ? "Heute aufstehen" : "Morgen aufstehen", size: 52, minus: { move(false) }, plus: { move(true) })
                .padding(.top, -4)
        }
    }

    /// Gilt je für Schultage und freie Tage
    private var own: some View {
        HStack(spacing: 12) {
            Text(once ? "Nur dieses Mal, der Wecker klingelt dann." : rings ? "Dann klingelt der Wecker. \(Bedtime.scope(store.data, plan))" : Bedtime.scope(store.data, plan))
                .font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            // Ein Wecker, der mit deinen Nächten mitwandert, wäre keiner
            if once || !rings {
                Button { set(nil) } label: { Text("Zurücksetzen").font(.subheadline.weight(.semibold)).frame(minHeight: 44).contentShape(.rect) }
                    .buttonStyle(RowButton())
                    .accessibilityHint(once ? "Danach klingelt es wieder wie immer" : "Danach richtet sie sich wieder nach deinen Nächten")
            }
        }
        .padding(.top, 8)
        .transition(.opacity)
    }

    private func move(_ up: Bool) { set(Bedtime.quarter(plan.wake, up: up)) }

    private func set(_ h: Double?) {
        let free = Bedtime.free(plan.day), single = once, day = plan.day
        store.update { d in
            if single { d.settings.wake?.once = h.map { .init(day: day, hour: $0) }; return }
            if free { d.settings.wakeFree = h } else { d.settings.wakeWork = h }
        }
    }

    // MARK: Erinnerung

    private var note: String {
        guard let c = Bedtime.call(plan) else { return "Heute keine Mitteilung, so spät stört sie nur" }
        let at = Calendar.current.dateComponents([.hour, .minute], from: c.at)
        return c.at > Demo.now ? "Mitteilung um \(Bedtime.text(Double(at.hour ?? 21) + Double(at.minute ?? 0) / 60)), 45 Minuten vorher" : "Mitteilung jeden Abend 45 Minuten vorher"
    }

    private var remind: Binding<Bool> {
        Binding(get: { store.data.settings.bedtime == true }, set: { on in
            Task {
                let ok = on ? await Notifier.allow() : true
                store.update { $0.settings.bedtime = on && ok ? true : nil }
                Notifier.schedule(store.data)
                if on && !ok { blocked = true }
            }
        })
    }
}

// MARK: Deine Nächte

/// Die letzten Nächte als Bild, darüber der Schnitt oder die angetippte Nacht
private struct Weeks: View {
    var plans: [Bedtime.Plan]
    @Environment(AppStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    @State private var count = 14
    @State private var picked: Day?

    private var last: Day { (plans.first?.day ?? store.today + 1) - 1 }

    var body: some View {
        let span = NightChart.span(store.data, until: last, limit: 30)
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Section_(title: "Deine Nächte")
                    if span > 14 {
                        Segments(options: [14, 30], selected: count, name: { "\($0)" }) { n in
                            picked = nil
                            count = n
                        }
                        .frame(width: 118)
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel("Wie viele Nächte")
                    }
                }
                .frame(minHeight: 46)
                head.frame(minHeight: 60).padding(.top, 8)
            }
            .padding(.horizontal, 24)
            NightBars(plans: plans, last: last, count: count, picked: $picked, said: said).frame(height: 300).padding(.top, 18)
            VStack(alignment: .leading, spacing: 14) {
                Text(legend(span)).font(.footnote).foregroundStyle(Ink.soft)
                Text(Nights.rhythm(store.data, until: last))
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 24)
            .padding(.top, 12)
        }
        .sensoryFeedback(.selection, trigger: picked)
    }

    // MARK: Schnitt oder eine Nacht

    /// Immer dieselbe Zeile, damit die Zahl vom Schnitt zur Nacht rollt
    private var head: some View {
        if let d = picked {
            let p = plans.first { $0.day == d }, n = Nights.night(store.data, d)
            return line((n?.sleep ?? p?.sleep).map(Num.hours) ?? "", "\(d.longName), \(d.dayMonth)", about(n, p))
        }
        guard let t = Nights.trend(store.data, until: last) else { return line("", "So geht es weiter", "Gestrichelt ist dein Plan für die nächsten Abende.") }
        return line(Num.hours(t.average), "Schnitt der letzten Woche", t.text, t.grown)
    }

    private func about(_ n: Nights.Night?, _ p: Bedtime.Plan?) -> String {
        if let n { return n.span.isEmpty ? "Uhrzeit unbekannt" : n.span }
        return p.map { "Geplant: \(Bedtime.text($0.bed)) bis \(Bedtime.text($0.wake))" } ?? "Von dieser Nacht ist nichts bekannt"
    }

    private func line(_ value: String, _ title: String, _ note: String, _ gain: Bool = false) -> some View {
        let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 14))
        return row {
            if !value.isEmpty { Text(value).font(.tall(52)).lineLimit(1).fixedSize().contentTransition(.numericText()) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(note).font(.subheadline).foregroundStyle(gain ? Ink.gain : Ink.soft)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .animation(.snappy(duration: 0.25), value: value)
        .accessibilityElement(children: .combine)
    }

    /// Dasselbe für VoiceOver
    private var said: String {
        guard let d = picked else { return Nights.trend(store.data, until: last).map { "Im Schnitt \(Nights.spoken($0.average)), \($0.text)" } ?? "Noch kein Schnitt" }
        let n = Nights.night(store.data, d), p = plans.first { $0.day == d }
        return "\(d.longName), \(d.dayMonth): " + (n.map { Nights.spoken($0.sleep) + ", " } ?? "") + about(n, p)
    }

    /// Was die Farben heißen, nur was auch zu sehen ist
    private func legend(_ span: Int) -> String {
        let shown = (0..<min(span, count)).compactMap { store.data.health[(last - $0).iso] }.filter { $0.sleep != nil }
        let timed = shown.contains { $0.bed != nil && $0.wake != nil }
        if !shown.isEmpty, !timed { return "Weiß heißt mindestens 8 Stunden, die Linie sind 9. Mit Uhrzeiten von der Fitbit siehst du hier auch, wann du schläfst." }
        var out = shown.isEmpty ? [] : ["Weiß heißt mindestens 8 Stunden."]
        if timed, shown.contains(where: { $0.bed == nil || $0.wake == nil }) { out.append("Bei blassen Balken ist nur die Dauer bekannt.") }
        if span < NightChart.least, Nights.trend(store.data, until: last) != nil { out.append("Gestrichelt ist geplant.") }
        out.append("Das Feld dahinter ist dein Ziel für heute.")
        return out.joined(separator: " ")
    }
}

/// Jede Nacht ein Balken, oben ist Abend und unten Morgen
private struct NightBars: View {
    var plans: [Bedtime.Plan]
    var last: Day
    var count: Int
    @Binding var picked: Day?
    var said: String
    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var grown = false

    var body: some View {
        GeometryReader { g in
            let c = NightChart(store.data, plans: plans, count: count, width: Double(g.size.width), height: Double(g.size.height))
            picture(c, g.size)
                .contentShape(.rect)
                .onTapGesture { p in tap(c.day(at: Double(p.x))) }
                .accessibilityElement()
                .accessibilityLabel("Deine Nächte")
                .accessibilityValue(said)
                .accessibilityAdjustableAction { way in step(c, way == .increment ? 1 : -1) }
                .accessibilityAction { picked = nil }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .animation(calm ? nil : .smooth(duration: 0.5), value: count)
        .animation(calm ? nil : .smooth(duration: 0.5), value: plans)
        .onScrollVisibilityChange(threshold: 0.35) { if $0 { grown = true } }
    }

    private func picture(_ c: NightChart, _ size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            back(c, size)
            ForEach(c.bars) { b in
                bar(b, c)
                Text(b.name).font(.caption2).foregroundStyle(b.day == last ? .white : Ink.soft).fixedSize().position(x: b.x, y: Double(size.height) - 9)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// Nochmal antippen zeigt wieder den Schnitt
    private func tap(_ d: Day?) { withAnimation(.snappy(duration: 0.25)) { picked = d == picked ? nil : d } }

    private func step(_ c: NightChart, _ by: Int) {
        guard let i = c.bars.firstIndex(where: { $0.day == picked }) else { picked = last; return }
        picked = c.bars[min(c.bars.count - 1, max(0, i + by))].day
    }

    // MARK: Hintergrund

    /// Uhrzeiten und dahinter zart das Ziel für heute
    @ViewBuilder private func back(_ c: NightChart, _ size: CGSize) -> some View {
        let wide = max(0, Double(size.width) - c.left - 24)
        if c.timed {
            Rectangle().fill(Color.white.opacity(0.085)).frame(height: max(0, c.wake.y - c.bed.y)).offset(y: c.bed.y)
        } else {
            Path { p in p.move(to: CGPoint(x: 0, y: 0.5)); p.addLine(to: CGPoint(x: wide, y: 0.5)) }
                .stroke(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 4])).frame(width: wide, height: 1).offset(x: c.left, y: c.bed.y - 0.5)
        }
        ForEach(c.lines) { l in
            Rectangle().fill(Color.white.opacity(0.10)).frame(width: wide, height: 0.75).offset(x: c.left, y: l.y)
            hour(l, false)
        }
        hour(c.bed, true)
        hour(c.wake, true)
    }

    /// Links neben den Balken, auf der Höhe der Linie
    private func hour(_ l: NightChart.Line, _ goal: Bool) -> some View {
        Text(l.text).font(.caption2.weight(goal ? .semibold : .regular)).monospacedDigit().foregroundStyle(Color.white.opacity(goal ? 1 : 0.5))
            .fixedSize().frame(width: NightChart.gutter, alignment: .leading).position(x: 24 + NightChart.gutter / 2, y: l.y)
    }

    // MARK: Balken

    /// Beim ersten Anzeigen läuft jede Nacht vom Einschlafen bis zum Aufwachen durch
    @ViewBuilder private func bar(_ b: NightChart.Bar, _ c: NightChart) -> some View {
        let full = max(c.thick, b.bottom - b.top), tall = grown || calm ? full : c.thick
        let dim = picked != nil && picked != b.day
        Group {
            switch b.look {
            case .none: Circle().fill(Color.white.opacity(0.3)).frame(width: 4, height: 4).position(x: b.x, y: b.bottom - 4)
            case .planned: Capsule().strokeBorder(Color.white.opacity(0.5), style: StrokeStyle(lineWidth: 1.3, dash: [3, 3.5])).frame(width: c.thick, height: tall).position(x: b.x, y: b.top + tall / 2)
            default: Capsule().fill(LinearGradient(colors: shade(b.look), startPoint: .top, endPoint: .bottom)).frame(width: c.thick, height: tall).position(x: b.x, y: b.top + tall / 2)
            }
        }
        .opacity(dim ? 0.38 : 1)
        .animation(calm ? nil : .smooth(duration: 0.8), value: grown)
    }

    /// Weiß ist genug, Grau zu kurz. Deckend, damit die Linien nicht durchscheinen.
    private func shade(_ l: NightChart.Look) -> [Color] {
        switch l {
        case .full: return [Color(white: 1), Color(white: 0.83)]
        case .short: return [Color(white: 0.65), Color(white: 0.30)]
        default: return [Color(white: 0.24), Color(white: 0.24)]
        }
    }
}
