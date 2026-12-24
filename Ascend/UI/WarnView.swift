import SwiftUI

extension AppStore {
    /// Krank melden. Ein früherer Tag geht auch, dann zählt der schon nicht mehr als verpasst.
    func sick(from day: Day) { update { Sick.start(&$0, from: day) } }

    func fit() {
        let day = today
        update { Sick.end(&$0, today: day) }
    }
}

/// „Werde ich krank?“ auf Home. Immer da, auch wenn alles in Ordnung ist. Nur neben der weißen Karte und solange du dich ausruhst, stünde es doppelt.
struct WarnRow: View {
    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if !store.form.sick {
            let r = HealthBaseline.reading(store.data, today: store.today), loud = r.level == .watch || r.level == .alert
            Button { Way.shared.open = .warn } label: {
                HStack(spacing: 10) {
                    words {
                        Text("Werde ich krank?").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
                        Text(answer(r)).font(.subheadline).foregroundStyle(loud ? .white : Ink.soft).layoutPriority(1)
                    }
                    .lineLimit(type.isAccessibilitySize ? 3 : 1).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
                }
                .frame(minHeight: 48)
            }
            .buttonStyle(RowButton())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
        }
    }

    /// Bei sehr großer Schrift steht die Antwort unter der Frage
    private var words: AnyLayout {
        type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 8))
    }

    private func answer(_ r: HealthBaseline.Reading) -> String {
        r.level == .learning && r.nights == 0 && health.status != .connected ? "Fitbit verbinden" : r.answer
    }
}

/// Die Antwort, die letzten 14 Nächte und was du tun kannst
struct WarnView: View {
    private enum Page: Hashable { case fitbit, science }

    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    @Environment(\.dismiss) private var dismiss
    @State private var pages: [Page] = []
    @State private var past: [HealthBaseline.Episode] = []

    private var ill: Ill? { Sick.now(store.data) }

    var body: some View {
        let r = HealthBaseline.reading(store.data, today: store.today)
        NavigationStack(path: $pages) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    top(r).padding(.top, 12)
                    nights(r)
                    earlier
                    how(r).padding(.top, 42)
                    if ill == nil, r.level != .alert {
                        Button("Ich bin krank") { report() }.buttonStyle(SolidButton(quiet: true)).padding(.top, 28)
                    }
                    more.padding(.top, 30)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 36)
            }
            .scrollIndicators(.hidden)
            .modifier(DemoScroll())
            .background(.black)
            .navigationTitle("Werde ich krank?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .navigationDestination(for: Page.self) { p in
                switch p {
                case .fitbit: FitbitView()
                case .science: ScienceView(groups: [.health])
                }
            }
        }
        .sensoryFeedback(.success, trigger: ill == nil)
        .onAppear { past = HealthBaseline.history(store.data, today: store.today) }
    }

    private func report() { withAnimation(.snappy) { store.sick(from: store.today) } }

    // MARK: Antwort

    @ViewBuilder private func top(_ r: HealthBaseline.Reading) -> some View {
        if let ill { resting(ill, r) } else if r.level == .alert { warning(r) } else { plain(r) }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.title.weight(.bold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }

    private func plain(_ r: HealthBaseline.Reading) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            title(r.answer)
            Text(under(r)).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            if r.nights == 0, health.status != .connected {
                Button("Fitbit verbinden") { pages = [.fitbit] }.buttonStyle(SolidButton()).padding(.top, 20)
            }
            if r.missing > 0 { NightTape(nights: r.nights).padding(.top, 26) }
        }
    }

    /// Der Satz unter der Antwort
    private func under(_ r: HealthBaseline.Reading) -> String {
        if r.level == .learning {
            guard r.nights > 0, r.missing > 0 else {
                return r.nights == 0 && health.status == .connected ? "Trag deine Fitbit heute Nacht. Morgen früh steht hier deine erste Nacht." : r.detail
            }
            return "Dann sagt dir Ascend zum ersten Mal, ob etwas anders ist. \(r.nights == 1 ? "Eine Nacht ist" : "\(Num.words(r.nights)) Nächte sind") schon da."
        }
        if r.level == .watch { return r.detail }
        return r.early ? r.facts + " Das ist eine erste Einschätzung. In \(r.missing == 1 ? "einer Nacht" : "\(r.missing) Nächten") kennt Ascend dich genau." : r.facts
    }

    /// Eine Warnung ist weiß und sagt gleich, was heute hilft
    private func warning(_ r: HealthBaseline.Reading) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            title(r.answer)
            Text(r.facts).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            Rectangle().fill(Color.black.opacity(0.14)).frame(height: 0.75).padding(.vertical, 16)
            VStack(alignment: .leading, spacing: 9) {
                help("figure.walk", "Mach heute locker oder ganz Pause")
                help("drop", "Trink viel")
                help("bed.double", "Geh früh schlafen")
            }
            Button(action: report) {
                Text("Ich bin krank").font(.body.weight(.semibold)).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 50).background(.black, in: .capsule)
            }
            .buttonStyle(RowButton()).padding(.top, 20)
            Text((r.early ? "Das ist eine erste Einschätzung aus \(r.nights) Nächten" : "Das ist eine Schätzung") + ", keine Diagnose. " + Self.doctor)
                .font(.footnote).foregroundStyle(.black.opacity(0.62)).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
        }
        .foregroundStyle(.black)
        .padding(20)
        .background(.white, in: .rect(cornerRadius: 26))
    }

    private static let doctor = "Geht es dir richtig schlecht, sag deinen Eltern Bescheid und geh zum Arzt."

    private func help(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).frame(width: 24).accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Krank gemeldet

    private func resting(_ i: Ill, _ r: HealthBaseline.Reading) -> some View {
        let today = store.today
        return VStack(alignment: .leading, spacing: 0) {
            title("Ruh dich aus")
            Text([Sick.since(i, today) + ".", r.facts, "Dein Training wartet, bis du wieder fit bist. Verpasst hast du nichts."].filter { !$0.isEmpty }.joined(separator: " "))
                .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            if i.from >= today - 2 {
                Text("Seit wann bist du krank?").font(.subheadline.weight(.semibold)).padding(.top, 22)
                Segments(options: [today - 2, today - 1, today], selected: i.from, name: { d in ["Heute", "Gestern", "Vorgestern"][min(2, max(0, today - d))] }) { store.sick(from: $0) }
                    .padding(.top, 10)
            }
            Button("Ich bin wieder fit") { withAnimation(.snappy) { store.fit() } }.buttonStyle(SolidButton()).padding(.top, 22)
            Text("Trink viel und schlaf viel. " + Self.doctor).font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
        }
    }

    // MARK: Nächte

    /// Am Anfang nur die Werte der letzten Nacht. Ab der ersten Einschätzung lohnt sich der Vergleich.
    @ViewBuilder private func nights(_ r: HealthBaseline.Reading) -> some View {
        let known = store.data.healthDays.last { $0.day <= store.today && $0.value.restingHR != nil }
        if HealthBaseline.restingRange(store.data, before: r.day ?? store.today) != nil {
            WarnNights(data: store.data, last: store.today).padding(.top, 36)
        } else if let known {
            VStack(alignment: .leading, spacing: 12) {
                Section_(title: known.day == store.today ? "Letzte Nacht" : "Nacht zum \(known.day.dayMonth)")
                HStack(alignment: .top, spacing: 0) {
                    if let v = known.value.restingHR { Figures(value: Num.de(v, 0), label: "Ruhepuls").frame(maxWidth: .infinity, alignment: .leading) }
                    if let v = known.value.respiration { Figures(value: Num.de(v, 1), label: "Atemzüge").frame(maxWidth: .infinity, alignment: .leading) }
                    if let v = known.value.sleep { Figures(value: Num.hours(v), label: "Schlaf").frame(maxWidth: .infinity, alignment: .leading) }
                }
            }
            .padding(.top, 42)
        }
    }

    // MARK: Frühere Warnungen

    @ViewBuilder private var earlier: some View {
        if !past.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Section_(title: "Frühere Warnungen").padding(.bottom, 8)
                ForEach(past.prefix(5)) { e in
                    Hairline()
                    ReportRow(line: ReportLine(tone: .neutral, text: Self.dates(e), note: note(e), value: Num.de(e.peak, 0)))
                }
                Hairline()
            }
            .padding(.top, 42)
        }
    }

    /// "12. bis 14. November"
    static func dates(_ e: HealthBaseline.Episode) -> String {
        if e.first == e.last { return e.first.dayMonth }
        return (e.first.ymd.m == e.last.ymd.m ? "\(e.first.ymd.d)." : e.first.dayMonth) + " bis \(e.last.dayMonth)"
    }

    private func note(_ e: HealthBaseline.Episode) -> String {
        let pulse = "Ruhepuls, sonst \(Num.de(e.usual, 0))"
        guard let d = e.ill else { return pulse }
        return pulse + (d == 0 ? ". Da warst du auch krank." : d == 1 ? ". Am Tag darauf warst du krank." : ". \(Num.words(d)) Tage später warst du krank.")
    }

    // MARK: So geht das

    private func how(_ r: HealthBaseline.Reading) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Section_(title: "So geht das").foregroundStyle(.white)
            Text("Bevor man krank wird, schlägt das Herz nachts oft schneller, und man atmet schneller. Ascend vergleicht jede Nacht mit deinen letzten sechs Wochen.\(r.level == .learning ? "" : " Der helle Streifen ist dein Normalbereich.")")
            Text("Fußball, wenig Schlaf und Stress treiben den Puls auch hoch. Deshalb liegt so eine Warnung auch mal daneben.")
        }
        .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
    }

    private var more: some View {
        VStack(alignment: .leading, spacing: 0) {
            Hairline()
            Button { pages = [.science] } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Was die Studien sagen").font(.body.weight(.semibold))
                        Text("Und wie oft so eine Warnung danebenliegt").font(.subheadline).foregroundStyle(Ink.soft)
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

/// Wie viele Nächte Ascend schon kennt. Die sechste bringt die erste Einschätzung, ab der sechzehnten ist sie genau.
private struct NightTape: View {
    var nights: Int
    @State private var lit = 0.0
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        let m = HealthBaseline.marks
        VStack(spacing: 6) {
            Ticks(lit: lit).frame(height: 48).padding(.horizontal, -Ticks.air)
            GeometryReader { g in
                Text("erste Einschätzung").position(x: Ticks.x(Double(m.first), Double(g.size.width)), y: 9)
                Text("ganz genau").frame(maxWidth: .infinity, alignment: .trailing)
            }
            .font(.footnote).foregroundStyle(Ink.soft).lineLimit(1)
            .frame(height: 20)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        .onAppear { if calm { lit = Double(nights) } else { withAnimation(.easeOut(duration: 0.9).delay(0.25)) { lit = Double(nights) } } }
        .onChange(of: nights) { _, n in withAnimation(.snappy) { lit = Double(n) } }
        .accessibilityElement()
        .accessibilityLabel("Fortschritt")
        .accessibilityValue("\(nights) von \(nights < m.first ? m.first : m.sure) Nächten")
    }

    private struct Ticks: View, Animatable {
        var lit: Double
        var animatableData: Double {
            get { lit }
            set { lit = newValue }
        }

        /// Platz links und rechts, damit das Leuchten nicht abgeschnitten wird
        static let air: CGFloat = 12

        /// Wo der Strich für diese Nacht steht, ohne den Platz am Rand
        static func x(_ night: Double, _ width: Double) -> Double { 2 + (width - 4) * (night - 1) / Double(HealthBaseline.marks.sure - 1) }

        var body: some View {
            Canvas { c, size in
                let base = Double(size.height) - 8, m = HealthBaseline.marks, air = Double(Self.air), wide = Double(size.width) - 2 * air
                for i in 1...m.sure {
                    let tall = i == m.first || i == m.sure ? 25.0 : 15, x = air + Self.x(Double(i), wide)
                    let p = Path { p in p.move(to: CGPoint(x: x, y: base - tall)); p.addLine(to: CGPoint(x: x, y: base)) }
                    c.stroke(p, with: .color(.white.opacity(Double(i) <= lit + 0.001 ? 1 : 0.28)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                }
                guard lit >= 1 else { return }
                let x = air + Self.x(min(lit, Double(m.sure)), wide)
                let hand = Path { p in p.move(to: CGPoint(x: x, y: base - 32)); p.addLine(to: CGPoint(x: x, y: base)) }
                var glow = c
                glow.addFilter(.shadow(color: .white.opacity(0.8), radius: 6))
                glow.stroke(hand, with: .color(.white), style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
            }
        }
    }
}

/// Ruhepuls, Atmung und Schlaf der letzten 14 Nächte untereinander. Wischen oder Antippen zeigt die Werte einer Nacht.
private struct WarnNights: View {
    var data: AppData
    var last: Day
    @State private var picked: Day?
    @Environment(\.dynamicTypeSize) private var type
    private static let count = 14

    private struct Measure: Identifiable {
        var id: String
        var values: [Double?]
        var range: HealthBaseline.Range?
        /// Grenzen des Normalbereichs müssen nicht auf die Minute stimmen
        var even: (Double) -> Double = { $0 }
        var text: (Double) -> String
    }

    private var days: [Day] { (0..<Self.count).map { last - Self.count + 1 + $0 } }

    var body: some View {
        let days = days, book = HealthBaseline.Book(data, to: last)
        // Fehlt die letzte Nacht noch, steht da die davor
        let newest = days.last { book.has($0) } ?? last, day = picked ?? newest, slot = day - days[0]
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Section_(title: "Deine letzten 14 Nächte")
                Text(day == last ? "letzte Nacht" : "\(day.shortName), \(day.short)").font(.subheadline).foregroundStyle(day == newest ? Ink.soft : .white).monospacedDigit().lineLimit(1).fixedSize()
            }
            VStack(alignment: .leading, spacing: 16) {
                ForEach(measures(book, days, newest)) { m in row(m, slot, day) }
            }
            .padding(.top, 14)
            .overlay { touch(newest) }
            HStack {
                Text(days[0].short)
                Spacer()
                Text(last.short)
            }
            .font(.caption2).foregroundStyle(Ink.soft).padding(.top, 8).accessibilityHidden(true)
        }
        .sensoryFeedback(.selection, trigger: picked)
    }

    private func measures(_ book: HealthBaseline.Book, _ days: [Day], _ newest: Day) -> [Measure] {
        let all: [Measure] = [
            Measure(id: "Ruhepuls", values: days.map { book[$0]?.restingHR }, range: book.pulse(before: newest)) { Num.de($0, 0) },
            Measure(id: "Atmung", values: days.map { book[$0]?.respiration }, range: book.breath(before: newest)) { Num.de($0, 1) },
            Measure(id: "Schlaf", values: days.map { book[$0]?.sleep }, range: book.sleep(before: newest), even: { ($0 * 6).rounded() / 6 }) { Num.hours($0) },
        ]
        return all.filter { m in m.values.contains { $0 != nil } }
    }

    private func row(_ m: Measure, _ slot: Int, _ day: Day) -> some View {
        let v = m.values.indices.contains(slot) ? m.values[slot] : nil
        let normal = m.range.map { "sonst \(m.text(m.even($0.low))) bis \(m.text(m.even($0.high)))" } ?? ""
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(m.id).font(.body.weight(.semibold)).fixedSize()
                if !type.isAccessibilitySize { Text(normal).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.7) }
                Spacer(minLength: 8)
                Text(v.map(m.text) ?? "–").font(.tall(34)).contentTransition(.numericText()).lineLimit(1).fixedSize()
            }
            if type.isAccessibilitySize { Text(normal).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true) }
            NightLine(values: m.values, range: m.range, slot: slot, still: day == last).frame(height: 72)
        }
        .animation(.snappy(duration: 0.2), value: slot)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(normal.isEmpty ? m.id : "\(m.id), \(normal)")
        .accessibilityValue("\(day.longName), \(day.dayMonth): \(v.map(m.text) ?? "kein Wert")")
        .accessibilityAdjustableAction { d in pick(day + (d == .increment ? 1 : -1)) }
    }

    /// Quer wischen wählt die Nacht, hoch und runter scrollt weiter die Seite
    private func touch(_ newest: Day) -> some View {
        GeometryReader { g in
            let at = { (p: CGPoint) in days[WarnPlot.slot(Double(p.x), width: Double(g.size.width), count: Self.count)] }
            Color.clear.contentShape(.rect)
                .gesture(SidePan(changed: { pick(at($0)) }, ended: {}))
                // Nochmal auf dieselbe Nacht: zurück zur letzten
                .onTapGesture { p in if at(p) == picked { picked = nil } else { pick(at(p)) } }
        }
        .accessibilityHidden(true)
    }

    private func pick(_ d: Day) {
        let d = min(last, max(days[0], d))
        if d != picked { picked = d }
    }
}

/// Ein Wert über 14 Nächte. Der Streifen ist dein Normalbereich, was herausragt, leuchtet.
private struct NightLine: View {
    var values: [Double?]
    var range: HealthBaseline.Range?
    /// Die gewählte Nacht
    var slot: Int
    /// Es ist die letzte, dann braucht es keinen Strich
    var still: Bool

    var body: some View {
        Canvas { c, size in
            let p = WarnPlot(values, low: range?.low, high: range?.high, width: Double(size.width), height: Double(size.height))
            band(p, c, size)
            line(p, c)
            for d in p.dots { dot(d, p, c) }
        }
        .accessibilityHidden(true)
    }

    private func band(_ p: WarnPlot, _ c: GraphicsContext, _ size: CGSize) {
        if let t = p.top, let b = p.bottom {
            let box = CGRect(x: 0, y: t, width: Double(size.width), height: max(2, b - t))
            c.fill(Path(roundedRect: box, cornerRadius: min(11, box.height / 2), style: .continuous), with: .color(.white.opacity(0.13)))
        }
        if !still, p.columns.indices.contains(slot) {
            let x = p.columns[slot]
            let mark = Path { q in q.move(to: CGPoint(x: x, y: 0)); q.addLine(to: CGPoint(x: x, y: Double(size.height))) }
            c.stroke(mark, with: .color(.white.opacity(0.4)), style: StrokeStyle(lineWidth: 1))
        }
    }

    private func line(_ p: WarnPlot, _ c: GraphicsContext) {
        for r in p.runs {
            let path = Path { q in
                q.move(to: CGPoint(x: r.start.x, y: r.start.y))
                for b in r.bends { q.addCurve(to: CGPoint(x: b.to.x, y: b.to.y), control1: CGPoint(x: b.a.x, y: b.a.y), control2: CGPoint(x: b.b.x, y: b.b.y)) }
            }
            c.stroke(path, with: .color(.white.opacity(0.5)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        }
        // Fehlende Nächte bleiben Lücken, nur ein winziger Punkt zeigt, dass da eine war
        let middle = ((p.top ?? 0) + (p.bottom ?? 72)) / 2
        for (i, x) in p.columns.enumerated() where values[i] == nil { c.fill(circle(x, middle, 1.2), with: .color(.white.opacity(0.35))) }
    }

    private func dot(_ d: WarnPlot.Dot, _ p: WarnPlot, _ c: GraphicsContext) {
        let x = d.at.x, y = d.at.y
        if d.out != 0 {
            // Vom Streifen bis zum Punkt, damit man sieht, wie weit er daneben liegt
            let edge = y - d.out
            let bar = Path(CGRect(x: x - 3.5, y: min(edge, y), width: 7, height: abs(d.out)))
            c.fill(bar, with: .linearGradient(Gradient(colors: [.white.opacity(0), .white.opacity(0.55)]), startPoint: CGPoint(x: x, y: edge), endPoint: CGPoint(x: x, y: y)))
        }
        if d.slot == slot {
            c.fill(circle(x, y, 8), with: .color(.black))
            c.fill(circle(x, y, 5.2), with: .color(.white))
            c.stroke(circle(x, y, 8.6), with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: 1.4))
        } else {
            c.fill(circle(x, y, d.out == 0 ? 3.6 : 6), with: .color(.black))
            c.fill(circle(x, y, d.out == 0 ? 2.2 : 4.4), with: .color(.white.opacity(d.out == 0 ? 0.85 : 1)))
        }
    }

    private func circle(_ x: Double, _ y: Double, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
}
